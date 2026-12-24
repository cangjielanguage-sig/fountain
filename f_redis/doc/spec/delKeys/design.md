# Design: f_redis `Command.delKeys` 批量删除

## Context

- `fountain::f_redis.command.Command` 是组合根接口（`f_redis/src/command/command.cj:24`），继承 `Resource` 与 22 个分类接口；22 个分类接口共 614 个命令方法（599 条命令 + 15 个便捷变体），由 `f_redis/scripts/gen_commands.py` 从 `commands.json` 机械生成，`--check-cj` 会逐字节校验 `src/command/*.cj`。
- `Command` 当前实现共 9 处：`SingleClient`（直接 `<: Command`）；`ClientPool`、`MasterSlavePool`、`MultiPool`、`MultiMasterSlavePool`、`ClusterClient`、`SentinelClient` 通过生成的 `*_command.cj` 中 `extend X <: Command` 实现；`StaticSentinelClient` 直接 `<: Command & UnavailableSwitch`；`UnavailableNodeCommand` 直接 `<: Command`。
- 现有扫描能力：`SingleClient.scan`（`single_client.cj:5038`）、`ClientPool.scan`（`client_pool_command.cj:1704`，走 `doExecute`）、`MasterSlavePool.scan`（`master_slave_pool_command.cj:1977`，走 `doExecuteMaster`）均已存在；`MultiPool.scan`、`MultiMasterSlavePool.scan`、`ClusterClient.scan` 明确抛「不支持」。因此**单节点无需新增私有 `scan`**，直接复用既有 `scan` 语义。
- 既有「跨节点能力不进接口」的文档口径（`f_redis/docs/02-命令接口规范.md` §4.4）与本次需求冲突；本次按需求在 `Command` 增加复合便利方法 `delKeys`，并修订该口径。
- 多主池已有 `broadcast` 的「全部节点尝试 + 汇总失败抛 `BroadcastException` + 字典序」先例（`MultiPool.broadcast`、`MultiMasterSlavePool.broadcast`、`ClusterClient.broadcast`）。
- 已验证（`cjc 1.3.0-alpha` 探针）：
  1. 仓颉接口可声明带函数体的默认方法；默认重载 `delKeys(pattern)` 内调用 `delKeys(100000, pattern)` 能正确分派到 2 参实现。
  2. 通过 `extend X <: Command` 实现接口的类型（如 `ClientPool`）自动获得接口默认方法，且可在具体类型静态类型上直接调用。
  3. 类体内定义的 `public func delKeys` 可满足另一文件 `extend X <: Command` 的接口一致性（与现有 `close()`/`isClosed()` 同模式）；但类体方法**不能**调用 `extend` 块中定义的成员（如生成的 `scan`/`del`），需通过类自身持有的 `SingleClient` 或 `Command` 引用调用。

## Goals / Non-Goals

**Goals：**

- 在 `Command` 上提供 `delKeys(scanSize: Int64, pattern: String): Int64` 与带默认实现的 `delKeys(pattern: String): Int64`（等价 `delKeys(100000, pattern)`）。
- 单节点拓扑（`SingleClient` / `ClientPool` / `MasterSlavePool`）按 `SCAN` 游标循环、分批 `DEL`，返回实际删除键数。
- 多节点拓扑（`MultiPool` / `MultiMasterSlavePool` / `ClusterClient`）逐主调用 `delKeys` 并汇总；动态/静态哨兵委派当前内部池；占位命令按统一异常契约失败。
- 保持既有 22 个分类接口、614 个命令方法、`docs/03` 清单与签名基线不变；同步生成器、文档与测试。

**Non-Goals：**

- 不为 `MultiPool` / `MultiMasterSlavePool` / `ClusterClient` 实现公开 `SCAN` 命令（仍按既有契约抛不支持）。
- 不新增 `UNLINK` 变体、不新增 `allowPartial` 参数、不更改门面 `Redis` 的工厂签名。
- 不做失败回滚（多页/多主删除天然非原子）；不修改 `KeyIterator`、不新增依赖、不升级模块版本号。
- 不重写生成器既有漂移部分；不重跑会覆盖既有手改的 `--emit-all`。

## Decisions

### D1. 接口位置与默认重载

在 `f_redis/src/command/command.cj` 的 `Command` 接口内直接增加：

```cangjie
public interface Command <: Resource & ... & GenericCommand & BloomCommand {
    func delKeys(scanSize: Int64, pattern: String): Int64
    func delKeys(pattern: String): Int64 {
        delKeys(100000, pattern)
    }
}
```

