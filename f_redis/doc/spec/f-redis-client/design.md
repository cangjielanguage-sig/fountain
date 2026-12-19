# Design

## 1. 背景与约束

`f_redis` 是纯仓颉实现的 Redis 客户端，覆盖 Redis 8.12 的 **599 条命令 / 22 个分类接口**（另 8 条：DBSIZE/FLUSHALL 与 6 条订阅命令不在 Command，走 broadcast/Subscription），支持单节点、主从、一致性哈希环、Sentinel、集群与门面构造。设计文档已定稿于 `f_redis/docs/`（01~09），本设计的每个决策都能在文档中找到出处，冲突时**以文档为准**并回写。

硬约束（`docs/07-待确认清单.md` 的 C1~C22 摘要）：

| # | 约束 |
| --- | --- |
| C1 | 集群槽位 CRC16 复用 `f_util.Crc16.xmodem`，禁止用 `f_util` 顶层 `crc16()`（那是 MODBUS） |
| C2 | 依赖一律相对路径：`f_base`/`f_exception`/`f_log`/`f_pool`/`f_util`/`f_data` |
| C3 | 覆盖 599 条命令 / 22 接口（607 清单中 8 条不在 Command：DBSIZE/FLUSHALL 走 broadcast，6 条订阅命令走 Subscription）；`module` 组 89 条遗留命令不在范围 |
| C4 | 连接池一律基于 `f_pool`，不自研 |
| C5 | `SingleClient` = 1 连接（`ClientPool` 池化）；`MasterSlavePool` = 主池 + 懒建从池（每个节点一个 `ClientPool`），不再有 `MasterSlaveClient` |
| C6 | 一致性哈希用 `f_util.murmurHash`，**完整 128 位**，160 虚拟节点/节点 |
| C7 | 无键命令广播全部节点；`KEYS`/`SCAN` 逐节点 + `KeyIterator` |
| C8 | 异常全部在 `f_redis.exception` 且继承 `f_base.BaseException` |
| C9 | `switchMaster`：`true` = 可用，`false` = 不可用；恢复必须 `true` |
| C10 | 集群无 `command` 成员，唯一依据是 `SlotTable`（值 = `Command`） |
| C11 | ~~`retryOnWrite` 为六个入口的初始化参数并原样下传~~ **已由 §15.4 废止：无 `retryOnWrite` 参数，任何命令不自动重试** |
| C12 | 读可降级从节点；写命令主不可用直接失败 |
| C13 | 阻塞命令独立池，`initSize = minSize = 0` |
| C14 | 订阅走独立连接，返回 `Subscription`，不入池 |
| C15 | 不支持 TLS；`JsonCommand` 返回 `f_data.json.JsonValue` |
| C16 | 普通命令方法对外只用仓颉类型；`RedisValue` 仅内部；`Reply` 仅作为原始逃生口（`rawExecute`/`rawExecuteBytes`）返回类型，类型化命令不暴露 |
| C17 | 版本随 fountain `1.3.2028` 首发 |
| C18 | 所有 `*Command` 只在 `f_redis.command` 声明；`Command` 为唯一组合根 |
| C19 | 协议实现集中在 `f_redis.resp`，模块内唯一入口 `protected class Resp` |
| C20 | 池参数与 `f_pool` 对齐：`checkOnReturning`、`Duration` 类型的超时 |
| C21 | 门面 `Redis` 集中配置（**无 `retryOnWrite`**；含 `kickUnavailable`）；`MasterSlaves` = 1 主 N 从 |
| C22 | 命令参数逐项展开，禁用 `args: Array<String>`（20 个容器命令除外） |

## 2. 包结构与依赖方向

```
fountain::f_redis                    版本常量 VERSION
   ├─ fountain::f_redis.command      22 个分类接口 + Command + UnavailableNodeCommand
   ├─ fountain::f_redis.client       SingleClient
   ├─ fountain::f_redis.pool         ClientPool / MasterSlavePool / MultiPool / MultiMasterSlavePool / KeyIterator
   ├─ fountain::f_redis.cluster      SlotTable / ClusterClient / slotOf / crc16
   ├─ fountain::f_redis.ring         HashRing（murmurHash 128 位 + 虚拟节点）/ 键聚合
   ├─ fountain::f_redis.sentinel     SentinelClient
   ├─ fountain::f_redis.resp         Resp(protected) / Reply / Subscription / MultiSubscription / PubSubMessage / 编解码器
   ├─ fountain::f_redis.convert      Reply → 仓颉类型转换器
   ├─ fountain::f_redis.value        值/结构体类型
   ├─ fountain::f_redis.config       EndpointConfig / GroupOptions
   ├─ fountain::f_redis.facade       Redis / MasterSlaves（门面）
   └─ fountain::f_redis.exception    全部异常（BaseException 子类）
```

依赖方向**单向向下**：**门面 → 策略包(cluster/sentinel/pool) → client → resp**。含义是：池持有并池化 `SingleClient`（一条连接一个客户端），客户端只向下依赖协议层，**客户端不感知池的存在**；`MasterSlavePool` 通过 `ClientPool` 编排主/从连接，`ClusterClient`/`SentinelClient` 同样以 `Command` 委派到池，不存在"客户端与池互相依赖"的环。

- `command` 是横切的**契约层**：被 `pool` 与 `client` 实现（两者都实现 `Command`），本身不依赖任何实现包。
- `resp` 不依赖 `command`（只产出 `Reply`），是依赖链的最底层（`exception` 与 `command` 同级、可被任意层引用）。
- `cluster`/`ring`/`sentinel` 属于**策略包**，被 `pool`/`client` 与门面引用；订阅类型（`Subscription`/`MultiSubscription`/`PubSubMessage`）位于 `resp` 包，由 `client`/`facade` 引用。
- 门面是唯一知道全部拓扑装配顺序的包，故位于最上层；它只依赖 `pool`/`client` 的公开类型，不触碰 `resp`。

## 3. 关键类型与职责

| 类型 | 职责 | 不做什么 |
| --- | --- | --- |
| `Resp`（protected） | 1 条 TCP 连接：握手、编解码、pipeline、推送分发、错误分类 | 不重试、不做类型转换 |
| `SingleClient` | 1 条连接的命令门面：拼参数、`Reply`→仓颉类型、失败即抛（§15.4 无重试） | 不建连、不管并发 |
| `ClientPool` | `Pool<SingleClient>` + 独立阻塞池；借还/判活模板；手动单节点可用性开关 | 不知道拓扑 |
| `MasterSlavePool` | active 主池 + 按需懒建从池（每节点一个 `ClientPool`）；读分流/读己之写/主不可用降级 | 不选节点、不探测 |
| `MultiPool` / `MultiMasterSlavePool` | 哈希环选池/分片、节点增删与广播、不可用摘除与恢复 | 不持连接 |
| `HashRing` | 虚拟节点 → `host:port`；升序 `ArrayList<UInt128>` + 二分查找（越界回绕） | 不持池引用 |
| `SlotTable` | 槽区间 → `Command`；不可变 + 整体替换 | 不管理连接 |
| `SentinelClient` | 元数据监听 + CREATION + 原子替换 | 不做具体路由 |
| `ClusterClient` | 键→槽→`Command`；MOVED/ASK | 不做一致性哈希 |
| `Redis` | 配置装配 + 六种拓扑工厂 | 不持连接、不缓存 |
| `UnavailableNodeCommand` | 节点不可用占位，方法统一抛 `UnavailableNodeException('host:port')` | 不返回默认值 |

