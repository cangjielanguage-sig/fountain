# f_redis 模块审查报告

- **审查日期**：2026-12-19
- **模块路径**：`f_redis`（164 个文件：120 个 `.cj` + 44 个 `.md`）
- **基线**：分支 `feature/redis` → `master` 的 diff（f_redis 为新增模块；除标注存量外均属本次改动）
- **审查重点**：全模块文档与实现一致性（§13/§14）、正确性与契约、命令参数拼装与回复转换、转换器与值层契约、连接池/读写分流/读己之写/阻塞池/并发锁与资源释放、RESP 编解码/握手/超时/订阅线程安全、Sentinel/Cluster 拓扑与路由、死代码与重复逻辑机械检查、性能与内存可行性（无基线数据仅列待验证假设）
- **报告版本**：v1（合并 `reviews/202612191914_f_redis/parts/f_redis.part01.md`…`part20.md` 共 20 份子轮报告；同日无重审）

## 发现

> 已按严重程度（严重 → 一般 → 轻微）合并排序；跨子轮同一根因条目已合并并列出全部位置。共 176 条（严重 33 / 一般 65 / 轻微 78），其中存量 1 条。

### [严重] 命令参数拼装缺少选项组引导关键字，启用相关选项即发送非法 Redis 命令

- **位置**：`f_redis/src/client/single_client.cj:6001-6004`（`zinter`）、`:6028-6031`（`zinterstore`）、`:6295-6298`（`zunion`）、`:6313-6316`（`zunionstore`）、`:1950-1953`（`ftCreate`）、`:2377-2380`（`ftCreateifnx`）、`:1028-1031`（`clientList`）、`:1010-1019`（`clientKill`）、`:1548-1550`（`commandList`）、`:3766-3769`（`moduleLoadex`）、`:3226-3228`（`jsonArrpop`）、`:3285-3287`（`jsonGet`）、`:3298-3300`（`jsonMerge`）、`:3380-3386`（`jsonSet`）、`:2091-2092`（`ftHybrid`）、`:5179-5184`（`tsMrange`）、`:5229-5234`（`tsMrevrange`）、`:1279-1287`（`clusterMigration`）、`:1408-1412`（`clusterSyncslots`）
- **来源**：本次改动（分支新增文件；生成提交 `40ce0ef9`）
- **判据**：review-checklist §10 正确性 / 命令编解码；对照 `f_redis/docs/03-命令覆盖清单/*.md` 的语法列
- **证据**：静态确定 —— 代码直接追加了枚举选项字面量，但缺少语法要求的组关键字；按 `RESP` 发送后服务端会回语法错误
- **描述**：
  - `ZINTER`/`ZINTERSTORE`/`ZUNION`/`ZUNIONSTORE` 语法为 `[AGGREGATE SUM|MIN|MAX|COUNT]`，实现只发 `SUM`/`MIN`/`MAX`/`COUNT`；
  - `FT.CREATE` 与 `FT._CREATEIFNX` 语法为 `[ON HASH|JSON] [INDEXALL ENABLE|DISABLE]`，实现只发 `HASH`/`JSON`/`ENABLE`/`DISABLE`；
  - `CLIENT LIST` 缺 `TYPE`；`CLIENT KILL` 缺 `TYPE` 与 `SKIPME`；`COMMAND LIST` 缺 `FILTERBY`；`MODULE LOADEX` 的 `names` 缺 `CONFIG` 前缀；
  - JSON 族 `FORMAT` 缺 `FORMAT`（`jsonArrpop`/`jsonGet`/`jsonMerge`/`jsonSet`），`jsonSet` 的 FPHA 选项缺 `FPHA`；
  - `FT.HYBRID` 的 `ADHOC`/`BATCHES` 缺 `POLICY`；`TS.MRANGE`/`TS.MREVRANGE` 的 `mid`/`start`/`end`/`+`/`-`/`~` 缺 `BUCKETTIMESTAMP`；
  - `CLUSTER MIGRATION` 不输出 `IMPORT`/`CANCEL`/`STATUS`；`CLUSTER SYNCSLOTS` 不输出 `SYNC`，且 `taskIds` 只有二元组，无法组成 `SYNC task-id start-slot end-slot` 三元组。
- **建议**：在生成器与实现中补齐选项组引导关键字，并对每个带枚举/组选项的命令补“捕获请求数组断言 argv”的假服务端单测。

### [严重] JSON 系列命令统一走 `asJson`，integer/array/OK 等真实回复一律抛异常

- **位置**：`f_redis/src/client/single_client.cj:3185-3422`（如 `jsonArrappend:3185`、`jsonArrindex:3194`、`jsonArrinsert:3205`、`jsonArrlen:3215`、`jsonArrtrim:3235`、`jsonClear:3245`、`jsonDebug:3253`、`jsonDel:3263`、`jsonForget:3271`、`jsonMerge:3293`、`jsonMget:3305`、`jsonMset:3313`、`jsonObjkeys:3349`、`jsonObjlen:3357`、`jsonResp:3365`、`jsonSet:3373`、`jsonStrappend:3391`、`jsonStrlen:3400`、`jsonToggle:3408`、`jsonType:3416`；另 `jsonArrpop:3232` 多路径数组回复同样不匹配）
- **来源**：本次改动
- **判据**：review-checklist §10 正确性；§11 契约与实现不符
- **证据**：静态确定 —— `asJson` 定义在 `f_redis/src/value/convert.cj:91`，只调用 `asString`（仅接受 bulk/simple/verbatim，`f_redis/src/convert/convert.cj:34-47` 对 `ReplyInteger`/`ReplyArray` 直接抛 `RedisErrorException`）；而 RedisJSON 的 `JSON.ARRLEN`/`JSON.DEL`/`JSON.CLEAR`/`JSON.STRLEN`/`JSON.OBJLEN`/`JSON.TOGGLE` 等返回 Integer，`JSON.ARRAPPEND`/`JSON.ARRINSERT`/`JSON.MGET`/`JSON.OBJKEYS`/`JSON.RESP` 返回 Array，`JSON.SET`/`JSON.MSET`/`JSON.MERGE` 返回 Simple `OK`（`JsonValue.fromStr("OK")` 也不是合法 JSON）
- **描述**：服务端已成功执行命令，但客户端在类型转换阶段抛异常；`JSON.TYPE` 的 bulk 类型名（`object`/`string`）也会被当作 JSON 文本解析而失败。整族 JSON 能力在正常回复上大多不可用。
- **建议**：按每条 JSON 命令的真实回复形状分别转换（Integer→`JsonInt`、Array→`JsonArray`、OK→`Bool`/状态，或先把 `JsonCommand` 待定返回类型 T 定型）；`JSON.GET`/`JSON.ARRPOP` 多路径与单路径分别处理。

### [严重] 多条命令的回复转换与接口返回类型与 Redis 真实回复形状不符（成功即抛异常或静默错乱）

- **位置**：
  - 实现转换：`clientId` `f_redis/src/client/single_client.cj:991-995`（`CLIENT ID` 返回 Integer，`asStringOrEmpty` 抛异常）；`clusterKeyslot` `:1252-1257`（`CLUSTER KEYSLOT` 返回 Integer，同样抛异常）；`clusterBumpepoch` `:1163-1167`（Bulk string，`asBool` 不接受 `ReplyBulk`）；`clientKill` `:1005-1022`（oldFormat 返回 Simple `OK`，`asInt` 不接受 `ReplySimple`）；`ftTagvals` `:2339-2344`（返回 Array，`asStringOrEmpty` 抛异常）；`lcs` `:3497-3506`（带 `LEN` 返回 Integer、带 `IDX` 返回 Map/Array，`asString` 抛异常）；`set` `:4317-4334`（带 `get: true` 返回旧值 Bulk 或 nil，`asBool` 对 Bulk 抛异常，旧值不存在又误导性返回 false）；`pubsubNumsub` `:4033-4039`、`pubsubShardnumsub` `:4049-4054`（`PUBSUB NUMSUB` 返回扁平 `[channel, count, ...]` Array，`asStringIntPairs` 要求嵌套 pair 数组，抛异常；`value/convert.cj:294` 已有 `asStringIntMap` 却未使用）；`zrange` `:6129`、`zrevrange` `:6229`、`zrangebyscore` `:6158`、`zrevrangebyscore` `:6258`（`WITHSCORES` 被 `resp/normalize.cj:38-42` 折成嵌套 pair 数组，但实现用 `asStringList` 读取）；`zscan` `:6269-6276`（RESP2 第二层为扁平 member/score 序列，`asCursorScored` `convert.cj:343` 要求嵌套 pair，`normalizeReply` 未覆盖 `ZSCAN`）；`xpending` `:5839-5850`（默认汇总形态 `[count, min, max, [consumer, count]...]`，`asFlatMap` 按顶层扁平键值对解析，得到错乱 Map 且不报错）
  - 接口返回类型（根因层）：`f_redis/src/command/bloomcommand.cj:50`（`cmsIncrby(...): Int64`）、`:55`（`cmsQuery(...): Int64`）、`:57`（`tdigestByrank(...): Int64`）、`:58`（`tdigestByrevrank(...): Int64`）、`:59`（`tdigestCdf(...): Float64`）、`:66`（`tdigestRank(...): Int64`）、`:68`（`tdigestRevrank(...): Int64`），对照同文件 `:65` `tdigestQuantile: ArrayList<Float64>`；`clustercommand.cj:40`（`clusterKeyslot(key): String`）；`connectioncommand.cj:31`（`clientId(): String`，而同文件 `:33` `idClientId!: ?Int64`、`:43` `clientId: Int64`）；`stringcommand.cj:39`（`lcs(...): ?String`，却带 `len!`/`idx!` 返回异型）；`streamcommand.cj:48`（`xpending(...): HashMap<String, String>`，无法同时表达摘要 4 元组与条目列表）；待确认补充 `sortedsetcommand.cj:34` `zincrby(increment: Int64)`（同族 `zadd` 分数为 `Float64`）
- **来源**：本次改动（实现与接口均为 feature/redis 新增/重生成；part07 接口由 `gen_commands.py` 生成，blame `9723b9d6ae`，bloom 变体来自 `8f09d58ccf`/`7d3902ff6`）
- **判据**：review-checklist §10 正确性 / §11 契约与实现不符、错误处理、静默数据错误 / §14 功能完备性
- **证据**：静态确定 —— 转换函数实现与 Redis 协议回复形状直接比对；`Normalize_test.cj:98-115` 明确断言 `ZRANGE ... WITHSCORES` 会被折成嵌套 pair，而 `single_client.cj` 仍按字符串列表解析；`commands.json` 的 `CMS.INCRBY`/`CMS.QUERY` summary 写 “one or more items”/“Returns the count for one or more items”、`TDIGEST.BYRANK/BYREVRANK/CDF/RANK/REVRANK` 均写 “for each input …”（参数为可变长值列表），接口却只回单个标量，实现 `single_client.cj:1431,1482,4738-4759,4817,4832` 沿 `asInt/asFloat`，多元素数组回复必失败；`CLUSTER KEYSLOT`/`CLIENT ID` 协议返回整数，与 `Int64` 槽/客户端 ID 参数冲突
- **描述**：多处公开命令服务端成功执行后客户端抛 `RedisErrorException("expected ...")`，调用方无法使用；`xpending` 还会把错误结构静默返回给业务；接口签名与真实回复语义不一致使 10+ 个实现与生成器按错误静态类型转换，这是上游根因（part07 #2 已注明与 part04 #3 合并计一条）
- **建议**：逐条按协议回复形状选择/补充转换函数：`zrange` 族 `withscores` 返回 `ArrayList<(String, Float64)>` 或明确扁平列表并关闭归一化；`xpending` 改结构化类型或 `PendingReply`；`clientId`/`clusterKeyslot` 返回 `Int64`；`lcs` 按 `len/idx` 分型或改结构化/`PendingReply`；`pubsub*numsub` 使用扁平 `asStringIntMap`；`cmsIncrby/cmsQuery` 改 `ArrayList<Int64>`、`tdigestByrank/Byrevrank` 改 `ArrayList<Float64>`、`tdigestCdf/Rank/Revrank` 改 `ArrayList<Float64>/ArrayList<Int64>`（或明确单值专属方法并移除数组入参）；核对 `zincrby` 增量类型并同步 `commands.json`、docs/03、接口、实现与签名基线；在 RESP2/RESP3 补齐上述命令的回复形状单测。

### [严重] 毫秒计时的超时参数按“秒”编码，偏移 1000 倍；`CLIENT UNBLOCK` 多拼一个数值参数

- **位置**：`f_redis/src/client/single_client.cj:70-78`（`elem(Duration)` 统一编码为秒字符串）；调用点 `:1061`（`clientPause`）、`:3715`（`migrate`）、`:5566`（`wait`）、`:5575`（`waitaof`）、`:1814`（`ftAggregate`）、`:2120`（`ftHybrid`）、`:2243`（`ftSearch`）、`:4941`/`:4948`（`tsAdd`）、`:4972`（`tsAlter`）、`:4999`（`tsCreate`）、`:5057`（`tsDecrby`）、`:5114`（`tsIncrby`）；`:1124`（`clientUnblock`）
- **来源**：本次改动（`elem(Duration)` 由提交 `a10d1a89` 为阻塞命令改为秒编码，但未区分毫秒字段）
- **判据**：review-checklist §10 正确性 / 外部协议契约
- **证据**：静态确定 —— `CLIENT PAUSE`、`WAIT`、`WAITAOF`、`MIGRATE`、`FT.SEARCH/AGGREGATE/HYBRID` 的 `TIMEOUT`、`TS.*` 的 `BLOCK` 在 Redis 协议中均以毫秒计；当前 `Duration.second` 被编码成 `"1"`，服务端按 1 毫秒解释（如 `WAIT 1 timeout` 实际几乎立即超时，`CLIENT PAUSE 1s` 只暂停 1ms）。`CLIENT UNBLOCK` 语法为 `CLIENT UNBLOCK client-id [TIMEOUT|ERROR]`，`TIMEOUT` 没有数值参数，`clientUnblock(timeout: Some(...))` 会发送 `TIMEOUT <值>` 非法 token。
- **建议**：把 `elem(Duration)` 保留给秒语义的阻塞命令（`BLPOP`/`BLMOVE` 等）；新增毫秒编码（例如 `elemMillis(Duration)`）供 `CLIENT PAUSE`/`WAIT`/`WAITAOF`/`MIGRATE`/`FT.* TIMEOUT`/`TS.* BLOCK` 使用；`clientUnblock` 的 `timeout` 改为 `Bool` 或仅输出 `TIMEOUT` 标记，不要带数值。补真实/假服务端 argv 断言。

### [严重] 刷新槽表失败路径未关闭 `Resp` 连接，失败重试路径上 TCP 句柄无界泄漏

- **位置**：`f_redis/src/cluster/cluster_client.cj:109-120`（尤其 `111-114`）
- **来源**：本次改动（blame：`cluster_client.cj:111-113` 为 `87eaa34977` / `ce5852f4e4`）
- **判据**：review-checklist §11（资源不对称：打开未关、异常跳过释放）、§5（无界泄漏）
- **证据**：静态确定 —— `refreshSlotsFrom` 每次种子循环内新建 `let resp = Resp(seed)`（`:111`），该构造函数会 `TcpSocket` 建连并做 HELLO 握手（`resp/resp.cj:41-84`）；随后 `let reply = resp.execute("CLUSTER", ["SLOTS"])`（`:112`）一旦抛出 `ConnectionException` / `RedisErrorException`（超时、对端错误、协议异常），`resp.close()`（`:113`）被跳过，`catch (e: Exception)`（`:117`）直接吞下并尝试下一个种子。`Resp` 持有 `TcpSocket`，只有 `close()` 才会 `socket.close()`（`resp.cj:233-239`），无析构兜底。触发路径频次很高：每条连接失败的命令都会走 `doExecuteSlot` 的 `ConnectionException` 分支调用 `refreshSlotsQuietly()`（`cluster_client_command.cj:70-72`），MOVED / CLUSTERDOWN / 周期刷新 / 手动 `refreshSlots()` 也会触发；每次刷新对每个失败种子泄漏 1 个 fd。持续故障期间 fd 无界增长，最终耗尽进程 fd / 连接资源
- **建议**：在 `refreshSlotsFrom` 用显式释放路径（`try { ... } catch ... finally { resp.close() }`，或在执行前先 `try` 包裹并在成功/失败两分支都 close），`reply` 解析/`applySlotsLocked` 放在连接关闭之后；补一条“种子 execute 抛错后连接已关闭”的用例

### [严重] `close()` / `isClosed()` 与 `pools` 并发访问无同步，`close()` 非终态且与 `poolForNode` / 刷新互相竞态

- **位置**：`f_redis/src/cluster/cluster_client.cj:58`、`:211-240`、`:348-361`；对照 `:152-158`（`applySlotsLocked` 在 `mutex` 内改 `pools`）
- **来源**：本次改动（blame：`closed` 为 `f9878b8d40` / `ff039dca10`，`close`/`isClosed` 为 `87eaa34977` / `f9878b8d40`）
- **判据**：review-checklist §12.1（共享可变状态无保护、检查-然后-写入、迭代与修改并发、可见性）
- **证据**：静态确定 —— `closed` 是普通 `var`（`:58`），`isClosed()` 无锁/非原子读（`:348-350`），`close()` 先判 `if (closed)` 再写 `closed = true`（`:353-356`）构成 check-then-act 竞争：两线程并发 `close()` 会同时通过检查、双重关闭并同时遍历 `pools`。`close()` 遍历 `for ((_, p) in pools)`（`:357-359`）未持 `mutex`，而 `poolForNode` 在持 `mutex` 时执行 `pools[node] = shard`（`:238`），`applySlotsLocked` 在持 `mutex` 时执行 `pools.remove(node)`（`:157`）：`HashMap` 读写并发，属于数据竞争（可能崩溃或丢池/漏关）。另外 `poolForNode`（`:211-240`）与 `refreshSlots`（`:102`）均不检查 `closed`：`close()` 之后收到命令会重新建池并写回 `pools`，已关闭的连接池可被重新创建、永不关闭
- **建议**：`closed` 改为 `AtomicBool`（或全部在 `mutex` 下读写）；`close()` 在 `mutex` 内做一次“检查-置位-快照并清空 `pools`/`replicas`”，把快照中的池在锁外逐个 `close()`；`poolForNode` / `refreshSlotsFrom` 持锁后先判 `closed` 并抛“client closed”，`doExecuteSlot` 入口也检查 `isClosed()`；用并发 `close` + 并发 `get` 压力用例验证最终无新池、无重复关闭

### [严重] 拓扑刷新不更新已存在主节点的从节点配置，从节点变更后读分流继续使用旧拓扑

- **位置**：`f_redis/src/cluster/cluster_client.cj:134-164`、`:211-240`；对照 `f_redis/src/pool/master_slave_pool.cj:83-135`
- **来源**：本次改动（blame：`applySlotsLocked` 为 `ce5852f4e4` / `3aa09e5e9f` / `f9878b8d40`；`poolForNode` 为 `ce5852f4e4` / `b8669dd715` / `2ce85d0d65`）
- **判据**：review-checklist §11（语义/契约不符、现有代码 BUG）、正确性（拓扑一致性）
- **证据**：静态确定 —— `applySlotsLocked` 每次刷新重建了 `nextReplicas`（`:136-144`）并替换 `replicas` 映射（`:159-162`），但对 `pools` 只处理“节点已从主节点集合消失”的项（`:145-158`）；仍在槽表里的主节点继续保留旧 `MasterSlavePool`。`poolForNode` 命中缓存直接 `return c`（`:213-216`），不会再读 `replicas`。而 `MasterSlavePool` 在构造时就固定了 `hosts`/`configs`/`replicaOrder`（`master_slave_pool.cj:101-135`），没有更新从节点列表的 API。因此当某主节点的从节点增加、移除或地址变化（主故障切换、扩缩容、从节点迁移）时：`CLUSTER SLOTS` 已返回新从节点，但现有池仍向旧从节点读、永不使用新从节点；已被下线的旧从节点连接继续被使用直到池关闭。集群规格 `cluster-routing/spec.md:110-111` 要求“拉取全量槽区间并重建槽表，未变化的节点池复用”，复用条件应包含从节点集合未变。现有测试 `ClusterClient_test.cj:390-445` 只测初次建池，未覆盖从节点变更
- **建议**：在 `applySlotsLocked` 对比当前池的从节点集合：主节点仍在但 `slaveConfigs` 与池构造时不一致时，新建 `MasterSlavePool` 原子替换 `pools[node]`（替换后把旧池加入锁外关闭列表）；或给 `MasterSlavePool` 增加原子替换副本拓扑的方法。补“刷新后从节点列表变更 → 读请求改走新从节点、旧池关闭”的测试

### [严重] 多键命令同节点/同分片校验漏检：`PFMERGE` / `CMS.MERGE` / `SORT ... STORE` 等只按目标键路由（Cluster / MultiPool / MultiMasterSlavePool 三层）

- **位置**：
  - Cluster 层 `f_redis/src/cluster/cluster_client_command.cj:691-693`（`cmsMerge`）、`:1636-1638`（`pfmerge`）、`:2552-2554`（`sortStore`）；对照已正确校验的 `:321-326`（`bitop`）、`:755-759`（`copy`）、`:1070-1074`（`geosearchstore`）
  - MultiPool 层 `f_redis/src/pool/multi_pool_command.cj:695-697`（`cmsMerge(key, sources, weights!, weights2!)` 只路由 `key`）、`:1649-1651`（`pfmerge(destkey, sourcekeys!)` 只路由 `destkey`）、`:2607-2609`（`sortStore(key, destination, ...)` 只路由 `key`）；同类外部键 `:1945-1951`（`sort` / `sortRo` 的 `byPattern`、`getPatterns` 只按 `key` 路由）
  - MultiMasterSlavePool 层 `f_redis/src/pool/multi_master_slave_pool_command.cj:819-824`（`cmsMerge` 仅 `peerOf(key)`）、`:2034-2039`（`pfmerge` 仅 `peerOf(destkey)`）、`:3300-3305`（`sortStore` 仅 `peerOf(key)`）；同类外部键 `:2412-2417`（`sort` 的 `byPattern`/`getPatterns`）、`:2419-2422`（`sortRo` 同）
- **来源**：本次改动（cluster 层 blame `87eaa34977` / `7d3902ff69`；MultiPool 文件相对 `master` 为 `A` 新增；MultiMasterSlavePool blame `2c1aff1f8` / `2db8f8022`，均为 feature/redis 分支）
- **判据**：review-checklist §11（边界/契约不符）、§10（正确性）、§2（同类实现漂移）；集群规格 `doc/spec/f-redis-client/specs/f-redis/cluster-routing/spec.md:71-78`（多键命令 MUST 同一槽/分片内执行，跨槽客户端拒绝并报跨槽异常）、`README.md:88`（`MultiPool` 要求同节点）、`docs/04-连接池设计.md:397-403`（多键先取全部键求 `poolOf`，不同池拒绝）、`doc/spec/f-redis-client/design.md` 多键同分片约定
- **证据**：静态确定 —— 三个命令都含“目标/源”多个键，但队列只对单个目标键做 route/校验：
  1. Cluster 层三命令仅调 `doExecuteKeyed(singleKey)`，其余键不参与 `slotOfKeys`，跨槽时不会在客户端抛 `CrossSlotException`，而是依赖服务端 `CROSSSLOT`（抛 `RedisErrorException`）或错误执行；其余多键命令（`bitop`/`bitroarop`/`blmove`/`copy`/`geosearchstore`/`lcs`/`rename`/`smove`/`sdiffstore`/`sinterstore`/`sunionstore`/`s*z*store`/`mset*` 等）均把全部键放入 `slotOfKeys(...)` 并在发送前拒绝；
  2. MultiPool 层 41 个多键原子命令均按「`__allKeys` 汇总→`requireSameNode(__allKeys.toArray())`→`doExecuteOn`」模式，唯独上述 3 处没做（`pfcount:1638-1643` 校验了 `keys` 而 `pfmerge` 未校验 `sourcekeys`；`zunionstore:2587-2593`、`geosearchstore:1078-1081` 均追加目标键，`copy:759-762`、`smove:1940-1943` 都校验两键）。后果：`PFMERGE dest src...` 源键若不在执行节点，Redis 把缺失源当空集合静默算出错误基数；`CMS.MERGE` 源 CMS 跨节点时被当缺失或报 key 不存在，行为与单节点不一致；`SORT key STORE destination` 把结果写到了 `key` 所在节点而非 `destination` 属主节点，后续按 `destination` 哈希的路由读不到；`SORT BY pattern / GET pattern` 的 pattern 键只在执行节点本地查找，跨节点模式键按缺失(nil)处理，权重/取值静默错误；
  3. MultiMasterSlavePool 层 51 处同形 `__allKeys→requireSameNode` 模式（如 `bitop:376-379`、`sdiffstore:2267-2270`、`zunionstore:3279-3282`）中上述 3 处未合并全部键；多主拓扑按 `HashRing` 分片，`cmsMerge`/`pfmerge` 的源键跨分片会静默按空/缺失源合并，`sortStore` 会把排序结果写到 `key` 所在分片而非 `destination` 属主分片，后续读永远读不到，写结果静默丢失。
- **描述**：三层都存在同一漏检；多键原子命令跨节点/分片时会静默算错或丢失写入，且不是客户端 `CrossSlotException` 而是发到错误节点/错误结果。子轮 part06/14/15 已互相标注同根因，合并为一条。
- **建议**：三层统一改为将全部键送入同节点/同槽校验：`cmsMerge` 合并 `sources + [key]`、`pfmerge` 合并 `sourcekeys + [destkey]`、`sortStore` 合并 `[key, destination]`（Cluster 用 `slotOfKeys(allKeys)` + `doExecuteSlot`，池层用 `requireSameNode(__allKeys.toArray())` + `doExecuteOn`）；`sort`/`sortRo` 若携带 `byPattern`/`getPatterns`，至少在文档/README 声明模式键须与 `key` 同节点/同分片，或在多主池/集群直接拒绝并报未知/跨槽异常；补两节点/两分片/跨槽下 `cmsMerge`/`pfmerge`/`sortStore` 的异常与写入归属用例。

### [严重] `asFloat` 的手写 `parseF64` 不支持指数形式与 `inf`，且静默忽略尾随字符——合法 Redis 浮点回复会被读成错误值或抛异常

- **位置**：`f_redis/src/convert/convert.cj:230-259`（`parseF64`）、`f_redis/src/convert/convert.cj:75-86`（`asFloat`）
- **来源**：本次改动（blame：`convert.cj` 全部为提交 `3d7fb6b066` 的“Reply→仓颉类型转换器”，feature/redis 新增文件）
- **判据**：review-checklist §11（边界 / 空值 / 语义与实现不符）、§2（与 `resp3_decoder.cj:143` 的近似实现漂移）
- **证据**：静态确定 —— `parseF64` 只有“符号 + 整数位 + 小数位”三段循环，**没有指数段、没有尾随字符校验、不接受 `inf`/`nan`/`+`**：
  - `"1e-05"` → 整数段读到 `1` 后在 `'e'` 停住，`i < size` 但剩余字符未校验，返回 `1.0`（正确值应为 `1e-5`）；
  - `"1.5e+10"` → 返回 `1.5`，**不抛错**；
  - `"1.5abc"` → 返回 `1.5`，**不抛错**（违背文件头“转换失败一律抛异常”）；
  - `"inf"` / `"-inf"` → `digits == 0` 抛 `RedisErrorException("invalid double")`。
  Redis RESP2 的浮点批量回复由 `%.17g` / `long double` 格式化（`INCRBYFLOAT`/`HINCRBYFLOAT` 在 `single_client.cj:3157`、`:2905` 走 `asFloat`；`ZINCRBY` `:5990`；`ZSCORE`/`ZRANGE WITHSCORES` 经 `asScoredPairs` `convert.cj:154`），绝对值 `<1e-4` 或 `>=1e17` 会输出指数形式；`ZADD +inf` 后 `ZSCORE`/`ZRANGE WITHSCORES` 返回 `"inf"`。前者把 1e-5 读成 1.0（读侧数据错误、静默），后者直接抛异常把合法回复判为协议错误。同文件 `resp3_decoder.cj:143-186` 已有带指数分支的 `parseFloat`，两处实现漂移正是漏掉指数的原因
- **建议**：删除手写 `parseF64`，改用标准库 `Float64.tryParse`（仓内 `src/value/convert.cj:155` 已在用）并处理 `inf`/`-inf`/`nan`；`parseI64` 同样建议换 `Int64.tryParse` 并补溢出/非法尾随校验。若保留手写实现，必须补指数段、`+` 号、`inf/-inf/nan` 并对 `i == bytes.size` 做完整校验

### [严重] `LuaValue.isArray()` / `str()` 违背“错形状返回 None 不抛错”的契约：标量回复直接抛异常，map 判定与 `items()` 自相矛盾

- **位置**：`f_redis/src/value/lua.cj:40-42`（`isArray`）、`f_redis/src/value/lua.cj:64-66`（`str`）；对照 `f_redis/src/value/lua.cj:22-27`（契约注释）、`f_redis/src/value/convert.cj:162-182`（`itemsOf` 对非 array/set/map 抛错）、`f_redis/src/value/convert.cj:33-48`（`asString` 对非字符串抛错）
- **来源**：本次改动（`git blame`：`9cd3f329d` 脚本返回值 LuaValue；文件为分支新增）
- **判据**：review-checklist §11（契约与实现不符）、§10（正确性 / 错误路径）、§3（取错形状应返回 None 而实际抛）
- **证据**：静态确定 ——
  1. `isArray()` 写作 `itemsOf(reply).size > 0 || (isArrayReply(reply) && itemsOf(reply).size == 0)`，第一项无条件调用 `itemsOf(reply)`；而 `itemsOf` 对 `ReplyBulk` / `ReplyInteger` / `ReplyDouble` / `ReplyBool` / `ReplySimple` 等标量一律 `throw unexpected(...)`。因此对 `EVAL "return 1"`、`EVAL "return 'x'"` 的返回值调用公开方法 `isArray()` 会抛 `RedisErrorException`，而不是返回 `false`，与 lua.cj:26-27 “取错形状返回 `None` 而不是抛错”相反；
  2. 对 `ReplyMap`（非空）：`itemsOf` 展平返回非空 → `isArray()` 返回 `true`，但 `items()` 先判 `isArrayReply(reply)`（`convert.cj:160-166` 不含 `ReplyMap`）→ 返回 `None`。同一对象 `isArray()==true` 而 `items().isNone()`；
  3. `str()` 直接用 `asString(reply)`，对标量整数/浮点/布尔同样抛 `unexpected("string")` 而非 `None`；
  4. 表达式内 `itemsOf(reply)` 被重复调用（非空 map 会展平两次）。
- **建议**：`isArray()` 改为仅基于 `isArrayReply(reply)`（是否把 map 当数组需先定契约；若支持 map 则 `items()` 同步支持，否则都不算数组）；`str()` 改为 `match (reply) { case b: ReplyBulk => Some(...); case s: ReplySimple => Some(s.text); case v: ReplyVerbatim => Some(v.text); case _ => None }`，不要复用会抛错的 `asString`；补 isArray/str 对标量、空数组、map 的用例。

### [严重] `MasterSlavePool` 的 `active` 与 `pool` 是两份独立原子引用，读侧锁外分别取快照会产生“旧节点 + 新池”错配

- **位置**：`f_redis/src/pool/master_slave_pool.cj:332-343`（`switchActive` 在锁内先 `pool.store(next)` 再 `active.store(key)`）、`f_redis/src/pool/master_slave_pool.cj:360-361`（`borrow` 先读 `activeNode()` 再读 `pool.load()`）、`:365-370`（`releaseAfterFailure`：先比较 `activeNode()`，再 `pool.load().releaseClientAfterFailure`）、`:374-379`（`release` 同样）、`:394-399`（`releaseBlocking`）、`:402-407`（`releaseBlockingAfterFailure`）
- **来源**：本次改动（`git blame`：`645a84a085`、`3aa09e5e9f`、`b9645aa074` 等；文件相对 master 新增）
- **判据**：review-checklist §12.1（共享可变状态无保护 / 检查-然后-写入）、§11（并发正确性：连接放进错误的池）
- **证据**：静态确定 —— `switchActive` 注释声称“`active` 与 `pool` 在同一把锁内一起改，避免标记指向 A、实际写 B”，但 `borrow`/`release`/`releaseAfterFailure`/`releaseBlocking*` 都不取 `mutex`，而是先后读两个独立的 `AtomicReference`。窗口一：切换线程执行完 `pool.store(next)` 尚未执行 `active.store(newKey)`（或读线程先读了旧 `activeNode()` 再读 `pool.load()` 得到新池）：
  1. `releaseAfterFailure(oldNode, oldClient)`：`node != activeNode()` 读到旧 active 判定相等，随后 `pool.load()` 拿到**新池**，把旧主连接 `releaseClientAfterFailure` 还给新主池，后续借出会把连接发给旧主 —— 主从切换后写到旧主（分裂脑/脏数据）；
  2. `borrow()`：`key` 取旧节点名、`client` 却来自新池，业务按旧节点记账；归还时 `node != activeNode()` 走 `client.close()`，新池借出的连接被直接关闭，不归池；
  3. 反向窗口不可见仅因先写 `pool` 后写 `active`，无法同时保证两个字段一致。
- **建议**：把 `(activeKey, pool)` 合并成一个不可变快照对象（如 `class ActiveState { let key: String; let pool: ClientPool }`）存到单个 `AtomicReference<ActiveState>`，`switchActive` 一次 `store` 原子替换；`borrow` 只读一次快照并返回 `(key, client, pool)`（或至少让 `release*` 用借出时捕获的 `ClientPool` 实例，而非按节点名二次解析）；切换时旧池关闭仍在锁外。补并发压测：多线程 `borrow/release` + 线程持续 `switchActive`。

### [严重] `MultiPool` / `MultiMasterSlavePool` 的拓扑容器（`pools`/`masters`/`downNodes`/`downShards`/`ring`）只在写侧加锁，读侧大量无锁访问，且 `partitionByNode` 在锁外读环

- **位置**：
  - `f_redis/src/pool/multi_pool.cj:63`（`let pools = HashMap...`）、`:143-181`（`markUnavailable` 持 `mutex` 增删 `pools`/`ring`/`downNodes`）、`:184-186`（`isUnavailable` 无锁读 `downNodes`）、`:189-200`（`peerOf` 锁内路由后释放）、`:203-218`（`borrow`/`borrowBlocking` 无锁 `pools[peer]`）、`:220-241`（`release*`/`borrowBlockingOf` 无锁）、`:249-283`（`executeMultiKey`：`:256 partitionByNode(ring, keys)` 无锁读 `ring`，循环内 `pools[node]` 无锁）、`:287-303`（`keyIteratorBy*` 闭包捕获 `let p = pools` 延迟无锁访问）、`:312-343`（`broadcast` 无锁读 `pools`）、`:351-393`（并发广播同样）、`:404-421`（`sortedNodes` 无锁迭代 `pools`）、`:443-451`（`close` 无锁遍历 `pools` 且无 `closed` 互斥）
  - `f_redis/src/pool/multi_master_slave_pool.cj:32`（`masters`）、`:45`（`downShards`）、`:111-150`（`markUnavailable` 持锁改 `masters`/`ring`/`downShards`）、`:153-155`（无锁读 `downShards`）、`:158-169`（`peerOf`）、`:172-189`（`sortedMasters` 无锁迭代）、`:192-207`（键遍历闭包无锁）、`:211-245`（`broadcast` 无锁读）、`:248-253`（`switchActiveOf` 无锁且不查 `closed`）、`:267-276`（`close` 无锁遍历并 `masters.clear()`）
  - `f_redis/src/ring/ring.cj:49-74,91-128`（`ring` 内部 `vkeys`/`owner`/`nodes` 是普通 `ArrayList`/`HashMap`，由调用方 `mutex` 保护）；`f_redis/src/ring/aggregate.cj:49-68`（`partitionByNode` 直接 `ring.route`）
- **来源**：本次改动（分支新增；blame：`75c91348e2`、`4c011e1e9c`、`a10d1a890` 等）
- **判据**：review-checklist §12.1（共享可变状态无保护、检查-然后-写入、迭代与修改并发）、§11（并发正确性）
- **证据**：静态确定 —— `markUnavailable` 在 `mutex` 内删除/替换 `pools[peer]`、`ring.removeNode/addNode`、增删 `downNodes`；但 `borrow` 走 `peerOf` 锁内返回 `peer` 后，在锁外执行 `pools[peer].borrowRaw()`：若此刻 `markUnavailable(peer, true)` 且 `kickUnavailable=true` 已 `pools.remove(peer)`，`pools[peer]` 抛“键不存在”异常（不是 `PoolExhaustedException`/`RedisException`），连接/错误语义均不符；`release`/`releaseBlocking` 同样二次查表失败会吞掉客户端不关闭。`executeMultiKey` 在 `synchronized(mutex){ ring.pruneMissing(...) }` 释放锁后才 `partitionByNode(ring, keys)`，与 `ring.removeNode`（`vkeys.remove(at:)`）并发会在二分/数组移位上数据竞争（可能越界、错路由）；`keyIteratorByScan/Keys` 闭包持有同一个 `HashMap` 迭代时若拓扑变更也是并发修改。`sortedNodes`/`sortedMasters`/`broadcast`/`close` 无锁遍历 `HashMap`，与 `addNode/removeNode/markUnavailable/close` 写并发属未定义行为。`isUnavailable` 读 `HashSet` 与写者无同步。
- **建议**：把拓扑状态收成不可变快照（`AtomicReference<MapSnapshot>`，含 `peer→ClientPool`、`peer→config`、`downSet` 与对应环版本），写路径构造新快照后一个 `store` 原子发布，读路径只读一次快照；或至少所有读路径（含 `executeMultiKey` 的 `partitionByNode`、`broadcast`、`keyIterator*`、`close`）都持同一把读写锁/`mutex`，且 `borrow/release` 先捕获 `ClientPool` 引用再操作（节点被摘除时释放路径关掉客户端而非查表抛错）。`close` 需先置原子关闭标志再在锁外关闭快照内的池。

### [严重] `MultiPool.broadcastConcurrentImpl` 的 `done.dec()` 不在 `finally`，任一子线程异常/查表失败会让调用线程永久阻塞

- **位置**：`f_redis/src/pool/multi_pool.cj:358-388`（`done.dec()` 在 `:385`，`releaseClient(c)` / `releaseClientAfterFailure(c)` 在 `:378/:380`，均位于 `try/catch` 之外；主线程 `:388 done.waitUntilZero()`）
- **来源**：本次改动（blame：`75c91348e2`、`4c011e1e9c`）
- **判据**：review-checklist §12.1（异步语义 / 有界性 / 死锁）、§11（资源与异常路径不对称）
- **证据**：静态确定 —— 子线程只包住了 `borrowRaw` + `rawExecute`；`:378`/`:380` 的 `pools[target]` 再次无锁查表（并发 `markUnavailable` 摘环删除该键即抛异常）、以及 `synchronized(lock)` 内 `succeeded.add` 等均在 `try` 外。这些语句一旦抛异常，线程在到达 `:385 done.dec()` 前退出；`SyncCounter` 永远不能归零，`waitUntilZero()` 无限等待（无超时参数），广播请求永久挂死，且该节点 `borrowed` 客户端未归还/未关闭。
- **建议**：把整个子线程体（含两次归还与计数）放进 `try { ... } finally { done.dec() }`；在 `spawn` 前从快照取 `let pool = ...` 并随 `target` 一起给子线程，归还用捕获的 `pool` 且置于 `finally`；给 `waitUntilZero` 考虑超时/可取消路径（或用 `Future.get(timeout)` 汇总）。

### [严重] 连接级有状态 / 事务命令经共享池逐次借还委派，连接状态跨借用串扰（ClientPool / SentinelClient 委派层）

- **位置**：
  - `f_redis/src/pool/client_pool_command.cj:1515`（`multi`）、`:767`（`exec`）、`:739`（`discard`）、`:2179`（`watch`）、`:2115`（`unwatch`）、`:1751`（`select`）、`:475`（`clientReply`）、`:487`（`clientTracking`）、`:431`（`clientCaching`）、`:463`（`clientNoEvict`）、`:467`（`clientNoTouch`）、`:191`（`auth`）、`:1055`（`hello`）、`:1635`（`readonly`）、`:1639`（`readwrite`）、`:187`（`asking`）、`:1495`（`monitor`）、`:1587`（`psync`）、`:1919`（`sync`）、`:1627`（`quit`）、`:1659`（`reset`）
  - `f_redis/src/sentinel/sentinel_client_command.cj:1492`（`multi`）、`:744`（`exec`）、`:716`（`discard`）、`:2156`（`watch`）、`:2092`（`unwatch`）、`:1728`（`select`）、`:168`（`auth`）、`:1032`（`hello`）、`:1604`（`quit`）、`:1636`（`reset`）、`:460`（`clientSetname`）、`:1612`/`:1616`（`readonly`/`readwrite`）、`:164`（`asking`）
- **来源**：本次改动（`client_pool_command.cj` 整文件分支新增，blame `d7631c04e7` / `37f65d5695`；`sentinel_client_command.cj` blame 全部指向 `86b08f4879`，master 无该文件）
- **判据**：review-checklist §11（契约与实现不符 / 逻辑错误）、§12.1（跨线程资源/共享状态无隔离）、§10 正确性
- **证据**：静态确定 —— `ClientPool`/`SentinelClient` 的 `doExecute` 每次 `borrowRaw()`/`shard()` 从普通池借一条连接、执行单条命令后 `releaseClient`/`releaseAfterFailure` 归还（`client_pool_command.cj:30-40`、`sentinel_client_command.cj:28-30`，池侧 `client_pool.cj:176-187,239-241`），两次借用之间不保证同一连接；连接复用校验只有 `PING`（`client_pool.cj:71`），不重置也不检查数据库编号、事务状态、协议/回复模式。后果：
  1. 事务：`multi` 的 `MULTI` 只落在连接 A；下一次 `set/get` 可能借到 B，`exec` 可能借到 C 得 `EXEC without MULTI`；遗留在 A 上的 MULTI 让后续无关调用方命令被排队返回 `QUEUED`（`asBool` 对任意非空 `ReplySimple` 返回 true，`convert.cj:99-101`，写命令报告成功却从未提交——静默丢写），或被另一个 `EXEC` 误提交；
  2. SentinelClient 默认 `checkOnBorrowing=true` 时借出前 `isAlive()` 发 `PING`，在 MULTI 态收到 `QUEUED != "PONG"`，连接被判死重建，本应进入事务的命令在事务外立即执行，`exec()` 另借连接抛 `EXEC without MULTI`——事务退化为非原子逐条写入；
  3. `select(index)` 只改被借出连接的 DB，归还后下一次命中该连接的命令读写落在错误 DB，静默读写错库；`clientReply(off/skip)` 关闭该连接后续回复，下一次借用人只能等到 `commandTimeout` 超时；`monitor`/`sync`/`psync` 把连接切入流式推送/复制流，归还后残留帧破坏下一条命令的 RESP 解码；`clientTracking` 引入推送帧；`quit` 服务端关连接；`hello`/`auth`/`readonly`/`asking`/`clientSetname` 改变协议、认证或节点模式并粘在池连接上；`checkOnBorrowing=false` 时完全无法自愈；`watch()` 归还后监视随连接失效，乐观锁静默不生效
- **描述**：池化逐次借还模型不能承载连接级/事务命令；从 `ClientPool` 直接委派和从 `SentinelClient` 委派到任意四类池都同源存在，会把连接状态串扰到任意其他请求，导致静默丢写、事务原子性失效、数据读错库/错权限；同接口的 `ClusterClient` 已对 `multi`/`exec`/`discard`/`unwatch` 显式抛 `RedisErrorException`（`cluster_client_command.cj:786,814,1580,2201`），这两层既未拒绝也未做连接绑定。子轮 part12/19 各自发现，按同一根因合并为一条。
- **建议**：按 `ClusterClient` 已有模式，在两处委派层对事务命令（`multi/exec/discard/watch/unwatch`）与连接级状态命令（至少 `select/auth/hello/clientReply/clientTracking/clientCaching/clientNoEvict/clientNoTouch/monitor/psync/sync/readonly/readwrite/asking/quit/reset/clientSetname`）显式抛 `RedisErrorException("<CMD> is not supported on a pooled client; use SingleClient or borrowRaw()/releaseClient()")`；调用方需要事务/状态命令时通过 `SingleClient` 或 `borrowRaw()` 固定单连接完成并在 README 写明约束；或按 `docs/06-Cluster设计.md` §7 的 `RedisTransaction` 方案提供持有单个已借出 `SingleClient` 的句柄；补跨请求/事务原子性单测。

### [严重] `TS.READ` 带 `BLOCK` 时仍走普通池，未走独立阻塞池（ClientPoolCommand / MasterSlavePoolCommand）

- **位置**：`f_redis/src/pool/client_pool_command.cj:2095-2097`、`f_redis/src/pool/master_slave_pool_command.cj:2395-2397`
- **来源**：本次改动（blame `client_pool_command` 为 `d7631c04e7`/`37f65d5695`，`master_slave_pool_command` 为 `a1afaba531`；均未随 `191a1f181`「补齐全部阻塞命令走独立阻塞池（含 XREAD/XREADGROUP 条件阻塞）」更新）
- **判据**：review-checklist §11（契约与实现不符）、§14.1（接线缺失）；规格 `doc/spec/f-redis-client/specs/f-redis/connection-pooling/spec.md:87-110`（阻塞命令 MUST 使用独立连接池，不得占用普通命令连接）、`tasks.md:84`「阻塞走阻塞池」、commit `191a1f181` 全量阻塞命令口径
- **证据**：静态确定 —— `f_redis/src/client/single_client.cj:5371-5379` 的 `tsRead` 在 `blockMilliseconds` 为 `Some` 时向协议参数追加 `"BLOCK"` + 毫秒数（`commands.json` TS.READ summary：“With BLOCK, waits up to milliseconds ms…”；仅未标 `blocking` flag 导致生成器漏收）。`client_pool_command.cj:2095-2097` 的 `tsRead` 恒调 `doExecute`（普通池），`master_slave_pool_command.cj:2395-2397` 恒走 `doExecuteRead(Some(key), ...)`；对比 `xread`/`xreadgroup`（`client_pool_command.cj:2283-2295`、`master_slave_pool_command.cj:2622-2631`）在 `blockMilliseconds.isSome()` 时走 `doExecuteBlocking`。普通池 `borrowTimeout` 默认 `Duration.Max`、`maxSize` 默认 64（`client_pool.cj:83-85`），并发带 `BLOCK` 的 `TS.READ` 会占满普通池并让普通命令无限等待，绕开阻塞池 `maxSize=4`/100ms 快速失败的隔离与背压，且主从池主不可用时仍可能降级到从节点阻塞
- **描述**：TS.READ 阻塞形态漏走独立阻塞池，长阻塞占用普通池连接耗尽容量并拖死其他普通命令（两文件同根因，合并为一条）
- **建议**：按 `xread` 模式加条件分支：`if (blockMilliseconds.isSome()) { return doExecuteBlocking({ c: SingleClient => c.tsRead(key, timestamp, blockMilliseconds: blockMilliseconds, minCount: minCount, maxCount: maxCount) }) }`，否则走 `doExecute`/`doExecuteRead`；同步更新所有池委派与生成器阻塞清单；在 `ClientPoolBlocking_test` 增加「普通池被占满时带 BLOCK 的 `TS.READ` 仍可立即在阻塞池执行」用例。

### [严重] 写命令读己之写标记漏标：阻塞写、多键/目的键、批量写与手工变体大面积未记录 pending write

- **位置**（全部在 `src/pool/master_slave_pool_command.cj`）：
  - **完全未调用 `markWriteKey(s)` 的键写命令**：`:305-307` `bitconvert`、`:337-339` `bitroarop`、`:365-367` `blmove`、`:369-371` `blmovem`、`:373-375` `blmpop`、`:377-379` `blpop`、`:381-383` `brpop`、`:385-387` `brpoplpush`、`:389-391` `bzmove`、`:393-395` `bzmpop`、`:397-399` `bzpopmax`、`:401-403` `bzpopmin`、`:1663-1666` `migrate`、`:1702-1705` `mset`、`:1707-1710` `msetex`、`:1712-1715` `msetnx`、`:1783-1786` `pfmerge`、`:2225-2228` `tdigestMerge`、`:2321-2324` `tsCreaterule`、`:2338-2341` `tsDeleterule`、`:2628-2634` `xreadgroup`、`:2750-2753` `zrangestore`、`:2830-2832` `sortStore`、`:2854-2856` `lpopCount`、`:2858-2860` `rpopCount`、`:2862-2864` `spopCount`、`:2886-2888` `bitfieldOps`
  - **只标源键/旧键、漏目的键**：`:323-327` `bitop`（只标 `keys`，漏 `destkey`）、`:767-771` `copy`（标 `source`，漏 `destination`）、`:1565-1569` `lmove`、`:1571-1575` `lmovem`、`:1858-1862` `rename`（标 `key`，漏 `newkey`）、`:1864-1868` `renamenx`、`:1904-1908` `rpoplpush`、`:2092-2096` `smove`、`:2700-2704` `zmove`、`:2706-2710` `zmovemember`（均标 `source`，漏 `destination`）
- **来源**：本次改动（整文件相对 master 新增；blame：`:365-403` 为 `a1afaba531`，其中 `blmovem/bzmove` 的旧 `markWriteKey(source)` 被 `191a1f181`「补齐全部阻塞命令走独立阻塞池」删除而未补回；`:1702-1715` 为 `a1afaba531`/`7d3902ff69`；`:2854-2888` 为 `7d3902ff69` 新增手工变体）
- **判据**：review-checklist §11（语义与契约不符 / 数据错误）、§10 正确性；规格 `doc/spec/f-redis-client/specs/f-redis/connection-pooling/...` 与 `tasks.md:84`「写走主并 markWriteKey(s)、同线程刚写过同一键回主读（读己之写）」
- **证据**：静态确定 —— `MasterSlavePool.markWriteKey` 注释（`src/pool/master_slave_pool.cj:64,170-180`）与 `doExecuteRead`（同文件 `:202-215`）规定：只有本线程 `recentWrites` 含该键时，同线程读才回主（`hasPendingWrite(k)`）；否则默认读从。`verify` 用例 `MasterSlaveReadSplit_test.cj:38-41` 明确断言同线程写后读同键必须得 `M`。上述方法均真实修改对应键或目的键（命令 flags 为 `write`：`MSET`/`MIGRATE`/`COPY`/`LMOVE`/`SMOVE`/`ZMOVE`/`PFMERGE`/`TDIGEST.MERGE`/`ZRANGESTORE`/`LPOP`/`RPOP`/`SPOP`/`BITFIELD`/`BITOP`/`BLPOP` 等，见 `scripts/commands.json`），但成功后不写标记或只标未被修改的源键；同线程随后 `GET`/`RANGE`/`XRANGE` 等这些键会读从库，得到写前旧值（从库复制延迟期间数据错误）
- **建议**：统一修在生成器：按命令 key spec 的写键角色（`store/overwrite` 目的键 + 源键 + 多键展开）生成 `markWriteKey`/`markWriteKeys`，多键元组用循环逐键标；阻塞分支（`BL*`/`BZ*`/`XREADGROUP`）在 `doExecuteBlocking` 返回后按 `source`+`destination` 或 `keys` 数组标；补回 `blmovem`/`bzmove` 被删除的标记；`migrate` 在 `copy=false`（默认删除源键）时标 `key`/`keys`；`xreadgroup` 标 `streamsKeys`；同时把手写变体（`lpopCount`/`rpopCount`/`spopCount`/`bitfieldOps`/`sortStore`/`tdigestMerge`/`zrangestore`）纳入同一规则。另：当前标记均在 `doExecuteMaster` 正常返回之后（如 `:111-115`），连接超时/断连后写结果未知时不标，建议写命令在调用前或 `catch` 内保守标记；为上述每类补「同线程写后读同键得 M」单测

### [严重] 只读命令的读己之写判定遗漏键参数：Ro 脚本 / LCS key2 / XREAD 非阻塞读忽略待写键

- **位置**：`src/pool/master_slave_pool_command.cj:825-827`（`evalshaRo`）、`:829-831`（`evalRo`）、`:865-867`（`fcallRo`）均调 `doExecuteRead(None, ...)` 完全丢弃 `keys`；`:1547-1549`（`lcs`）只传 `Some(key1)`，忽略 `key2`；`:2621-2626`（`xread` 非阻塞分支）调 `doExecuteRead(None, ...)` 忽略 `streamsKeys`
- **来源**：本次改动（blame：`a1afaba531` 引入读分流与读己之写路由；`191a1f181` 只加阻塞分支，非阻塞分支仍为 `None`）
- **判据**：review-checklist §11（契约与实现不符）、§10 正确性；`tasks.md:84`「同线程刚写键后读同键回主（读己之写）」
- **证据**：静态确定 —— 这些命令都是只读带键命令：`EVAL_RO`/`EVALSHA_RO`/`FCALL_RO` 的脚本可读写 `keys` 列表中的键（`keys!: Array<String>` 在签名中显式给出）；`LCS` 同时读 `key1` 与 `key2`；`XREAD` 读 `streamsKeys`。`doExecuteRead(None, ...)` 因 `key` 为 `None` 跳过 `hasPendingWrite`（`master_slave_pool.cj:210-216`），直接尝试从库；`lcs` 只检查 `key1`，`key2` 待写标记被忽略。后果：同线程刚 `SET key2`/`XADD stream`/`EVAL` 改 `keys[k]` 后，随后 `LCS key1 key2`、`XADD`→`XREAD`（非阻塞）、`EVAL_RO` 读该键会从从库读旧值，违反读己之写契约（`MasterSlaveReadSplit_test` 只覆盖 `get/set` 单键）
- **建议**：`evalshaRo`/`evalRo`/`fcallRo` 改 `doExecuteReadKeys(keys, ...)`（`keys` 为空时等价 `None`）；`lcs` 改 `doExecuteReadKeys([key1, key2], ...)`；`xread` 非阻塞分支改 `doExecuteReadKeys(streamsKeys, ...)`。更广地，所有 `doExecuteRead(None, ...)` 的模块查询（`ftSearch`/`ftAggregate`/`tsMget`/`tsMrange` 等）在本线程 `recentWrites` 非空时也会读从；如需强读己之写，应补 `hasPendingWrites()` 兜底回主或让这些命令接收索引/过滤键列表（可列为待确认设计取舍）

### [严重] 写命令的读己之写标记与实际写键不一致：多键 store 标错源键、阻塞命令全漏标、只读命令过标

- **位置**：
  - **多键 store 把源键当写键、目标键漏标**（均 `markWriteKeys(keys)`）：
    - `f_redis/src/pool/multi_master_slave_pool_command.cj:375-383`（`bitop`:381；写键是 `destkey`，`keys` 只读）
    - `:2266-2274`（`sdiffstore`:2272，应 `markWriteKey(destination)`）
    - `:2352-2360`（`sinterstore`:2358）
    - `:2512-2520`（`sunionstore`:2518）
    - `:3088-3096`（`zdiffstore`:3094）
    - `:3119-3127`（`zinterstore`:3125）
    - `:3278-3286`（`zunionstore`:3284）
    - `:3300-3305`（`sortStore`:3303 标 `key`，应标 `destination`）
  - **写命令完全未标写键**：
    - `:395-401`（`bitroarop`：`destkey` 为写键，无 `markWriteKey`）
    - `:353-356`（`bitconvert`：`docs/03-命令覆盖清单/bitmap.md:12` 标 `W · 1`，无 `markWriteKey`）
    - 经 `doExecuteBlockingOn`（`:61-71`，helper 无键参数也未标记）的 10 个阻塞写命令：`:430 blmove`、`:438 blmovem`、`:446 blmpop`、`:453 blpop`、`:460 brpop`、`:467 brpoplpush`、`:475 bzmove`、`:483 bzmpop`、`:490 bzpopmax`、`:497 bzpopmin`；对照同文件非阻塞版 `lmpop:1808`、`zmpop:3161`、`rpoplpush:2178-2179` 均标记了被写/被弹出键
  - **只读键/只读命令被过标**（挤占线程本地 128 键窗口）：`copy:893`（source 只读）、`geosearchstore:1262`（source 只读）、`sort:2415`（本 API 无 `STORE` 参数，只读）、`georadius:1229`、`georadiusbymember:1236`、`georadiusWithDetail:3310`（均无 `STORE/STOREDIST` 参数，只读）
- **来源**：本次改动（分支新增文件；blame `bitop:381`/`sdiffstore:2272` 等为 `2c1aff1f8`，阻塞命令 `:457` 等为 `a10d1a89`）
- **判据**：review-checklist §11（契约与实现不符）、§10（正确性：状态跟踪错误导致读到旧数据）；对照 `f_redis/doc/spec/f-redis-client/design.md:374`（同线程写过同一键则回主读，最近 128 键）、`master_slave_pool.cj:170-193`（`markWriteKey` 写入 128 键线程本地表，满则驱逐最旧）、`master_slave_pool_command.cj:323-326/1982-1985/2050-2053/2178-2181/2670-2673/2690-2693/2811-2814`（同一批多键 store 均正确标记 `destination`）
- **证据**：静态确定 —— 写命令在本文件内自己调 `doExecuteOn`/`doExecuteBlockingOn`，随后应调用 `markWriteKey` 登记真正被写的键；上述 8 处把只读 `keys` 传入 `markWriteKeys`（`bitop` 甚至把 `destkey` 放在 `__allKeys` 校验里却没登记），`destination`/`destkey` 查不到 pending write；阻塞 10 命令在 master 上弹出/移动了元素却无任何登记；`markWriteKey` 只保留每线程 128 键（`master_slave_pool.cj:176-179`），只读/源键被误登记还会把真正的写键挤出窗口。
- **描述**：
  1. 执行 `load`/`get` 读己之写：同线程刚做完 `SDIFFSTORE dest ...`、`BITOP dest ...`、`SORT ... STORE dest`、`BLPOP k`、`BLMOVE src dest` 等，立刻 `GET dest`/`LRANGE` 读同键，因 `hasPendingWrite(dest)` 为 false，`MasterSlavePool.doExecuteRead`（`:202-249`）会分流到从节点，主从复制延迟下返回旧值（读己之写契约失效，数据一致性错误）。
  2. 反向：`bitop`/各 `*STORE` 把只读源键登记为写过，使这些键后续读被迫回主（读分流退化），并推进 128 键窗口驱逐真正写过但尚未读取的键，间接再造成旧值读取。
  3. 只读 `SORT`/`GEORADIUS*` 也被当写命令登记，等价于纯读流量污染 128 键窗口并全部回主执行（读分流失效）。
- **建议**：逐个按 Redis 写键语义修正：`bitop`/sdiffstore/sinterstore/sunionstore/zdiffstore/zinterstore/zunionstore 改为 `markWriteKey(destination|destkey)`；`sortStore` 改为 `markWriteKey(destination)`；`bitroarop`/`bitconvert` 补 `markWriteKey`；给 `doExecuteBlockingOn` 增加 `keys: Array<String>`（或返回后在各 call site）对源/目标/弹出键 `markWriteKeys`；`copy`/`geosearchstore` 不再标 source（或明确保留 source 只读）；`sort`/`georadius*` 若无 STORE 变体，改走 `doExecuteReadOn`（`sortRo` 已是读路径）。补用例覆盖「多键 store / 阻塞弹移后同线程读目标键走主」。

### [严重] 委派层无锁读取/重复查表 `masters`：并发摘分片时丢结果、泄连接、命令成功后抛错与 HashMap 竞态

- **位置**：
  - 辅助函数多次查表：`f_redis/src/pool/multi_master_slave_pool_command.cj:36/39/42`（`doExecuteOn`：借出、成功归还、失败归还各一次 `masters[peer]`）、`:49`（`doExecuteReadOn`）、`:54`（`doExecuteReadKeysOn`）、`:62/65/68`（`doExecuteBlockingOn`）
  - 全部写命令后置标记查表：如 `:132/144/151/178/283/310/...`（全文 195 处 `masters[`，无一处持锁）
  - `keys()` 无锁遍历并做网络 I/O：`:1709-1717`（`:1711 for ((_, __mp) in masters)`）
- **来源**：本次改动（分支新增；`blame :36/:39/:42` 等为 `2db8f8022`）
- **判据**：review-checklist §12.1（共享可变状态无保护、迭代与修改并发、检查-然后-写入）、§11（资源不对称/错误处理/成功响应被异常替换）；`design.md` §14.3 已明确仓库内普通 `HashMap` 读写必须同一把锁；写入方：`multi_master_slave_pool.cj:111-151` `markUnavailable`（`synchronized(mutex)` 内 `p.close()` 后 `masters.remove(peer)` 或恢复替换）、`:92-101` `removeShard`、`:267-276` `close()` 的 `masters.clear()`
- **证据**：静态确定（触发条件为并发 `markUnavailable(..., unavailable=true, kickUnavailable=true)` / `close()` / `removeShard` 与命令并发，均为公开可达路径）—— 本文件读取 `masters` 完全不持 `MultiMasterSlavePool.mutex`，且 `peerOf`/`requireSameNode` 返回 peer 后锁已释放，后续 `masters[peer]` 是典型的检查-然后-使用窗口：
  1. `doExecuteOn`/`doExecuteBlockingOn` 成功路径在 `try` 内再次查表执行 `release`（`:39`/`:65`），若期间该分片被摘除，此处抛 HashMap 未命中异常进入 `catch`，已完成的命令结果被丢弃（阻塞弹出/移动已改变 Redis 数据，调用方却收到异常），随后 `:42`/`:68` 的 `releaseAfterFailure` 再次查表同样抛错，连接既未归还也未 `close()`，原始异常也被替换；阻塞命令窗口可达 `timeout` 秒级，与摘节点重叠概率高。
  2. 所有写命令执行完 `doExecuteOn` 后再查 `masters[__peer].markWriteKey`（如 `:132`、`:381`）：若该 peer 刚被摘除/恢复替换，命令已在服务端生效但调用方收到 HashMap 异常，且写键未登记，后续读己之写也失效。
  3. `keys()` 在无锁状态下遍历 `masters` 并在遍历中逐个发 `KEYS` 网络 I/O；其他线程 `masters.remove/clear` 与之并发导致未定义行为/迭代失效。
  4. 异常类型为底层 HashMap 未命中错误，而非 `PoolExhaustedException`/`RedisException` 契约错误。
- **建议**：在 `MultiMasterSlavePool` 包内新增 `poolOf(peer)`（`synchronized(mutex)` 内 `masters.get(peer)`，缺失时抛 `PoolExhaustedException`）并在每个命令入口一次性拿到 `MasterSlavePool` 局部引用：`doExecuteOn`/`doExecuteBlockingOn` 用同一局部引用完成 borrow/release/releaseAfterFailure，写命令的 `markWriteKey` 也用同一引用（避免命令后二次查表抛错）；`release` 移出 `try`（先保留结果再归还，归还失败只影响连接而非丢结果）；`keys()` 在锁内对 `masters` 做 `(peer, pool)` 快照，锁外遍历并做 I/O。补并发用例：线程 A 循环 `markUnavailable(peer,true)`/恢复，线程 B 并发 `get/set/blpop/sdiffstore/keys`，断言无 HashMap 未命中错误、无结果丢失、连接计数守恒。

### [严重] #1 每条带超时命令都 spawn 一个休眠看门狗线程，线程数随 QPS×超时线性增长

- **位置**：`f_redis/src/resp/resp.cj:131-146`（`readWithTimeout` 内 `spawn { sleep(d); ... }`）、`f_redis/src/resp/resp.cj:45-52`（建连看门狗）、`f_redis/src/resp/resp.cj:64`（握手每个步骤再走一次 `readWithTimeout`）
- **来源**：本次改动（`resp.cj` 为 feature/redis 新增）
- **判据**：review-checklist §5（无界任务/长期持有）、§12.1（有界性）
- **证据**：静态确定 —— 每次 `readWithTimeout(Some(d))` 都新建仓颉线程并 `sleep(d)`；成功读取后只 `done.store(true)`，线程仍睡满 `d` 才退出。放大路径：`facade.cj:78` 等门面工厂默认 `commandTimeout: Some(30 * Duration.second)`，即生产默认每条命令都 spawn 一个睡 30s 的线程。按文档默认仓颉线程栈 `cjStackSize=128KB`（`cangjie_docs/docs/dev-guide/source_zh_cn/Appendix/runtime_env.md:180-188`）估算，1000 QPS 时并发存活线程约 3 万、仅栈预留约 3.8GB；即使 100 QPS 也有约 3000 线程。另有边界竞态：看门狗检查 `!done.load()` 与读取线程 `done.store(true)` 之间若超时刚好到点，命令返回成功但连接已被关闭
- **建议**：删除全部看门狗线程。std 文档确认 `TcpSocket.connect(timeout!: ?Duration)` 与 `public override mut prop readTimeout: ?Duration` 存在（`std/net/net_package_api/net_package_classes.md:6838-6850,6476-6487`）：建连传 `timeout: config.connectTimeout`，命令读前设 `socket.readTimeout = timeout`、读后复位，捕获超时异常后关闭 socket 并抛 `ConnectionException`；握手读同样改用 `readTimeout`

### [严重] #2 解码器按服务端给出的长度直接 `ArrayList(size)` 预分配，且无最大帧/行上限

- **位置**：`f_redis/src/resp/resp2_decoder.cj:149`（`ArrayList<Reply>(n) { _ => parse() }`）、`f_redis/src/resp/resp3_decoder.cj:244,246,258`（map/items/attributes）、`resp2_decoder.cj:90-101` / `resp3_decoder.cj:102-113`（`readLine` 无长度上限）、两文件 `feed` 无缓冲上限
- **来源**：本次改动
- **判据**：review-checklist §5（按不可信长度预分配、无界容器）
- **证据**：静态确定 —— std 文档 `ArrayList.init(size, initElement)` 明确“根据参数 size 设置 ArrayList 的容量”（`collection_package_class.md:928-943`）。服务端只需发送 `*1000000000\r\n`（或 RESP3 `%1000000000\r\n` / `>...` / `|...`）即可在还没收到任何元素前先分配 8GB 级槽位，随后 `parse()` 抛 `IncompleteFrame` 也无济于事；`readLine` 在无 CRLF 的持续输入下缓冲区只增不减（同时每次 `next()` 从头重扫，见优化方案 #2）
- **建议**：对聚合元素数、行长度、bulk 长度、单帧总字节数设硬上限（常量或配置，超限抛 `RedisErrorException`）；聚合改为按需 `add` 或先校验 `n <= 合理上限`（例如与当前 `buf.size`/单帧上限关联）；`readLine` 超过最大行长度立即报协议错误

### [严重] #3 嵌套聚合解析递归无深度上限，可被畸形帧打爆栈

- **位置**：`f_redis/src/resp/resp2_decoder.cj:144-150`（`parseArray` → `parse`）、`f_redis/src/resp/resp3_decoder.cj:238-262`（`parseAggregate`/`parseAttribute` → `parse`）
- **来源**：本次改动
- **判据**：review-checklist §4（无界递归，深度由输入决定）
- **证据**：静态确定 —— 两个解码器的递归调用没有任何深度计数或上限，服务端发送 N 个嵌套的 `*1\r\n`（RESP3 可为 `*1\r\n`/`|1\r\n`）即可把栈深度打到 N；仓颉线程默认栈 128KB，万级深度即可栈溢出崩溃
- **建议**：`parse(depth: Int64 = 0)` 增加 `maxDepth`（常量/配置），超限抛 `RedisErrorException`；或改成显式栈迭代解析

### [严重] #4 RESP3 double 解析不支持 `inf`/`-inf`/`nan`，且指数循环由输入决定无上限

- **位置**：`f_redis/src/resp/resp3_decoder.cj:143-194`（`digits == 0` 判定在 `:170-172`，指数循环 `for (_ in 0..exp)` 在 `:187-191`）
- **来源**：本次改动
- **判据**：review-checklist §11（边界 / 合法输入被拒）、§6.4（输入驱动的低效循环）
- **证据**：静态确定 —— RESP3 double 合法形式含 `,inf\r\n`、`,-inf\r\n`、`,nan\r\n`，当前 `parseFloat` 对 `inf/nan` 因 `digits == 0` 抛 `invalid double`，导致 `ZSCORE`（成员分值 ±inf）等命令在 RESP3 下直接失败；`exp` 来自 `parseInteger` 后的数字，`,1e9223372036854775807\r\n` 会循环约 9e18 次（CPU 挂死），`exp` 溢出为负时又静默当 0 处理
- **建议**：优先使用标准库浮点解析；若手写，显式支持 `inf/-inf/nan`（含大小写/符号），指数用 `pow`/快速幂或限制 `|exp| <= 400`（超限给 0/inf 或报错），非法格式统一抛 `RedisErrorException`

### [严重] #5 Subscription 在 RESP2 回落连接上静默丢弃全部订阅消息与确认

- **位置**：`f_redis/src/resp/subscription.cj:191-211`（`readLoop` 中 `case _ => ()` 在 `:208`）；关联 `handshake.cj:93-99`、`resp.cj:69-72`（回落 RESP2 后换 `Resp2Decoder`）、`resp2_decoder.cj:144-150`（RESP2 订阅消息是 `*3` 数组）
- **来源**：本次改动
- **判据**：review-checklist §11（契约不符 / 数据丢失）、§13（与 docs/01:20、docs/08:90 及 README“兼容 RESP2 帧解析”矛盾）
- **证据**：静态确定 —— RESP2 的 pub/sub 推送是普通数组（`message`/`pmessage`/`subscribe` 均为 `*N`），`Resp2Decoder` 产出 `ReplyArray`；`readLoop` 只 `case push: ReplyPush`，其余 `case _ => ()` 直接丢弃。连接握手对 Redis < 6 或 `NOPROTO` 必然回落到 RESP2，此时 `next()` 永远取不到消息且 `isClosed()` 仍为 false
- **建议**：`readLoop` 同时识别 `ReplyArray`（首元素为 `message`/`pmessage`/`subscribe`/`unsubscribe`/`psubscribe`/`punsubscribe`），或让 `Subscription` 根据 `resp.protocol()` 选择解析路径；补 RESP2 订阅单测（当前测试全部基于 `>` 推送帧）

### [严重] #6 订阅负载含非 UTF-8 字节时读线程因未捕获异常死亡，订阅假死；payload 声明为 String 不符二进制安全契约

- **位置**：`f_redis/src/resp/subscription.cj:193-209`（`translate(push)` 在 try 块之外，`:207`）、`subscription.cj:213-235`（`textValue()` → `String.fromUtf8`）、`f_redis/src/resp/resp_types.cj:154-156`（`ReplyBulk.textValue`）
- **来源**：本次改动
- **判据**：review-checklist §3（异常被逃逸/静默失效）、§11（二进制安全）、§13（docs/04:214 承诺 `payload: Array<Byte>` 二进制安全）
- **证据**：静态确定 —— std 文档 `String.fromUtf8` 对不符合 UTF-8 序列的字节数组抛 `IllegalArgumentException`（`core_package_structs.md:6368-6388`）。`readLoop` 的 `try` 只包 `resp.readRawFrame()`，`translate` 抛异常后线程直接退出，既不置 `readerStopped`/`closed` 也不 `resp.close()`；随后 `next()` 永远轮询/超时返回 `None`，`isClosed()`/`isStopped()` 仍为 false。`MultiSubscription.pump` 因 `sub.next(None)` 永不返回而一起卡死
- **建议**：`readLoop` 用 `try` 包住整个循环体（含 `translate`），异常时统一标记 `readerStopped/closed` 并 `resp.close()`；`PubSubMessage` 的 `channel`/`payload` 按 docs/04 改为 `Array<Byte>`（或在 decode 层保留原始字节），至少不要因非法 UTF-8 杀死读线程

### [严重] #7 订阅队列无界增长，消费变慢或停止时必然 OOM

- **位置**：`f_redis/src/resp/subscription.cj:45,233-235`（`queue` 无上限 `add`）、`f_redis/src/resp/multi_subscription.cj:28,110-115`（聚合队列同样无上限，且与各 `Subscription.queue` 形成双份积压）
- **来源**：本次改动
- **判据**：review-checklist §5（无界容器，无拒绝路径）
- **证据**：静态确定 —— `readLoop`/`pump` 只要收到帧就无限 `queue.add`，没有容量上限、丢弃策略、阻塞背压或告警；`MultiSubscription` 还把每个子队列的消息再拷入聚合队列，积压期间两份常驻。每个 `PubSubMessage` 持有 3-4 个 String，高频频道下内存随积压线性增长直至 OOM
- **建议**：队列设可配置上限（例如按消息数/字节数），超限采用明确策略（丢弃并计数/阻塞读线程/整体关闭），并暴露丢弃计数；队列结构改用 `ArrayDeque`（同时消除 `remove(at: 0)` 的 O(n) 出队）

### [严重] #8 Subscription 写 socket 无锁：mutex 只保护本地集合，`resp.submit` 在锁外并发调用

- **位置**：`f_redis/src/resp/subscription.cj:59-68`、`70-79`、`82-100`、`102-120`（`synchronized` 块结束后才 `resp.submit`）、`163-189`（`close()` 锁外两次 `resp.submit` 与 `resp.close`）
- **来源**：本次改动
- **判据**：review-checklist §12.1（共享可变状态无保护、数据竞争）、§12.2
- **证据**：静态确定 —— 两个线程同时调用 `subscribe`/`unsubscribe`/`psubscribe`/`punsubscribe`，或 `close()` 与任一订阅方法并发，都会并发进入 `Resp.submit` → 同一个 `TcpSocket.write`；`Resp` 文档明确非线程安全、单线程使用（docs/08:121）。RESP 帧可能交错写出，破坏协议流；`close()` 的 `resp.close()` 也可能与 `submit` 写并发
- **建议**：增加独立的写锁（或在 `mutex` 内完成 `resp.submit`，把阻塞写与本地状态更新分开考虑），`close()` 的退订写与 `resp.close()` 同样串行化；在类注释/README 明确线程安全边界

### [严重] #9 Resp 写失败路径置 `closed=true` 却不关 socket，`close()` 又在 `closed=true` 时跳过 `socket.close()` → fd 泄漏；pipeline 写异常完全未处理

- **位置**：`f_redis/src/resp/resp.cj:94-99`（execute）、`109-114`（executeBytes）、`161-166`（submit）只 `closed.store(true)` 不 `socket.close()`；`resp.cj:233-238` 的 `close()` 以 `if (!closed.load())` 守卫，导致上述路径之后 `close()` 变成 no-op；`resp.cj:200-217`（pipeline 的 `socket.write` 未包 try，失败后连 `closed` 都不置）
- **来源**：本次改动
- **判据**：review-checklist §11（资源不对称 / 错误处理缺失）
- **证据**：静态确定 —— 写失败（对端 RST、broken pipe、超时看门狗已关 socket）后 `closed` 变 true、socket 句柄未关闭；之后调用方/池调用 `close()` 因 `closed` 已 true 直接返回，fd 永久泄漏直到进程退出；pipeline 写失败后连接仍被当作未关闭状态，可能归还池继续使用半包连接
- **建议**：抽出统一的写封装：写失败时先 `socket.close()` 再置 `closed` 并抛 `ConnectionException`；`close()` 改为无条件（或幂等）`socket.close()`，用独立标志区分“逻辑关闭”与“socket 已关”；pipeline 复用该封装并补 `timeout!`

### [严重] #10 `normalizeReply` 把 ZRANGE 系列 WITHSCORES 归一成嵌套对，但 SingleClient 这些方法用 `asStringList` 读取 → `withscores=true` 必抛

- **位置**：`f_redis/src/resp/normalize.cj:38-42`（`ZRANGE|ZREVRANGE|ZRANGEBYSCORE|ZREVRANGEBYSCORE` + `hasWithScores` → `asPairs`）、`normalize.cj:85-106`；调用方 `src/client/single_client.cj:6114,6128-6129`（`zrange`）与 `6150-6158`（`zrangebyscore`）均 `return asStringList(r)`（范围外引用）
- **来源**：本次改动
- **判据**：review-checklist §11（契约不符 / 逻辑错误）
- **证据**：静态确定 —— RESP2 扁平 `[m1,s1,m2,s2]` 被 `asPairs` 折成 `[[m1,s1],[m2,s2]]`，RESP3 服务端本就返回嵌套对；`asStringList` 对 `ReplyArray` 元素走 `else throw unexpected("string element", item)`（`convert.cj:104-120`）。因此 `zrange(..., withscores: true)`/`zrangebyscore(..., withscores: true)` 只要结果非空就抛 `RedisErrorException`；空结果才偶然成功
- **建议**：统一 withscores 出口：把 `zrange`/`zrangebyscore`/`zrevrange*` 的返回改为 `ArrayList<(String, Float64)>` 并用 `asScoredPairs`（与 `zpopmin` 一致），或让 normalize 不折这些命令、由调用方按需解析；补 `withscores=true` 单测

### [严重] #11 解码协议错误（非法前缀/非法数字/非法 UTF-8 行/属性负数）不回滚 pos、不关闭连接，连接会带错位缓冲回池

- **位置**：`f_redis/src/resp/resp2_decoder.cj:46-56`（只 catch `IncompleteFrame`，其他异常时 `pos` 已前进）、`:87,123`；`f_redis/src/resp/resp3_decoder.cj:38-48`、`:80,99,171,257-258`；`f_redis/src/resp/resp.cj:241-267`（`readReply` 未捕获 `decoder.next()` 的异常，也未关闭 socket）
- **来源**：本次改动
- **判据**：review-checklist §11（错误处理缺失 / 连接状态未知，docs/08:131-132 要求判死关连接）
- **证据**：静态确定 —— 例如服务端发 `Q1\r\n`：`Resp3Decoder.parse` 在 `pos += 1` 后抛 `RedisErrorException`，`next()` 不恢复 `pos`、不 compact；`Resp.readReply` 直接让异常冒泡，`closed` 仍 false，连接被池视为可用；下一条命令从剩余字节继续解析，必然错位。`parseAttribute` 遇 `n<0` 抛 `ArrayList` 的 `IllegalArgumentException`，同样不是 `RedisErrorException`/`IncompleteFrame`；非法 UTF-8 的 simple/error 行在 `readLine` 内抛 `IllegalArgumentException`
- **建议**：解码器把协议级错误统一包装成专用异常（如 `RespProtocolException`），`next()` 失败时清空/重置缓冲；`Resp.readReply`/`execute` 捕获解码异常后关闭 socket、置 `closed` 并抛 `ConnectionException`（不可恢复），避免错位连接回池

### [严重] `closed`、监听线程与 `dataPool` 关闭路径缺少同步，存在竞态与资源泄漏

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:54`、`:586-623`、`:796-813`、`:305-338`
- **来源**：本次改动
- **判据**：review-checklist §12.1 并发安全（共享可变状态无保护、检查-然后-写入、异步语义）/ §11 资源清理不对称
- **证据**：静态确定 —— `closed` 是普通 `Bool`，`isClosed()`/`startEventListener()`/`close()` 均无线程同步读取；`close()` 为 `if (closed) return; ... closed = true` 的非原子检查-然后-写入。`close()` 在 `:802-805` 不持 `poolMutex` 直接读/关 `dataPool`，而 `shard()`/`refreshShard()`/`rebuildLocked()`/`syncMaster()` 在 `poolMutex` 内替换 `dataPool`。存在三条具体交错：
  1. `close()` 在 `:800` 执行完 `stopEventListener()` 后、`:801` 写 `closed=true` 之前，另一线程 `startEventListener()` 在 `:587` 读到 `closed=false` 并 `spawn eventLoop()`（`:599`），随后 `close()` 返回，新监听线程存活并继续重连/建池；
  2. `close()` 与正在 `rebuildLocked()` 的线程并发：前者关闭旧池/读到 `None`，后者随后把新池写入 `dataPool`，该新池永远不会被关闭；
  3. `stopEventListener()`（`:618-622`）最多等 2 秒即静默返回，若监听线程卡在 `Subscription(cfg)` 构造或 `refreshShard()` 中，`close()` 继续执行后监听线程仍会运行；且 `eventLoop()` 在 `psubscribe` 成功后无条件调用 `refreshShard()`（`:658-662`），即使期间 `listenerClosed` 已置位也会重建数据池。
- **描述**：两个并发 `close()` 会同时通过检查并重复关闭；`close()` 与任意命令/刷新/启动操作并发时可能出现后台线程泄漏、连接与新数据池泄漏、`dataPool` 数据竞争。正常单线程使用不触发，但该类本身以多把 `Mutex`/原子状态设计为多线程共享对象，事件监听线程与业务线程必然并发。
- **建议**：把生命周期状态统一到一把锁或单一状态机（如 `CLOSED/CLOSING/RUNNING`）：`close()` 在锁内检查并置 `CLOSING`，阻止新 `startEventListener()` 与 `shard()` 建池；`stopEventListener()` 必须真正等待监听线程退出（超时返回失败/继续等待或关闭订阅连接强制唤醒），并让 `eventLoop` 在 `psubscribe` 后、`refreshShard()` 前检查 `listenerClosed`；`dataPool` 的关闭/替换统一在 `poolMutex` 内进行，避免锁外访问。

### [严重] `sendSentinel` 未把 `timeout` 传给控制命令，Sentinel 无响应时无限阻塞并拖死数据面

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:208`（另见 `:375`、`:378`、`:447`、`:450`、`:555`；超时默认值 `:75`、`:100`、`:133`）
- **来源**：本次改动
- **判据**：review-checklist §11 错误处理缺失 / §12.2 锁内 I/O；`Resp.readWithTimeout(None)` 直接 `readReply()` 无看门狗（`f_redis/src/resp/resp.cj:124-126`）
- **证据**：静态确定 —— `control.getOrThrow().execute("SENTINEL", args)` 未传 `timeout`，`Resp.execute` 默认 `timeout: ?Duration = None`，读回复路径无超时看门狗；连接成功但静默不回包的 Sentinel 会让 `sendSentinel` 持 `controlMutex` 永久阻塞。`refreshShard()`/`syncMaster()`/`buildShard()` 又在持 `poolMutex` 时调用它，进而使所有业务的 `shard()` 永久阻塞。`ClientPool.probe(..., timeout: timeout)` 在直接使用默认 `timeout=None` 的构造器时同样对不回包的节点无限阻塞。
- **描述**：构造器默认 `timeout = None`，门面默认 30s 但控制面从未使用该值；Sentinel 进程假死/网络半开时，单个控制命令即可挂死整个 `SentinelClient` 及所有并发命令，而不是在超时后抛 `ConnectionException` 并轮转下一个 Sentinel 地址。
- **建议**：`sendSentinel` 调用 `execute(..., timeout: timeout ?? Some(config.connectTimeout))`（或给控制面设置明确有限超时）；`ClientPool.probe` 调用处对 `timeout=None` 传入有限默认值；并发起探测与关池的长操作不要持 `poolMutex`。

### [严重] 多主拓扑中“主不可达且无可达从”的分片被直接剔除，哈希环缩容导致键迁移到错误主节点

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:426-464`（`:454-463`）、`:471-517`
- **来源**：本次改动
- **判据**：review-checklist §11 正确性 / 契约与规格不符；design §18.3（`kickUnavailable=false` 保留环位置、不迁移键）
- **证据**：静态确定 —— `shardTuples.add(...)` 仅在 `if (masterOk || reachable.size > 0)`（`:454`）时执行；若某 master 探测失败且所有从节点不可达（`reachable.size == 0`），该分片完全不进入 `shardTuples`，也未进入 `reachableMasters`，只置 `anyDown = true`。后续 `shardTuples.size == 1` 时直接返回剩余健康主的 `ClientPool`（`:478-490`）；多片时返回 `MultiPool`/`MultiMasterSlavePool`（`:507-517`），环上只剩健康分片。`unavailableShards` 传入的失联主 peer 不在 `shardTuples` 中，`MultiMasterSlavePool` 的 `addShard` 不会登记它（`multi_master_slave_pool.cj:52-57`、`:71-85`），因此该参数对这些失联主无效。
- **描述**：多 `masterName` 场景按主节点哈希环分片；某个主宕机且无可达从时，其环位置被删除，原本路由到该主的键全部迁移到其他主节点。默认 `kickUnavailable=false` 下契约要求保留环位置、命中该分片的命令失败而不迁键；当前行为会让读写落到错误主节点（可能写入错误分片/读不到已有数据），且 `isUnavailable(失联主)` 返回 `false`、`markUnavailable(失联主, false)` 抛未知分片。
- **建议**：为每个 `masterName` 都保留分片条目（主不可达且无从可建 `MasterSlavePool(primaryUnavailable=true)` 或等价占位/关闭池条目，并仍传入 `unavailableShards`），由 `kickUnavailable` 决定是否从活动环摘除；补多主部分失联用例覆盖两种开关。

### [一般] `MasterSlavePool` 连接预算在 README/design 中写成“只为 active 建池”，与实现及 connection-pooling 规格的“从池懒建”相反

- **位置**：`README.md:79`、`README_en.md:79`、`doc/spec/f-redis-client/design.md:353`、`doc/spec/f-redis-client/design.md:578`；对照 `doc/spec/f-redis-client/specs/f-redis/connection-pooling/spec.md:12-13`、`src/pool/master_slave_pool.cj:62,151,221`
- **来源**：本次改动（blame：`README.md:79` 为 `e0121225cd`，`design.md:246` 为 `ae411d019f`，均在 feature/redis 分支）
- **判据**：review-checklist §13（API / 配置 / 默认值与实现不符、规格与实现漂移）
- **证据**：静态确定 —— `MasterSlavePool` 实际持有 `replicaPools: HashMap<String, ClientPool>`（`master_slave_pool.cj:62`），`replicaPoolFor()` 在首次读分流时按从节点懒建 `ClientPool`（`:151`），读路径遍历 `replicaOrder` 逐从借用（`:217-244`）；规格 `connection-pooling/spec.md:23` 也明确常驻连接上界为 M×(1+被访问从节点数)。README/design 的“只为 active 建池 / 其余节点只保留 EndpointConfig 不建连接”表述错误，读者按 README 的连接预算估算会漏算从节点池，得出远低于实际的连接数上界
- **建议**：把 README:79 / README_en.md:79 与 design.md:353、578 改为“只为 active 节点立即可用；从节点在首次被读分流借到时懒建 `ClientPool`（上限 M），切换 active 时旧 active 池关闭”，并在 README 连接预算表补一行从节点懒建池

### [一般] design §13.6/§13.7 描述的 `BlockingPool`、`ClientPool.blocking(...)` 与 `maxSize = 64` 默认值与实现不符

- **位置**：`doc/spec/f-redis-client/design.md:246`、`doc/spec/f-redis-client/design.md:254-259`；对照 `src/pool/client_pool.cj:97-110,134`
- **来源**：本次改动（blame：`design.md:246` 为 `ae411d019f`）
- **判据**：review-checklist §13（文档过期 / API 与默认值与源码不符）
- **证据**：静态确定 —— 源码中不存在 `BlockingPool` 类型，也不存在 `ClientPool.blocking(...)` 静态预设工厂（全仓搜索 `ClientPool.blocking` / `static func blocking` 零命中）；阻塞池是 `ClientPool.blockingPool()` 私有方法内懒建的 `Pool<SingleClient>`，`setMaxSize(4)`（`client_pool.cj:107`），`borrowBlocking()` 固定 100ms 超时（`:134`）。design §13.6 行 246 写 `maxSize = 64`、行 254-259 表格写 `ClientPool.blocking(...)` 工厂，与实现及同文档 §13.7 表（maxSize 4）自相矛盾
- **建议**：将 §13.6 签名改为“`ClientPool.blockingPool()`（私有懒建，maxSize=4，borrowTimeout=100ms）”；§13.7 表格把 `ClientPool.blocking(...)` 改为“`ClientPool` 内阻塞池预设（私有，借阅入口 `borrowBlocking()`）”，或若确实想公开 `blocking` 工厂则补实现（需用户判断是否属于对外契约）

### [一般] Sentinel 规格承诺“订阅拓扑事件并配合定期全量刷新”，实现无定期全量刷新

- **位置**：`doc/spec/f-redis-client/specs/f-redis/sentinel-topology/spec.md:102`；对照 `src/sentinel/sentinel_client.cj:48-76,291-305,586-725`
- **来源**：本次改动（功能完备性，非 blame 回归）
- **判据**：review-checklist §14.1（承诺了但没实现）、§13（规格与实现漂移）
- **证据**：静态确定 —— 规格 `sentinel-topology/spec.md:102` 写“客户端 SHALL 通过订阅拓扑事件并配合定期全量刷新维持拓扑视图”；`SentinelClient` 中无 `Timer` / `refreshInterval` / 周期刷新线程，仅有：事件监听 `startEventListener()`/`eventLoop()` 订阅 `PSUBSCRIBE *` 后按事件触发 `refreshShard()`（`:586-725`）、监听连接断开重连后刷新一次（`:659`）、降级态 `shard()` 1s 节流重探测（`:291-305`）。正常态下若无 Sentinel 事件（事件丢失或断线期间漏收后重连已有一次，但事件通道正常却不推送时）不会定期全量校准拓扑，与规格承诺不符
- **建议**：二选一：① 在 `SentinelClient.startEventListener()` 的循环里加周期 `refreshShard()`（可配间隔，复用现有去抖）；② 若有意不做周期刷新，修订 `sentinel-topology/spec.md:102`，明确只有“事件驱动 + 重连后全量刷新”，不承诺定期刷新。需主 Agent/用户确认哪边为准

### [一般] README 未覆盖若干已公开的关键 API/能力

- **位置**：`README.md:5-14`（能力表与门面/连接预算章节）、`README_en.md:5-14`；对照 `src/pool/key_iterator.cj:30-124`、`src/facade/facade.cj:206,270`、`src/sentinel/sentinel_client.cj:586,604,725,770`、`doc/spec/f-redis-client/specs/f-redis/connection-pooling/spec.md:68-85`
- **来源**：本次改动
- **判据**：review-checklist §14.2（公开 API 未文档化）
- **证据**：静态确定 —— README 全文检索不到以下公开符号/能力：`KeyIterator` 与 `MultiPool.keyIteratorByScan`/`keyIteratorByKeys`（规格 connection-pooling §全库键遍历 要求“统一的键迭代器对外提供遍历能力”，且 tasks CRITICAL#4 已标 `KeyIterator` 改 public）、静态拓扑哨兵 `Redis.sentinel(shards: Array<MasterSlaves>)` 与 `StaticSentinelClient`（facade 规格有明确 Scenario，README 的 6 拓扑示例只给了 `Redis.sentinel(EndpointConfig, "mymaster")`）、`SentinelClient.startEventListener()/stopEventListener()`（哨兵自愈能力）、`markUnavailable()/isUnavailable()` 手动不可用开关、`Redis.broadcast(client, command, args)`。使用者仅看 README 不知道这些能力存在或如何调用
- **建议**：在 README 能力表/示例补齐上述入口（至少列出 `KeyIterator` 用法、`Redis.sentinel(shards)`、可用性开关与事件监听的入口名），`README_en.md` 同步

### [一般] docs/09 门面 API 与实现全面不符，示例代码无法编译

- **位置**：`f_redis/docs/09-门面API设计.md:10-24`、`:35-53`、`:62-68`、`:102-124`；实现 `f_redis/src/facade/facade.cj:30-52`、`:74-320`
- **来源**：本次改动（实现侧 `facade.cj` 为分支新增文件，`git log master..HEAD -- f_redis/src/facade/facade.cj` 有多笔提交；`docs/09` 只在 `84b394aef` 追加 `kickUnavailable` 一行，主体仍为 master 前草案）
- **判据**：review-checklist §13（API/配置/默认值与源码不符、示例不能用）
- **证据**：静态确定 —— 文档声明的 `Redis.init(poolOptions!: PoolOptions, blockingMaxSize!, user!, password!, db!, clientName!, connectTimeout!, commandTimeout!)` 在源码中不存在（`grep -rn "PoolOptions" f_redis/src` = 0）；实现只有 `public class Redis` 的无状态静态工厂（`facade.cj:74`）。文档 `single(host, port): SinglePool` / `multi(Array<(String,UInt16)>): MultiPool` / `multi(Array<MasterSlaves>): MultiMasterSlavePool` / `sentinel(...): SentinelClient` / `cluster(...): ClusterClient` 与实现 `single(config: EndpointConfig, ...): Command`、`multi(nodes: Array<EndpointConfig>, ...): Command`、`multiMasterSlave(shards: Array<MasterSlaves>, ...)`、`masterSlave(...)`、`sentinel(sentinel: EndpointConfig, masterName: String, ...)`、`cluster(seeds: Array<EndpointConfig>, ...)`（`facade.cj:76,92,109,126,152,169,186,206,285,299`）不一致；`MasterSlaves` 实际是 `public class MasterSlaves(master: EndpointConfig, replicas!: Array<EndpointConfig>)`（`facade.cj:30-52`），不是文档的 `struct MasterSlaves(host: String, port: UInt16, slaves: Array<(String,UInt16)>)`；静态拓扑哨兵实际返回 `StaticSentinelClient`（`facade.cj:206-212`、`src/sentinel/static_sentinel_client.cj:35`），文档写 `SentinelClient`。
- **描述**：按 `docs/09` 写的示例 `Redis(poolOptions: ...)`、`redis.single("10.0.0.1", 6379)`、`MasterSlaves("10.0.0.1", 6379, [...])` 全部不能编译；门面实际缺 `PoolOptions`/凭据集中入参，新增的 `masterSlave`/`multiMasterSlave`/`subscription`/`multiSubscription`/`broadcast` 文档未覆盖，使用者无法按文档接入。
- **建议**：以当前 `facade.cj` 为事实源重写 09 文档签名表、`MasterSlaves` 定义和全部示例；标明 `EndpointConfig` 承载凭据/库/超时，以及静态哨兵返回 `StaticSentinelClient`。

### [一般] 池/主从对象模型与参数默认值文档漂移（SinglePool/MasterSlaveClient/PoolOptions 不存在，阻塞池 checkOnReturning 实际为 true）

- **位置**：`docs/01-总体设计.md:62,72-76,86,93-96`；`docs/04-连接池设计.md:35-43,50-64,90-95,119-130,148-158,429-446,478-483,498-507`；`docs/07-待确认清单.md:P1,P8,P17,P18,P3/C20`；实现 `src/pool/client_pool.cj:50-120,128-135,264-285`、`src/pool/master_slave_pool.cj:55-90,130-170`
- **来源**：本次改动（`ClientPool` 等实现为分支新增/重写，`grep -rn "SinglePool\|MasterSlaveClient\|PoolOptions\|switchMaster\|masterAlive" f_redis/src` 全部 0 命中；文档相关段落 blame 在 master 前）
- **判据**：review-checklist §13（API/默认值与源码不符）
- **证据**：静态确定 —— 实现单节点池是 `public class ClientPool <: UnavailableSwitch`（`client_pool.cj:50`），用 `ClientPool.regular/blocking` 预设（`client_pool.cj:76-88,93-118`），不是 `SinglePool`/`PoolOptions`；`MasterSlavePool` 只持 `pool: AtomicReference<ClientPool>` + `replicaPools: HashMap<String, ClientPool>`（`master_slave_pool.cj:56-63`），不存在文档 04 §7 的 `MasterSlaveClient(master: SingleClient, slaves: ArrayList<SingleClient>)`，对外开关是 `switchActive`/`markUnavailable`（`master_slave_pool.cj:296,318`），不是 `switchMaster`/`masterAlive`。默认值不一致：文档 04:119-130 写 `initSize=1/minSize=1/maxSize=16/borrowTimeout=10ms/checkInterval=30s`，实现 `ClientPool.regular` 默认 `5/5/64/borrowTimeout=Duration.Max`（`client_pool.cj:82-87`）、`setCheckInterval(100 * Duration.millisecond)`（`:74`）。阻塞池实际硬编码 `maxSize=4`、`setCheckOnReturning(true)`（`client_pool.cj:102-118`），与文档 04:158/C20:198 及 P17 的“两池均 false”相反；文档 01:86 也照此写错。
- **描述**：类名、构造函数、默认值、检查开关都与代码不同；按文档参数名调用（如 `PoolOptions(...)`、`switchMaster`）无法编译，按文档默认值估算容量会相差 4 倍（16 vs 64）且归还探活策略被误判。
- **建议**：以 `ClientPool.regular/blocking` 与 `MasterSlavePool` 当前签名为准重写 01/04/07；统一 `checkOnReturning` 口径（阻塞池实现 true，与 C20 冲突需二选一并同步 C20）。

### [一般] retryOnWrite 与重试契约在实现中完全不存在

- **位置**：`docs/04-连接池设计.md:537-560`（§8.1）、`docs/01-总体设计.md:103-108`、`docs/05-Sentinel设计.md:75`、`docs/06-Cluster设计.md:132-134`、`docs/07-待确认清单.md:43-48(P6),189(C11)`、`docs/09-门面API设计.md:15`；实现全包
- **来源**：本次改动（`retryOnWrite` 在 `f_redis/src` 的 `grep -rni "retryOnWrite"` = 0；`doc/spec/f-redis-client/design.md` 已记 C11 由 §15.4 废止，但 `docs/` 未同步）
- **判据**：review-checklist §13（文档承诺 API/行为与实现不符）、§14（承诺了但没实现）
- **证据**：静态确定 —— 六个入口 `SingleClient`/`ClientPool`/`MasterSlaveClient`/`MasterSlavePool`/`SentinelClient`/`ClusterClient` 均无 `retryOnWrite` 参数（`single_client.cj:32-39`、`client_pool.cj:82-88`、`master_slave_pool.cj:83-90`、`sentinel_client.cj:75-81`、`cluster_client.cj:62-75`）；全仓无 `TRYAGAIN`/`CLUSTERDOWN` 重试逻辑（`grep -rniE "TRYAGAIN|CLUSTERDOWN" f_redis/src` 无命中）；`MovedRedirectException`/`AskRedirectException` 只在 `exception.cj:70,77` 声明、`cluster_client_command.cj:58-60` 抛起，无文档 §8.1/06 §4 所述“刷新槽表后重发、上限 retryTimes/指数退避”的自动重试。
- **描述**：文档详细规定重试矩阵（“发送前失败重试/发送后超时写命令不重试”“MOVED/ASK 必重试”），并让调用方传 `retryOnWrite`；实际既无该参数也无自动重试，按文档编写的调用代码编译失败，且调用方会误以为重试已被客户端托管。
- **建议**：统一口径：若已决定废止重试，删除/改写 04 §8.1、01 §5.4-5.5、05:75、06:132-134、09:15 与 P6/C11，并说明重试责任完全上移；若仍需要则补齐实现。

### [一般] 一致性哈希环数据结构、虚拟节点命名与路由方向与文档不符

- **位置**：`docs/04-连接池设计.md:243-247`、`:256-261`、`:264`、`:314-329`；实现 `src/ring/ring.cj:41-86,89-120`
- **来源**：本次改动（`ring.cj` 分支内新增，提交 `822a774f1`/`2ce85d0d6`；文档行 blame `e4d63c9` 等为 master 前）
- **判据**：review-checklist §13（规格与实现漂移）
- **证据**：静态确定 —— 文档 04:243 写虚拟节点串 `'${host}:${port}:${index}'`，实现为 `peer + "#" + i.toString()`（`ring.cj:56`），同一节点在环上的哈希位置与文档不同；文档 04:258/319 写 `TreeMap<UInt128, String>` + `backward`（≤ key 的最近虚拟节点），实现是 `protected class HashRing`（`ring.cj:41`）持有升序 `ArrayList<UInt128>` + `HashMap<UInt128, String> owner`，路由用 `lowerBound` 取 **≥ key 的后继**（`ring.cj:76-86`），并新增 `routeSkippingStale`/`pruneMissing`（`:89-120`）；文档写 `public class HashRing` 与 `poolOf(key): SinglePool`（04:256,316），源码无 `poolOf`、返回 `?String`。
- **描述**：文档不仅描述过时，还给出与实现相反的哈希输入与查找方向；任何按文档做跨实现兼容或单测固定向量的方案都会得到不同归属。
- **建议**：更新 04 §5.1-5.4：记录 `peer#index` 格式、`ArrayList+lowerBound` 选择与代码注释给出的实测 38× 依据、`protected HashRing` 与 `route/routeSkippingStale` 返回类型；删除 `TreeMap/backward` 段落。

### [一般] KeyIterator 承诺的公开 API 与能力未实现，签名与示例不可用

- **位置**：`docs/04-连接池设计.md:362-394`、`docs/07-待确认清单.md:15(P2),185(C7)`；实现 `src/pool/key_iterator.cj:30-127`
- **来源**：本次改动（`key_iterator.cj` 分支内新增 `2f330b0ea`/`4a17abd75`；文档行 blame master 前）
- **判据**：review-checklist §13（API 不符/示例不能用）、§14（承诺了但没实现）
- **证据**：静态确定 —— 文档声明 `public class KeyIterator <: Iterator<String>` 并有 `withDedup`、`nextBatch()`、`close()`、`bytesNext()` 及 `byKeys(nodes: Array<Command>, pattern: String)`/`byScan(nodes: Array<Command>, pattern, count=100)`（04:362-375）；实际 `key_iterator.cj:30` 为 `public class KeyIterator`（不继承 `Iterator<String>`），只有 `next()` 与 `nodeIndex()`（`:84-127`），工厂签名为 `byScan(nodes: Array<String>, scan: (String,String,Int64)->(String,ArrayList<String>), count!, dedup!)`、`byKeys(nodes: Array<String>, keys: (String)->ArrayList<String>, dedup!)`（`:61-82`）。`grep -rn "bytesNext\|nextBatch\|withDedup" f_redis/src` = 0；源码注释明确“二进制键场景目前按 UTF-8 文本处理（仓颉侧无独立字节键重载）”（`:24-27`），与 04:383 承诺的二进制安全遍历相反。文档示例 `KeyIterator.byScan(pool.nodes(), 'user:*', count: 500)`（04:389）无对应 `pool.nodes()` 公开方法且签名不匹配。
- **描述**：调用方无法按文档做 `for (k <- it)`、去重开关、分批拉取、`close()` 释放或二进制键遍历；`SCAN` 跨节点遍历的公开能力实际缩水为手动传节点名+回调。
- **建议**：二选一并同步文档与实现：要么补齐 `Iterator<String>` 实现、`withDedup/nextBatch/close/bytesNext` 与按 pattern 的工厂；要么把 04 §5.6 与 C7 改写为当前 API，并删除二进制键承诺。

### [一般] RESP 层可见性、归一化范围与 pipeline 签名与文档相反/不符

- **位置**：`docs/08-RESP层设计.md:7,11-16,18-45,47-48,93-103,124`、`docs/07-待确认清单.md:126-133(P16),197(C19)`；实现 `src/resp/resp_types.cj:27,47,218`、`src/resp/subscription.cj:19,42`、`src/resp/multi_subscription.cj:25`、`src/resp/normalize.cj:28-44`、`src/resp/resp.cj:200`
- **来源**：本次改动（`resp` 包为分支重写；`docs/08` 自 master 未改，blame `9765fe3ce`）
- **判据**：review-checklist §13（文档承诺与实现相反/规格漂移）
- **证据**：静态确定 —— 文档 08:7/16 与 C19 称 `resp` 包“没有任何公开 API、`Reply` 为 `protected`”；实际 `public abstract class Reply`（`resp_types.cj:47`），且 `public class PubSubMessage`/`public class Subscription`（`subscription.cj:19,42`）、`public class MultiSubscription`（`multi_subscription.cj:25`）均在 `fountain::f_redis.resp` 对外公开（模块 README 也直接 import）。文档 08:93-101 归一表列了 `XPENDING`、`XINFO`、`ZRANDMEMBER … WITHSCORES`、`EXEC` 由 `Resp` 归一，实际 `normalizeReply` 只处理 `HGETALL`/`CONFIG GET`/`SMEMBERS,SINTER,SUNION,SDIFF`/`ZPOPMIN,ZPOPMAX`/`ZRANGE,ZREVRANGE,ZRANGEBYSCORE,ZREVRANGEBYSCORE`（`normalize.cj:34-43`），其余四项缺分支。文档 08:38 的 `pipeline(commands: Array<Array<String>>, timeout!)` 与实现 `pipeline(commands: Array<(String, Array<String>)>)`（`resp.cj:200`）不同。
- **描述**：对外 API 面与文档完全相反（文档说不可见/无 public，实际公开 4 个类型）；RESP2 下 `XPENDING`/`XINFO` 扁平数组未按表归一，可能使依赖 `ReplyMap` 的转换路径行为与文档不一致；按 08 写 `pipeline` 调用编译失败。
- **建议**：更新 08 §2 可见性表（区分对外公开的 `Subscription/MultiSubscription/PubSubMessage` 与 `Reply` 的公开方式），补 `normalizeReply` 缺项或删表项，修正 `pipeline` 签名。

### [一般] RedisValue/T/PendingReply 返回类型契约自相矛盾且与实现不符

- **位置**：`docs/01-总体设计.md:124-140`；`docs/02-命令接口规范.md:88-111,113-137`；`docs/04-连接池设计.md:339,385`；`docs/03-命令覆盖清单/array.md:25,78`、`bitmap.md:25,37,40`、`cluster.md:13,28,30,40,53`、`connection.md:13,45`；实现 `src/value/pending_reply.cj:29`、`src/command/arraycommand.cj:38`、`bitmapcommand.cj:25,31,32`、`clustercommand.cj:26,41,53,55`、`connectioncommand.cj:26`、`genericcommand.cj:37,55`
- **来源**：本次改动（`PendingReply` 为分支内 T3.4 落地，`PendingReply` 文档 grep 为 0；04/01 矛盾段为 master 前）
- **判据**：review-checklist §13（文档与实现不一致、文档内自相矛盾）
- **证据**：静态确定 —— 源码中不存在 `RedisValue` 类型（`grep -rn "RedisValue" f_redis/src` = 0），文档仍以它描述内部帧（01:124-140、02:88）；04:339 写广播默认返回 `Array<RedisValue>`、04:385 写 `Command.keys/scan` 返回原始 `RedisValue`，与 02:109“`RedisValue` 不出现在任何接口签名”冲突，实际 `keys` 返回 `ArrayList<String>`（`genericcommand.cj:37`）、`scan` 返回 `(Int64, ArrayList<String>)`（`:55`）。§4.1 用不存在的占位类型 `T` 描述未定型返回（02:105、03 各骨架），实际这些 56 条接口返回的是公开类型 `PendingReply`（`value/pending_reply.cj:29`，如 `arop`、`bitconvert`、`clusterLinks`、`client`），文档 01/02/03 均未记载 `PendingReply` 及其 `text()/number()/texts()/isError()` 取值契约。
- **描述**：按文档实现调用方会引用不存在的 `RedisValue`/`T` 类型；新公开类型 `PendingReply` 无文档，用户不知道未定型命令不再抛异常而返回包装对象，也不知道如何取值。
- **建议**：全量替换文档中的 `RedisValue` 为 `Reply`（并说明仅 `rawExecute/rawExecuteBytes` 逃生口可见）；在 02 §4.1/§4.2 与 03 表/骨架中把 `T` 替换为 `PendingReply` 并写清取值 API；修正 04:339/385。

### [一般] Sentinel(05) 与 Cluster(06) 设计文档的类型/API 与实现不符

- **位置**：`docs/05-Sentinel设计.md:8-17,43-57,64-77,98-143`；`docs/06-Cluster设计.md:56-62,66-93`；实现 `src/sentinel/sentinel_client.cj:32-132,228-335,527,725`、`src/sentinel/static_sentinel_client.cj:35`、`src/cluster/slot_table.cj:22-162`、`src/cluster/cluster_client.cj:38-75`
- **来源**：本次改动（sentinel/cluster 在分支内重写，`git log master..HEAD` 多笔；05/06 文档自 master 未改）
- **判据**：review-checklist §13（API 签名与源码不符）
- **证据**：静态确定 —— 05 文档声明的 `NodeInfo`、`Topology`、`SentinelObserver`、`MasterSet` 在源码中零命中；`SentinelClient` 实际字段为 `dataPool: ?Command`、`poolMutex`、`listenerRunning/listenerClosed` 等（`sentinel_client.cj:32-73`），无 `pool: AtomicReference<Command>`；构造参数为扁平 `initSize/minSize/maxSize/borrowTimeout/checkOnCreation/checkOnBorrowing/checkOnReturning/timeout/debounceWindow/kickUnavailable`（`:75-132`），无 `poolOptions`/`retryOnWrite`；文档状态迁移的 `switchMaster` 实际为 `syncMaster()`/`refreshShard()`（`:291,527`），且初始化探测只发 `PING`（`client_pool.cj:166-171`），未做文档 05:69 的 `ROLE` 校验。06 文档的 `SlotTable.single(command: Command)`/`of(Array<(Int64,Int64,Command)>)`/`commandOf(slot|key)`/`ranges()` 在源码中不存在，实际是 `single(node: String)`/`fromRanges(Array<(Int64,Int64,String)>)`/`fromSlots(ArrayList<ClusterSlot>)`/`lookup(slot): ?String`/`withRange(..., node: String)`/`allNodes()`/`rangeCount()`（`slot_table.cj:34-162`）；`ClusterClient.init` 实际参数为 `maxRedirects/commandTimeout/options!: ?GroupOptions/kickUnavailable/refreshInterval/initSize...`（`cluster_client.cj:62-75`），文档 06:70-72 的 `ClusterOptions` 类型不存在。
- **描述**：按 05/06 写出的任何组合、槽表查询或初始化代码均不能编译；静态拓扑哨兵 `StaticSentinelClient` 与 `GroupOptions` 也未在文档出现。
- **建议**：按当前 `SentinelClient/StaticSentinelClient/SlotTable/ClusterClient` 签名重写 05/06 的类型与 API 段，删除不存在的模型类型，补 `StaticSentinelClient` 与 `GroupOptions` 说明。

### [一般] 03 命令覆盖清单与实现计数/签名不一致（bitfieldOps 漏记、auth 签名、607/599 口径）

- **位置**：`docs/03-命令覆盖清单/00-索引.md:3,5,15`；`docs/03-命令覆盖清单/bitmap.md:3,7,25-82`；`docs/03-命令覆盖清单/connection.md:25-37,43`（`auth`）；`docs/03-命令覆盖清单/array.md:3-7`；`docs/02-命令接口规范.md:5,32,62-63,178,196`；`docs/01-总体设计.md:5,62`；实现 `src/command/bitmapcommand.cj:25-33`、`connectioncommand.cj:25-26`、全部 `src/command/*.cj`
- **来源**：本次改动（03 文件在 `7d3902ff6`/`2ce85d0d6` 有 diff；`bitfieldOps` 为 `7d3902ff6` 新增变体，`auth` 签名在 `single_client.cj:394` 与接口 `connectioncommand.cj:25` 确认；607 条为文档旧口径）
- **判据**：review-checklist §13（API 与源码不符）、§14（公开 API 未覆盖）
- **证据**：静态确定 —— 实际 `BitmapCommand` 有 11 个方法，多出 `func bitfieldOps(key: String, ops: Array<BitfieldOp>): ArrayList<?Int64>`（`bitmapcommand.cj:33`），而 `bitmap.md` 头仍写 10 条、骨架无此方法（`:3,7,80-82`），`00-索引:15` 也写 10。`connection.md:43` 的 `func auth(username!: ?String = None, password: String)` 与实际 `func auth(password: String, username!: ?String)`（`connectioncommand.cj:25`）参数顺序/可选性不一致。文档反复称 607 条命令全部由 `Command`/`UnavailableNodeCommand` 实现（01:5,62；02:5,32,62-63,178,196），实际全仓接口方法数 614（599 命令 + 15 变体，commit `2c1aff1f8` 与 `README.md` 自述），且 `DBSIZE`/`FLUSHALL` 与 6 条订阅命令不在 `Command`（`grep -rnE "func (dbsize|flushall|subscribe|unsubscribe|psubscribe|punsubscribe|ssubscribe|sunsubscribe)" f_redis/src/command/*command.cj` 为空）。
- **描述**：bitmap 公开变体方法未进文档；connection 骨架无法按文档实现；命令总数与“607 个方法都抛 `UnavailableNodeException`”的承诺和实际 599/614 口径矛盾。
- **建议**：重新生成/同步 03 清单使其与 `scripts/signatures.baseline.txt`/`Command` 实际 614 方法一致（明确 599 命令 + 15 变体、8 条非 Command 命令去向），修正 bitmap 与 auth 骨架。

### [一般] 07 待确认清单状态、统计与约束条目过期且自相矛盾

- **位置**：`docs/07-待确认清单.md:3,43-48,60-65,91-94,135-149,159-165,175-199`；`docs/03-命令覆盖清单/00-索引.md:5`；`docs/README.md:19-21`
- **来源**：混合 —— 07 头部“13 项/P1~P13/C5~C17”、P11“151/607 已定”自 master 未改（blame `4eb99fa9`/`c710cfa6`，存量）；本次分支把 00-索引改为“551/607 已定、56 条 T”却未同步 07；同文件实际已有 P1~P22、C1~C22
- **判据**：review-checklist §13（文档自相矛盾/过期）；§14（约束/决策未反映实现）
- **证据**：静态确定 —— 07:3 写“13 项全部已定（P1~P13）… 约束 C5~C17”，同一文件包含 `## P14`~`## P22` 及约束表 `C1`~`C22`（`:109-199`）；07:93 写“当前 151/607 已定，404 条标 T”，与 00-索引:5“551/607 已定，56 条待核定”直接冲突；07:63 P8 写阻塞池默认 `blockingBorrowTimeout = Duration.Zero`，与 04:156/C20:198 的 `100ms` 及实现 `client_pool.cj:128-135` 的 `100 * Duration.millisecond` 冲突；`docs/README.md:21` 写“20 项决策记录”，与文件 22 项不一致。P6（retryOnWrite）、P16（resp 无 public）、P17（阻塞池 checkOnReturning=false）均已与实现相反（见前述条目）。
- **描述**：评审首先阅读的“已定决策清单”本身给出 3 套互相矛盾的进度/条目数，且多条“已定”约束已与代码相反；按 P8 配置阻塞池会得到 `Duration.Zero`（文档 04:156 自己说明会让池空时永远借不到），按 P17 会误判归还检查策略。
- **建议**：把 07 的头部、P6/P8/P11/P16/P17、C11/C19/C20 按当前实现和 `doc/spec` 决定一次性重写或标注“已废止”；与 00-索引统一 551/56（或实现真实值）。

### [一般] docs/02 承诺的二进制 `Array<Byte>` 重载未实现

- **位置**：`docs/02-命令接口规范.md:94,132`、`docs/07-待确认清单.md:91(P11),194(C16)`；实现 `src/command/*.cj`、`src/client/single_client.cj:86`、`src/pool/client_pool.cj:229`
- **来源**：本次改动（命令接口在分支内重生成，文档行描述自 master 前）
- **判据**：review-checklist §14（承诺了但没实现）；§13
- **证据**：静态确定 —— 文档称“非 UTF-8 字节请用 `*Bytes` 重载，返回 `Array<Byte>`”“二进制值 | `Array<Byte>` 重载（与 String 版本共存）”。在 22 个分类接口中搜索 `Array<Byte>` 只命中 3 处**返回类型**（`bfScandump`/`cfScandump`/`functionDump`），**没有任何以 `Array<Byte>` 为形参的重载**；二进制发送只有逃生口 `rawExecuteBytes`（`single_client.cj:86`、`client_pool.cj:229`）。
- **描述**：使用方拿到非 UTF-8 的键/值无法按文档调用对应命令重载，只能绕到 `rawExecuteBytes` 手工拼命令名，文档承诺的二进制安全命令层不存在。
- **建议**：补充文档说明当前仅支持 `rawExecuteBytes` 逃生口，或按文档生成 `Array<Byte>` 重载并补测试。

### [一般] UnavailableNodeCommand 声明/构造契约与文档不符

- **位置**：`docs/02-命令接口规范.md:169-199`、`docs/07-待确认清单.md:20-24(P3),186(C8)`、`docs/01-总体设计.md:117-120`、`docs/05-Sentinel设计.md:77`；实现 `src/command/unavailable.cj:24-40`
- **来源**：本次改动（`unavailable.cj` 在分支内重构；文档行 blame `0a4e39ba`/`e4d63c9` 为 master 前）
- **判据**：review-checklist §13（API 签名/可见性不符）
- **证据**：静态确定 —— 文档写 `protected UnavailableNodeCommand(private let host: String, private let port: UInt16)` 且参数字段仅用于拼固定消息 `'host:port'`；实际 `public class UnavailableNodeCommand` 只有 `private let peer: String` 与 `public init(peer: String)`（`unavailable.cj:24-30`），所有方法 `throw UnavailableNodeException(peer)`（如 `:37-39`），消息完全由调用方传入的 `peer` 决定。实际构造器是 `public`，外部可任意构造假占位对象，与文档 02:185“外部不能随意 new 出来”相反；文档的 `(host, port)` 两参构造也不存在。
- **描述**：按文档无法构造（两参被拒），且构造可见性契约失效（外部可构造）；异常消息没有强制 `host:port` 格式。
- **建议**：统一为当前 `init(peer: String)` 并改文档，或恢复 `protected init(host, port)` 与固定消息格式；在文档明确异常消息契约。

### [一般] 关闭后调用命令的异常类型与 §5.7 契约不符

- **位置**：`docs/01-总体设计.md:146`、`docs/04-连接池设计.md:532`；实现 `src/pool/client_pool.cj:131-132,180-181`、`src/pool/master_slave_pool.cj:154,204,323,355,385`、`src/pool/multi_pool.cj:145-146,204-205,213-214,230-231,250-251,313-314`、`src/pool/multi_master_slave_pool.cj:113-114,213`、`src/resp/resp.cj:92,107,159,175,202`
- **来源**：本次改动（池层实现在分支内重写；文档 §5.7 自 master 前）
- **判据**：review-checklist §13（契约与实现不符）
- **证据**：静态确定 —— 文档 01:146 承诺“对已关闭对象调用命令方法抛 `ConnectionException`”；实际各池在 `closed` 分支直接 `throw PoolExhaustedException("<kind> pool is closed")`，仅 `Resp`/`SingleClient` 路径抛 `ConnectionException`。
- **描述**：上层若按文档只捕获 `ConnectionException` 处理关闭态，会漏捕池层的 `PoolExhaustedException` 并误判为“池耗尽可重试”，与关闭语义冲突。
- **建议**：选定统一异常（建议文档改为 `PoolExhaustedException` 或实现统一抛 `ConnectionException`），并同步 01 §5.7 与 04 §8 表格。

### [一般] 03 命令覆盖清单的「接口骨架」与 `src/command` 真实接口大面积不一致（生成器双路径漂移）

- **位置**：
  - `f_redis/docs/03-命令覆盖清单/json.md:6,12-36,42-123`；对照 `f_redis/src/command/jsoncommand.cj:25-49`
  - `f_redis/docs/03-命令覆盖清单/pubsub.md:32,42-47`、`f_redis/docs/03-命令覆盖清单/server.md:154,164`；对照 `f_redis/src/command/pubsubcommand.cj:24-34`（9 个方法）、`f_redis/src/command/servercommand.cj`（89 个方法）
  - 生成器：`f_redis/scripts/gen_commands.py:2410-2471`（文档 `main()` 路径）与 `f_redis/scripts/gen_commands.py:913-956`（源码 `rows_of()` 路径）、`:994-995`（排除 8 条命令）、`:932-934`（JSON 特判）、`:1051-1059`（位置/命名形参重排）、`:803-832`（剔除形状变体参数）、`:1110-1136`（`--check-cj`）、`:2528-2552`（`--check`）
- **来源**：本次改动（本分支新增/刷新全部 03 清单与生成器）
- **判据**：review-checklist §13（API / 参数与源码不符、示例代码不能用、文档过期）+ §14.1
- **证据**：静态确定 + 命令复核 —— 逐文件解析 17 份 md 的接口骨架与对应 `src/command/*.cj` 后比对，差异如下：
  1. **JSON 全部 25 个方法返回类型错误且自相矛盾**：`json.md:6` 写“已定 25 / 待核定 0”，但表 `:12-36` 与骨架 `:42-123` 全部标 `T`（`json.md:129` 还写“标 T 的返回类型待逐条核定”）；真实接口 `jsoncommand.cj:25-49` 全部返回 `?JsonValue`（`docs/02-命令接口规范.md:19,104` 也写 JSON 返回 `JsonValue`）。根因是 `rows_of()` 的 JSON 特判（`gen_commands.py:932-934`）只在生成源码的路径生效，文档 `main()` 未复用该修正。
  2. **8 个被排除出 `Command` 的命令仍写进“接口骨架”**：`pubsub.md:32,42-47` 声称 `PubSubCommand` 有 `psubscribe/punsubscribe/ssubscribe/subscribe/sunsubscribe/unsubscribe`，`server.md:154,164` 声称有 `dbsize`/`flushall`；实际 `pubsubcommand.cj` 只有 9 个方法、`servercommand.cj` 只有 89 个方法，均无这些方法（`gen_commands.py:837-838` 的 `EXCLUDED_COMMANDS`，`:994-995` 只在源码路径过滤）。`scripts/README.md:3` 自己也写“8 条不进 Command”，文档内部互相打架。
  3. **15 个便捷变体方法在文档骨架中缺席**（本部分涉及 14 个）：`generic.md` 缺 `sortStore`（`genericcommand.cj:64`）；`geospatialcommand.cj:35-36` 的 `georadiusWithDetail`/`geosearchWithDetail`；`hashcommand.cj:58-59` 的 `hrandfieldOne`/`hrandfieldCount`；`listcommand.cj:49-50` 的 `lpopCount`/`rpopCount`；`setcommand.cj:54-56` 的 `srandmemberOne`/`srandmemberCount`/`spopCount`；`sortedsetcommand.cj:63-66` 的 `zrandmemberOne`/`zrandmemberCount`/`zrankWithScore`/`zrevrankWithScore`（另 1 个 `bitfieldOps` 属其他子轮）。变体只在 `emit_cj()` 的 `extra_decls`（`gen_commands.py:1141,1071-1072`）注入接口，文档生成路径完全不读 `_variant_meta()`。
  4. **文档骨架保留了源码已剔除的形参**：22 个方法在文档里列出源码接口中已不存在的参数（`gen_commands.py:803-832` 的 `EXCLUDE_PARAMS` 只在源码路径 `params_for_cj()` 生效）。例：`geospatial.md:56-64` 的 `withcoord/withdist/withhash/storekey/storedistkey` 对照 `geospatialcommand.cj:29`；`hash.md:116-123` 的 `count/withvalues/novalues` 对照 `hashcommand.cj:50-51`；`list.md:108-123` 的 `count/countNumMatches` 对照 `listcommand.cj:37-50`；`sorted-set.md:133,171,197` 的 `count/withscores/withscore` 对照 `sortedsetcommand.cj:45-66`；`stream.md:75-97` 的 `justid` 对照 `streamcommand.cj:28,30`；`vector-set.md:47-76` 的 `raw/withscores/count/withattribs` 对照 `vectorsetcommand.cj:28-37`。
  5. **40 个方法的形参顺序不可编译**：文档骨架直接输出 `signature()` 的原始顺序（`gen_commands.py:780-782`），命名形参出现在位置形参之前，例如 `generic.md:89-102` 的 `migrate(host, port, key!: ..., emptyString!: ..., destinationDb, timeout, ...)`；仓颉要求位置形参在前、命名形参在后（生成器自己的注释 `gen_commands.py:1051-1059`），同一命令在 `genericcommand.cj:38` 已被重排为 `host, port, destinationDb, timeout, key!, ...`。按文档骨架复制代码无法编译。
  6. **现有 CI 校验抓不到**：现场只读运行 `python3 scripts/gen_commands.py --check` 返回 `OK: docs/03 与命令库一致（23 个文件）`，`python3 scripts/gen_commands.py --check-cj` 返回 `OK: src/command 与命令库一致`；两条校验各自只比对“文档 vs 文档路径”和“源码 vs 源码路径”，从不互相比对，所以上述漂移可在 CI 全绿下长期存在。
- **描述**：03 清单是使用者按分类查阅客户端 API 的入口，其“接口骨架（`fountain::f_redis.command`）”被当作真实 `public interface` 呈现，却在返回类型、方法集合、形参、参数顺序四个层面与 `src/command` 不一致；读者会以为 `subscribe`/`dbsize` 可在 `Command` 上调用、JSON 返回未定 `T`、`sort` 带 `STORE` 参数，或按骨架写出编译不过的代码。
- **建议**：消除生成器的双路径——文档生成改为直接复用 `rows_of(group)` 同一批行数据（含 `EXCLUDED_COMMANDS` 过滤、JSON 返回类型修正、`PendingReply` 后置修正、`EXCLUDE_PARAMS`、位置/命名重排与变体注入），在 `main()` 中同时输出“接口骨架”与真实接口；`--check` 增加“从 `src/command/*.cj` 解析签名并与文档骨架逐方法比对”的校验。若希望文档保留完整 Redis 命令清单（含 8 条不进 `Command` 的命令），须在表格/骨架中明确标注“不进 `Command`”，并从“接口骨架”代码块中移除对应方法。

### [一般] `scripts/README.md` 声称的“内置校验”、生成来源与命令用法与 `gen_commands.py` 实现不符

- **位置**：`f_redis/scripts/README.md:3,11-18,27-32`；对照 `f_redis/scripts/gen_commands.py:1151-1159,74-85,1594-1626,2581-2597`
- **来源**：本次改动（`scripts/README.md` 为本分支新增）
- **判据**：review-checklist §13（文档承诺与实现不符）+ §14（README 覆盖/脚本用法遗漏）
- **证据**：静态确定 ——
  1. `scripts/README.md:27-32` 把下列内容写成“内置校验”：方法名在接口内唯一、形参名满足 `^[a-z][A-Za-z0-9]*$` 且方法内唯一、命令清单总数 607、`Command` 继承列表与分类表逐项一致、容器命令兜底仅 20 个。实际 `gen_commands.py` 里仅有的强制校验是 `:1154-1158` 的“599+15=614 计数”和“全接口方法名不重复”；全文搜不到形参名正则/唯一性检查、607/22/20 计数断言或继承列表比对（`command_root()` 只是按 `GROUPS` 拼接，不存在校验）。
  2. `scripts/README.md:32` 写“`--check` 全量比对已生成文件，任何漂移都会暴露”；实际 `main_check()`（`:2528-2552`）只比对 03 文档与文档生成器的产物，不比对 `src/command`，且上面发现 #1 已证明 `--check` 与 `--check-cj` 同时通过时两套产物仍大面积不一致。
  3. `scripts/README.md:3` 写“`docs/03-命令覆盖清单/` 与 `Command` 的 614 个接口方法……由本目录的脚本从 `commands.json` 机械生成”；实际有 2 条补录命令 `BITCONVERT`/`BITROAROP` 硬编码在 `gen_commands.py:74-85`，15 个便捷变体硬编码在 `:1604-1626`/`:1594-1601`，均不在 `commands.json`；另外 614 个方法分布在 22 个分类接口（`Command` 自身方法数为 0，`docs/02-命令接口规范.md:57`），写成“`Command` 的 614 个接口方法”易误导。
  4. 用法清单 `scripts/README.md:11-18` 与 `--help`（`gen_commands.py:2594-2597`）都未列出 `--emit-client`；但 `gen_commands.py:2581-2583` 支持该参数，并会重写 `src/client/single_client.cj`（`emit_client()`，`:2267-2407`），维护者按 README 操作不会知道这个会改源码的入口。
- **建议**：按实现重写 `scripts/README.md` 的“内置校验”与用法：要么补齐对应校验代码（形参正则/唯一性、607/22/20 断言、docs↔src 交叉校验），要么删掉未实现的承诺；明确写出 `EXTRA`/变体是脚本内手写数据而非来自 `commands.json`；把 `--emit-client` 补进 README 和 `--help`（或标注内部参数）。

### [一般] 文档承诺可重复参数展开为 `Array<T>`，但三元素可重复 block（`GEOADD`/`JSON.MSET`/`TS.MADD`）被压平为单组形参

- **位置**：`f_redis/scripts/README.md:23`；生成器 `f_redis/scripts/gen_commands.py:715-733`；文档 `f_redis/docs/03-命令覆盖清单/geospatial.md:12,27-35`、`f_redis/docs/03-命令覆盖清单/json.md:25,99`、`f_redis/docs/03-命令覆盖清单/timeseries.md:22,180`；对照 `f_redis/src/command/geospatialcommand.cj:25`、`f_redis/src/command/jsoncommand.cj:38`、`f_redis/src/command/timeseriescommand.cj:35`
- **来源**：本次改动
- **判据**：review-checklist §14.1（只处理部分输入：只支持单组）+ §13（文档生成规则与实际接口不符）
- **证据**：静态确定 —— `scripts/README.md:23` 承诺“可重复 → `Array<T>`，成对重复 → `Array<(K, V)>`”；`commands.json` 中 `GEOADD`、`JSON.MSET`、`TS.MADD` 的参数均为 `type=block, multiple=true` 的三元素块（`longitude/latitude/member`、`key/path/json`、`key/timestamp/value`），文档语法列也确实带 `...`。但 `_expand_arg()` 只在 `len(kids)==2` 时把多值块合并为 `Array<(T1,T2)>`（`gen_commands.py:715-723`），三元素块走 `:731-733` 逐个展开成单个位置形参，于是文档骨架与真实接口都只有一组形参：`geoadd(key, longitude, latitude, member, ...)`、`jsonMset(key, path, json)`、`tsMadd(key, timestamp, value)`，无法一次传多组三元组（`GEOADD` 多成员、`JSON.MSET` 多文档、`TS.MADD` 多样本）。
- **描述**：Redis 命令本身支持一条命令写入多组数据，公共 `Command` 接口却只能写一组，调用方必须循环发 N 条命令（语义/原子性窗口与原命令不同，且 TS.MADD/JSON.MSET 的批量能力缺失）。文档表/骨架未作任何限制说明。
- **建议**：在 `_expand_arg()` 中对 `block && multiple && len(kids)>=3` 生成有序集合形参（三元素可映射 `Array<(T1, T2, T3)>`，或拆为并列 `Array<T>` 并校验等长），同步生成器实现与文档；若暂不支持，需在接口注释与 03 文档语法列标注“单组”，去掉误导。属公共接口变更，需用户确认。

### [一般] 03 文档语法/骨架列出的多项选项在 `Command` 接口中无任何可达入口（`EXCLUDE_PARAMS` 剔除后无替代变体）

- **位置**：`f_redis/scripts/gen_commands.py:803-832`（剔除表）、`:1604-1626`（变体表只覆盖部分命令）；对照文档与真实接口：
  - `f_redis/docs/03-命令覆盖清单/geospatial.md:16-20,56-115` ↔ `f_redis/src/command/geospatialcommand.cj:29-36`（`GEORADIUS*` 的 `WITHHASH`、`STORE``STOREDIST`，`GEOSEARCH` 的 `WITHHASH` 无入口；`georadiusWithDetail`/`geosearchWithDetail` 只固定发 `WITHDIST WITHCOORD`）
  - `f_redis/docs/03-命令覆盖清单/hash.md:37-38,116-123` ↔ `f_redis/src/command/hashcommand.cj:50-51,58-59`（`HSCAN NOVALUES`、`HRANDFIELD count WITHVALUES` 无入口；`hrandfieldCount` 只返回 `ArrayList<String>` 不含 values）
  - `f_redis/docs/03-命令覆盖清单/list.md:25,109-115` ↔ `f_redis/src/command/listcommand.cj:38`（`LPOS COUNT num-matches` 无入口）
  - `f_redis/docs/03-命令覆盖清单/sorted-set.md:32,133` ↔ `f_redis/src/command/sortedsetcommand.cj:45,63-64`（`ZRANDMEMBER count WITHSCORES` 无入口，`zrandmemberCount` 只返回成员列表）
  - `f_redis/docs/03-命令覆盖清单/stream.md:15,17,75-97` ↔ `f_redis/src/command/streamcommand.cj:28,30`（`XCLAIM`/`XAUTOCLAIM` 的 `JUSTID` 无入口）
  - `f_redis/docs/03-命令覆盖清单/vector-set.md:15,19,20,24,47-76` ↔ `f_redis/src/command/vectorsetcommand.cj:28,32,33,37`（`VEMB RAW`、`VLINKS WITHSCORES`、`VRANDMEMBER count`、`VSIM WITHSCORES/WITHATTRIBS` 全部无入口，且该分类没有任何便捷变体）
- **来源**：本次改动
- **判据**：review-checklist §14.1（承诺了但没实现 / 只处理部分输入 / 枚举新选项没有分支）+ §13
- **证据**：静态确定 —— `EXCLUDE_PARAMS`（`gen_commands.py:803-832`）从接口删除了上述选项形参，`SIMPLE_VARIANTS`/`VARIANT_SPECS`（`:1604-1626`）仅为 `HRANDFIELD/SPOP/SRANDMEMBER/ZRANDMEMBER`（返回 `ArrayList<String>`，无 pairs 形态）、`LPOP/RPOP`、`ZRANK/ZREVRANK WITHSCORE`、`GEORADIUS/GEOSEARCH`（仅 `WITHDIST+WITHCOORD`）等补了变体；上述列出的选项在对应 `src/command/*.cj` 接口签名中均无对应方法或形参（逐接口解析比对：`justid`、`raw`、`withattribs`、`novalues`、`countNumMatches`、`storekey`、`storedistkey`、`withhash` 等均 0 命中）。文档表格的语法列与“接口骨架”仍按 commands.json 完整写出这些选项/参数。
- **描述**：调用者按 03 文档的语法与骨架传 `justid`、`novalues`、`raw`、`withattr...`、`withhash` 等参数会在编译期失败；这些选项既未被接口支持，也没有 `*_typed.cj`/其他重载承接，属于 Redis 命令能力承诺与客户端 API 的实际缺口。
- **建议**：按 `EXCLUDE_PARAMS` 每一项建立决策表：要么用类型确定的重载补全（按 `docs/02-命令接口规范.md:148` 的约定放进独立扩展文件，不写回自动生成的接口文件），要么在 03 文档语法列/接口注释中明确标“客户端接口暂不支持该选项”，并从骨架删除对应形参。属对外能力承诺，需用户确认补实现还是降文档承诺。

### [一般] 互斥/成组选项缺少校验，可拼出服务端必拒的非法命令

- **位置**：`f_redis/src/client/single_client.cj:6001-6004`（`zinter` 可同时 SUM/MIN/MAX/COUNT）、`:1950-1953`（`ftCreate` 可同时 HASH+JSON、ENABLE+DISABLE）、`:4321-4322`（`set` 可同时 NX+XX）、`:730-733` / `:744-746`（`blmove`/`blmovem` 可同时 LEFT+RIGHT）、`:635-642`（`bitop` 可同时 AND+OR+XOR）、`:167-168`（`aclLog` count 与 RESET 可同时出现）
- **来源**：本次改动
- **判据**：review-checklist §10 正确性（缺少边界校验）；对照同文件 `bitfield:592-596` 已做互斥计数校验
- **证据**：静态确定 —— 各布尔/可选参数分别独立追加 token，没有任何互斥检查
- **描述**：同一组互斥 token 同时为真时会拼出如 `ZINTER ... SUM MIN ...`、`SET k v NX XX`、`BITOP AND OR ...` 的非法命令，运行期才由服务端报错；`bitfield` 已有校验，说明是其余生成包装未统一处理。
- **建议**：在生成器中为互斥选项生成守卫（类似 `bitfield` 的 `__ov` 校验），异常在客户端侧提前抛出 `RedisErrorException`；并为每个互斥组补负向单测。

### [一般] （F1）`ErrorPropagation_test` 三个用例在握手 PING 阶段即抛出异常，`c.get` / `c.set` 从未执行（虚假覆盖“失败即抛不重试”）

- **位置**：`f_redis/src/client/ErrorPropagation_test.cj:16-34`（`open`）、`:43,45`、`:67,69`、`:89,91`
- **来源**：本次改动（新增测试文件）
- **判据**：review-checklist §11（错误处理 / 测试契约）/ §14（覆盖有效性）
- **证据**：静态确定 —— `Resp` 构造时即执行握手（`f_redis/src/resp/resp.cj:54-70`），握手第 3 步是 `PING`（`f_redis/src/resp/handshake.cj:84,117-128`）。三个脚本在 HELLO 回复（`%1\r\n+proto\r\n:3\r\n`）之后分别只写了 `-WRONGTYPE bad`、`-MOVED 1234 127.0.0.1:7000`、无内容，都**没有 `+PONG`**：用例 1/2 的 `-ERR` 帧被握手 PING 的 `failIfError` 消费并抛 `RedisErrorException`（`handshake.cj:118`），用例 3 的握手 PING 读超时抛连接异常；`open` 在 `SingleClient(...)` 构造处即抛出，`holder` 保持 `None`，第 45/69/91 行的 `c.get` / `c.set` 不可达。
- **描述**：三个用例断言的消息（`"WRONGTYPE bad"`、`startsWith("MOVED")`、`thrown`）恰好与握手 PING 的报错一致，所以即使 `SingleClient.get/set` 完全不抛错也会通过；注释“只建立过一次连接、只发过一条命令”也与实际发送的 `HELLO` + `PING` 不符。该文件声称验证的“服务端错误立即转 `RedisErrorException`、不做重试”实际一段都没测到。
- **建议**：脚本补 `+PONG`（如 `"%1\r\n+proto\r\n:3\r\n+PONG\r\n-WRONGTYPE bad\r\n"`），并在假服务端计数收到的请求命令（断言含一条 `GET`/`SET`）；再各加一条“错误后客户端可复用/或必须关闭”的行为断言。

### [一般] （F2）`Redis.cluster` 的 `kickUnavailable` 被静默忽略（且未像单主入口那样提示）

- **位置**：`f_redis/src/facade/facade.cj:285-296`（`cluster(seeds)`）、`:299-314`（`cluster(shards)`），参数转发见 `:292`、`:310`；消费方 `f_redis/src/cluster/cluster_client.cj:60,64,70`
- **来源**：本次改动
- **判据**：review-checklist §14.1（接线缺失 / 配置项被接受却从未使用）、§1（死配置字段）
- **证据**：静态确定 —— 全仓 `grep -n kickUnavailable cluster/cluster_client.cj` 只命中 `:60`（字段声明）、`:64`（构造参数）、`:70`（`this.kickUnavailable = kickUnavailable`）三处，无任何读取；字段注释自述“仅内部多主分片池**将来**使用”。同源：`cluster_client.cj:64` 的 `options!: ?GroupOptions` 同样只声明不读取（`grep -n options` 仅命中外形声明）。
- **描述**：`Redis.cluster(..., kickUnavailable: true)` 与 `Redis.multi(...)`/`Redis.masterSlave(...)` 暴露同名参数，前者却静默无效：不进入任何池、也不触发 `notifyKickIgnoredOnce()`（`facade.cj:82,99,159,176,193` 都在单主/静态哨兵路径上调用了提示）。调用方以为“不可用节点会被摘除”，实际不会，属于契约与实现不符。另外 `sentinel(sentinels, masterNames)` 在 `masterNames.size > 1` 但运行期只剩 1 个可达主时会回落到单池，此时 `kickUnavailable` 同样失效且无提示（`sentinel/sentinel_client.cj:511-523`）。
- **建议**：二选一并写清文档：① 把 `kickUnavailable` 传到 `ClusterClient` 内部按主节点建的池（`applySlotsLocked` 建池处），与 `SentinelClient` 一致；② 暂不支持时在 facade 移除该参数或在入口调用 `notifyKickIgnoredOnce()` 并在文档标注对 cluster 不生效。`ClusterClient.options` 同样应接线（透传 `broadcastConcurrent` 或直接删除）。

### [一般] 49 个新增测试文件缺少 Apache 2.0 版权头（系统性合规缺口）

- **位置**：以下文件第 1 行均直接为 `package ...`，无许可证头：`f_redis/src/client/ErrorPropagation_test.cj:1`、`PendingReply_test.cj:1`、`SingleClient_test.cj:1`、`f_redis/src/exception/Exception_test.cj:1`、`f_redis/src/facade/FacadeKickUnavailable_test.cj:1`、`FacadeTopology_test.cj:1`、`Facade_test.cj:1`、`f_redis/src/integration/RealRedisSmoke_test.cj:1`、`f_redis/src/cluster/ClusterClient_test.cj:1`、`Crc16_test.cj:1`、`SlotTable_test.cj:1`、`f_redis/src/command/Command_test.cj:1`、`f_redis/src/convert/Convert_test.cj:1`、`f_redis/src/ring/Aggregate_test.cj:1`、`Keys_test.cj:1`、`Ring_test.cj:1`、`f_redis/src/value/Value_test.cj:1`、`f_redis/src/pool/Broadcast_test.cj:1`、`ClientPoolBlocking_test.cj:1`、`ClientPoolProbe_test.cj:1`、`ClientPoolRegular_test.cj:1`、`CommandWire_test.cj:1`、`ConcurrentBroadcast_test.cj:1`、`IsAliveChecker_test.cj:1`、`KeyIterator_test.cj:1`、`MasterSlavePool_test.cj:1`、`MasterSlaveReadSplit_test.cj:1`、`MultiKeyExec_test.cj:1`、`MultiMasterSlavePool_test.cj:1`、`MultiPoolCommand_test.cj:1`、`MultiPoolTopology_test.cj:1`、`MultiPoolUnavailable_test.cj:1`、`MultiPool_test.cj:1`、`SyncCounterConcurrency_test.cj:1`、`f_redis/src/resp/ConnectTimeout_test.cj:1`、`Encoder_test.cj:1`、`Handshake_test.cj:1`、`MultiSubscription_test.cj:1`、`Normalize_test.cj:1`、`Pipeline_test.cj:1`、`PushDispatch_test.cj:1`、`Resp2Decoder_test.cj:1`、`Resp3Decoder_test.cj:1`、`Resp3Null_test.cj:1`、`RespSocket_test.cj:1`、`RespTypes_test.cj:1`、`Subscription_test.cj:1`、`Timeout_test.cj:1`、`f_redis/src/sentinel/SentinelClient_test.cj:1`
- **来源**：本次改动（49 个文件均为 feature/redis 分支新增，`git diff --name-status master` 全部为 `A`）
- **判据**：fountain-baseline §3（Apache 2.0 全文位于 package 之前）；review-checklist §10/§13
- **证据**：静态确定 —— 逐文件核对首行均为 `package fountain::f_redis...`，无任何许可证注释；与 `cjpm.toml` 声明的 `license = ["Apache-2.0"]` 不一致
- **描述**：本模块新增测试文件系统性缺 Apache 2.0 版权/许可证头，发布仓库时存在合规与归属风险；该根因在 part05/06/07/08/09/10/11/17/18 均独立出现，合并为一条。
- **建议**：统一在 `package` 之前补 Apache 2.0 全文头（模板见 `f_redis/src/cluster/cluster_client_command.cj:1-15`）；在 CI 增加前 15 行含 `Licensed to the Apache Software Foundation` 的检查。

### [一般][存量] f_redis.cj 缺少 Apache 2.0 版权头

- **位置**：`f_redis/src/f_redis.cj:1-3`
- **来源**：存量（`master` 已存在该文件；`git blame` 为提交 `3071bbfdd`）
- **判据**：fountain-baseline §3（Apache 2.0 文件头）
- **证据**：静态确定 —— 文件前 3 行无许可证头，直接进入模块声明；`master` 快照即已如此
- **描述**：存量入口文件遗漏许可证头，与 `cjpm.toml` 的 `Apache-2.0` 声明不一致
- **建议**：补标准 Apache 2.0 文件头；属存量项，是否纳入本轮修复待用户决定

### [一般] （F4）`Redis.broadcast` 注释称“跨拓扑统一入口”，但对 `SentinelClient` / `ClusterClient` 直接抛错

- **位置**：`f_redis/src/facade/facade.cj:269-282`（判定分支 `:272-281`，抛错 `:281`）；缺失面：`f_redis/src/sentinel/` 与 `f_redis/src/cluster/` 下无任何 `broadcast`/`rawExecute` 方法
- **来源**：本次改动
- **判据**：review-checklist §14.1（承诺了但没实现）/ §13（文档与实现不符）
- **证据**：静态确定 —— `Redis.broadcast` 只识别 `StaticSentinelClient`（递归解包）、`MultiPool`、`MultiMasterSlavePool`，其余一律 `throw RedisErrorException("broadcast requires a multi-node pool client")`；`grep -rln broadcast f_redis/src/cluster f_redis/src/sentinel` 无命中，`DBSIZE`/`FLUSHALL` 也不在 `Command` 接口内。承诺源：`facade.cj:269`“多节点池无键命令广播（跨拓扑统一入口）”，以及 `README.md:19`“全局操作请用 `broadcast`”。
- **描述**：经 `Redis.sentinel(...)`（动态发现、含多 `masterName`）或 `Redis.cluster(...)` 建立的客户端同样是多节点拓扑，调用 `Redis.broadcast` 会得到语义错误的提示（“requires a multi-node pool client”）；而这两类客户端也没有别的广播/逃生入口，导致集群与哨兵拓扑下 `DBSIZE`/`FLUSHALL` 等全局操作完全不可达，与文档承诺相反。
- **建议**：二选一：① 为 `SentinelClient`/`ClusterClient` 补 `broadcast`（按已发现主节点分片去重后下发并汇总 `BroadcastResult`，可复用 `MultiPool.broadcast` 的汇总结构）；② 若明确不支持，把注释与 README 限定为“`MultiPool` / `MultiMasterSlavePool` / 静态多主哨兵”，并在 `:281` 的异常消息里区分“单节点拓扑”与“哨兵/集群拓扑不支持”。

### [一般] 全局 `mutex` 内包含网络 I/O 与连接池关闭等待，且每一条命令都要争用同一把锁

- **位置**：`f_redis/src/cluster/cluster_client.cj:43`、`:102-130`、`:147-158`、`:211-240`、`:285-302`
- **来源**：本次改动（blame：`f9878b8d40` / `ce5852f4e4` / `87eaa34977`）
- **判据**：review-checklist §12.2（锁内 I/O、锁粒度过大）、§6.2（锁内做 I/O / 解析；`perf §8.3`）
- **证据**：静态确定（结构）——
  - `refreshSlotsFrom` 在 `synchronized(mutex)`（`:103`）内对每个种子执行 `Resp(seed)` 建连握手 + `execute("CLUSTER", ["SLOTS"])`（`:111-113`），单个种子阻塞上限为 `connectTimeout`（`resp.cj:58-61` 看门狗 + 读超时），多失败种子串行累加；
  - `applySlotsLocked` 也在同锁内调用 `p.close()`（`:154`），而 `ClientPool.close()` 会 `awaitTermination(timeout: 2s)` 且阻塞池同样等待（`pool/client_pool.cj:273-283`），消失 k 个节点最多持锁 2s×k 级别；
  - `poolForNode` 每次命令都在 `synchronized(mutex)` 内查 `pools`（`:212-239`），未命中时还要在锁内 `ClientPool.regular(initSize=5)` / `MasterSlavePool(...)` 构造（`:226-238`）；构造会按 `initSize` 建连（参考 `master_slave_pool.cj:129-135` 对“0 预热才不发起建连”的注释），把 TCP 建连 + HELLO 握手纳入临界区；
  - `maybeRefreshSlots()` 被 `doExecuteSlot` 每条命令调用（`cluster_client_command.cj:38`），即使未到期也要 `synchronized(mutex)` 读 `lastRefreshAt`（`:288-293`）。
  结果：一次周期刷新 / MOVED / CLUSTERDOWN / 连接失败触发的刷新（最长数秒）期间，所有槽上命中既有池的命令都被 `poolForNode` 的同一把 `mutex` 阻塞，全部节点流量停摆；稳态下每命令两次全局锁获取。延迟数值尚无测量数据，列入「待验证假设」
- **建议**：把 `CLUSTER SLOTS` 拉取移到锁外（或复制种子后锁外执行），锁内只做代次校验与 `applySlotsLocked` 的元数据交换；`p.close()` 移出锁（锁内从 `pools` 摘除并收集到局部列表，出锁后关闭）；`pools` 改并发容器或读路径用不可变快照/线程封闭，避免每条命令加锁；`maybeRefreshSlots` 把 `lastRefreshAt` 改为原子变量做无锁快路径，到期再进锁；`poolForNode` 建池采用懒连接（`initSize: 0`）或锁外建池 + 双检发布

### [一般] MOVED 处理未按规格更新受影响槽，而是每次全量 `refreshSlots()`，`SlotTable.withRange` 未接入生产路径

- **位置**：`f_redis/src/cluster/cluster_client_command.cj:53-67`（尤其 `62-64`）；相关 `f_redis/src/cluster/cluster_client.cj:102-131`、`f_redis/src/cluster/slot_table.cj:125-147`
- **来源**：本次改动（blame：`cluster_client_command.cj:62-64` 属 `87eaa34977` 提交链）
- **判据**：review-checklist §11（契约/规格与实现不符）、§13 参照；性能面见 §6.2
- **证据**：静态确定 —— 集群规格 `doc/spec/f-redis-client/specs/f-redis/cluster-routing/spec.md:56-59` 写“收到 `MOVED` 重定向 THEN 更新受影响槽位归属后重发命令”；实现收到 MOVED 只做 `refreshSlots(); current = newSlot`（`cluster_client_command.cj:62-64`），并未用 MOVED 报文自带的 `(slot, host:port)` 更新该槽。`SlotTable.withRange(start, end, node)` 正是为此实现（`slot_table.cj:125-147`），但全仓仅被 `SlotTable_test.cj:45` 调用，生产代码零引用。后果：①每次 MOVED 都触发一次全量 `CLUSTER SLOTS` 网络请求（持全局 `mutex`，见上一条），槽迁移/重分片批量 MOVED 时放大成刷新风暴；②刷新依赖种子节点，若种子暂时不可达或返回旧拓扑，`refreshSlots()` 抛错覆盖原 MOVED，或 `slotTable` 仍指向旧节点导致继续命中旧路由；而 MOVED 已给出确定的目标节点，本可直接 `slotTable.store(slotTable.load().withRange(newSlot, newSlot, node))` 后重试（并在后台按周期/CLUSTERDOWN 校准）
- **建议**：MOVED 分支用 `slotTable.load().withRange(newSlot, newSlot, node)` 原子替换槽表（或按规格更新受影响槽），直接按 `newSlot` 重试；全量 `refreshSlots()` 留给周期 / CLUSTERDOWN / 连接失败时机；保留 `maxRedirects` 上限并补“种子不可达时 MOVED 仍能单槽转发成功”的用例

### [一般] 公开参数 `kickUnavailable` 写入字段后再无任何读取，集群模式下静默失效

- **位置**：`f_redis/src/cluster/cluster_client.cj:60`、`:64`、`:70`（构造参数与赋值）；调用方 `f_redis/src/facade/facade.cj:292,310`
- **来源**：本次改动（blame：`:58-60`、`:70` 为 `ff039dca10` / `f9878b8d40`）
- **判据**：review-checklist §1（死字段 / 读了不用）、§14.1（接线缺失：配置项被传入却从未使用；开关打开后无对应分支）
- **证据**：静态确定 —— `private let kickUnavailable: Bool` 在 `init` 中赋值 `this.kickUnavailable = kickUnavailable`（`:70`），全文件（及全仓 `grep kickUnavailable`）除声明/赋值外零读取；对比 `MultiPool` / `MultiMasterSlavePool` 在不可用节点摘除路径真实读取，`facade.cj` 的 `Redis.cluster(...)` 把 `kickUnavailable` 原样透传给 `ClusterClient`（`:292,310`），但 `ClusterClient` 既未实现摘除逻辑，也未像单主路径那样调用 `notifyKickIgnoredOnce()` 提示被忽略（`facade.cj:82-84,99-101`）。调用方按门面参数语义以为“不可用节点会被摘除”，实际行为是刷新后按槽表重建，参数无效果且无提示
- **建议**：二选一并补用例/提示：①在 `ClusterClient` 实现与 `MultiPool` 一致的不可用节点摘除（或将其接入槽表刷新）；②若集群模式设计上不支持，删除 `ClusterClient` 该参数并让 `facade` 在 cluster 入口调用 `notifyKickIgnoredOnce()` 或抛出参数校验错误，同时在 README 说明

### [一般] 22 个分类接口与 `Command` 声明全部剥离了可选参数默认值，主契约 `Command` 无法省略任何可选参数

- **位置**：`f_redis/src/command/stringcommand.cj:45`（`set` 12 个命名参数全无默认值）等 22 个 `*command.cj` 全部方法，及 `f_redis/src/command/command.cj:24`；生成器根因 `f_redis/scripts/gen_commands.py:1003,1012,1036`；对照文档 `f_redis/docs/02-命令接口规范.md:141`、`f_redis/docs/03-命令覆盖清单/string.md:105`、实现 `f_redis/src/client/single_client.cj:4317`、README `f_redis/README.md:53,58`
- **来源**：本次改动（分支新增文件；`git blame` 9723b9d6ae 生成、7d3902ff6 修订）
- **判据**：review-checklist §10 正确性 / §11 契约与实现不符 / §13 文档与源码不一致
- **证据**：静态确定 —— 22 个接口文件 614 个方法中带 `=` 默认值的 0 个，1325 个可选命名参数（如 `nx!: Bool`、`exSeconds!: ?Int64`）全部无默认值；`gen_commands.py:1003-1046` 明确 `strip_defaults`/`SUPPRESS_DEFAULTS` 剥离接口默认值。实现类（`single_client.cj:4317` 等）均带 `= false/None/[]`；docs/02:141 要求「可选参数用命名参数 + 默认值」且 docs/03 全部骨架带默认值。`Redis.*` 门面返回类型为 `Command`（`f_redis/src/facade/facade.cj:76-81`），因此按 README:53 示例 `single.set("k", "v")` 调用时静态类型接口要求 12 个参数，无法编译；README:58 被迫补注「需显式给出所有参数或改用具体池类型」。
- **描述**：`Command` 是使用者经 `Redis.*` 拿到的唯一统一类型，但接口声明丢掉了所有可选参数默认值，导致每条命令调用都要手写全部选项标志/可选值；文档骨架、实现默认值与对外契约三方不一致，README 示例自身与第 58 行说明矛盾。是否允许接口抽象函数声明默认值需编译核验（本机未跑构建，记为待确认分支）：若语言支持则属生成器缺陷；若不支持则 docs/02 §4.2 的规则与整个门面设计目标不可达，需改文档与调用侧方案。
- **建议**：先确认仓颉接口抽象函数是否支持默认参数。支持则在 `gen_commands.py` 的接口生成路径保留默认值（与实现、docs/03 骨架对齐），并加签名基线校验；不支持则同步修正 docs/02 §4.2、docs/03 全部接口骨架和 README:53 示例，明确 `Command` 无默认值并给门面提供可用的默认参数调用方式（如返回带默认值的具体类型/静态 helper），消除文档自相矛盾。

### [一般] `aggregate.cj` 整条跨节点聚合链路未接入任何生产命令（仅测试可达），且与设计 / 注释互相矛盾

- **位置**：`f_redis/src/ring/aggregate.cj:30-112`（`MergeMode` / `KeyPartition` / `partitionByNode` / `mergeReplies`）；调用侧 `f_redis/src/pool/multi_pool.cj:249-286`（`executeMultiKey`）；对照 `src/pool/multi_pool_command.cj:776-780,823-827,1535-1539`、`src/pool/multi_master_slave_pool_command.cj:916-920,970-974,1897-1901`
- **来源**：本次改动（提交 `4246b9c7b` 新增 aggregate.cj，`bbd6b95f4` 新增 `executeMultiKey`；后续未接入命令层）
- **判据**：review-checklist §14.1（接线缺失 / 半成品）、§1（非 public 符号仅测试引用）、§13（设计文档与实现漂移）
- **证据**：静态确定 —— 全仓搜索 `executeMultiKey` 只命中定义 `multi_pool.cj:249` 与测试 `src/pool/MultiKeyExec_test.cj:68,104`；`partitionByNode` / `mergeReplies` / `MergeMode` / `KeyPartition` 的非测试引用只有 `multi_pool.cj` 的导入与 `executeMultiKey` 内部；`MultiPoolCommand` / `MultiMasterSlavePoolCommand` 的 `del` / `exists` / `mget` 全部是 `requireSameNode(...)` + `doExecuteOn(...)`（拒绝跨节点），**没有任何生产命令调用聚合路径**；`MergeMode.AllTrue` 只在 `Aggregate_test.cj:98,107` 被使用。同时三份口径冲突：`aggregate.cj:24-28` 宣称“MGET/MSET/DEL/UNLINK/EXISTS/TOUCH 可安全拆分、并发下发、按语义合并”，`keys.cj:26-27` 宣称“f_redis 不会替用户做跨节点聚合”，`docs/04-连接池设计.md:397-405` 与 `README.md:88` 写“拒绝、不自动拆分”，而 `doc/spec/f-redis-client/design.md:263-270`（§13.8 T4.6）又要求“能拆就聚合，走 partitionByNode/mergeReplies”。使用者/维护者按 design §13.8 会以为 `MGET` 跨节点会自动聚合，实际得到 `CrossSlotException`
- **建议**：先定口径：① 若要按 design §13.8 提供聚合，把 `del`/`unlink`/`touch`/`exists`/`mget`（以及 `mset` 等）接到 `executeMultiKey` 并修第 3 条语义缺陷，同时修正 README/docs/04 与 `keys.cj:26-27` 注释；② 若确认“不自动拆分”，删除 `aggregate.cj`、`MultiKeyExec_test.cj` 的聚合用例与 `executeMultiKey`（并同步 design §13.8 / tasks T4.6b），避免留一套只有测试在跑的“假能力”

### [一般] `mergeReplies(AllTrue)` 把结果折叠为 0/1，与多键 `EXISTS` 的“返回命中键数”语义不符；空输入还返回 1

- **位置**：`f_redis/src/ring/aggregate.cj:104-110`（`AllTrue` 分支）、`f_redis/src/ring/aggregate.cj:49-68`（`partitionByNode` 不拒绝空 keys）；固化该契约的测试 `f_redis/src/ring/Aggregate_test.cj:93-112`
- **来源**：本次改动（`4246b9c7b` 新增）
- **判据**：review-checklist §11（语义与契约不符 / 边界）、§10 正确性
- **证据**：静态确定 —— Redis `EXISTS key [key ...]` 返回“存在键的个数 0..N”，不是布尔值。`AllTrue` 的实现是“任一节点 `asInt(r) == 0` 返回 0，否则返回 1”：
  - 单节点上 3 个键全存在 → 节点回 `ReplyInteger(3)`，合并返回 `1`（应为 3）；
  - 跨两节点分别回 `[2, 1]` → 返回 `1`（应为 3）；
  - `parts.groups` 为空（`keys = []`）时循环不进、返回 `ReplyInteger(1)`（空真）；而 `partitionByNode` 对空 keys 也不抛错，意味着聚合路径会把 `EXISTS()`/`MGET()` 空键当成合法请求并返回 1 / 空数组，与 `sameNodeOrThrow` 的 `"multi-key command requires at least one key"`（`keys.cj:32-34`）不一致。`design.md:270` 明确把 `AllTrue` 绑定到 `EXISTS` 等多键布尔语义，一旦按 T4.6 接线即为错误结果。当前仅测试可达，故定为“一般”；接线后属数据错误
- **建议**：`EXISTS` 改用 `Sum` 语义（每节点返回该节点命中数，求和即总数），删除 `AllTrue` 或明确其只用于“每键返回 1/0 的布尔命令”；`partitionByNode` / `mergeReplies` 入口补空 keys 校验（或在 `sameNodeOrThrow` 同层统一校验）；同步修改 `Aggregate_test.cj` 中把返回 1/0 当正确的断言

### [一般] 转换器多处用 `?? ""` 把 null 静默降级为空串，违背文件头“转换失败一律抛异常”的契约

- **位置**：`f_redis/src/convert/convert.cj:128-129`（`asStringMap` 的 key/value）、`:154`（`asScoredPairs` 成员名）、`:377`（`asStringIntPairs`）、`:390`（`asIntFloatPairs`）、`:404`（`asOptStringString`）、`:416`（`asOptStringFloat`）、`:432`（`asCursorPairs`）、`:447`（`asOptKeyList`）、`:459`（`asOptKeyScored`）
- **来源**：本次改动（`3d7fb6b066`）
- **判据**：review-checklist §11（错误处理静默 / 契约与实现不符）、§10
- **证据**：静态确定 —— 文件头 `convert.cj:29-30` 写明“转换失败一律抛 `RedisErrorException`——……静默给默认值会把问题推到业务侧”，但上述位置对结构内应为字符串的位置统一写成 `asString(x) ?? ""`：若回复因解码/归一异常出现 `ReplyNull`，`asStringMap` 会插入 `""` 作为 key（多条 null 键还会互相覆盖，丢弃数据）；`asScoredPairs` / `asCursorPairs` / `asOptStringString` 等会把缺失成员/字段静默变成空串返回给业务，无法与真实空串区分。`asStringList` 的跳过 null（`:109-111`）有注释声明，属另一约定，不在此列
- **建议**：把 `?? ""` 改为“null 即抛 `RedisErrorException("expected string, got null")`”，仅保留确需空串语义的 `asStringOrEmpty`（`:51-53`）；`asStringMap` 对 null key 至少抛错而不是插入 `""`

### [一般] `HashRing.removeSorted` 不校验目标相等，目标哈希缺失时会误删相邻虚拟节点

- **位置**：`f_redis/src/ring/ring.cj:156-161`（`removeSorted`），调用点 `ring.cj:64-74`（`removeNode`）
- **来源**：本次改动（提交 `822a774f1` / `0f238f488` 的 HashRing 实现）
- **判据**：review-checklist §11（边界校验缺失）、§1 死代码/健壮性
- **证据**：静态确定 —— `removeSorted(h)` 取 `lowerBound(h)`（第一个 `>= h` 的下标），只判断 `idx < vkeys.size` 就 `vkeys.remove(at: idx)`，**未确认 `vkeys[idx]` 真的等于 `h`**。设计文档 `design.md:178` 说明了“`UInt128 ==` 运算符不可靠”所以不能直接 `==` 判重，但 `removeNode` 的循环（`ring.cj:68-71`）同时执行 `removeSorted(h)` 与 `owner.remove(h)`：一旦某个 `h` 不在 `vkeys`（例如同一节点两次 `removeNode` 之间的状态漂移、`nodes` 表与 `vkeys` 因异常插入/哈希重复不一致），`lowerBound` 会指向**下一个更大哈希的虚拟节点**并把它删掉，同时 `owner.remove(h)` 删掉另一个 key 的属主映射——结果是某个仍存活节点的虚拟节点凭空消失且 `owner`/`vkeys` 出现悬挂条目，后续 `route` 可能返回 `None` 或把键路由错节点。当前正常 API 序列下环不变量成立，触发需状态漂移，故定“一般”
- **建议**：`removeSorted` 内先做一次校验：`if (idx < vkeys.size && vkeys[idx].compare(h) == EQ)` 才删除（用 `Comparable.compare` 判 EQ，避开不可靠的 `==` 运算符）；或在 `removeNode` 里改为按 `nodes`/`vkeys` 下标一致的方式重建。同时把 `owner.remove(h)` 移到删除成功之后

### [一般] `value/convert.cj` 的多处解析静默回退空串 / 丢尾，与文件头“转换失败一律抛 `RedisErrorException`”契约相反

- **位置**：`f_redis/src/value/convert.cj:29-30`（契约声明）对照 `convert.cj:30,38`（`parseStreamEntry` 的 `asString(...) ?? ""`）、`:104,106`（`parseClusterNode`）、`:178`（`asSearchResult` 的 id）、`:257`（`asSlowlogEntries`：`commands` 非数组时静默给空列表）、`:272-274,286-289,298-300`（`asFlatMapList` / `asFlatMap` / `asStringIntMap` 的 `while (i + 1 < flat.size)` 对奇数长度静默丢最后一个元素）、`:367-383`（`asStreamInfo`）、`:413-427`（`asOptAclUser`）
- **来源**：本次改动（文件新增：`9cab638b1` 起，`960e6bfb5` / `4b37ea062` / `6d105f74b` 等迭代）
- **判据**：review-checklist §11（语义与注释/契约不符）、§10（错误处理）；对照同文件 `parseStreamEntry:32-34`、`asSearchResult:184-186` 已对奇数长度抛错，属同类输入两种口径
- **证据**：静态确定 —— 上面各处对类型不符的元素用 `?? ""` 吞成空串；其中 `asString` 本身对 `ReplyInteger` 等是抛错的，但 null 元素会被吞成 `""`；`asFlatMap` 等对 `[k1,v1,k2]` 这类畸形回复静默产出 `{k1:v1}`，`asSlowlogEntries` 对损坏的 commands 位置静默给空命令表。而文件头明确“拿到意料之外的形状说明协议解码或归一有 bug，静默给默认值会把问题推到业务侧”。
- **建议**：区分“合法可为 null 的字段”（用显式 `match` / `asOptString`，保持 `Option`）与“必须为字符串的字段”（取到 null 或非字符串应抛 `RedisErrorException`）；扁平键值对统一走一个校验偶数长度的 helper（奇数即抛），不要在各函数各写一份不同的丢弃策略。

### [一般] `XREAD`/`XREADGROUP` 超时 nil 被折叠成空列表，与设计决策 4“无结果用 `Option`，不用空列表冒充没有”冲突

- **位置**：`f_redis/src/value/convert.cj:322-335`（`asStreamReads` 对 `reply.isNull()` 返回空 `ArrayList`）；调用侧 `f_redis/src/client/single_client.cj:5862,5874,5877,5894`、接口 `f_redis/src/command/streamcommand.cj:50-51` 返回 `ArrayList<StreamRead>`；承诺源 `f_redis/doc/spec/f-redis-client/design.md:285`（13.10 决策 4）
- **来源**：本次改动（`58a6e11cf` XREAD/XREADGROUP/XINFO STREAM 定型）
- **判据**：review-checklist §13（设计规格与实现漂移）、§11（空值 / 契约不符）、§3（`case None =>` 类兜底吞语义）
- **证据**：静态确定 —— `convert.cj:329-331` 把 `reply.isNull()` 当空列表返回，`:333-335` 把空数组也当空列表；`design.md:285` 明确“无结果、键不存在均返回 `None`，不用空列表冒充没有”。`XREAD BLOCK` 超时（正常结果）与“流存在但无新条目”因此都无法与“正常空结果”区分，调用方必须另设超时标志或靠耗时猜测。
- **建议**：将 `asStreamReads` 返回类型与 `xread`/`xreadgroup` 公开签名改为 `?ArrayList<StreamRead>`（或 `Option<...>`）：`reply.isNull()` → `None`，非空数组 → `Some(list)`；同步更新 5 处实现签名与文档。

### [一般] `ClientPool.blockingPool()` 与 `close()` 未共用同步：关闭窗口内可创建出永不关闭的阻塞池（线程 + 连接泄漏）

- **位置**：`f_redis/src/pool/client_pool.cj:97-124`（`blockingPool` 锁内仅检查 `blocking.isNone()`，不检查 `pool.isClosed()`；`blocking` 为普通 `var`）、`:127-139`（`borrowBlocking` 在锁外检查 `pool.isClosed()` 后调用 `blockingPool()`）、`:141-147`（`releaseBlocking`）、`:273-284`（`close` 不取 `blockingMutex`，只读 `blockingReady.load()` 后 `match (blocking)`，普通字段跨线程读）
- **来源**：本次改动（`git blame`：`286c217569` 等；分支新增）
- **判据**：review-checklist §12.1（检查-然后-写入、惰性初始化发布、可见性）、§11（资源不对称）
- **证据**：静态确定 —— 线程 T1 `borrowBlocking` 在 `:131` 通过 `!pool.isClosed()`；T2 `close()` 执行 `pool.close()`（主池已关）并在 `:276` 读 `blockingReady` 仍为 `false`（或 `blocking` 尚 `None`），跳过阻塞池直接返回；T1 随后进入 `blockingPool()` 在 `:101` 加锁创建 `Pool<SingleClient>`，该池维护线程与后续建出的连接一直存活，`ClientPool.close()` 已幂等返回不会再次关闭它；之后 `pool.isClosed()` 为真只拦住新 `borrowBlocking`，旧阻塞池/连接保留。即便不并发，`close` 对非原子字段 `blocking` 的读取也无内存可见性保证（DCLP 发布仅靠 `blockingReady` 原子标志，字段本身非原子）。
- **建议**：在 `blockingMutex` 内用 `pool.isClosed()` 或独立 `closed` 标志二次检查，`close()` 先在同一把锁内标记关闭并取出 `blocking`，再在锁外关闭；`blocking` 改用 `AtomicReference<?Pool<SingleClient>>`（或所有读写都在锁内）；补 `close()` 与 `borrowBlocking()` 并发压力用例（关闭后断言不新建连接/线程）。

### [一般] 三个池类型的 `closed` 均为普通 `var` 跨线程读写，且 `close()` 自身无锁/检查-然后-置位

- **位置**：`f_redis/src/pool/master_slave_pool.cj:66`（声明）、`:203,354,384,411`（无锁读），`:419`（锁内置位）；`f_redis/src/pool/multi_pool.cj:74,204,213,231,250,313,440,447`（`close` 只有 `if (closed) return; closed = true`，无锁）；`f_redis/src/pool/multi_master_slave_pool.cj:42,113,213,264,269`（同样无锁 `close`，且 `:272-275` 遍历后 `masters.clear()`）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §12.1（共享可变状态无保护、可见性、迭代与修改并发）、§11（资源释放与并发）
- **证据**：静态确定 —— `closed` 是普通 `Bool`（非 `AtomicBool`），`MasterSlavePool.close` 只在 `mutex` 内写入，但 `doExecuteRead`、`borrow`、`borrowBlocking`、`isClosed` 等全部在锁外读取，数据竞争且无可见性保证；`MultiPool.close`/`MultiMasterSlavePool.close` 连写入都不在 `mutex` 内，两个线程可同时进入 `close` 并并发遍历/清空 `HashMap`（与 `markUnavailable` 并发同样破坏迭代）。另外 `doExecuteRead` 在 `:203` 检查 `closed` 后，`:221` 的 `replicaPoolFor(rk)` 可能因关闭抛 `PoolExhaustedException`，该调用在 `try` 之外，直接中断读分流而非走下一从/回主。
- **建议**：三处统一用 `AtomicBool`（`compareAndSwap(false, true)` 保证幂等 `close`）；`close` 持锁取快照后关池，不在锁外无保护遍历可变 `HashMap`；`doExecuteRead` 中 `replicaPoolFor` 的关闭异常按“跳过/回主”处理或把循环体整体纳入 `try`。

### [一般] 持 `mutex` 调用 `ClientPool.close()`（内部 `awaitTermination` 最长 2s/池）会阻塞该池所有路由与可用性切换

- **位置**：`f_redis/src/pool/multi_pool.cj:151-180`（`markUnavailable` 在 `synchronized(mutex)` 内 `p.close()`（`:160,166`），恢复路径 `:176` 也在锁内建池；`:174` 先 `downNodes.remove(peer)` 再建池）、`f_redis/src/pool/multi_master_slave_pool.cj:120-149`（`:129,135` 锁内 `p.close()`；`:143-145` 先移出 `downShards` 再 `masters[peer] = buildShardPool(...)`）、`f_redis/src/pool/client_pool.cj:273-284`（`pool.close(); pool.awaitTermination(timeout: 2 * Duration.second)` 主池与阻塞池各一次）、`f_redis/src/pool/master_slave_pool.cj:414-425`（`close` 逐个 `ClientPool.close`，每个可等 2s）、`:152-167`（`replicaPoolFor` 锁内构造 `ClientPool`）、`:337`（`switchActive` 锁内 `buildPool`）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §12.2 / §6.2（临界区内阻塞等待 / 大粒度锁）
- **证据**：静态确定 —— `ClientPool.close()` 同步调用 `Pool.awaitTermination(2s)`（`f_pool/src/KeyPool.cj:633-658` 等待后台创建/巡检线程退出；创建线程可能正卡在 `Resp` 构造的 TCP 建连/握手，默认 `connectTimeout=3s`），`MasterSlavePool.close()` 对主池 + 每个从池串行等待；`MultiMasterSlavePool.markUnavailable` 又可能在锁内关闭含多个 `ClientPool` 的 `MasterSlavePool`。临界区内因此可能等待数秒，期间所有 `peerOf`/`borrow`/`markUnavailable`/键遍历路由都被串行阻塞；另外 `markUnavailable(false)` 先改 `downNodes` 再 `buildNodePool`，若构造抛异常会留下“不在 down、无池、不在环”且再次调用 `markUnavailable(false)` 因 `!downNodes.contains` 直接返回的不可恢复状态（`multi_pool.cj:174-179`、`multi_master_slave_pool.cj:143-148` 同构）。
- **建议**：锁内只做状态切换并快照出待关闭池，锁外执行 `close()`；恢复路径先建好新池再更新 `downNodes`/`masters`/`ring`（失败保持原不可用状态）；`close` 的等待收敛到真正关闭阶段。

### [一般] `MultiPool` 归还路径未处理“节点已被摘除”，`executeMultiKey` 归还循环缺 `finally`，异常会泄漏连接并掩盖原始错误

- **位置**：`f_redis/src/pool/multi_pool.cj:220-226`（`release`/`releaseBlocking` 直接 `pools[peer].xxx`，无 `get` 判空）、`:236-241`（`releaseBlockingAfterFailure` 已判 `None => client.close()`，口径不一致）、`:273-279`（`executeMultiKey` 的 `held` 释放循环直接 `pools[node]...`，无逐客户端 `try/finally`）、`:229-234`（`borrowBlockingOf` 直接 `pools[peer]`）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §11（异常路径资源不对称）、§10（错误处理）、§12.1（并发释放路径）
- **证据**：静态确定 —— `kickUnavailable=true` 时 `markUnavailable` 会 `pools.remove(peer)`；此刻已借出在途的客户端归还时 `pools[peer]` 抛键不存在异常，既不归池也不关闭（socket 泄漏），且 `releaseBlockingAfterFailure` 明明写了对 `None` 关闭客户端的路径，普通 `release`/`releaseBlocking` 未对齐。`executeMultiKey` 中一旦某节点失败，`:273-279` 对所有 `held` 逐个 `pools[node].releaseClientAfterFailure(client)`；若第一个节点的 `pools[node]` 已 missing 或释放抛错，后续 `held` 中的连接全部泄漏，且该异常替换掉 `:281` 原本要重抛的 `failure`。`broadcast` 串行路径 `:322-337` 还有 `succeeded.add(node)` 在 `releaseClient` 之前：若 release 抛错进入 `catch`，同一节点同时进 `succeeded` 与 `failed`，并再次 `releaseClientAfterFailure` 造成重复归还/剩余节点不再尝试。
- **建议**：所有借出路径让客户端与所属 `ClientPool` 引用绑定（`(peer, pool, client)`），归还只操作捕获的 `pool`；`release`/`releaseBlocking` 对 `pools.get(peer)` 判空并 `client.close()`；`executeMultiKey` 释放循环逐个 `try { ... } catch { client.close() } finally`，保留首个 `failure`；`broadcast` 把 `succeeded.add` 放到 `releaseClient` 成功之后，`catch` 中只做一次失败归还。

### [一般] `MultiMasterSlavePool.broadcast` 在 `try` 外取分片池，分片被摘除时异常逃逸并中止其余分片（违反“单节点失败不影响其他分片”）

- **位置**：`f_redis/src/pool/multi_master_slave_pool.cj:218-234`（`:219 let pool = masters[peer]` 在 `:221 try` 之外；`:230-233` catch 内再次 `pool.releaseAfterFailure`）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §11（异常路径 / 契约与注释不符）、§12.1（并发迭代）
- **证据**：静态确定 —— 注释 `:210` 承诺“失败清单/allowPartial 语义同 MultiPool”、“单节点失败不影响其他分片”，循环内先 `sortedMasters()` 得到快照，随后逐个 `masters[peer]` 无锁查表；若期间 `markUnavailable(kick=true)` 摘掉该分片，`:219` 直接抛键不存在异常，异常不被 catch，`for` 循环中止，后续分片完全未尝试且 `BroadcastException` 契约被绕过；此外 `pool` 在归还前若该分片再次被切换/替换，`pool.release` 仍操作旧捕获引用（该部分是优点），但 `masters` 的并发修改本身属前述严重项。
- **建议**：在 `try` 内解析 `masters.get(peer)`，`None` 记为 `failed.add((peer, ...))` 后继续；广播在锁内取不可变快照（`peer → MasterSlavePool` 列表），之后完全基于快照执行。

### [一般] `MasterSlavePool.switchActive` 不清理/关闭目标节点原有的从池：切主后同一节点同时存在从池与主池两套连接

- **位置**：`f_redis/src/pool/master_slave_pool.cj:139,147`（`replicaPools` 懒建并保留）、`:151-167`（`replicaPoolFor` 按配置建 `ClientPool.regular(initSize/minSize)`）、`:217-220`（读分流跳过当前 active）、`:318-343`（`switchActive` 只 `buildPool(cfg)` 建新 active 池并替换 `pool`，不处理 `replicaPools[key]`）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §11（资源释放不对称 / 资源泄漏）、§10（设计合理性）
- **证据**：静态确定 —— 若目标从节点此前承载过读分流，`replicaPools[key]` 已创建并维持 `minSize`（默认 5）连接；`switchActive` 将其中选为 active 后再 `buildPool(cfg)` 建一条独立 `ClientPool`（同样 `initSize/minSize=5`），旧从池仍在 `replicaPools` 中常驻且因 `if (rk == activeNode()) continue` 永远不再被读路径使用（也不关闭），直到 `close()` 或该节点以后重新变为从节点。结果是切主后对同一节点双份连接/维护线程（默认多 5 条连接 + 池线程），切换频繁或从节点多时累积。
- **建议**：`switchActive` 在锁内也取出 `replicaPools.remove(key)`，与旧 active 池一起在锁外关闭；或复用该池作为新 active 池（校验配置/参数一致），保证每个节点至多一份池。

### [一般] `KeyIterator` 的 `seen` 去重集合随遍历键数无界增长，全库遍历大 keyspace 时有 OOM 风险

- **位置**：`f_redis/src/pool/key_iterator.cj:36`（`private let seen = HashSet<String>()`）、`:112-117`（`dedup=true` 时对每个新键 `seen.add(k)`，从不清理/限容）、`:63-65,74-75`（`byScan`/`byKeys` 默认 `dedup: Bool = true`）
- **来源**：本次改动（`git blame`：`4a17abd753` 首次引入去重分支；文件新增）
- **判据**：review-checklist §5（无界容器 / 缺少拒绝路径）、§7（生命周期与内存）
- **证据**：静态确定（量级为估算）—— 每次遍历都会把所有产出过的键字符串长期保留到迭代器释放：10M 个平均 32B 键（String 对象头+内容约 60–80B + `HashSet` 槽位）约 0.8–1.2GB 常驻峰值；`SCAN` 全库遍历本来就是 `KeyIterator` 的主用途（`MultiPool.keyIteratorByScan` / `MultiMasterSlavePool.keyIteratorByScan`），调用方默认无法关闭除非显式传 `dedup: false`（但该参数文档只提“默认去重”，未提示内存代价）。无容量上限与拒绝路径，keyspace 越大单调上涨；`byKeys` 还会一次性持有单节点全部键（已在文档提示仅小库，可接受）。
- **建议**：至少把 `dedup` 的默认值与内存开销写进文档，并考虑：默认关闭 / 提供 `dedupLimit` 超限退化为仅窗口去重或直接停止去重并回调告警 / 让调用方注入去重集合（如磁盘/布隆过滤器）；补 100 万键规模的内存基线测试（`getUsedHeapSize`/RSS）。

### [一般] 固定字节脚本假服务器与池后台巡检（每 100ms PING）竞态：脚本回复会被空闲连接巡检消费，测试存在时序性假失败/连接抖动

- **位置**：
  - `f_redis/src/pool/MasterSlavePool_test.cj:13-29`（`serve` 对每条 accept 连接一次性写入整段脚本 `:33` 的 `%1...\r\n+PONG\r\n+PONG\r\n$1\r\nv\r\n`）
  - `f_redis/src/pool/MultiKeyExec_test.cj:16-31`（同样固定脚本，`:50` MGET 脚本、`:88` DEL 脚本）
  - `f_redis/src/pool/MultiPool_test.cj:14-30`（`serveCounted` 同样固定脚本，`:33`）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §11（测试/工具与运行时契约不符、边界/时序）、§12.1（测试内并发正确性）；依据 `TestFakeRedis.cj:22-26` 明确记载的同类失败模式
- **证据**：静态确定（失败频率需实测）—— `ClientPool.regular` 固定 `.setChecker({ c: SingleClient => c.isAlive() })`、`.setCheckInterval(100 * Duration.millisecond)`（`f_redis/src/pool/client_pool.cj:71,78`）；`KeyPool` 巡检线程每轮对 idle 项调用 checker（`f_pool/src/KeyPool.cj:432-445`）；`SingleClient.isAlive()` 发 `PING` 并要求 `PONG`（`f_redis/src/client/single_client.cj:53-61`）。脚本里只有两个 `+PONG`：握手阶段 `HELLO` 后 `PING` 消费一个（`f_redis/src/resp/handshake.cj:102-111`），`checkOnBorrowing=true`（默认）借出校验再消费一个。若池创建到命令之间耗时超过 100ms（慢 CI / GC 停顿；`MultiKeyExec_test.cj:53-66,90-103` 建池后还要跑 O(n²) 的 `peerOf` 键搜索，每次进 `MultiPool.mutex`），后台巡检 PING 会吃掉后续脚本字节（命令回复），`isAlive()` 判假 → 销毁连接并重建，消耗 `accepts` 配额（仅 8 个/节点，`MultiKeyExec_test.cj:34-35`、`MasterSlavePool_test.cj:36-37`、`MultiPool_test.cj:36-37`）；多次错位或配额耗尽后命令超时失败。`TestFakeRedis` 的存在正是为消除该问题（`TestFakeRedis.cj:22-26`），但这 3 个文件仍用固定脚本。
- **建议**：把这 3 个文件迁到 `TestFakeRedis(handler)` 按命令名应答（HELLO/PING/GET/SET/MGET/DEL 各返回各自回复），或至少在脚本中按最坏巡检次数冗余 `+PONG` 且提高 `accepts`/`timeout`；不要依赖“建池到命令 <100ms”。

### [一般] TS.ADD/TS.ALTER/TS.CREATE/TS.DECRBY/TS.INCRBY 把重复策略 `BLOCK` 建模成 `?Duration`，无法表达合法的 `BLOCK` 令牌

- **位置**：`src/pool/client_pool_command.cj:2019`（`tsAdd`，`bLOCK!: ?Duration` / `bLOCK2!: ?Duration`）、`:2023`（`tsAlter`）、`:2027`（`tsCreate`）、`:2035`（`tsDecrby`）、`:2051`（`tsIncrby`）
- **来源**：本次改动（blame：`:2019` 等为 `d7631c04e7`）
- **判据**：review-checklist §11（契约与实现不符）、§10 正确性
- **证据**：静态确定 —— 命令语法 `docs/03-命令覆盖清单/timeseries.md:12-14,16,22` 为 `[DUPLICATE_POLICY BLOCK | FIRST | LAST | MIN | MAX | SUM]` / `[ON_DUPLICATE BLOCK | FIRST | ...]`，`BLOCK` 是枚举令牌，不带时长；但 `src/client/single_client.cj:4941,4948` 等在 `bLOCK`/`bLOCK2` 有值时输出 `a.add("BLOCK"); a.add(elem(x))`，强制追加一个数值。传 `bLOCK: Some(...)` 会发出非法的 `DUPLICATE_POLICY BLOCK 0.100`；只传 `dUPLICATEPOLICY: true` 则发出缺值的 `DUPLICATE_POLICY`；合法的 `BLOCK` 策略无法表达（本文件公开签名同样暴露错误契约，根因在接口 / SingleClient 与生成器）
- **建议**：将相关 `bLOCK`/`bLOCK2` 改为 `Bool = false`（与 `fIRST`/`lAST` 一致），SingleClient 构造参数时仅在为 `true` 时添加裸 `"BLOCK"`；重新生成 `TimeSeriesCommand`、`SingleClient` 与各池委派，并补协议拼装单测

### [一般] `doExecuteOn` / `doExecuteBlockingOn` 在归还阶段重复查 `pools[peer]` 且归还置于 `try` 内：节点被摘除时丢失已完成结果、替换原始异常并泄漏客户端

- **位置**：`f_redis/src/pool/multi_pool_command.cj:35-45`（`:36` 借出查表、`:39` `pools[peer].releaseClient`、`:42` catch 内 `pools[peer].releaseClientAfterFailure`）、`:61-71`（`:62 borrowBlockingOf(peer)`、`:65` `releaseBlocking(node, client)`、`:68` `releaseBlockingAfterFailure`）；同源查表位置 `:1390-1399`（`keys()` 内 `pools[__n].keys(pattern)`）
- **来源**：本次改动（分支新增；blame `78768ad222`、`a10d1a890`）
- **判据**：review-checklist §11（异常路径资源不对称、错误传播）、§12.1（共享可变状态无保护、检查-然后-写入）、§10（正确性）
- **证据**：静态确定（触发需并发 `markUnavailable`）—— `pools` 是普通 `HashMap`（`multi_pool.cj:63`），`markUnavailable(peer, unavailable=true)` 在 `kickUnavailable=true` 时会在 `mutex` 内 `p.close()` 后 `pools.remove(peer)`（`multi_pool.cj:156-163`）；本文件辅助函数在 `peerOf`/`requireSameNode` 返回 `peer` 后不再持锁，且不捕获 `ClientPool` 引用而是一次借出/一次成功归还/一次失败归还共三次 `pools[peer]` 查表：
  1. 窗口命中在借出前：`pools[peer]` 抛 HashMap 未命中异常（不是 `PoolExhaustedException`/`RedisException`），调用方按库异常类型捕获不到；
  2. 窗口命中在 `body(client)` 成功之后（对 `BLPOP`/`BLMOVE` 等阻塞命令，阻塞窗口可达数秒至 `timeout`，与 Sentinel 摘节点高度重叠）：`:39`/`:65` 查表抛异常进入 `catch`，**已拿到的返回值被丢弃**（阻塞命令已从 Redis 弹出元素，调用方却收到异常，业务感知为数据丢失），再抛出的也不是原命令结果；
  3. `doExecuteOn` 的 `catch` 里 `:42` 再次 `pools[peer]` 查表同样抛未命中异常：异常逃出 `catch`，`client` 既未归还也未 `close()`（池已关闭，连接不在池项里，只能等连接对象释放），且原始异常被替换；若 `:39` 的 `releaseClient` 本身抛错（如归还清理回调异常），`catch` 又执行一次 `releaseClientAfterFailure`，同一连接两次 `giveBack`；
  4. `doExecuteBlockingOn` 的 `catch` 走 `MultiPool.releaseBlockingAfterFailure`（`multi_pool.cj:236-241`）会 `None => client.close()`，连接能关闭，但仍用查表异常替换了阻塞命令结果（问题 2）。
- **建议**：辅助函数开头一次性解析并捕获池引用：`let pool = match (pools.get(peer)) { case Some(p) => p; case None => throw PoolExhaustedException(...) }`，借出/归还（含失败归还）只操作该局部引用；归还移出 `try`（`var r = ...` 先执行 `body`，`catch` 只做失败归还并重抛原始异常，成功归还失败只记/关连接不丢 `r`）；`keys()` 先对 `sortedNodes()` 逐个 `pools.get(__n)`，`None` 跳过或明确报错。补并发用例：线程 A 连续 `markUnavailable(peer, true)`（`kickUnavailable=true`），线程 B 循环 `blpop`/`get`，断言不出现 HashMap 未命中异常、不丢结果、连接计数守恒。
- **统计说明**：与第 10 部分 S2（拓扑容器读侧无锁）、G4（`MultiPool.release*` 未判空）同根因；本条只列本文件辅助函数与 `keys()` 的具体位置，**合并统计时建议归入同一条**，避免重复计严重数。

### [一般] #12 握手凭据判定不一致：`hasCredentials()` 只看 password，而 HELLO/AUTH 参数构造看 user

- **位置**：`f_redis/src/resp/handshake.cj:53-63`（HELLO 内联 AUTH 按 `config.user` 分支）、`:69-79`（AUTH 参数同样按 user）、`:131-133`（`hasCredentials()` 只判 `config.password != None`）
- **来源**：本次改动
- **判据**：review-checklist §11（边界 / 空值 / 逻辑不一致）
- **证据**：静态确定 —— `EndpointConfig` 的 `user` 与 `password` 独立可选且无校验（`config/endpoint.cj:35-45`）。配置 `user: Some("u"), password: None` 时：RESP3 路径发送 `HELLO 3 AUTH u`（缺 password 参数，Redis 报 wrong number of arguments）；RESP2 回落路径因 `hasCredentials()` 为 false 直接跳过 AUTH，行为自相矛盾
- **建议**：在 `EndpointConfig` 校验“user 必须配 password”，或明确支持 nopass 用户并在两处统一判定（`user != None || password != None`）且始终发送合法参数

### [一般] #13 MultiSubscription 构造部分失败泄漏已创建的 Subscription；`psubscribe` 缺少与 `subscribe` 一致的失败关闭处理

- **位置**：`f_redis/src/resp/multi_subscription.cj:35-37`（循环 `subs.add(Subscription(n))` 无 try/回滚）、`:46-56`（subscribe 捕获异常并 `close()`）、`:58-62`（psubscribe 无 try/catch，失败直接向上抛且不关闭其它节点）
- **来源**：本次改动
- **判据**：review-checklist §11（资源释放不对称 / 错误处理不完善）
- **证据**：静态确定 —— `Subscription(n)` 构造成功即启动后台 `readLoop` 线程并持有 socket；若第 2 个节点构造抛错，第 1 个 Subscription 只在局部 `subs` 中，构造函数异常退出后无人 `close()`，其线程与连接泄漏（闭包持有 `this` 不会被 GC）。`psubscribe` 与 `subscribe` 语义注释都称“任一节点失败整体关闭”，实现却只对 subscribe 做
- **建议**：构造函数 try/catch，失败时遍历已建 `subs` 调用 `close()` 后再重抛；把 subscribe/psubscribe 的节点遍历+异常关闭抽成公共 helper

### [一般] #14 `isClosed()` 无锁读取共享可变字段 `closed`（Subscription / MultiSubscription）

- **位置**：`f_redis/src/resp/subscription.cj:148-150`（读）vs `:170,198-199`（mutex 内写）；`f_redis/src/resp/multi_subscription.cj:90-92`（读）vs `:99`（mutex 内写）
- **来源**：本次改动
- **判据**：review-checklist §12.1（可见性：普通字段当跨线程信号）
- **证据**：静态确定 —— 写端在 `synchronized(mutex)` 内修改 `closed`，读端 `isClosed()` 完全不加锁/不用原子；跨线程不保证可见性（调用方可能在另一线程 close 后长期读到 false）
- **建议**：`closed` 改为 `AtomicBool`，或 `isClosed()` 在 mutex 内读取（注意不要在持锁时回调外部代码）

### [一般] #15 Resp 建连 `socket.connect()` 在 try 之外且未使用超时参数：失败抛原生异常、socket 延迟关闭并泄漏对象

- **位置**：`f_redis/src/resp/resp.cj:43-54`（`socket.connect()` 在 `:53`，try 从 `:55` 才开始；看门狗在 `:46-52`）
- **来源**：本次改动
- **判据**：review-checklist §11（错误处理 / 资源释放不对称）、§13（docs/08:130 要求连接超时抛 `ConnectionException`）
- **证据**：静态确定 —— 连接被拒/超时时 `connect()` 抛 `std.net.SocketException`/`SocketTimeoutException`，不是 `ConnectionException`；异常绕过 catch，socket 不立即关闭，`closed` 仍 false，只有看门狗睡满 `connectTimeout`（默认 3s）后才关 socket，期间闭包持有未构造完成的 `this` 与句柄。另外跨线程 `close()` 能否可靠打断阻塞 `connect` 系统调用并无保证，而 std 已有 `connect(timeout!: ?Duration)`
- **建议**：`try { socket.connect(timeout: config.connectTimeout) } catch (e) { socket.close(); closed.store(true); throw ConnectionException(...) }`，删除建连看门狗

### [一般] #16 pipeline 遇错即止后不关闭连接也不排空剩余回复，且与设计文档语义冲突

- **位置**：`f_redis/src/resp/resp.cj:150-155`（注释称遇错即止与 design §15.4 一致）、`:200-217`（`:213-215` 循环内 `ensureNotError` 遇错抛出，剩余回复留在 socket；`:211` 写无异常包装）；docs/08-RESP层设计.md:124（明确“不中断，把错误作为该项返回”）、:38（签名带 `timeout!`）
- **来源**：本次改动
- **判据**：review-checklist §11（错误处理 / 连接错位）、§13（文档与实现不一致）
- **证据**：静态确定 —— 一条 `-ERR` 回复抛 `RedisErrorException` 后，后续命令的回复仍留在连接缓冲区/内核缓冲区，`Resp` 未关闭也未标记不可用；调用方若复用同一连接，下一条命令会读到上一条的残留回复。`pipeline` 当前仅被 `Pipeline_test` 调用，属潜在生产缺陷；docs/08 §6 与代码注释/测试期望正好相反
- **建议**：二选一并同步文档/测试：按 docs/08 读完所有回复、把 `ReplyError` 作为结果元素返回；或保留遇错即止但立即 `close()` 置不可用，禁止回池。同时补 `timeout!` 参数或更新 docs/08:38

### [一般] #17 手写十进制解析无溢出检查；bulk/body 读取不校验结尾 CRLF

- **位置**：`f_redis/src/resp/resp2_decoder.cj:108-129`（`parseNumber`）、`:131-142`（`parseBulk`）；`f_redis/src/resp/resp3_decoder.cj:119-140`（`parseInteger`）、`:225-232`（`readBody`）
- **来源**：本次改动
- **判据**：review-checklist §11（边界差一/输入校验）
- **证据**：静态确定 —— `value = value * 10 + digit` 不检查 Int64 溢出：`:9223372036854775808` 回绕为负数；`$`/`*` 长度回绕后可能被当 null 或使 `pos + len + 2` 溢出为负，绕过 `> buf.size` 检查后在 `slice` 抛非预期异常。`parseBulk`/`readBody` 直接 `pos = pos + len + 2`，不验证这两个字节确实是 `\r\n`，畸形帧被静默接受并造成后续错位
- **建议**：使用带溢出检查的解析（或标准库 `parseInt`）并在溢出时抛 `RedisErrorException`；读取 body 后校验结尾字节为 13/10，否则协议错误

### [一般] #18 推送分发（`onPush`/`PushFrame`/`droppedPushCount`）生产未接线，`CLIENT TRACKING` 失效通知被静默丢弃

- **位置**：`f_redis/src/resp/resp.cj:220-227,270-275`；`f_redis/src/resp/resp_types.cj:218-224`；全仓搜索 `onPush` 仅 `PushDispatch_test.cj:33,60` 调用，`droppedPushCount` 仅测试读取；承诺源：docs/01-总体设计.md:137（Push → PubSubMessage / 推送回调，CLIENT TRACKING）、docs/08-RESP层设计.md:40,118
- **来源**：本次改动
- **判据**：review-checklist §14.1（接线缺失 / 承诺了但没实现）
- **证据**：静态确定 —— 生产代码没有任何地方注册 `onPush` 回调，也没有对外暴露推送回调入口；`SingleClient.clientTracking(...)`（`single_client.cj:1095`）是公开 API，开启后服务端发来的 RESP3 `>` 失效通知帧只会走 `dispatchPush` 的 `case None => droppedPush += 1`，计数也无可读公开接口，调用方完全收不到失效通知
- **建议**：明确支持范围：若支持 CLIENT TRACKING，则把 `onPush` 接到 `SingleClient`/公开回调并暴露丢弃计数；若暂不支持，应让 `clientTracking` 明确抛不支持异常或在 README/文档标注限制，避免静默失效

### [一般] #19 `Reply` 声明为 `public`，与“resp 包不对外暴露、Reply 不出现在公开签名”的设计冲突

- **位置**：`f_redis/src/resp/resp_types.cj:47`（`public abstract class Reply`）；对照 docs/08-RESP层设计.md:13-16（`Reply` 为 `protected`，本包无公开 API）、docs/01-总体设计.md:124、docs/02-命令接口规范.md:109；另 `SingleClient.rawExecute/rawExecuteBytes` 为 `public` 且返回 `Reply`（`src/client/single_client.cj:82-84`，范围外引用）
- **来源**：本次改动
- **判据**：review-checklist §13（文档与代码不一致）、§10 设计合理性
- **证据**：静态确定 —— 源码中 `Reply` 是 `public abstract class`，其子类为 `protected`；resp 包另有 `public` 的 `Subscription`/`MultiSubscription`/`PubSubMessage`（README 亦从该包导入），与 docs/08:16“本包没有任何公开 API”相反。公开方法返回 `Reply` 把内部协议类型带入对外契约
- **建议**：统一可见性设计：若坚持“Reply 不出现在公开签名”，将 `Reply` 改回 `protected` 并把 `rawExecute*` 的返回类型收敛为公开类型或内部方法；同步修正 docs/08 的可见性表与 docs/01

### [一般] 两个负向解码用例恒真：`@Fail` 抛出的 `AssertException` 被 `catch (e: Exception)` 捕获

- **位置**：`f_redis/src/resp/Resp2Decoder_test.cj:164-172`、`f_redis/src/resp/Resp3Decoder_test.cj:176-184`
- **来源**：本次改动
- **判据**：review-checklist §1 恒真分支 / §10 正确性；std.unittest 文档 `AssertException <: Exception`
- **证据**：静态确定 —— `try { d.next(); @Fail("...") } catch (e: Exception) { @Assert(true, e is Exception) }`；`@Fail` 抛出的 `AssertException`（`unittest_package_exceptions.md:6 public class AssertException <: Exception`）会落进 `catch (e: Exception)`，随后 `e is Exception` 在 catch 类型已限定的前提下恒真。
- **描述**：即使 `Resp2Decoder.next()` / `Resp3Decoder.next()` 对非法前缀（`%`、`Q`）不抛异常（返回 `None` 或错误类型），`@Fail` 也会被同一 `catch` 接住并让用例通过；两个负向用例无法验证“非法前缀被拒绝”，属于永久绿灯。
- **建议**：改用 `catch (e: RedisErrorException)`（或框架 `@AssertThrows`），断言错误文案包含 `unsupported RESP2 prefix` / `unsupported RESP3 prefix`，删除 `@Assert(true, e is Exception)`。

### [一般] `RecordingPeer.requests` 跨线程无同步读写

- **位置**：`f_redis/src/resp/Subscription_test.cj:50`、`:58-74`（`:72` 写）、`:169-177`（`:170` 读）
- **来源**：本次改动
- **判据**：review-checklist §12.1 并发安全（共享可变状态无保护）
- **证据**：静态确定 —— `requests = ArrayList<String>()` 在 `spawn` 的服务端线程中 `reqs.add(req)`，主线程在 `closeUnsubscribesBeforeClosing` 的轮询里直接 `for (r in peer.requests)` 遍历；全程没有 `Mutex` / 快照拷贝，`ArrayList` 非线程安全。
- **描述**：并发 add 与迭代可能读到不一致状态、漏判 `UNSUBSCRIBE`（用例偶发失败）或在扩容时崩溃/未定义行为，测试结果不稳定。
- **建议**：给 `RecordingPeer` 加 `Mutex`，提供 `snapshot(): ArrayList<String>` 或 `hasRequest(...)` 在锁内读写；或改为只读原子计数/通道。

### [一般] `Handshake_test` 未覆盖“仅 user 无 password”的回落 AUTH 路径，掩盖源实现漏判

- **位置**：`f_redis/src/resp/Handshake_test.cj:35-44`、`:78-104`、`:148-158`（缺该场景用例）
- **来源**：本次改动
- **判据**：review-checklist §11 / 测试覆盖缺口（分支零覆盖暴露实际缺陷）
- **证据**：静态确定 —— 被测 `Handshake.onReply` 的回落分支按 `hasCredentials()` 决定进 AUTH 还是 SELECT，而 `handshake.cj:131` 的 `hasCredentials()` 只判 `config.password != None`，忽略 `user`；`Handshake_test` 现有用例仅覆盖 `user+password`（`cfg()`）、`password`、无凭据三种组合，`EndpointConfig(user: Some("u"))`（password=None）零覆盖。若按现有实现执行，旧版 Redis 回落路径会跳过 `AUTH` 直接 `SELECT`（将得到 `NOAUTH`）。
- **描述**：测试矩阵漏掉 user-only 回落分支，使“HELLO 回落时用户名认证被跳过”的缺陷未被发现；后续修源码也缺少回归保护。
- **建议**：新增用例：`Handshake(EndpointConfig("h", 6379, user: Some("u")))` + `onReply(ReplyError("ERR unknown command 'HELLO'"))`，断言 `current()` 为 `("AUTH", ["u"])`；并同步修复 `handshake.cj:131`（范围外提示，见文末）。

### [一般] 订阅相关公开 API 多处零用例覆盖

- **位置**：`f_redis/src/resp/Subscription_test.cj:104-180`、`f_redis/src/resp/MultiSubscription_test.cj:71-137`
- **来源**：本次改动
- **判据**：review-checklist §14 功能完备性（公开能力无验收）/ 测试覆盖缺口
- **证据**：静态确定 —— `Subscription` 的 `psubscribe`、`unsubscribe`、`punsubscribe`、`isStopped` 以及 `MultiSubscription.psubscribe`、`MultiSubscription.subscribe` 写失败触发整体 `close()` 的分支（`multi_subscription.cj:48-54`）在测试文件中都没有直接调用或构造；`Subscription_test` 仅覆盖 `subscribe`/`next`/`close`/`isClosed`，`MultiSubscription_test` 仅覆盖 `subscribe`/`next`/`isClosed`。
- **描述**：退订状态维护（`subChannels`/`subPatterns` 增删、空数组退订全部）、模式订阅确认/消息、`PUNSUBSCRIBE` 关闭路径与 `isStopped` 返回值均无断言保护，回归无法被测试发现。
- **建议**：补充 `psubscribe`/`punsubscribe`/`unsubscribe`/`isStopped` 用例（可用 `RecordingPeer` 断言发出的命令与参数字段），以及 MultiSubscription 中一端 `submit` 失败导致整体关闭的用例。

### [一般] `syncMaster()` 多主分支无视拓扑是否变化：每次调用都关闭并重建全部数据池

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:527-533`（契约注释 `:520-525`）
- **来源**：本次改动
- **判据**：review-checklist §11 契约与实现不符 / §10 设计合理性
- **证据**：静态确定 —— `if (masterNames.size > 1) { let before = topologySignature; let _ = rebuildLocked(); return topologySignature != before }`；`rebuildLocked()`（`:326-338`）无条件关闭旧池、清空 `masterSlave/activeAddr/replicaAddrs` 并重新发现/探测建池，即使签名与 `before` 相同也先发生整池重建，之后才返回 `false`。
- **描述**：调用 `syncMaster()` 做周期性哨兵同步的多主用户，每次调用（即使拓扑未变）都会关闭所有健康连接池并重新探测建池；这期间并发命令被 `poolMutex` 阻塞（见下条），且关闭池会中断/重建连接，和单主分支“未变返回 false 不动池”的语义不一致，也不满足方法注释承诺。
- **建议**：多主分支先获取当前签名（或复用 `refreshShard` 的去抖/比较逻辑），签名相同且非降级时直接返回 `false`；仅在签名变化或处于降级态时 `rebuildLocked()`，与单主分支语义统一。

### [一般] `rebuildLocked()` 先关闭旧池再建新池，建池失败即丢弃健康数据池且无失败节流

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:326-338`（调用点 `:300`、`:316`、`:531`、`:549`、`:560`）
- **来源**：本次改动
- **判据**：review-checklist §11 错误处理 / §10 设计合理性；design.md:93“构造新实例 → store → 关闭旧实例”
- **证据**：静态确定 —— `rebuildLocked()` 开头 `match (dataPool) { case Some(p) => p.close() }`、`dataPool = None`，之后才调用 `buildShard()`。`buildShard()` 内 `masterAddrOf`/`replicasOf`/`sendSentinel` 可抛 `RedisErrorException`/`ConnectionException`（如 Sentinel 暂时不可达、返回空主地址或畸形端口）。异常时旧健康池已关闭，`dataPool` 为 `None` 且 `degraded` 保持旧值；之后每次 `shard()` 走 `case None` 直接 `buildShard()`（`:317-321`），不做去抖/节流，每个业务命令都在 `poolMutex` 内重试控制面网络调用并抛异常。
- **描述**：控制面瞬时故障会连带销毁仍可用的数据面连接池；恢复前所有命令由“可用”变为报错，并且每次命令都重复探测网络。
- **建议**：按 design.md:93 先构建新池（探测/发现失败时保留旧池并抛出/记录），成功后在锁内原子替换并释放旧池；对建池失败加 `lastProbeAt` 节流，避免无限制重试。

### [一般] 按 `replicaAddrs`（含被排除的不可达从）判断提升节点，`switchActive` 可能抛未知节点异常

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:367-381`（`replicaAddrs` 收集）与 `:552-563`（`syncMaster` 复用）
- **来源**：本次改动
- **判据**：review-checklist §11 边界/错误路径不正确
- **证据**：静态确定 —— `buildSingleShard` 把 Sentinel 返回的**所有**从地址都加入 `replicaAddrs`（`:367-370`），但只把 `ClientPool.probe` 可达的从放进 `replicaConfigs`（`:376-381`），`MasterSlavePool` 的 `configs`（`master_slave_pool.cj:104-112`）只包含可达从。`syncMaster` 在 `replicaAddrs.contains(target)` 且 `ClientPool.probe(...)` 成功时调用 `msp.switchActive(host, port)`（`:556`）；若目标曾是“当时不可达被排除、后来恢复并被 Sentinel 提升为主”的从节点，它在 `replicaAddrs` 中但不在 `MasterSlavePool.configs`，`switchActive` 会抛 `RedisErrorException("unknown node in master-slave group: ...")`（`master_slave_pool.cj:322-333`），导致本次 failover 切换失败而非重建池。
- **描述**：Sentinel 在故障期间把原不可达从提升为主属于常见恢复路径；`syncMaster` 会抛异常中断，需人工 `refreshShard()` 才能恢复，自动切换退化。
- **建议**：`replicaAddrs` 只记录进入 `MasterSlavePool` 的节点（或单独记录 `switchable` 集合），对不在池内的新主走关闭旧池+重建路径；或在调用 `switchActive` 失败时回退到重建并保持返回 `true`。

### [一般] `buildMultiShard` 返回单分片 `ClientPool` 时未设置 `activeAddr`，手动 `markUnavailable` 恒抛异常、`isUnavailable` 恒为 false

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:469`、`:478-490`、`:741-744`、`:770-789`
- **来源**：本次改动
- **判据**：review-checklist §11 状态字段未同步 / §10 一致性
- **证据**：静态确定 —— `buildMultiShard` 开头执行 `activeAddr = ""`（`:469`），只有 `buildSingleShard` 在 `:363` 设置 `activeAddr = master.peer()`。当多 masterName 客户端因其余主不可达/无从，`shardTuples.size == 1` 且该主无从时，`buildMultiShard` 在 `:487-490` 返回 `ClientPool.regular(...)` 但 `activeAddr` 仍为空；随后 `markUnavailable(peer)` 的 `ClientPool` 分支判断 `if (peer != activeAddr) throw RedisErrorException("unknown or non-active node ...")`（`:742-744`）必定抛出；`isUnavailable()` 没有 `ClientPool` 分支，(:783-786) 直接落到 `return false`。
- **描述**：多主降级到单健康主（常见于部分分片故障）时，手动主节点可用性开关完全不可用，且不能通过 `isUnavailable` 观测；与 design §18.3 单主池替换/恢复语义不一致。
- **建议**：返回 `ClientPool` 时同时设置 `activeAddr = only[0].peer()`（并放入 `masterSlave = None` 一致性状态），在 `isUnavailable()` 中补 `ClientPool` 分支（委托其 `isUnavailable(peer)` 或与 `activeAddr`/placeholder 比较）；补该拓扑用例。

### [一般] `eventLoop` 在 `psubscribe` 成功瞬间重置退避，连接抖动时退化为固定 1s 重连

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:655-656`、`:697-714`
- **来源**：本次改动
- **判据**：review-checklist §11 错误处理/重连策略与注释不符（`:583` 声称 1s→2s→4s…上限 30s 指数退避）
- **证据**：静态确定 —— `s.psubscribe(["*"])` 返回后立即 `backoff = 1 * Duration.second`（`:656`）；若连接建立并订阅成功后立即被对端断开（例如 Sentinel 重启/连接被代理切断/认证后限制），内层循环退出，外层 `idx += 1` 后等待 `backoff` 仍为 1s，重新连接成功后再次重置为 1s，退避永远不增长。每次重连还会执行 `refreshShard()`（`:658-662`）进行控制面查询。
- **描述**：短连接/频繁掉线场景下后台线程以 1s 固定周期重连并触发刷新，形成额外控制面流量与探测压力，与“断线指数退避”的设计承诺不符；对端持续“接受后立即断开”时会长期制造重连风暴。
- **建议**：仅在连接稳定一段时间（如首次收到有效消息/保持超过后退避初始值）或刷新成功且持续存活后重置 `backoff`；瞬时断开继续按当前退避倍增，并在刷新前检查 `listenerClosed`。

### [一般] 全量命令读路径与刷新/探测共用一把 `poolMutex`，且网络 I/O 与关池等待在锁内

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:291-338`、`:305-323`、`:527-577`、`:726-789`；对照 `f_redis/doc/spec/f-redis-client/design.md:93`
- **来源**：本次改动
- **判据**：review-checklist §12.2 锁粒度（锁内 I/O/回调、读路径无锁要求）/ §6.2 大粒度锁；design.md:93 明确要求“构造新实例 → store → 关闭旧实例，读路径无锁”
- **证据**：静态确定 —— 每次 `Command` 方法经 `sentinel_client_command.cj:27-30` 调 `shard()`，`shard()` 首先 `synchronized(poolMutex)`（`:306`），所有线程的命令都在同一把锁上排队；临界区内 `refreshShard()` 调 `currentSignature()`（对每个 masterName 发 `GET-MASTER-ADDR-BY-NAME` + `REPLICAS` 两次控制面 RTT），`buildSingleShard`/`buildMultiShard` 对每个主/从串行 `ClientPool.probe`（建连+握手+PING，单节点受 `timeout` 约束，多节点叠加），`rebuildLocked()` 在锁内 `p.close()`（`ClientPool.close` 还会 `awaitTermination(timeout: 2s)`，`master_slave_pool`/`multi_*` 逐池 close）。`markUnavailable`/`isUnavailable` 也全程持 `poolMutex` 并转发到会关池的池方法。
- **描述**：健康路径每条命令也要获取/释放全局 `poolMutex`；刷新、同步、降级重建、手动开关期间持锁跨越多个网络往返与最长数秒的关池等待，其他线程的业务命令全部阻塞。当前实现与 design 的无锁快照读路径不符，锁竞争和尾延迟影响需实测（见待验证假设）。
- **建议**：按 design.md:93 将 `dataPool` 及其元数据封装为不可变快照（`AtomicReference<Box<...>>`），`shard()` 健康快路径无锁读取；重建先构建新池，再原子替换引用，旧池关闭与网络探测移到 `poolMutex` 外（或至少不让业务读路径等待）；保留小锁只保护快照替换/初始化。

### [轻微] README 测试数量已过期

- **位置**：`README.md:94`、`README_en.md:94`
- **来源**：本次改动
- **判据**：review-checklist §13（文档过期）
- **证据**：静态确定 —— README 写“270 条测试：252 假服务端单测 + 18 真实集成”；按 `*_test.cj` 的 `@Test` 统计实为 319 条：300 条单测 + 19 条集成（`src/integration/RealRedisSmoke_test.cj` 已 19 条）；verify 后续批次补了多条用例但未回写 README
- **建议**：更新为当前真实条数，或改成不写死具体数字（如“覆盖假服务端单测与 F_REDIS_SMOKE=1 真实集成”），避免每次加测试都要改 README

### [轻微] design / tasks 中存在过期或自相矛盾的陈述

- **位置**：`doc/spec/f-redis-client/design.md:87`、`doc/spec/f-redis-client/tasks.md:84,118,121,133`
- **来源**：本次改动
- **判据**：review-checklist §13（文档过期 / 规格与实现漂移）
- **证据**：静态确定 ——
  - `design.md:87` 称剩余 56 条未定型命令“在本变更内按分类补齐”，与同文档 §13.12（`design.md:297-307`，管理/分派器命令保持 `PendingReply` 不再投入）及 `tasks.md:56`（保留 56 条 `PendingReply`）矛盾；
  - `tasks.md:84`（T5.3b）写“ClusterClient 分片传 readFromReplicas=false，留待集群读从专项”，实现 `src/cluster/cluster_client.cj:236` 已传 `readFromReplicas: true, readonlyOnReplicas: true`（集群读从已落地）；
  - `tasks.md:118`（T8.3）与 `tasks.md:133`（T10.1）写“ASK 不支持/列为不支持项”，而同文件 T7.4（`:102`）称 ASK 已实现，代码 `cluster_client.cj:244-273` 已实现 `ASKING` 同连接转向；
  - `tasks.md:121`（T9.2）写参数透传未补齐（verify WARNING#8），后续批次 verify 记录（`:152`）与代码 `facade.cj:76-139` 已全部透传。
- **建议**：清理上述过期描述；tasks 勾选项保留历史时可加“后续已变更见 T7.4/verify 记录”的注记，避免与最终实现口径打架

### [轻微] 03/bloom.md 参数展开与 02 §4.2/P20 规则冲突且存在畸形形参名

- **位置**：`docs/03-命令覆盖清单/bloom.md:73-80,81-90,110-125,136-144,152-157`、`docs/02-命令接口规范.md:126-143`、`docs/07-待确认清单.md:159-165(P20)`；实现 `src/command/bloomcommand.cj:28-38`、`src/client/single_client.cj:488-511,894-903,1449-1478`
- **来源**：本次改动（bloom 接口在分支内重生成；doc 02:143 规则自 master 前）
- **判据**：review-checklist §13（文档规则与接口不符）
- **证据**：静态确定 —— 02:127/142 规定可选块展开为单一命名参数（`EX seconds → exSeconds!: ?Int64 = None`），02:143 称形参名可读性/校验“当前 0 违规”；实际 bloom 接口把 `[CAPACITY capacity]` 拆成 `capacity!: Bool`（token）+ `capacity2!: ?Int64`（值），`[ITEMS item ...]` 拆成 `items!: Bool` + `items2: Array<String>`，`CMS.MERGE` 的 `WEIGHTS` 拆成 `weights!: Bool` + `weights2!: Array<Float64>`（`bloomcommand.cj:32-33,35-38`），`BF.INFO` 还有 `capacityCapcaity!`、`sIZE!`、`fILTERS!`、`iTEMS!`、`eXPANSION!`（`:28`）。调用方必须同时传 `capacity: true` 与 `capacity2: Some(n)`，漏传 token 时只在服务端报错。
- **描述**：文档给出的展开规则无法生成这些签名；`capacityCapcaity` 等命名拼写错误降低可读性并已固化进公开签名基线。
- **建议**：修正生成器合并 token+value 为 `capacity!: ?Int64 = None` 等（破坏性变更需按约定登记），或至少在 02/P20 如实说明例外并修正拼写。

### [轻微] docs/01 §2 的 RESP2 配置开关与 07 P10 的 rediss 描述无实现支撑

- **位置**：`docs/01-总体设计.md:20`、`docs/07-待确认清单.md:79(P10)`、`docs/08-RESP层设计.md:53-68`；实现 `src/config/endpoint.cj:26-49`、`src/resp/handshake.cj:45-100`
- **来源**：本次改动（握手/EndpointConfig 在分支内实现；文档段自 master 前）
- **判据**：review-checklist §13
- **证据**：静态确定 —— 01:20 称“默认 RESP3（HELLO 3），可配置退回 RESP2”，08:67 明确“协商结果只取决于服务端”；`EndpointConfig` 只有 `host/port/user/password/db/clientName/connectTimeout`（`endpoint.cj:27-49`），无协议配置项，`Handshake` 始终先发 `HELLO 3` 仅按服务端错误回落（`handshake.cj:44-58,91-100`）。07:79 称 `rediss://` 直接抛 `ConnectionException`，但 `EndpointConfig` 无 URL/协议解析（只接受 host/port），该拒绝路径不存在。
- **描述**：文档暗示存在协议强制配置和 `rediss://` 显式校验；实际均无入口，使用者会误以为有配置开关。
- **建议**：删去“可配置退回 RESP2”和 `rediss://` 直接拒绝描述，或补充配置项/URL 解析实现。

### [轻微] docs/README 索引数据过期

- **位置**：`docs/README.md:6,7,21,54,56`
- **来源**：存量（`docs/README.md` 与 `git diff master...HEAD` 无改动）
- **判据**：review-checklist §13（文档过期、链接/状态失真）
- **证据**：静态确定 —— README:6/54 写“命令覆盖 607 条”，与当前 `Command` 599 命令 + 15 变体不符（见 #9）；:21 写“20 项决策记录”，实际 22 项；:7 硬依赖只列 `f_pool/f_base/f_util`，漏 `f_exception/f_log/f_data`（01 §6 与 `cjpm.toml` 有）；:56 称“脚本与 `commands.json` 尚未入库”，实际 `f_redis/scripts/gen_commands.py`、`commands.json` 已存在。
- **描述**：索引页给出错误的命令数、决策数、依赖清单与脚本状态，误导首次阅读者。
- **建议**：与当前 `README.md`/`docs/07`/`cjpm.toml` 对齐更新。

### [轻微] 03/bloom.md 多值查询命令的返回类型在表与骨架中自相矛盾（待确认）

- **位置**：`docs/03-命令覆盖清单/bloom.md:42,44-46,49,51,53,55`；实现 `src/client/single_client.cj:4738-4835`
- **来源**：存量（文档与实现一致地保留该口径）
- **判据**：review-checklist §13（规格内部不一致，待确认）
- **证据**：待确认 —— 文档同表内 `TDIGEST.QUANTILE key quantile ...` 返回 `ArrayList<Float64>`，但同样带 `...` 的 `TDIGEST.CDF key value ...` 返回单个 `Float64`、`TDIGEST.RANK/BYRANK` 返回单个 `Int64`、`CMS.QUERY key item ...` 返回单个 `Int64`、`TOPK.COUNT` 返回 `ArrayList<Int64>`；`TDIGEST.MAX/MIN` 返回 `Int64` 而 T-Digest 值域为浮点。实现（`single_client.cj:4738-4835`）沿用文档的标量取法。需对照 RedisBloom 官方命令库确认正确返回形态。
- **描述**：同一文档对多值命令的返回形态处理不一致，若文档口径错误则实现同样存在数据形状问题。
- **建议**：对照官方 `commands.json`/RedisBloom 文档核定多值命令返回数组还是标量并同步表、骨架与实现。

### [轻微] 跨文件未使用/重复 import（生成器与手工模板带入，含 23 个接口文件）

- **位置**：
  - `f_redis/src/client/single_client.cj:18-21`、`:24-30`（`std.collection`、`fountain::f_redis.value.*` 等 import 各重复两遍；`:20` `UnavailableNodeException` 仅 import 行出现，未使用）
  - `f_redis/src/cluster/cluster_client.cj:16`（`fountain::f_redis.client.SingleClient` 未使用，仅注释 `:245` 提到）、`f_redis/src/cluster/cluster_client_command.cj:20`（`fountain::f_redis.exception.UnavailableNodeException` 未使用，全部不支持命令抛 `RedisErrorException`）
  - `f_redis/src/command/{array,bitmap,bloom,cluster,connection,generic,geospatial,hash,hyperloglog,json,list,pubsub,scripting,search,server,set,sortedset,stream,string,timeseries,transaction,vectorset}command.cj:18-21` 与 `f_redis/src/command/command.cj:18-21`（`UnavailableNodeException` 在 22 个接口 + `command.cj` 无条件导入但 0 使用；`JsonValue` 仅 `jsoncommand.cj` 使用；`HashSet` 仅 `setcommand.cj:38` 使用；`ArrayList` 未用于 hyperloglog/json/transaction 接口与 `command.cj`；`HashMap` 未用于 bitmap/cluster/geospatial/generic/hyperloglog/json/list/pubsub/sortedset/string/timeseries/transaction 接口与 `command.cj`）
  - `f_redis/src/pool/client_pool_command.cj:20`（`UnavailableNodeException`）、`:26`（`RedisErrorException`）均未使用
  - `f_redis/src/pool/master_slave_pool_command.cj:20`（`UnavailableNodeException`）、`:26`（`RedisErrorException`）均未使用
  - `f_redis/src/resp/ConnectTimeout_test.cj:7`、`Pipeline_test.cj:6`、`PushDispatch_test.cj:7`、`RespSocket_test.cj:7`、`Timeout_test.cj:7`（`std.sync.*` 无 `Mutex`/`Atomic`/`synchronized`）；`Handshake_test.cj:3`（`fountain::f_base.UnsafeBytes`，无 `.unsafeBytes()`）；`Resp2Decoder_test.cj:3`、`Resp3Decoder_test.cj:3`（`std.collection.ArrayList` 除 import 行外无引用）
  - `f_redis/src/sentinel/sentinel_client_command.cj:20`、`f_redis/src/sentinel/static_sentinel_client.cj:20`（`fountain::f_redis.exception.UnavailableNodeException` 未使用）
  - 另见对应死代码条目中的零散未用 import（part05 F14、part08 §1、part10 §1、part11 §1、part14 §1、part15 §1、part16 #20 等）已分别按原文件保留
- **来源**：本次改动（single_client 为分支新增文件 `40ce0ef9`；命令接口由 `gen_commands.py` 固定模板生成，blame `9723b9d6ae`；cluster/pool/sentinel/resp 均为 feature/redis 新增）
- **判据**：review-checklist §1 死代码（未使用 import / 重复 import）
- **证据**：静态确定 —— 逐文件全文检索：`single_client.cj` 中 `:18`/`:24`、`:21`/`:29` 完全重复且 `UnavailableNodeException` 仅命中 `:20`；cluster 文件各自仅命中 import 行；23 个 command 文件逐标识符统计见上；pool command 两文件 `UnavailableNodeException`/`RedisErrorException` 仅命中 `:20`/`:26`；8 个 resp 测试文件 `synchronized/Mutex/Atomic` 计数为 0、`unsafeBytes` 计数 0、`ArrayList` 计数 1（仅 import 行）；sentinel 两文件 `UnavailableNodeException` 仅命中 `:20`
- **描述**：导入冗余产生编译告警/噪音并掩盖真实依赖；`UnavailableNodeException` 是生成器模板无条件导入所致，涉及 22 个接口与多个委派文件；`single_client.cj` 还有成对重复 import
- **建议**：删除重复及未使用 import；生成器按接口实际引用裁剪 import 列表（至少去掉 `UnavailableNodeException` 的无条件导入及未用集合/`JsonValue`），并同步模板；清理各池/哨兵委派文件及测试文件中的未用导入

### [轻微] 死参数 `isWrite`：615 处调用白传布尔字面量，写/读标记不生效

- **位置**：`f_redis/src/client/single_client.cj:90-92`（`private func dispatch(..., isWrite: Bool)`）；全文件 615 处 `this.dispatch(...)` 调用点
- **来源**：本次改动（生成提交 `40ce0ef9`；`dispatch` 注释预期用于后续 `retryOnWrite`）
- **判据**：review-checklist §1 死代码（读了不用 / 占位）
- **证据**：静态确定 —— 全文搜索 `isWrite` 只命中形参声明，函数体仅调用 `resp.execute(command, args, timeout: timeout)`，无任何分支读取；615 处调用点计算并传入的 `true/false` 无消费者，且标记本身存在错标（如 `configSet:1598`、`scriptLoad:2482` 传 false，`georadius:2575` 传 true）
- **描述**：当前无运行效果，但 600+ 处读写标记全部失效；若后续接入路由/重试，现有标记错误会直接转化为行为缺陷。
- **建议**：要么删除 `isWrite` 参数收敛调用点，要么按命令表统一生成/校验读写标志并在 `dispatch` 中真正用于路由/重试；不要保留未消费的占位参数。

### [轻微] 同一表达式重复的恒真条件（7 处）

- **位置**：`f_redis/src/client/single_client.cj:1835`、`:2147`（`fieldsFields.size > 0 || fieldsFields.size > 0`）、`:1954`、`:2381`（`prefixs.size > 0 || prefixs.size > 0`）、`:1971`、`:2398`（`stopwordsStopwords.size > 0 || stopwordsStopwords.size > 0`）、`:2979`（`slotsSlots.size > 0 || slotsSlots.size > 0`）
- **来源**：本次改动
- **判据**：review-checklist §1 死代码（恒真/冗余分支）
- **证据**：静态确定 —— 左右操作数完全相同，第二个 `||` 恒无贡献，疑似生成器把两个不同参数错误折叠成同名参数
- **描述**：多为 `FT.CREATE`/`FT.AGGREGATE`/`HOTKEYS START` 的重复字段条件，折叠说明至少有一个原本应独立的参数已丢失或拼错，潜在功能缺失/参数误用。
- **建议**：核对生成器输入规格，确认真实应判断的两个参数名；若确有第二个条件应恢复，否则简化为单判断并修正生成器。

### [轻微] 公开 API 与实现重复：`*One`/`*Legacy` 别名及仅命令字面量不同的复制体（Client / Command 接口 / 池委派三层）

- **位置**：
  - 实现 `f_redis/src/client/single_client.cj:6426`（`hrandfieldOne` ≡ `hrandfield:3055`）、`:6432`（`srandmemberOne` ≡ `srandmember:4640`）、`:6438`（`zrandmemberOne` ≡ `zrandmember:6107`）；另 `ftCreate:1947` ↔ `ftCreateifnx:2374`、`ftAlter:1910` ↔ `ftAlterifnx:2362`、`ftAliasadd:1880` ↔ `ftAliasaddifnx:2347`、`ftAliasdel:1888` ↔ `ftAliasdelifx:2355`、`ftDropindex:2038` ↔ `ftDropindexifx:2423`、`ftConfigGet:1922`/`ftConfigHelp:1930`/`ftConfigSet:1938` ↔ 对应 `*Legacy:6321/6329/6337`、`zinter:5993` ↔ `zunion:6287`、`zinterstore:6019` ↔ `zunionstore:6304` 函数体逐行相同仅命令字面量不同
  - 接口声明 `f_redis/src/command/hashcommand.cj:50,58`（`hrandfield` / `hrandfieldOne` 均为 `(key: String): ?String`）、`setcommand.cj:47,54`（`srandmember` / `srandmemberOne`）、`sortedsetcommand.cj:45,63`（`zrandmember` / `zrandmemberOne`）；另 `searchcommand.cj:31-33` 与 `:61-63`（`ftConfigGet/Help/Set` 与 `*Legacy` 签名完全一致）
  - 池委派 `f_redis/src/pool/master_slave_pool_command.cj:1311-1313`（`hrandfield`）与 `:2842-2844`（`hrandfieldOne`）、`:2144-2146`（`srandmember`）与 `:2846-2848`（`srandmemberOne`）、`:2734-2736`（`zrandmember`）与 `:2850-2852`（`zrandmemberOne`）；底层 `single_client.cj:3055-3061`/`:6426-6431`、`:4640-4646`/`:6432-6437`、`:6107-6113`/`:6438-6443` 同样构造相同命令/参数并返回相同 `?String`
- **来源**：本次改动（blame：`543bb3342` 拆变体、`7d3902ff6` 追加 `*One`；`a1afaba531`/`d7631c04e7` 池委派；`7d3902ff69` SingleClient One 变体）
- **判据**：review-checklist §2（同输入-输出-副作用的复制；只改字面量/类型名）、§10 可读性与 API 设计
- **证据**：静态确定 —— `*One` 与无后缀方法输入/输出类型一致，均发 `HRANDFIELD`/`SRANDMEMBER`/`ZRANDMEMBER` 单键不带 count，协议字节相同；`count` 形态已另拆 `*Count` 变体（`master_slave_pool_command.cj:2866-2876`）；其余成对方法参数表与 if 序列逐行一致仅差命令字符串（如 `ftCreate`/`*ifnx`）；`*Legacy` 三组与主方法签名一致且实现为复制体；`getrange`/`substr` 为 Redis 正式兼容别名、`sort`/`sortRo` 为只读路由变体，按误报边界排除
- **描述**：对外三层同时暴露同语义双入口，增加公共 API 面积和语义漂移风险；保留两份易漂移且已出现同一缺陷在两处重复；三子轮（part04/07/13）已确认为同一根因，合并计一条。`doc/spec/f-redis-client/specs/f-redis/command-api/spec.md:16` 列有 `*One` 作为 15 个便捷变体，但基方法现已返回单值
- **建议**：与用户确认后每类保留一组作为公开契约，另一组删除或标注弃用；若必须保留别名，让 `*One`/`*Legacy` 直接委托主方法或由生成器从同一模板产出（避免复制体继续分叉），并同步 `Command` 分接口、`SingleClient`、所有池委派与文档；属对外 API 收窄需用户确认

### [轻微] 6 个新增源文件版权头为缺免责声明短版（Apache 2.0 头部截断）

- **位置**：`f_redis/src/cluster/cluster_client.cj:1-9`、`f_redis/src/cluster/slot_table.cj:1-9`、`f_redis/src/cluster/crc16.cj:1-9`、`f_redis/src/pool/TestFakeRedis.cj:1-9`、`f_redis/src/resp/subscription.cj:1-9`、`f_redis/src/resp/multi_subscription.cj:1-9`
- **来源**：本次改动（均为 feature/redis 分支新增文件）
- **判据**：fountain-baseline §3（Apache 2.0 全文位于 package 之前）
- **证据**：静态确定 —— 6 个文件头部均只到 `http://www.apache.org/licenses/LICENSE-2.0` 即结束，缺 `Unless required by applicable law or agreed to in writing...` 与 `See the License...` 免责声明段；对照完整模板 `f_redis/src/cluster/cluster_client_command.cj:1-15`、resp 其余 7 个文件为完整 15 行模板
- **描述**：版权头截断导致许可证声明不完整，与同目录其他文件不一致
- **建议**：按 15 行标准 Apache 2.0 模板补齐免责声明段

### [轻微] （F5）`notifyKickIgnoredOnce` 先查后写非原子，并发构造时会重复打印

- **位置**：`f_redis/src/facade/facade.cj:64-72`（`:67` `load` 与 `:70` `store` 分离）
- **来源**：本次改动
- **判据**：review-checklist §12.1（共享可变状态“检查-然后-写入”，复合操作非原子）
- **证据**：静态确定 —— `kickIgnoredNotified` 为模块级 `private let AtomicBool`，两线程可同时 `load()==false` 后各自 `store(true)` 并各自 `println`，违反注释“全局只提示一次”。仅影响日志一次/两次，无数据损坏，故轻微。已查 std 文档：`AtomicBool.compareAndSwap(old: Bool, new: Bool): Bool` 可用。
- **建议**：改为 `if (kickIgnoredNotified.compareAndSwap(false, true)) { println(...) }`。

### [轻微] （F6）`Redis` 类文档注释被下一段 doc comment 与 `private let` 截断

- **位置**：`f_redis/src/facade/facade.cj:54-64`
- **来源**：本次改动
- **判据**：review-checklist §10 可读性 / 文档正确性
- **证据**：静态确定 —— `:54-62` 是 `Redis` 的类级 `/** ... */` 文档，`:63` 紧接着又写了一段 `/** 单主拓扑忽略 ... */`，`:64` 才是 `private let kickIgnoredNotified`；文档注释按“紧邻下一声明”绑定，结果 `Redis` 类本身没有文档，两段文档都挂到私有常量上（`:55-57` 还在描述“统一入口/拓扑返回同一个 Command”）。
- **建议**：把 `:63-64` 的私有常量与 helper 移到 `:54` 文档之前（或移至类定义之后），把 `:54-62` 紧贴 `:74` 的 `public class Redis`。

### [轻微] （F7）10 个门面工厂机械复制同一份 11 参数默认值表

- **位置**：`f_redis/src/facade/facade.cj:76-81`、`:92-98`、`:109-114`、`:126-131`、`:152-158`、`:169-175`、`:186-192`、`:206-212`、`:285-291`、`:299-305`
- **来源**：本次改动
- **判据**：review-checklist §2（同一组字段名/默认值字面量散落多处）
- **证据**：静态确定 —— 十处逐字重复 `initSize=5, minSize=5, maxSize=64, borrowTimeout=Duration.Max, commandTimeout=Some(30s), checkOnCreation=false, checkOnBorrowing=true, checkOnReturning=false`；本模块已在 `config/group_options.cj` 用 `GroupOptions` 解决“参数定义复制会随实现漂移”的问题，门面却仍是 10 份拷贝；任一默认值调整极易漏改其中一处。
- **建议**：新增 `PoolOptions` 值对象（或把 `GroupOptions` 扩为池选项），工厂只接受 `options!: PoolOptions` 并在内部展开；至少抽一个私有 `poolArgs(options)` 返回结构避免字面量重复。

### [轻微] （F8）shards / nodes → 池参数 的转换循环在门面 4 处重复

- **位置**：`f_redis/src/facade/facade.cj:115-118`（`multi`）、`:132-135`（`multiMasterSlave`）、`:245-248` 与 `:255-258`（`sentinel(shards)`）、`:306-309`（`cluster(shards)`）
- **来源**：本次改动
- **判据**：review-checklist §2（同语义实现换处重复）
- **证据**：静态确定 —— `:132-135` 与 `:255-258` 逐字相同（`tuples.add((s.master, s.replicas.toArray()))`）；`:245-248`、`:306-309`、`:115-118` 语义相同（取 `EndpointConfig.master` 装入新 `ArrayList`）。差异点仅为目标容器类型，无语义分支。
- **建议**：抽 `private func masterEndpoints(shards: Array<MasterSlaves>): ArrayList<EndpointConfig>` 与 `private func shardTuples(shards: Array<MasterSlaves>): ArrayList<(EndpointConfig, Array<EndpointConfig>)>`，4 处复用。

### [轻微] （F9）`GroupOptions` 注释仍写“未来的 `SentinelClient` / `ClusterClient`”，与实际漂移

- **位置**：`f_redis/src/config/group_options.cj:12-18`
- **来源**：本次改动
- **判据**：review-checklist §13（文档/注释过期，与实现漂移）
- **证据**：静态确定 —— `sentinel/sentinel_client.cj`、`cluster/cluster_client.cj` 现已存在；`SentinelClient` 构造不接受任何 `GroupOptions`，`ClusterClient` 接受 `options` 但从未读取（见上一条一般发现）；注释“多节点客户端共用”“新客户端只声明接受 GroupOptions，不需要再复制一份参数定义”当前只对 `MultiPool` 成立。
- **建议**：改为“多节点池组级选项（目前由 `MultiPool` 消费；Sentinel/Cluster 尚未接入）”，避免读者误以为 `ClusterClient(options: ...)` 生效。

### [轻微] （F10）门面 3 个 public 重载与 `broadcast` 失败分支零测试覆盖

- **位置**：`f_redis/src/facade/facade.cj:169`（`sentinel(Array<EndpointConfig>, masterName)`）、`:186`（`sentinel(Array<EndpointConfig>, masterNames)`）、`:299`（`cluster(Array<MasterSlaves>)`）、`:281`（`broadcast` 抛错分支）
- **来源**：本次改动
- **判据**：review-checklist §14（门面测试覆盖完备性）
- **证据**：静态确定 —— 全仓 `grep -rn "Redis\.sentinel(\|Redis\.cluster(\|Redis\.broadcast(" f_redis/src --include='*_test.cj'` 命中只有 `sentinel(EndpointConfig, String)`（`FacadeTopology_test.cj:42`）、`sentinel(Array<MasterSlaves>)`（`FacadeTopology_test.cj:85,118,148`、`FacadeKickUnavailable_test.cj:38-52`）、`cluster(Array<EndpointConfig>)`（`FacadeTopology_test.cj:72`）、`broadcast(MultiPool)` 与 `broadcast(MultiMasterSlavePool)`/`StaticSentinelClient` 成功分支（`FacadeKickUnavailable_test.cj:101,108`、`FacadeTopology_test.cj:152`）。三个重载无任何调用；对 `Redis.single(...)` 等非多节点客户端调用 `broadcast` 的抛错分支无断言；`kickUnavailable` 在 `sentinel`/`cluster` 入口的转发有效性也无断言（仅 `:15-50` 断言“未关闭”）。
- **建议**：用 `TestFakeRedis` 补多 Sentinel 地址轮转、多 `masterName` 多主、`cluster(shards)` 取主种子三类用例，并断言 `broadcast(Redis.single(cfg), ...)` 抛 `RedisErrorException`；`ClusterClient` 的 `kick` 修好后补撤销/恢复断言。

### [轻微] （F11）门面单测断言偏弱，“参数透传 / 路由”名不副实

- **位置**：`f_redis/src/facade/FacadeKickUnavailable_test.cj:59-82`（`facadePoolParamsForwarded`）、`f_redis/src/facade/Facade_test.cj:48-49`（`multiRoutesAndRejectsKeyless`）
- **来源**：本次改动
- **判据**：review-checklist §14（覆盖有效性）/ §11（测试契约与命名不符）
- **证据**：静态确定 —— `facadePoolParamsForwarded` 设置 `initSize:0, maxSize:2, borrowTimeout:500ms, commandTimeout:1s, checkOnCreation/Borrowing/Returning:true` 后只做一次 `get("k")` 并断言 `Some("ok")`：即使这些参数全部被丢弃（走默认 5/5/64、30s、check 默认），同一断言仍通过。`multiRoutesAndRejectsKeyless` 声称验证路由，只断言 `!get("k1").isNone()`，不验证相同 key 稳定落到同一节点、也不验证两个节点都被使用；`Facade_test.cj:76-77` 同样接受 `Some("A") || Some("B")` 任意值。
- **建议**：用可观测的假服务端验证透传：`maxSize:1` 时并发第二次借出应超时/失败、`commandTimeout:Some(10ms)` 时延迟回复应超时、`checkOnCreation:true` 时可计数到探活 `PING`；路由用例对固定 key 连续两次调用并断言命中的假服务端计数，或按哈希环预期节点断言。

### [轻微] （F12）测试时序假设脆弱：固定 sleep 轮询与固定 `read` 次数

- **位置**：`f_redis/src/facade/FacadeTopology_test.cj:126-134`（`spawn` 内 `ms.get` + 固定 1s 轮询）、`f_redis/src/client/SingleClient_test.cj:135-147`（假服务端按 3 次 `read` 对齐 HELLO/PING/SET）
- **来源**：本次改动
- **判据**：review-checklist §11（并发/异步测试）与 §14（测试可靠性）
- **证据**：静态确定（结构）/ 需实测（是否触发） —— `FacadeTopology_test.cj:127` 在子线程里执行 `ms.get("k")`，若抛异常（如 `UnavailableNodeException`）异常不会传回主线程，主线程只会睡满 100×10ms 后拿空串断言，报错信息无因果；`SingleClient_test.cj:139-142`：服务端在写完 `+PONG` 后立刻 `read` 取 PING，但客户端收到 PONG 后立刻发 SET，若 PONG 写完后调度让 SET 先到，第二次 `read` 可能同时收到 PING+SET，第三次 `read` 将永久阻塞（`SingleClient_test.cj:149` 未设命令超时）；`RealRedisSmoke_test.cj:66`（400ms 复制等待）、`:167,194`（固定 100ms）同样是与机器速度耦合的固定等待。
- **建议**：测试端用 `SyncCounter`/通道或带超时的 `Future` 收集子线程结果与异常；假服务端改成“按行/按帧解析请求直到找到 PING/SET 的分别响应”，不依赖 `read` 次数；固定等待改轮询条件 + 上限。

### [轻微] （F13）`ErrorPropagation_test` 丢弃 `TcpServerSocket` 且 accept 循环永久阻塞（socket + 线程泄漏）

- **位置**：`f_redis/src/client/ErrorPropagation_test.cj:21-30`（循环 `accepts=4` 个连接）、`:43`/`:67`/`:89`（`let (c, _) = open(...)` 丢弃 server）、`:34` 返回值
- **来源**：本次改动
- **判据**：review-checklist §11（资源释放不对称）、§12.1（后台线程/资源有界性）
- **证据**：静态确定 —— `open` 返回 `(SingleClient, TcpServerSocket)`，三个用例都用 `_` 丢弃且全文件无 `server.close()`（对比 `PendingReply_test.cj`、`SingleClient_test.cj` 都有 `server.close()`）；每个用例只建 1 个客户端连接，但子线程 `for (_ in 0..4)` 会继续 `server.accept()` 阻塞，3 个用例残留 3 个监听 socket 与 3 个常驻线程，直到测试进程退出。
- **建议**：`let (c, server) = open(...)` 并 `try/finally` 关闭 server；`accepts` 改为 1 或在 `accepted >= 1` 后 `break`，`server` 关闭后 accept 自然返回错误退出线程。

### [轻微] （F14）死代码与未用声明：未读局部变量、4 处未用 import、参数单位命名错误

- **位置**：
  - `f_redis/src/client/SingleClient_test.cj:151`：`let r = c.rawExecuteBytes(...)` 赋值后未读取
  - `f_redis/src/integration/RealRedisSmoke_test.cj:440,445,450`：`ownerPort` 赋值后从未读取（只用 `targetPort`）
  - 未用 import：`f_redis/src/client/ErrorPropagation_test.cj:5`（`RedisErrorException`）、`f_redis/src/client/PendingReply_test.cj:5`（`PendingReply`）与 `:8`（`std.sync.*`，文件内无同步类型）、`f_redis/src/integration/RealRedisSmoke_test.cj:14`（`Subscription`、`MultiSubscription`，均通过 `Redis.subscription`/`Redis.multiSubscription` 推断，未按名使用）
  - `f_redis/src/integration/RealRedisSmoke_test.cj:39-40,66`：`waitReplicated(seconds: Int64)` 参数名为 `seconds`，实际 `seconds * Duration.millisecond`，调用处传 `400` 实为 400ms
- **来源**：本次改动
- **判据**：review-checklist §1（无调用/读了不用）、§10 可读性
- **证据**：静态确定 —— 逐文件 grep 符号名，上述符号在文件内除声明/赋值外无第二次出现；本部分所有 `private` 符号（`notifyKickIgnoredOnce`、`kickIgnoredNotified`、`replicaList`、`open`×2、`serve`、`openClient`×2、`dataNode`、`enabled`、`cfg`、`waitReplicated`）经全仓搜索均有调用者，`internal`/`protected` 声明为 0，`public` 顶层类型对外可达不判。
- **建议**：删除未用绑定与 import（`let r` 可改 `c.rawExecuteBytes(...)` 或断言其返回值）；`waitReplicated(ms: Int64)` 并改名调用参数为 `waitReplicated(400)` 加注释单位。

### [轻微] `parseNode` 仅支持 IPv4 `host:port`，IPv6 地址与超范围端口无明确边界处理

- **位置**：`f_redis/src/cluster/cluster_client.cj:178-188`（`parseNode`）、`:329-346`（`parseRedirect`）
- **来源**：本次改动（blame：`ce5852f4e4` / `f9878b8d40`）
- **判据**：review-checklist §11（边界 / 输入格式）、语言特性（数值转换边界）
- **证据**：静态确定 —— `splitBy(node, 58)` 按 `:` 切分并要求 `parts.size != 2` 即抛 `invalid node address`（`:179-182`）：`MOVED`/`ASK` 或节点地址为 IPv6（如 `[::1]:6379`）会被切成 4 段直接失败；`Int64.tryParse(parts[1])` 通过后直接 `UInt16(v)`（`:184`），未校验 `0..65535`（端口 `70000` 或负数进入 `UInt16` 转换依赖运行时转换行为，不产生统一的 `RedisErrorException`）。证据等级：IPv6 不支持为静态确定；是否需要支持 IPv6 及 `UInt16` 越界行为 `待确认`（需查目标 SDK 转换语义与项目需求）
- **建议**：`parseNode` 用最后一次 `:` 分隔（或标准 `lastIndexOf(':')`）以便兼容 `[IPv6]:port` / `host:port`，对端口做 `v > 0 && v <= 65535` 校验并抛 `RedisErrorException`；同步校验 `parseRedirect` 的节点字段

### [轻微] 关键失败与并发路径缺少测试覆盖

- **位置**：`f_redis/src/cluster/ClusterClient_test.cj:1-447`、`SlotTable_test.cj:1-53`、`Crc16_test.cj:1-33`
- **来源**：本次改动
- **判据**：审查目标“测试覆盖缺口”（配合 §11 / §12.1 缺陷暴露）
- **证据**：静态确定 —— 现有 `ClusterClient_test` 覆盖了单节点路由、MOVED、ACK/ASK 顺序与不改表、CLUSTERDOWN、节点消失关闭、多键部分命令、重定向上限、并发刷新合并、读分流；但缺：①从节点列表刷新变更（会暴露“从池不更新”严重问题）；②`close()` 与并发命令/双重 close（会暴露竞态）；③`refreshSlots` 种子 `execute` 抛错后的连接释放（会暴露 fd 泄漏）；④`pfmerge`/`cmsMerge`/`sortStore` 跨槽 `CrossSlotException`；⑤MOVED 在种子不可达时按单槽直接路由；⑥`SlotTable.withRange` 越界 / `fromRanges` 空数组 / 分数区间不连续等非法输入、`slotOf` 非 ASCII UTF-8 键与长键边界；⑦`parseNode` 非法端口/IPv6。`SlotTable_test` 仅 3 个用例，未测 `withRange` 参数校验与空表行为
- **建议**：至少补 ①②③④⑤ 五组用例（①③可先用假服务端校验旧池关闭 / 连接关闭计数），其余边界统一补 `SlotTable` / `slotOf` 参数化用例

### [轻微] 占位命令测试仅覆盖 10/614 个方法与 8/22 个接口组，多数用例不断言异常消息

- **位置**：`f_redis/src/command/Command_test.cj:10-67`（5 个 `@TestCase`）
- **来源**：本次改动（9723b9d6ae 新建 4 个用例，7d3902ff6 追加 `unavailableCoverVariantMethods`）
- **判据**：review-checklist §10 正确性 / 可测试性（测试覆盖不足）
- **证据**：静态确定 —— 5 个用例仅调用 10 个方法（`get`、`bfAdd`、`zcard`、`publish`、`sortStore`、`bitfieldOps`、`zrandmemberOne`、`lpopCount`、`hrandfieldCount`、`zrankWithScore`），覆盖 22 个分类接口中的 8 个；未触达 `ArrayCommand`、`ClusterCommand`、`ConnectionCommand`、`GeospatialCommand`、`HyperLogLogCommand`、`JsonCommand`、`ScriptingCommand`、`SearchCommand`、`ServerCommand`、`SetCommand`、`StreamCommand`、`TimeSeriesCommand`、`TransactionCommand`、`VectorSetCommand` 共 14 个组；仅 `unavailableThrowsWithNodeMessage:16` 断言 `e.message`，`:20-40` 与 `:57-66` 只计异常次数，未核对消息恰为 `peer`。
- **描述**：`UnavailableNodeCommand` 的契约是「614 个方法一律抛带 `host:port` 的 `UnavailableNodeException`」，现有测试只抽样 1.6% 方法、覆盖不到 1/3 组；若生成/同步出错（漏实现会被编译阻拦，但错抛类型、错消息、变体遗漏均可能漏检），无回归保护。
- **建议**：由生成器同步产出一份表驱动测试（参数模板覆盖全部 614 个方法或每接口至少 1 个 + 每个变体），统一断言抛 `UnavailableNodeException` 且 `message == peer`；保留现有针对节点消息/closed 语义的用例。

### [轻微] §1 死代码：`asIntFloatPairs`、`HashRing.nodeCount` 零引用，另有未使用 import 与仅测试使用的 `virtualNodeCount`

- **位置**：`f_redis/src/convert/convert.cj:383-393`（`asIntFloatPairs`）、`f_redis/src/ring/ring.cj:134-136`（`nodeCount`）、`f_redis/src/ring/keys.cj:18`（`import std.collection.ArrayList`）、`f_redis/src/convert/Convert_test.cj:5`（`HashMap`/`HashSet`）、`f_redis/src/ring/Ring_test.cj:3`（`ArrayList`）、`f_redis/src/ring/Keys_test.cj:5`（`ArrayList`）、`f_redis/src/ring/Aggregate_test.cj:4`（`HashMap`）；仅测试引用：`ring.cj:130-132`（`virtualNodeCount`，只在 `Ring_test.cj:47,83,90,105` 出现）
- **来源**：本次改动（均为分支新增）
- **判据**：review-checklist §1（`private` 全仓、`internal` 本包及子包、`protected` 见豁免规则；未使用 import）
- **证据**：静态确定 —— 全仓（排除 `target/`）搜索 `asIntFloatPairs` 仅 `convert.cj:383` 一处定义；搜索 `nodeCount` 仅 `ring.cj:134` 一处定义（含测试零命中）；4 个文件中对应标识符只出现在 import 行（逐词计数 = 1）。两者都是 `protected` 顶层/成员且不属于 `public open/abstract` 类的扩展点，按 §1 属死代码。`virtualNodeCount` 按 §1“非 public 符号仅测试使用”属**可见性建议**，不计死代码
- **建议**：删除 `asIntFloatPairs` 与 `nodeCount`、清理 4 个文件的未使用 import；`virtualNodeCount` 若只为测试保留，可改为 `internal` 测试辅助或保留并在测试中说明用途

### [轻微] §2 重复逻辑：浮点解析与 `resp3_decoder` 重复漂移；转换器的 2 元组校验 / 成对列表 / 映射列表多处同构

- **位置**：跨文件重复 `f_redis/src/convert/convert.cj:230-259` 与 `f_redis/src/resp/resp3_decoder.cj:143-186`（两套几乎逐行相同的 `parseFloat`/`parseF64`）；同文件重复 `convert.cj:334-358,420-436`（4 处 “cursor reply must have 2 elements”、`asCursorPairs` 与 `asOptStringString`/`asOptStringFloat` 的 2 元素检查）、`:370-393`（`asStringIntPairs` / `asIntFloatPairs` 成对循环）、`:262-295,463-469`（`asIntList`/`asBoolList`/`asFloatList`/`asOptStringList`/`asOptFloatList` 同构映射循环）
- **来源**：本次改动
- **判据**：review-checklist §2（只改类型名 / 近似重复且一块少了边界——`parseF64` 少了 `resp3_decoder` 的指数分支，正是第 1 条严重缺陷的根因）
- **证据**：静态确定 —— 两处浮点解析的“符号→整数部分→小数部分”逐行一致，仅 `resp3_decoder.cj:176-196` 多出指数段且不支持 `+`/尾部校验；其余重复骨架逐段展开可对齐。语义差异仅在错误文案（`"cursor reply must have 2 elements"` / `"pair reply must have 2 elements"` / `"LMPOP reply must have 2 elements"` / `"ZMPOP reply must have 2 elements"`）与元素类型，可用参数化 helper 保留文案差异
- **建议**：删掉两处手写数值解析，统一走 `Float64.tryParse`/`Int64.tryParse`（需处理 `inf`/`nan`）；`convert.cj` 内抽 `expectSize(reply, 2, label)` 与 `mapItems(reply, f)` 两个小 helper（不建议上泛型抽象层）；`asOptStringString`/`asOptStringFloat` 可合并为参数化转换器

### [轻微] 转换器注释与实现不符（`asBool`、`asCursorBytes`、`asStringList` / `asString` 不一致）

- **位置**：`f_redis/src/convert/convert.cj:88-103`（`asBool` 注释写“`OK`、1 为真”，实现 `ReplySimple` 是 `s.text != ""`，任何非空简单串（含 `"0"`/`"NO"`）都返回 true，且不支持 `ReplyBulk`，与 `asInt` 接受 bulk 数字不对称）；`convert.cj:351-358`（`asCursorBytes` 注释写“`BITPOS` 的游标+字节对形态”，实际调用点是 `single_client.cj:555` 的 `BF.SCANDUMP` 与 `:951` 的 `CF.SCANDUMP`）；`convert.cj:44-46` vs `:112-118`（`asString` 接受 `ReplyVerbatim`，`asStringList` 遇到 `ReplyVerbatim` 元素直接 `throw unexpected`）
- **来源**：本次改动
- **判据**：review-checklist §10（可读性 / 可维护性）、§11（语义与注释不符）
- **证据**：静态确定 —— 逐行对照注释与实现，并 grep 调用点确认
- **建议**：`asBool` 注释改为“任何非空简单串、非 0 整数、RESP3 true 为真”，或按注释收窄为 `OK` / 非 0；`asCursorBytes` 注释改为 `BF.SCANDUMP`/`CF.SCANDUMP`；`asStringList` 补 `ReplyVerbatim` 分支与 `asString` 对齐（若协议上可能出现）

### [轻微] 死代码：两个无调用者的 `protected` 转换函数与 `PendingReply.ok()` / `PendingReply.error()`

- **位置**：`f_redis/src/value/convert.cj:53-59`（`asStreamEntryOpt`）、`convert.cj:293-303`（`asStringIntMap`）、`f_redis/src/value/pending_reply.cj:39-42`（`error`）、`pending_reply.cj:44-47`（`ok`）；文档残留 `pending_reply.cj:27`
- **来源**：本次改动（分支新增文件）
- **判据**：review-checklist §1（顶层 `protected` 在本模块内无引用、非 `public open`/`public abstract` 且非 `sealed` 的类中 `protected` 成员无引用均为死代码）；§3/§14（`pending_reply.cj:27` 声称“本地失败值：不发命令，带原因返回”，但全仓无任何 `PendingReply.error(...)` 构造点）
- **证据**：静态确定 —— 全仓 `.cj` 搜索：`asStreamEntryOpt` 仅命中定义行 `convert.cj:54`；`asStringIntMap` 仅命中定义行 `convert.cj:294`（含测试无引用）；`PendingReply.ok` / `PendingReply.error` 仅命中各自定义行，注释里的 `PendingReply.error(msg)` 无对应调用；`PendingReply` 唯一构造方式是对服务端回复的 `PendingReply(r)`（`single_client.cj` 多处）。`PendingReply` 是 `public class`（非 `open`/`abstract`），这两个 `protected` 静态方法不构成外部扩展点。
- **建议**：删除这 4 个符号，或若 `asStreamEntryOpt`（单条目 XCLAIM 类回复）与 `asStringIntMap`（`PUBSUB NUMSUB` 用）本应接线的，补到调用方并补测试；同步修正 `pending_reply.cj:27` 的过期说明（或真正恢复本地失败值构造路径）。

### [轻微] 重复逻辑：扁平键值扫描与按键查找各存两份以上实现

- **位置**：`f_redis/src/value/convert.cj:266-279`（`asFlatMapList`）与 `:282-291`（`asFlatMap`）内部循环逐行同构；同形扁平扫描另见 `:294-303`（`asStringIntMap`）、`:367-383`（`asStreamInfo`）、`:413-427`（`asOptAclUser`）、`:187-199`（`asSearchResult` 字段段）、`:37-40`（`parseStreamEntry`）；按键首命中查找 `f_redis/src/value/search.cj:43-50`（`SearchDoc.field`）与 `f_redis/src/value/stream.cj:39-46`（`StreamEntry.field`）函数体逐行相同
- **来源**：本次改动（分支新增文件）
- **判据**：review-checklist §2（语义相同、换类型名 / 跨文件复制）
- **证据**：静态确定 —— 两处 `field(name)` 均为“遍历有序对，首个键相等返回 `Some(v)`，否则 `None`”，无语义差异；`asFlatMapList` 与 `asFlatMap` 仅差“外层逐个调用”，差异为 0；其余扁平扫描的**真实差异**是值转换（`lenientText` / `asInt` / `asStringList` / 专用分支）与奇数长度处理（部分抛、部分丢），可按“键值对迭代器 + 值转换回调”抽取，差异显式参数化。
- **建议**：在 `value` 包内抽 `private func flatPairs(items: ArrayList<Reply>, strict!: Bool)` 或键值遍历 helper；`field(name)` 可抽为公共 `findField(fields, name)`（或让 `SearchDoc`/`StreamEntry` 共用小函数）；不要为一次遍历引入泛型抽象。

### [轻微] `lenientText` / `lenientFloat` 漏掉 `ReplyBigNumber`（及 `lenientFloat` 漏掉 `ReplySimple`）

- **位置**：`f_redis/src/value/convert.cj:139-149`（`lenientText` 的 `case _ => return ""`）、`convert.cj:151-158`（`lenientFloat` 仅处理 `ReplyDouble`/`ReplyInteger`/`ReplyBulk`）；类型定义 `f_redis/src/resp/resp_types.cj:173-179`（`ReplyBigNumber` 携带 `text`）、`:163-170`（`ReplyVerbatim`）、`:90-100`（`ReplySimple`）
- **来源**：本次改动（`960e6bfb5` 等提交新增 convert）
- **判据**：review-checklist §11（边界遗漏）、§2（`lenientText` 与 `asString` 覆盖面对不齐：`asString` 认 `ReplySimple`/`ReplyVerbatim`/`ReplyBulk`，`lenientText` 认 `ReplyVerbatim`/`ReplyBulk` 等但漏 `ReplyBigNumber`）
- **证据**：静态确定 —— `lenientText(ReplyBigNumber("123..."))` 落入 `_` 返回 `""`，无日志无异常；`lenientFloat(ReplySimple("1.5"))` 返回 `None`。当前这些命令的回复通常不是 big number/simple 数字，故列轻微。
- **建议**：`lenientText` 增加 `case n: ReplyBigNumber => return n.text`；`lenientFloat` 对 `ReplySimple` 与 `ReplyBigNumber` 走 `Float64.tryParse`（或统一先 `lenientText` 再 `tryParse`，再对 `ReplyDouble` 直取）。

### [轻微] 解析器测试覆盖不足：多个转换函数与 `LuaValue` 错误形状无任何用例

- **位置**：`f_redis/src/value/Value_test.cj:9-207`（共 14 个用例）；未覆盖：`convert.cj:327-357`（`asStreamReads`）、`:360-386`（`asStreamInfo`）、`:389-398`（`asAutoClaim`）、`:402-430`（`asOptAclUser`）、`:433-443`（`asLatencyEvents`）、`:306-320`（`asOptGeoCoords`）、`:449-455`（`asStringLists`）、`:131-137`（`asClusterNodes`）、`:79-88`（`asTsSampleOpt`）；以及 `lua.cj:40-78` 的 `isArray()`/`boolean()`/`decimal()` 与错误形状调用
- **来源**：本次改动（测试文件新增）
- **判据**：review-checklist §10（可测试性 / 正确性回归保护）；本轮第 1 条 `isArray()` 缺陷即因无错形状用例而漏出
- **证据**：静态确定 —— `Value_test.cj` 仅 14 个 `@TestCase`，上述函数无对应调用；`isArray()` 全仓无测试引用（grep 仅命中定义 `lua.cj:40`）。
- **建议**：为每个 `asXxx` 至少补 1 条正常形状 + 1 条畸形/空值用例；重点补 `LuaValue.isArray()/str()` 对标量、空数组、map 的返回断言，以及 `XREAD` nil/RESP2/RESP3 三形态。

### [轻微][待确认] `raw()` 逃生口粒度不一致：`SearchDoc.raw()` 按分支得到字段数组或 id，`StreamRead.raw()` 每个条目返回整包回复

- **位置**：`f_redis/src/value/convert.cj:204`（`SearchDoc` 第 5 参传 `parts[i - 1]`）、`convert.cj:343,353`（每个 `StreamRead` 传整包 `reply`）；对照 `f_redis/src/value/cluster.cj:39`、`f_redis/src/value/geo.cj:38`、`f_redis/src/value/server.cj:48` 均传“该元素自身 reply”，`f_redis/doc/spec/f-redis-client/design.md:286` 仅约定 `raw()` 为逃生口、未规定粒度
- **来源**：本次改动（`40a82b772` 检索结果定型、`58a6e11cf` XREAD 定型）
- **判据**：review-checklist §11（语义与命名/契约不符，待确认）、§13（设计文档对 raw 粒度无规定）
- **证据**：待确认 —— 缺规格说明“raw 应取哪一层”；静态事实是：`SearchDoc.raw()` 在有字段分支得到字段数组、在 NOCONTENT 分支得到 id 单值，两种形状不可预期且都不含完整文档 `[id, fields]`；多流 `XREAD` 中每个 `StreamRead.raw()` 都返回整个回复而非本流 `[stream, entries]`。
- **建议**：统一为“该元素对应的原始 reply”（`SearchDoc` 取字段数组或合成 `[id, fields]`，`StreamRead` 取本流那一对），并在类型注释写明粒度。

### [轻微] 死代码与未使用符号：`MultiPool.nodes()`、不可达 `return None`、未使用 import、只写不读的 `isActive` 维护

- **位置**：
  - `f_redis/src/pool/multi_pool.cj:431-437`（包内 `func nodes()`：全仓 `.cj` 搜索仅命中定义行，无调用者）
  - `f_redis/src/pool/key_iterator.cj:120`（`next()` 的 `while (true)` 内所有出口均 `return`/`continue`，循环后的 `return None` 不可达；若仅用于满足编译器返回检查则保留）
  - `f_redis/src/pool/multi_pool.cj:27`（`import ... KeyPartition`，文件内无该符号引用）；`f_redis/src/pool/TestFakeRedis.cj:12`（导入 `HashMap` 未用）、`:16`（`import std.time.*` 未用）
  - `f_redis/src/pool/master_slave_pool.cj:333,339`（`switchActive` 对 `old.isActive`/`target.isActive` 的写入在构造后无任何读取方；getter `:34-40` 仅在构造校验 `:118` 用过；`hosts` 表构造后仅服务于这些只写状态；见 `:26` 注释“派生观测值”）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §1（非 public 无调用者 / 不可达语句 / 未使用 import / 读了不用/写而不用）、§11（语义与注释）
- **证据**：静态确定 —— `grep -rn --include='*.cj' "\.nodes()"` 全仓 0 命中；`KeyPartition` 在 `multi_pool.cj` 仅 import 行；`HashMap`/`Duration` 在 `TestFakeRedis.cj` 无使用；`isActive` 全仓引用仅本文件构造/初始化校验/两处赋值，无查询方（注意 `MasterSlave` 类本身被构造使用，不是死类型）。
- **建议**：删除 `MultiPool.nodes()` 与未用 import；`KeyIterator.next()` 若编译器不需要可去掉尾 `return None`；`switchActive` 的 `isActive` 更新要么删除（连同 `hosts` 只用于校验），要么提供读取它的诊断/查询入口，避免维护一份无人读取的“真源副本”。

### [轻微] 重复逻辑（一）：`MultiPool` 与 `MultiMasterSlavePool` 的拓扑开关、路由、排序、同节点校验与广播串行循环近乎逐行复制

- **位置**：
  - `markUnavailable` 状态机：`f_redis/src/pool/multi_pool.cj:143-182` 与 `f_redis/src/pool/multi_master_slave_pool.cj:111-151`（同样的 `closed` 检查、未知节点异常、幂等判断、`kickUnavailable` 摘环/留位、关闭/重建池）
  - `peerOf`：`multi_pool.cj:189-200` 与 `multi_master_slave_pool.cj:158-169`（同一 `routeSkippingStale` + `stale` 清环 + `"hash ring is empty"` 文案）
  - 插入排序：`multi_pool.cj:404-421`（`sortedNodes`）与 `multi_master_slave_pool.cj:172-189`（`sortedMasters`）逐行相同
  - `requireSameNode`：`multi_pool.cj:424-429` 与 `multi_master_slave_pool.cj:256-261` 相同
  - 串行广播循环与失败文本：`multi_pool.cj:312-343`（+`failureText:395-401`）与 `multi_master_slave_pool.cj:211-245`（内联拼 `parts`）；仅分隔符 `"; "` vs `", "`、`"node(s)"` vs `"shard(s)"` 与取池/归还有别
  - `keyIteratorByScan/ByKeys` 包装：`multi_pool.cj:287-303` 与 `multi_master_slave_pool.cj:192-208` 仅取池表达式不同
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §2（表现形式不同的重复逻辑 / 跨文件复制）；差异点核对：广播分隔符与文案、`kick` 容器键名、池级借还方法不同，属可参数化的细微差异
- **证据**：静态确定 —— 两侧函数体逐行对齐，除类型/变量名与上述文案外无行为差异；`markUnavailable` 的 `downNodes`/`downShards` 与 `pools`/`masters` 分支结构完全同构。
- **建议**：把拓扑开关与快照管理抽成模块内公共 helper（如 `TopologyState`/`ShardRegistry`，持有环、配置、down 集合、池表，提供 `markUnavailable`/`peerOf`/`sortedKeys`/`requireSameNode`）；广播公共模板 `broadcastSerial(order, borrow, release, label)` 参数化节点/分片文案；排序可直接用 `ArrayList.sort` 或共享一个 `sortedKeys(map)`。注意保留 `"; "`/`", "` 的现有错误文案变化需显式参数化并在测试断言。

### [轻微] 重复逻辑（二）：池构造参数块在 4 处复制，`ClientPool.blockingPool` 也复制了主池的 checker/creator/destroier 装配

- **位置**：
  - `f_redis/src/pool/master_slave_pool.cj:161-164`（`replicaPoolFor` 内联 `ClientPool.regular(cfg, initSize:..., checkOnReturning:...)`）与 `:276-282`（`buildPool` 相同参数列表）—— `replicaPoolFor` 完全可以直接调用 `buildPool(cfg)`
  - `f_redis/src/pool/multi_pool.cj:106-117`（`addNode` 内联）与 `:130-135`（`buildNodePool` 相同参数列表）
  - `f_redis/src/pool/multi_master_slave_pool.cj:78-84`（`addShard` 内联）与 `:103-108`（`buildShardPool`，仅多 `primaryUnavailable`；`addShard` 可调用 `buildShardPool` 后传 `primaryUnavailable: down` 或增加参数）
  - `f_redis/src/pool/client_pool.cj:64-79` 与 `:104-119`（两套 `Pool.builder()` 的 checker/creator/destroier/checkInterval 完全一致，仅 init/min/max/checkOnBorrowing/checkOnReturning 不同）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §2（同文件/跨文件参数块复制；近似重复易参数漂移：如主池与阻塞池的 `commandTimeout`、`checker` 若以后修正漏改一处会行为分叉）
- **证据**：静态确定 —— 上述每对调用参数逐项一致；`MultiMasterSlavePool.buildShardPool` 缺少 `primaryUnavailable` 参数是唯一语义差异（应显式参数化而不是复制）。
- **建议**：`replicaPoolFor` 调 `buildPool`；`addNode` 调 `buildNodePool`；`buildShardPool(master, slaves, primaryUnavailable!: Bool = false)` 并让 `addShard` 复用；`ClientPool` 内抽 `private static func buildPool(cfg, initSize, minSize, maxSize, checkOnCreation, checkOnBorrowing, checkOnReturning): Pool<SingleClient>` 供两处调用。

### [轻微] 重复逻辑（三）：`ClientPool` 的 `rawExecute`/`rawExecuteBytes` 与两组 `release*` 方法结构重复

- **位置**：`f_redis/src/pool/client_pool.cj:193-203` 与 `:206-216`（仅 `client.rawExecute` / `client.rawExecuteBytes` 一行不同，其余 borrow/try/release/catch/releaseAfterFailure/rethrow 逐行相同）；`:141-147` vs `:222-229`（`releaseBlocking` vs `release` 节点校对+关闭）、`:150-159` vs `:231-237` 与 `:250-255`（`releaseBlockingAfterFailure`/`releaseAfterFailure`/`releaseClientAfterFailure` 的 `!isAlive -> close -> giveBack` 三步重复）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §2（只改调用的重复逻辑；差异仅为调用哪条 `rawExecute` 与使用哪套池）
- **证据**：静态确定 —— 两个入口的异常/归还策略无差异（都应 `releaseClient`/`releaseClientAfterFailure`），可直接以内部 `withClient((SingleClient) -> Reply)` 收拢；`releaseBlockingAfterFailure` 与 `releaseClientAfterFailure` 判活关闭逻辑相同，仅目标池不同（阻塞池默认要归还检查，普通池默认不要，差异需保留但可参数化）。
- **建议**：`rawExecute`/`rawExecuteBytes` 抽私有 `executeWithClient((SingleClient) -> Reply)`；`release*` 抽出 `private func giveBackAfterFailure(pool, client)`，节点不符/关闭分支保持显式。

### [轻微] 注释/契约与实现漂移（4 处）

- **位置**：
  - `f_redis/src/pool/master_slave_pool.cj:53`：“读写路径：现阶段 active 是唯一可用节点（读分流见 design §14.4，尚未实现）”，但 `:202-261` 已实现完整读分流（`readFromReplicas`/`readonlyOnReplicas`、`doExecuteRead`/`doExecuteReadKeys`）
  - `f_redis/src/pool/multi_pool.cj:37` `BroadcastResult` 注释：“成功节点与失败明细…按节点字典序排列”，但并发模式 `:358-387` 下 `succeeded`/`failed` 是按线程完成顺序在锁内追加，并非字典序（仅串行模式是有序）
  - `f_redis/src/pool/multi_pool.cj:309-310` 注释：“`allowPartial = false`（默认）时…抛 `RedisErrorException`”，实现 `:340` 实际抛 `BroadcastException`（与 `RedisErrorException` 同为 `RedisException` 子类但类型不同，调用方按注释 catch 会漏）
  - `f_redis/src/pool/multi_pool.cj:345-349`：“不用 `Future`…只用 `AtomicInt64` + `sleep` 轮询”，实际 `:355-388` 使用 `SyncCounter` + `waitUntilZero`（`:347-349` 为旧方案残留）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §11（语义与注释不符）、§10（可读性/可维护性）
- **证据**：静态确定 —— 上述行与对应实现直接矛盾。
- **建议**：更新 `master_slave_pool.cj:53` 删除“尚未实现”；明确并发广播的结果顺序契约（改为文档说明“并发模式无序”或对快照按节点排序后返回）；把异常类型注释改为 `BroadcastException`；删除并发广播开头的轮询旧注释。

### [轻微] `ClientPool.regular` 默认 `borrowTimeout = Duration.Max` 实际被 `KeyPool.maxWaiting`（默认 30s）截断，契约含糊

- **位置**：`f_redis/src/pool/client_pool.cj:64-79`（builder 未调用 `setMaxWaiting`）、`:83-86`（默认 `borrowTimeout: Duration = Duration.Max`）、`:176-187`（`pool.get(timeout: borrowTimeout)`）；对照 `f_pool/src/pool.cj:37-38,89-92` 与 `f_pool/src/KeyPool.cj:264,269,764-765`（`timeout == Duration.Max` 时等待上限取 `maxWaiting`，默认 30s）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §11（契约与实现不符：注释/默认值暗示无限排队，实际 30s 后返回 `None` 并抛 “pool exhausted”）
- **证据**：静态确定 —— `ClientPool.regular` 传入 `borrowTimeout = Duration.Max`，`Pool.get` 在 `KeyPool.get` 中走 `limit = maxWaiting = 30s` 分支（`KeyPool.cj:764`），30s 后返回 `None`，`borrowRaw` 抛 `PoolExhaustedException`；`ClientPool` 没有暴露 `maxWaiting` 配置入口，调用方也无法区分“池不存在/超时/关闭”。
- **建议**：明确设计意图：若要真无限等待，builder 加 `.setMaxWaiting(Duration.Max)`；若 30s 是有意上限，则把 `borrowTimeout` 默认值/文档改为有限值并让异常消息带等待原因；补一个耗尽即失败/超时的单测验证。

### [轻微] 测试覆盖与健壮性：`KeyIterator` 去重与 `byKeys` 路径无直接测试、计时断言易抖、清理缺 `finally`

- **位置**：`f_redis/src/pool/KeyIterator_test.cj:52,72,91,106`（全部用 `KeyIterator(nodes, fake.scan, count:)` 旧构造，`key_iterator.cj:44-51` 强制 `dedup=false`，因此 `dedup=true` 的 `seen` 分支 `:112-117` 零覆盖；`KeyIterator.byScan`/`byKeys` 工厂与 `MultiPool`/`MultiMasterSlavePool.keyIteratorByKeys` 在本部分测试文件均未直接断言）、`f_redis/src/pool/Broadcast_test.cj` / `ClientPoolRegular_test.cj` 等多处失败即跳过 `p.xx.close()`/`fake.close()`/`server.close()`（如 `Broadcast_test.cj:57-59`、`ClientPoolRegular_test.cj:128-129` 在 `@Assert` 之后；断言失败时端口/后台线程遗留污染后续测试）、`f_redis/src/pool/ConcurrentBroadcast_test.cj:51-52`（`serialMs >= 500`、`concurrentMs < 400` 墙钟阈值在慢 CI/负载下易偶发失败）、`f_redis/src/pool/ClientPoolRegular_test.cj:100-109` 并发断言 `active` 在 `releaseClient` 之前 `fetchSub`（只能证明借出计数，不覆盖池归还窗口）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §10/§14（测试覆盖与可维护性；非功能缺陷）
- **证据**：静态确定 —— 上述测试代码路径均未调用产生新接口；`KeyIterator_test` 的 4 个用例全走 legacy 构造，`dedup` 恒为 `false`。
- **建议**：为 `KeyIterator.byScan(dedup: true)`（重复键去重）与 `byKeys` 补用例；测试资源清理统一 `try { ... } finally { close }`；并发广播用例改为“并发耗时 < 串行耗时 × 0.6”之类相对阈值或增大容忍度；并发借还用例把 `active.fetchSub` 移到 `releaseClient` 之后。

### [轻微] `TestFakeRedis` 的 `running` 为普通 `var` 跨线程读写，`close` 时 accept 线程异常未捕获且已接入连接不跟踪

- **位置**：`f_redis/src/pool/TestFakeRedis.cj:34`（`private var running = true`）、`:42-56`（accept 线程无 `try/catch`，`:47 server.accept()`）、`:155-158`（`close()` 直接写 `running=false` + `server.close()`，不关闭已 accept 的客户端、不 join 线程）、`:36`（`accepts` 默认 32）
- **来源**：本次改动（`git blame`：`9d33196606`；分支新增）
- **判据**：review-checklist §12.1（可见性 / 并发）、§11（资源释放不对称；虽为测试辅助但位于 `src/` 并被多个测试共享）
- **证据**：静态确定 —— `running` 非原子，accept 线程与 `close()` 无同步；`server.close()` 后阻塞中的 `accept()` 可能抛异常逃出 `spawn`（无人接收 Future，异常丢失/打印）；`close()` 只关监听 socket，不遍历关闭已建立连接，测试结束依赖对端先关；`accepts=32` 小于 `ClientPool.regular` 默认 `maxSize=64`，若测试用默认容量建池会卡在等待第 33 条连接。
- **建议**：`running` 改 `AtomicBool`；accept 循环包 `try/catch` 并在关闭时正常退出；记录已 accept 的 `TcpSocket` 在 `close()` 统一关闭；`accepts` 默认调大或文档标明上限。

### [轻微] 可见性建议：仅测试使用的包内/受保护入口（按 §1 不算死代码，单独列出）

- **位置**：`f_redis/src/pool/multi_pool.cj:119`（`removeNode` 仅 `MultiPoolTopology_test.cj:44` 调用）、`f_redis/src/pool/multi_master_slave_pool.cj:92,248`（`removeShard`/`switchActiveOf` 仅测试调用）、`f_redis/src/pool/key_iterator.cj:44-51`（`protected init` 仅 `KeyIterator_test.cj` 调用且强制 `dedup=false`）、`f_redis/src/pool/key_iterator.cj:124`（公开 `nodeIndex()` 仓内 0 引用，属对外 API 不判死代码）、`f_redis/src/pool/TestFakeRedis.cj:28`（`public` 测试辅助类位于 `src/`，仓内只被测试引用，属对外可达 API 不判死代码）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §1 硬原则一/可见性建议（对外可达 public 不算死代码；仅测试使用的非 public 符号可提收窄建议）
- **证据**：静态确定 —— `grep -rn --include='*.cj'` 全仓搜索：`removeNode`/`removeShard`/`switchActiveOf` 仅定义 + 对应 `*_test.cj` 命中；`KeyIterator(nodes, scan...)` 仅 `KeyIterator_test.cj` 4 处；`nodeIndex` 仅定义；`TestFakeRedis` 仅测试引用（测试辅助类也可考虑移入测试目录/改为 `internal`，但属契约决策）。
- **建议**：在用户确认无外部依赖后，把测试专用成员收窄为包内/测试可见或移入测试辅助文件；`nodeIndex()` 若作为对外统计 API 保留则补文档与用例，`TestFakeRedis` 明确标注对外契约或被测试专用替代。

### [轻微] 死代码与未用符号：`MultiKeyExec_test.cj` 未用 import 与未读局部变量，`MultiPool_test.cj` 未读计数变量

- **位置**：
  - `f_redis/src/pool/MultiKeyExec_test.cj:6`（`import ... {MergeMode, partitionByNode}` 的 `partitionByNode` 无引用）、`:9`（`import std.sync.*` 无任何同步类型使用）
  - `f_redis/src/pool/MultiKeyExec_test.cj:51,89`（`let (mp, ports, s1, s2) = twoNodes(script)` 中 `ports` 后续从未读取；`twoNodes` 返回该 `ArrayList<UInt16>` 仅为无用）
  - `f_redis/src/pool/MultiPool_test.cj:47,85`（`let (mp, s1, s2, c1, c2) = twoNodes()` 中 `c1`/`c2` 未读，仅 `everyNodeCanBeReached` 使用）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §1（未使用 `import`、读了不用/赋值不用）
- **证据**：静态确定 —— `grep -nE "partitionByNode" MultiKeyExec_test.cj` 仅命中 import 行；`MultiKeyExec_test.cj` 无 `Atomic*`/`Thread`/`SyncCounter` 等 `std.sync` 符号；`ports`/`c1`/`c2` 在对应函数体内无第二次出现（`MultiPool_test.cj:47-57`、`:85-97`）。
- **建议**：删 `partitionByNode` 与未用 import；`twoNodes` 去掉无用的 `ports` 返回值或直接用 `_` 解构；不需要计数的用例用 `_` 接 `c1`/`c2`。

### [轻微] 重复逻辑：测试辅助函数/键搜索循环/异步采集模板多处逐字或近似重复

- **位置**：
  - `handlerFor` 逐字相同：`f_redis/src/pool/MultiMasterSlavePool_test.cj:14-26` 与 `f_redis/src/pool/MultiPoolCommand_test.cj:12-24`（HELLO/PING/GET/else 四分支与字面量完全一致）
  - `serve` 近乎相同：`f_redis/src/pool/MasterSlavePool_test.cj:13-29` 与 `f_redis/src/pool/MultiPool_test.cj:14-30`（仅 `accepted` 计数参数差异），`MultiKeyExec_test.cj:16-31` 为同构变体；均与 `TestFakeRedis` 的职责重叠
  - 键选择嵌套循环逐字相同：`MultiKeyExec_test.cj:53-66` 与 `:90-103`；同构实现另有 `MultiPoolCommand_test.cj:38-46`、`MultiPoolTopology_test.cj:69-74,138-145,170-177`、`MultiPoolUnavailable_test.cj:21-31`（`pickKeys`）、`MultiMasterSlavePool_test.cj:28-36`（`firstKeyFor`）、`MultiMasterSlavePool_test.cj:106-113`
  - “spawn + `AtomicReference<Box<String>>` + `sleep` 轮询”模板 3 处：`MasterSlaveReadSplit_test.cj:47-53`、`MultiMasterSlavePool_test.cj:64-72`、`MultiMasterSlavePool_test.cj:169-176`
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §2（跨文件复制 / 只改类型名 / 字面量复制；差异点核对：仅 `tag`、前缀、索引上限、超时轮数不同；测试准备代码属于该节误报边界，故仅列轻微可维护性）
- **证据**：静态确定 —— 两侧函数体逐行对齐，`handlerFor` 与两处键搜索循环为字节级重复；漂移风险已出现（3 处采集模板轮询上限/间隔不一致：`60×20ms` vs `100×10ms`）。
- **建议**：在 `TestFakeRedis` 同目录提供轻量测试辅助（如 `handlerByTag(tag)`、`findKeyOn(pool, peer, prefix)`、`collectFromThread(timeout, { => pool.get(k) })`），或在 `TestFakeRedis.cj` 内增加 `TestFakeRedis.byCommand(map)`；键搜索与异步采集收敛为一份，超时/间隔参数化。

### [轻微] 断言偏弱 / 名实不符 / 异常断言过宽：多条用例无法测出其声称的回归

- **位置**：
  - `f_redis/src/pool/MasterSlavePool_test.cj:81-91`（`switchingToCurrentIsIdempotent`：池以 `initSize: 0, minSize: 0` 构造，断言仅比较 `activeNode()` 字符串；即便实现每次重建池/关旧池，active 字符串不变且 0 连接无可见副作用也能通过；未验证“未重建池/未新建连接/未清状态”）
  - `f_redis/src/pool/MultiPool_test.cj:84-97`（`closeClosesAllNodes`：`c1`/`c2` 未使用，未断言任何节点连接/池被关闭，只断言 `isClosed()` 与新 `borrow` 抛错——`close()` 只置标志也能通过）
  - `f_redis/src/pool/MultiPoolTopology_test.cj:128-156,159-187`（函数名 `...SkippedAndPruned`，但只断言路由跳过 stale 后 `peerOf`/`get` 可用，未断言“pruned”发生：环上 stale vkey/条目是否清掉、后续是否不再残留）
  - `f_redis/src/pool/MultiKeyExec_test.cj:48-84,87-113`（两节点返回完全相同的 `v` / `:1`：MGET 的 `ConcatOrdered` 顺序无法被验证（两个值相同）、DEL 的 Sum=2 无法区分“两节点各 1”与“单节点结果被重复累加”；未断言只有目标节点被访问/各一次）
  - `f_redis/src/pool/MultiPoolUnavailable_test.cj:127-130`（注释承诺“新线程读仍分流到从”，实际只做同线程 `set`+`get`（读己之写走主））
  - 异常断言过宽：`f_redis/src/pool/MasterSlavePool_test.cj:69-75`、`MultiMasterSlavePool_test.cj:90-96`（`keylessCommandThrows` 只断言 `Exception` 布尔、无类型/文案）、`MultiPoolUnavailable_test.cj:78-84`（设计 §18.3 承诺命中关闭节点的命令抛 `PoolExhaustedException`/`UnavailableNodeException`，这里 `catch (e: Exception)` 任意异常都通过）、`MultiPoolCommand_test.cj:66-78` 仅查文案未查 `RedisErrorException`
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §10（测试有效性）、§11（规格/设计契约与测试断言口径）、§14（承诺源 vs 断言覆盖）
- **证据**：静态确定 —— 上述断言与实现可能返回的多种结果同值/同型；`master_slave_pool.cj:325-327` 的幂等 `return` 若被删除，`activeNode()` 仍返回同一 key 字符串（`active.store(Box(key))`），用例仍通过；`master_slave_pool.cj:245-247` 明确抛 `UnavailableNodeException`、`multi_pool.cj:239` 关闭路径抛 `PoolExhaustedException`。
- **建议**：幂等用例改为 `initSize: 1` 并断言 `accepted` 不增（或同一池对象无新连接）；`closeClosesAllNodes` 断言节点侧连接读到 EOF/`c1/c2` 不再增长；stale 用例补断言环/表状态（例如 `mp.peerOf` 后 stale 已清、或后续重复路由结果稳定）；`MultiKeyExec_test` 每节点返回不同 tag（`A`/`B`）并断言 `["A","B"]` 顺序与总和唯一来源；MultiMasterSlave 恢复后补“新线程读命中从节点”断言；异常断言改为具体类型（`RedisErrorException` / `PoolExhaustedException` / `UnavailableNodeException`）并校验关键文案。

### [轻微] 白盒访问池内部表：测试直接读写 `masters`/`pools` 并绕过锁修改，钉死内部实现形态

- **位置**：
  - `f_redis/src/pool/MultiMasterSlavePool_test.cj:167,185`（`pool.masters[peerA].markUnavailable(...)`，与公开 `MultiMasterSlavePool.markUnavailable` 语义不同，只能用内部表触达“主不可用读降级从”）
  - `f_redis/src/pool/MultiPoolTopology_test.cj:148-149`（`let poolA = mp.pools[peerA]; mp.pools.remove(peerA)` 直接无锁改内部 `HashMap`）、`:179-180`（`let shardA = mp.masters[peerA]; mp.masters.remove(peerA)`）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §10（设计合理性：可测试性/封装）、§12.2（测试绕过 `mutex` 修改拓扑表）；对照 part10 对 `MultiPool`/`MultiMasterSlavePool` 拓扑状态并发问题的快照化建议
- **证据**：静态确定 —— `multi_pool.cj:63`（`let pools = HashMap...`）、`multi_master_slave_pool.cj:32`（`let masters = ...`）为包内可见普通 `HashMap`；`markUnavailable`/`peerOf` 均在 `mutex` 内访问它们，而测试在单线程下直接 `remove`，无任何锁。当前测试无并发线程访问该表（仅池自身维护线程操作各自的 `ClientPool`），暂无数据竞争，但一旦按 part10 建议把拓扑改为不可变快照或为字段加私有封装，这些测试会失去编译/访问能力。
- **建议**：为“模拟 stale 环条目/表项”提供包内测试钩子（如 `func removePoolForTest(peer)` 或构造 `internals` 可见性），或改用公开的 `removeNode`/`removeShard` 语义 + 可注入的 ring 测试接口；`MultiMasterSlavePool_test` 的主不可用降级改走公开 API（若公开 `markUnavailable` 的 shard 级语义确为设计 §18.3 所定，则应补充“分片级不可用 vs 分片内主不可用”的公开入口并在用例中区分）。

### [轻微] 测试清理普遍缺 `try/finally`：断言失败即泄漏假服务器/后台线程

- **位置**：9 个文件全部采用“断言在前、`close()` 在函数末尾”的写法，例如 `f_redis/src/pool/MasterSlavePool_test.cj:58-60`、`MasterSlaveReadSplit_test.cj:54-56,103-105,125-128`、`MultiKeyExec_test.cj:81-83,110-112`、`MultiMasterSlavePool_test.cj:74-77,98-100,144-146,187-190`、`MultiPoolCommand_test.cj:52-54,76-78`、`MultiPoolTopology_test.cj:49-51,90-92,122-124,152-155,183-186`、`MultiPoolUnavailable_test.cj:59-61,88-90,130-133`、`MultiPool_test.cj:54-56,78-80,95-96`
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §11（异常路径资源释放不对称）、§10（可维护性/测试健壮性；与 part10 对 8 个测试文件的同类意见一致）
- **证据**：静态确定 —— `@Assert` 失败抛断言异常后，后续 `pool.close()`/`fake.close()`/`server.close()` 均不执行；`TestFakeRedis` 与 `serve` 的 accept 循环在 `spawn` 中阻塞于 `server.accept()`（`TestFakeRedis.cj:42-56`、`MasterSlavePool_test.cj:18-27`），端口由 OS 随机分配后不复用且空转线程/失效池维护线程（每 `ClientPool` 由 `KeyPool` 起巡检/创建线程，`f_pool/src/KeyPool.cj:374-397`）留在进程内，可能拖慢或挂住后续用例。
- **建议**：统一用 `try { ... } finally { pool.close(); fake.close() }` 或在测试文件内提供 `withPool(...)` 辅助；断言改用能带清理的封装。同时 assert 失败时输出上下文（节点 tag、端口）。

### [轻微] 异步结果采集用 `AtomicReference<Box<String>>` + 空串判完成：超时与“返回 None”不可区分，超时后仍在运行的线程无收尾

- **位置**：`f_redis/src/pool/MasterSlaveReadSplit_test.cj:47-53`、`MultiMasterSlavePool_test.cj:64-72`、`MultiMasterSlavePool_test.cj:169-176`（另 `MasterSlaveReadSplit_test.cj:143-169` 的并发用例无起始栅栏）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §12.1（异步语义：超时任务继续跑、异常被吞）、§10（测试可诊断性）
- **证据**：静态确定 —— 采集值以 `""` 表示未完成；若 `pool.get(k)` 返回 `None`，线程以 `""` 写入后主循环空转到超时（1s/1.2s），最终 `@Assert("R", "")` 报“期望 R 实际空串”，无法区分“读返回 None”与“线程未执行/抛异常”；`spawn` 的 `Future` 未保存，线程内异常丢失；超时后主线程立刻 `pool.close()`/`master.close()`，仍在运行的子线程可能在已关闭池上报错。`concurrentReadsLazilyBuildReplicaWithinBudget`（`MasterSlaveReadSplit_test.cj:145-158`）4 个线程无启动栅栏且每个只发 3 次快速 `get`，难以保证同时进入 `replicaPoolFor` 的竞态窗口，`replica.accepted <= 2` 断言对并发建池路径的信号偏弱。
- **建议**：改为 `AtomicReference<Option<String>>`（或 `AtomicReference<?Exception>`）区分未完成/空结果/异常；超时 `@Fail("timeout waiting ...")`；等待子线程结束后再关闭池；并发懒建用例加起始同步（`SyncCounter` 或 `AtomicBoolean` 栅栏）并统计首次同时借用窗口。

### [轻微] `MultiPool_test.twoNodes` 配置不自洽：`maxSize: 1` 搭配默认 `initSize/minSize = 5`

- **位置**：`f_redis/src/pool/MultiPool_test.cj:41`（`MultiPool(configs, maxSize: 1, commandTimeout: Some(1 * Duration.second))`）、`:76` 注释“每个节点池预热 5 条（ClientPool.regular 默认）”
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §11（语义与注释不符/边界）、§10（测试配置可读性）
- **证据**：静态确定 —— `MultiPool.init` 签名 `initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64`（`multi_pool.cj:82-87`），此处未传 `initSize/minSize`，形成 `minSize(5) > maxSize(1)`；`Pool` 构建层不校验该组合（`f_pool/src/pool.cj:47-60,116-135` 直接透传），`KeyPool` 按 `initSize=5` 排创建任务、按 `minSize=5` 巡检补足，而 `maxSize=1` 是上限——测试的行为依赖实现对该非法组合的未定义处理（且 `serveCounted(..., 8, c)` 的 accept 配额会被 5 条预热连接与重建消耗）。同批其余用例均显式传 `initSize: 1, minSize: 1`。
- **建议**：改为 `MultiPool(configs, initSize: 1, minSize: 1, maxSize: 1, commandTimeout: ...)`（或若有意测默认预热，则 `maxSize` 至少 5 并调整 `serveCounted` 配额与注释一致），并同步修正 `:76` 注释。

### [轻微] 覆盖缺口：读分流/不可用恢复/拓扑/合并的若干路径在本部分无用例；`SyncCounterConcurrency_test` 未覆盖 f_redis 代码

- **位置**（均为“本部分 9 个文件内无用例”，不排除其他子轮文件覆盖）：
  - `MasterSlavePool` 分支：`readFromReplicas: false`（`master_slave_pool.cj:206-208`）、`readonlyOnReplicas: true`（`:230-232`）、主从 `borrowBlocking`/`releaseBlocking`/`releaseBlockingAfterFailure`（`:383-408`）、`markUnavailable` 传未知/非 active 节点抛 `RedisErrorException`（`:298-300`）、`primaryUnavailable()` getter（`:309-311`）、主不可用且所有从都失败时抛 `UnavailableNodeException`（`:245-247`）
  - `MultiMasterSlavePool`：`kickUnavailable: true` 的摘环与恢复重建分片池（`MultiPoolUnavailable_test.cj:104-105` 只测了 `kickUnavailable: false`；`MultiPool` 侧 true/false 都测了，见 `:45,74`）、`unavailableShards` 初始不可用分片构造（`multi_master_slave_pool.cj:46,77-87`）、`addShard` 重复主忽略（`:73-76`）
  - `MultiPool.executeMultiKey`：本部分仅覆盖“2 键跨 2 节点”的 MGET/DEL（`MultiKeyExec_test.cj:48-113`），未覆盖同节点多键（不打散）、单键、空 `keys`、重复键、其它 `MergeMode`、节点不可用/关闭时的失败路径，也未断言只访问目标节点
  - `MultiPoolTopology_test.cj:44-48,117-121` 只断言路由与读取结果，未验证 `removeNode`/`removeShard` 会关闭被摘节点的池/连接
  - `f_redis/src/pool/SyncCounterConcurrency_test.cj:14-49` 全文件只验证 `std.sync.SyncCounter`（`counterReachesZeroUnderHighConcurrency`、`waitReturnsOnlyAfterAllWorkersFinish`），不覆盖 `f_redis` 任何代码；它属于对标准库能力的验证性用例，放在模块 `src/` 会随库产物发布，且断言依赖 `SyncCounter` 当前语义（若作设计依据建议移入测试目录并注明来源）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §14（功能完备性与覆盖；承诺来源为 design.md §18.3 T9.4b/T9.4c 与 tasks.md T5.3b/T9.4c 验收条目）、§10（测试充分性）
- **证据**：静态确定 —— `grep -nE "readonlyOnReplicas|readFromReplicas|borrowBlocking|releaseBlockingAfterFailure|primaryUnavailable|kickUnavailable: true|unavailableShards" f_redis/src/pool/*_test.cj` 在这些 9 个文件中无命中；`SyncCounterConcurrency_test.cj` 无任何 `f_redis` 符号引用。
- **建议**：按 design §18.3 / tasks.md T9.4b-c 的验收句补最小用例：`readonlyOnReplicas` 断言首次读从发 `READONLY`、`readFromReplicas:false` 读只打主、主从阻塞/事务在 `primaryUnavailable` 下抛 `UnavailableNodeException`（已有 blpop，补事务/阻塞归还路径）、`MultiMasterSlavePool` `kickUnavailable:true` 摘环/恢复；`executeMultiKey` 用不同 tag 节点覆盖同节点/单键/空键/跨节点失败；明确 `SyncCounterConcurrency_test` 的归属（移出 `src/pool` 或注释声明为设计验证用例）。

### [轻微] 借还 / 异常归还模板在多个池命令文件逐字重复

- **位置**：`src/pool/client_pool_command.cj:43-53` 与 `src/pool/master_slave_pool_command.cj:43-53`（`doExecuteBlocking` 完全一致）；同类模板还重复在 `src/pool/client_pool_command.cj:30-40`、`src/pool/client_pool.cj:193-203,206-216`、`src/pool/master_slave_pool_command.cj:28-40`
- **来源**：本次改动（blame：`:30-53` 为 `d7631c04e7` / `37f65d5695` / `a10d1a8900`）
- **判据**：review-checklist §2（重复逻辑：跨文件复制 / 只改接收方法名）
- **证据**：静态确定 —— 各段均为 `let (node, client) = borrow... / try { body; release; return } catch { releaseAfterFailure; throw }` 的同一序列，差异仅为 borrow/release 方法名；未来修正异常归还顺序或补 `finally` 时需同时改 6 处，容易漂移
- **建议**：在 `f_redis.pool` 内抽一个共享泛型辅助（如 `withBorrowed<T>(borrow, release, releaseAfterFailure, body)`），`ClientPool` / `MasterSlavePool` 的普通与阻塞路径统一调用

### [轻微] 生成器展开的公开具名参数命名失真 / 编号后缀，调用方难以理解

- **位置**：`src/pool/client_pool_command.cj:243`（`bfInfo`：`capacityCapcaity`/`sIZE`/`fILTERS`/`iTEMS`/`eXPANSION`）、`:403`（`cfInsert`：`capacity`/`capacity2`）、`:647`（`cmsMerge`：`weights`/`weights2`）、`:2019`（`tsAdd`：`bLOCK`/`bLOCK2`/`fIRST2`…）、`:2067`（`tsMrange`：`count`/`count2`、`min`/`min2`）
- **来源**：本次改动（blame：`d7631c04e7` 等）
- **判据**：review-checklist §10（可读性 / API 设计）
- **证据**：静态确定 —— 具名参数按语法分支机械展开后加 `2/3/4` 后缀，大小写混杂；仓颉调用具名参数需精确名字（README:54 也提示默认参数需按接口签名显式写出），如 `cfInsert` 的 `capacity: Bool` 与 `capacity2: ?Int64` 无法从名字区分语义，`bLOCK: ?Duration` 与协议含义相反（见上条）
- **建议**：在生成器按协议角色命名（如 `duplicatePolicyToken`、`duplicatePolicyBlock`、`onDuplicateBlock` 等），或在接口注释标明每个编号对应的协议选项组

### [轻微] 借还 / 异常归还模板重复：`doExecuteMaster` 与 `execMaster` 逐字相同

- **位置**：`src/pool/master_slave_pool_command.cj:30-40`（`doExecuteMaster`）与 `src/pool/master_slave_pool.cj:264-274`（`execMaster`）实现完全相同；`:43-53`（`doExecuteBlocking`）复用同一 `borrow → try { body; release; return } catch { releaseAfterFailure; throw }` 骨架
- **来源**：本次改动（blame：`:30-40` 为 `37f65d5695`；`execMaster` 为 `a1afaba531`；`:43-53` 为 `a10d1a8900`）
- **判据**：review-checklist §2（重复逻辑：跨文件复制 / 只改函数名）
- **证据**：静态确定 —— 两函数逐行同构（`let (node, client) = borrow()`、`try/body/release/return`、`catch/releaseAfterFailure/throw`），仅函数名与所在文件不同；`doExecuteBlocking` 同骨架只换 `borrowBlocking/releaseBlocking/releaseBlockingAfterFailure`。后续若修异常归还顺序、补 `finally` 或补失败时的写标记，需同时改两处，易漂移
- **建议**：把 `execMaster` 提升为包内可见（或把 `doExecuteMaster`/`doExecuteBlocking` 移入 `master_slave_pool.cj`），命令委派文件直接复用；必要时用统一模板辅助封装三类借还路径

### [轻微] `MultiPool.keys` 重复实现 `KeyIterator` 的跨节点遍历，且用 `ArrayList.contains` 做 O(N²) 去重

- **位置**：`f_redis/src/pool/multi_pool_command.cj:1390-1399`（`:1395 if (!__out.contains(__k)) { __out.add(__k) }`）；对照 `f_redis/src/pool/multi_pool.cj:299-303`（`keyIteratorByKeys(pattern, dedup)`，内部用 `HashSet` 去重，`key_iterator.cj:112-117`）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §2（跨函数重复实现，语义相同：逐节点 `KEYS pattern` + 跨节点去重）、§6.4（热点集合反复 `contains` 每次 O(n)）
- **证据**：静态确定 —— 两处输入都是 `pattern`、输出都是跨节点键列表、副作用都是对每个子池发 `KEYS`；差异只有去重容器（`KeyIterator.seen: HashSet` vs `ArrayList.contains`）与顺序。假设总键数 N、单节点 k=N/n，`contains` 总比较次数 ≈ N²/2：N=10 万时约 5×10⁹ 次字符串比较，比 `HashSet` 的 O(N) 高若干数量级；N 小于千级时差异可忽略（**未提供大 keyspace 实测数据，耗时不作为结论**，已列入待验证假设）。另外 `multi_master_slave_pool_command.cj:1709-1717` 也复制了这一份 `contains` 写法。
- **建议**：`keys(pattern)` 直接复用 `keyIteratorByKeys(pattern, dedup: true)` 耗尽迭代器收集为 `ArrayList<String>`（或至少改 `HashSet<String>` 去重），去掉 `pools[__n]` 二次查表（见上一条）；`MultiMasterSlavePool.keys` 同步修改。

### [轻微] 死代码：`doExecuteBlockingKeyed` 无调用者；`UnavailableNodeException` 未使用 import

- **位置**：`f_redis/src/pool/multi_pool_command.cj:48-58`（`private func doExecuteBlockingKeyed`：全文件仅定义处 1 次命中，本文件 10 个阻塞命令 `:357-417` 全部走 `doExecuteBlockingOn`；全仓搜索同样 0 调用者）；`:20`（`import fountain::f_redis.exception.UnavailableNodeException`，文件内仅 import 行命中）
- **来源**：本次改动（blame `a10d1a890` 引入 `doExecuteBlockingKeyed`，后续 `7d3902ff6` 把所有阻塞命令切到 `doExecuteBlockingOn` 后遗留）
- **判据**：review-checklist §1（`private` 符号无调用者；未使用的 import）
- **证据**：静态确定 —— `grep doExecuteBlockingKeyed` 仅命中 `multi_pool_command.cj:48`；`UnavailableNodeException` 仅命中 `:20`；`HashSet` 在 `:1932`（`smembers` 返回类型）有使用，`JsonValue`/`HashMap`/`ArrayList`/`RedisErrorException`/`SingleClient` 均有使用，不判。
- **建议**：删除 `doExecuteBlockingKeyed` 与 `UnavailableNodeException` import；若保留单键阻塞入口，至少改由 `doExecuteBlockingOn(peerOf(key), body)` 委托以免两份借还代码继续漂移（`multi_pool.cj:228` 注释已写明阻塞命令统一走 `requireSameNode` + 已定位节点借出）。

### [轻微] 重复逻辑：多键同节点/同分片校验模板逐字复制（MultiPool 36+15+10 处、MultiMasterSlavePool 约 51 处），且每次多一次全键数组拷贝

- **位置**：
  - `f_redis/src/pool/multi_pool_command.cj` 36 处「`let __allKeys = ArrayList<String>()` → `for (__k in keys) { __allKeys.add(__k) }` →（8 处再 `__allKeys.add(destination/destkey)`）→ `requireSameNode(__allKeys.toArray())` → `doExecuteOn`」完全同形（如 `:314-318`、`:777-780`、`:1536-1539`、`:1828-1831`、`:1897-1901`、`:2443-2446`、`:2488-2494`、`:2587-2593`）；15 处 `requireSameNode([source, destination])` 两键模板（`:358, 363, 389, 394, 760, 1438, 1455, 1460, 1722, 1727, 1760, 1941, 2488, 2493`）；10 处阻塞命令同一模板（`:367-417`）；辅助函数 `:48-58` 与 `:61-71`
  - `f_redis/src/pool/multi_master_slave_pool_command.cj` 51 处同形「`__allKeys` → `requireSameNode(__allKeys.toArray())` → `doExecuteOn`/`doExecuteBlockingOn`」（如 `:376-379`、`:431-434`、`:888-891`、`:917-919`、`:971-973`、`:1256-1259`、`:1629-1631`、`:1756-1759`、`:1898-1900`、`:2267-2270`、`:3279-3282`），差异只是随后多一行 `masters[__peer].markWriteKey(...)`；辅助函数 `:30-68`
- **来源**：本次改动（分支新增；blame `2db8f8022`/`a10d1a890`/`2c1aff1f8` 等）
- **判据**：review-checklist §2（字面量/控制流复制的重复逻辑；多处只改被调命令名）
- **证据**：静态确定 —— 36 处 `__allKeys` 块与 36 处 `for (__k in keys) { __allKeys.add(__k) }` 数量一致；每处都先全量拷贝 `keys` 再 `.toArray()` 拼成第三份数组传给 `requireSameNode`（对 `keys` 本身无追加的 28 处，`requireSameNode(keys)` 即可）；MultiMasterSlavePool 51 处逐一核对；重复代码是漏检（`pfmerge`/`cmsMerge`/`sortStore` 漏校验）的直接温床
- **描述**：两文件多键同节点/分片校验模板高度复制，且每次命令额外分配 `ArrayList`+全键拷贝+`toArray()` 新数组；维护时易遗漏个别命令导致校验漂移
- **建议**：抽 `private func sameNodePeer(keys: Array<String>, extra!: Array<String> = []): String` 与 `doExecuteSameNode<T>(keys, extra!, body)`（阻塞版同理）统一两文件；两键命令传 `extra: [dest]`，`keys` 原样传入避免拷贝；保留 `CrossSlotException` 文案与 `__allKeys` 写入顺序（先 `keys` 后 `destination`）。

### [轻微] `keys()` 重复实现 `KeyIterator` 的跨分片遍历，且用 `ArrayList.contains` 做 O(N²) 去重

- **位置**：`f_redis/src/pool/multi_master_slave_pool_command.cj:1709-1717`（`:1713 if (!__out.contains(__k)) { __out.add(__k) }`）；对照 `multi_master_slave_pool.cj:204-208`（`keyIteratorByKeys(pattern, dedup)`，内部 `HashSet` 去重）与 `key_iterator.cj:112-117`
- **来源**：本次改动（blame `:1710-1716` 为 `4a17abd75`）
- **判据**：review-checklist §2（跨函数重复实现：逐分片 `KEYS` + 去重）、§6.4（集合反复 `contains` 每次 O(n)）
- **证据**：静态确定（复杂度；耗时为待测假设）—— 两处输入都是 `pattern`、输出都是跨分片键列表；差异仅去重容器与顺序。总匹配键数 N 时 `contains` 比较次数 O(N²)；N=10 万时约 5×10⁹ 次字符串比较（未提供大 keyspace 实测数据，耗时不作结论，见待验证假设 #2）。
- **建议**：`keys(pattern)` 直接复用 `keyIteratorByKeys(pattern, dedup: true)` 收集结果（同时获得 `sortedMasters` 快照），或至少用 `HashSet<String>` 去重。

### [轻微] 死代码：未使用的私有辅助函数与未使用 import

- **位置**：`f_redis/src/pool/multi_master_slave_pool_command.cj:30-32`（`private func doExecuteKeyed`，全文仅定义 1 处命中；所有单键命令均内联 `peerOf(key) + doExecuteOn`）；`:57-59`（`private func doExecuteBlockingKeyed`，全文仅定义 1 处命中；10 个阻塞命令均直接 `requireSameNode + doExecuteBlockingOn`）；`:20`（`import fountain::f_redis.exception.UnavailableNodeException`，文件内仅 import 行 1 次命中）
- **来源**：本次改动（分支新增；blame `:30`/`:57`/`:20` 为 `2db8f8022`）
- **判据**：review-checklist §1（`private` 符号全仓/全文无调用者；未使用的 import）
- **证据**：静态确定 —— `grep -n "doExecuteKeyed\|doExecuteBlockingKeyed"` 各只命中定义行；`grep -c UnavailableNodeException` = 1；其余 import（`HashSet` 用于 `smembers:2391`、`JsonValue` 26 处、`HashMap`/`ArrayList`/`RedisErrorException`/`SingleClient`）均有使用，不判。
- **建议**：删除两个未调用私有函数与 `UnavailableNodeException` import；若保留单键入口，让 `doExecuteKeyed` 委托 `doExecuteOn(peerOf(key), body)` 并统一被 183 处写命令使用，避免再出现 `doExecuteBlockingKeyed` 式的漂移残留。

### [轻微] #20 死代码与未使用导入

- **位置**：`f_redis/src/resp/resp.cj:85-87`（`Resp.peerName()`，全仓搜索仅定义处，0 引用；`Resp` 为 `protected` 类，其 `protected` 成员不享豁免 → 死代码）；`f_redis/src/resp/resp_types.cj:39-41`（`RespProtocol.!=`，全仓 0 引用；`RespProtocol` 为 `protected enum`，其 `public` 成员对外不可达 → 死代码）；`f_redis/src/resp/normalize.cj:35`（`case "CONFIG GET"`，生产调用方 `single_client.cj:1558-1600` 全部 `dispatch("CONFIG", ["GET", ...])`，该分支仅 `Normalize_test.cj:68` 直接调用命中）；`f_redis/src/resp/subscription.cj:16`（`import ...RedisErrorException` 未使用）
- **来源**：本次改动
- **判据**：review-checklist §1（无调用者 / 对外不可达 public 成员 / 未使用 import）
- **证据**：静态确定 —— 上述搜索范围：`peerName`、`RespProtocol` 操作符全仓搜索；`CONFIG GET` 对 `src` 全部 `dispatch(`/`execute(` 调用核对；import 在 `subscription.cj` 内无任何引用
- **建议**：删除 `peerName`、`RespProtocol.!=` 与未使用 import；`normalizeReply` 的 CONFIG 归一要么按真实命令名 `"CONFIG"` + args 首项 `"GET"` 处理，要么删掉该分支（`asFlatMap` 已兼容两种形状）。注：仅被测试引用的 `Resp.protocol()`、`pipeline()`、`onPush()`、`droppedPushCount()`、`PushFrame.items`、`ReplyBigNumber.text` 按硬原则不判死代码，仅作可见性建议（可考虑收窄或补生产接线）

### [轻微] #21 重复逻辑：两套解码器与两套订阅实现大段复制

- **位置**：`f_redis/src/resp/resp2_decoder.cj:35-64,90-129` 与 `f_redis/src/resp/resp3_decoder.cj:29-56,102-140`（`feed`/`next`/`compact`/`readLine`/`slice`/`parseNumber` vs `parseInteger` 逐行同义，连错误文案 `invalid integer in RESP frame` 都相同）；`resp2_decoder.cj:131-142` 与 `resp3_decoder.cj:225-232`（body 读取）；`subscription.cj:123-146` 与 `multi_subscription.cj:65-88`（同一套 1ms 轮询 + `remove(at: 0)` + `DateTime.now()` 超时判断）；`subscription.cj:82-100` 与 `102-120`（unsubscribe/punsubscribe 循环同义）；`resp.cj:90-117,157-167,200-217`（4 处写命令路径重复且已漂移，见写失败发现）；`normalize.cj:56-73` 与 `85-106`（扁平数组两两配对循环）
- **来源**：本次改动
- **判据**：review-checklist §2（表现形式不同的重复逻辑 / 跨文件复制）
- **证据**：静态确定 —— 函数体摘要逐一比对：输入→输出→副作用一致，差异仅在类名/字段名或错误文案位置；订阅 `next` 的超时轮询逻辑完全同构；写路径重复已导致 `pipeline` 漏掉异常包装、`submit`/`execute` 漏掉 `socket.close`
- **建议**：把解码器公共部分（缓冲/行读取/十进制解析/compact）抽到同包基类或 helper（`RespDecoderBase`）；订阅超时等待与队列出队抽公共等待函数或改用 `ArrayDeque` + 条件/原子；写命令路径统一到一个 `writeFrame` helper；`asMap`/`asPairs` 共用配对 helper

### [轻微] #22 `hasWithScores` 扫描全部参数，key 恰为 `WITHSCORES` 时误判

- **位置**：`f_redis/src/resp/normalize.cj:47-54`（遍历整个 `args`，含 `args[0]` 的 key）
- **来源**：本次改动
- **判据**：review-checklist §11（边界）
- **证据**：静态确定 —— `SingleClient.zrange("WITHSCORES", "0", "-1")` 未传 `withscores` 时 `args` 含 key `"WITHSCORES"`，`hasWithScores` 返回 true，结果被 `asPairs` 折成嵌套对，随后 `asStringList` 抛错；`ZRANGE` 的 key 是任意用户字符串，可触发
- **建议**：只检查选项区（例如从固定参数位置之后开始，或对 ZRANGE 只认最后一个/尾部选项），不要扫描 key/start/stop

### [轻微] #23 编码器命令名校验与注释不符（未拒绝所有控制字符）

- **位置**：`f_redis/src/resp/encoder.cj:61-66`（注释“不得含空白或控制字符”，实际只检查 32/9/10/13）
- **来源**：本次改动
- **判据**：review-checklist §11（语义与注释不符）、§10
- **证据**：静态确定 —— 命令名含 `\0`、`\x01`、`\x1b` 等控制字符会通过校验并被编码发送，与服务端/注释约定不一致
- **建议**：按字节范围拒绝所有 `b < 0x20 || b == 0x7f`（或明确只允许可见 ASCII/特定字符集），使实现与注释一致

### [轻微] #24 订阅超时使用墙上时钟且 `toMilliseconds` 截断

- **位置**：`f_redis/src/resp/subscription.cj:124,138,143`、`f_redis/src/resp/multi_subscription.cj:66,80,85`
- **来源**：本次改动
- **判据**：review-checklist §11（边界/时间语义）
- **证据**：静态确定 —— `DateTime.now()` 受系统时钟回拨影响（回拨会延长等待，前跳会提前超时）；`d.toMilliseconds()` 对 <1ms 的超时截断为 0，`next(timeout: Some(500us))` 首次循环即判定超时返回 `None`（即使队列为空也不等待）；`d.toMilliseconds()` 对负值同理
- **建议**：改用 `MonoTime.now()` 单调时钟；超时比较用纳秒/`Duration` 直接比较，不截断到毫秒

### [轻微] #26 `ReplyBigNumber` 解析后无任何转换出口，`text` 仅测试读取

- **位置**：`f_redis/src/resp/resp_types.cj:173-179`（`ReplyBigNumber.text`）、`resp3_decoder.cj:68`（构造）；`convert.cj:32-100` 的 `asString`/`asInt`/`asFloat`/`asBool` 无 `ReplyBigNumber` 分支（`typeName` 仅用于报错）
- **来源**：本次改动
- **判据**：review-checklist §14.1（只做了一半）/ §1（仅测试使用）
- **证据**：静态确定 —— RESP3 `(` 大整数帧能被解码成 `ReplyBigNumber`，但任何 `as*` 转换都会抛 `expected string/integer/..., got big number`；生产代码无读取 `text` 的路径（仅 `Resp3Decoder_test.cj:76-82`）
- **建议**：要么在 `asString`/`asInt` 等补 `ReplyBigNumber` 支持（按文本处理），要么明确不支持并在解码时给出清晰错误；至少统一测试与生产的使用面

### [轻微] #27 文档/README 与实现漂移：订阅关闭顺序、PubSubMessage 形态、公开方法未进 README

- **位置**：`f_redis/src/resp/subscription.cj:163-189`（`close()` 写退订后立即 `resp.close()`，未按 docs/04-连接池设计.md:197 读退订确认）；`subscription.cj:19-31`（`PubSubMessage` 为 class、`payload: String`，与 docs/04:202-216 的 struct/`Array<Byte>`/`PubSubKind` 不一致）；`subscription.cj:70,82,102,153` 与 `multi_subscription.cj:58` 的 `psubscribe`/`unsubscribe`/`punsubscribe`/`isStopped` 未在 README.md:60-70 示例/能力表出现
- **来源**：本次改动
- **判据**：review-checklist §13（文档与实现不一致）、§14.2（公开 API 未文档化）
- **证据**：静态确定 —— 对比文档行号与源码行号即可确认；`README.md`/`README_en.md` 订阅示例只演示 `subscribe`/`next`/`close`，`PubSubMessage` 字段（`kind`/`channel`/`payload`/`pattern`）与 `isStopped` 无说明
- **建议**：二选一统一 docs/04 与实现（若 `payload` 要保持 `String` 则同步改文档并注明非二进制安全；若按文档则应改 `Array<Byte>`）；README 补订阅公开方法表与 `PubSubMessage` 字段说明

### [轻微] 解码器 / 归一化 / 编码器非主路径分支未覆盖

- **位置**：`f_redis/src/resp/Resp3Decoder_test.cj:16-27`、`:64-85`、`:88-99`、`:188-200`；`f_redis/src/resp/Resp2Decoder_test.cj:9-13`；`f_redis/src/resp/Normalize_test.cj:41-156`；`f_redis/src/resp/Encoder_test.cj:52-85`；`f_redis/src/resp/Timeout_test.cj:53-66`
- **来源**：本次改动
- **判据**：review-checklist §10 / 测试覆盖缺口
- **证据**：静态确定（逐一对照被测实现分支）：`Resp3Decoder.parseFloat` 仅测 `,1.5`，负号 / `+` / 指数 / 非法 double 未测；`parseBool` 非法文本、`parseVerbatim` 长度≤4 或负值、`parseBlobError` 负长度、`parseAggregate` 对 `%`/`~`/`>` 的负长度、`parseAttribute` 属性后无帧均无用例。`Resp2Decoder.parseNumber` 非法字符 / 空数字未测。`Normalize` 的命令名大小写（`toAsciiUpper`）、小写 `withscores`、`SINTER`/`SUNION`/`SDIFF`、`ZREVRANGE`/`ZRANGEBYSCORE`/`ZREVRANGEBYSCORE`、空数组 `asPairs` 未测。`encodeCommand` 的 `maxBulk` 边界（等于允许 / 超 1 拒绝）及 `\t`/`\n`/`\r` 控制字符只测了空格；`encodeCommandBytes` 的 `maxBulk` 未测。`Timeout` 未测 `timeout: Some(Duration.Zero)` 走 `readReply` 的分支。
- **描述**：这些分支是协议解析与参数校验的边界，当前用例只覆盖典型 happy path，边界回退（如非法数字直接抛错、异常长度返回 Null）缺乏验收。
- **建议**：按分支补齐小粒度用例；对非法输入断言具体异常类型与消息，对负长度断言返回 `ReplyNull`。

### [轻微] 多处断言只验形状/数量或 `message.size > 0`，不验内容与关键参数

- **位置**：`Normalize_test.cj:46,59,70,81,92,103,135`；`Handshake_test.cj:26-29,85,119,131,144`；`Encoder_test.cj:63,73,83`；`Resp3Decoder_test.cj:78,92,160-163`；`Resp2Decoder_test.cj:140-151,155-160`；`Resp3Decoder_test.cj:188-199`；`PushDispatch_test.cj:37,49,65-70`；`ConnectTimeout_test.cj:40-42`；`RespSocket_test.cj:48-58`；`Timeout_test.cj:69-74`；`RespTypes_test.cj:39-41`
- **来源**：本次改动
- **判据**：review-checklist §10 正确性 / 断言有效性
- **证据**：静态确定 —— 举例：`HGETALL` 只验 `pairs.size == 2` 不验键值配对；`Handshake_test` 用 `contains(args, "AUTH"/"SETNAME"/"cli")` 不验顺序，也未断言 `"u"`/`"p"` 是否一起传给 HELLO（漏传 password 仍通过）；异常用例普遍只断言 `e.message.size > 0`；`verbatim` 只验长度 4 不验 `"helo"`；属性只验 key 不验 value；分片/双帧用例只验 Some/None 不验内容；`ConnectTimeout_test` 只设 2s 上界、无耗时下界，也未校验异常消息/来源；`wrongPasswordFailsAndCloses` 只验抛错，未验证用例名承诺的 “closes” 与错误文案；`noTimeoutStillWorks` 只验类型不验 `"OK"`；`protocolHasTwoValues` 只断言两枚举值不等。
- **描述**：这些断言允许“返回正确类型但内容/顺序/参数错误”的实现通过，降低测试的回归捕获能力。
- **建议**：对具体值、顺序、错误消息与连接关闭副作用做精确断言（如 `@Assert("ERR bad", e.message)`、`connectTimeout` 断言 `elapsed >= 150ms` 且消息含 peer 或超时语义、用服务端读端 EOF 验证 close）。

### [轻微] `Subscription_test.cj:124` 重复断言，`pmessage` 的 channel 未校验

- **位置**：`f_redis/src/resp/Subscription_test.cj:120`、`:124-125`
- **来源**：本次改动
- **判据**：review-checklist §10 断言有效性 / 复制粘贴残留
- **证据**：静态确定 —— 第 120 行已断言 `"hi" == m2.payload`，第 124 行再次断言 `m2.payload == "hi"`，而 `pmessage` 只校验了 `kind`、`pattern`、`payload`，未校验 `m3.channel == "ch"`。
- **描述**：疑似复制粘贴错误，重复断言无增量价值且漏掉 `pmessage` 频道字段。
- **建议**：将第 124 行改为断言 `m3.channel == "ch"`。

### [轻微] `MultiSubscription_test.cj:130-136` 第二次 `BaseException` 断言冗余恒真

- **位置**：`f_redis/src/resp/MultiSubscription_test.cj:130-136`
- **来源**：本次改动
- **判据**：review-checklist §1 恒真分支 / 断言有效性
- **证据**：静态确定 —— `RedisErrorException <: RedisException <: BaseException`（`exception.cj:15,29`），第一次已捕获到 `RedisErrorException` 且校验消息，第二次构造必然同样抛出并落入 `BaseException`，`baseHit` 恒为 `true`。
- **描述**：重复构造与断言不增加任何契约验证，只增加socket/线程开销与噪音。
- **建议**：删除第二次构造，或改为断言第一次捕获异常的继承链/具体类型（如 `e is RedisErrorException`）。

### [轻微] 假服务端按单次 `read()` 整包匹配命令，未处理 TCP 拆包/粘包

- **位置**：`f_redis/src/resp/MultiSubscription_test.cj:24-40`；`f_redis/src/resp/Subscription_test.cj:23-36`、`:60-73`
- **来源**：本次改动
- **判据**：review-checklist §11 边界 / 脆弱测试
- **证据**：静态确定 —— `Mini`、`MiniPeer`、`RecordingPeer` 均 `let req = String.fromUtf8(buf[0..n]); if (req.contains("HELLO"/"PING"/"SUBSCRIBE"))`，没有按 `\r\n` 累积缓存；若一次命令被 TCP 拆成两次 `read`（或两条命令合并到一次 `read`），`contains` 会失配，导致不回复、握手超时或命令漏记。
- **描述**：在回环小报文下通常一次到达，但 TCP 不保证消息边界；负载高时可能出现用例偶发超时/断言失败。
- **建议**：在假服务端维护字节缓冲，按完整 RESP 命令边界（或用被测解码器/按 `*N`/`\r\n`）切分后再匹配。

### [轻微] 断言失败路径未关闭假服务端/监听 socket，`spawn` 线程残留

- **位置**：`ConnectTimeout_test.cj:30-43`；`Pipeline_test.cj:33-52`；`PushDispatch_test.cj:30-41`；`RespSocket_test.cj:31-35`、`:40-44`、`:48-58`、`:64-74`；`Timeout_test.cj:40-50`、`:55-65`、`:70-75`；`Subscription_test.cj:110-127`、`:133-145`、`:150-158`、`:163-179`；`MultiSubscription_test.cj:73-92`、`:96-114`
- **来源**：本次改动
- **判据**：review-checklist §11 资源不对称
- **证据**：静态确定 —— `let (server, port) = serve(...)` 后仅在用例末尾顺序调用 `server.close()`；中途任何 `@Assert`/`@Fail` 抛出都会跳过关闭，`spawn` 中阻塞在 `accept()` 或 `read()` 的线程与监听 socket 不会释放。
- **描述**：正常通过时无泄漏，但失败用例会遗留线程与 FD；同进程执行后续用例时可能累积资源或干扰（尤其阻塞在 accept 的线程）。
- **建议**：使用 `try { ... } finally { server.close() ... }` 或统一用测试 fixture 管理假服务端生命周期。

### [轻微] `Normalize_test.cj:21-23` 私有函数 `argv2` 无调用者

- **位置**：`f_redis/src/resp/Normalize_test.cj:21-23`
- **来源**：本次改动
- **判据**：review-checklist §1 死代码（`private` 符号无引用）
- **证据**：静态确定 —— 全文件（及本包 `*_test.cj`）检索 `argv2` 仅命中定义行 `:21`，其余 `argv`/`argv3`/`argv4` 均有调用。
- **描述**：未使用的测试辅助函数。
- **建议**：删除，或在需要双参数用例时使用。

### [轻微] 测试辅助 `serve` 的 `holdOpen=false` 分支从未被调用（死分支）

- **位置**：`f_redis/src/resp/MultiSubscription_test.cj:53`、`:61-65`；`f_redis/src/resp/Subscription_test.cj:86`、`:94-99`
- **来源**：本次改动
- **判据**：review-checklist §1 死代码（恒不成立分支 / 未使用形参语义）
- **证据**：静态确定 —— 两处 `serve(script, holdOpen!: Bool = true)` 的调用点分别仅 `MultiSubscription_test.cj:73,75` 与 `Subscription_test.cj:110,133`，全部省略 `holdOpen`，因此 `if (holdOpen)` 恒真，`holdOpen=false` 的“写完即断”分支与注释不可达。
- **描述**：死分支与冗余形参，易误导读者以为对端断线场景复用了该分支（实际用了 `MiniPeer`）。
- **建议**：删除 `holdOpen` 形参及不可达注释，或补一个 `holdOpen: false` 用例真正覆盖该路径。

### [轻微] 死代码：多主分支恒假判断与测试辅助类的只写字段

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:480-486`；`f_redis/src/sentinel/SentinelClient_test.cj:582`、`:690`（另 `:556` `gets` 只增不读）
- **来源**：本次改动
- **判据**：review-checklist §1 死代码（恒假分支、只写不读字段）
- **证据**：静态确定 —— `shardTuples` 只在 `masterOk || reachable.size > 0` 时加入（`:454`），故 `only[1].size == 0` 成立时该分片必是 `masterOk == true`、不在 `unreachableMasters` 中，`:481` 的 `if (unreachableMasters.contains(only[0].peer()))` 恒假，其内 `MasterSlavePool(... primaryUnavailable: true)` 分支不可达。测试辅助类 `MultiMasterSentinel.port` 仅由用例赋值（`:483`）、`handle()` 从未读取；`ConfigProbeNode.port` 仅赋值（`:386`）、`handle()` 从未读取；`TagNode.gets` 只在 `handle` 中自增，从未被断言/读取。
- **描述**：不可达分支误导维护者以为多主单分片已处理“主不可用”路径；测试辅助字段制造已覆盖假象。
- **建议**：删除不可达分支并按第 3 条与 `activeAddr` 问题补真正失联主分片处理；删除或实际使用测试辅助字段（如断言 `port`/`gets` 或在 `handle` 中使用）。

### [轻微] 重复逻辑：三个构造器字段初始化与单/多主发现探测模板复制

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:81-96`、`:109-126`、`:142-161`（构造器）；`:344-416` 与 `:419-464`（发现/探测）；另 `:816-821` 与 `f_redis/src/cluster/cluster_client.cj:183-185`（范围外）
- **来源**：本次改动
- **判据**：review-checklist §2 重复逻辑（语义相同的参数默认值与字段赋值、发现/探测模板复制）
- **证据**：静态确定 —— 三个 `public init` 都逐行重复 `sentinelConfigs/masterName(s)/timeout/initSize/.../connectControl()` 赋值；`buildSingleShard` 与 `buildMultiShard` 逐段重复 `masterAddrOf` → `replicasOf` → 过滤 `rk != peer` → 逐节点 `ClientPool.probe` → 拼 `topologySignature`，差异只是单主/多主循环与池选择。跨文件 `parsePort` 与 `cluster_client.parseNode` 同样以 `Int64.tryParse` 后直接 `UInt16(v)` 解析端口（错误消息不同）。
- **描述**：新增配置字段/拓扑规则需同步改 3 个构造器与两套发现路径，容易漂移（例如 `debounceWindow` 只在构造器有而门面未传，见范围外提示）。
- **建议**：构造器收敛为私有主 `init` 由三个公开构造器委托；抽取发现/探测辅助（发现结果 + 可达节点探测 + 签名生成）；端口解析抽到模块内辅助函数并统一范围校验与 `RedisErrorException` 文案。

### [轻微] `parsePort` 未校验 `UInt16` 范围，畸形端口泄漏 `OverflowException`

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:816-821`、调用点 `:239`、`:837`
- **来源**：本次改动
- **判据**：review-checklist §11 边界校验 / 错误类型契约
- **证据**：静态确定 —— `case Some(v) => return UInt16(v)` 未检查 `0 <= v <= 65535`；语言文档默认整数溢出策略为 `throwing`（`cangjie_docs/.../Appendix/compile_options.md:235`、`integer.md:130`），Sentinel 返回 `"70000"`/`"-1"` 时抛 `OverflowException` 而非 `RedisErrorException`；返回 `"0"` 则被上层当作“无主地址”（`buildSingleShard:359`）抛 `RedisErrorException` 语义也不一致（`masterAddr()` 对端口 0 不校验，直接返回 `("host",0)`）。
- **描述**：公开 API `masterAddr()`/`replicas()` 遇到畸形端口会抛出非约定的运行时溢出异常；`masterAddr()` 也可能返回端口 0 的假地址，调用方按 `RedisErrorException` 捕获会漏掉。
- **建议**：`parsePort` 判断 `v <= 0 || v > 65535` 时抛 `RedisErrorException("invalid port in sentinel reply: " + text)`；`masterAddrOf`/`masterAddr` 按文档统一拒绝空 host 或 0 端口。

### [轻微] 测试覆盖缺口：连接超时继承、多主降级/手动开关与多主 `syncMaster` 无断言

- **位置**：`f_redis/src/sentinel/SentinelClient_test.cj:381-405`、`:468-522`（缺少的用例）
- **来源**：本次改动
- **判据**：review-checklist §10 可测试性 / §11 回归保护
- **证据**：静态确定 —— 用例注释写“Sentinel 数据节点配置继承（认证/DB/名称/连接超时）”，但 `ConfigProbeNode` 未记录 `connectTimeout`，断言只覆盖 `selectedDb` 与 `helloArgs`（`:399-401`）；无用例覆盖多主部分主不可达（第 3 条）、多主降级到单 `ClientPool` 的 `markUnavailable`（第 7 条）、`syncMaster()` 多主拓扑未变返回 `false` 且不重建池（第 4 条）、以及控制面超时（第 2 条）。`TagNode.gets` 未断言。
- **描述**：上述缺陷路径均未被现有用例约束，修复后缺少回归保护。
- **建议**：为 `ConfigProbeNode` 记录并断言 `connectTimeout`/AUTH 参数；补多主失联分片（`kickUnavailable` 两种值）、多主单分片手动开关、多主 `syncMaster` 幂等与 `listener` 与 `close` 并发用例。

### [轻微] 死代码：`isClosed()`/`close()` 中恒真类型判断与不可达 `return false`

- **位置**：`f_redis/src/sentinel/static_sentinel_client.cj:67-72`、`:74-78`
- **来源**：本次改动（blame `2c1aff1f8`）
- **判据**：review-checklist §1 死代码（恒真分支 / 不可达语句）
- **证据**：静态确定 —— `Command` 定义即 `public interface Command <: Resource & ...`（`f_redis/src/command/command.cj:24`），而 `inner` 的静态类型是 `Command`（`:36`）；因此 `if (let r: Resource <- inner)` 恒成立，`:71` 的 `return false` 不可达，`close()` 中 `:75` 的同一判断也恒真；`Resource` 类型测试无任何运行时收益
- **描述**：两处防御性类型测试实际是死分支，误导读者以为存在不实现 `Resource` 的 `Command`；关闭语义本身正确（转发到内层池的 `close()`/`isClosed()`）
- **建议**：直接改为 `return inner.isClosed()` 与 `inner.close()`；若确需保留对非 `Resource` 的兼容，应把 `inner` 字段类型放宽并在文档写明（当前类型系统下不可能发生）

### [轻微] `isUnavailable` 与 `markUnavailable` 对非 `UnavailableSwitch` 内层的退化语义不一致

- **位置**：`f_redis/src/sentinel/static_sentinel_client.cj:38`、`:52-58`、`:60-65`
- **来源**：本次改动（blame `2c1aff1f8`）
- **判据**：review-checklist §11 契约与实现不符 / §10 设计合理性（错误处理不一致）
- **证据**：静态确定 —— 公开构造器 `public init(inner: Command)` 只要求 `Command`；`markUnavailable` 在 `inner` 不实现 `UnavailableSwitch` 时抛 `RedisErrorException("static sentinel topology does not support markUnavailable")`（`:57`），而 `isUnavailable` 在同样条件下静默返回 `false`（`:64`），调用方无法区分"节点可用"与"该包装不支持开关"
- **描述**：`StaticSentinelClient` 自身声明实现 `UnavailableSwitch`，但传入门面四类池以外（未实现 `UnavailableSwitch`）的自定义 `Command` 时，一个方法抛错、另一个方法假装节点可用；当前 `facade.cj:222/229/249/259` 构造的四种池均实现 `UnavailableSwitch`（`ClientPool`/`MasterSlavePool`/`MultiPool`/`MultiMasterSlavePool`），故现有主路径不受影响，仅影响直接调用公开构造器的下游使用者
- **建议**：将构造器收紧为 `init(inner: Command & UnavailableSwitch)`（四个既有池均满足），或把 `inner` 的 `UnavailableSwitch` 视图在构造期缓存并统一两条路径的失败策略（`isUnavailable` 同样抛 `RedisErrorException`，或文档明确"不支持时返回 false"）；同时该收紧可顺带删除 `isUnavailable` 的 `false` 退化分支

## 优化可行性方案

> 不是缺陷，是“还能更好”；共 19 条（堆内存 8 / CPU 11）。全部无改前基线，均标注 `无基线（待验证，不进 tasks）`，不计入缺陷统计。

### [堆内存] 消除命令参数构造中的临时 ArrayList 与 `toArray()` 副本

- **现状**：每个 `public` 包装方法都创建 `ArrayList<String>()`，逐项 `add`，再 `a.toArray()` 做一次数组拷贝；典型 1~8 个参数的 GET/SET/HSET 等每次调用产生 1 个 `ArrayList` + 内部数组扩容 + 1 个 `Array` 副本（每调用约 2 份参数存储瞬时存在，生命周期至 `dispatch` 返回）。19 个容器兜底方法（`acl:94`、`backup:402`、`client:954`、`cluster:1137`、`command:1490`、`config:1555`、`debug:1612`、`function:2438`、`hotkeys:2941`、`latency:3437`、`memory:3650`、`module:3732`、`object:3844`、`pubsub:4004`、`script:4230`、`slowlog:4465`、`xgroup:5697`、`xinfo:5775` 等）还把 `args` 完整复制进新 `ArrayList` 后再 `toArray()`，共两次复制。
- **方案**：容器方法直接 `dispatch("<CMD>", args, false)`（与 `rawExecute:81` 一致）；其余方法用 `ArrayList<String>(capacity)` 预分配或直接构造定长 `Array<String>`（仓颉 `Array` 字面量/构造后逐位赋值）；`elem(String)` 身份调用直接内联传参。
- **预期**：单条命令参数构造的分配对象数由 2+ 个降为 1 个（直接构造 Array）或 0 个（容器透传），减少瞬时堆占用与 GC 触发频率（具体字节数与触发率需实测，无基线不宣称百分比）。
- **代价**：需调整生成器模板并回归所有 607 个方法的参数编码（可用现有 fake server argv 断言覆盖）；直接传 `args` 时需确认 `Resp.execute`/`encodeCommand` 不修改入参（只读遍历）。
- **验证**：同环境 `cjpm bench -O2` 对照（单命令 1e6 次、并发 8 线程）记录耗时中位数/离散度，并用 `getAllocatedHeapSize()` / RSS 与 `cjprof heap` 记录每次调用的分配量。
- **证据状态**：`无基线（待验证，不进 tasks）`

### [CPU] 减少每次命令的分配/拷贝与字符串临时对象

- **现状**：同上，每次方法调用固定经历 `ArrayList` 构造、多次 `add`、`toArray()` 拷贝与 `dispatch` 间接层；`elem(Int64)`/`elem(Float64)` 每次 `toString` 分配字符串；`elem(Duration)` 用 `while` 拼接补零（最多 2 次临时 String）。调用频次高时这些是纯客户端固定开销，但无 profile 证明其占比。
- **方案**：在生成层合并为一次性构造 `Array<String>`（预算容量），内联 `dispatch` 到各方法或保留薄封装；`elem(Duration)` 改用格式化一次生成；对高频无参数命令（`ping` 等）避免创建空 `ArrayList` 后 `toArray()`，直接传空数组常量。
- **预期**：降低单命令客户端 CPU 与分配；具体收益需在真实命令分布下测。
- **代价**：生成器改动与全量回归；过度内联可能增大生成代码体积。
- **验证**：`cjprof record/report` 看 `elem`/`ArrayList.toArray`/`dispatch` 的 self time 占比（需输入规模与并发度），`cjpm bench -O2` 对照同机器中位数；先证明热点再投入。
- **证据状态**：`无基线（待验证，不进 tasks）`

### [堆内存] `MasterSlaves.replicas` 在门面构造路径重复整表复制

- **现状**：`MasterSlaves.replicas`（`f_redis/src/facade/facade.cj:35-43`）每次访问都新建 `ArrayList` 并逐项复制；`sentinel(shards)` 对每个 shard 最多访问 3 次（`:221` 取 size、`:229`/`:257` 取 toArray、`:239` 判 hasReplica），`multiMasterSlave`（`:134`）与 `cluster(shards)` 也各取一次。仅发生在建池（构造期），规模 = shard 数 × 副本数。
- **方案**：`MasterSlaves` 增加包内只读访问 `func replicaCount(): Int64` 与 `func replicaArray(): Array<EndpointConfig>`（复制一次），门面 5 处改用它；对外 `replicas` prop 保持防御性副本语义不变。
- **预期**：单次 `Redis.sentinel`/`multiMasterSlave` 构造的副本列表元素复制次数从最多 3×shards 降到 1×shards。
- **代价**：新增两个包内方法，外部 API 与语义不变；额外代码极少。
- **验证**：以 1000 shards × 2 replicas 调 `Redis.sentinel(shards)`，`getAllocatedHeapSize()` 前后差 + 分配次数埋点；结合真实初始化频次判断是否值得改。
- **证据状态**：无基线（待验证，不进 tasks）

### [CPU] 槽计算与重定向解析路径的逐键临时数组/ArrayList 分配

- **现状**：`slotOf(key)` 每次调用经 `hashTagOf`（`crc16.cj:35-55`）先 `key.toArray()` 复制 UTF-8 字节，命中 hash tag 时再 `ArrayList<Byte>()` 逐字节 `add` 后 `toArray()` 再复制一次；`slotOfKeys`（`cluster_client.cj:315-326`）对多键命令逐键重复计算；`splitBy`（`cluster_client.cj:365-379`）每次 MOVED/ASK/节点解析都复制字节并逐段生成 `ArrayList`。高频请求中 `slotOf` 每命令至少一次，属于每次路由的固定分配，但**无 profile / 分配量基线**
- **方案**：不改语义的前提下：1）`hashTagOf` 直接用字符串/字节索引定位 `{`、`}`，只对 tag 切片一次（或直接向 `Crc16.xmodem` 提供起止偏移/字节区间，避免中间 `ArrayList<Byte>`）；2）`slotOfKeys` 内重复键去重或直接在调用处传键数组；3）`splitBy` 用 `split`/单次扫描返回切片计数，或仅对 MOVED/ASK 报文用轻量解析（只取前 3 段）
- **预期**：减少每请求堆分配次数与短命 `ArrayList`/数组对象数；具体降幅需 `cjprof heap` 与 `cjpm bench` 对照，未实测不给出百分比
- **代价**：需调整 `hashTagOf`/`crc16` 内部实现或新增内部偏移版 CRC 接口；`hashTagOf` 返回 `Array<Byte>` 是公开 API，改签名有兼容影响（保留原函数、新增内部快路径）
- **验证**：`cjpm bench -O2` 同环境对照 100k 次 `slotOf`（含/不含 tag、长键、非 ASCII）中位耗时与 `getAllocatedHeapSize()`；真实路由压测以 `cjprof record` 看 `slotOf/hashTagOf` 自耗时与分配占比
- **证据状态**：`无基线（待验证，不进 tasks）`

### [堆内存] 缩短槽刷新与节点地址解析的临时对象生命周期

- **现状**：`refreshSlotsFrom` 每次刷新为每个种子构造 `Resp` 并解析回复为 `ClusterSlot` 列表（`convert.cj:111-128`），`applySlotsLocked` 再构造 `nextReplicas`、`nextTable` 与 `gone` 列表；`SlotTable.fromRanges` 内用 `ArrayList<(Int64,Int64,String)>` 插入排序（`slot_table.cj:50-90`），`SlotTable.single/fromSlots` 各自分配 3 个 `ArrayList`。刷新频率默认 60s / 重定向触发，单次对象规模与节点数/区间数成正比，属于低频但集中分配，**无基线**
- **方案**：`fromRanges` 复用输入（或接收已排序数组，排序用原地排序）减少一次三元组列表拷贝；`SlotTable` 内部用扁平 `Array<Int64>` 起始/结束 + 节点索引代替 3 个 `ArrayList` 降低每个范围的对象开销；刷新成功后释放中间 `slots` / `nextReplicas` 引用（`nextReplicas` 仅在构造池时用，不必整份持久化，改为按主节点存 `Array<EndpointConfig>` 即可）
- **预期**：按节点数 N、区间数 R 降低单次刷新峰值分配约一个数量级（需实测），并减少长期常驻 `replicas` 的重复 `ArrayList` 副本
- **代价**：`SlotTable` 字段表示变化；要保证 `lookup` 二分与 `withRange` 语义等价并补等价性用例
- **验证**：`getAllocatedHeapSize()` / `getUsedHeapSize()` 在 1000 次刷新（假服务端）前后对照，配合业务路由结果不变断言
- **证据状态**：`无基线（待验证，不进 tasks）`

### [堆内存] `itemsOf` 对 `ReplyMap` 全量展平后再生成第二份集合

- **现状**：`convert.cj:169-177` 的 `itemsOf` 遇到 `ReplyMap` 每次新建 `ArrayList<Reply>` 并把 `k/v` 逐个 `add`（2n 个引用）；`asStringList`/`asStringSet`/`asStringIntPairs`/`asCursorPairs` 等调用方随后再遍历生成目标集合，一次大 `HGETALL`/`CONFIG GET` 的转换同时存活 ReplyMap 原始 pairs + 展平数组 + 结果集合三份引用（10 万字段级约多 1.6MB 临时引用数组，待实测）
- **方案**：为 `ReplyMap` 提供直接迭代（或 `itemsOf` 返回惰性视图 / 在 `asStringList` 等调用处按 `Reply` 类型分派直接遍历 `m.pairs`），`asCursorPairs` 这类本就取下标的地方改为按元素访问
- **预期**：单次大 map 转换少一份 2n 引用数组（约 16n 字节）与一次填充循环；峰值降幅无法在无数据时断言
- **代价**：`itemsOf` 全仓 66 处引用需逐一核对；返回类型改动或新增 helper
- **验证**：大 map 回复（n=10 万）20 轮对比 `getUsedHeapSize()` / RSS 与转换耗时，`cjpm bench -O2`
- **证据状态**：无基线（待验证，不进 tasks）

### [CPU] `routeSkippingStale` 每虚拟节点一次 `owner` HashMap 查找 + stale 线性去重

- **现状**：`ring.cj:96-113` 从 `lowerBound` 起逐个虚拟节点做 `owner.get(h)`（UInt128 哈希查找），被拒 peer 用 `stale.contains(p)` 线性判重；正常环一次命中即返回，只有环上残留失效节点且从失效区间起点路由时才会多步扫描（最坏扫完 160×N 个虚拟节点）
- **方案**：把 `owner` 从 `HashMap<UInt128, String>` 改为与 `vkeys` 下标对齐的并行 `ArrayList<String>`（`ring.cj:27-37` 注释本身也提到“届时可省掉 owner 映射”），`route`/`routeSkippingStale` 直接用下标取 owner；`stale` 改 `HashSet<String>`
- **预期**：残留态路径省掉每步哈希查找；正常态收益接近于 0，必须实测后再决定是否值得改
- **代价**：新增 160N 个 String 引用内存；所有节点增删必须同时维护两个对齐数组（可用同一 `insertSorted` 位置函数保证）
- **验证**：构造 3 节点其中 1 节点残留的环，5 万次 `routeSkippingStale` 分段计时 / `cjprof record`，并与正常态对照确认无回退
- **证据状态**：无基线（待验证，不进 tasks）

### [堆内存] `KeyIterator` 去重集合有界化

- **现状**：`seen: HashSet<String>` 持有遍历期间全部唯一键（`key_iterator.cj:36,112-117`），生命周期等于迭代器；全库 SCAN 时随 keyspace 线性增长，10M 键估算 0.8–1.2GB。
- **方案**：提供 `dedupLimit`/`recentWindow` 配置；超过阈值后只保留最近 N 个键的窗口去重或自动退化为无去重并告警；或默认 `dedup=false` 由调用方按需开启/注入外部去重结构。
- **预期**：将峰值内存从 O(keyspace) 降为 O(limit)（如 N=10 万约 10MB 上限），全库遍历大库时避免 OOM。
- **代价**：超大 keyspace 下 SCAN 重复键可能再次产出（需业务去重或接受重复）；默认行为变化需文档与契约确认。
- **验证**：在固定 Redis 数据集（100 万 / 1000 万键）跑全库 `keyIteratorByScan(dedup=true)`，对比 `getUsedHeapSize`/RSS 峰值与遍历耗时。
- **证据状态**：无基线（待验证，不进 tasks）

### [堆内存] `MasterSlavePool.recentWrites` 线程本地写键缓存清理/压缩

- **现状**：`ThreadLocal<ArrayList<String>>` 每线程最多保留 128 个最近写入键字符串（`master_slave_pool.cj:65,171-180`），线程结束/切主/节点标记不可用后不主动清理；长连接线程池 + 长键名场景下常驻内存随线程数 × 128 × 键长增长；`list.remove(at: 0)` 每次写失效也带来 O(128) 数组搬移。
- **方案**：改为固定容量环形缓冲（避免 `remove(at:0)`），或在 `switchActive`/长期无写时按线程惰性清空；必要时只保存哈希值（UInt64）而非完整键字符串（冲突需二次确认）。
- **预期**：减少每线程常驻字符串内存与写路径小数组搬移；估算收益需按实际线程数/键长度测量。
- **代价**：降级为哈希需处理哈希冲突（可能误判读主，保守可接受）；实现复杂度略增。
- **验证**：固定并发线程数跑高频写负载，比较线程堆占用（`getAllocatedHeapSize` 差值）与写路径 P99。
- **证据状态**：无基线（待验证，不进 tasks）

### [CPU] 借出/归还链路的额外 `PING` 判活开销

- **现状**：`ClientPool.regular` 默认 `checkOnBorrowing=true`（`client_pool.cj:70,86`），阻塞池默认 `checkOnBorrowing=true` + `checkOnReturning=true`（`:109-110`），阻塞命令每次借出/归还各发一次 `PING`（`SingleClient.isAlive` 发 `PING` 且带超时读，`resp.cj:124-148` 每次命令带 timeout 还会 spawn 看门狗线程）；命令失败归还 `releaseClientAfterFailure` 无论服务端语义错误/连接错误都先 `isAlive()` 再 PING 一次（`client_pool.cj:250-255`）。
- **方案**：通过 profile 确认 `PING` 与超时看门狗线程占命令延迟/CPU 比例后，考虑：对服务端语义错误（非连接异常）跳过 `isAlive`；对普通命令复用 `checkOnBorrowing=false` + 惰性发现断连；阻塞池归还检查改为可配置或按空闲时间采样。
- **预期**：若 `PING` 在吞吐路径占比显著，可减少每次借出/归还 1–2 RTT 与对应线程开销；具体降幅须实测。
- **代价**：降低判活频率会延迟发现僵死连接，首条业务命令可能失败需应用重试；语义变化需评估。
- **验证**：`cjpm bench -O2` 对比开启/关闭各 check 开关吞吐与 P99；`cjprof record` 看 `SingleClient.ping`/`isAlive` 与 `Resp.readWithTimeout` spawn 的 self time；线程数采样。
- **证据状态**：无基线（待验证，不进 tasks）

### [CPU] 多键命令每次请求的全局 `mutex` + `ring.pruneMissing` 与 `READONLY` 逐读发送

- **现状**：`MultiPool.executeMultiKey`、`MultiPool.requireSameNode`、`MultiMasterSlavePool.requireSameNode` 每次多键命令都 `synchronized(mutex){ ring.pruneMissing(...) }`（`multi_pool.cj:253-255,424-429`；`multi_master_slave_pool.cj:256-261`），`pruneMissing` 遍历全部环节点构造删除列表；`MasterSlavePool.doExecuteRead` 开启 `readonlyOnReplicas` 时每条从节点读命令都先发一次 `READONLY`（`master_slave_pool.cj:230-232`）。
- **方案**：若 profiling 显示多键路径锁竞争/吞吐下降，将 `pruneMissing` 从请求热路径移到拓扑变更时维护（不可变快照天然消除）；`READONLY` 每条连接首次使用时发一次并记录连接级已发送状态（需连接元数据支持）。
- **预期**：去掉每请求全局锁与 O(nodes) 遍历，多键高并发下减少串行段；`READONLY` 每连接只省每读 1 RTT。收益需数据证明。
- **代价**：拓扑维护逻辑迁移；`READONLY` 连接级状态在重连/切换后需重置。
- **验证**：多键命令（MGET 多键）并发压测对比 P99/吞吐；`cjprof` 与线程状态（BLOCKED/WAITING）采样锁竞争；`READONLY` 路径分段计时。
- **证据状态**：无基线（待验证，不进 tasks）

### [CPU] 多键命令同节点/同分片校验去掉全键数组拷贝（MultiPool 41+10 处与 MultiMasterSlavePool 51 处）

- **现状**：每条多键命令（`MGET`/`DEL`/`UNLINK`/`EXISTS`/`PFCOUNT`/`SINTER`/`ZUNIONSTORE`/阻塞 `BLPOP` 等；MultiPool 41+10 处、MultiMasterSlavePool 51 处）先 `new ArrayList` 逐个复制 `keys`，再 `toArray()` 得到新数组传给 `requireSameNode`；如 `MGET` 传 1000 个键即每请求额外 2 次 O(n) 拷贝与 1 个临时列表/数组（MultiPool 如 `multi_pool_command.cj:1536-1539`、`:2443-2446`、`:2580-2593`；MultiMasterSlavePool 如 `multi_master_slave_pool_command.cj:1897-1901`、`:1628-1632`、`:2215` 等）
- **方案**：抽 `private func sameNodePeer(keys: Array<String>, extra!: Array<String> = []): String` 与 `doExecuteSameNode<T>(keys, extra!, body)`（阻塞版同理），无 `extra` 时直接传 `keys`，有 `extra` 时只拼 2~N+1 个元素的新数组（或给 `sameNodeOrThrow` 增加 `extraKey: ?String`，避免中间 `ArrayList`）；两文件统一替换 41+10+51 处
- **预期**：每次多键命令减少 1 个 `ArrayList` + 1 个 `Array` 分配和 2 遍 O(n) 拷贝；具体占端到端耗时比例未测
- **代价**：纯内部重构，错误文案与校验语义不变；需同步改两文件 51+51 处生成式代码（建议先改 helper，再逐处替换）；保留 `CrossSlotException` 文案与 `__allKeys` 写入顺序（先 `keys` 后 `destination`）
- **验证**：同机 `cjpm bench -O2` 对 `MGET`/`DEL`（10 / 1000 键，并发 16）改前/改后对照 P50/P99 与分配量；`cjprof` 看 `ArrayList`/`toArray` 自耗时占比
- **证据状态**：`无基线（待验证，不进 tasks）`

### [堆内存] `Reply` 每个实例默认分配空 `attrs` ArrayList

- **现状**：`Reply.attrs = ArrayList<(Reply, Reply)>()`（`resp_types.cj:63`）在每次构造 `Reply` 子类时都分配一个空 ArrayList；一个 10 元素数组回复会创建 11 个 `Reply` → 11 个无用 ArrayList，每个命令回复至少 1 个
- **方案**：把 `attrs` 改为 `?ArrayList<(Reply, Reply)> = None`（或共享不可变空列表），仅在 `attachAttributes` 时创建；`attributes()` 返回空时返回共享空列表或约定
- **预期**：每个解码帧少 1 次堆分配（约几十字节 + 对象头），降低 GC 压力；具体收益需 profile 数据
- **代价**：`attributes()` 返回类型/空语义需调整；行为无变化
- **验证**：`cjprof heap`/分配计数对比 100 万次 `GET` 与 `LRANGE` 回复解码，改前改后同输入
- **证据状态**：无基线（待验证，不进 tasks）

### [CPU] 解码器缓冲管理：每帧 `compact()` 复制剩余缓冲 + feed/读缓冲双重拷贝 + 大数组分片重解析

- **现状**：`compact()` 在每帧解析后 `buf = ArrayList<Byte>(buf[pos..])`（`resp2_decoder.cj:58-64`、`resp3_decoder.cj:50-56`）复制全部剩余字节；`feed` 中 `buf[0..n]` 先切数组再 `add(all:)` 再拷一次；`readReply`/`readRawFrame` 每轮新建 4096 字节 `Array<Byte>`（`resp.cj:181,250`）；数组/聚合解析遇 `IncompleteFrame` 回滚 `pos` 后下次从 `save` 完整重解析（`resp2_decoder.cj:47-54`、`resp3_decoder.cj:39-47`），大数组按 4KB 分片到达时呈 O(n²)
- **方案**：缓冲改为带读游标的持久数组/环形缓冲，仅在读指针超过阈值或消费完时压缩；复用读缓冲；`feed` 直接拷入目标缓冲避免切片；聚合解析保留已解析元素进度（或至少记录最小完整元素位置）避免整帧重解析
- **预期**：大回复（MB 级 bulk/大数组）与 pipeline 场景降低拷贝量与重解析 CPU；需实测
- **代价**：解码器状态机复杂度上升，需补分片到达等价性用例
- **验证**：`cjprof record` 跑 1MB bulk、1 万元素数组按 4KB 分片、100 条 pipeline 回复；对比自耗时与分配量
- **证据状态**：无基线（待验证，不进 tasks）

### [CPU] 订阅出队 `remove(at: 0)` 为 O(n)，积压时呈 O(n²)

- **现状**：`Subscription.next`（`subscription.cj:128-129`）与 `MultiSubscription.next`（`multi_subscription.cj:69-71`）都把 `ArrayList` 当 FIFO，头部删除每次搬移剩余全部元素；与无界队列叠加时，队列深度 N 的排空成本 O(N²)
- **方案**：改用 `ArrayDeque`（`removeFirst()` O(1)）或环形缓冲 + 读写索引；结合队列上限（见发现 #7）
- **预期**：出队 O(1)，消除积压场景二次方成本；具体耗时需压测
- **代价**：类型替换，API 不变
- **验证**：预置 1 万/10 万条消息后连续 `next()` 计时对照；同机器 `-O2`
- **证据状态**：无基线（待验证，不进 tasks）

### [堆内存] 编码器一次性物化 + 扩容 + `toArray()` 再拷贝

- **现状**：`encodeParts` 先建无容量 `ArrayList<Byte>`（`encoder.cj:67`），大参数下多次扩容复制，最后 `out.toArray()` 再拷一份（`:78`）；默认 `maxBulk=512MB` 时，单个接近上限的参数峰值可能达到输入字节的 2 倍以上（输入数组/字符串本体 + out 扩容临时旧数组 + toArray 结果）
- **方案**：两遍遍历预算总长度，用 `ArrayList<Byte>(capacity)` 一次分配；或直接分块写出到 socket（避免整包物化）；至少去掉 `toArray()` 的额外拷贝（提供写入 socket 的流式接口）
- **预期**：降低大命令峰值内存与复制次数；需实测
- **代价**：预算长度需 O(parts) 额外遍历（极小）；若改流式接口涉及 `Resp` 写路径调整
- **验证**：构造 64MB/512MB 参数测 RSS 峰值与编码耗时，改前改后对照
- **证据状态**：无基线（待验证，不进 tasks）

### [CPU] `normalizeReply` 每条命令都 `command.toAsciiUpper()` 分配新字符串

- **现状**：`normalizeReply` 对每个 `execute`/`executeBytes` 回复调用（`normalize.cj:32`），绝大多数命令落到 `case _ => return reply`，但仍先分配大写命令名副本；高频小命令场景是纯浪费
- **方案**：改为大小写不敏感比较（避免分配）或先按命令名首字母/长度快速过滤，仅对候选命令（HGETALL/CONFIG/SMEMBERS/.../ZRANGE*）做归一；或由命令层显式声明归一策略
- **预期**：每命令减少一次字符串分配与比较；收益需 profile 证明
- **代价**：逻辑略增，需保证与 `toAsciiUpper` 等价（仅 ASCII）
- **验证**：`cjprof record` 跑 10 万条 `GET`/`SET`，对比 `normalizeReply` 自耗时与分配量
- **证据状态**：无基线（待验证，不进 tasks）

### [CPU] 以不可变快照替代每命令 `poolMutex`，缩短临界区并把探测/关池移出锁

- **现状**：`shard()` 每次命令取全局 `Mutex`（`sentinel_client.cj:306`）；刷新/重建时在锁内做 Sentinel 控制面 RTT、逐节点建连探测与 `close()` 等待（最长约 2s/池），并发命令全部排队。无并发吞吐/尾延迟基线。
- **方案**：将 `dataPool` 与拓扑元数据打包为不可变 `Snapshot`（引用放在 `AtomicReference<Box<Snapshot>>` 或等价原子引用），健康快路径无锁读取；重建在锁外发现/探测/构造新池，成功后原子替换快照，旧池记录到延迟关闭队列并在锁外关闭；`poolMutex` 仅保护初始化与替换临界区。
- **预期**：消除健康路径的全命令全局锁串行与刷新期间的长度抖动停顿；收益幅度与并发度相关，未测前不量化。
- **代价**：需要定义在途命令使用旧池时的关闭时机（等归还或有界超时），状态机复杂度上升；语义变化风险需并发用例守护。
- **验证**：`cjpm bench -O2` 多线程（如 8/32 线程）同输入对照，记录 p50/p95/p99 与吞吐中位数及离散程度；`cjprof record/report` 看锁等待与刷新期间停顿。
- **证据状态**：`无基线（待验证）`

### [CPU / 堆内存] 每条命令构造捕获闭包并走 `doExecute` 间接层

- **现状**：614 个方法均为 `return doExecute({ shard: Command => shard.xxx(...) })`（如 `:32-34`、`:88-90`），每次调用创建一个捕获实参的 lambda 对象并做 `(Command) -> T` 间接调用；闭包为瞬时对象、不跨调用持有。
- **方案**：改为 `let s = shard(); return s.xxx(...)`（或直接 `return shard().xxx(...)`，保证 `shard()` 只取一次），去掉闭包对象与 `doExecute` 中转；或把该文件纳入 `scripts/gen_commands.py` 生成。
- **预期**：每命令减少 1 次闭包对象分配、1 次间接调用；对 GET/SET 这类短命令相对池借还成本的实际占比未知。
- **代价**：614 个方法样板改动；需确认参数求值顺序、异常透传与原实现一致。
- **验证**：同机 `-O2` 下 GET/SET 压测改前后 `cjpm bench`（中位数/离散度）+ `cjprof heap` 分配量对照。
- **证据状态**：无基线（待验证）

## 待验证假设

> 没有性能测试数据支撑的猜测（热点、瓶颈、优化收益）；共 54 条，不计入模块统计，不进 `todo.md` / `tasks.md`，只用于下一轮补数据。

| # | 假设 | 位置 | 缺什么数据 | 怎么采 |
| --- | --- | --- | --- | --- |
| 1 | 每次命令创建 `ArrayList` + `toArray` 拷贝在短命令高 QPS 下占客户端 CPU/GC 显著比例 | `f_redis/src/client/single_client.cj:90-92` 及各包装方法 | 自耗时占比、每调用分配字节数 | 同机 `cjprof record/report` + `cjpm bench -O2` 跑 1e6 次 GET/SET 及 8 线程混合负载，对照直接构造 Array |
| 2 | 19 个容器兜底方法的 `args` 二次复制在批量命令场景放大内存/GC | `f_redis/src/client/single_client.cj:94-99`、`:402-407` 等 | 批量调用分布下的分配量与 GC 次数 | 构造 100/1000 参数 `ACL`/`CONFIG`/`CLIENT` 调用，测 `getAllocatedHeapSize()` 前后差与 RSS |
| 3 | `MasterSlaves.replicas` 防御性复制在门面批量建拓扑时有可观测分配开销 | `f_redis/src/facade/facade.cj:221,229,239,257,134` | 构造调用频次、单次分配字节、shard 规模 | 1000 shards×2 replicas 构造前后 `getAllocatedHeapSize()` / `cjprof heap` |
| 4 | 固定 `sleep`/轮询与 3M 次 Lua `eval`（`RealRedisSmoke_test.cj:358`）占集成测试主要耗时 | `f_redis/src/facade/FacadeTopology_test.cj:128-133`、`f_redis/src/integration/RealRedisSmoke_test.cj:39-40,66,167,194,358` | 各用例耗时分解、CI 总时长 | `F_REDIS_SMOKE=1 cjpm test` 逐用例计时（`--report-format` 或 time 分段） |
| 5 | `slotOf`/`hashTagOf` 逐键 UTF-8 复制与 `ArrayList` 分配在路由热点占比高 | `f_redis/src/cluster/crc16.cj:35-59`、`cluster_client.cj:315-326` | CPU 自耗时占比、每请求分配量 | `cjprof record/report` + `cjprof heap` 跑 10 万次 `GET key{i}`（含 tag/长键），比对 `cjpm bench -O2` |
| 6 | `ClusterClient.mutex` 争用：每命令 `maybeRefreshSlots` + `poolForNode` 取同一把锁，刷新期间（网络 I/O / `p.close` 等待）全集群命令停顿 | `cluster_client.cj:103-130,212-239,288-293` | 锁等待时长、P99 延迟、线程状态（BLOCKED/WAITING） | 多线程（8/32）稳态压测 + 周期性 `refreshSlots`，采集线程状态与分段延迟；严禁只看 CPU profile |
| 7 | `SlotTable.fromRanges` 插入排序 O(r²)，当 `CLUSTER SLOTS` 返回 16384 个单槽区间（高度碎片化）时短时间消耗大量 CPU 且持全局锁 | `slot_table.cj:50-66` | r=16384 的实际耗时与碎片化发生频率 | 构造 r=1/100/1000/16384 的 `fromRanges` 微基准，`-O2` 计时 |
| 8 | `poolForNode` 在全局锁内构造 `ClientPool(initSize=5)` 会同步建立 5 条连接（connect+HELLO），首次路由新节点时阻塞全集群 | `cluster_client.cj:212-239`；`client_pool.cj:56-82` | 建池耗时、建连数、锁等待 | 假服务端延迟握手，测量首次访问新节点时其它节点并发命令的 P99 延迟差 |
| 9 | 主从池每次读从连接先发 `READONLY` 的额外 RTT 在集群读多场景占比 | `cluster_client.cj:226-238`；`pool/master_slave_pool.cj` | 每请求多一次 RTT 的占比 | 真实集群/假服务端分段计时，对比单主池读延迟 |
| 10 | `Command` 同时继承 22 个接口的接口方法派发（itable/接口查找）可能比具体类型直接调用慢；热路径上是否存在可测开销 | `f_redis/src/command/command.cj:24` | `Command` 静态类型 vs `SingleClient` 直接调用的接口派发自耗时占比 | `cjpm bench -O2` 同机同 SDK 写 1e6 次 `get/set` 循环：变量分别为 `Command` 与 `SingleClient`，取中位数/离散度；再用 `cjprof record/report` 看接口派发占比 |
| 11 | 单键路由 `route`（`murmurHash` + 二分）是每条命令的固定成本，可能占端到端显著比例 | `ring.cj:77-84,138-150` | 函数自耗时占比、每命令路由次数 | `cjprof record` 跑 1 万条单键命令（3 节点环），对照 `route` self time |
| 12 | `asFloat`/`asInt` 手写解析在批量转换（`ZRANGE WITHSCORES`、大数组）中有优化空间（换成 std 解析后的对照） | `convert.cj:75-86,207-259` | 解析自耗时与分配量 | `cjpm bench -O2` 对照 10 万条浮点 bulk 的解析前后中位数/离散度 |
| 13 | `partitionByNode`/`mergeReplies` 接入生产命令后，逐节点串行执行会成为跨节点 MGET 的串行段 | `aggregate.cj:49-68,71-112`、`multi_pool.cj:249-286` | 跨节点延迟、节点数、键数 | 双假服务端 100/1000 键 MGET 分段计时；对比并发下发 |
| 14 | `HashRing.addNode` 的 160×N 次 `ArrayList` 插入在节点数较大时初始化耗时可观（O((160N)^2) 搬移） | `ring.cj:49-62,152-154` | 节点数 N 与建环耗时 | 构造 10/100/1000 节点环测 `addNode` 耗时（仅拓扑变更路径） |
| 15 | `itemsOf(ReplyMap)` 展平副本在大 map 回复下造成可观测的峰值内存放大 | `convert.cj:162-182` | 分配字节 / 峰值 heap / RSS | `cjprof heap` 跑 10 万字段 `HGETALL` 转换 20 轮 |
| 16 | `LuaValue.isArray()` 每次调用 `itemsOf` 两次、非空 map 每次展平新建 `ArrayList`，在大脚本返回值上可能有额外分配与 GC 压力 | `f_redis/src/value/lua.cj:40-42` | 分配量 / 自耗时占比 | 对 `EVAL` 返回大数组/map 的场景跑 `cjprof record`，输入 n=1k/10k 元素，采集分配与自耗时 |
| 17 | `asFlatMap` 类转换对每条回复新建 `HashMap` 并逐项 `lenientText`，高频 `XINFO`/`FT.INFO` 调用下可能显著 | `f_redis/src/value/convert.cj:282-291` | 热点占比、调用频率 | 在客户端压测中跑 `cjprof record/report`，统计 `convert` 包 self time 占比与调用次数 |
| 18 | `LuaValue.items()` 每次调用重新包装全部子项为 `LuaValue`，重复取值场景有重复分配 | `f_redis/src/value/lua.cj:69-78` | 重复调用次数与瞬时堆峰值 | 埋点统计单次 EVAL 结果上 `items()` 调用次数，配合 `getAllocatedHeapSize()` 对照 |
| 19 | 借出/归还 `PING` 与超时看门狗线程占命令延迟/CPU 显著 | `client_pool.cj:64-79,109-121,250-255`；`resp.cj:124-148` | `PING` 自耗时占比、端到端延迟占比、每命令线程创建数 | `cjprof record` 跑混合命令负载（10k ops，并发 16），对比 `checkOnBorrowing`/`checkOnReturning` 开关；`cjpm bench -O2` 测 P50/P99 |
| 20 | 多键命令全局 `mutex` + `pruneMissing` 成为高并发热点 | `multi_pool.cj:253-255,424-429`；`multi_master_slave_pool.cj:256-261` | 锁等待时长、BLOCKED 线程占比、多键请求 QPS | 多键 MGET 并发压测 + 线程状态采样 / 分段计时统计持锁时间 |
| 21 | 并发广播每节点 `spawn` 线程在高频广播下造成线程/GC 压力 | `multi_pool.cj:317-318,351-388` | 并发广播并发度、峰值线程数、GC 停顿 | 并发调用 `broadcast` 压测（100 并发 × 10 节点），采集线程数与 `cjprof heap` |
| 22 | `MasterSlavePool` 首次读某从节点时创建带 `initSize/minSize` 的从池，首读延迟与连接数偏高 | `master_slave_pool.cj:151-167,202-224` | 首读延迟、从池连接数、内存占用 | 遍历从节点首次读计时 + 连接计数；对比 `initSize/minSize=0/1` |
| 23 | `doExecuteRead` 开启 `readonlyOnReplicas` 后每条读多 1 RTT | `master_slave_pool.cj:230-232` | 读延迟增量、命令占比 | 分节点计数 READONLY 次数与读 P99，开启/关闭对照 |
| 24 | `readCap` / `KeyIterator.seen` 在大 keyspace 下内存峰值与 GC 压力 | `key_iterator.cj:36,112-117` | 100 万/1000 万键遍历峰值 heap/RSS 与 GC 次数 | 固定数据集跑全库 `keyIteratorByScan(dedup=true)`，记录 `getUsedHeapSize`/RSS 时间序列 |
| 25 | 固定脚本假服务器是池测试偶发失败来源（慢机器/负载下后台巡检 PING 吃掉脚本） | `MasterSlavePool_test.cj:13-29`、`MultiKeyExec_test.cj:16-31`、`MultiPool_test.cj:14-30` | 高负载/低核 CI 下的失败率与连接重建计数 | 施加 CPU 负载（或注入 >100ms GC 停顿）重复跑这 3 个文件 50~100 轮，统计 `accepted.load()`、`PoolExhaustedException`/超时失败次数 |
| 26 | 测试套件墙钟时间由轮询 sleep/超时主导，可缩短 | `MasterSlaveReadSplit_test.cj:49-52,122`、`MultiMasterSlavePool_test.cj:66-71,171-176`、`SyncCounterConcurrency_test.cj:40` | 各文件耗时占比 | 对测试进程跑计时/`cjprof`，按文件统计总时长，再对照减少 sleep 轮询后的同机中位数 |
| 27 | 每条命令调用分配一个捕获闭包并经泛型 `doExecute<T>` 间接调用，高 QPS 下可能带来可观测分配 / GC / 调用开销 | `src/pool/client_pool_command.cj:30-53`（全部 614 个委派方法） | 每命令分配字节数、self time 占比、与直接调 `SingleClient` 的吞吐差 | `cjprof record` + `cjpm bench -O2`，100 并发 × 固定轮次 `GET`/`SET` 对照 |
| 28 | 异常路径额外 `PING`（`doExecute`→`releaseClientAfterFailure` / `doExecuteBlocking`→`releaseBlockingAfterFailure`，阻塞池归还时 `checkOnReturning=true` 再 `PING` 一次），错误率高时放大 RTT 与连接销毁 | `src/pool/client_pool_command.cj:36-38,49-51`（实现 `src/pool/client_pool.cj:150-159,239-255`） | 错误率、额外 RTT 占比、P99 延迟 | 假服务端注入 `WRONGTYPE` 与超时，分段计时对照正常路径 |
| 29 | 每条命令经闭包 + 泛型 `doExecuteMaster`/`doExecuteBlocking`/`doExecuteRead` 间接调用，高 QPS 下可能带来闭包分配 / GC / 调用开销 | `src/pool/master_slave_pool_command.cj:30-53` 及 614 个委派方法 | 每命令分配字节数、self time 占比、相对直连 `SingleClient` 的吞吐差 | `cjprof record` + `cjpm bench -O2`，固定轮次 `GET`/`SET` 对照直连与池委派 |
| 30 | 每次写成功调用 `markWriteKey` 执行 `ArrayList.contains`（最多 128 元素线性扫描）+ 满 128 时 `remove(at: 0)` O(128) 搬移，写密集路径可能占可观 CPU | 调用点 `src/pool/master_slave_pool_command.cj:111-114` 等 170+ 处；实现 `src/pool/master_slave_pool.cj:171-180` | 写路径 CPU 占比、单次 `markWriteKey` 耗时、GC 次数 | `cjprof record` 跑单线程/多线程 `SET` 写密集负载，输入 10k 写键并统计 `recentWrites` 命中率与自耗时 |
| 31 | 语义只读但 `command_flags` 标 `write` 的命令（`sort` `:2098-2102`、`georadius` `:1099-1103`、`georadiusbymember` `:1105-1109`、`georadiusWithDetail` `:2834-2836`）仍固定走主，`sort`/`georadius` 还占用读己之写窗口；重分类为只读可提升从库分流比并减少误回主 | `src/pool/master_slave_pool_command.cj:1099-1109,2098-2102,2834-2836` | 从库读占比、主从 QPS/延迟分布、重分类后同线程读命中变化 | 统计主从命令计数与延迟 P95/P99，同流量对照重分类前后；确认各命令无 STORE/写副作用 |
| 32 | 每条有键命令经 `doExecuteKeyed → peerOf` 取全局 `mutex`（`multi_pool.cj:189-200`），高并发单键小命令下锁竞争成为吞吐瓶颈 | `multi_pool_command.cj:30-32`（311 个单键 + 41 个多键入口的公共路径）；`multi_pool.cj:189-200` | 锁等待时长、BLOCKED 线程占比、单键 QPS 上限 | `cjpm bench -O2` 跑 `GET`/`SET` 并发 16/64 线程对比；线程状态采样与持锁计时；与第 10 部分待验证假设 #2 合并采集 |
| 33 | 36+10 处多键模板每请求的 `__allKeys` 拷贝 + `toArray` 与 `requireSameNode` 的逐键 `murmurHash` 在多键大数组命令上占比可观 | `multi_pool_command.cj:1536-1539`、`:2442-2446`、`:2587-2593`、`:374-378` | 多键命令自耗时与分配量占比 | `cjprof record` 跑 `MGET` 1000 键 × 1 万次；`cjpm bench -O2` 对照 10 键 vs 1000 键斜率 |
| 34 | `keys()` 的 `ArrayList.contains` 去重在 10 万键跨节点 keyspace 下耗时远高于 `HashSet`/`KeyIterator` | `multi_pool_command.cj:1390-1399` | N=1e4/1e5/1e6 的去重耗时与分配量 | 用 `TestFakeRedis` 两节点各返回 N/2 个键，分段计时段 `keys(pattern)` 与 `keyIteratorByKeys(pattern)` 对照 |
| 35 | 阻塞命令在 `kickUnavailable=true` 下被摘节点时归还失败（丢结果/换异常）的实际发生频率 | `multi_pool_command.cj:61-71` | 真实/压测中摘节点与在途阻塞命令重叠概率 | 假服务端 + 并发 `markUnavailable` 与 `blpop`（timeout 1s）压测统计异常类型与丢失结果计数 |
| 36 | 每条命令经 `peerOf`/`requireSameNode` 取 `MultiMasterSlavePool.mutex`（`multi_master_slave_pool.cj:158-169,256-261`），高并发单键小命令下全局锁竞争成为吞吐瓶颈 | `multi_master_slave_pool_command.cj:129-134` 等约 363 个有键命令入口；锁在 `multi_master_slave_pool.cj:158-169` | 锁等待时长、BLOCKED 线程占比、单键 QPS 上限 | `cjpm bench -O2` 跑 `GET`/`SET` 并发 16/64 线程；采样线程状态与持锁计时；与第 14 部分 `MultiPool` 锁假设合并采集 |
| 37 | `keys()` 的 `ArrayList.contains` 去重随总键数 O(N²) 放大，大 keyspace 下 CPU 占比高 | `multi_master_slave_pool_command.cj:1711-1714` | keyspace 规模 N、KEYS QPS、实测耗时占比 | 假服务端/真实 Redis 准备 1 万/10 万键，测 `keys("*")` 单次耗时与 `contains` 比较次数；`cjprof` 看 `String.equals` 占比 |
| 38 | 每个命令调用分配捕获参数的闭包 `{ c: SingleClient => ... }`（`doExecuteReadOn` 152 处 + `doExecuteOn` 183 处 + blocking 10 处），高频小命令下增加分配/GC 压力 | `multi_master_slave_pool_command.cj:131`、`:138`、`:282`、`:379` 等 | 闭包分配字节数与 GC 停顿占比 | `cjprof heap`/分配剖面比较内联直调与闭包版；`cjpm bench -O2` 跑 `GET`/`SET` 10 万次 |
| 39 | 51 处 `__allKeys` 拷贝 + `toArray` 在大数组多键命令（MGET 1000 键）上分配/拷贝占比可观 | `multi_master_slave_pool_command.cj:1898-1900`、`:376-379` 等 51 处 | 单次分配字节、拷贝耗时占比 | `cjpm bench -O2` 改前/改后对照 MGET/DEL 10 与 1000 键，记录中位数与离散度 |
| 40 | 大数组分片到达时重解析呈 O(n²) | `resp2_decoder.cj:46-56,144-150`、`resp3_decoder.cj:38-48,238-254` | 不同分片大小/数组规模下的耗时曲线 | `cjprof record` + 分段计时，1MB/1万元素数组按 4KB/1KB 喂入 |
| 41 | 每命令 `toAsciiUpper` 分配占比偏高 | `normalize.cj:32` | 自耗时占比与分配量 | `cjprof record` 跑 10 万条 `GET`/`SET`，对比改后 |
| 42 | 订阅 1ms 轮询带来延迟与唤醒开销 | `subscription.cj:143`、`multi_subscription.cj:85` | P99 延迟、每秒唤醒次数/CPU | 空载与 1k msg/s 下测 next 延迟分布与 `cjprof` |
| 43 | 每个 `Reply` 的空 `attrs` 分配占比 | `resp_types.cj:63` | 分配对象数/字节数 | `cjprof heap` 跑 100 万帧解码对照 |
| 44 | 编码器大参数峰值内存为输入的 2 倍+ | `encoder.cj:67-78` | RSS 峰值/耗时 | 64MB 参数编码前后 `getAllocatedHeapSize()` + RSS |
| 45 | 看门狗线程实际内存与调度压力 | `resp.cj:45-52,131-146` | QPS 100/1000 下线程数、RSS、延迟 | 压测时统计活跃仓颉线程数与 RSS，对照去掉看门狗方案 |
| 46 | 本部分测试套件耗时偏高（大量真实 TCP 假服务端 + 1ms 轮询 + 200ms/300ms/2s 超时等待，用例之间串行占墙钟时间） | `Subscription_test.cj:166,176`；`MultiSubscription_test.cj:90,105`；`Timeout_test.cj:44`；`ConnectTimeout_test.cj:34,59` | 无单用例与整套测试耗时基线 | `cjpm test -O2` 记录每用例耗时与总耗时，跑 5 轮取中位数与离散度；仅在有基线后再评估是否改用内存流/缩短等待 |
| 47 | 多线程共享 `SentinelClient` 时每条命令争用 `poolMutex`，刷新/重建期间命令尾延迟显著抬升 | `f_redis/src/sentinel/sentinel_client.cj:305-323`、`:326-338` | 并发度-吞吐曲线、p99、锁等待时长 | 8/32 线程混合 `get/set`，期间触发 `refreshShard`/降级恢复；`cjprof` + 线程状态/分段计时 |
| 48 | 拓扑发现逐节点串行 `ClientPool.probe`（建连+握手+PING）叠加控制面 RTT，使首次建池/刷新耗时随节点数线性放大并阻塞命令 | `f_redis/src/sentinel/sentinel_client.cj:375-381`、`:447-453`、`:270-285` | 节点数 1/4/16 下的建池/刷新耗时分布 | 假 Sentinel 注入固定 RTT，计时 `shard` 首次与 `refreshShard`，记录 p50/p95 |
| 49 | `refreshShard` 在窗口内仍执行 `currentSignature()` 的 `2×masterName` 次 SENTINEL 查询，事件风暴下重复发现成本可观 | `f_redis/src/sentinel/sentinel_client.cj:270-285`、`:291-301` | 事件频率、每次刷新控制面调用数与耗时 | 以 10/100 次/s 拓扑事件驱动 `EventSentinel` 计数并分段计时，对照缓存签名方案 |
| 50 | 每条命令经 `doExecute:29` 调 `shard()`，`shard()` 入口即取全局 `poolMutex`（`sentinel_client.cj:306`），高并发下全部线程在单锁上排队；降级/刷新时锁内叠加控制面 RTT 与 `probe` | `f_redis/src/sentinel/sentinel_client_command.cj:29` | 锁等待时长、线程状态、并发吞吐随线程数曲线 | 16/64 线程稳态 GET/SET 负载 10 分钟，采集线程转储（BLOCKED）+ 分段计时；cpu profile 看不到锁等待 |
| 51 | 捕获闭包对象分配在短命令总分配量中占比 | `f_redis/src/sentinel/sentinel_client_command.cj:33` 等 | 每请求分配字节、GC 次数 | `cjprof heap record` 或 `getAllocatedHeapSize()` 对照改前后（同输入、`-O2`） |
| 52 | `doExecute` 到 `Command` 接口的多一层虚调用在热路径上的自耗时占比 | `f_redis/src/sentinel/sentinel_client_command.cj:29` | self time 占比 | `cjprof record/report` 跑 GET/SET 基准，与直取池内具体类型对照 |
| 53 | 614 个命令均经 `doExecute` 泛型 + 无捕获闭包 `{ shard: Command => ... }` 二次转发，相比直接 `inner.xxx(...)` 每次调用多一层泛型函数调用/可能的闭包对象分配与接口分派 | `f_redis/src/sentinel/static_sentinel_client.cj:48-50`、`:80-2536` | 转发层单次调用的自耗时占比、每次调用是否产生堆分配 | `cjpm bench -O2` 对照 `StaticSentinelClient(ClientPool)` 与直接 `ClientPool` 执行 10 万次 `GET`/`SET`（同机器、中位数+P95）；`cjprof record` 看 `doExecute`/lambda 自耗时；调用前后 `getAllocatedHeapSize()` 差值确认每次调用分配量 |
| 54 | 大量空数组/默认参数（如 `args!: Array<String> = []`）在每次省略时分配空数组，放大转发层分配 | `f_redis/src/sentinel/static_sentinel_client.cj:92`、`:116` 等带 `= []` 默认值的方法 | 默认参数省略时每次调用分配字节数 | 同 #1 的分配量测量，按带/不带默认数组参数的命令分组对照 |

## 文件覆盖

> 与 `reviews/202612191914_f_redis/files/f_redis.txt` 一一对应（按原顺序 1–164 行）。已逐行核对 20 份子轮覆盖表与 `files_parts/f_redis.part01.txt`…`part20.txt`：全部一致、无漏行、无重复、无缺失文件。

| # | 文件 | 类型 | 已读 | 说明 |
| --- | --- | --- | --- | --- |
| 1 | `f_redis/README.md` | .md | ✅ | 与实现大体一致；连接预算/测试数/API 覆盖见发现 #1/#4/#5 |
| 2 | `f_redis/README_en.md` | .md | ✅ | 与 README 同步，同样存在 #1/#4/#5 问题 |
| 3 | `f_redis/doc/spec/f-redis-client/design.md` | .md | ✅ | 多处设计与实现漂移，见 #1/#2/#6 |
| 4 | `f_redis/doc/spec/f-redis-client/proposal.md` | .md | ✅ | 与当前能力一致（无自动重试口径已同步） |
| 5 | `f_redis/doc/spec/f-redis-client/specs/f-redis/cluster-routing/spec.md` | .md | ✅ | 与实现一致（事务/脚本拒绝、MOVED/ASK、集群读从均核对命中） |
| 6 | `f_redis/doc/spec/f-redis-client/specs/f-redis/command-api/spec.md` | .md | ✅ | 614 方法 / 22 接口 / 8 条排除命令均核对一致 |
| 7 | `f_redis/doc/spec/f-redis-client/specs/f-redis/connection-pooling/spec.md` | .md | ✅ | 与实现一致，恰与 README #1 冲突 |
| 8 | `f_redis/doc/spec/f-redis-client/specs/f-redis/facade/spec.md` | .md | ✅ | 与实现一致；静态哨兵未进 README（#4） |
| 9 | `f_redis/doc/spec/f-redis-client/specs/f-redis/resp-protocol/spec.md` | .md | ✅ | 与实现一致（ensureNotError、pipeline 遇错即止已核对） |
| 10 | `f_redis/doc/spec/f-redis-client/specs/f-redis/sentinel-topology/spec.md` | .md | ✅ | 定期全量刷新承诺未实现（#3） |
| 11 | `f_redis/doc/spec/f-redis-client/tasks.md` | .md | ✅ | 任务台账存在过期矛盾描述（#6） |
| 12 | `f_redis/docs/01-总体设计.md` | .md | ✅ | 见 #2/#3/#7/#13/#15 |
| 13 | `f_redis/docs/02-命令接口规范.md` | .md | ✅ | 见 #9/#11/#12/#14 |
| 14 | `f_redis/docs/03-命令覆盖清单/00-索引.md` | .md | ✅ | 见 #9/#10 |
| 15 | `f_redis/docs/03-命令覆盖清单/array.md` | .md | ✅ | 见 #7/#9 |
| 16 | `f_redis/docs/03-命令覆盖清单/bitmap.md` | .md | ✅ | 见 #7/#9 |
| 17 | `f_redis/docs/03-命令覆盖清单/bloom.md` | .md | ✅ | 见 #14/#17 |
| 18 | `f_redis/docs/03-命令覆盖清单/cluster.md` | .md | ✅ | 见 #7/#9 |
| 19 | `f_redis/docs/03-命令覆盖清单/connection.md` | .md | ✅ | 见 #7/#9 |
| 20 | `f_redis/docs/03-命令覆盖清单/generic.md` | .md | ✅ | 骨架缺 `sortStore`、`migrate` 参数顺序不可编译、`sort` 保留已删 `storeDestination`，见 #1/#4 |
| 21 | `f_redis/docs/03-命令覆盖清单/geospatial.md` | .md | ✅ | `GEOADD` 多组被压平；`GEORADIUS*/GEOSEARCH` 选项与两个变体不一致，见 #1/#3/#4 |
| 22 | `f_redis/docs/03-命令覆盖清单/hash.md` | .md | ✅ | `hrandfield`/`hscan` 形参与源码不符且变体未文档化，见 #1/#4 |
| 23 | `f_redis/docs/03-命令覆盖清单/hyperloglog.md` | .md | ✅ | 计数与骨架一致（`pfdebug` 返回 `T`↔`PendingReply` 属 README 约定口径），无额外问题 |
| 24 | `f_redis/docs/03-命令覆盖清单/json.md` | .md | ✅ | 25 行/骨架全 `T` 与“待核定 0”矛盾、接口实为 `?JsonValue`；`JSON.MSET` 单组，见 #1/#3 |
| 25 | `f_redis/docs/03-命令覆盖清单/list.md` | .md | ✅ | `lpop/rpop/lpos` 形参不一致、3 个参数顺序错位、`lpopCount/rpopCount` 未文档化，见 #1/#4 |
| 26 | `f_redis/docs/03-命令覆盖清单/pubsub.md` | .md | ✅ | 骨架列出 6 个已排除的订阅方法；其余计数/返回口径一致，见 #1 |
| 27 | `f_redis/docs/03-命令覆盖清单/scripting.md` | .md | ✅ | 计数/方法集一致，存在 1 处形参顺序差（`functionLoad`），见 #1 |
| 28 | `f_redis/docs/03-命令覆盖清单/search.md` | .md | ✅ | 方法/计数一致，7 处形参顺序与源码不同（命名参数前置），见 #1 |
| 29 | `f_redis/docs/03-命令覆盖清单/server.md` | .md | ✅ | 骨架含已排除的 `dbsize/flushall`（91 vs 89 方法），见 #1 |
| 30 | `f_redis/docs/03-命令覆盖清单/set.md` | .md | ✅ | `spop/srandmember count` 已删但文档保留，3 个便捷变体未文档化，见 #1/#4 |
| 31 | `f_redis/docs/03-命令覆盖清单/sorted-set.md` | .md | ✅ | `zrandmember/zrank/zrevrank` 形参不一致，4 个变体未文档化，见 #1/#4 |
| 32 | `f_redis/docs/03-命令覆盖清单/stream.md` | .md | ✅ | `xclaim/xautoclaim justid` 不可达、7 处顺序差，见 #1/#4 |
| 33 | `f_redis/docs/03-命令覆盖清单/string.md` | .md | ✅ | 与 `src/command/stringcommand.cj` 方法集/形参/返回类型逐项一致，无问题 |
| 34 | `f_redis/docs/03-命令覆盖清单/timeseries.md` | .md | ✅ | `TS.MADD` 多组被压平；计数与 5 个 T 标记一致，4 处顺序差，见 #1/#3 |
| 35 | `f_redis/docs/03-命令覆盖清单/transactions.md` | .md | ✅ | 与 `transactioncommand.cj` 一致，无问题 |
| 36 | `f_redis/docs/03-命令覆盖清单/vector-set.md` | .md | ✅ | 4 个方法保留已删选项且无任何变体，见 #1/#4 |
| 37 | `f_redis/docs/04-连接池设计.md` | .md | ✅ | 见 #2/#3/#4/#5/#7/#13 |
| 38 | `f_redis/docs/05-Sentinel设计.md` | .md | ✅ | 见 #3/#8/#12 |
| 39 | `f_redis/docs/06-Cluster设计.md` | .md | ✅ | 见 #3/#8 |
| 40 | `f_redis/docs/07-待确认清单.md` | .md | ✅ | 见 #2/#3/#5/#9/#10/#11/#12/#14/#15 |
| 41 | `f_redis/docs/08-RESP层设计.md` | .md | ✅ | 见 #6/#15 |
| 42 | `f_redis/docs/09-门面API设计.md` | .md | ✅ | 见 #1/#3 |
| 43 | `f_redis/docs/README.md` | .md | ✅ | 见 #10/#16 |
| 44 | `f_redis/scripts/README.md` | .md | ✅ | 校验/来源/用法描述与生成器不符；可重复规则与实现冲突，见 #2/#3 |
| 45 | `f_redis/src/client/ErrorPropagation_test.cj` | .cj | ✅ | 见 F1（虚假覆盖）、F13（socket/线程泄漏），另缺版权头、未用 import |
| 46 | `f_redis/src/client/PendingReply_test.cj` | .cj | ✅ | 3 个用例脚本含 `+PONG`，覆盖 PendingReply 文本/空回复；2 处未用 import、缺头 |
| 47 | `f_redis/src/client/SingleClient_test.cj` | .cj | ✅ | 覆盖 get/set/zcard/关闭拒绝/mget/hmget/zscore 族/lpop 族/任意字节；`let r` 未读、时序假设脆弱、缺头 |
| 48 | `f_redis/src/client/single_client.cj` | .cj | ✅ | 6502 行全量阅读（分段读取 + 补读 2064 行长行，无跳过） |
| 49 | `f_redis/src/cluster/ClusterClient_test.cj` | .cj | ✅ | 见发现：版权头、测试缺口；其余用例与实现语义核对一致 |
| 50 | `f_redis/src/cluster/Crc16_test.cj` | .cj | ✅ | 见发现：版权头；CRC 标准向量与 Redis 槽示例断言正确 |
| 51 | `f_redis/src/cluster/SlotTable_test.cj` | .cj | ✅ | 见发现：版权头、测试缺口；现有用例逻辑正确 |
| 52 | `f_redis/src/cluster/cluster_client.cj` | .cj | ✅ | 见发现：Resp 泄漏、close 并发、从池不更新、锁内 I/O、MOVED 刷新、parseNode、未用 import |
| 53 | `f_redis/src/cluster/cluster_client_command.cj` | .cj | ✅ | 见发现：多键槽校验缺失、MOVED 处理、未用 import；其余 600+ 命令逐个分类核对（委托 / 显式抛不支持） |
| 54 | `f_redis/src/cluster/crc16.cj` | .cj | ✅ | 哈希标签与槽计算逻辑与 Redis 语义一致；见发现：版权头短版 |
| 55 | `f_redis/src/cluster/slot_table.cj` | .cj | ✅ | 区间校验、二分查找、不可变 withRange 逻辑正确；见发现：版权头短版，withRange 未接入生产 |
| 56 | `f_redis/src/command/Command_test.cj` | .cj | ✅ | 5 个用例；缺版权头（F3）、覆盖窄（F5） |
| 57 | `f_redis/src/command/arraycommand.cj` | .cj | ✅ | 接口声明完整；未使用 import（F4）、默认值缺失（F1） |
| 58 | `f_redis/src/command/bitmapcommand.cj` | .cj | ✅ | 11 个方法（含 `bitfieldOps`）；未使用 import（F4）、默认值缺失（F1） |
| 59 | `f_redis/src/command/bloomcommand.cj` | .cj | ✅ | 多值返回标量、畸形 token 参数名（F2；参数命名拆分另见 part02）；未使用 import（F4）、默认值缺失（F1） |
| 60 | `f_redis/src/command/clustercommand.cj` | .cj | ✅ | `clusterKeyslot` 返回值类型（F2）；未使用 import（F4）、默认值缺失（F1） |
| 61 | `f_redis/src/command/command.cj` | .cj | ✅ | 22 个分类接口 + `Resource` 齐全；4 条 import 全未用（F4）；方法默认值缺失（F1） |
| 62 | `f_redis/src/command/connectioncommand.cj` | .cj | ✅ | `clientId: String` 与同文件 Int64 ID 冲突（F2）；未使用 import（F4）、默认值缺失（F1） |
| 63 | `f_redis/src/command/genericcommand.cj` | .cj | ✅ | `sort/sortRo/sortStore` 声明一致；未使用 import（F4）、默认值缺失（F1） |
| 64 | `f_redis/src/command/geospatialcommand.cj` | .cj | ✅ | 接口声明完整；未使用 import（F4）、默认值缺失（F1） |
| 65 | `f_redis/src/command/hashcommand.cj` | .cj | ✅ | `hrandfield`/`hrandfieldOne` 重复（F6）；未使用 import（F4）、默认值缺失（F1） |
| 66 | `f_redis/src/command/hyperloglogcommand.cj` | .cj | ✅ | 接口声明完整；未使用 import 含 ArrayList（F4）、默认值缺失（F1） |
| 67 | `f_redis/src/command/jsoncommand.cj` | .cj | ✅ | 返回 `?JsonValue` 接口声明；未使用 import 除 JsonValue 外均无用（F4）、默认值缺失（F1）；转换缺陷见 part04 |
| 68 | `f_redis/src/command/listcommand.cj` | .cj | ✅ | 含 `lpopCount/rpopCount`；未使用 import（F4）、默认值缺失（F1） |
| 69 | `f_redis/src/command/pubsubcommand.cj` | .cj | ✅ | 接口声明完整；未使用 import（F4）、默认值缺失（F1） |
| 70 | `f_redis/src/command/scriptingcommand.cj` | .cj | ✅ | 接口声明完整；未使用 import（F4）、默认值缺失（F1） |
| 71 | `f_redis/src/command/searchcommand.cj` | .cj | ✅ | 含复杂 `ftAggregate/ftHybrid` 签名；未使用 import（F4）、默认值缺失（F1）、`*Legacy` 别名（F6） |
| 72 | `f_redis/src/command/servercommand.cj` | .cj | ✅ | 接口声明完整；未使用 import（F4）、默认值缺失（F1） |
| 73 | `f_redis/src/command/setcommand.cj` | .cj | ✅ | `srandmember`/`srandmemberOne` 重复（F6）；未使用 import（HashMap/JsonValue/UnavailableNodeException，F4）、默认值缺失（F1） |
| 74 | `f_redis/src/command/sortedsetcommand.cj` | .cj | ✅ | `zrandmember`/`zrandmemberOne` 重复（F6）、`zincrby` 增量 Int64（F2 待确认）；未使用 import（F4）、默认值缺失（F1） |
| 75 | `f_redis/src/command/streamcommand.cj` | .cj | ✅ | `xpending` 返回 Map 形状不匹配（F2）；未使用 import（F4）、默认值缺失（F1） |
| 76 | `f_redis/src/command/stringcommand.cj` | .cj | ✅ | `set` 等 12 参数无默认值（F1）、`lcs` 返回类型（F2）；未使用 import（F4） |
| 77 | `f_redis/src/command/timeseriescommand.cj` | .cj | ✅ | 接口声明完整；未使用 import（F4）、默认值缺失（F1） |
| 78 | `f_redis/src/command/transactioncommand.cj` | .cj | ✅ | 接口声明完整；未使用 import 含 ArrayList（F4）、默认值缺失（F1） |
| 79 | `f_redis/src/command/unavailable.cj` | .cj | ✅ | 616 方法：614 接口方法全部逐方法核对签名一致并统一 `throw UnavailableNodeException(peer)`，`isClosed=false`/`close={}` 与 docs/02 §5.3 约定一致；import 全部使用；无不可达语句/死代码；线程安全（不可变 `peer`、无共享可变状态） |
| 80 | `f_redis/src/command/vectorsetcommand.cj` | .cj | ✅ | 接口声明完整；未使用 import（F4）、默认值缺失（F1）；缺口另见 part03 |
| 81 | `f_redis/src/config/endpoint.cj` | .cj | ✅ | `EndpointConfig` 字段/默认值/`peer()` 与调用方一致，无发现 |
| 82 | `f_redis/src/config/group_options.cj` | .cj | ✅ | 见轻微发现（注释“未来的 SentinelClient/ClusterClient”漂移） |
| 83 | `f_redis/src/convert/Convert_test.cj` | .cj | ✅ | 覆盖 asString/asInt/asFloat/asBool/列表/映射/成对/游标等；缺指数/`inf`/错误路径用例；缺版权头、未使用 import（见发现） |
| 84 | `f_redis/src/convert/convert.cj` | .cj | ✅ | `asFloat` 指数缺陷（严重）、null→`""`、重复逻辑、死代码 `asIntFloatPairs`、注释不符 |
| 85 | `f_redis/src/exception/Exception_test.cj` | .cj | ✅ | 基类/节点消息断言与实现一致；缺版权头 |
| 86 | `f_redis/src/exception/exception.cj` | .cj | ✅ | 异常层级/消息保留与测试、调用点一致，无发现 |
| 87 | `f_redis/src/f_redis.cj` | .cj | ✅ | `VERSION == cjpm.toml version == "1.3.2028"`；存量缺版权头（F3） |
| 88 | `f_redis/src/facade/FacadeKickUnavailable_test.cj` | .cj | ✅ | 覆盖单主忽略/4 种静态哨兵拓扑/广播；参数透传断言偏弱（F11）、缺头 |
| 89 | `f_redis/src/facade/FacadeTopology_test.cj` | .cj | ✅ | 覆盖动态哨兵发现、集群槽表、单主/主从静态哨兵与手动开关；轮询脆弱（F12）、缺头 |
| 90 | `f_redis/src/facade/Facade_test.cj` | .cj | ✅ | 覆盖 single/masterSlave/multi/multiMasterSlave/MasterSlaves 副本语义；路由断言偏弱（F11）、缺头 |
| 91 | `f_redis/src/facade/facade.cj` | .cj | ✅ | 见 F2（cluster kick 静默）、F4（broadcast 缺拓扑）、F5、F6、F7、F8 及 F10 零覆盖点 |
| 92 | `f_redis/src/integration/RealRedisSmoke_test.cj` | .cj | ✅ | 18 个 `@TestCase` 覆盖单机/复制切换/多主/哨兵/集群/订阅/GEO/ACL/Stream/Vector/迁移；`F_REDIS_SMOKE≠1` 直接返回属文档化设计；见 F14 与缺头、固定等待假设 |
| 93 | `f_redis/src/pool/Broadcast_test.cj` | .cj | ✅ | 覆盖串行广播/部分失败/归还失败；缺版权头；资源清理无 finally |
| 94 | `f_redis/src/pool/ClientPoolBlocking_test.cj` | .cj | ✅ | 覆盖阻塞池懒建/容量/判活/超时；缺版权头；无永久性缺陷 |
| 95 | `f_redis/src/pool/ClientPoolProbe_test.cj` | .cj | ✅ | 覆盖 probe 可达/不可达；缺版权头；端口复用依赖 sleep 80ms |
| 96 | `f_redis/src/pool/ClientPoolRegular_test.cj` | .cj | ✅ | 覆盖借还复用/关闭快速失败/并发 maxSize；缺版权头；断言后清理无 finally |
| 97 | `f_redis/src/pool/CommandWire_test.cj` | .cj | ✅ | 覆盖多命令线协议参数拼装；缺版权头 |
| 98 | `f_redis/src/pool/ConcurrentBroadcast_test.cj` | .cj | ✅ | 覆盖并发广播快于串行与部分失败；缺版权头；墙钟阈值易抖 |
| 99 | `f_redis/src/pool/IsAliveChecker_test.cj` | .cj | ✅ | 覆盖服务端错误后连接复用与关闭重建；缺版权头 |
| 100 | `f_redis/src/pool/KeyIterator_test.cj` | .cj | ✅ | 覆盖单节点多页/多节点/空页推进；缺版权头；仅走 legacy 构造，dedup/byScan/byKeys 未直接覆盖 |
| 101 | `f_redis/src/pool/MasterSlavePool_test.cj` | .cj | ✅ | 缺版权头；固定脚本与巡检 PING 竞态；幂等用例断言偏弱；异常断言过宽；清理无 finally |
| 102 | `f_redis/src/pool/MasterSlaveReadSplit_test.cj` | .cj | ✅ | 缺版权头；覆盖读分流/读己之写/主不可用降级；异步采集空串判完成、并发用例无栅栏；清理无 finally |
| 103 | `f_redis/src/pool/MultiKeyExec_test.cj` | .cj | ✅ | 缺版权头；固定脚本竞态；未用 import/`ports`；两用例键搜索逐字重复；节点同值导致顺序/求和断言不可判别 |
| 104 | `f_redis/src/pool/MultiMasterSlavePool_test.cj` | .cj | ✅ | 缺版权头；白盒访问 `pool.masters` 触发主降级；`keylessCommandThrows` 断言过宽；异步采集/清理问题；`firstKeyFor` 与键循环重复 |
| 105 | `f_redis/src/pool/MultiPoolCommand_test.cj` | .cj | ✅ | 缺版权头；`handlerFor` 与 MultiMasterSlavePool_test 逐字重复；键搜索循环重复；消息文案断言与实现一致（`PING ... not supported on a multi-node pool`） |
| 106 | `f_redis/src/pool/MultiPoolTopology_test.cj` | .cj | ✅ | 缺版权头；白盒 `pools.remove`/`masters.remove`；`...Pruned` 名称未验证 prune；清理无 finally；`CrossSlotException` 断言与 `ring/keys.cj:43-46` 一致 |
| 107 | `f_redis/src/pool/MultiPoolUnavailable_test.cj` | .cj | ✅ | 缺版权头；kick true/false 与恢复均有断言；MMS 恢复注释承诺“新线程读从”未断言；`catch Exception` 过宽；清理无 finally |
| 108 | `f_redis/src/pool/MultiPool_test.cj` | .cj | ✅ | 缺版权头；`twoNodes` `maxSize:1` 与默认 `initSize/minSize=5` 不自洽且注释承认预热 5；`closeClosesAllNodes` 未验证节点关闭；`c1/c2` 未用；固定脚本竞态；清理无 finally |
| 109 | `f_redis/src/pool/SyncCounterConcurrency_test.cj` | .cj | ✅ | 缺版权头；仅验证 `std.sync.SyncCounter` 不覆盖 f_redis 代码；断言逻辑本身正确、线程数受控（64×32 顺序轮次） |
| 110 | `f_redis/src/pool/TestFakeRedis.cj` | .cj | ✅ | 见发现：版权头不完整、`running` 数据竞争/close 资源、未用 import；测试辅助公共类 |
| 111 | `f_redis/src/pool/client_pool.cj` | .cj | ✅ | 见发现：阻塞池关闭竞态、rawExecute 重复、注释/契约；无死代码 |
| 112 | `f_redis/src/pool/client_pool_command.cj` | .cj | ✅ | 2517 行全量读完；脚本机械比对 614 个 `public func` 与 `Command` 接口 614 个方法一一对应，参数名/类型/默认值/返回类型/转发顺序与 `SingleClient` 全部一致；发现问题见 #1-#6 |
| 113 | `f_redis/src/pool/key_iterator.cj` | .cj | ✅ | 见发现：`seen` 无界、尾 `return None`、legacy 构造仅测试使用；`nodeIndex` 对外 API 仓内 0 引用 |
| 114 | `f_redis/src/pool/master_slave_pool.cj` | .cj | ✅ | 见发现：active/pool 竞态、replica 池残留、closed 同步、注释漂移；`isActive` 只写不读 |
| 115 | `f_redis/src/pool/master_slave_pool_command.cj` | .cj | ✅ | 2890 行全量读完（含 2201 字符长行 955 分段读取）；机械统计 616 个 `func`（614 个 `public` 委派方法 + 2 个 `private` 辅助），614/614 均有委派路径；问题见发现 #1-#6 |
| 116 | `f_redis/src/pool/multi_master_slave_pool.cj` | .cj | ✅ | 见发现：拓扑锁外读写、广播 `masters[peer]` try 外、锁内 close、与 MultiPool 重复 |
| 117 | `f_redis/src/pool/multi_master_slave_pool_command.cj` | .cj | ✅ | 3387 行全量读完（614 个 public 接口实现 + 6 个 private 辅助）；本次改动新增，发现 6 条 |
| 118 | `f_redis/src/pool/multi_pool.cj` | .cj | ✅ | 见发现：拓扑锁外读写、并发广播 `done.dec` 缺 finally、`nodes()` 死代码、重复逻辑、`KeyPartition` 未用 import |
| 119 | `f_redis/src/pool/multi_pool_command.cj` | .cj | ✅ | 2667 行全部读完：614 个 `Command` 方法（311 单键路由、41 多键同节点 `.toArray()` 校验、10 阻塞池、251 显式不支持、1 `keys()`）+ 4 个私有辅助；签名/默认值/命名参数与 `SingleClient` 614 个同名方法逐一脚本比对 0 差异；参数转发脚本比对 0 错位；见发现：`pfmerge`/`cmsMerge`/`sortStore` 漏校验、辅助函数归还竞态、`keys()` O(N²)/重复、`doExecuteBlockingKeyed` 死代码、模板重复 |
| 120 | `f_redis/src/pool/unavailable_switch.cj` | .cj | ✅ | 接口 2 方法，各实现签名一致；无死代码/空实现 |
| 121 | `f_redis/src/resp/ConnectTimeout_test.cj` | .cj | ✅ | 覆盖握手超时与正常握手；见一般 #5、轻微 #2/#6/#9 |
| 122 | `f_redis/src/resp/Encoder_test.cj` | .cj | ✅ | 编码正确性主路径；见轻微 #1/#2 |
| 123 | `f_redis/src/resp/Handshake_test.cj` | .cj | ✅ | 状态机用例；见一般 #3、轻微 #2/#9 |
| 124 | `f_redis/src/resp/MultiSubscription_test.cj` | .cj | ✅ | 多节点聚合用例；见一般 #4、轻微 #4/#5/#6/#8/#9 |
| 125 | `f_redis/src/resp/Normalize_test.cj` | .cj | ✅ | 归一化用例；见轻微 #1/#2/#7 |
| 126 | `f_redis/src/resp/Pipeline_test.cj` | .cj | ✅ | 流水线与 EXEC 用例；见轻微 #2/#6/#9 |
| 127 | `f_redis/src/resp/PushDispatch_test.cj` | .cj | ✅ | 推送分发用例；见轻微 #2/#6/#9 |
| 128 | `f_redis/src/resp/Resp2Decoder_test.cj` | .cj | ✅ | 解码器用例；见一般 #1、轻微 #1/#2/#9 |
| 129 | `f_redis/src/resp/Resp3Decoder_test.cj` | .cj | ✅ | 解码器用例；见一般 #1、轻微 #1/#2/#9 |
| 130 | `f_redis/src/resp/Resp3Null_test.cj` | .cj | ✅ | null CRLF 消费回归用例；断言较充分 |
| 131 | `f_redis/src/resp/RespSocket_test.cj` | .cj | ✅ | 真实握手/执行用例；见一般 #5、轻微 #2/#6/#9 |
| 132 | `f_redis/src/resp/RespTypes_test.cj` | .cj | ✅ | 值类型字段用例；见轻微 #2 |
| 133 | `f_redis/src/resp/Subscription_test.cj` | .cj | ✅ | 订阅用例；见一般 #2/#4、轻微 #3/#5/#6/#8 |
| 134 | `f_redis/src/resp/Timeout_test.cj` | .cj | ✅ | 读超时用例；见轻微 #1/#2/#6/#9 |
| 135 | `f_redis/src/resp/encoder.cj` | .cj | ✅ | 发现 #23；优化 #4 |
| 136 | `f_redis/src/resp/handshake.cj` | .cj | ✅ | 发现 #12 |
| 137 | `f_redis/src/resp/multi_subscription.cj` | .cj | ✅ | 发现 #7/#13/#14/#21/#24/#25 |
| 138 | `f_redis/src/resp/normalize.cj` | .cj | ✅ | 发现 #10/#21/#22 |
| 139 | `f_redis/src/resp/resp.cj` | .cj | ✅ | 发现 #1/#9/#11/#15/#16/#18/#21 |
| 140 | `f_redis/src/resp/resp2_decoder.cj` | .cj | ✅ | 发现 #2/#3/#11/#17/#21 |
| 141 | `f_redis/src/resp/resp3_decoder.cj` | .cj | ✅ | 发现 #2/#3/#4/#11/#17/#21 |
| 142 | `f_redis/src/resp/resp_types.cj` | .cj | ✅ | 发现 #6/#19/#20/#26 |
| 143 | `f_redis/src/resp/subscription.cj` | .cj | ✅ | 发现 #5/#6/#7/#8/#14/#20/#21/#24/#25/#27 |
| 144 | `f_redis/src/ring/Aggregate_test.cj` | .cj | ✅ | 5 条用例把 `AllTrue` 的 1/0 语义固化为正确；缺版权头、未使用 import |
| 145 | `f_redis/src/ring/Keys_test.cj` | .cj | ✅ | 同节点校验用例覆盖空键/空环/跨节点；未使用 import、缺版权头 |
| 146 | `f_redis/src/ring/Ring_test.cj` | .cj | ✅ | 160 虚拟节点、增删节点、残留跳过用例；未使用 import、缺版权头 |
| 147 | `f_redis/src/ring/aggregate.cj` | .cj | ✅ | 整条聚合链路仅测试可达（§14 接线缺失）；`AllTrue` 语义错误；`partitionByNode` 不拒空键 |
| 148 | `f_redis/src/ring/keys.cj` | .cj | ✅ | `sameNodeOrThrow` 逻辑正确；未使用 `ArrayList` import；与 aggregate.cj 注释矛盾 |
| 149 | `f_redis/src/ring/ring.cj` | .cj | ✅ | 环插入/删除/二分/残留清理；`removeSorted` 无相等校验；`nodeCount` 零引用、`virtualNodeCount` 仅测试引用 |
| 150 | `f_redis/src/sentinel/SentinelClient_test.cj` | .cj | ✅ | 23 个用例/辅助类全部读完；发现缺版权头、测试辅助死字段、覆盖缺口 |
| 151 | `f_redis/src/sentinel/sentinel_client.cj` | .cj | ✅ | 847 行全部读完；并发生命周期、锁粒度、多主降级/切换、超时与边界问题见发现 |
| 152 | `f_redis/src/sentinel/sentinel_client_command.cj` | .cj | ✅ | 2488 行全量读完；脚本逐方法核对 614 个委派的方法名、形参名/类型/默认值、返回值与转发参数，0 差异；发现 2 条（1 严重、1 轻微） |
| 153 | `f_redis/src/sentinel/static_sentinel_client.cj` | .cj | ✅ | 2536 行逐段读完并用脚本机械校验：619 个 `public func`（614 个 `Command` 方法 + `innerCommand/markUnavailable/isUnavailable/isClosed/close`）+ 1 个 `private func doExecute`；614 个方法与 `command/*command.cj` 接口签名/参数名/返回类型 0 差异，默认值与 `client_pool_command.cj` / `multi_pool_command.cj` / `master_slave_pool_command.cj` 0 差异，614 个转发调用的方法名/位置参数/命名参数逐一匹配 0 错误；无重复方法名；版权头 2026 位于 `package` 前符合基线；发现 3 条轻微问题 |
| 154 | `f_redis/src/value/Value_test.cj` | .cj | ✅ | 缺版权头（发现 #4）；测试覆盖缺口（发现 #8） |
| 155 | `f_redis/src/value/bitfield.cj` | .cj | ✅ | 构建器无逻辑缺陷；`text()` 仅测试引用（对外可达 public，不判死代码） |
| 156 | `f_redis/src/value/cluster.cj` | .cj | ✅ | 解析与 `contains` 边界正确；`raw()` 为对外逃生口 |
| 157 | `f_redis/src/value/convert.cj` | .cj | ✅ | 主要问题集中处：见发现 #2/#3/#5/#6/#7 |
| 158 | `f_redis/src/value/geo.cj` | .cj | ✅ | 结构体字段与注释一致，无独立缺陷 |
| 159 | `f_redis/src/value/lua.cj` | .cj | ✅ | `isArray`/`str` 契约崩溃（发现 #1） |
| 160 | `f_redis/src/value/pending_reply.cj` | .cj | ✅ | `ok()`/`error()` 死代码 + 注释过期（发现 #5） |
| 161 | `f_redis/src/value/search.cj` | .cj | ✅ | `SearchDoc.raw()` 指向 `parts[i-1]`（发现 #9，待确认） |
| 162 | `f_redis/src/value/server.cj` | .cj | ✅ | AclUser/SlowlogEntry/LatencyEvent 字段与注释一致 |
| 163 | `f_redis/src/value/stream.cj` | .cj | ✅ | `field()` 与 `SearchDoc.field()` 重复（发现 #6）；`StreamRead.raw()` 传整个 `reply`（发现 #9） |
| 164 | `f_redis/src/value/timeseries.cj` | .cj | ✅ | 结构体简单，无缺陷 |

合计：`.cj` 120 个 / `.md` 44 个 / 共 164 个，全部读完。

## 覆盖自检

> 命中数为合并后条目按维度归类计数（同一条可跨多维度）；子轮覆盖表一致性检查结果：20/20 子轮、164/164 文件全部读到，无缺失项。

| 维度 | 命中 | 未命中时的说明 |
| --- | --- | --- |
| 正确性 / 设计 / 语言特性 / 可读性 / 安全性 | 176（全部发现均逐条核对） | — 全部发现按本组维度归类，具体命中见上方各条；无未覆盖维度 |
| §1 死代码 | 12 | 已逐个 private/internal/protected 符号搜引用（另列 1 条可见性建议）；非 public 声明的 public 成员按硬原则二核对；接口/测试未用 import 已合并为 1 条 |
| §2 重复逻辑 | 12 | 已两两比对同文件函数体并按相同错误文案/字面量/正则跨文件比对；测试准备代码按误报边界排除；重复模板/别名已跨子轮合并 |
| §3 空实现 | 0 | 逐函数检查无 `{}` / `TODO` 占位；`UnavailableNodeCommand` 为文档化占位实现（统一抛 `UnavailableNodeException`），非契约空实现 |
| §4 栈溢出 | 1 | RESP2/RESP3 嵌套聚合递归无深度上限（part16 #3）；其余递归/调用链无自递归 |
| §5 OOM | 4 | 解码器按服务端长度预分配、订阅队列无界、KeyIterator 去重集合无界、每命令 spawn 看门狗线程线性增长 |
| §6.1 热点瓶颈 | 0 | 未提供 profile/bench 数据，热点未成立；所有性能猜测已列入「待验证假设」 |
| §6.2 大粒度锁 | 3 | 全局 mutex 内网络 I/O/关池等待、sentinel poolMutex 含探测与关池、ClientPool.close 持锁等待（详见各条） |
| §6.3 并发串行 | 0 | 无独立串行热点测量数据；广播/多键并发串行仅列待验证假设 |
| §6.4 低效算法 | 0 | 无性能测试数据；低效候选均入待验证假设，不写成缺陷 |
| §7 降堆内存方案 | 8 | 仅列「优化可行性方案」，均无基线（待验证），不计入缺陷 |
| §8 降 CPU 方案 | 11 | 仅列「优化可行性方案」，均无基线（待验证），不计入缺陷 |
| §9 local mode 可行性 | 0 | 未提供 local mode 基线/峰值内存数据；文档已说明尚未启用 `@local!` 标注，不构成缺陷 |
| §11 现有代码的 BUG（存量） | 1 | 代码存量缺陷 1 条：f_redis.cj 缺版权头；另有 2 条文档过期/待确认项来源标为存量，已计入轻微（docs/README 索引、bloom.md 口径） |
| §12 并发安全与锁粒度 | 18 | 覆盖 cluster/sentinel/pool 的 closed/拓扑表/活跃池/读写标记/广播同步/测试共享变量等，按“先安全后粒度”逐项核对 |
| §14 功能完备性与 README 覆盖 | 20 | 已对照公开 API 与 README/规格逐项核对（承诺未实现、接线缺失、README 漏 API/示例）；文档类子轮命中合并后计入 |
| §13 文档一致性 | 28 | 文档/规格/脚本 README 与实现漂移逐条取证；历史设计冲突见各条 |
| 文件覆盖（§13 等） | 164/164 | 20 份子报告覆盖表逐行校验全部一致；无缺失文件，无漏行/重复行 |

## 模块统计

| 严重程度 | 数量 |
| --- | --- |
| 严重 | 33 |
| 一般 | 65（含存量 1） |
| 轻微 | 78 |
| 存量 | 1（另文档存量 2 条，见 §11 行说明） |
| 优化方案（堆内存 / CPU） | 8 / 11 |
| 待验证假设（不计入） | 54 |

## 范围外提示（不计入本节统计）

- `scripts/gen_commands.py` 的 `main()` 与 `rows_of()` 存在近似重复行构造逻辑（part03 提示，已作为发现中生成器双路径根因引用）；`--emit-client` 未在 `scripts/README.md`/`--help` 说明但会重写 `single_client.cj`。
- `docs/03-命令覆盖清单` 中列出的部分可选参数（如 `HRANDFIELD WITHVALUES`、`HSCAN NOVALUES`、`LPOS COUNT`、`XCLAIM/XAUTOCLAIM JUSTID`、`VEMB RAW`、`VLINKS WITHSCORES` 等）在 `command/*.cj` 接口与 `SingleClient` 中无对应形参，归口 command 接口/文档部分复核（part04 提示）。
- `f_redis/cjpm.toml` 已全局开启 `--experimental --enable-local-mode`；后续若在热路径引入大临时对象需评估 local region 上限（part05 提示）。
- `docs/04-连接池设计.md:243` 虚拟节点串格式与 `ring.cj:55` 不符，`:315-322` 示例按 backward/floor 取后继而实现为 lowerBound（part08 提示，文档文件归其他子轮）。
- `scripts/gen_commands.py` 未生成 `sentinel_client_command.cj`，614 条薄壳需人工同步；建议纳入生成器或校验（part19 提示）。

## 总评

f_redis 是一个规模较大的客户端模块（164 个文件，120 个 `.cj` 实现与 44 个 `.md` 文档/规格），子轮全量审查已 100% 覆盖且覆盖表逐行一致。整体设计分层清晰（resp / convert / value / ring / pool / sentinel / cluster / command / facade），但当前合入质量风险偏高：**33 条严重问题**集中在四类阻塞项——① 命令参数拼装与回复转换/接口返回类型（缺少选项组引导关键字、JSON 全走 asJson、多条命令回复形状不符、毫秒超时按秒编码）；② 池化与委派语义（连接级状态/事务命令经共享池串借、TS.READ BLOCK 未走阻塞池、读写分离下读己之写标记漏标/错标、多层多键同节点/同分片校验漏检）；③ 并发与资源（Cluster/Sentinel/Pool 共享状态无锁或锁内 I/O、广播 `done.dec` 非 finally、刷新失败泄漏连接/句柄、Subscription 写 socket 无锁、Resp 写失败不关 socket）；④ RESP 安全边界（每条超时命令 spawn 看门狗线程、按服务端长度预分配、递归无深度上限、RESP2 回落丢订阅消息、非 UTF-8 payload 杀死读线程、订阅队列无界）。这些应在合入前修复并补回归用例。其余 65 条一般与 78 条轻微以文档/规格与实现漂移（README 连接预算、design 过期 API、command 03 清单骨架双路径漂移、Sentinel 定期刷新承诺）、测试质量（断言过弱、假服务端拆包/竞态、清理缺 try/finally、49 个测试文件缺版权头）为主，可排期收敛；存量缺陷仅 1 条（`f_redis.cj` 缺版权头，是否修复待用户决定），另 2 条文档存量项已在轻微中注明。性能侧所有 19 条优化方案（8 堆内存 / 11 CPU）与 54 条待验证假设均无基线数据，仅作下一轮实测清单，不进 `tasks.md`。