- **理由**：需求明确写在 `Command`；放根接口可让所有拓扑返回类型直接可用，且 1 参重载只需接口默认实现一次，`UnavailableNodeCommand`、`SingleClient`、`extend` 生成的各池实现都自动继承（探针已验证，含 extend 实现）。
- **备选**：放 `GenericCommand`（需改接口生成顺序与实现路径，收益相同）；在各实现类重复单参重载（重复且易漂移）——均不采纳。
- `UnavailableNodeCommand` 仅需实现 2 参重载（抛 `UnavailableNodeException(peer)`），1 参经默认实现调用后同样抛出。
- 生成器更新：`gen_commands.py` 的 `command_root` 加入上述接口体；`unavailable_class` 追加 2 参占位实现。`--check-cj` 要求生成的 `command.cj`/`unavailable.cj` 与手工补丁逐字节一致。

### D2. 单节点算法与删除命令

```
const DEL_KEYS_BATCH_SIZE = 1000        // 单批 DEL 的键数上限（私有常量）
if scanSize <= 0 -> throw RedisErrorException("scanSize must be positive")
cursor = 0; deleted = 0
loop:
    (next, keys) = scan(cursor, matchCmdPattern: Some(pattern), count: Some(scanSize))
    var offset = 0
    while offset < keys.size:            // 整页键必须再分批，禁止整页一次 DEL
        end = min(offset + DEL_KEYS_BATCH_SIZE, keys.size)
        deleted += del(keys[offset..end])
        offset = end
    cursor = next
    if cursor == 0: break
return deleted
```

- **单页巨量键必须二次分批删除**：`SCAN` 的 `COUNT` 仅是提示，单页可能返回远超 `scanSize` 的键（几十万/上百万），把整页 `keys` 一次性传给 `del(Array<String>)` 会构造超大命令甚至导致客户端/服务端挂死。因此每个单节点实现按私有常量 `DEL_KEYS_BATCH_SIZE = 1000` 对 `scan` 返回的页内键切片（`keys[offset..end]`，`Array` 切片返回新数组）逐批调用 `del`，每批独立累加服务端 `DEL` 回复；`MasterSlavePool` 每批成功后对**该批键**调用 `markWriteKeys(batch)`。`del(Array<String>)` 的实参长度始终不超过 1000。
  - **备选**：把 `scanSize` 同时当删除批大小——拒绝，`COUNT` 不是服务端返回数量的硬上限，无法保证 `DEL` 实参有界；逐键单发 `DEL`——拒绝，百万键会产生百万次 RTT；使用 pipeline 批量——不在本模块现有公开能力内且非需求范围。
- **删除动词选 `DEL`（`del(keys)`）**：与函数名 `delKeys` 一致；`UNLINK` 作为可选优化未在需求中提出，留作后续独立变更。
- **终止判据是返回游标为 0**：空页但游标非 0 必须继续（`KeyIterator` 文档同口径）；首次 `SCAN` 返回空页且游标 0 时不发送 `DEL`（Redis `DEL` 空参数是语法错误）。
- **`scanSize` 校验**：`<= 0` 在最新入口直接抛 `RedisErrorException`；`COUNT` 仅是服务端提示，不作为批量大小依据。
- **`pattern` 原样传给 `SCAN MATCH`**：`"*"` 表示全键；空串也交由服务端语义处理，不做额外校验。
- **返回值**为所有页内各批 `DEL` 回复之和（实际删除数，可能小于扫描键数：键已过期或重复返回）。
- **分批上限的落点**：`DEL_KEYS_BATCH_SIZE = 1000` 作为各单节点实现文件内的私有常量（`SingleClient`、`ClientPool`、`MasterSlavePool` 各自持有），不新增公开 API/参数；多节点/哨兵/集群实现只调用单节点实现，因此天然继承分批删除，不再各自切片。
- **单连接还是逐页借还**：`SingleClient` 只持一条连接；`ClientPool` 借出一条连接（`borrowRaw`）后在该连接上循环调用 `SingleClient.scan`/`SingleClient.del`，完成后按结果 `releaseClient`/`releaseClientAfterFailure`；`MasterSlavePool` 通过 `borrow()` 借 active 主连接，循环扫描/删除并逐批 `markWriteKeys(keys)`，结束后 `release`/`releaseAfterFailure`。
  - **理由**：类体方法无法调用 `extend` 的 `scan`/`del` 成员，直接调 `SingleClient` 的公开命令方法最直接；一次借还避免每页重复健康检查，且 `MasterSlavePool` 能在每批 `DEL` 后调用 `markWriteKeys` 保持读己之写。
  - **备选**：在生成的 `*_command.cj` 中追加循环并逐页借还（更贴近现有委派风格，但需同时改生成器与三个大文件，或承担再次生成被覆盖风险）；`ClientPool.delKeys` 委托 `SingleClient.delKeys`（不能为 `MasterSlavePool` 提供逐批写标记）——不采纳。
