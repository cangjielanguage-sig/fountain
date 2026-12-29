# Design

## Context

`f_redis` 已有 `EndpointConfig`、`facade.Redis` 静态工厂、四类池与 `ClusterClient`/`SentinelClient`，但：

- `f_redis/cjpm.toml` 尚未依赖 `fountain::f_config`，模块内没有配置读取层；
- 门面工厂只接受普通池参数，`kickUnavailable`/sentinel 的 `periodicRefreshInterval` 已是扁平参数，`debounceWindow` 与 cluster 的刷新周期未在门面暴露；
- `ClientPool` 的私有 `blockingPool()` 把阻塞池参数写死为 `0/0/4/100ms/false/true/true`，上层池只能透传普通池参数；
- `MasterSlavePool`、`MultiPool`、`MultiMasterSlavePool`、`ClusterClient`、`SentinelClient` 在构造、懒建、恢复/刷新时多次调用 `ClientPool.regular` 或下层池构造，阻塞池配置需要在这些路径全部贯通。

推论：新增配置读取层与阻塞池值对象，改造调用链；所有新增参数带默认值，默认行为必须与当前实现逐项一致。

## Goals / Non-Goals

**Goals:**

- `RedisConfig` 实时读取 `f_config` 的 27 个 `redis*` 键并给出稳定默认值/错误语义；
- `Redis.command` 成为配置驱动的一步式入口，每次访问新建客户端；
- 池链与门面工厂支持独立阻塞池配置，默认值保持不变且在所有创建/重建路径生效。

**Non-Goals:**

- 不支持 `masterSlave`/`multiMasterSlave` 作为 `redisMode` 取值（配置模式仍为 `single|multi|sentinel|cluster`）；
- 不为订阅连接（`Subscription`/`MultiSubscription`）增加池配置；
- 不支持 TLS；
- 不引入配置热更新回调（每次访问/新建客户端时读取最新配置）。

## Decisions

### 1. `RedisConfig` 采用静态属性门面，每次访问实时读 `f_config`

参照 `HttpConfig`/`MQClientConfig` 风格，`fountain::f_redis.config.RedisConfig` 为无实例静态类：每个公开属性 `get()` 直接调用 `Config.getString`/`Config.getValue`/`Config.getDuration` 并做缺省与校验，不缓存结果。这样 `Config.set`/`Config.remove` 后下次访问立即生效，也避免模块级缓存与测试全局状态冲突。

配置项与公开属性：

| 配置键 | 属性 | 默认值 | 解析/校验 |
| --- | --- | --- | --- |
| `redisMode` | `mode: String` | `"single"` | 去空白转小写；仅接受 `single/multi/sentinel/cluster`，其他抛 `RedisErrorException`（含键名与值） |
| `redisHost` | `hosts: Array<(String, UInt16)>` | `[("127.0.0.1", 6379)]` | 逗号分隔、去空白、去空段；每项经现有 `parseNodeAddress` 解析，支持 `[IPv6]:port`；非法项抛 `RedisErrorException`（含键名与项）；全空按未配置处理 |
| `redisAuth` | `auth: ?String` | `None` | 空串视为 `None` |
| `redisUser` | `user: ?String` | `None` | 空串视为 `None` |
| `redisMasterName` | `masterName: ?String` | `None` | 空串视为 `None` |
| `redisDb` | `db: Int64` | `0` | Int64 解析；非法或负数回落 0 |
| `redisClientName` | `clientName: ?String` | `None` | 空串视为 `None` |
| `redisConnectTimeout` | `connectTimeout: Duration` | `3s`（`EndpointConfig` 现有默认） | Duration 文本解析；非法或负值回落默认 |
| `redisKickUnavailable` | `kickUnavailable: Bool` | `false` | 接受 `true/false/1/0`（忽略大小写与空白）；非法回落默认 |
| `redisPeriodicRefreshInterval` | `periodicRefreshInterval: Duration` | `30s`（哨兵现有默认） | 同上 |
| `redisDebounceWindow` | `debounceWindow: Duration` | `1s`（`SentinelClient` 现有默认） | 同上 |
| `redisRegular*`（8 项） | `regularInitSize: Int64` 等 8 个属性 | `5 / 5 / 64 / Duration.Max / Some(30s) / false / true / false` | 尺寸 `< 0`、`maxSize <= 0`、时长非法/负值、布尔非法均回落默认 |
| `redisBlocking*`（8 项） | `blockingInitSize: Int64` 等 8 个属性 | `0 / 0 / 4 / 100ms / Some(30s) / false / true / true` | 同上 |