## 4. 数据模型

- **哈希环**：`HashRing` 以升序 `ArrayList<UInt128>` 存虚拟节点哈希、`owner`/节点表映射到 `host:port`（二分查找，越界回绕），并持 `HashMap<String, ClientPool>` 池表。缩容顺序固定：先摘池表 → 清环上の 160 条 → `close()`；环上残留项按"查不到池即跳过并惰性清理"处理。
- **槽表**：`ArrayList<(start, end, host:port)>` + `HashMap<host:port, Command>`；区间有序、二分查询、覆盖 `0..16383` 校验。
- **拓扑**：`Topology { masters: ArrayList<NodeInfo>, replicasOf: HashMap<String, ArrayList<NodeInfo>> }`，节点串统一 `host:port`。
- **配置**：`EndpointConfig`（host/port/user/password/db/clientName/timeouts）+ `PoolOptions`（`Int64` 计数、`Duration` 超时、`Bool` 开关）。
- **订阅**：`Subscription` 内部持 `Resp` + 订阅白名单状态；`PubSubMessage { kind, channel, payload: String, pattern }`（当前文本形态；二进制消息可经 `rawExecuteBytes` 逃生口处理）。

## 5. 协议与类型转换

`Reply` 是协议无关中间表示；`Resp2Decoder`/`Resp3Decoder` 均产出它。**唯一允许"同一命令两种形状"的地方**是 `Resp` 的命令上下文归一：`HGETALL`/`CONFIG GET`（映射）、`SMEMBERS` 系（集合）、`ZRANGE … WITHSCORES`（成对序列）。`SingleClient` 再把它转成对外仓颉类型。

转换表（`Reply` → 对外）在 `docs/01` §5.6 固化；实现时以 03 清单的「返回」列为准。**Command 599 条（607 清单移出 8 条）中未定型为 `PendingReply` 的 56 条**——这些在本变更内按分类补齐（见 tasks 的 T0），未补齐的不得擅自猜类型。

## 6. 并发与生命周期

- 一条 `Resp` 只被一个线程使用（池保证），协议层不加锁。
- 元数据（环、槽表、拓扑、订阅注册）用 `synchronized(mutex) { … }`；原子状态用 `AtomicBool`/`AtomicReference`（禁止 `lock()/unlock()`）。
- `SentinelClient.pool`、`ClusterClient.slots` 均为"构造新实例 → store → 关闭旧实例"，读路径无锁。
- 关闭：`Command.close()` 幂等；内部按"先停止新请求（摘表）→ 等在途归还 → 关闭连接"的顺序。

## 7. 错误与重试

- 异常层级：`RedisException <: BaseException`；子类按 `docs/01` §5.5。
- **（已由 §15.4 废止）** 原「重试判据只有一条…`retryOnWrite`」设计不再生效：任何命令（读/写）均不自动重试，`TRYAGAIN`/`CLUSTERDOWN` 与超时/断连一律立即抛错上报。
- `MOVED`/`CLUSTERDOWN` 在集群路由层属于**槽表刷新/路由修正**（见 `cluster-routing`），不是命令层数据重试；`ASK` 为一次性同连接转向（`ASKING`+原命令，不改槽表）。借出超时立即失败。

## 8. 生成与校验（开发期工具，不入库）

`scripts/gen_commands.py` 从 `scripts/commands.json`（redis/docs 命令库的 8.12 快照）生成 03 清单与接口签名。它是"接口签名唯一事实来源"，故随仓库维护：

- `--check`：重新生成到临时目录并与 `docs/03-命令覆盖清单/` 逐字节比对，任何漂移退出码 1（CI 用）；
- `--snapshot` / `--check-snapshot`：`scripts/signatures.baseline.txt` 记录 599 条签名的基线，签名变化必须显式更新基线（防止无意漂移）；
- 内置校验：方法名唯一、形参名合法且方法内唯一、命令总数 599、分类接口 22、`Command` 继承列表逐项一致。

生成器与手工修改冲突时以生成器为准。`commands.json` 随仓库固定，保证离线可重复生成。

## 9. 备选方案与取舍

| 议题 | 备选 | 取舍与理由 |
| --- | --- | --- |
| 协议实现位置 | 直接写在 `SingleClient` 内 | 选独立 `resp` 包：便于 RESP2/3 双实现与单测；`SingleClient` 只做类型转换 |
| 哈希环存池引用 | `TreeMap<UInt128, SinglePool>` | 选存 `host:port`：缩容时 160 个引用漏一个即泄漏（`docs/04` §5.3） |
| 集群路由 | 把集群当"多主 + 哈希环"，直接复用 `MultiPool` 的选池实现 | **不选**：集群的槽归属由服务端分配（CRC16 槽区间），与 `murmurHash` 环无对应关系；复用会把键发到不持有该槽的节点，引发大量 `MOVED` 与跨槽失败。集群用独立 `SlotTable`（C10） |
| 无键命令 | 固定首节点 | 选广播：`SCRIPT LOAD` 只发一个节点会导致其余节点 `NOSCRIPT`（C7） |
| 阻塞命令 | 与普通命令共池 | 选独立池：一次阻塞会占满普通池（C13） |
| 订阅 | 走普通池 + 复用连接 | 选独立连接：推送帧会污染下一条命令的回复（C14） |
| 参数形态 | `args: Array<String>` 统一入口 | 选逐参数展开：可读性与类型安全（C22），容器命令例外 |

> **关于"复用"的边界**：集群与哈希环是**互斥的两种路由策略**。`ClusterClient` 复用 `MultiPool`/`MultiMasterSlavePool` 的**节点池生命周期管理**（建池、健康检查、关闭、阻塞池挂载），但**不复用其选池算法**——路由分别由 `SlotTable`（CRC16）与 `HashRing`（murmurHash）实现。因此"集群复用 murmur 环"这件事在本模块内**不存在**，上表该行只是记录一个被否掉的备选。

## 10. 风险与开放项

