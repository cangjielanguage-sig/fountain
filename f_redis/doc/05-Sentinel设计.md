# Sentinel 模式设计

## 1. 目标

`SentinelClient` 从 Sentinel 集群获取主从拓扑，构造"恰好匹配当前拓扑"的 `Command` 实例，并持续监听拓扑变化，做到**配置不变、拓扑自适应**。

```cangjie
public class SentinelClient <: Command {
    private let dataPool: AtomicReference<Command>    // 当前生效的 Command（懒建）
    private let sentinels: Array<EndpointConfig>      // Sentinel 地址列表
    private let masterName: String                    // 被监视的 master 名称
    private let kickUnavailable: Bool                 // 仅多主场景生效
    public init(config: EndpointConfig, masterName: String,
                timeout!: ?Duration = None, kickUnavailable!: Bool = false,
                periodicRefreshInterval!: Duration = 30 * Duration.second,
                initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                borrowTimeout!: Duration = Duration.Max,
                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                checkOnReturning!: Bool = false)
}
```

## 2. 与 Sentinel 的交互面

只用只读子集 + 事件订阅，不做 Sentinel 运维：

| 用途 | 命令 | 返回结构 |
| --- | --- | --- |
| 当前主地址 | `SENTINEL get-master-addr-by-name <masterName>` | `[ip, port]` 或 `Null` |
| 从节点清单 | `SENTINEL replicas <masterName>` | 数组，每项为 map（`ip`、`port`、`flags`、`master-link-status`…） |
| 其它 Sentinel | `SENTINEL sentinels <masterName>` | 数组，每项为 map（`ip`、`port`、`flags`…） |
| 拓扑事件 | `SUBSCRIBE +switch-master` / `+sdown` / `-sdown` / `+slave` / `-slave` / `+sentinel` / `+odown` / `-odown` | 推送帧 |

事件格式（RESP 数组）：

| 事件 | 载荷 |
| --- | --- |
| `+switch-master` | `<masterName> <oldIp> <oldPort> <newIp> <newPort>` |
| `+sdown` / `-sdown` | `<instance-type> <name> <ip> <port>`，`instance-type ∈ {master, slave, sentinel}` |
| `+slave` / `-slave` | `<name> <ip> <port>` |
| `+sentinel` | `<name> <ip> <port>` |

## 3. 元数据模型

```cangjie
package fountain::f_redis.sentinel

public struct NodeInfo {
    public let host: String
    public let port: UInt16
    public let role: Role            // Master | Replica
    public let healthy: Bool         // 来自 flags（s_down / o_down / disconnected 视为 false）
    public let masterHost: String    // 从节点记录其主节点，用于配对
    public let masterPort: UInt16
}

public struct Topology {
    public let masters: ArrayList<NodeInfo>       // 每个 master 只出现一次
    public let replicasOf: HashMap<String, ArrayList<NodeInfo>>  // 'host:port' → 从节点
}
```

节点串统一用 `'${host}:${port}'` 作为键，与一致性哈希环的虚拟节点串前缀保持一致。

## 4. 初始化流程

1. 依次尝试 `sentinels` 列表中的每个 Sentinel，建立控制连接（**不含连接池**，单连接长活）。
2. 拉取一次全量拓扑：
   - `SENTINEL get-master-addr-by-name` 得主；
   - `SENTINEL replicas` 得该主的从；
   - 若配置了多个 `masterName`（多主场景），逐个重复；
   - 对每个主/从探活一次（建连 + `PING` + `ROLE` 校验角色），得到 `healthy`。
3. 按 `CREATION` 策略构造 `Command`，`pool.store(command)`。
4. 在控制连接上 `SUBSCRIBE` 事件；进入事件循环。

异常处理：

- 控制命令复用配置的 `timeout`（`sendSentinel` 透传 `Resp.execute` 超时），失败即关闭控制连接并轮转下一个 Sentinel 地址；无 `retryOnWrite`，数据面命令不做自动重试（见 04 文档 8.1）。
- 全部 Sentinel 不可达 → 抛 `ConnectionException`（启动失败，不做"空拓扑降级"，否则客户端会持有 `UnavailableNodeCommand` 而业务全然不知）。
- 拓扑拉取成功但没有任何健康节点 → 用 Sentinel 上报的 master 地址构造 `UnavailableNodeCommand(masterHost, masterPort)` 占位，控制连接继续监听（等拓扑恢复）；若连 master 地址都拿不到 → 抛启动异常，不构造占位（没有 `host:port` 的占位对象对排查毫无价值）。

## 5. `CREATION` 策略