- **复用现有 `scan`**：单节点三类型均已实现 `scan`，无需新增私有 `scan` 辅助。

### D3. 多节点遍历与失败聚合

- `MultiPool.delKeys`：取 `snapshotPools()`/`sortedNodes()` 的字典序主节点列表，逐节点调用该 `ClientPool.delKeys(scanSize, pattern)` 并累加。
- `MultiMasterSlavePool.delKeys`：取 `snapshotShards()` 的主节点字典序列表，逐分片调用该 `MasterSlavePool.delKeys(scanSize, pattern)` 并累加。
- `ClusterClient.delKeys`：取当前槽表 `allNodes()`（`SlotTable.allNodes(): HashSet<String>`，`slot_table.cj:156`）全部主节点并排序；对每个主节点经 `poolForNode(node)` 执行节点级 `SCAN` 扫描本节点键，页内键按 `slotOf` 分组、组内每批最多 1000 键，再通过 `doExecuteSlot` 按槽路由（`MOVED`/`ASK`/`CLUSTERDOWN` 修正）执行 `DEL`——集群单条多键命令要求键同槽，禁止把跨槽页键一次性传 `del(Array<String>)`；逐节点累加删除数。
- **失败策略**：每个实现先校验 `scanSize > 0`；对每个主尝试执行，单主异常记入失败列表并继续其余主；全部尝试后若失败列表非空，抛 `BroadcastException("delKeys failed on N node(s): <peer>=<msg>; ...")`；全部成功返回累加值。失败前已成功的删除不回滚、不单独返回计数（与 `broadcast` 的「先全部尝试再抛」一致；`BroadcastException` 已在三处类导入）。
- **节点集合/可用性**：`MultiPool` 中已按 `kickUnavailable` 摘除的节点不在 `pools` 快照内 → 自然跳过；保留在 `pools` 但已关闭/不可用的节点会在调用时失败并进入失败列表。`MultiMasterSlavePool` 同理按 `masters` 快照（不可用分片保留时失败上报）。集群节点下线的旧池在槽表刷新后已被移除；对槽表中列出的主节点逐一执行。
- **备选**：遇首个错误立即抛出（更简单但「遍历每个主」不完整）；跳过失败节点静默返回成功数（丢失错误信号）——不采纳。

### D4. 动态哨兵、静态哨兵与占位命令

- `SentinelClient.delKeys(scanSize, pattern)`：类内方法，实现为 `shard().delKeys(scanSize, pattern)`（`shard()` 在 `sentinel_client.cj`，懒发现/降级重探测；返回的 `Command` 可能是四种池之一或占位）。多 `masterNames` 时 dataPool 为 `MultiPool`/`MultiMasterSlavePool`，自然逐主汇总。
- `StaticSentinelClient.delKeys`：由生成器 `emit_static_sentinel` 输出 `return doExecute({ shard: Command => shard.delKeys(scanSize, pattern) })`（与其余 614 个委派方法同模式），内部池决定单/多主语义。
- `UnavailableNodeCommand.delKeys`：2 参抛 `UnavailableNodeException(peer)`；1 参继承默认实现后也抛同异常。

### D5. 代码落点与生成器策略

- **生成产物（必须同步生成器）**：
  - `gen_commands.py`：`command_root`（D1）、`unavailable_class`（D1）、`emit_client`（在 `SingleClient` 类体加入 D2 循环，直接调 `this.scan`/`this.del`）、`emit_static_sentinel`（D4 委派）。
  - 手工同步对应文件：`src/command/command.cj`、`src/command/unavailable.cj`、`src/client/single_client.cj`、`src/sentinel/static_sentinel_client.cj`，使其与模板输出一致。
  - **注意**：仓库现有 `--emit-all` 与手改存在既有差异（`single_client.cj` 的 import 清理、`cluster_client_command.cj` 的日志增强），apply 时**不跑** `--emit-all`/`--emit-delegates` 全量重写，只做与模板一致的最小补丁，并保留既有改动。
