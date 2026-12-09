# 门面 API 设计（`fountain::f_redis.Redis`）

## 1. 定位

`Redis` 是**根包内的门面/工厂**：把所有"建客户端"的知识收在一处，业务侧不再直接 new `SinglePool`/`ClusterClient`，也不再关心每种拓扑该配哪些参数。

```cangjie
package fountain::f_redis

public class Redis {
    public init(
        poolOptions!: PoolOptions = PoolOptions(),          // 普通池全部参数（init/min/max/idle/borrow/checkOn*）
        blockingMaxSize!: Int64 = 4,                        // 阻塞池上限
        blockingBorrowTimeout!: Duration = Duration.Zero,   // 阻塞池借出超时
        retryOnWrite!: Bool = false,                        // 六个入口统一透传
        kickUnavailable!: Bool = false,                     // 多主场景：主不可用时是否摘出路由（见 05 文档 7 节）
        user!: ?String = None,                              // ACL 用户名（6.0+）
        password!: ?String = None,                          // 密码
        db!: Int64 = 0,                                     // 逻辑库
        clientName!: ?String = None,                        // CLIENT SETNAME
        connectTimeout!: Duration = 3 * Duration.second,
        commandTimeout!: Duration = 30 * Duration.second
    )
}
```

`kickUnavailable` 只对多主场景生效（`multi(Array<MasterSlaves>)`、`sentinel(...)` 且拓扑为多主），单主场景下门面会忽略它并在日志中提示一次（与 05 文档 7 节一致）：`true` 表示主不可用立即摘出环、由剩余主承接（可能错位），`false` 表示保留路由位置、命令直接失败（宁可失败不要错位）。

门面实例是**不可变配置 + 纯工厂**：`Redis` 自己不持有任何连接，调用工厂方法时才建连接池。同一个 `Redis` 实例可被多线程共享（无状态）；但它**不缓存**已创建的客户端——同一地址调两次 `single()` 会得到两个独立连接池，调用方应自行持有返回值。

## 2. 工厂方法

| 方法 | 返回 | 拓扑 | 建了什么 |
| --- | --- | --- | --- |
| `single(host, port)` | `SinglePool` | 单节点，无从 | `Pool<SingleClient>` |
| `multi(masters: Array<(String, UInt16)>)` | `MultiPool` | N 主，无从（N≥1） | 每主一个 `SinglePool` + 一致性哈希环 |
| `multi(masters: Array<MasterSlaves>)` | `MultiMasterSlavePool` | N 主，N 从（N≥0） | 每主一个 `MasterSlavePool` + 哈希环 |
| `sentinel(sentinels: Array<(String, UInt16)>)` | `SentinelClient` | Sentinel 动态拓扑 | 控制连接 + 按 CREATION 结果建池 |
| `sentinel(sentinels: Array<MasterSlaves>)` | `SentinelClient` | **静态拓扑模式** | 不连 Sentinel，直接按给定主从关系建池（见 §4） |
| `cluster(clusters: Array<(String, UInt16)>)` | `ClusterClient` | 集群（按种子节点发现） | 槽表 + 每主一个池 |
| `cluster(clusters: Array<MasterSlaves>)` | `ClusterClient` | 集群（**静态槽位未知**，见 §5） | 同上，但拓扑由入参固定 |

签名（与草案一致，仅修正两处笔误，见 §6）：

```cangjie
public func single(host: String, port: UInt16): SinglePool
public func multi(masters: Array<(String, UInt16)>): MultiPool
public func multi(masters: Array<MasterSlaves>): MultiMasterSlavePool
public func sentinel(sentinels: Array<(String, UInt16)>): SentinelClient
public func sentinel(sentinels: Array<MasterSlaves>): SentinelClient
public func cluster(clusters: Array<(String, UInt16)>): ClusterClient
public func cluster(clusters: Array<MasterSlaves>): ClusterClient
```

`Redis` 内部把 `poolOptions`/`blockingMaxSize`/`blockingBorrowTimeout`/`retryOnWrite`/`user`/`password`/`db`/`clientName` 组装成 `EndpointConfig` 与各池参数，原样下传；调用方无需逐个透传（约束 C11 的传播规则由门面统一执行）。

## 3. `MasterSlaves`

