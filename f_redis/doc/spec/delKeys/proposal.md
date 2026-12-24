# Proposal: f_redis 在 Command 增加 delKeys 批量删除

## Why

调用方按模式清理键时，目前必须自行组合 `SCAN`/`DEL` 游标循环，并在多节点拓扑下自行逐节点遍历、汇总与处理失败。需求要求在统一入口 `Command` 提供 `delKeys` 两个重载：单节点拓扑循环扫描删除，多节点拓扑遍历每个主并调用各主的 `delKeys`，返回实际删除的键数。

## What Changes

- `Command` 新增两个方法：`delKeys(scanSize: Int64, pattern: String): Int64` 与带默认实现的 `delKeys(pattern: String): Int64`（默认实现调用 `delKeys(100000, pattern)`）。
- 单节点实现（`SingleClient`、`ClientPool`、`MasterSlavePool`）：从游标 0 开始循环 `SCAN cursor MATCH pattern COUNT scanSize`，每轮把返回的键按固定上限（默认 1000）二次分批 `DEL`（不把单页几十万/上百万键一次性传给 `DEL`）并更新游标，直到游标归零；`MasterSlavePool` 只在 active 主上扫描/删除并标记被删键为写后读键。
- 多节点实现（`MultiPool`、`MultiMasterSlavePool`、`ClusterClient`、`SentinelClient`、`StaticSentinelClient`）：逐主调用 `delKeys` 并汇总删除数；任一主失败时仍尝试其余主，全部尝试后抛 `BroadcastException`；`UnavailableNodeCommand` 抛 `UnavailableNodeException`。
- 参数校验：`scanSize <= 0` 在客户端提前抛 `RedisErrorException`，不发任何命令。
- 生成器同步：更新 `scripts/gen_commands.py` 对 `Command`、`UnavailableNodeCommand`、`SingleClient`、`StaticSentinelClient` 的生成模板；22 个分类接口的 614 个命令方法保持不计入、不变化。
- 文档同步：`f_redis/README.md`、`f_redis/README_en.md`、`f_redis/docs/02-命令接口规范.md`（修订「跨节点能力不进接口」的绝对口径）、`f_redis/docs/04-连接池设计.md`、`f_redis/docs/05-Sentinel设计.md`、`f_redis/docs/06-Cluster设计.md`、`f_redis/scripts/README.md`、`f_redis/doc/spec/delKeys/`。
- OpenSpec 变更名为 `del-keys`（CLI 要求小写 kebab-case），四件套副本保存到 `f_redis/doc/spec/delKeys/`。

## Capabilities

### Modified Capabilities

- `f-redis/command-api`: 新增 `Command.delKeys` 两个重载、默认实现与 `UnavailableNodeCommand` 的占位异常契约。
- `f-redis/connection-pooling`: 单节点池循环扫描删除、多主池逐主调用汇总、静态哨兵委派内部拓扑及失败/写后读语义。
- `f-redis/sentinel-topology`: 动态哨兵 `delKeys` 作用于当前发现的数据池，覆盖单主/多主与占位态。
- `f-redis/cluster-routing`: 集群 `delKeys` 遍历槽表全部主节点（含尚未建池的节点），并保持 `SCAN` 仍不支持。

## Impact

- **代码**：`f_redis/src/command/command.cj`、`unavailable.cj`、`f_redis/src/client/single_client.cj`、`f_redis/src/sentinel/static_sentinel_client.cj`（生成产物）；`f_redis/src/pool/client_pool.cj`、`master_slave_pool.cj`、`multi_pool.cj`、`multi_master_slave_pool.cj`、`f_redis/src/sentinel/sentinel_client.cj`、`f_redis/src/cluster/cluster_client.cj`（类内实现）；`f_redis/scripts/gen_commands.py`。
- **测试**：`Command_test.cj` 及新增/扩展的 `SingleClient`、`ClientPool`、`MasterSlavePool`、`MultiPool`、`MultiMasterSlavePool`、`SentinelClient`、`StaticSentinelClient`、`ClusterClient` 的 `delKeys` 用例。
- **文档**：上述 README 中英、`docs/02`、`docs/04`、`docs/05`、`docs/06`、`scripts/README.md` 与 `f_redis/doc/spec/delKeys/`。
- **兼容性**：对调用方为增量 API；`Command` 新增抽象两参重载，若有模块外自定义 `Command` 实现需补 `delKeys(scanSize, pattern)`（单参重载由默认实现提供）。既有 22 个分类接口、614 个命令方法与 `docs/03` 清单不变。