- **手写类文件（不改 614 方法生成文件）**：
  - `src/pool/client_pool.cj`、`src/pool/master_slave_pool.cj`、`src/pool/multi_pool.cj`、`src/pool/multi_master_slave_pool.cj`、`src/sentinel/sentinel_client.cj` 新增类内 `public func delKeys`（D2–D4 逻辑）。这些类已有 `extend X <: Command`，类内 public 方法即可满足一致性（`close`/`isClosed` 已同模式）。`ClusterClient` 的 `delKeys` 因需调用 `extend` 内的 `doExecuteSlot` 做槽路由，放在生成的 `src/cluster/cluster_client_command.cj` 扩展中（同时新增 class 内 `masterNodes()` 提供槽表主节点字典序快照，生成器 `cluster_del_keys_lines` 支持重新生成）；`ClusterClient_delKeys_test` 含跨槽页分组回归用例。
- **`scripts/README.md`**：补充生成器现已输出 `delKeys` 的说明，保留「22 个分类接口 614 方法不变、`Command` 另有 2 个 `delKeys` 重载」口径。

### D6. 文档同步

- `f_redis/docs/02-命令接口规范.md` §4.4：保留「跨节点键遍历/广播为池层便利 API」的主体，增加例外说明：`Command.delKeys` 是本需求显式引入的复合便利方法，不属于 Redis 命令覆盖计数（614 不变，`docs/03` 不新增条目）。
- `f_redis/docs/04-连接池设计.md`：在 §5.6 后新增 `delKeys` 小节，写明单节点游标循环与**页内键按固定上限（默认 1000）二次分批 `DEL`（禁止整页一次删除）**、多节点逐主字典序、失败 `BroadcastException`、非原子及已摘除节点跳过/失败节点上报、`DEL` 计数口径。
- `f_redis/docs/05-Sentinel设计.md`、`f_redis/docs/06-Cluster设计.md`：补充哨兵委派与集群覆盖槽表全部主节点（含懒建 Pool）的说明。
- `f_redis/README.md` 与 `f_redis/README_en.md`（中英成对）：能力表/API 段补充 `delKeys` 两个签名、单/多节点行为、`scanSize <= 0` 异常与失败语义；示例须可编译（单参/双参调用）。
- `f_redis/doc/spec/delKeys/`：propose 后放 `proposal.md`、`design.md`、`tasks.md` 与 `specs/f-redis/{command-api,connection-pooling,sentinel-topology,cluster-routing}/spec.md`；archive 后用最终版覆盖。

### D7. 测试策略（TDD）

- **`command/Command_test.cj`**：占位命令 `delKeys(10, "k:*")` 与 `delKeys("k:*")` 都抛带 `host:port` 的 `UnavailableNodeException`。
- **`client/SingleClient_delKeys_test.cj`**（新，`package fountain::f_redis.client`，用 `TestFakeRedis` + `Resp`/`SingleClient`）：多页游标推进与 `DEL` 分批、**单次 `SCAN` 返回超上限键（如 2500 个）时按 1000/1000/500 拆成 3 条 `DEL`、无一条超过上限**、空页非零游标继续、无键不发 `DEL`、`delKeys(pattern)` 使用 `COUNT 100000`、`MATCH` 透传、`scanSize<=0` 抛 `RedisErrorException` 且不发命令。
- **`pool/ClientPool_delKeys_test.cj`**（新）：`ClientPool.regular` 上同样验证游标循环、**单页超上限键的二次分批 `DEL`**、`DEL` 仅非空批、返回值累加、非法 `scanSize`、命令序列（SCAN/DEL 交替）与连接归还。
- **`pool/MasterSlavePool_delKeys_test.cj`**（新）：master/replica 两个假服务端；断言 `SCAN`/`DEL` 只出现在 master、replica 无相关命令；**单页超上限键分批 `DEL` 且每批键均被标记写键**；多批删除后 `hasPendingWrite` 为真且同线程后续 `get` 走 master；从分片不参与。
- **`pool/MultiPool_delKeys_test.cj`**（新）：两个 master 假服务端各自返回不同游标页（其中一个单页返回超上限键，验证分批语义在逐主调用下仍成立），断言两个主都收到 `SCAN`/`DEL`、返回值求和；一个主在 `SCAN` 返回错误时断言另一主仍被删除且最终抛 `BroadcastException`（消息含失败节点）；全部成功不抛。
- **`pool/MultiMasterSlavePool_delKeys_test.cj`**（新）：两个分片（含从节点）测试逐主删除汇总、从节点不参与、失败聚合。
- **`sentinel/SentinelClient_delKeys_test.cj` / `StaticSentinelClient`**（新增或扩展 `FacadeTopology_test.cj`）：动态哨兵发现单主后删除；多主/多分片拓扑逐主汇总；`Redis.sentinel(shards)`（`StaticSentinelClient`）分别包装单节点/主从/多主池委派删除；占位态抛 `UnavailableNodeException`。
- **`cluster/ClusterClient_delKeys_test.cj`**（新）：`CLUSTER SLOTS` 返回两个主节点，未路由过第二个节点时 `cluster.delKeys` 仍覆盖两主并求和；单主失败时另一主仍被处理且抛 `BroadcastException`；单页返回跨槽键时按槽分组、每条 `DEL` 同槽且不触发假服务端 `-CROSSSLOT`；`cluster.scan(...)` 仍抛 `RedisErrorException`。
- **断言纪律**：所有测试用 `try/finally` 关闭池/假服务端/`SingleClient`；不用恒真断言；先确认失败（编译缺方法 → 补声明/占位见断言失败）再实现转绿。