说明：需求原文写「普通池 9 项」「阻塞池 9 项」，但枚举的名称与默认值均为 8 项（`InitSize/MinSize/MaxSize/BorrowTimeout/CommandTimeout/CheckOnCreation/CheckOnBorrowing/CheckOnReturning`）。本设计按枚举的 8 项实现，不臆造第 9 项；如后续确实新增第 9 项，可按同一模式补齐。

时长配置采用 `Duration` 文本（如 `30s`、`100ms`、`1m`），直接复用 `f_config.Config.getDuration`/`Duration.tryParse`；`Duration.Max` 作为 `redisRegularBorrowTimeout` 的默认值仅在未配置/非法时出现，有限借出超时通过配置文本表达。`CommandTimeout` 属性类型为 `?Duration`，默认 `Some(30s)`，与门面现有 `commandTimeout` 参数类型一致。

替代方案：引入枚举类型表示 `mode`（类型更强）——但与 `f_config` 文本读取、文档表格和错误消息对照更繁琐，且现有模块配置均以字符串/值属性形式暴露；保留 `String` 并在读取时校验。

### 2. 用 `BlockingPoolOptions` 值对象承载阻塞池参数

新增 `fountain::f_redis.config.BlockingPoolOptions`，字段：

- `initSize: Int64 = 0`
- `minSize: Int64 = 0`
- `maxSize: Int64 = 4`
- `borrowTimeout: Duration = 100ms`
- `commandTimeout: ?Duration = None`
- `checkOnCreation: Bool = false`
- `checkOnBorrowing: Bool = true`
- `checkOnReturning: Bool = true`

`commandTimeout = None` 的语义是**继承所属池普通连接的命令超时**：`ClientPool` 创建阻塞连接时使用 `options.commandTimeout ?? this.commandTimeout`。这保证直接构造池的既有调用方（普通池 `commandTimeout` 可能为 `None` 或自定义值）在默认阻塞池选项下行为完全不变；门面默认普通池命令超时为 `Some(30s)`，因此默认阻塞连接仍为 `30s`，与配置默认一致。`RedisConfig.blocking*` 读取出的 `commandTimeout` 默认 `Some(30s)`，构造 `BlockingPoolOptions` 时显式传入。

替代方案：在每个池/门面构造器上平铺 8 个 `blocking*` 命名参数。需要跨 6 个类与多层内部构造反复传递 8 个字段，极易漏传或默认值漂移；值对象把默认值与透传收敛为一处。与现有 `GroupOptions` 的取向一致，但池形态参数与组级行为开关职责不同，故单独建类型。

### 3. 池链逐层透传 `BlockingPoolOptions`

所有相关公开入口新增 `blocking!: ?BlockingPoolOptions = None`（`None` 等价默认对象），并在类内保存为一个字段：

- `ClientPool`：私有 `init` 保存 `blockingOptions`；`regular(...)` 接受 `blocking`；`blockingPool()` 用其 `initSize/minSize/maxSize/borrowTimeout/commandTimeout/checkOn*` 构建 `Pool<SingleClient>`。`maxWaiting` 与普通池一致：`borrowTimeout == Duration.Max` 时上限 `30s`，否则使用该超时；`borrowBlocking` 的 `get(timeout: options.borrowTimeout)` 与耗尽异常消息使用配置的 `maxSize`/`borrowTimeout`，不再硬编码 `4/100ms`。懒创建、归还、失败销毁与关闭清理逻辑不变。
- `MasterSlavePool`：构造器接受 `blocking`，保存并在主动节点池、`buildPool`（从节点懒建池）、`switchActive` 重建池时传入 `ClientPool.regular`。
- `MultiPool`：构造器接受 `blocking`，保存并在 `addNode`/`buildNodePool`（恢复重建）传入 `ClientPool.regular`。
- `MultiMasterSlavePool`：构造器接受 `blocking`，保存并在 `addShard`/`buildShardPool` 传入 `MasterSlavePool`。
- `ClusterClient`：构造器接受 `blocking`，保存并在 `poolForNode` 创建 `ClientPool`/`MasterSlavePool` 时传入；槽表刷新后按需建池同样走 `poolForNode`，保证新分片继承。
- `SentinelClient`：三个公开构造器接受 `blocking`，保存并在 `buildSingleShard`/`buildMultiShard` 创建 `ClientPool`/`MasterSlavePool`/`MultiPool`/`MultiMasterSlavePool` 时传入；拓扑重建复用同一字段。

替代方案：只改 `ClientPool`，由上层不传配置使用默认值——无法满足门面/配置驱动对多拓扑的独立阻塞池配置需求。

### 4. 门面工厂扩展与 `Redis.command`