| 主节点数 | 从节点数 | 构造 | 说明 |
| --- | --- | --- | --- |
| 1 | 0 | `SinglePool` | 单节点 |
| 1 | ≥1 | `MasterSlavePool` | 主从 |
| ≥2 | 0 | `MultiPool` | 一致性哈希环 |
| ≥2 | ≥1 | `MultiMasterSlavePool` | 主从 + 哈希环 |

决策只看"健康且被 Sentinel 认可"的节点；`s_down`/`o_down` 的节点不参与计数（否则一个瞬断就会把 `SinglePool` 误降级为 `UnavailableNodeCommand`）。计数的稳定性由**抖动抑制**保证：同一拓扑快照连续两次一致（间隔 ≥ 1 秒）才触发重建。

## 6. 状态迁移

统一记法：`T` = 当前池类型，`E` = 事件。

### 6.1 通用（任意 `T`）

| 事件 | 动作 |
| --- | --- |
| 发现新 master（`+switch-master` 且新地址不在现有集合） | 执行 `CREATION` 构造新 `Command` → `pool.store(new)` → 旧实例 `close()` |
| `+sdown master` 且该主不是集群内唯一主 | 见各池类型细则；**不**直接替换为 `UnavailableNodeCommand` |
| `+odown` | 同 `+sdown`，但提高日志级别（客观下线意味着多数 Sentinel 同意） |
| `+sentinel` / `-sentinel` | 仅更新 Sentinel 列表，不影响池 |
| 控制连接断开 | 指数退避重连（1s→2s→4s…上限 30s），重连成功后强制全量刷新拓扑 |

### 6.2 `SinglePool`

| 事件 | 动作 |
| --- | --- |
| 主 `host:port` 变化（`+switch-master`） | 新建 `SinglePool` 指向新主 → 替换 → 关闭旧池 |
| 主不可用（`+sdown master` / `+odown`） | 关闭旧池 → 替换为 `UnavailableNodeCommand` |
| 主恢复（`-sdown master`，地址未变） | 新建 `SinglePool` → 替换 `UnavailableNodeCommand` |

单节点无降级路径，`UnavailableNodeCommand` 期间的命令调用抛 `UnavailableNodeException` 是预期行为。

### 6.3 `MasterSlavePool`

| 事件 | 动作 |
| --- | --- |
| 主不可用 | `switchMaster(false)`；记录该主到 `unavailableMasters` |
| 主恢复 | `switchMaster(true)`；从 `unavailableMasters` 移除 |
| `+slave` / `-slave` | 增删 `MasterSlaveClient.slaves`。**需重建 `MasterSlavePool`**（`slaves` 在池项构造时固定），重建后替换并关闭旧池 |
| `+switch-master`（主地址变了） | 按 `CREATION` 重建（从节点归属也会整体变化） |

> 主从池**不**因主不可用而替换为 `UnavailableNodeCommand`：从节点仍可服务读命令（`masterAlive=false` 时降级）。这是与 `SinglePool` 的关键差异。

### 6.4 `MultiPool`

| 事件 | 动作 |
| --- | --- |
| 任一主不可用，`kickUnavailable == true` | 从环上摘除该主 → 用剩余主重建 `MultiPool` → 替换 → 关闭旧池 |
| 任一主不可用，`kickUnavailable == false` | 关闭该主的 `SinglePool`（**保留 `pools` 表项与环上虚拟节点**）；当**全部**主不可用 → 替换为 `UnavailableNodeCommand` |
| 主恢复 | 为该 `host:port` 新建 `SinglePool` 填回原表项；若当前是 `UnavailableNodeCommand` → 重建 `MultiPool` |
| 新主加入 | 生成 160 个虚拟节点入环 + 建池（增量，无需重建） |

保留关闭的池项而不是从环上删除，是为了让"恢复"只重建连接、不迁移键：键的路由在池关闭期间仍然指向同一节点，避免恢复瞬间的双重迁移。

### 6.5 `MultiMasterSlavePool`

| 事件 | 动作 |
| --- | --- |
| 任一主不可用 | `switchMaster(host, port, false)`；记录 |
| 不可用的主恢复 | `switchMaster(host, port, true)`；移除记录 |
| `+slave` / `-slave`（针对某主） | 重建该主的 `MasterSlavePool`，替换到环上同一 `host:port` |
| 新主 / 主地址变化 | 按 `CREATION` 处理（新增入环；地址变化视为旧主退役 + 新主加入） |

## 7. `kickUnavailable` 语义

