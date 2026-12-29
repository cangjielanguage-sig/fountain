# 集群模式设计

## 1. 槽位基础

| 项 | 值 |
| --- | --- |
| 槽数 | `16384`（`0..16383`） |
| 键 → 槽 | `CRC16-XMODEM(key) mod 16384` |
| hash tag | 键含 `{...}` 时只对第一个 `{}` 内的内容求槽；`{}`、`}{` 等空/不闭合形式按整键计算 |

**CRC16 必须复用 `fountain::f_util` 的实现，禁止在 `f_redis` 内另写一份。**

| 项 | 值 |
| --- | --- |
| 来源包 | `fountain::f_util`（`cjpm.toml` 已声明，`{path = "../f_util"}`） |
| 类型 | `Crc16`（`public class`，静态实例 `Crc16.xmodem`） |
| 算法口径 | CRC-16/**XMODEM**：`poly = 0x1021`、`init = 0x0000`、不反射（`refin = refout = false`）、`xorout = 0x0000`，检查值 `0x31C3` |
| 调用 | `Crc16.xmodem.compute(key): UInt16`；需要增量计算时用 `initRegister()` / `update(crc, data)` / `finish(crc)` |

```cangjie
package fountain::f_redis.cluster

import fountain::f_util.*

public func slotOf(key: Array<Byte>): Int64 {
    // 1) 定位第一个 '{'；若其后存在 '}' 且区间非空 → 只哈希该子串
    let crc = Crc16.xmodem.compute(tagOf(key))     // 返回 UInt16
    Int64(crc & 0x3FFF)                            // 等价于 % 16384（槽数为 2 的幂）
}
```

**两个坑，编码时必须避开：**

1. `f_util` 的**顶层函数 `crc16(...)` 是 CRC-16/MODBUS**（`init = 0xFFFF`、反射）。用它算槽位会得到完全错误的结果。集群槽位只认 `Crc16.xmodem`。
2. `f_util` 里还有 `Crc16.ccittFalse`（`init = 0xFFFF`）、`genibus`、`gsm` 等同族变体，只有 `init = 0x0000` 的 `xmodem` 与 Redis 一致。

单元测试基线（固定向量，可直接用于 `slotOf` 的断言）：

| 输入 | `Crc16.xmodem.compute` | `slotOf` |
| --- | --- | --- |
| `"123456789"` | `0x31C3` | `12739` |
| `"foo"` | `0xAF96` | `12182`（与 `CLUSTER KEYSLOT foo` 返回值一致） |

`CRC16-XMODEM` 与一致性哈希用的 `murmurHash`（128 位）是两套算法，**不可混用**：环算法用于无槽信息的散列路由，CRC16 用于集群槽位。

## 2. 元数据来源

| 命令 | 版本 | 结构 | 取舍 |
| --- | --- | --- | --- |
| `CLUSTER SLOTS` | 3.0 | `[[start, end, [ip, port, nodeId], [ip, port, nodeId]...], ...]` | **主用**：结构简单、全版本可用；首项为主节点，其余为从节点 |
| `CLUSTER SHARDS` | 7.0 | `[{slots: [start, end, ...], nodes: [{id, ip, port, role, health, ...}]}]` | 备用：支持多槽区间与健康字段，但 7.0 以下不可用 |
| `CLUSTER NODES` | 3.0 | 文本行格式 | 仅诊断，不用于路由（解析脆弱） |

槽表结构（公开 API 见 §3）：内部是"区间有序数组 + 每节点一个 `Command` 实例"。

```cangjie
// SlotTable 的内部表示（对应 §3 的公开 API）
private var ranges: ArrayList<(Int64, Int64, String)> = ArrayList()   // (start, end, 'host:port') 按 start 升序
private var commands: HashMap<String, Command> = HashMap()            // 'host:port' → 该节点的 Command
```

槽表查找：区间有序 + 二分（`O(log n)`）。区间互不重叠且覆盖 `0..16383`（启动时校验，缺槽视为数据不完整并触发刷新）。拓扑变更时**整表替换**（`AtomicReference<SlotTable>`），不在原表上就地修改；同一 `host:port` 的池在替换后复用（不重建连接），只是新表项指向同一个 `Command` 实例。

## 3. `ClusterClient` 结构

```cangjie
public class ClusterClient <: Command {
    private let slots: AtomicReference<SlotTable>   // 槽 → Command 实例（ClientPool / MasterSlavePool）
    private let pools: HashMap<String, Command>     // 节点 host:port → 分片池
    public init(seeds: Array<EndpointConfig>, maxRedirects!: Int64 = 5,
                commandTimeout!: ?Duration = None,
                refreshInterval!: ?Duration = Some(60 * Duration.second),
                initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                borrowTimeout!: Duration = Duration.Max,
                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                checkOnReturning!: Bool = false)
}
```

**没有 `command` 成员。** 唯一的路由依据是槽表，槽表的每个值就是一个 `Command` 实例：

```cangjie
package fountain::f_redis.cluster

public class SlotTable {
    /** 单主：全部 16384 个槽指向同一个 Command（SinglePool 或 MasterSlavePool）。 */
    public static func single(command: Command): SlotTable

    /** 多主：按服务端返回的槽区间建表，值是每个主节点的池。 */
    public static func of(ranges: Array<(Int64, Int64, Command)>): SlotTable

    public func commandOf(slot: Int64): Command
    public func commandOf(key: Array<Byte>): Command          // = commandOf(slotOf(key))
    public func ranges(): Array<(Int64, Int64, Command)>       // 诊断/刷新用

    /** 不可变更新：返回新表，不修改自身（配合 AtomicReference 整体替换）。 */
    public func withRange(start: Int64, end: Int64, command: Command): SlotTable
}
```

设计要点：

1. **单主与多主同构**：单主时槽表就是"一个 `SinglePool` 或 `MasterSlavePool` 铺满 0..16383"；多主时就是"多个 `SinglePool`/`MasterSlavePool` 按区间切片"。路由代码没有 `if (单主)` 分支，只有一次查表。
2. **槽表持 `Command` 而非 `Pool` 类型**：单主 N 从时值是 `MasterSlavePool`，单主无从时是 `SinglePool`，多主同理混用——统一成 `Command` 后，路由层不需要认识池的具体类型。
3. **不可变 + 原子替换**：`withRange` 返回新表，`slots.store(newTable)` 一次生效。读路径 `slots.load().commandOf(slot)` 无锁，刷新期间不会读到"改了一半"的表。
4. **拓扑刷新 = 重建整表**：`CLUSTER SLOTS` 全量结果 → 新建 `SlotTable` → 替换。没变化的节点池按 `host:port` 复用（不重建连接），只是表项指向同一个 `Command` 实例。
5. **`MultiPool`/`MultiMasterSlavePool` 不参与集群路由**：它们的选池键是 `murmurHash(key)`，而集群必须服从服务端的 `CRC16(key)` 槽区间。共享的只是"节点池集合 + 生命周期管理"这一层，不是选池算法。

| 场景 | 槽表内容 | 值的类型 |
| --- | --- | --- |
| 单主无从 | 1 个区间 `0..16383` | `SinglePool` |
| 单主 N 从 | 1 个区间 `0..16383` | `MasterSlavePool` |
| 多主无从 | 每主若干区间 | 多个 `SinglePool` |
| 多主 N 从 | 每主若干区间 | 多个 `MasterSlavePool` |

## 4. 命令执行流程

```
execute(args)
  ├─ 解析出全部键（03 文档「键」列；numkeys 形式按 num@1,key@2,+1 解析）
  ├─ 无键            → 广播到全部主节点各执行一次（见 04 文档 5.5）；KEYS/SCAN 用 KeyIterator（04 文档 5.6）
  ├─ 多键且不同槽    → CrossSlotException（不拆分；MULTI/EVAL 同理）
  └─ 单槽/同槽
       └─ command = slots.load().commandOf(slot)      // 单主/多主同一路径
          └─ 发送 → 若首个帧是错误
               ├─ MOVED slot host:port  → 刷新槽表 → 重发（最多 movedRetries=3 次）
               ├─ ASK slot host:port    → 向目标节点发 ASKING，紧接原命令（只重试 1 次）
               ├─ TRYAGAIN              → 退避重试（默认 3 次，指数退避 50ms 起）
               ├─ CLUSTERDOWN           → 刷新槽表 + 重试一次；仍失败则上抛
               └─ CROSSSLOT             → CrossSlotException