`facade.Redis` 的所有构造池的静态工厂（`single`、`masterSlave`、`multi`、`multiMasterSlave`、`sentinel` 全重载、静态 `sentinel(shards)`、`cluster` 全重载）新增 `blocking!: ?BlockingPoolOptions = None` 并向下透传；`subscription`/`multiSubscription`/`broadcast` 不涉及池，不新增。

- 动态 `sentinel` 工厂新增 `debounceWindow!: Duration = 1 * Duration.second`，传给 `SentinelClient`；已有 `periodicRefreshInterval` 保持默认 `30s`。
- `cluster` 工厂新增 `periodicRefreshInterval!: ?Duration = Some(60 * Duration.second)`，传给 `ClusterClient(refreshInterval: ...)`，保持门面直接调用时现有 60s 默认行为不变。
- `Redis.command`：

```cangjie
public static prop command: Command {
    get() {
        // 每次访问重新读取 RedisConfig
        // 构造 EndpointConfig 列表（共享 user/password/db/clientName/connectTimeout）
        // 读取 regular 8 项与 blocking 8 项，组装 BlockingPoolOptions
        // 按 RedisConfig.mode 分派到 single / multi / sentinel / cluster 工厂
    }
}
```

- `single`：取 `hosts[0]`（首位之外忽略，README 明确说明）。
- `multi`：全部 host 作为主节点，传 `kickUnavailable`。
- `sentinel`：全部 host 作为 Sentinel 地址；`RedisConfig.masterName` 为 `None` 时抛 `RedisErrorException("redisMasterName is required when redisMode=sentinel")`；传 `periodicRefreshInterval`、`debounceWindow`、`kickUnavailable`、普通池与阻塞池参数。
- `cluster`：全部 host 作为种子；传 `periodicRefreshInterval: Some(RedisConfig.periodicRefreshInterval)`、`kickUnavailable`（按现有门面行为对集群忽略并一次性提示）与池参数。
- 每次访问都新建 `EndpointConfig` 与池/客户端，不保存任何静态客户端引用；配置变化在下一次访问生效。

### 5. 依赖与文档同步

- `f_redis/cjpm.toml` 增加相对路径依赖 `"fountain::f_config" = { path = "../f_config" }`。
- 更新 `f_redis/README.md`/`README_en.md`（配置键表、`Redis.command` 示例、阻塞池选项）、`doc/01-总体设计.md`（配置包/依赖）、`doc/04-连接池设计.md`（阻塞池独立配置与默认值、原「固定 maxSize=4/100ms/checkOnReturning=true」描述改为可由 `BlockingPoolOptions` 配置且默认值不变）、`doc/09-门面API设计.md`（工厂新参数与 `Redis.command`）。
- 按既有惯例把本变更四件套同步到 `f_redis/doc/spec/f-redis-config-facade/`。

## Risks / Trade-offs

- [漏传路径] 某处池创建未带 `blocking` 导致局部回到硬编码默认 → 在任务中逐一列出所有池创建/重建调用点，并为每层补自定义阻塞池行为测试。
- [`f_config` 全局状态污染测试] 测试通过 `Config.set/remove` 修改进程级配置 → 用例统一保存原值并在 `finally` 中 `set` 还原或 `remove`（键原本不存在时不能留下空串）。
- [阻塞池懒创建时机] `initSize > 0` 的阻塞池在首次阻塞借用时才建，预热发生在首次借用而非构造 → 保持懒创建语义，文档说明；配置默认 `initSize=0` 不受影响。
- [`single` 模式多主机] 只取首个地址可能掩盖配置错误 → 在 README/注释明确说明；模式检查仍拒绝未知 mode，地址解析仍拒绝非法项。
- [默认值漂移] 门面/pool 直连/RedisConfig 三处默认值可能不一致 → 统一由 `BlockingPoolOptions` 默认字段承载；`RedisConfig` 单测锁定 8+8 默认值；默认命令超时按「直连继承、配置显式 Some(30s)」分工在设计与文档中写清。
- [`ClusterClient` 刷新周期默认变化风险] `Redis.command` 默认把 30s 传给 cluster，而直接 `Redis.cluster` 仍默认 60s → 仅配置驱动入口采用 `redisPeriodicRefreshInterval` 默认 30s，门面直接调用默认值保持不变，避免破坏现有调用方。

## Migration Plan

纯增量变更，无数据迁移与破坏性变更：既有池/门面调用不传新参数时行为不变。回滚时移除 `RedisConfig`/`BlockingPoolOptions`/`Redis.command` 与新增命名参数，恢复 `ClientPool.blockingPool()` 的硬编码常量及 `f_config` 依赖即可。