1. **56 条返回类型待核定**（`PendingReply`，见 03 清单；主要为管理/运维/模块复合回复）。必须在对应任务的 TDD 用例里先定类型，不允许"先猜后改"。
2. **测试依赖真实 Redis**：单测覆盖编解码与路由算法；集成测试需要 6 种部署形态的实例（建议容器化 + `docker compose`，或复用现有环境）。沙箱内 cjpm 无法完成 build（缺 `CANGJIE_STDX_DYNAMIC_PATH`/`stdx` 目录权限），构建须在融合引擎跑。
3. **`f_pool` 的 `Pool<V>` 不透出池项枚举**：`switchMaster` 广播需池内自维护 `members` 列表，注意 `destroier` 时摘除，否则泄漏。
4. **RESP3 推送与 pipeline 交错**：`pipeline` 实现必须处理"回复之间插入推送帧"的情形（已列为 spec 场景）。
5. **`f_util` 无 32 位 murmur**：已定用完整 128 位（C6），不再依赖 32 位实现。

## 11. 测试策略

| 层 | 用例 |
| --- | --- |
| `resp` | RESP2/3 双解码矩阵、14 种前缀、三种 null、分片到达（1/2/3/7/13 字节）、属性帧、推送插入、半包/超时 |
| `ring` | 160 虚拟节点生成、路由稳定性、扩容迁移比例、残留项跳过 |
| `cluster` | `slotOf` 与服务端 `CLUSTER KEYSLOT` 对齐（含哈希标签）、区间二分、槽表替换 |
| `command` | 599 条签名快照（生成器产出）、参数展开合法性、`UnavailableNodeCommand` 全量抛异常 |
| `pool`/`client` | 借还模板、阻塞池 0/0、订阅独立连接、`switchMaster` 广播、重试矩阵 |
| 集成 | 单节点、主从、环、Sentinel、集群、伪集群各一组冒烟命令 |

## 12. local mode 要求

仓库统一开启局部模式（`cjpm.toml` 的 `compile-option` 含 `--enable-local-mode`，与 `f_base` 一致），`f_redis` 必须按同一语义书写，否则会在依赖边界处出现 `@local!` 传参不兼容。

| 代码范围 | 修饰 | 理由 |
| --- | --- | --- |
| **对外公开**的类型（`Command`、各 `*Command`、`ClientPool`、`MasterSlavePool`、`Redis`、`MasterSlaves`、`Subscription`、异常类…；`Resp` 为模块内 `protected`） | **不加 `@local`** | 公开/跨模块可见的类型必须能被外部持有与逃逸；加 `@local!` 会让外部无法使用 |
| **模块内部实现**、不对外暴露的类（解码器、编码器、哈希环节点、槽区间、拓扑快照、内部状态机等） | **`@local!`** | 生命周期不出模块，交给编译器做局部化优化 |
| 仅在函数体内作为**局部变量**出现、且不逃逸的类 | **`@local!`** | 同上；这类对象禁止被存入全局/堆结构 |
| **字符串与数组/集合**（`String`、`Array<T>`、`ArrayList<T>`、`HashMap<K,V>`、`HashSet<T>`），只要只作局部变量或不出模块 | **`@ local!`** | 这类值在 local mode 下同样可标注；解码缓冲、临时拼接串、批处理数组都属此类，标了才能与包内 `@local!` 对象互传 |

三条约束：

1. **`@local!` 类型不得出现在任何公开签名里**（参数、返回值、字段都不行），否则使用方拿到的是不可逃逸值，编译期即失败。
2. `@local!` 对象**不得进入**需要跨调用存活的容器（如池里的 `Command`、`AtomicReference` 里的对象）；确需跨调用存活的对象一律不加 `@local`。
3. 模块内部若某类开始需要跨调用存活（例如从"临时解析结果"变成"缓存的槽表"），必须去掉 `@local!` 并把该变化写进本节的表格——这是签名级改动，需回评审。
4. `@ local!` 的值**不能跨函数返回**给调用方（调用方的局部区比被调方长）。需要把局部构造的值传出去时，用 `exclave` 表达式显式提升，或干脆去掉标注。写法示例：

   ```cangjie
   // 内部局部变量：标 @ local!
   let buf: Array<Byte> @ local! = Array<Byte>(4096, repeat: 0)
   let line: String @ local! = decodeLine(buf)
   // 需要交给调用方：用 exclave 提升，或参数类型不标
   return exclave(line)
   ```

验证方式：`cjpm build` 必须零错误（`--enable-local-mode` 生效），且 `@local!` 相关错误在 review 时按"是否越界到公开签名"判读。

> 实施状态：当前尚未启用 `@local!` 标注（tasks T1.4 已备注）；后续按本表分批补标并做上述构建验证。

### 12.1 哈希环的两处实现事实（编码期验证）

1. **不依赖 `TreeMap` 的 floor/ceiling**：仓库内没有使用 `TreeMap.backward`/`ceilingKey` 的先例，改用**升序 `ArrayList<UInt128>` + 二分查找**，越界回绕到下标 0；插入/删除都按下标操作。
2. **`UInt128` 的 `==` 不可靠**：实测在 `insertSorted` 里用 `vkeys[idx] == h` 判重会误判——3 个节点 480 个虚拟节点中 29 个被当作重复丢弃（`virtualNodeCount()` 返回 451）。改为"不判重直接插入"后计数正确。`HashMap<UInt128, String>` 的查找仍正常（路由用例 1000 个键全部命中），说明哈希表内部比较与 `==` 运算符不是同一条路径。**结论：环内一切"同一性"判断改用下标/长度，不用 `UInt128 ==`。**
3. **`TreeMap` 可以做后继查询，但 `forward()` 太慢（实测）**：`TreeMap` 确实提供
   `forward(mark: K, inclusive!: Bool = true): Iterator<(K, V)>` 与 `first` 属性，
   `map.forward(h, inclusive: true).next() ?? map.first.getOrThrow()` 语义上正是"第一个 ≥ key"，
   早先"缺少导航 API"的判断是**错的**。但实测（50k 次查询，3 节点 480 虚拟节点）：

   | 实现 | 总耗时 | 单次 |
   | --- | --- | --- |
   | 升序 ArrayList + 二分（当前 `HashRing`） | 304 ms | **6.1 µs** |
   | `TreeMap.get(精确哈希)`（纯树查找，仅作诊断） | 276 ms | 5.5 µs |
   | `TreeMap.forward(...).next()`（等价语义） | **11 627 ms** | **233 µs** |

   即：**树本身不慢**（5.5 µs 与数组二分同量级），慢的是 `forward()`——每次调用约 233 µs，
   比数组二分慢 **38 倍**，看实现像是每次物化了尾部集合。故仍选 ArrayList + 二分；
   若将来 `forward()` 改为惰性迭代，可重新评估（届时树结构还能省掉 `owner` 映射与平行数组）。
4. **查询开销的主体是哈希不是结构**：同为 50k 次，两种结构的差异只占总量零头；
   `murmurHash` + 键构造才是主要成本。要提速应在调用侧复用哈希，而非换容器。
5. **初始化开销可接受**：`addNode` 每节点 160 次"二分定位 + 数组插入"（O(n) 移动），
   3 节点 480 条、20 节点 3200 条都在毫秒级，且只在拓扑变更时发生。