```

要点：

- **`MOVED` 是永久重定向**：更新槽表后重发；同一命令重定向次数用尽仍失败则抛 `MovedRedirectException`。
- **`ASK` 是临时重定向**：只影响这一次请求，**不更新槽表**（迁移中的槽仍归源节点），且必须紧跟 `ASKING`。
- 路由修正见 04 文档 8.1：`MOVED`/`ASK`/`CLUSTERDOWN` 由集群层更新槽表（`withRange` 单槽或刷新）后重试，属于路由修正而非命令重试；无 `retryOnWrite` 参数，其它错误（含超时/断连）失败即抛，不自动重试。
- `ClusterOptions`/构造参数只保留拓扑、重定向与超时类配置。
- 槽表刷新全局串行：`refreshLock` 保证同一时刻只有一个刷新在跑，其他线程在刷新完成后读新表。

## 5. 四种拓扑的初始化

| 拓扑 | 判定 | 建池 | 槽表 |
| --- | --- | --- | --- |
| 单主无从 | `CLUSTER SLOTS` 只有一个主、无从 | 1 个 `SinglePool` | `SlotTable.single(pool)`：全 16384 槽指向它 |
| 单主 N 从 | 一个主 + ≥1 从 | 1 个 `MasterSlavePool` | `SlotTable.single(pool)` |
| 多主无从 | ≥2 主、无从 | 每主 1 个 `SinglePool` | `SlotTable.of(ranges)`：按服务端区间 |
| 多主 N 从 | ≥2 主 + ≥1 从 | 每主 1 个 `MasterSlavePool` | 同上 |

伪集群（单主）必须能正常工作：这是开发/测试环境的常见形态，`CLUSTER SLOTS` 返回单一区间 `0..16383`。

## 6. 读从节点

- 从节点默认拒绝读写混合流量：需要先发 `READONLY` 才能在从节点上读（每条连接一次，连接池的 `creator` 里发送）。
- 只有 03 文档标记 `R` 的命令允许路由到从节点；`MasterSlaveClient` 已经实现"主不可用时降级从节点"，集群层只需把 `MasterSlavePool` 作为池项即可复用该能力。
- `READWRITE` 用于恢复默认行为（迁移/运维场景）。

## 7. 事务、脚本与多键

| 场景 | 约束 |
| --- | --- |
| `MULTI`/`EXEC` | 必须绑定**同一条连接**且全部键同槽；`ClusterClient` 的事务方法要从同一 `SinglePool` 借出并在其上连续执行，不得跨池 |
| `EVAL`/`EVALSHA`/`FCALL` | 声明的键必须同槽（`numkeys` 前缀键），否则 `CROSSSLOT` |
| `WATCH` | 同连接、同槽 |
| `MGET`/`MSET`/`DEL` 多键 | 同槽才发送；不同槽抛 `CrossSlotException` |
| `XREAD` 多流 | 同上 |

在 `MultiPool`/`ClusterClient` 上实现事务需要"连接亲和"：`RedisTransaction` 句柄持有一个已借出的 `SingleClient`，`exec/close` 时归还。哈希环模式下若键跨池，事务直接拒绝。

## 8. 拓扑变更与故障

| 事件 | 检测 | 动作 |
| --- | --- | --- |
| 槽迁移完成 | 收到 `MOVED` | 刷新槽表（增量：只改该 slot 的归属） |
| 槽迁移进行中 | 收到 `ASK` | 不刷新，单次转向 |
| 主节点故障转移 | 命令失败（`ConnectionException`）+ `CLUSTER SLOTS` 中该主下出现新主 | 重建该节点的池；槽表按新主更新 |
| 新增主节点 | 定时刷新发现新 `host:port` | 建池 + 更新槽表 |
| 节点下线 | 刷新后该 `host:port` 消失 | 关闭该池 + 移除表项 |

刷新触发：① 启动时；② 收到 `MOVED`/`CLUSTERDOWN`；③ 定时（`topologyRefreshInterval`，默认 30 秒）；④ 建连失败。四者共用同一刷新锁。

## 9. 资源与容量

- 池数量 = 主节点数 ×（1 主 + N 从）= 连接池实例数与 `minSize` 的乘积。100 主 × 2 从 × `minSize=1` = 300 条常驻连接，需在配置文档中给出上界建议。
- 节点级池懒加载：只在首次路由到该节点时建池（伪集群/小集群不受影响，大集群避免启动即建满）。

## 10. 待确认

- 槽表刷新间隔与"刷新风暴"抑制策略。

## 补充说明（delKeys）

- `ClusterClient.delKeys(scanSize, pattern)`：`scanSize <= 0` 先抛 `RedisErrorException`；遍历当前槽表 `SlotTable.allNodes()` 的**全部主节点**（含尚未懒建池的节点），按节点字典序对每个主节点执行节点级 `SCAN` 扫描本节点键并汇总删除数。
- Redis Cluster 要求单条多键命令的键必须同槽，否则服务端返回 `CROSSSLOT`；因此每页扫描结果须先按 `slotOf` 分组，组内每批不超过 1000 键，再经集群槽路由（`doExecuteSlot`，处理 `MOVED`/`ASK`/`CLUSTERDOWN`）执行 `DEL`，禁止把页内跨槽键一次性 `del(Array<String>)`。
- 单节点失败不中断其余节点，全部尝试后若有失败抛 `BroadcastException`（消息含失败节点与原因）；已删除节点不回滚、失败时不返回部分计数。
- 集群上的 `SCAN` 命令仍不接受（`RedisErrorException: SCAN is not supported on a cluster client`）；节点级 `SCAN` 仅用于 `delKeys` 内部。

## 补充说明（getObjectFromJson）

- `getObjectFromJson<T>` 六个方法由 `Command` 默认实现提供，`ClusterClient` 无需重复实现；`JSON.GET`/`JSON.SET`/`GET`/`GETEX`/`SET`/`EXPIRE`/`EXPIREAT` 均按 key 槽路由到所属节点，回退判定（unknown command）与 TTL/supplier 语义与单节点一致。JSON 命令能力探测状态 `hasJsonCmd`（`0` 未判定、`1` 支持、`2` 不支持）为模块级进程共享，经 `AtomicInt8` CAS 收敛；集群各节点的读写都复用同一缓存结果，已判定后不再探测，状态 `2` 不再发送 `JSON.*` 命令（混部集群中节点间 RedisJSON 能力不一致时按进程内首次判定结果生效，不支持按节点分别探测）。
- 单条命令跨节点不成立（对象读取只操作单 key），无需槽分组；解析/转换失败抛异常，不静默降级为 `None`。