```cangjie
package fountain::f_redis

public struct MasterSlaves {
    public MasterSlaves(
        let host: String,
        let port: UInt16,
        slaves: Array<(String, UInt16)>
    )
}
```

- 语义：**一个主 + N 个从（N≥0）**；`slaves` 为空数组等价于"单主无从"。
- 为什么是 `struct`：纯值语义、可拷贝、可作 `Array` 元素与 `HashMap` 键的一部分；不含连接，构造成本为零。
- 从节点顺序有意义：`masterAlive == false` 时按数组顺序逐个尝试（约束 C12），顺序由调用方决定，门面不排序。

## 4. `sentinel(Array<MasterSlaves>)`：静态拓扑模式

语义裁定：入参不给 Sentinel 地址，而是**已知主从拓扑**，因此**不建立 Sentinel 控制连接**，直接按给定拓扑走一次 `CREATION`（05 文档 5 节），随后：

- 仍然返回 `SentinelClient`（对外类型一致），其 `pool` 里装的是 CREATION 出来的池；
- 支持 `switchMaster` 等手动干预（与动态模式相同），但**不监听**拓扑事件；
- 用途：Sentinel 不可用时的降级、单元测试、主从关系由配置中心下发的场景。

如果后续需要"已知主从 + 仍监听 Sentinel"，应当用 `sentinel(Array<(String, UInt16)>)` 传 Sentinel 地址，二者不要混用。

## 5. `cluster(Array<MasterSlaves>)`：静态拓扑的边界

集群的槽位分配**只有服务端知道**（`CLUSTER SLOTS`），门面拿不到槽区间，因此：

- `cluster(Array<MasterSlaves>)` 只把"每个主及其从"作为**节点池集合**（每主一个 `MasterSlavePool`），槽表仍必须从服务端拉取；
- 若这些主之间没有真正的集群关系，槽表拉取会失败——此时它退化为"多主 + 从、按 murmur 环路由"，应当改用 `multi(Array<MasterSlaves>)`；
- 因此该方法定位为：**伪集群/测试环境**（单主无从、单主 N 从，槽表恒为 `0..16383` 一段）与"已知节点集合、仍从服务端取槽"的场景。

## 6. 与草案签名的两处差异（勘误）

| 草案 | 本文档 | 原因 |
| --- | --- | --- |
| `multi(masters: Array<MasetrSlaves>): MultiPool` | `multi(masters: Array<MasterSlaves>): MultiMasterSlavePool` | ① `MasetrSlaves` 是 `MasterSlaves` 的拼写错误；② 带从节点的主集合必须产出 `MultiMasterSlavePool`，返回 `MultiPool` 会**丢弃全部从节点信息**（读降级、`switchMaster` 全部失效） |
| `cluster(clusters: Array<MasterSlave>)` | `cluster(clusters: Array<MasterSlaves>)` | `MasterSlave` 与 `MasterSlaves` 混用同一个概念；1 主 1 从用 `MasterSlaves(slaves: [一个元素])` 表达即可，无需第二个类型 |

## 7. 使用示例

```cangjie
let redis = Redis(
    poolOptions: PoolOptions(maxSize: 32, borrowTimeout: 10 * Duration.millisecond),
    retryOnWrite: true,
    password: Some("secret")
)

// 单节点
let single = redis.single("10.0.0.1", 6379)
single.set("k", "v")

// 多主 + 从（一致性哈希环）
let ring = redis.multi([
    MasterSlaves("10.0.0.1", 6379, [("10.0.0.2", 6379), ("10.0.0.3", 6379)]),
    MasterSlaves("10.0.0.4", 6379, [])
])
ring.get("user:1")

// Sentinel（动态）
let sentinel = redis.sentinel([("10.0.0.9", 26379)])
// Sentinel（静态拓扑，测试用）
let staticTopology = redis.sentinel([MasterSlaves("127.0.0.1", 6379, [("127.0.0.1", 6380)])])
```

## 8. 生命周期

- 工厂方法返回的每个对象都是 `Resource`：`close()` 幂等，关闭其内部全部池与连接。
- `Redis` 实例本身**没有 `close()`**：它不持资源；释放资源只需 `close()` 各工厂产物。
- 同一 `Redis` 实例创建的多个客户端互不共享连接；需要共享时复用同一个返回值（引用计数由调用方负责）。