## 13. `SingleClient` 的代码生成方案（T5.1）

599 个方法手写不现实，但"每个方法怎么拼参数、怎么转返回值"必须可机械推导。生成器在 `--emit-cj` 之外再产出 `src/client/single_client.cj`，规则如下。

### 13.1 参数计划（arg plan）

对每个命令，按元数据顺序生成一组"参数动作"：

| 元数据类型 | 形参 | 生成动作 |
| --- | --- | --- |
| `key` / `string` / `pattern` | `k: String` / `?String` | `args.add(k)`；可空时 `if (let Some(v) <- k) { args.add(v) }` |
| `integer` / `unix-time` / `double` | `Int64` / `Float64` | `args.add(x.toString())` |
| 阻塞时长 | `Duration` | `args.add(millisOf(x).toString())`（毫秒整数） |
| 纯 token + 值（`EX seconds`） | `exSeconds!: ?Int64` | `if (let Some(v) <- exSeconds) { args.add("EX"); args.add(v.toString()) }` |
| 纯 token 开关（`NX`） | `nx!: Bool` | `if (nx) { args.add("NX") }` |
| 可重复（`MGET keys`） | `keys: Array<String>` | `let n = keys.size; args.add(n.toString())`（仅 `numkeys` 类）或逐个 add |
| 成对重复（`ZADD`） | `scores: Array<(Float64, String)>` | `for ((s, m) in scores) { args.add(s.toString()); args.add(m) }` |

**token 文本来源**：不从形参名反推（`exSeconds` 无法可靠还原成 `EX`），而是生成时从元数据取原始 `token` 字段，直接以字面量写入生成的代码。这是生成器必须保留的"第二份信息"，否则大小写与缩写都会错。

### 13.2 返回类型转换

按 4.1 映射表逐类型选择 `convert` 包里的函数（`asString`/`asInt`/`asFloat`/`asBool`/`asStringList`/`asStringMap`/`asStringSet`/`asScoredPairs`）；`Unit` 方法不转返回值；`PendingReply`（未定型返回类型，56 条）**不再抛异常**：命令照常下发，回复装进 `PendingReply`，调用方用 `text()/number()/texts()/isError()` 取值；生成器已无 `PendingReply.error` 错误值桩（`BITCONVERT`/`BITROAROP` 等均按已知实参照发）。

### 13.3 重试与错误

方法体统一为：`this.dispatch(command, args, timeout)`，`dispatch` 里做"发送 → 读帧 → 归一 → 转换"，`dispatch` 不做重试（§15.4：失败即抛，任何读写命令只发送一次）。这样命令方法保持薄壳，行为集中在 `dispatch` 一处，便于测试。

### 13.4 池构造参数（T4.2）

`ClientPool.regular(config, initSize = 5, minSize = 5, maxSize = 64, borrowTimeout = Duration.Max, commandTimeout = None, checkOnCreation = false, checkOnBorrowing = true, checkOnReturning = false)`：

- `initSize` / `minSize` 直接透传 `f_pool.PoolBuilder`（默认各 **5**），`maxSize` 默认 64；
- 三个检查开关：`checkOnCreation = false`（新建即已握手）、`checkOnBorrowing = true`（借出时 `PING` 一次）、`checkOnReturning = false`（普通池归还不再额外 `PING`）。代价是**每次借用多一个 RTT**，收益是坏连接在借出时即被淘汰；阻塞池的 `checkOnReturning` 默认 `true`（见 §13.6）；
- `checker` 不只看 `isClosed()`，还发一次 `PING` 并比对 `PONG`（异常视为不健康）；
- 关闭后 `borrow()` **先判 `pool.isClosed()` 快速失败**，否则 `get(timeout = Duration.Max)` 会永久阻塞。

### 13.5 建连与握手超时（T2.9）

`EndpointConfig.connectTimeout`（默认 **3 秒**）同时约束两段：

1. **`TcpSocket.connect()`**：看门狗线程在超时后 `socket.close()`；注意 OS 层 `connect` 未必能被 close 打断，这条是**尽力而为**，主要防"连接已建立但迟迟不返回"类场景；
2. **握手读**：每条握手命令的回复都用 `readWithTimeout(Some(connectTimeout))`，超时即判连接不可用并抛 `ConnectionException`。

实测：假服务端 accept 后一个字节都不写，`connectTimeout = 300ms` 时 **307ms** 抛 `ConnectionException`（此前会永久阻塞）。

### 13.6 阻塞命令专用池（T4.3）

`BlockingPool(config, maxSize = 64, borrowTimeout = Duration.Zero, commandTimeout = None, checkOnCreation = false, checkOnBorrowing = true, checkOnReturning = true)`：

- `initSize = minSize = 0`：空闲不留连接，否则就是一堆谁也用不上的连接；
- 三个检查开关都是构造参数：普通池默认 `false` / `true` / `false`，阻塞池默认 `false` / `true` / `true`（归还前 `PING` 判活，因为阻塞连接最容易被服务端 `timeout` 掐掉，一次 PING 相对几十秒阻塞可忽略）；
- **已修正（T4.3a）**：默认值由 `Duration.Zero` 改为 **`100 * Duration.millisecond`**。原值让池空时首个借用永远失败（`get(timeout = 0)` 立即返回空，而建连 + 握手需要时间），实测表现为 `PoolExhaustedException`。100ms 是同机房取值；跨机房建议按 `3 × RTT` 放大，参数本身可配。

### 13.7 两池合并为 `ClientPool`（T4.2/T4.3 收口）

`SinglePool` 与 `BlockingPool` 曾有 90% 代码重复，差异只有 `initSize/minSize` 与 `borrowTimeout` 两个值。现合并为单个 `ClientPool`，用两个**预设工厂**表达：

| 预设 | initSize/minSize | maxSize | borrowTimeout | 语义 |
| --- | --- | --- | --- | --- |
| `ClientPool.regular(...)` | 5 / 5 | 64 | `Duration.Max` | 常规命令，允许在池口排队 |
| `ClientPool.blocking(...)` | 0 / 0 | 4 | `100 ms` | 阻塞命令，借不到快速失败 |

关键澄清：**"两个池"的必要性不在参数，而在资源隔离**——一条连接同时只能跑一条命令，几次 `BLPOP` 就能抽干池子；所以普通池与阻塞池必须各自持有独立的 `Pool<SingleClient>` 实例，工厂方法只是把参数差异显式化，并不改变"两个实例"这一事实。

### 13.8 多键命令：能拆就聚合，不能拆就拒绝（T4.6）

