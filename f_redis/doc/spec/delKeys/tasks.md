# Tasks: f_redis 在 Command 增加 delKeys 批量删除

> 执行顺序即依赖顺序。每组按 `test-driven-development`：先补失败用例（确认失败原因）→ 最小实现 → 回归，跑绿才勾选。测试在 WSL 中执行：`wsl -d Ubuntu-24.04 bash -lc 'source /mnt/d/docs/work/cangjie/cangjie.sh && cd /mnt/d/docs/work/cangjie/projects/fountain/f_redis && cjpm test'`。用例放语义所属包，新建测试文件带完整 Apache 2.0 版权头（年份 2026）。

## 1. 契约声明与生成器同步

- [x] 1.1 先在 `f_redis/src/command/Command_test.cj` 增加失败用例：`UnavailableNodeCommand.delKeys(10, "k:*")` 与 `delKeys("k:*")` 均抛带 `host:port` 消息的 `UnavailableNodeException`；运行 `cjpm test` 确认因缺少 `delKeys` 编译失败（RED 证据）
- [x] 1.2 更新 `f_redis/scripts/gen_commands.py`：`command_root` 为 `Command` 生成 `delKeys(scanSize: Int64, pattern: String): Int64` 与默认实现 `delKeys(pattern: String): Int64 { delKeys(100000, pattern) }`；`unavailable_class` 生成抛 `UnavailableNodeException(peer)` 的 2 参实现；同步写入 `src/command/command.cj`、`src/command/unavailable.cj`，运行 `python scripts/gen_commands.py --check-cj`、`--check`、`--check-snapshot` 均通过，并确认 1.1 用例转绿

## 2. 单节点拓扑实现（SingleClient / ClientPool / MasterSlavePool）

- [x] 2.1 新增 `f_redis/src/client/SingleClient_delKeys_test.cj`：因 `client` 包反向依赖 `pool.TestFakeRedis` 会触发包循环依赖，测试内自带最小可编程假服务端 `MiniFakeRedis`；用 `Resp`/`SingleClient` 覆盖多页游标推进与 `DEL` 分批、**单次 `SCAN` 返回 2500 键时按 1000/1000/500 拆成 3 条 `DEL` 且无超上限 `DEL`**、空页但游标非 0 继续、首次空页不发 `DEL` 返回 0、`delKeys(pattern)` 使用 `COUNT 100000`、`MATCH` 透传、`scanSize <= 0` 抛 `RedisErrorException` 且不发命令；先确认测试失败（RED），再更新 `gen_commands.py` 的 `emit_client` 模板与 `src/client/single_client.cj`（类内 `public func delKeys`：私有常量 `DEL_KEYS_BATCH_SIZE = 1000`，循环 `this.scan` 并按上限切片调用 `this.del`），运行测试与 `SingleClient_test` 转绿
- [x] 2.2 新增 `f_redis/src/pool/ClientPool_delKeys_test.cj`：覆盖 `ClientPool.delKeys` 多页游标循环、`SCAN` 带 `MATCH`/`COUNT`、单页超上限键（如 2500）二次分批 `DEL`、非空批 `DEL`、返回值累加、非法 `scanSize` 抛错；先确认 RED，再在 `f_redis/src/pool/client_pool.cj` 实现类内 `public func delKeys`（借一条连接，按私有上限 1000 切片循环调用 `SingleClient.scan`/`del`，成功 `releaseClient`、异常 `releaseClientAfterFailure`），运行该测试与 `ClientPoolRegular_test`/`ClientPoolBlocking_test` 转绿
- [x] 2.3 新增 `f_redis/src/pool/MasterSlavePool_delKeys_test.cj`：master/replica 两个假服务端验证 `SCAN`/`DEL` 只发往 active 主、单页超上限键分批 `DEL` 且每批 `markWriteKeys(batch)`、多批删除汇总、从节点不参与、被删键在同线程 `hasPendingWrite` 为真且后续读取走主；先确认 RED，再在 `f_redis/src/pool/master_slave_pool.cj` 实现类内 `public func delKeys`（`borrow()` 取 active 主连接，按私有上限 1000 切片循环扫描删除、每批成功后 `markWriteKeys(batch)`、成功 `release`/失败 `releaseAfterFailure`），运行该测试与 `MasterSlavePool_test`/`MasterSlaveReadSplit_test` 转绿
- [x] 2.4 同步该组文档：`f_redis/docs/02-命令接口规范.md` §4.4 增加 `Command.delKeys` 例外说明（614 命令覆盖计数不变），`f_redis/docs/04-连接池设计.md` 增加单节点 `delKeys` 小节（含页内按键数上限 1000 二次分批 `DEL`、禁止整页一次删除），`f_redis/README.md` 与 `README_en.md` 增加两个签名、单节点语义与可编译示例；核对文档签名/示例与源码一致

## 3. 多节点、哨兵与集群实现