- **只对多主场景生效**（`MultiPool`、`MultiMasterSlavePool`），单主场景该参数被忽略（构造时告警一次）。
- `true`：不可用的主**立即退出路由**，其键全部迁移到剩余主 → 适合"宁可迁移也不要失败"的场景，但会在故障期间引入最坏 `1/N` 的键错位（键在旧节点上仍存在，迁移后读不到）。
- `false`：保留路由位置，命令直接失败（`UnavailableNodeException`）→ 适合"宁可失败也不要错位"的场景。

两种取舍都改变不了 Redis 单节点数据不复制的事实，文档必须显式写明：**一致性哈希环不是分片方案，节点丢失即数据丢失**。

## 8. 线程模型与池替换

```
主线程/业务线程 ──> SentinelClient.pool.load() ──> Command 实例（无锁读）
                                              ▲
监听线程 ── 事件循环 ── 构造新 Command ── pool.store(new) ── 关闭旧 Command
```

- 业务路径对 `AtomicReference` 做一次 `load()` + 一次调用，**不加锁**。
- 替换时旧实例不立即销毁：新实例 `store` 成功后再 `close()` 旧实例；旧实例的 `close()` 只关闭自己的池，已借出的连接由池的 `awaitTermination` 收敛。
- 事件处理串行化：单监听线程顺序处理，避免两个事件并发重建导致泄漏。控制连接断开期间用全量刷新补齐漏掉的事件。

## 9. 与草案的差异

| 项 | 草案 | 本设计 | 理由 |
| --- | --- | --- | --- |
| `MultiMasterSlavePool` 主恢复 | `switchMaster(host, port, false)` | `switchMaster(host, port, true)` | 已按 07 文档 P4 勘误定案：恢复可用必须传 `true`，否则永远停在不可用 |
| `+slave`/`-slave` 处理 | 未明确 | 重建对应的 `MasterSlavePool` | `slaves` 列表在池项构造时固定，无法原地增删 |
| 初始化失败 | 未明确 | 全 Sentinel 不可达即抛异常 | 避免静默持有 `UnavailableNodeCommand` |

## 10. 待确认

- Sentinel 控制连接是否需要 `AUTH`（Redis 6+ 的 `requirepass` 与 `sentinel auth-user`）——建议复用主节点的用户名/密码配置。
- 多 `masterName` 的配置粒度：单个 `SentinelClient` 监视多个 master 名称，还是每个名称一个实例？建议后者（实例语义更清晰）。
- 事件去抖窗口（本文取 1 秒）是否可配置。


## 补充说明（审查修复）

- Sentinel 控制命令（`SENTINEL ...`）透传配置 `timeout`，不再无限阻塞。
- 事件监听线程除订阅拓扑事件外，按 `periodicRefreshInterval`（默认 30s）执行定期全量刷新；重连指数退避仅在连接稳定超过 2s 后重置。
- 多主拓扑中主与从均不可达的分片在 `kickUnavailable=false` 时保留哈希环位置并标记不可用，命中该分片命令失败而不迁键；`kickUnavailable=true` 时才摘环。
- 单分片降级为 `ClientPool` 时同步 `activeAddr`，手动 `markUnavailable`/`isUnavailable` 可用；`syncMaster` 仅在拓扑签名变化时重建多主池。

## 补充说明（delKeys）

- `SentinelClient.delKeys(scanSize, pattern)`：`scanSize <= 0` 先抛 `RedisErrorException`；否则通过 `shard()` 取当前发现的数据池委派 `delKeys`——单主/主从池走 `SCAN` 游标循环（页内按键数上限 1000 分批 `DEL`），多主/多分片拓扑逐主汇总；数据池为 `UnavailableNodeCommand` 占位时抛 `UnavailableNodeException`。
- `delKeys(pattern)` 由 `Command` 接口默认实现调用 `delKeys(100000, pattern)`，`SentinelClient` 无需重复实现。

## 补充说明（getObjectFromJson）

- `getObjectFromJson<T>` 六个方法由 `Command` 默认实现提供，`SentinelClient` 与 `StaticSentinelClient` 无需重复实现：动态哨兵通过 `shard()`、静态哨兵通过 `doExecute` 把调用的底层命令路由到当前内部数据池，JSON 插件优先/字符串回退、TTL 与 supplier 语义在所有单主/多主/多主多从内部池上一致。JSON 命令能力探测状态 `hasJsonCmd`（`0` 未判定、`1` 支持、`2` 不支持）为模块级进程共享，经 `AtomicInt8` CAS 收敛；哨兵委派到任一内部池的默认方法都复用同一缓存结果，已判定后不再探测，状态 `2` 不再发送 `JSON.*` 命令。
- 数据池为 `UnavailableNodeCommand` 占位时，六个重载均抛带 `host:port` 的 `UnavailableNodeException`，`supplier` 不被调用。