| 命令类型 | 处理 | 理由 |
| --- | --- | --- |
| 各键彼此独立：`MGET`/`MSET`/`DEL`/`UNLINK`/`EXISTS`/`TOUCH` | `partitionByNode` 按节点分组 → 各池并发下发 → `mergeReplies` 合并 | 拆分不影响语义，聚合后可一次调用完成跨节点操作 |
| 键之间相互依赖：`RENAME`/`SMOVE`/`BLPOP`/`LMOVE` | `sameNodeOrThrow` 直接拒绝（`CrossSlotException`） | 拆分会产生跨节点原子性问题，无法用"分别执行 + 合并"还原 |

合并语义三种：`ConcatOrdered`（`MGET`，各节点结果按原下标就位）、`Sum`（`DEL`/`UNLINK`/`TOUCH` 计数）、`AllTrue`（`EXISTS` 等多键布尔语义）。

### 13.9 `MultiPool` 参数（T4.4）

`MultiPool(configs, initSize = 5, minSize = 5, maxSize = 64, borrowTimeout = Duration.Max, commandTimeout = None, checkOnCreation = false, checkOnBorrowing = true, checkOnReturning = false)`：

- 全部容量/检查参数**逐节点透传**给该节点的 `ClientPool.regular`；
- 每个节点的**阻塞池固定 0/0 + maxSize 4**（不继承 `initSize`/`minSize`，否则阻塞池会被预热成常驻连接，违背"空闲不留连接"）；
- 后续 `addNode()` 新加入的节点沿用同一组参数，保证"同一集群内各节点池策略一致"。

### 13.10 返回类型定型的五条决策（T3.4，已拍板）

1. **多态命令按参数拆方法**（如 `georadius` 与 `georadiusWithDetail`），不返回"字段全可选"的统一结构；
2. 管理类命令允许**弱类型兜底**：`JSON.*` 统一 `JsonValue`，形状不稳的管理类用 `String`/`HashMap`/`JsonValue`；
3. 结构体放新包 **`f_redis/value/`**（`StreamEntry`、`SearchDoc`、`ClusterSlot`、`TsSample`、`GeoResult` 等），字段用**有序对** `ArrayList<(String, String)>` 保序且允许重名；
4. 空值语义统一为 **`Option`**：无结果、键不存在均返回 `None`，不用空列表冒充"没有"；
5. 每个结构体提供 **`raw()`** 逃生口（返回 `PendingReply`），应对版本差异。

### 13.11 生成器记录结构改为树（T5.1b3）

原先 `PLAN_RECORD` 是扁平列表 + `__group_token__` 标记，遇到内层标记会**提前截断外层**，导致嵌套块被打平。现改为：

- 记录：`_expand_arg` 把子节点挂到父节点的 `children`；带 token 的多子参数块一律成组；
- 发射：`emit_nodes` 递归，组节点条件 = 子节点存在性之或，`true` 时直接发 token 不发 `if`；
- 收益：`FT.AGGREGATE`/`FT.HYBRID`/`MIGRATE` 不再需要兜底；`has_block_token` 兜底删除；
- 顺带修掉两个隐性 bug：空字符串 token 被 `or` 误判成 `None`（`MIGRATE` 的 `empty-string`）、带 token 的多值参数丢掉 token（`MIGRATE KEYS`）。

### 13.12 定型范围：只做数据面命令（2026-12-10 决定）

| 类别 | 处理 | 例 |
| --- | --- | --- |
| 数据面命令 | **定型**（结构体 / Option / 转换器） | `XRANGE`、`TS.RANGE`、`JSON.*`、`FT.SEARCH`、`GEOSEARCH`、`BITFIELD` |
| 消息与函数 | **定型**（用户明确要求） | `PUBSUB CHANNELS/NUMSUB`、`SCRIPT LOAD/EXISTS`、`FUNCTION LIST/STATS` |
| 管理 / 运维 / 不承载数据 | **保持 `PendingReply`**，不再投入 | `ACL`、`COMMAND`、`CONFIG`、`DEBUG`、`MEMORY`、`MODULE`、`SLOWLOG`、`LATENCY`、`BACKUP`、`SYNC`、`ROLE`、`CLUSTER`、`CLIENT`、`HOTKEYS` |
| 命令行更合适 | 保持 `PendingReply` | `XGROUP`、`XINFO`、`OBJECT` |
| 非标准扩展（元数据不全） | 保持 `PendingReply` | `BITCONVERT`、`BITROAROP`、`HIMPORT*`、`AROP`、`BLESS` |

判据：**返回值形状是否由单一命令语义唯一确定**。分派器类命令（一个入口对应多种返回形状）强行定型只能造假，弱类型兜底才是诚实的表达。

## 14. 主从模型（T5.2 修订，2026-12-10）

### 14.1 删除 `MasterSlaveClient`

原方案让一个对象持有"1 主 + N 从"的整套连接，再把它当作池项放进 `Pool<MasterSlaveClient>`。这样做有四个问题：

1. **池项粒度错误**：池的价值是"按需借一条可用连接"，而 `MasterSlaveClient` 一次占住 1+N 条连接，借一个池项等于独占整个主从组；
2. **健康检查失真**：`checker` 只能给整个池项一个布尔值，主可用/某从不可用无法分别表达；
3. **与 `MultiPool` 重复**：多节点路由已经由 `MultiPool` + `HashRing` 承担，主从再包一层会出现两套"选节点"逻辑；
4. **切换成本高**：`switchMaster` 要广播给所有池项（含空闲项），连接状态与池状态两处要对齐。

结论：**删除 `MasterSlaveClient`**，主从关系改为"池的编排"，而不是"客户端的聚合"。

### 14.2 `MasterSlavePool` 结构

```cangjie
public class MasterSlavePool {
    // 当前 active 节点的连接池（写与默认读都走它）；切换时整体替换
    private let pool: AtomicReference<ClientPool>

    // 当前 active 节点标识，形如 "host:port"；用 Box 包装以获得可替换的引用
    private let active: AtomicReference<Box<String>>

    // 全部节点：key = "host:port"，含主与从；整表同一时刻只有一个 active
    private let hosts: HashMap<String, MasterSlave>

    // 切换 active（主失效时调用）
    public func switchActive(host: String, port: UInt16): Unit
}

protected class MasterSlave {
    private let active: AtomicBool

    public MasterSlave(active: Bool, public let host: String, public let port: UInt16)

    public mut prop isActive: Bool {
        get() { active.load() }
        set(value) { active.store(value) }
    }
}
```

要点（**只为 active 建池**，2026-12-10 修订）：

- **只有当前 active 节点有 `ClientPool`**，其余节点只保留 `EndpointConfig`，不建连接——业务只访问主节点，替从节点预建池等于常驻一批永远用不上的连接；
- `switchActive` 时按目标节点的配置**新建**一个池，替换引用后关闭旧池（旧池已无访问者）；
- `active` 与 `pool` 必须**同时**更新，否则会出现"active 指向 A、实际写 B"的错配；
- `MasterSlave.isActive` 是**派生观测值**（setter 已收为 `protected`，只允许池内部改），真源是 `active` 引用；
- 归还时必须核对节点：切换期间借出的连接若发现 `node != active`，直接 `close()` 而不是塞进新池。

