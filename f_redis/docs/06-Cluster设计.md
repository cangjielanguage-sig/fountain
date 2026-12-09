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

```cangjie
public class SlotTable {
    private var ranges: ArrayList<(Int64, Int64, String)> = ArrayList()  // (start, end, 'host:port')
    private var pools: HashMap<String, Command> = HashMap()              // 'host:port' → 该节点的池
    public func commandOf(slot: Int64): Command
}
```

槽表查找：区间有序 + 二分。区间总是不重叠且覆盖 `0..16383`，拓扑变更时整体替换（`AtomicReference<SlotTable>`），不在原表上就地修改。

## 3. `ClusterClient` 结构

```cangjie
public class ClusterClient <: Command {
    private let slots: AtomicReference<SlotTable>   // 槽 → 节点池
    private let single: AtomicReference<Command>    // 草案的 command：单主场景的整拓扑句柄
    private let masters: HashMap<String, Command>   // 节点池（按拓扑类型为 SinglePool / MasterSlavePool）
    public init(seeds: Array<EndpointConfig>, options: ClusterOptions)
}
```

草案要求 `private let command: Command`，在**伪集群（单主）**下完全成立；在**多主**下槽表不可省略（一个 `Command` 无法表达"槽 A 归节点 1、槽 B 归节点 2"）。因此：

| 场景 | 路由依据 | 内部结构 |
| --- | --- | --- |
| 单主无从 | 唯一节点 | `command = SinglePool`，槽表可退化（全部槽指向它） |
| 单主 N 从 | 唯一节点（主/从） | `command = MasterSlavePool`，同上 |
| 多主无从 | 槽表 | `slotTable` + 每主一个 `SinglePool` |
| 多主 N 从 | 槽表 | `slotTable` + 每主一个 `MasterSlavePool` |

**多主场景下 `MultiPool`/`MultiMasterSlavePool` 不能直接复用**：它们的路由键是 `murmur(key)`，而集群要求 `CRC16(key)` 且必须服从服务端分配的槽区间。复用的正确做法是抽出共同的"节点池集合 + 选池"骨架，由两个策略实现：

```cangjie
interface NodePicker { func pick(key: Array<Byte>): Command }   // 环策略 / 槽策略
```

见 07 文档 P5。

## 4. 命令执行流程

```
execute(args)
  ├─ 解析出全部键（03 文档「键」列；numkeys 形式按 num@1,key@2,+1 解析）
  ├─ 无键            → 广播到全部主节点各执行一次（见 04 文档 5.5）；KEYS/SCAN 用 KeyIterator（04 文档 5.6）
  ├─ 多键且不同槽    → CrossSlotException（不拆分；MULTI/EVAL 同理）
  └─ 单槽/同槽
       └─ pool = slotTable.commandOf(slot)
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
- 重试只对"幂等可重试"场景自动进行：`MOVED`/`ASK` 由服务端明确拒绝（命令未执行），安全；`TRYAGAIN`/`CLUSTERDOWN` 对写命令的风险需业务选择（`ClusterOptions.retryOnWrite`，默认 `false`）。
- 槽表刷新全局串行：`refreshLock` 保证同一时刻只有一个刷新在跑，其他线程在刷新完成后读新表。

## 5. 四种拓扑的初始化

| 拓扑 | 判定 | 建池 | 槽表 |
| --- | --- | --- | --- |
| 单主无从 | `CLUSTER SLOTS` 只有一个主、无从 | 1 个 `SinglePool` | 全槽指向该节点（可跳过查表） |
| 单主 N 从 | 一个主 + ≥1 从 | 1 个 `MasterSlavePool` | 同上 |
| 多主无从 | ≥2 主、无从 | 每主 1 个 `SinglePool` | 完整槽表 |
| 多主 N 从 | ≥2 主 + ≥1 从 | 每主 1 个 `MasterSlavePool` | 完整槽表 |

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

- 多主场景下 `command: Command` 字段的存废（P5）。
- 写命令在 `TRYAGAIN` 下是否允许自动重试（P6）。
- 槽表刷新间隔与"刷新风暴"抑制策略。