- [x] 3.1 新增 `f_redis/src/pool/MultiPool_delKeys_test.cj`：两个主节点假服务端覆盖逐主 `SCAN`/`DEL` 与返回值求和、主节点字典序、单主单页返回超上限键时其 `DEL` 仍按上限分批、单主失败时另一主仍被尝试且最终抛含失败节点信息的 `BroadcastException`、已摘除节点不参与；先确认 RED，再在 `f_redis/src/pool/multi_pool.cj` 实现类内 `public func delKeys`（快照+字典序遍历、逐主调用 `ClientPool.delKeys`、失败聚合），运行该测试与 `MultiPool_test`/`MultiPoolCommand_test` 转绿
- [x] 3.2 新增 `f_redis/src/pool/MultiMasterSlavePool_delKeys_test.cj`：两个分片（含从节点）覆盖逐主汇总、从节点不参与 `SCAN`/`DEL`、单分片失败聚合；先确认 RED，再在 `f_redis/src/pool/multi_master_slave_pool.cj` 实现类内 `public func delKeys`（`snapshotShards`+字典序遍历、调用各 `MasterSlavePool.delKeys`、失败聚合），运行该测试与 `MultiMasterSlavePool_test` 转绿
- [x] 3.3 新增/扩展哨兵测试（`f_redis/src/sentinel/SentinelClient_delKeys_test.cj`、`f_redis/src/facade/FacadeDelKeys_test.cj`）：动态哨兵发现单主后 `delKeys`；多主/多分片拓扑逐主汇总；哨兵上报不可达主地址时进入占位态并抛带 `host:port` 的 `UnavailableNodeException`；`Redis.sentinel(shards)` 返回的 `StaticSentinelClient` 分别包装单节点/多主池时委派删除（另一占位异常契约由 `Command_test` 覆盖）；先确认 RED，再在 `src/sentinel/sentinel_client.cj` 增加类内 `public func delKeys`（`shard().delKeys(scanSize, pattern)`），并更新 `gen_commands.py` 的 `emit_static_sentinel` 与 `src/sentinel/static_sentinel_client.cj`（`doExecute({ shard: Command => shard.delKeys(scanSize, pattern) })`），运行相关哨兵/门面测试转绿
- [x] 3.4 新增 `f_redis/src/cluster/ClusterClient_delKeys_test.cj`：`CLUSTER SLOTS` 返回两个主节点、此前仅路由过一个节点时 `cluster.delKeys` 仍覆盖两主并求和；单主失败时另一主仍被处理并抛 `BroadcastException`；页内跨槽键按槽分组删除不触发 `CROSSSLOT`；`cluster.scan(...)` 仍抛 `RedisErrorException`；先确认 RED，再在 `cluster/cluster_client_command.cj` 的 `extend ClusterClient <: Command` 实现 `delKeys`（`masterNodes()` 槽表全部主节点逐节点 `SCAN`，页内键按 `slotOf` 分组、组内按 1000 键/批经 `doExecuteSlot` 路由删除、失败聚合），运行该测试与 `ClusterClient_test` 转绿
- [x] 3.5 同步该组文档：`f_redis/docs/04-连接池设计.md` 多节点 `delKeys` 遍历/失败/节点集与 `DEL` 计数口径（单页键按上限 1000 分批删除、多主继承单节点语义）、`f_redis/docs/05-Sentinel设计.md` 哨兵委派说明，`f_redis/docs/06-Cluster设计.md` 槽表全部主节点与懒建池说明，`f_redis/README.md`/`README_en.md` 完整能力表与示例；核对文档与源码一致

## 4. 回归与验收

- [x] 4.1 运行生成器三项校验 `python scripts/gen_commands.py --check`、`--check-cj`、`--check-snapshot` 全部通过，核对 `src/command` 与模板一致且未意外运行 `--emit-all` 覆盖既有手改
- [x] 4.2 在 WSL 中运行 `f_redis` 全量 `cjpm test` 全绿（含全部既有用例）；记录实际执行结果，既有失败也如实报告
- [x] 4.3 同步 `f_redis/scripts/README.md`（生成器输出 `delKeys`、22 分类接口 614 方法不变、`Command` 另含 2 个 `delKeys` 重载）；核对 `README.md`/`README_en.md`、`docs/02`、`docs/04`、`docs/05`、`docs/06` 与实现无漂移（含页内键按上限 1000 分批 `DEL` 的说明）；运行 `openspec validate del-keys --strict` 通过，并确认 `f_redis/doc/spec/delKeys/` 四件套副本与 `openspec/changes/del-keys/` 同步
- [x] 4.4 冒烟：若环境有可用 Redis（本机 WSL 或容器），按既有 `f_redis/src/integration/RealRedisSmoke_test.cj` / `scripts/smoke_real_redis.sh` 补 `delKeys` 真实冒烟并运行通过；无 Redis 时在交付说明记录未执行原因，不伪造结果

- [x] 4.5 扩展真实 Redis 8.12.0 冒烟并修复集群 `delKeys` 跨槽缺陷：在 `scripts/smoke_real_redis.sh` 增加 Sentinel 多主（secondmaster=6395）、Sentinel 主从切换专用组（6306/6307 + 26391）与集群失败转移专用组（7200-7205）；`RealRedisSmoke_test.cj` 覆盖常用命令、`sentinelMultiMasterReal`、`sentinelFailoverReal`、`clusterFailoverReal`；实测发现集群 `delKeys` 把节点级 `SCAN` 返回的跨槽页键一次性多键 `DEL` 触发 `CROSSSLOT`，改为按槽分组经 `doExecuteSlot` 删除并补假服务端回归用例；运行 `scripts/smoke_real_redis.sh` 全绿

## Workflow follow-up

- 用户评审 design.md 与 tasks.md（评审门禁）；反馈用 `opsx:update` 折回产物并保持一致，用户明确确认前不进入 apply。
- 步骤 4 `opsx:apply` 按本 tasks 逐任务 TDD 实施并勾选；跑绿才勾。
- 步骤 5 运行 `opsx:verify`（或回退 `openspec validate del-keys --strict` + 三对齐）并完成全量回归/冒烟门禁，CRITICAL 清零。
- 步骤 6 `opsx:archive` 后，以最终版覆盖更新 `f_redis/doc/spec/delKeys/`（proposal/design/tasks 与 specs delta）。
- 交付：按仓库流程提交/推送/建 tag（若用户要求）；本变更默认不改版本号，升版按发布流程另行处理。