触发方（2026-12-10 明确）：**`SentinelClient` 与 `ClusterClient`** 探测到节点状态变化时调用 `switchActive`，`MasterSlavePool` 自身不做探测、不择主。

### 14.3 并发与一致性约束

| 约束 | 做法 |
| --- | --- |
| `hosts` 是普通 `HashMap`，非线程安全 | 读写 `hosts` 一律在同一把锁内：`synchronized(mutex) { ... }`（本仓库规范，禁止 `lock()/unlock()`） |
| `active` 与 `pool` 双写 | 同一 `synchronized(mutex)` 块内先改 `pool` 再改 `active`（或反之），中途不释放锁 |
| 初始化必须恰有一个 active | 构造时校验：`hosts` 中 `isActive == true` 的节点数必须为 1，否则抛 `RedisErrorException`（配置错误应当在构造期暴露） |
| `switchActive` 目标必须存在 | `host:port` 不在 `hosts` 内直接抛错，不做隐式建池 |
| 重复切换到当前 active | 幂等：直接返回，不做无用替换（避免无谓的引用抖动） |

### 14.4 读写路径（T5.3b 已实现）

- 写命令（含 `write` 标志）与固定走主集（`KEYS`/`SCAN`/`MULTI`/`EXEC`/`DISCARD`/`WATCH`/`UNWATCH`/`SELECT`/`PING`）一律走主；
- 只读带键命令默认读从（不延迟等待复制）；同线程刚写过同一键（读己之写，记录最近 128 键）时该键回主读；
- 事务、脚本、阻塞命令固定走主/阻塞池；集群分片从节点需先发 `READONLY` 才允许读从；
- 读从按构造顺序尝试：借出失败或命令遇连接/超时异常时顺延下一从节点，全部不可用且主可用则回主；服务端语义错误（如 `WRONGTYPE`）直接上报，不改走他处重试；
- 主被标记不可用时：写命令直接抛 `UnavailableNodeException`，读命令忽略读己之写标记并降级到从。

### 14.5 与 `MultiPool` 的关系

| | `MultiPool` | `MasterSlavePool` |
| --- | --- | --- |
| 节点关系 | 互不相关，按键分片 | 主从复制，数据相同 |
| 选池依据 | `HashRing.route(key)` | `active`（主失效后切换） |
| 节点数 | 任意 | 1 主 + N 从 |
| 切换 | `addNode`/`removeNode` 改环 | `switchActive` 换引用 |

两者**不复用同一套选池逻辑**：`MultiPool` 是"按键分散"，`MasterSlavePool` 是"主从择一"。`MultiMasterSlavePool` 才是二者的组合——按环选出一个 `MasterSlavePool`，再由它决定 active。

## 15. 重试矩阵的前置约定（T5.4 受阻记录，2026-12-10）

实现 T5.4 时遇到一个**基础语义未定**的问题，必须先决策再编码：

### 15.1 现状：服务端错误帧是「值」不是「异常」

`Resp.execute` 目前把 `-ERR ...` / `-MOVED ...` / `-TRYAGAIN ...` 解码成 `ReplyError` **作为返回值**交给上层，由 `convert.asString` 等函数在取值时抛 `RedisErrorException`。

### 15.2 实测：`case e: ReplyError` 类模式未命中

在 `dispatch` 与 `Resp.ensureNotError` 里用 `match (reply) { case e: ReplyError => ... }` 判别错误帧，**运行时未命中**（错误最终仍以 `RedisErrorException("MOVED ...")` 从 `asString` 冒出）。加 `isError()/errorMessage()` 虚方法后行为一致，说明问题不在模式语法本身而在类型判别路径，需要单独排查（不能凭猜）。

### 15.3 尝试「错误即异常」导致既有路径回归

把错误帧统一转成异常（`ensureNotError`）后，`Broadcast_test` 与池用例立即失败：广播捕获异常后继续借用/归还，池的 `ca.load()` 从 1 涨到 6，说明"异常穿透命令调用"改变了连接生命周期假设。

### 15.4 决定（2026-12-10）：方向 B，且**不做任何重试**

用户拍板：**失败即抛 `RedisErrorException`，不做重试**。

- `Resp.execute`/`pipeline` 在 `ensureNotError` 中把错误帧统一转成 `RedisErrorException(msg)`（`MOVED`/`ASK` 也不例外，message 保留原文前缀，需要时由上层按前缀判断）；
- `SingleClient.dispatch` **不实现重试循环**，失败直接向上抛；`maxRetries`/`retryOnServerBusy` 等重试参数不再存在（避免留死旋钮）；
- 管道语义随之变化：遇到错误**立即抛出**，不再"带着错误值继续读后续回复"（`Pipeline_test` 已按此改写）；
- 集群 `MOVED`/`CLUSTERDOWN` 的槽表刷新属于**路由修正**（`cluster-routing` 范围），不属于命令重试；`ASK` 在目标节点同连接先 `ASKING` 再执行原命令、不修改槽表。

### 15.5 历史方向（已弃）

| 方向 | 做法 | 代价 |
| --- | --- | --- |
| A. 错误帧保持为值 | `dispatch` 只做重试，**不**转换异常；MOVED/ASK 由调用方（集群层）在取值前判别 | 需要给 `Reply` 提供可靠的 `isError/errorMessage`，并先查清 15.2 为何未命中 |
| B. 错误帧统一转异常 | 在 `Resp` 层抛 `MovedRedirectException`/`AskRedirectException`/`RedisErrorException` | 所有命令方法不再返回错误值，广播与池的异常路径需重新设计（15.3 已暴露） |

**在 A/B 未定之前，T5.4 不编码**——否则重试策略会建在一个随时可能翻案的语义之上。

## 16. 广播并发化（T4.4d，已实现）

`MultiPool` / `SentinelClient` / `ClusterClient` 都要提供 `broadcastConcurrent: Bool`（默认 `false`，保持串行语义可复现）：
- `true`：并发下发，延迟 ≈ 1×RTT，但失败清单顺序不确定（按节点名排序后返回）；
- `false`：逐节点串行，延迟 ≈ N×RTT，日志顺序稳定。

实现前需确认仓颉的**可等待并发原语**（`Future` 或 `SyncCounter`）可用性，避免用不可 join 的 `spawn` 裸跑。

### 15.6 抛错后的连接处置：判活再决定去留

命令抛异常后**不能默认连接已坏**——`WRONGTYPE` 这类服务端错误不影响连接可用性，一律关闭会让池频繁重建、白白多付握手成本。规则：

```cangjie
func releaseAfterFailure(client: SingleClient): Unit {
    if (!client.isAlive()) {   // PING，异常或错误帧都算不可用
        client.close()
    }
    pool.giveBack(client)
}
```

