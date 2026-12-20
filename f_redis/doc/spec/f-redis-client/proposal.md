# Proposal

## Why

fountain 目前没有 Redis 客户端：业务接入 Redis 只能引第三方库，或在下游项目里手写 RESP 编解码与连接管理。需求已明确且设计文档已定稿（`f_redis/docs/`，22 个分类接口、599 条命令、P1~P20 全部定案），需要把设计固化成可评审、可验收的规格与任务，再进入实现，避免边写边改导致接口返工。

## What Changes

- 新建模块 `f_redis`（`fountain::f_redis`，`output-type = "dynamic"`），依赖 `f_base`、`f_exception`、`f_log`、`f_pool`、`f_util`、`f_data`（全部相对路径），并登记进 `.modules` 的 `[include]`。
- 新增协议包 `fountain::f_redis.resp`：RESP2/RESP3 编解码、`HELLO` 握手协商、pipeline、推送帧分发，以及订阅类型 `Subscription`/`MultiSubscription`/`PubSubMessage`；协议实现仅以 `protected class Resp` 开放。
- 新增命令层 `fountain::f_redis.command`：`Command` 组合根（`<: Resource & 22 个分类接口`）、22 个分类接口（共 599 条命令，逐参数展开）、`UnavailableNodeCommand`。
- 新增池层 `fountain::f_redis.pool`：`ClientPool`、`MasterSlavePool`、`MultiPool`、`MultiMasterSlavePool`、`KeyIterator`（含阻塞命令独立池）。
- 新增客户端层 `fountain::f_redis.client`：`SingleClient`（一条连接的命令门面）。
- 新增集群路由 `fountain::f_redis.cluster`：CRC16 槽表、`ClusterClient`、`MOVED`/`ASK` 处理与整表原子替换；`fountain::f_redis.sentinel` 提供 `SentinelClient`。
- 新增门面 `fountain::f_redis.facade.Redis` 与 `MasterSlaves`：静态工厂一次构造六种拓扑。
- 新增订阅支持（位于 `fountain::f_redis.resp`）：`Subscription`/`MultiSubscription`/`PubSubMessage`（`payload: String`），独立连接不入池。
- 约束（来自设计文档的 P1~P20 / C1~C22）：连接池只用 `f_pool`；一致性哈希用 `f_util.murmurHash`（完整 128 位）；集群槽位用 `f_util.Crc16.xmodem`；无键命令广播全部节点；阻塞命令走独立池（`initSize = minSize = 0`）；普通命令方法只暴露仓颉类型（`RedisValue` 仅内部；`Reply` 仅作为 `rawExecute`/`rawExecuteBytes` 原始逃生口返回类型）；命令参数逐参数展开，禁用 `args: Array<String>`（20 个容器命令除外）；全部异常继承 `f_base.BaseException`；**不支持 TLS**。

## Capabilities

### New Capabilities

- `f-redis/resp-protocol`: RESP2/RESP3 线格式解码与编码、握手与协议协商、pipeline、推送帧分发、连接级错误分类
- `f-redis/command-api`: 22 类命令接口与 599 条命令的签名契约（参数逐项展开、返回仓颉类型）、`Command` 组合根、无可用节点占位命令
- `f-redis/connection-pooling`: 四类连接池的复用/借还/健康检查语义、一致性哈希环、阻塞池、订阅连接、超时与错误语义（**不做自动重试**，见 design §15.4）
- `f-redis/sentinel-topology`: 从 Sentinel 获取主从拓扑、按拓扑选择池、拓扑变更时的状态迁移与池替换
- `f-redis/cluster-routing`: 槽表构建与查询、`MOVED`/`ASK` 重定向、四种集群拓扑的池组织
- `f-redis/facade`: 门面 `Redis` 与 `MasterSlaves` 的构造契约

### Modified Capabilities

（无：`f_redis` 是全新模块，不修改既有 capability 的需求。）

## Impact

- **新增代码**：`f_redis/` 整模块（`src/` 约 30 个包文件 + 22 个接口文件 + 测试）。
- **仓库登记**：`.modules` 的 `[include]` 追加 `f_redis`（已随设计文档提交）；根 `cjpm.toml` 不引用（与 `f_store`/`f_uring` 一致，单独构建）。
- **依赖**：`f_pool`（连接池）、`f_util`（CRC16/murmurHash）、`f_data`（`JsonValue`）、`f_base`/`f_exception`/`f_log`。
- **公开 API**：全部新增，无兼容性破坏（模块此前不存在）。
- **文档**：`f_redis/README.md` / `README_en.md`（中英成对）、`f_redis/docs/` 已有设计文档、本变更的四件套副本落盘 `f_redis/doc/spec/f-redis-client/`。
- **测试**：单元测试（协议编解码、槽位/虚拟节点、参数展开校验）+ 集成测试（对真实/容器化 Redis 验证命令与拓扑）。
- **不影响**：其它模块与聚合根包 `fountain` 的 shim（已冻结）。