## Risks / Trade-offs

- [单次 `SCAN` 返回几十万/上百万键，整页一次 `DEL` 会构造超大命令导致客户端或服务端挂死] → 单节点实现在页内再按 `DEL_KEYS_BATCH_SIZE = 1000` 切片逐批 `DEL`，`del(Array<String>)` 实参始终有界；测试用 2500 键页断言 1000/1000/500 三条 `DEL`。仍存在的极端情况是单个键名/值极大时命令字节数偏大，但属于单键本身大小，不由批量条数放大。
- [大规模删除不是原子操作，且 `SCAN` 可能重复/漏键（服务端语义）] → 文档明确按 `DEL` 实际返回计数，非强一致清单；多主部分失败时已删键不回滚，`BroadcastException` 标明失败主。
- [单节点 `delKeys` 在一次调用内持有一条池连接] → 长时间大库扫描会占用一个连接；`scanSize` 可控、连接池 `maxSize` 可调，文档提示长任务建议独立拓扑/充足容量。若后续要求逐页借还，可在不改 API 的前提下调整实现。
- [`scanSize` 直接作为 `COUNT`] → 过大可能加重服务端单页开销，过小增加 RTT；默认 100000 按需求固定，允许调用方显式传 `delKeys(scanSize, pattern)` 调优。
- [多主失败聚合会丢失成功主计数] → 与既有 `broadcast` 一致：失败时抛 `BroadcastException` 不返回部分结果；异常消息需包含失败节点与原因。
- [集群 `delKeys` 首次会为槽表全部主节点建池] → 可能建立到此前未路由节点的连接；这是覆盖全部主的必然代价，文档说明。
- [集群单页 SCAN 返回的键跨多个槽，直接多键 `DEL` 会触发服务端 `CROSSSLOT`] → `ClusterClient.delKeys` 在每节点内按 `slotOf` 分组、组内按 1000 键/批并经 `doExecuteSlot` 路由删除；`ClusterClient_delKeys_test.delKeysGroupsPageBySlotAndAvoidsCrossSlotDel` 用会返回 `-CROSSSLOT` 的假服务端回归验证。
- [生成器与手改漂移] → 只做定向补丁；用 `python scripts/gen_commands.py --check-cj`、`--check`、`--check-snapshot` 与全量 `cjpm test` 验证；不运行会覆盖既有漂移修复的 `--emit-all`。
- [`MasterSlavePool` 的 `markWriteKeys` 仅保留线程内最近 128 个键] → 大批量删除后更早的键可能不再标记；与既有写命令语义一致，文档提示。
- [接口新增抽象方法] → 模块外若存在自定义 `Command` 实现需补 `delKeys(scanSize, pattern)`；本仓库实现全部覆盖。

## Review Points（待评审确认的默认取舍）

1. 删除动词默认用 `DEL`（`del(keys)`）而非 `UNLINK`；如希望改用 `UNLINK` 请评审时指出。
2. 页内键删除默认按固定上限 **1000 个键/批** 切片（`DEL_KEYS_BATCH_SIZE = 1000`，私有常量、不改 API）；如希望调整上限（如 100/500/1000）请评审时指出。
3. 多主失败策略默认为「全部主都尝试，最后抛 `BroadcastException`」；如希望「首个失败立即抛」请指出。
4. `scanSize <= 0` 默认抛 `RedisErrorException`；如希望回退到默认值 100000 请指出。

## Migration Plan / Compatibility

- 无数据迁移，无新增依赖；`Redis` 门面签名不变。
- 对现有调用方为增量能力；外部扩展若实现 `Command`，需实现 2 参 `delKeys`，1 参默认实现自动获得。
- 若需回退，仅移除 `Command` 两个声明、对应实现、生成器模板与文档/测试；不影响既有 22 接口与命令实现。