- `isAlive()` 由 `SingleClient` 提供：发 `PING`，正常回复为真，抛异常为假；
- 判活通过 → 归还复用；判活失败 → 关闭后再归还（关闭项在下次借出时被 `checkOnBorrowing` 的 `PING` 判死并重建）；
- 已接入 `MultiPool.executeMultiKey` 与 `broadcast` 的失败路径。

**用例已补齐**：改为"按请求内容应答"的 `TestFakeRedis`（`PING→+PONG`、`GET→-ERR`/`$2 ok`）后，两条断言稳定通过：
- 服务端错误后判活成功 → **复用同一连接**（accept 计数保持 1）；
- 连接被外部关闭 → 归还后借出检查判死 → **重建连接**（accept ≥ 2）。

`ClientPool` 的 `setChecker` 也统一改为 `{ c: SingleClient => c.isAlive() }`，借出检查与判活使用**同一份定义**，避免两处判据漂移。

### 16.1 实现（可编程假服务端就绪后重做成功）

- 参数：`broadcastConcurrent: Bool = false`（默认串行，保持日志顺序可复现）；
- 并发路径：每节点 `spawn`，`SyncCounter` 计完成数，主线程 `waitUntilZero()` **阻塞等待**（无 1 ms 轮询开销）；
- 失败安全：`borrow` 也包在 `try` 内，**无论成败都计一次完成**（否则主线程永久等待）；
- 循环变量显式拷贝 `let target = node`，避免闭包共享槽位。

### 16.2 验证方式：用延迟证明真并发

`TestFakeRedis` 的 `FLUSHALL` 处理器 `sleep(120ms)`，3 节点：
- 串行实测 ≥ 300ms（3×120ms）；
- 并发实测 < 串行耗时的一半（≈120ms）；
- 断言 `concurrentMs < serialMs / 2`，避免"看起来并发、实际串行"的假象。

### 16.3 `SyncCounter` 的前置验证

替换前先写了高并发用例（`SyncCounterConcurrency_test`）：64 线程 × 32 轮、每轮全部 `dec()` 后 `waitUntilZero()`，另加一条"4 线程各 sleep 50 ms 后 `dec`"验证**归零即全部完成**。两条均通过，才用于广播收尾。

### 16.4 参数统一：`GroupOptions`

`SentinelClient` / `ClusterClient` **尚不存在**，无法直接给它们加参数。为避免未来各客户端复制一份同名参数（默认值/生效范围漂移），把组级开关抽成值对象：

```cangjie
public class GroupOptions {
    public let broadcastConcurrent: Bool
    public init(broadcastConcurrent!: Bool = false)
}
```

`MultiPool` 现在同时接受 `broadcastConcurrent!: Bool`（直接开关）与 `options!: ?GroupOptions`（优先）。**新客户端建类时只声明"接收 `GroupOptions`"**，不再重复定义参数。

## 17. 池与客户端统一实现 `Command`（2026-12-10 决定）

### 17.1 委派模式

所有池/客户端都实现 `Command`，每条命令都收敛到一个**通用私有函数**（`ClientPool.doExecute<T>` / `MasterSlavePool.doExecuteMaster<T>`）：

```cangjie
public func get(key: String): ?String {
    return doExecute({ c: SingleClient => c.get(key) })
}
```

借还、判活、异常传播只存在一处；599 条命令本身没有各自逻辑。

### 17.2 路由规则

| 类型 | 有键命令 | 无键命令 |
| --- | --- | --- |
| `ClientPool` | 本节点 | 本节点 |
| `MasterSlavePool` | active 节点 | active 节点 |
| `MultiPool` / `MultiMasterSlavePool` | 一致性哈希定位子池 | **不实现**（见 17.3） |
| `ClusterClient` | 槽定位到分片 | **不实现** |
| `SentinelClient` | 内部持池，直接转交 | 同左 |

### 17.3 无键命令：不实现，而不是降级

`DBSIZE` / `FLUSHALL` 这类命令在多节点池上**无法用单值返回表达全局语义**（`Command` 的签名是单返回值）。曾经考虑"返回首个节点"，但那会让调用方误以为拿到的是全局结果——**错误比缺失更糟**。

因此多节点池对这些命令的实现是**显式不支持**（抛 `RedisErrorException("<cmd> is not supported on a multi-node pool")`）；需要全局操作时走独立的 `broadcast(...)`（`BroadcastResult` 带每节点成功/失败清单）。

`PING` 只在**单节点池**实现：它服务于连接判活，而多节点池的判活由内部各单节点池的 `isAlive()` 完成，外层不需要再做一次。

### 17.4 `ClientSource` 的去向

`ClientSource` 是"能借还连接"的临时抽象，只在 `ClusterClient` 使用。一旦 `ClusterClient` 改为实现 `Command`（槽定位到分片、分片本身可能是 `ClientPool` 或 `MasterSlavePool`，两者都是 `Command`），这层抽象就不再需要，届时删除。

### 17.5 T9 门面用例挂死根因（已结，2026-12-19）

**根因在测试数据**，不在产品代码：

- `Facade_test`/早期 `Redis_test` 的假服务端把返回值写成 `"$2\r\ns\r\n"`——RESP 批量串声明长度 **2** 但正文只有 **1** 字节（`s`）；客户端解码器等那缺失的第 2 个字节，永不返回；
- 当时 `Redis.single` 等工厂**没有把 `commandTimeout` 透传到连接**（默认 `None`），读到 EOF 前永久阻塞 → 表现为整个测试进程"卡死"；
- 历史线索全部对上：`Probe_test.viaFacade` 用的是 `"$2\r\nok\r\n"`（长度正确）所以通过；`Probe steps`/`Redis_test` 用 `"s"` 所以挂死；换包、去 `ping` 都不改变它。

修复：
1. 测试数据改 `"$1\r\ns\r\n"`；
2. **门面工厂补 `commandTimeout` 默认 `Some(30s)`**（真实改进：畸形/半包应答不再无限阻塞，而是超时抛 `ConnectionException`）；
3. 门面迁至独立包 `fountain::f_redis.facade`（原放根包会成 `pool → root → cluster/sentinel → pool` 循环依赖）。

结果：**175/175 通过**（4 条门面用例含 `get`+`ping`、主从、多主哈希与无键拒绝、多主多从与 `MasterSlaves` 顺序）。

## 18. 不可用节点摘除、占位与门面 `kickUnavailable`（verify CRITICAL#7/#15 设计）

> 状态：**已实现**（对应 tasks.md T9.4 / T5.3b / T8.x）。本节统一 Sentinel、主从池、多主池与门面的"节点不可用"语义，避免各自造词。

### 18.1 统一原语

- **不可用标记**：`markUnavailable(peer: String, unavailable!: Bool = true)`（幂等）与查询 `isUnavailable(peer): Bool`。
  - `MasterSlavePool`：以 active 主节点为 peer（`host:port` 字符串，与 `activeNode()` 同格式）。
  - `MultiPool` / `MultiMasterSlavePool`：以环上主节点为 peer；标记后同步触发状态迁移（见 18.3）。
  - `SentinelClient`：把标记下发给当前数据池；主从池语义见 18.3，单主池见 18.4。
  - `ClientPool`：单节点手动开关（静态哨兵 1 主无从拓扑），标记本节点后借出统一抛 `UnavailableNodeException(peer)`；`StaticSentinelClient` 包装对外统一暴露 `markUnavailable`/`isUnavailable`（四种静态拓扑均实现 `UnavailableSwitch`）。
- **占位命令**：`UnavailableNodeCommand(peer)`（已有，599 条命令统一抛 `UnavailableNodeException`，`isClosed()` 返回 `false`，`close()` 空操作）。**只在 Sentinel 单主池不可用场景对外暴露**；多主池/主从池不替换为占位。
- **日志**：单主拓扑收到 `kickUnavailable=true` 时**忽略并提示一次**（不改变行为）；不刷屏。

### 18.2 门面参数

```cangjie
public static func single(config, ..., kickUnavailable!: Bool = false)
public static func masterSlave(master, replicas, ..., kickUnavailable!: Bool = false)
public static func multi(nodes, ..., kickUnavailable!: Bool = false)
public static func multiMasterSlave(shards, ..., kickUnavailable!: Bool = false)
public static func sentinel(config, masterName, ..., kickUnavailable!: Bool = false)
public static func cluster(seeds|shards, ..., kickUnavailable!: Bool = false)
```

- 入口全部接收并原样下传给对应池/客户端；`single`/`masterSlave`（单主含单主多从）按规范**忽略并提示一次**。
- `cluster`：槽表由服务端 `CLUSTER SLOTS` 决定，本参数当前记录并忽略（分片由槽表决定，不使用哈希环摘除）。
- `SentinelClient`：保存开关并在其内部多主/多主多从池上生效；单主拓扑忽略并提示一次。

### 18.3 状态迁移表（与 `sentinel-topology` / `facade` 规范逐条对应）

| 场景 | 拓扑 | `kickUnavailable` | 动作 | 恢复 |
|---|---|---|---|---|
| 环上某主不可用 | `MultiPool` / `MultiMasterSlavePool`（含 Sentinel 多主） | `true` | 把该主移出**活动环**、关闭其池；剩余主重建环承接其键（`removeNode` 路径语义：先摘环→等在途归还→关池）；键迁移/临时失败由哈希环规则承接 | `markUnavailable(peer, false)`：池重新按全量节点建环并纳入；期间 `addNode` 同法 |
| 同上 | 同上 | `false` | 保留其环位置但关闭池（或置哑连接）：哈希命中它的命令直接 `PoolExhaustedException`/`UnavailableNodeException`，**不迁移键**；其余节点正常 | 重建该节点池，恢复路由 |
| 主从池的主不可用 | `MasterSlavePool` | 不适用（单主从，不摘除） | 池保留：主路径关闭；**读命令按从节点顺序降级**、写命令直接失败并指明节点（读/写分流依赖 `T5.3b` 先落地） | 标记恢复后清除降级，后续命令回主；"上次可用节点"重置为主 |
| 从节点不可用 | `MasterSlavePool` | 不适用 | 从读候选集中剔除；不影响写 | 重新加入候选（顺序不变） |
| 单主池的主不可用 | `ClientPool`（Sentinel 单主无从） | 不适用 | 关闭池并用 `UnavailableNodeCommand(masterAddr)` **替换** `SentinelClient.dataPool` | 恢复/拓扑刷新：重建 `ClientPool` 替换回来 |
| Sentinel 可达但主从均不可用 | `SentinelClient` | 不适用 | 以 Sentinel 上报主地址建 `UnavailableNodeCommand`，保持数据池占位并等待恢复（首次 `shard()` 或 `refreshShard()` 时探测结果） | 后续健康探测成功 → 重建真实池 |
| 全部 Sentinel 不可达 / 连主地址都取不到 | `SentinelClient` | 不适用 | 构造/刷新阶段抛 `ConnectionException`/`RedisErrorException`；**不装载占位命令** | — |

**广播开关**：主从池内"全部连接组（含空闲）"一并翻转——因为当前 `MasterSlavePool` 只为 active 建一个 `ClientPool`，降级状态作为池级字段（`primaryUnavailable`）读取；将来若改为多连接组，开关必须整组广播（禁止只翻在用连接）。

### 18.4 Sentinel 初始化失败判定与建池前探测

- 可达性探测由池提供（`ClientPool.probe(config, timeout)`）：新建一条临时连接完成 TCP 建连 + 握手 + `PING` 判活后立即关闭，不创建池、不留后台创建任务；失败/超时返回 `false`。探测放在**建池前**：确认可达才建池，不可达节点不进池、不为它建连接。
- 构造 `SentinelClient`：`Resp` 建连实现控制面握手；连不上任一 Sentinel → `ConnectionException` 直接抛（不建占位）。
- 拓扑发现返回主地址：主机为空或端口 0/解析失败 → 抛 `RedisErrorException`（不建无地址占位）。
- 首次 `shard()` / `refreshShard()` 按 Sentinel 上报拓扑逐个探测节点（探测使用 `commandTimeout`，连接/握手受 `connectTimeout` 约束）：
  - 主可达：只把可达从节点放进池——无从 → `ClientPool`；有可达从 → `MasterSlavePool`（构造前已探测）；
  - 主不可达、至少一个从可达 → `MasterSlavePool(..., primaryUnavailable: true)`：主池以 `initSize=0/minSize=0` 懒壳创建（不发起主节点建连，`borrow/borrowBlocking` 先因 `primaryDown` 抛 `UnavailableNodeException(masterAddr)`），读降级到可达从、写/固定走主命令失败（18.3 行 3）；
  - 主从全不可达 → `UnavailableNodeCommand(masterAddr)` 占位，`degraded=true`，不抛异常。
- 恢复：`refreshShard()` 重新发现并建池；`syncMaster()` 在主地址未变但 `degraded` 时重探测并重建（返回是否恢复），新主为探测可达的已知从时 `switchActive`；降级态下 `shard()` 按 1s 节流重探测，恢复后自动替换真实池。
- 只有"Sentinel 不可达 / 无主地址"才抛异常，且不装占位。

### 18.5 已知边界与后续

- Sentinel "多主/多主多从"已实现：支持多个 `masterName` 发现并按主建多主/多主多从池；`kickUnavailable` 对多主环生效，单主拓扑忽略并提示一次。
- 读/写分流（T5.3b）已实现：读命令按从节点顺序降级（连接/超时失败顺延下一候选）、写命令固定走主；集群分片读从时先发送 `READONLY`。
- `UnavailableNodeCommand` 接入点：`SentinelClient.shard()` 占位替换与恢复（唯一对外可见场景）；其他池内部不暴露该类型，只暴露上述异常。
