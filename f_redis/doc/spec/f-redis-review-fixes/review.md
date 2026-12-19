# f_redis 审查问题清单与汇总

## 一、问题清单（todo.md）

# f_redis 审查 TODO

- **来源报告**：`docs/review/2026-12-19/f_redis.md`（v1，合并 `parts/f_redis.part01.md`…`part20.md` 共 20 份子轮报告）
- **筛选口径**：仅收录「严重」「一般」两类缺陷（共 98 条）；忽略「轻微」（78 条）、「优化可行性方案」（19 条）、「待验证假设」（54 条）；保留题目、位置、来源、判据、描述，忽略建议。
- **基线**：分支 `feature/redis` → `master` 的 diff（`f_redis` 为新增模块；除标注存量外均属本次改动）
- **说明**：原报告中未单列「描述」字段的条目，以其「证据」段内容作为描述保留。

## f_redis

### [严重] 命令参数拼装缺少选项组引导关键字，启用相关选项即发送非法 Redis 命令

- **位置**：`f_redis/src/client/single_client.cj:6001-6004`（`zinter`）、`:6028-6031`（`zinterstore`）、`:6295-6298`（`zunion`）、`:6313-6316`（`zunionstore`）、`:1950-1953`（`ftCreate`）、`:2377-2380`（`ftCreateifnx`）、`:1028-1031`（`clientList`）、`:1010-1019`（`clientKill`）、`:1548-1550`（`commandList`）、`:3766-3769`（`moduleLoadex`）、`:3226-3228`（`jsonArrpop`）、`:3285-3287`（`jsonGet`）、`:3298-3300`（`jsonMerge`）、`:3380-3386`（`jsonSet`）、`:2091-2092`（`ftHybrid`）、`:5179-5184`（`tsMrange`）、`:5229-5234`（`tsMrevrange`）、`:1279-1287`（`clusterMigration`）、`:1408-1412`（`clusterSyncslots`）
- **来源**：本次改动（分支新增文件；生成提交 `40ce0ef9`）
- **判据**：review-checklist §10 正确性 / 命令编解码；对照 `f_redis/docs/03-命令覆盖清单/*.md` 的语法列
- **描述**：静态确定 —— 代码直接追加了枚举选项字面量，但缺少语法要求的组关键字；按 `RESP` 发送后服务端会回语法错误

### [严重] JSON 系列命令统一走 `asJson`，integer/array/OK 等真实回复一律抛异常

- **位置**：`f_redis/src/client/single_client.cj:3185-3422`（如 `jsonArrappend:3185`、`jsonArrindex:3194`、`jsonArrinsert:3205`、`jsonArrlen:3215`、`jsonArrtrim:3235`、`jsonClear:3245`、`jsonDebug:3253`、`jsonDel:3263`、`jsonForget:3271`、`jsonMerge:3293`、`jsonMget:3305`、`jsonMset:3313`、`jsonObjkeys:3349`、`jsonObjlen:3357`、`jsonResp:3365`、`jsonSet:3373`、`jsonStrappend:3391`、`jsonStrlen:3400`、`jsonToggle:3408`、`jsonType:3416`；另 `jsonArrpop:3232` 多路径数组回复同样不匹配）
- **来源**：本次改动
- **判据**：review-checklist §10 正确性；§11 契约与实现不符
- **描述**：服务端已成功执行命令，但客户端在类型转换阶段抛异常；`JSON.TYPE` 的 bulk 类型名（`object`/`string`）也会被当作 JSON 文本解析而失败。整族 JSON 能力在正常回复上大多不可用。

### [严重] 多条命令的回复转换与接口返回类型与 Redis 真实回复形状不符（成功即抛异常或静默错乱）

- **位置**：
  - 实现转换：`clientId` `f_redis/src/client/single_client.cj:991-995`（`CLIENT ID` 返回 Integer，`asStringOrEmpty` 抛异常）；`clusterKeyslot` `:1252-1257`（`CLUSTER KEYSLOT` 返回 Integer，同样抛异常）；`clusterBumpepoch` `:1163-1167`（Bulk string，`asBool` 不接受 `ReplyBulk`）；`clientKill` `:1005-1022`（oldFormat 返回 Simple `OK`，`asInt` 不接受 `ReplySimple`）；`ftTagvals` `:2339-2344`（返回 Array，`asStringOrEmpty` 抛异常）；`lcs` `:3497-3506`（带 `LEN` 返回 Integer、带 `IDX` 返回 Map/Array，`asString` 抛异常）；`set` `:4317-4334`（带 `get: true` 返回旧值 Bulk 或 nil，`asBool` 对 Bulk 抛异常，旧值不存在又误导性返回 false）；`pubsubNumsub` `:4033-4039`、`pubsubShardnumsub` `:4049-4054`（`PUBSUB NUMSUB` 返回扁平 `[channel, count, ...]` Array，`asStringIntPairs` 要求嵌套 pair 数组，抛异常；`value/convert.cj:294` 已有 `asStringIntMap` 却未使用）；`zrange` `:6129`、`zrevrange` `:6229`、`zrangebyscore` `:6158`、`zrevrangebyscore` `:6258`（`WITHSCORES` 被 `resp/normalize.cj:38-42` 折成嵌套 pair 数组，但实现用 `asStringList` 读取）；`zscan` `:6269-6276`（RESP2 第二层为扁平 member/score 序列，`asCursorScored` `convert.cj:343` 要求嵌套 pair，`normalizeReply` 未覆盖 `ZSCAN`）；`xpending` `:5839-5850`（默认汇总形态 `[count, min, max, [consumer, count]...]`，`asFlatMap` 按顶层扁平键值对解析，得到错乱 Map 且不报错）
  - 接口返回类型（根因层）：`f_redis/src/command/bloomcommand.cj:50`（`cmsIncrby(...): Int64`）、`:55`（`cmsQuery(...): Int64`）、`:57`（`tdigestByrank(...): Int64`）、`:58`（`tdigestByrevrank(...): Int64`）、`:59`（`tdigestCdf(...): Float64`）、`:66`（`tdigestRank(...): Int64`）、`:68`（`tdigestRevrank(...): Int64`），对照同文件 `:65` `tdigestQuantile: ArrayList<Float64>`；`clustercommand.cj:40`（`clusterKeyslot(key): String`）；`connectioncommand.cj:31`（`clientId(): String`，而同文件 `:33` `idClientId!: ?Int64`、`:43` `clientId: Int64`）；`stringcommand.cj:39`（`lcs(...): ?String`，却带 `len!`/`idx!` 返回异型）；`streamcommand.cj:48`（`xpending(...): HashMap<String, String>`，无法同时表达摘要 4 元组与条目列表）；待确认补充 `sortedsetcommand.cj:34` `zincrby(increment: Int64)`（同族 `zadd` 分数为 `Float64`）
- **来源**：本次改动（实现与接口均为 feature/redis 新增/重生成；part07 接口由 `gen_commands.py` 生成，blame `9723b9d6ae`，bloom 变体来自 `8f09d58ccf`/`7d3902ff6`）
- **判据**：review-checklist §10 正确性 / §11 契约与实现不符、错误处理、静默数据错误 / §14 功能完备性
- **描述**：多处公开命令服务端成功执行后客户端抛 `RedisErrorException("expected ...")`，调用方无法使用；`xpending` 还会把错误结构静默返回给业务；接口签名与真实回复语义不一致使 10+ 个实现与生成器按错误静态类型转换，这是上游根因（part07 #2 已注明与 part04 #3 合并计一条）

### [严重] 毫秒计时的超时参数按“秒”编码，偏移 1000 倍；`CLIENT UNBLOCK` 多拼一个数值参数

- **位置**：`f_redis/src/client/single_client.cj:70-78`（`elem(Duration)` 统一编码为秒字符串）；调用点 `:1061`（`clientPause`）、`:3715`（`migrate`）、`:5566`（`wait`）、`:5575`（`waitaof`）、`:1814`（`ftAggregate`）、`:2120`（`ftHybrid`）、`:2243`（`ftSearch`）、`:4941`/`:4948`（`tsAdd`）、`:4972`（`tsAlter`）、`:4999`（`tsCreate`）、`:5057`（`tsDecrby`）、`:5114`（`tsIncrby`）；`:1124`（`clientUnblock`）
- **来源**：本次改动（`elem(Duration)` 由提交 `a10d1a89` 为阻塞命令改为秒编码，但未区分毫秒字段）
- **判据**：review-checklist §10 正确性 / 外部协议契约
- **描述**：静态确定 —— `CLIENT PAUSE`、`WAIT`、`WAITAOF`、`MIGRATE`、`FT.SEARCH/AGGREGATE/HYBRID` 的 `TIMEOUT`、`TS.*` 的 `BLOCK` 在 Redis 协议中均以毫秒计；当前 `Duration.second` 被编码成 `"1"`，服务端按 1 毫秒解释（如 `WAIT 1 timeout` 实际几乎立即超时，`CLIENT PAUSE 1s` 只暂停 1ms）。`CLIENT UNBLOCK` 语法为 `CLIENT UNBLOCK client-id [TIMEOUT|ERROR]`，`TIMEOUT` 没有数值参数，`clientUnblock(timeout: Some(...))` 会发送 `TIMEOUT <值>` 非法 token。

### [严重] 刷新槽表失败路径未关闭 `Resp` 连接，失败重试路径上 TCP 句柄无界泄漏

- **位置**：`f_redis/src/cluster/cluster_client.cj:109-120`（尤其 `111-114`）
- **来源**：本次改动（blame：`cluster_client.cj:111-113` 为 `87eaa34977` / `ce5852f4e4`）
- **判据**：review-checklist §11（资源不对称：打开未关、异常跳过释放）、§5（无界泄漏）
- **描述**：静态确定 —— `refreshSlotsFrom` 每次种子循环内新建 `let resp = Resp(seed)`（`:111`），该构造函数会 `TcpSocket` 建连并做 HELLO 握手（`resp/resp.cj:41-84`）；随后 `let reply = resp.execute("CLUSTER", ["SLOTS"])`（`:112`）一旦抛出 `ConnectionException` / `RedisErrorException`（超时、对端错误、协议异常），`resp.close()`（`:113`）被跳过，`catch (e: Exception)`（`:117`）直接吞下并尝试下一个种子。`Resp` 持有 `TcpSocket`，只有 `close()` 才会 `socket.close()`（`resp.cj:233-239`），无析构兜底。触发路径频次很高：每条连接失败的命令都会走 `doExecuteSlot` 的 `ConnectionException` 分支调用 `refreshSlotsQuietly()`（`cluster_client_command.cj:70-72`），MOVED / CLUSTERDOWN / 周期刷新 / 手动 `refreshSlots()` 也会触发；每次刷新对每个失败种子泄漏 1 个 fd。持续故障期间 fd 无界增长，最终耗尽进程 fd / 连接资源

### [严重] `close()` / `isClosed()` 与 `pools` 并发访问无同步，`close()` 非终态且与 `poolForNode` / 刷新互相竞态

- **位置**：`f_redis/src/cluster/cluster_client.cj:58`、`:211-240`、`:348-361`；对照 `:152-158`（`applySlotsLocked` 在 `mutex` 内改 `pools`）
- **来源**：本次改动（blame：`closed` 为 `f9878b8d40` / `ff039dca10`，`close`/`isClosed` 为 `87eaa34977` / `f9878b8d40`）
- **判据**：review-checklist §12.1（共享可变状态无保护、检查-然后-写入、迭代与修改并发、可见性）
- **描述**：静态确定 —— `closed` 是普通 `var`（`:58`），`isClosed()` 无锁/非原子读（`:348-350`），`close()` 先判 `if (closed)` 再写 `closed = true`（`:353-356`）构成 check-then-act 竞争：两线程并发 `close()` 会同时通过检查、双重关闭并同时遍历 `pools`。`close()` 遍历 `for ((_, p) in pools)`（`:357-359`）未持 `mutex`，而 `poolForNode` 在持 `mutex` 时执行 `pools[node] = shard`（`:238`），`applySlotsLocked` 在持 `mutex` 时执行 `pools.remove(node)`（`:157`）：`HashMap` 读写并发，属于数据竞争（可能崩溃或丢池/漏关）。另外 `poolForNode`（`:211-240`）与 `refreshSlots`（`:102`）均不检查 `closed`：`close()` 之后收到命令会重新建池并写回 `pools`，已关闭的连接池可被重新创建、永不关闭

### [严重] 拓扑刷新不更新已存在主节点的从节点配置，从节点变更后读分流继续使用旧拓扑

- **位置**：`f_redis/src/cluster/cluster_client.cj:134-164`、`:211-240`；对照 `f_redis/src/pool/master_slave_pool.cj:83-135`
- **来源**：本次改动（blame：`applySlotsLocked` 为 `ce5852f4e4` / `3aa09e5e9f` / `f9878b8d40`；`poolForNode` 为 `ce5852f4e4` / `b8669dd715` / `2ce85d0d65`）
- **判据**：review-checklist §11（语义/契约不符、现有代码 BUG）、正确性（拓扑一致性）
- **描述**：静态确定 —— `applySlotsLocked` 每次刷新重建了 `nextReplicas`（`:136-144`）并替换 `replicas` 映射（`:159-162`），但对 `pools` 只处理“节点已从主节点集合消失”的项（`:145-158`）；仍在槽表里的主节点继续保留旧 `MasterSlavePool`。`poolForNode` 命中缓存直接 `return c`（`:213-216`），不会再读 `replicas`。而 `MasterSlavePool` 在构造时就固定了 `hosts`/`configs`/`replicaOrder`（`master_slave_pool.cj:101-135`），没有更新从节点列表的 API。因此当某主节点的从节点增加、移除或地址变化（主故障切换、扩缩容、从节点迁移）时：`CLUSTER SLOTS` 已返回新从节点，但现有池仍向旧从节点读、永不使用新从节点；已被下线的旧从节点连接继续被使用直到池关闭。集群规格 `cluster-routing/spec.md:110-111` 要求“拉取全量槽区间并重建槽表，未变化的节点池复用”，复用条件应包含从节点集合未变。现有测试 `ClusterClient_test.cj:390-445` 只测初次建池，未覆盖从节点变更

### [严重] 多键命令同节点/同分片校验漏检：`PFMERGE` / `CMS.MERGE` / `SORT ... STORE` 等只按目标键路由（Cluster / MultiPool / MultiMasterSlavePool 三层）

- **位置**：
  - Cluster 层 `f_redis/src/cluster/cluster_client_command.cj:691-693`（`cmsMerge`）、`:1636-1638`（`pfmerge`）、`:2552-2554`（`sortStore`）；对照已正确校验的 `:321-326`（`bitop`）、`:755-759`（`copy`）、`:1070-1074`（`geosearchstore`）
  - MultiPool 层 `f_redis/src/pool/multi_pool_command.cj:695-697`（`cmsMerge(key, sources, weights!, weights2!)` 只路由 `key`）、`:1649-1651`（`pfmerge(destkey, sourcekeys!)` 只路由 `destkey`）、`:2607-2609`（`sortStore(key, destination, ...)` 只路由 `key`）；同类外部键 `:1945-1951`（`sort` / `sortRo` 的 `byPattern`、`getPatterns` 只按 `key` 路由）
  - MultiMasterSlavePool 层 `f_redis/src/pool/multi_master_slave_pool_command.cj:819-824`（`cmsMerge` 仅 `peerOf(key)`）、`:2034-2039`（`pfmerge` 仅 `peerOf(destkey)`）、`:3300-3305`（`sortStore` 仅 `peerOf(key)`）；同类外部键 `:2412-2417`（`sort` 的 `byPattern`/`getPatterns`）、`:2419-2422`（`sortRo` 同）
- **来源**：本次改动（cluster 层 blame `87eaa34977` / `7d3902ff69`；MultiPool 文件相对 `master` 为 `A` 新增；MultiMasterSlavePool blame `2c1aff1f8` / `2db8f8022`，均为 feature/redis 分支）
- **判据**：review-checklist §11（边界/契约不符）、§10（正确性）、§2（同类实现漂移）；集群规格 `doc/spec/f-redis-client/specs/f-redis/cluster-routing/spec.md:71-78`（多键命令 MUST 同一槽/分片内执行，跨槽客户端拒绝并报跨槽异常）、`README.md:88`（`MultiPool` 要求同节点）、`docs/04-连接池设计.md:397-403`（多键先取全部键求 `poolOf`，不同池拒绝）、`doc/spec/f-redis-client/design.md` 多键同分片约定
- **描述**：三层都存在同一漏检；多键原子命令跨节点/分片时会静默算错或丢失写入，且不是客户端 `CrossSlotException` 而是发到错误节点/错误结果。子轮 part06/14/15 已互相标注同根因，合并为一条。

### [严重] `asFloat` 的手写 `parseF64` 不支持指数形式与 `inf`，且静默忽略尾随字符——合法 Redis 浮点回复会被读成错误值或抛异常

- **位置**：`f_redis/src/convert/convert.cj:230-259`（`parseF64`）、`f_redis/src/convert/convert.cj:75-86`（`asFloat`）
- **来源**：本次改动（blame：`convert.cj` 全部为提交 `3d7fb6b066` 的“Reply→仓颉类型转换器”，feature/redis 新增文件）
- **判据**：review-checklist §11（边界 / 空值 / 语义与实现不符）、§2（与 `resp3_decoder.cj:143` 的近似实现漂移）
- **描述**：静态确定 —— `parseF64` 只有“符号 + 整数位 + 小数位”三段循环，**没有指数段、没有尾随字符校验、不接受 `inf`/`nan`/`+`**：
  - `"1e-05"` → 整数段读到 `1` 后在 `'e'` 停住，`i < size` 但剩余字符未校验，返回 `1.0`（正确值应为 `1e-5`）；
  - `"1.5e+10"` → 返回 `1.5`，**不抛错**；
  - `"1.5abc"` → 返回 `1.5`，**不抛错**（违背文件头“转换失败一律抛异常”）；
  - `"inf"` / `"-inf"` → `digits == 0` 抛 `RedisErrorException("invalid double")`。
  Redis RESP2 的浮点批量回复由 `%.17g` / `long double` 格式化（`INCRBYFLOAT`/`HINCRBYFLOAT` 在 `single_client.cj:3157`、`:2905` 走 `asFloat`；`ZINCRBY` `:5990`；`ZSCORE`/`ZRANGE WITHSCORES` 经 `asScoredPairs` `convert.cj:154`），绝对值 `<1e-4` 或 `>=1e17` 会输出指数形式；`ZADD +inf` 后 `ZSCORE`/`ZRANGE WITHSCORES` 返回 `"inf"`。前者把 1e-5 读成 1.0（读侧数据错误、静默），后者直接抛异常把合法回复判为协议错误。同文件 `resp3_decoder.cj:143-186` 已有带指数分支的 `parseFloat`，两处实现漂移正是漏掉指数的原因

### [严重] `LuaValue.isArray()` / `str()` 违背“错形状返回 None 不抛错”的契约：标量回复直接抛异常，map 判定与 `items()` 自相矛盾

- **位置**：`f_redis/src/value/lua.cj:40-42`（`isArray`）、`f_redis/src/value/lua.cj:64-66`（`str`）；对照 `f_redis/src/value/lua.cj:22-27`（契约注释）、`f_redis/src/value/convert.cj:162-182`（`itemsOf` 对非 array/set/map 抛错）、`f_redis/src/value/convert.cj:33-48`（`asString` 对非字符串抛错）
- **来源**：本次改动（`git blame`：`9cd3f329d` 脚本返回值 LuaValue；文件为分支新增）
- **判据**：review-checklist §11（契约与实现不符）、§10（正确性 / 错误路径）、§3（取错形状应返回 None 而实际抛）
- **描述**：静态确定 ——
  1. `isArray()` 写作 `itemsOf(reply).size > 0 || (isArrayReply(reply) && itemsOf(reply).size == 0)`，第一项无条件调用 `itemsOf(reply)`；而 `itemsOf` 对 `ReplyBulk` / `ReplyInteger` / `ReplyDouble` / `ReplyBool` / `ReplySimple` 等标量一律 `throw unexpected(...)`。因此对 `EVAL "return 1"`、`EVAL "return 'x'"` 的返回值调用公开方法 `isArray()` 会抛 `RedisErrorException`，而不是返回 `false`，与 lua.cj:26-27 “取错形状返回 `None` 而不是抛错”相反；
  2. 对 `ReplyMap`（非空）：`itemsOf` 展平返回非空 → `isArray()` 返回 `true`，但 `items()` 先判 `isArrayReply(reply)`（`convert.cj:160-166` 不含 `ReplyMap`）→ 返回 `None`。同一对象 `isArray()==true` 而 `items().isNone()`；
  3. `str()` 直接用 `asString(reply)`，对标量整数/浮点/布尔同样抛 `unexpected("string")` 而非 `None`；
  4. 表达式内 `itemsOf(reply)` 被重复调用（非空 map 会展平两次）。

### [严重] `MasterSlavePool` 的 `active` 与 `pool` 是两份独立原子引用，读侧锁外分别取快照会产生“旧节点 + 新池”错配

- **位置**：`f_redis/src/pool/master_slave_pool.cj:332-343`（`switchActive` 在锁内先 `pool.store(next)` 再 `active.store(key)`）、`f_redis/src/pool/master_slave_pool.cj:360-361`（`borrow` 先读 `activeNode()` 再读 `pool.load()`）、`:365-370`（`releaseAfterFailure`：先比较 `activeNode()`，再 `pool.load().releaseClientAfterFailure`）、`:374-379`（`release` 同样）、`:394-399`（`releaseBlocking`）、`:402-407`（`releaseBlockingAfterFailure`）
- **来源**：本次改动（`git blame`：`645a84a085`、`3aa09e5e9f`、`b9645aa074` 等；文件相对 master 新增）
- **判据**：review-checklist §12.1（共享可变状态无保护 / 检查-然后-写入）、§11（并发正确性：连接放进错误的池）
- **描述**：静态确定 —— `switchActive` 注释声称“`active` 与 `pool` 在同一把锁内一起改，避免标记指向 A、实际写 B”，但 `borrow`/`release`/`releaseAfterFailure`/`releaseBlocking*` 都不取 `mutex`，而是先后读两个独立的 `AtomicReference`。窗口一：切换线程执行完 `pool.store(next)` 尚未执行 `active.store(newKey)`（或读线程先读了旧 `activeNode()` 再读 `pool.load()` 得到新池）：
  1. `releaseAfterFailure(oldNode, oldClient)`：`node != activeNode()` 读到旧 active 判定相等，随后 `pool.load()` 拿到**新池**，把旧主连接 `releaseClientAfterFailure` 还给新主池，后续借出会把连接发给旧主 —— 主从切换后写到旧主（分裂脑/脏数据）；
  2. `borrow()`：`key` 取旧节点名、`client` 却来自新池，业务按旧节点记账；归还时 `node != activeNode()` 走 `client.close()`，新池借出的连接被直接关闭，不归池；
  3. 反向窗口不可见仅因先写 `pool` 后写 `active`，无法同时保证两个字段一致。

### [严重] `MultiPool` / `MultiMasterSlavePool` 的拓扑容器（`pools`/`masters`/`downNodes`/`downShards`/`ring`）只在写侧加锁，读侧大量无锁访问，且 `partitionByNode` 在锁外读环

- **位置**：
  - `f_redis/src/pool/multi_pool.cj:63`（`let pools = HashMap...`）、`:143-181`（`markUnavailable` 持 `mutex` 增删 `pools`/`ring`/`downNodes`）、`:184-186`（`isUnavailable` 无锁读 `downNodes`）、`:189-200`（`peerOf` 锁内路由后释放）、`:203-218`（`borrow`/`borrowBlocking` 无锁 `pools[peer]`）、`:220-241`（`release*`/`borrowBlockingOf` 无锁）、`:249-283`（`executeMultiKey`：`:256 partitionByNode(ring, keys)` 无锁读 `ring`，循环内 `pools[node]` 无锁）、`:287-303`（`keyIteratorBy*` 闭包捕获 `let p = pools` 延迟无锁访问）、`:312-343`（`broadcast` 无锁读 `pools`）、`:351-393`（并发广播同样）、`:404-421`（`sortedNodes` 无锁迭代 `pools`）、`:443-451`（`close` 无锁遍历 `pools` 且无 `closed` 互斥）
  - `f_redis/src/pool/multi_master_slave_pool.cj:32`（`masters`）、`:45`（`downShards`）、`:111-150`（`markUnavailable` 持锁改 `masters`/`ring`/`downShards`）、`:153-155`（无锁读 `downShards`）、`:158-169`（`peerOf`）、`:172-189`（`sortedMasters` 无锁迭代）、`:192-207`（键遍历闭包无锁）、`:211-245`（`broadcast` 无锁读）、`:248-253`（`switchActiveOf` 无锁且不查 `closed`）、`:267-276`（`close` 无锁遍历并 `masters.clear()`）
  - `f_redis/src/ring/ring.cj:49-74,91-128`（`ring` 内部 `vkeys`/`owner`/`nodes` 是普通 `ArrayList`/`HashMap`，由调用方 `mutex` 保护）；`f_redis/src/ring/aggregate.cj:49-68`（`partitionByNode` 直接 `ring.route`）
- **来源**：本次改动（分支新增；blame：`75c91348e2`、`4c011e1e9c`、`a10d1a890` 等）
- **判据**：review-checklist §12.1（共享可变状态无保护、检查-然后-写入、迭代与修改并发）、§11（并发正确性）
- **描述**：静态确定 —— `markUnavailable` 在 `mutex` 内删除/替换 `pools[peer]`、`ring.removeNode/addNode`、增删 `downNodes`；但 `borrow` 走 `peerOf` 锁内返回 `peer` 后，在锁外执行 `pools[peer].borrowRaw()`：若此刻 `markUnavailable(peer, true)` 且 `kickUnavailable=true` 已 `pools.remove(peer)`，`pools[peer]` 抛“键不存在”异常（不是 `PoolExhaustedException`/`RedisException`），连接/错误语义均不符；`release`/`releaseBlocking` 同样二次查表失败会吞掉客户端不关闭。`executeMultiKey` 在 `synchronized(mutex){ ring.pruneMissing(...) }` 释放锁后才 `partitionByNode(ring, keys)`，与 `ring.removeNode`（`vkeys.remove(at:)`）并发会在二分/数组移位上数据竞争（可能越界、错路由）；`keyIteratorByScan/Keys` 闭包持有同一个 `HashMap` 迭代时若拓扑变更也是并发修改。`sortedNodes`/`sortedMasters`/`broadcast`/`close` 无锁遍历 `HashMap`，与 `addNode/removeNode/markUnavailable/close` 写并发属未定义行为。`isUnavailable` 读 `HashSet` 与写者无同步。

### [严重] `MultiPool.broadcastConcurrentImpl` 的 `done.dec()` 不在 `finally`，任一子线程异常/查表失败会让调用线程永久阻塞

- **位置**：`f_redis/src/pool/multi_pool.cj:358-388`（`done.dec()` 在 `:385`，`releaseClient(c)` / `releaseClientAfterFailure(c)` 在 `:378/:380`，均位于 `try/catch` 之外；主线程 `:388 done.waitUntilZero()`）
- **来源**：本次改动（blame：`75c91348e2`、`4c011e1e9c`）
- **判据**：review-checklist §12.1（异步语义 / 有界性 / 死锁）、§11（资源与异常路径不对称）
- **描述**：静态确定 —— 子线程只包住了 `borrowRaw` + `rawExecute`；`:378`/`:380` 的 `pools[target]` 再次无锁查表（并发 `markUnavailable` 摘环删除该键即抛异常）、以及 `synchronized(lock)` 内 `succeeded.add` 等均在 `try` 外。这些语句一旦抛异常，线程在到达 `:385 done.dec()` 前退出；`SyncCounter` 永远不能归零，`waitUntilZero()` 无限等待（无超时参数），广播请求永久挂死，且该节点 `borrowed` 客户端未归还/未关闭。

### [严重] 连接级有状态 / 事务命令经共享池逐次借还委派，连接状态跨借用串扰（ClientPool / SentinelClient 委派层）

- **位置**：
  - `f_redis/src/pool/client_pool_command.cj:1515`（`multi`）、`:767`（`exec`）、`:739`（`discard`）、`:2179`（`watch`）、`:2115`（`unwatch`）、`:1751`（`select`）、`:475`（`clientReply`）、`:487`（`clientTracking`）、`:431`（`clientCaching`）、`:463`（`clientNoEvict`）、`:467`（`clientNoTouch`）、`:191`（`auth`）、`:1055`（`hello`）、`:1635`（`readonly`）、`:1639`（`readwrite`）、`:187`（`asking`）、`:1495`（`monitor`）、`:1587`（`psync`）、`:1919`（`sync`）、`:1627`（`quit`）、`:1659`（`reset`）
  - `f_redis/src/sentinel/sentinel_client_command.cj:1492`（`multi`）、`:744`（`exec`）、`:716`（`discard`）、`:2156`（`watch`）、`:2092`（`unwatch`）、`:1728`（`select`）、`:168`（`auth`）、`:1032`（`hello`）、`:1604`（`quit`）、`:1636`（`reset`）、`:460`（`clientSetname`）、`:1612`/`:1616`（`readonly`/`readwrite`）、`:164`（`asking`）
- **来源**：本次改动（`client_pool_command.cj` 整文件分支新增，blame `d7631c04e7` / `37f65d5695`；`sentinel_client_command.cj` blame 全部指向 `86b08f4879`，master 无该文件）
- **判据**：review-checklist §11（契约与实现不符 / 逻辑错误）、§12.1（跨线程资源/共享状态无隔离）、§10 正确性
- **描述**：池化逐次借还模型不能承载连接级/事务命令；从 `ClientPool` 直接委派和从 `SentinelClient` 委派到任意四类池都同源存在，会把连接状态串扰到任意其他请求，导致静默丢写、事务原子性失效、数据读错库/错权限；同接口的 `ClusterClient` 已对 `multi`/`exec`/`discard`/`unwatch` 显式抛 `RedisErrorException`（`cluster_client_command.cj:786,814,1580,2201`），这两层既未拒绝也未做连接绑定。子轮 part12/19 各自发现，按同一根因合并为一条。

### [严重] `TS.READ` 带 `BLOCK` 时仍走普通池，未走独立阻塞池（ClientPoolCommand / MasterSlavePoolCommand）

- **位置**：`f_redis/src/pool/client_pool_command.cj:2095-2097`、`f_redis/src/pool/master_slave_pool_command.cj:2395-2397`
- **来源**：本次改动（blame `client_pool_command` 为 `d7631c04e7`/`37f65d5695`，`master_slave_pool_command` 为 `a1afaba531`；均未随 `191a1f181`「补齐全部阻塞命令走独立阻塞池（含 XREAD/XREADGROUP 条件阻塞）」更新）
- **判据**：review-checklist §11（契约与实现不符）、§14.1（接线缺失）；规格 `doc/spec/f-redis-client/specs/f-redis/connection-pooling/spec.md:87-110`（阻塞命令 MUST 使用独立连接池，不得占用普通命令连接）、`tasks.md:84`「阻塞走阻塞池」、commit `191a1f181` 全量阻塞命令口径
- **描述**：TS.READ 阻塞形态漏走独立阻塞池，长阻塞占用普通池连接耗尽容量并拖死其他普通命令（两文件同根因，合并为一条）

### [严重] 写命令读己之写标记漏标：阻塞写、多键/目的键、批量写与手工变体大面积未记录 pending write

- **位置**：全部在 `src/pool/master_slave_pool_command.cj`：
  - **完全未调用 `markWriteKey(s)` 的键写命令**：`:305-307` `bitconvert`、`:337-339` `bitroarop`、`:365-367` `blmove`、`:369-371` `blmovem`、`:373-375` `blmpop`、`:377-379` `blpop`、`:381-383` `brpop`、`:385-387` `brpoplpush`、`:389-391` `bzmove`、`:393-395` `bzmpop`、`:397-399` `bzpopmax`、`:401-403` `bzpopmin`、`:1663-1666` `migrate`、`:1702-1705` `mset`、`:1707-1710` `msetex`、`:1712-1715` `msetnx`、`:1783-1786` `pfmerge`、`:2225-2228` `tdigestMerge`、`:2321-2324` `tsCreaterule`、`:2338-2341` `tsDeleterule`、`:2628-2634` `xreadgroup`、`:2750-2753` `zrangestore`、`:2830-2832` `sortStore`、`:2854-2856` `lpopCount`、`:2858-2860` `rpopCount`、`:2862-2864` `spopCount`、`:2886-2888` `bitfieldOps`
  - **只标源键/旧键、漏目的键**：`:323-327` `bitop`（只标 `keys`，漏 `destkey`）、`:767-771` `copy`（标 `source`，漏 `destination`）、`:1565-1569` `lmove`、`:1571-1575` `lmovem`、`:1858-1862` `rename`（标 `key`，漏 `newkey`）、`:1864-1868` `renamenx`、`:1904-1908` `rpoplpush`、`:2092-2096` `smove`、`:2700-2704` `zmove`、`:2706-2710` `zmovemember`（均标 `source`，漏 `destination`）
- **来源**：本次改动（整文件相对 master 新增；blame：`:365-403` 为 `a1afaba531`，其中 `blmovem/bzmove` 的旧 `markWriteKey(source)` 被 `191a1f181`「补齐全部阻塞命令走独立阻塞池」删除而未补回；`:1702-1715` 为 `a1afaba531`/`7d3902ff69`；`:2854-2888` 为 `7d3902ff69` 新增手工变体）
- **判据**：review-checklist §11（语义与契约不符 / 数据错误）、§10 正确性；规格 `doc/spec/f-redis-client/specs/f-redis/connection-pooling/...` 与 `tasks.md:84`「写走主并 markWriteKey(s)、同线程刚写过同一键回主读（读己之写）」
- **描述**：静态确定 —— `MasterSlavePool.markWriteKey` 注释（`src/pool/master_slave_pool.cj:64,170-180`）与 `doExecuteRead`（同文件 `:202-215`）规定：只有本线程 `recentWrites` 含该键时，同线程读才回主（`hasPendingWrite(k)`）；否则默认读从。`verify` 用例 `MasterSlaveReadSplit_test.cj:38-41` 明确断言同线程写后读同键必须得 `M`。上述方法均真实修改对应键或目的键（命令 flags 为 `write`：`MSET`/`MIGRATE`/`COPY`/`LMOVE`/`SMOVE`/`ZMOVE`/`PFMERGE`/`TDIGEST.MERGE`/`ZRANGESTORE`/`LPOP`/`RPOP`/`SPOP`/`BITFIELD`/`BITOP`/`BLPOP` 等，见 `scripts/commands.json`），但成功后不写标记或只标未被修改的源键；同线程随后 `GET`/`RANGE`/`XRANGE` 等这些键会读从库，得到写前旧值（从库复制延迟期间数据错误）

### [严重] 只读命令的读己之写判定遗漏键参数：Ro 脚本 / LCS key2 / XREAD 非阻塞读忽略待写键

- **位置**：`src/pool/master_slave_pool_command.cj:825-827`（`evalshaRo`）、`:829-831`（`evalRo`）、`:865-867`（`fcallRo`）均调 `doExecuteRead(None, ...)` 完全丢弃 `keys`；`:1547-1549`（`lcs`）只传 `Some(key1)`，忽略 `key2`；`:2621-2626`（`xread` 非阻塞分支）调 `doExecuteRead(None, ...)` 忽略 `streamsKeys`
- **来源**：本次改动（blame：`a1afaba531` 引入读分流与读己之写路由；`191a1f181` 只加阻塞分支，非阻塞分支仍为 `None`）
- **判据**：review-checklist §11（契约与实现不符）、§10 正确性；`tasks.md:84`「同线程刚写键后读同键回主（读己之写）」
- **描述**：静态确定 —— 这些命令都是只读带键命令：`EVAL_RO`/`EVALSHA_RO`/`FCALL_RO` 的脚本可读写 `keys` 列表中的键（`keys!: Array<String>` 在签名中显式给出）；`LCS` 同时读 `key1` 与 `key2`；`XREAD` 读 `streamsKeys`。`doExecuteRead(None, ...)` 因 `key` 为 `None` 跳过 `hasPendingWrite`（`master_slave_pool.cj:210-216`），直接尝试从库；`lcs` 只检查 `key1`，`key2` 待写标记被忽略。后果：同线程刚 `SET key2`/`XADD stream`/`EVAL` 改 `keys[k]` 后，随后 `LCS key1 key2`、`XADD`→`XREAD`（非阻塞）、`EVAL_RO` 读该键会从从库读旧值，违反读己之写契约（`MasterSlaveReadSplit_test` 只覆盖 `get/set` 单键）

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
- **描述**：静态确定 —— 写命令在本文件内自己调 `doExecuteOn`/`doExecuteBlockingOn`，随后应调用 `markWriteKey` 登记真正被写的键；上述 8 处把只读 `keys` 传入 `markWriteKeys`（`bitop` 甚至把 `destkey` 放在 `__allKeys` 校验里却没登记），`destination`/`destkey` 查不到 pending write；阻塞 10 命令在 master 上弹出/移动了元素却无任何登记；`markWriteKey` 只保留每线程 128 键（`master_slave_pool.cj:176-179`），只读/源键被误登记还会把真正的写键挤出窗口。

### [严重] 委派层无锁读取/重复查表 `masters`：并发摘分片时丢结果、泄连接、命令成功后抛错与 HashMap 竞态

- **位置**：
  - 辅助函数多次查表：`f_redis/src/pool/multi_master_slave_pool_command.cj:36/39/42`（`doExecuteOn`：借出、成功归还、失败归还各一次 `masters[peer]`）、`:49`（`doExecuteReadOn`）、`:54`（`doExecuteReadKeysOn`）、`:62/65/68`（`doExecuteBlockingOn`）
  - 全部写命令后置标记查表：如 `:132/144/151/178/283/310/...`（全文 195 处 `masters[`，无一处持锁）
  - `keys()` 无锁遍历并做网络 I/O：`:1709-1717`（`:1711 for ((_, __mp) in masters)`）
- **来源**：本次改动（分支新增；`blame :36/:39/:42` 等为 `2db8f8022`）
- **判据**：review-checklist §12.1（共享可变状态无保护、迭代与修改并发、检查-然后-写入）、§11（资源不对称/错误处理/成功响应被异常替换）；`design.md` §14.3 已明确仓库内普通 `HashMap` 读写必须同一把锁；写入方：`multi_master_slave_pool.cj:111-151` `markUnavailable`（`synchronized(mutex)` 内 `p.close()` 后 `masters.remove(peer)` 或恢复替换）、`:92-101` `removeShard`、`:267-276` `close()` 的 `masters.clear()`
- **描述**：静态确定（触发条件为并发 `markUnavailable(..., unavailable=true, kickUnavailable=true)` / `close()` / `removeShard` 与命令并发，均为公开可达路径）—— 本文件读取 `masters` 完全不持 `MultiMasterSlavePool.mutex`，且 `peerOf`/`requireSameNode` 返回 peer 后锁已释放，后续 `masters[peer]` 是典型的检查-然后-使用窗口：
  1. `doExecuteOn`/`doExecuteBlockingOn` 成功路径在 `try` 内再次查表执行 `release`（`:39`/`:65`），若期间该分片被摘除，此处抛 HashMap 未命中异常进入 `catch`，已完成的命令结果被丢弃（阻塞弹出/移动已改变 Redis 数据，调用方却收到异常），随后 `:42`/`:68` 的 `releaseAfterFailure` 再次查表同样抛错，连接既未归还也未 `close()`，原始异常也被替换；阻塞命令窗口可达 `timeout` 秒级，与摘节点重叠概率高。
  2. 所有写命令执行完 `doExecuteOn` 后再查 `masters[__peer].markWriteKey`（如 `:132`、`:381`）：若该 peer 刚被摘除/恢复替换，命令已在服务端生效但调用方收到 HashMap 异常，且写键未登记，后续读己之写也失效。
  3. `keys()` 在无锁状态下遍历 `masters` 并在遍历中逐个发 `KEYS` 网络 I/O；其他线程 `masters.remove/clear` 与之并发导致未定义行为/迭代失效。
  4. 异常类型为底层 HashMap 未命中错误，而非 `PoolExhaustedException`/`RedisException` 契约错误。

### [严重] #1 每条带超时命令都 spawn 一个休眠看门狗线程，线程数随 QPS×超时线性增长

- **位置**：`f_redis/src/resp/resp.cj:131-146`（`readWithTimeout` 内 `spawn { sleep(d); ... }`）、`f_redis/src/resp/resp.cj:45-52`（建连看门狗）、`f_redis/src/resp/resp.cj:64`（握手每个步骤再走一次 `readWithTimeout`）
- **来源**：本次改动（`resp.cj` 为 feature/redis 新增）
- **判据**：review-checklist §5（无界任务/长期持有）、§12.1（有界性）
- **描述**：静态确定 —— 每次 `readWithTimeout(Some(d))` 都新建仓颉线程并 `sleep(d)`；成功读取后只 `done.store(true)`，线程仍睡满 `d` 才退出。放大路径：`facade.cj:78` 等门面工厂默认 `commandTimeout: Some(30 * Duration.second)`，即生产默认每条命令都 spawn 一个睡 30s 的线程。按文档默认仓颉线程栈 `cjStackSize=128KB`（`cangjie_docs/docs/dev-guide/source_zh_cn/Appendix/runtime_env.md:180-188`）估算，1000 QPS 时并发存活线程约 3 万、仅栈预留约 3.8GB；即使 100 QPS 也有约 3000 线程。另有边界竞态：看门狗检查 `!done.load()` 与读取线程 `done.store(true)` 之间若超时刚好到点，命令返回成功但连接已被关闭

### [严重] #2 解码器按服务端给出的长度直接 `ArrayList(size)` 预分配，且无最大帧/行上限

- **位置**：`f_redis/src/resp/resp2_decoder.cj:149`（`ArrayList<Reply>(n) { _ => parse() }`）、`f_redis/src/resp/resp3_decoder.cj:244,246,258`（map/items/attributes）、`resp2_decoder.cj:90-101` / `resp3_decoder.cj:102-113`（`readLine` 无长度上限）、两文件 `feed` 无缓冲上限
- **来源**：本次改动
- **判据**：review-checklist §5（按不可信长度预分配、无界容器）
- **描述**：静态确定 —— std 文档 `ArrayList.init(size, initElement)` 明确“根据参数 size 设置 ArrayList 的容量”（`collection_package_class.md:928-943`）。服务端只需发送 `*1000000000\r\n`（或 RESP3 `%1000000000\r\n` / `>...` / `|...`）即可在还没收到任何元素前先分配 8GB 级槽位，随后 `parse()` 抛 `IncompleteFrame` 也无济于事；`readLine` 在无 CRLF 的持续输入下缓冲区只增不减（同时每次 `next()` 从头重扫，见优化方案 #2）

### [严重] #3 嵌套聚合解析递归无深度上限，可被畸形帧打爆栈

- **位置**：`f_redis/src/resp/resp2_decoder.cj:144-150`（`parseArray` → `parse`）、`f_redis/src/resp/resp3_decoder.cj:238-262`（`parseAggregate`/`parseAttribute` → `parse`）
- **来源**：本次改动
- **判据**：review-checklist §4（无界递归，深度由输入决定）
- **描述**：静态确定 —— 两个解码器的递归调用没有任何深度计数或上限，服务端发送 N 个嵌套的 `*1\r\n`（RESP3 可为 `*1\r\n`/`|1\r\n`）即可把栈深度打到 N；仓颉线程默认栈 128KB，万级深度即可栈溢出崩溃

### [严重] #4 RESP3 double 解析不支持 `inf`/`-inf`/`nan`，且指数循环由输入决定无上限

- **位置**：`f_redis/src/resp/resp3_decoder.cj:143-194`（`digits == 0` 判定在 `:170-172`，指数循环 `for (_ in 0..exp)` 在 `:187-191`）
- **来源**：本次改动
- **判据**：review-checklist §11（边界 / 合法输入被拒）、§6.4（输入驱动的低效循环）
- **描述**：静态确定 —— RESP3 double 合法形式含 `,inf\r\n`、`,-inf\r\n`、`,nan\r\n`，当前 `parseFloat` 对 `inf/nan` 因 `digits == 0` 抛 `invalid double`，导致 `ZSCORE`（成员分值 ±inf）等命令在 RESP3 下直接失败；`exp` 来自 `parseInteger` 后的数字，`,1e9223372036854775807\r\n` 会循环约 9e18 次（CPU 挂死），`exp` 溢出为负时又静默当 0 处理

### [严重] #5 Subscription 在 RESP2 回落连接上静默丢弃全部订阅消息与确认

- **位置**：`f_redis/src/resp/subscription.cj:191-211`（`readLoop` 中 `case _ => ()` 在 `:208`）；关联 `handshake.cj:93-99`、`resp.cj:69-72`（回落 RESP2 后换 `Resp2Decoder`）、`resp2_decoder.cj:144-150`（RESP2 订阅消息是 `*3` 数组）
- **来源**：本次改动
- **判据**：review-checklist §11（契约不符 / 数据丢失）、§13（与 docs/01:20、docs/08:90 及 README“兼容 RESP2 帧解析”矛盾）
- **描述**：静态确定 —— RESP2 的 pub/sub 推送是普通数组（`message`/`pmessage`/`subscribe` 均为 `*N`），`Resp2Decoder` 产出 `ReplyArray`；`readLoop` 只 `case push: ReplyPush`，其余 `case _ => ()` 直接丢弃。连接握手对 Redis < 6 或 `NOPROTO` 必然回落到 RESP2，此时 `next()` 永远取不到消息且 `isClosed()` 仍为 false

### [严重] #6 订阅负载含非 UTF-8 字节时读线程因未捕获异常死亡，订阅假死；payload 声明为 String 不符二进制安全契约

- **位置**：`f_redis/src/resp/subscription.cj:193-209`（`translate(push)` 在 try 块之外，`:207`）、`subscription.cj:213-235`（`textValue()` → `String.fromUtf8`）、`f_redis/src/resp/resp_types.cj:154-156`（`ReplyBulk.textValue`）
- **来源**：本次改动
- **判据**：review-checklist §3（异常被逃逸/静默失效）、§11（二进制安全）、§13（docs/04:214 承诺 `payload: Array<Byte>` 二进制安全）
- **描述**：静态确定 —— std 文档 `String.fromUtf8` 对不符合 UTF-8 序列的字节数组抛 `IllegalArgumentException`（`core_package_structs.md:6368-6388`）。`readLoop` 的 `try` 只包 `resp.readRawFrame()`，`translate` 抛异常后线程直接退出，既不置 `readerStopped`/`closed` 也不 `resp.close()`；随后 `next()` 永远轮询/超时返回 `None`，`isClosed()`/`isStopped()` 仍为 false。`MultiSubscription.pump` 因 `sub.next(None)` 永不返回而一起卡死

### [严重] #7 订阅队列无界增长，消费变慢或停止时必然 OOM

- **位置**：`f_redis/src/resp/subscription.cj:45,233-235`（`queue` 无上限 `add`）、`f_redis/src/resp/multi_subscription.cj:28,110-115`（聚合队列同样无上限，且与各 `Subscription.queue` 形成双份积压）
- **来源**：本次改动
- **判据**：review-checklist §5（无界容器，无拒绝路径）
- **描述**：静态确定 —— `readLoop`/`pump` 只要收到帧就无限 `queue.add`，没有容量上限、丢弃策略、阻塞背压或告警；`MultiSubscription` 还把每个子队列的消息再拷入聚合队列，积压期间两份常驻。每个 `PubSubMessage` 持有 3-4 个 String，高频频道下内存随积压线性增长直至 OOM

### [严重] #8 Subscription 写 socket 无锁：mutex 只保护本地集合，`resp.submit` 在锁外并发调用

- **位置**：`f_redis/src/resp/subscription.cj:59-68`、`70-79`、`82-100`、`102-120`（`synchronized` 块结束后才 `resp.submit`）、`163-189`（`close()` 锁外两次 `resp.submit` 与 `resp.close`）
- **来源**：本次改动
- **判据**：review-checklist §12.1（共享可变状态无保护、数据竞争）、§12.2
- **描述**：静态确定 —— 两个线程同时调用 `subscribe`/`unsubscribe`/`psubscribe`/`punsubscribe`，或 `close()` 与任一订阅方法并发，都会并发进入 `Resp.submit` → 同一个 `TcpSocket.write`；`Resp` 文档明确非线程安全、单线程使用（docs/08:121）。RESP 帧可能交错写出，破坏协议流；`close()` 的 `resp.close()` 也可能与 `submit` 写并发

### [严重] #9 Resp 写失败路径置 `closed=true` 却不关 socket，`close()` 又在 `closed=true` 时跳过 `socket.close()` → fd 泄漏；pipeline 写异常完全未处理

- **位置**：`f_redis/src/resp/resp.cj:94-99`（execute）、`109-114`（executeBytes）、`161-166`（submit）只 `closed.store(true)` 不 `socket.close()`；`resp.cj:233-238` 的 `close()` 以 `if (!closed.load())` 守卫，导致上述路径之后 `close()` 变成 no-op；`resp.cj:200-217`（pipeline 的 `socket.write` 未包 try，失败后连 `closed` 都不置）
- **来源**：本次改动
- **判据**：review-checklist §11（资源不对称 / 错误处理缺失）
- **描述**：静态确定 —— 写失败（对端 RST、broken pipe、超时看门狗已关 socket）后 `closed` 变 true、socket 句柄未关闭；之后调用方/池调用 `close()` 因 `closed` 已 true 直接返回，fd 永久泄漏直到进程退出；pipeline 写失败后连接仍被当作未关闭状态，可能归还池继续使用半包连接

### [严重] #10 `normalizeReply` 把 ZRANGE 系列 WITHSCORES 归一成嵌套对，但 SingleClient 这些方法用 `asStringList` 读取 → `withscores=true` 必抛

- **位置**：`f_redis/src/resp/normalize.cj:38-42`（`ZRANGE|ZREVRANGE|ZRANGEBYSCORE|ZREVRANGEBYSCORE` + `hasWithScores` → `asPairs`）、`normalize.cj:85-106`；调用方 `src/client/single_client.cj:6114,6128-6129`（`zrange`）与 `6150-6158`（`zrangebyscore`）均 `return asStringList(r)`（范围外引用）
- **来源**：本次改动
- **判据**：review-checklist §11（契约不符 / 逻辑错误）
- **描述**：静态确定 —— RESP2 扁平 `[m1,s1,m2,s2]` 被 `asPairs` 折成 `[[m1,s1],[m2,s2]]`，RESP3 服务端本就返回嵌套对；`asStringList` 对 `ReplyArray` 元素走 `else throw unexpected("string element", item)`（`convert.cj:104-120`）。因此 `zrange(..., withscores: true)`/`zrangebyscore(..., withscores: true)` 只要结果非空就抛 `RedisErrorException`；空结果才偶然成功

### [严重] #11 解码协议错误（非法前缀/非法数字/非法 UTF-8 行/属性负数）不回滚 pos、不关闭连接，连接会带错位缓冲回池

- **位置**：`f_redis/src/resp/resp2_decoder.cj:46-56`（只 catch `IncompleteFrame`，其他异常时 `pos` 已前进）、`:87,123`；`f_redis/src/resp/resp3_decoder.cj:38-48`、`:80,99,171,257-258`；`f_redis/src/resp/resp.cj:241-267`（`readReply` 未捕获 `decoder.next()` 的异常，也未关闭 socket）
- **来源**：本次改动
- **判据**：review-checklist §11（错误处理缺失 / 连接状态未知，docs/08:131-132 要求判死关连接）
- **描述**：静态确定 —— 例如服务端发 `Q1\r\n`：`Resp3Decoder.parse` 在 `pos += 1` 后抛 `RedisErrorException`，`next()` 不恢复 `pos`、不 compact；`Resp.readReply` 直接让异常冒泡，`closed` 仍 false，连接被池视为可用；下一条命令从剩余字节继续解析，必然错位。`parseAttribute` 遇 `n<0` 抛 `ArrayList` 的 `IllegalArgumentException`，同样不是 `RedisErrorException`/`IncompleteFrame`；非法 UTF-8 的 simple/error 行在 `readLine` 内抛 `IllegalArgumentException`

### [严重] `closed`、监听线程与 `dataPool` 关闭路径缺少同步，存在竞态与资源泄漏

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:54`、`:586-623`、`:796-813`、`:305-338`
- **来源**：本次改动
- **判据**：review-checklist §12.1 并发安全（共享可变状态无保护、检查-然后-写入、异步语义）/ §11 资源清理不对称
- **描述**：两个并发 `close()` 会同时通过检查并重复关闭；`close()` 与任意命令/刷新/启动操作并发时可能出现后台线程泄漏、连接与新数据池泄漏、`dataPool` 数据竞争。正常单线程使用不触发，但该类本身以多把 `Mutex`/原子状态设计为多线程共享对象，事件监听线程与业务线程必然并发。

### [严重] `sendSentinel` 未把 `timeout` 传给控制命令，Sentinel 无响应时无限阻塞并拖死数据面

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:208`（另见 `:375`、`:378`、`:447`、`:450`、`:555`；超时默认值 `:75`、`:100`、`:133`）
- **来源**：本次改动
- **判据**：review-checklist §11 错误处理缺失 / §12.2 锁内 I/O；`Resp.readWithTimeout(None)` 直接 `readReply()` 无看门狗（`f_redis/src/resp/resp.cj:124-126`）
- **描述**：构造器默认 `timeout = None`，门面默认 30s 但控制面从未使用该值；Sentinel 进程假死/网络半开时，单个控制命令即可挂死整个 `SentinelClient` 及所有并发命令，而不是在超时后抛 `ConnectionException` 并轮转下一个 Sentinel 地址。

### [严重] 多主拓扑中“主不可达且无可达从”的分片被直接剔除，哈希环缩容导致键迁移到错误主节点

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:426-464`（`:454-463`）、`:471-517`
- **来源**：本次改动
- **判据**：review-checklist §11 正确性 / 契约与规格不符；design §18.3（`kickUnavailable=false` 保留环位置、不迁移键）
- **描述**：多 `masterName` 场景按主节点哈希环分片；某个主宕机且无可达从时，其环位置被删除，原本路由到该主的键全部迁移到其他主节点。默认 `kickUnavailable=false` 下契约要求保留环位置、命中该分片的命令失败而不迁键；当前行为会让读写落到错误主节点（可能写入错误分片/读不到已有数据），且 `isUnavailable(失联主)` 返回 `false`、`markUnavailable(失联主, false)` 抛未知分片。

### [一般] `MasterSlavePool` 连接预算在 README/design 中写成“只为 active 建池”，与实现及 connection-pooling 规格的“从池懒建”相反

- **位置**：`README.md:79`、`README_en.md:79`、`doc/spec/f-redis-client/design.md:353`、`doc/spec/f-redis-client/design.md:578`；对照 `doc/spec/f-redis-client/specs/f-redis/connection-pooling/spec.md:12-13`、`src/pool/master_slave_pool.cj:62,151,221`
- **来源**：本次改动（blame：`README.md:79` 为 `e0121225cd`，`design.md:246` 为 `ae411d019f`，均在 feature/redis 分支）
- **判据**：review-checklist §13（API / 配置 / 默认值与实现不符、规格与实现漂移）
- **描述**：静态确定 —— `MasterSlavePool` 实际持有 `replicaPools: HashMap<String, ClientPool>`（`master_slave_pool.cj:62`），`replicaPoolFor()` 在首次读分流时按从节点懒建 `ClientPool`（`:151`），读路径遍历 `replicaOrder` 逐从借用（`:217-244`）；规格 `connection-pooling/spec.md:23` 也明确常驻连接上界为 M×(1+被访问从节点数)。README/design 的“只为 active 建池 / 其余节点只保留 EndpointConfig 不建连接”表述错误，读者按 README 的连接预算估算会漏算从节点池，得出远低于实际的连接数上界

### [一般] design §13.6/§13.7 描述的 `BlockingPool`、`ClientPool.blocking(...)` 与 `maxSize = 64` 默认值与实现不符

- **位置**：`doc/spec/f-redis-client/design.md:246`、`doc/spec/f-redis-client/design.md:254-259`；对照 `src/pool/client_pool.cj:97-110,134`
- **来源**：本次改动（blame：`design.md:246` 为 `ae411d019f`）
- **判据**：review-checklist §13（文档过期 / API 与默认值与源码不符）
- **描述**：静态确定 —— 源码中不存在 `BlockingPool` 类型，也不存在 `ClientPool.blocking(...)` 静态预设工厂（全仓搜索 `ClientPool.blocking` / `static func blocking` 零命中）；阻塞池是 `ClientPool.blockingPool()` 私有方法内懒建的 `Pool<SingleClient>`，`setMaxSize(4)`（`client_pool.cj:107`），`borrowBlocking()` 固定 100ms 超时（`:134`）。design §13.6 行 246 写 `maxSize = 64`、行 254-259 表格写 `ClientPool.blocking(...)` 工厂，与实现及同文档 §13.7 表（maxSize 4）自相矛盾

### [一般] Sentinel 规格承诺“订阅拓扑事件并配合定期全量刷新”，实现无定期全量刷新

- **位置**：`doc/spec/f-redis-client/specs/f-redis/sentinel-topology/spec.md:102`；对照 `src/sentinel/sentinel_client.cj:48-76,291-305,586-725`
- **来源**：本次改动（功能完备性，非 blame 回归）
- **判据**：review-checklist §14.1（承诺了但没实现）、§13（规格与实现漂移）
- **描述**：静态确定 —— 规格 `sentinel-topology/spec.md:102` 写“客户端 SHALL 通过订阅拓扑事件并配合定期全量刷新维持拓扑视图”；`SentinelClient` 中无 `Timer` / `refreshInterval` / 周期刷新线程，仅有：事件监听 `startEventListener()`/`eventLoop()` 订阅 `PSUBSCRIBE *` 后按事件触发 `refreshShard()`（`:586-725`）、监听连接断开重连后刷新一次（`:659`）、降级态 `shard()` 1s 节流重探测（`:291-305`）。正常态下若无 Sentinel 事件（事件丢失或断线期间漏收后重连已有一次，但事件通道正常却不推送时）不会定期全量校准拓扑，与规格承诺不符

### [一般] README 未覆盖若干已公开的关键 API/能力

- **位置**：`README.md:5-14`（能力表与门面/连接预算章节）、`README_en.md:5-14`；对照 `src/pool/key_iterator.cj:30-124`、`src/facade/facade.cj:206,270`、`src/sentinel/sentinel_client.cj:586,604,725,770`、`doc/spec/f-redis-client/specs/f-redis/connection-pooling/spec.md:68-85`
- **来源**：本次改动
- **判据**：review-checklist §14.2（公开 API 未文档化）
- **描述**：静态确定 —— README 全文检索不到以下公开符号/能力：`KeyIterator` 与 `MultiPool.keyIteratorByScan`/`keyIteratorByKeys`（规格 connection-pooling §全库键遍历 要求“统一的键迭代器对外提供遍历能力”，且 tasks CRITICAL#4 已标 `KeyIterator` 改 public）、静态拓扑哨兵 `Redis.sentinel(shards: Array<MasterSlaves>)` 与 `StaticSentinelClient`（facade 规格有明确 Scenario，README 的 6 拓扑示例只给了 `Redis.sentinel(EndpointConfig, "mymaster")`）、`SentinelClient.startEventListener()/stopEventListener()`（哨兵自愈能力）、`markUnavailable()/isUnavailable()` 手动不可用开关、`Redis.broadcast(client, command, args)`。使用者仅看 README 不知道这些能力存在或如何调用

### [一般] docs/09 门面 API 与实现全面不符，示例代码无法编译

- **位置**：`f_redis/docs/09-门面API设计.md:10-24`、`:35-53`、`:62-68`、`:102-124`；实现 `f_redis/src/facade/facade.cj:30-52`、`:74-320`
- **来源**：本次改动（实现侧 `facade.cj` 为分支新增文件，`git log master..HEAD -- f_redis/src/facade/facade.cj` 有多笔提交；`docs/09` 只在 `84b394aef` 追加 `kickUnavailable` 一行，主体仍为 master 前草案）
- **判据**：review-checklist §13（API/配置/默认值与源码不符、示例不能用）
- **描述**：按 `docs/09` 写的示例 `Redis(poolOptions: ...)`、`redis.single("10.0.0.1", 6379)`、`MasterSlaves("10.0.0.1", 6379, [...])` 全部不能编译；门面实际缺 `PoolOptions`/凭据集中入参，新增的 `masterSlave`/`multiMasterSlave`/`subscription`/`multiSubscription`/`broadcast` 文档未覆盖，使用者无法按文档接入。

### [一般] 池/主从对象模型与参数默认值文档漂移（SinglePool/MasterSlaveClient/PoolOptions 不存在，阻塞池 checkOnReturning 实际为 true）

- **位置**：`docs/01-总体设计.md:62,72-76,86,93-96`；`docs/04-连接池设计.md:35-43,50-64,90-95,119-130,148-158,429-446,478-483,498-507`；`docs/07-待确认清单.md:P1,P8,P17,P18,P3/C20`；实现 `src/pool/client_pool.cj:50-120,128-135,264-285`、`src/pool/master_slave_pool.cj:55-90,130-170`
- **来源**：本次改动（`ClientPool` 等实现为分支新增/重写，`grep -rn "SinglePool\|MasterSlaveClient\|PoolOptions\|switchMaster\|masterAlive" f_redis/src` 全部 0 命中；文档相关段落 blame 在 master 前）
- **判据**：review-checklist §13（API/默认值与源码不符）
- **描述**：类名、构造函数、默认值、检查开关都与代码不同；按文档参数名调用（如 `PoolOptions(...)`、`switchMaster`）无法编译，按文档默认值估算容量会相差 4 倍（16 vs 64）且归还探活策略被误判。

### [一般] retryOnWrite 与重试契约在实现中完全不存在

- **位置**：`docs/04-连接池设计.md:537-560`（§8.1）、`docs/01-总体设计.md:103-108`、`docs/05-Sentinel设计.md:75`、`docs/06-Cluster设计.md:132-134`、`docs/07-待确认清单.md:43-48(P6),189(C11)`、`docs/09-门面API设计.md:15`；实现全包
- **来源**：本次改动（`retryOnWrite` 在 `f_redis/src` 的 `grep -rni "retryOnWrite"` = 0；`doc/spec/f-redis-client/design.md` 已记 C11 由 §15.4 废止，但 `docs/` 未同步）
- **判据**：review-checklist §13（文档承诺 API/行为与实现不符）、§14（承诺了但没实现）
- **描述**：文档详细规定重试矩阵（“发送前失败重试/发送后超时写命令不重试”“MOVED/ASK 必重试”），并让调用方传 `retryOnWrite`；实际既无该参数也无自动重试，按文档编写的调用代码编译失败，且调用方会误以为重试已被客户端托管。

### [一般] 一致性哈希环数据结构、虚拟节点命名与路由方向与文档不符

- **位置**：`docs/04-连接池设计.md:243-247`、`:256-261`、`:264`、`:314-329`；实现 `src/ring/ring.cj:41-86,89-120`
- **来源**：本次改动（`ring.cj` 分支内新增，提交 `822a774f1`/`2ce85d0d6`；文档行 blame `e4d63c9` 等为 master 前）
- **判据**：review-checklist §13（规格与实现漂移）
- **描述**：文档不仅描述过时，还给出与实现相反的哈希输入与查找方向；任何按文档做跨实现兼容或单测固定向量的方案都会得到不同归属。

### [一般] KeyIterator 承诺的公开 API 与能力未实现，签名与示例不可用

- **位置**：`docs/04-连接池设计.md:362-394`、`docs/07-待确认清单.md:15(P2),185(C7)`；实现 `src/pool/key_iterator.cj:30-127`
- **来源**：本次改动（`key_iterator.cj` 分支内新增 `2f330b0ea`/`4a17abd75`；文档行 blame master 前）
- **判据**：review-checklist §13（API 不符/示例不能用）、§14（承诺了但没实现）
- **描述**：调用方无法按文档做 `for (k <- it)`、去重开关、分批拉取、`close()` 释放或二进制键遍历；`SCAN` 跨节点遍历的公开能力实际缩水为手动传节点名+回调。

### [一般] RESP 层可见性、归一化范围与 pipeline 签名与文档相反/不符

- **位置**：`docs/08-RESP层设计.md:7,11-16,18-45,47-48,93-103,124`、`docs/07-待确认清单.md:126-133(P16),197(C19)`；实现 `src/resp/resp_types.cj:27,47,218`、`src/resp/subscription.cj:19,42`、`src/resp/multi_subscription.cj:25`、`src/resp/normalize.cj:28-44`、`src/resp/resp.cj:200`
- **来源**：本次改动（`resp` 包为分支重写；`docs/08` 自 master 未改，blame `9765fe3ce`）
- **判据**：review-checklist §13（文档承诺与实现相反/规格漂移）
- **描述**：对外 API 面与文档完全相反（文档说不可见/无 public，实际公开 4 个类型）；RESP2 下 `XPENDING`/`XINFO` 扁平数组未按表归一，可能使依赖 `ReplyMap` 的转换路径行为与文档不一致；按 08 写 `pipeline` 调用编译失败。

### [一般] RedisValue/T/PendingReply 返回类型契约自相矛盾且与实现不符

- **位置**：`docs/01-总体设计.md:124-140`；`docs/02-命令接口规范.md:88-111,113-137`；`docs/04-连接池设计.md:339,385`；`docs/03-命令覆盖清单/array.md:25,78`、`bitmap.md:25,37,40`、`cluster.md:13,28,30,40,53`、`connection.md:13,45`；实现 `src/value/pending_reply.cj:29`、`src/command/arraycommand.cj:38`、`bitmapcommand.cj:25,31,32`、`clustercommand.cj:26,41,53,55`、`connectioncommand.cj:26`、`genericcommand.cj:37,55`
- **来源**：本次改动（`PendingReply` 为分支内 T3.4 落地，`PendingReply` 文档 grep 为 0；04/01 矛盾段为 master 前）
- **判据**：review-checklist §13（文档与实现不一致、文档内自相矛盾）
- **描述**：按文档实现调用方会引用不存在的 `RedisValue`/`T` 类型；新公开类型 `PendingReply` 无文档，用户不知道未定型命令不再抛异常而返回包装对象，也不知道如何取值。

### [一般] Sentinel(05) 与 Cluster(06) 设计文档的类型/API 与实现不符

- **位置**：`docs/05-Sentinel设计.md:8-17,43-57,64-77,98-143`；`docs/06-Cluster设计.md:56-62,66-93`；实现 `src/sentinel/sentinel_client.cj:32-132,228-335,527,725`、`src/sentinel/static_sentinel_client.cj:35`、`src/cluster/slot_table.cj:22-162`、`src/cluster/cluster_client.cj:38-75`
- **来源**：本次改动（sentinel/cluster 在分支内重写，`git log master..HEAD` 多笔；05/06 文档自 master 未改）
- **判据**：review-checklist §13（API 签名与源码不符）
- **描述**：按 05/06 写出的任何组合、槽表查询或初始化代码均不能编译；静态拓扑哨兵 `StaticSentinelClient` 与 `GroupOptions` 也未在文档出现。

### [一般] 03 命令覆盖清单与实现计数/签名不一致（bitfieldOps 漏记、auth 签名、607/599 口径）

- **位置**：`docs/03-命令覆盖清单/00-索引.md:3,5,15`；`docs/03-命令覆盖清单/bitmap.md:3,7,25-82`；`docs/03-命令覆盖清单/connection.md:25-37,43`（`auth`）；`docs/03-命令覆盖清单/array.md:3-7`；`docs/02-命令接口规范.md:5,32,62-63,178,196`；`docs/01-总体设计.md:5,62`；实现 `src/command/bitmapcommand.cj:25-33`、`connectioncommand.cj:25-26`、全部 `src/command/*.cj`
- **来源**：本次改动（03 文件在 `7d3902ff6`/`2ce85d0d6` 有 diff；`bitfieldOps` 为 `7d3902ff6` 新增变体，`auth` 签名在 `single_client.cj:394` 与接口 `connectioncommand.cj:25` 确认；607 条为文档旧口径）
- **判据**：review-checklist §13（API 与源码不符）、§14（公开 API 未覆盖）
- **描述**：bitmap 公开变体方法未进文档；connection 骨架无法按文档实现；命令总数与“607 个方法都抛 `UnavailableNodeException`”的承诺和实际 599/614 口径矛盾。

### [一般] 07 待确认清单状态、统计与约束条目过期且自相矛盾

- **位置**：`docs/07-待确认清单.md:3,43-48,60-65,91-94,135-149,159-165,175-199`；`docs/03-命令覆盖清单/00-索引.md:5`；`docs/README.md:19-21`
- **来源**：混合 —— 07 头部“13 项/P1~P13/C5~C17”、P11“151/607 已定”自 master 未改（blame `4eb99fa9`/`c710cfa6`，存量）；本次分支把 00-索引改为“551/607 已定、56 条 T”却未同步 07；同文件实际已有 P1~P22、C1~C22
- **判据**：review-checklist §13（文档自相矛盾/过期）；§14（约束/决策未反映实现）
- **描述**：评审首先阅读的“已定决策清单”本身给出 3 套互相矛盾的进度/条目数，且多条“已定”约束已与代码相反；按 P8 配置阻塞池会得到 `Duration.Zero`（文档 04:156 自己说明会让池空时永远借不到），按 P17 会误判归还检查策略。

### [一般] docs/02 承诺的二进制 `Array<Byte>` 重载未实现

- **位置**：`docs/02-命令接口规范.md:94,132`、`docs/07-待确认清单.md:91(P11),194(C16)`；实现 `src/command/*.cj`、`src/client/single_client.cj:86`、`src/pool/client_pool.cj:229`
- **来源**：本次改动（命令接口在分支内重生成，文档行描述自 master 前）
- **判据**：review-checklist §14（承诺了但没实现）；§13
- **描述**：使用方拿到非 UTF-8 的键/值无法按文档调用对应命令重载，只能绕到 `rawExecuteBytes` 手工拼命令名，文档承诺的二进制安全命令层不存在。

### [一般] UnavailableNodeCommand 声明/构造契约与文档不符

- **位置**：`docs/02-命令接口规范.md:169-199`、`docs/07-待确认清单.md:20-24(P3),186(C8)`、`docs/01-总体设计.md:117-120`、`docs/05-Sentinel设计.md:77`；实现 `src/command/unavailable.cj:24-40`
- **来源**：本次改动（`unavailable.cj` 在分支内重构；文档行 blame `0a4e39ba`/`e4d63c9` 为 master 前）
- **判据**：review-checklist §13（API 签名/可见性不符）
- **描述**：按文档无法构造（两参被拒），且构造可见性契约失效（外部可构造）；异常消息没有强制 `host:port` 格式。

### [一般] 关闭后调用命令的异常类型与 §5.7 契约不符

- **位置**：`docs/01-总体设计.md:146`、`docs/04-连接池设计.md:532`；实现 `src/pool/client_pool.cj:131-132,180-181`、`src/pool/master_slave_pool.cj:154,204,323,355,385`、`src/pool/multi_pool.cj:145-146,204-205,213-214,230-231,250-251,313-314`、`src/pool/multi_master_slave_pool.cj:113-114,213`、`src/resp/resp.cj:92,107,159,175,202`
- **来源**：本次改动（池层实现在分支内重写；文档 §5.7 自 master 前）
- **判据**：review-checklist §13（契约与实现不符）
- **描述**：上层若按文档只捕获 `ConnectionException` 处理关闭态，会漏捕池层的 `PoolExhaustedException` 并误判为“池耗尽可重试”，与关闭语义冲突。

### [一般] 03 命令覆盖清单的「接口骨架」与 `src/command` 真实接口大面积不一致（生成器双路径漂移）

- **位置**：
  - `f_redis/docs/03-命令覆盖清单/json.md:6,12-36,42-123`；对照 `f_redis/src/command/jsoncommand.cj:25-49`
  - `f_redis/docs/03-命令覆盖清单/pubsub.md:32,42-47`、`f_redis/docs/03-命令覆盖清单/server.md:154,164`；对照 `f_redis/src/command/pubsubcommand.cj:24-34`（9 个方法）、`f_redis/src/command/servercommand.cj`（89 个方法）
  - 生成器：`f_redis/scripts/gen_commands.py:2410-2471`（文档 `main()` 路径）与 `f_redis/scripts/gen_commands.py:913-956`（源码 `rows_of()` 路径）、`:994-995`（排除 8 条命令）、`:932-934`（JSON 特判）、`:1051-1059`（位置/命名形参重排）、`:803-832`（剔除形状变体参数）、`:1110-1136`（`--check-cj`）、`:2528-2552`（`--check`）
- **来源**：本次改动（本分支新增/刷新全部 03 清单与生成器）
- **判据**：review-checklist §13（API / 参数与源码不符、示例代码不能用、文档过期）+ §14.1
- **描述**：03 清单是使用者按分类查阅客户端 API 的入口，其“接口骨架（`fountain::f_redis.command`）”被当作真实 `public interface` 呈现，却在返回类型、方法集合、形参、参数顺序四个层面与 `src/command` 不一致；读者会以为 `subscribe`/`dbsize` 可在 `Command` 上调用、JSON 返回未定 `T`、`sort` 带 `STORE` 参数，或按骨架写出编译不过的代码。

### [一般] `scripts/README.md` 声称的“内置校验”、生成来源与命令用法与 `gen_commands.py` 实现不符

- **位置**：`f_redis/scripts/README.md:3,11-18,27-32`；对照 `f_redis/scripts/gen_commands.py:1151-1159,74-85,1594-1626,2581-2597`
- **来源**：本次改动（`scripts/README.md` 为本分支新增）
- **判据**：review-checklist §13（文档承诺与实现不符）+ §14（README 覆盖/脚本用法遗漏）
- **描述**：静态确定 ——
  1. `scripts/README.md:27-32` 把下列内容写成“内置校验”：方法名在接口内唯一、形参名满足 `^[a-z][A-Za-z0-9]*$` 且方法内唯一、命令清单总数 607、`Command` 继承列表与分类表逐项一致、容器命令兜底仅 20 个。实际 `gen_commands.py` 里仅有的强制校验是 `:1154-1158` 的“599+15=614 计数”和“全接口方法名不重复”；全文搜不到形参名正则/唯一性检查、607/22/20 计数断言或继承列表比对（`command_root()` 只是按 `GROUPS` 拼接，不存在校验）。
  2. `scripts/README.md:32` 写“`--check` 全量比对已生成文件，任何漂移都会暴露”；实际 `main_check()`（`:2528-2552`）只比对 03 文档与文档生成器的产物，不比对 `src/command`，且上面发现 #1 已证明 `--check` 与 `--check-cj` 同时通过时两套产物仍大面积不一致。
  3. `scripts/README.md:3` 写“`docs/03-命令覆盖清单/` 与 `Command` 的 614 个接口方法……由本目录的脚本从 `commands.json` 机械生成”；实际有 2 条补录命令 `BITCONVERT`/`BITROAROP` 硬编码在 `gen_commands.py:74-85`，15 个便捷变体硬编码在 `:1604-1626`/`:1594-1601`，均不在 `commands.json`；另外 614 个方法分布在 22 个分类接口（`Command` 自身方法数为 0，`docs/02-命令接口规范.md:57`），写成“`Command` 的 614 个接口方法”易误导。
  4. 用法清单 `scripts/README.md:11-18` 与 `--help`（`gen_commands.py:2594-2597`）都未列出 `--emit-client`；但 `gen_commands.py:2581-2583` 支持该参数，并会重写 `src/client/single_client.cj`（`emit_client()`，`:2267-2407`），维护者按 README 操作不会知道这个会改源码的入口。

### [一般] 文档承诺可重复参数展开为 `Array<T>`，但三元素可重复 block（`GEOADD`/`JSON.MSET`/`TS.MADD`）被压平为单组形参

- **位置**：`f_redis/scripts/README.md:23`；生成器 `f_redis/scripts/gen_commands.py:715-733`；文档 `f_redis/docs/03-命令覆盖清单/geospatial.md:12,27-35`、`f_redis/docs/03-命令覆盖清单/json.md:25,99`、`f_redis/docs/03-命令覆盖清单/timeseries.md:22,180`；对照 `f_redis/src/command/geospatialcommand.cj:25`、`f_redis/src/command/jsoncommand.cj:38`、`f_redis/src/command/timeseriescommand.cj:35`
- **来源**：本次改动
- **判据**：review-checklist §14.1（只处理部分输入：只支持单组）+ §13（文档生成规则与实际接口不符）
- **描述**：Redis 命令本身支持一条命令写入多组数据，公共 `Command` 接口却只能写一组，调用方必须循环发 N 条命令（语义/原子性窗口与原命令不同，且 TS.MADD/JSON.MSET 的批量能力缺失）。文档表/骨架未作任何限制说明。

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
- **描述**：调用者按 03 文档的语法与骨架传 `justid`、`novalues`、`raw`、`withattr...`、`withhash` 等参数会在编译期失败；这些选项既未被接口支持，也没有 `*_typed.cj`/其他重载承接，属于 Redis 命令能力承诺与客户端 API 的实际缺口。

### [一般] 互斥/成组选项缺少校验，可拼出服务端必拒的非法命令

- **位置**：`f_redis/src/client/single_client.cj:6001-6004`（`zinter` 可同时 SUM/MIN/MAX/COUNT）、`:1950-1953`（`ftCreate` 可同时 HASH+JSON、ENABLE+DISABLE）、`:4321-4322`（`set` 可同时 NX+XX）、`:730-733` / `:744-746`（`blmove`/`blmovem` 可同时 LEFT+RIGHT）、`:635-642`（`bitop` 可同时 AND+OR+XOR）、`:167-168`（`aclLog` count 与 RESET 可同时出现）
- **来源**：本次改动
- **判据**：review-checklist §10 正确性（缺少边界校验）；对照同文件 `bitfield:592-596` 已做互斥计数校验
- **描述**：同一组互斥 token 同时为真时会拼出如 `ZINTER ... SUM MIN ...`、`SET k v NX XX`、`BITOP AND OR ...` 的非法命令，运行期才由服务端报错；`bitfield` 已有校验，说明是其余生成包装未统一处理。

### [一般] （F1）`ErrorPropagation_test` 三个用例在握手 PING 阶段即抛出异常，`c.get` / `c.set` 从未执行（虚假覆盖“失败即抛不重试”）

- **位置**：`f_redis/src/client/ErrorPropagation_test.cj:16-34`（`open`）、`:43,45`、`:67,69`、`:89,91`
- **来源**：本次改动（新增测试文件）
- **判据**：review-checklist §11（错误处理 / 测试契约）/ §14（覆盖有效性）
- **描述**：三个用例断言的消息（`"WRONGTYPE bad"`、`startsWith("MOVED")`、`thrown`）恰好与握手 PING 的报错一致，所以即使 `SingleClient.get/set` 完全不抛错也会通过；注释“只建立过一次连接、只发过一条命令”也与实际发送的 `HELLO` + `PING` 不符。该文件声称验证的“服务端错误立即转 `RedisErrorException`、不做重试”实际一段都没测到。

### [一般] （F2）`Redis.cluster` 的 `kickUnavailable` 被静默忽略（且未像单主入口那样提示）

- **位置**：`f_redis/src/facade/facade.cj:285-296`（`cluster(seeds)`）、`:299-314`（`cluster(shards)`），参数转发见 `:292`、`:310`；消费方 `f_redis/src/cluster/cluster_client.cj:60,64,70`
- **来源**：本次改动
- **判据**：review-checklist §14.1（接线缺失 / 配置项被接受却从未使用）、§1（死配置字段）
- **描述**：`Redis.cluster(..., kickUnavailable: true)` 与 `Redis.multi(...)`/`Redis.masterSlave(...)` 暴露同名参数，前者却静默无效：不进入任何池、也不触发 `notifyKickIgnoredOnce()`（`facade.cj:82,99,159,176,193` 都在单主/静态哨兵路径上调用了提示）。调用方以为“不可用节点会被摘除”，实际不会，属于契约与实现不符。另外 `sentinel(sentinels, masterNames)` 在 `masterNames.size > 1` 但运行期只剩 1 个可达主时会回落到单池，此时 `kickUnavailable` 同样失效且无提示（`sentinel/sentinel_client.cj:511-523`）。

### [一般] 49 个新增测试文件缺少 Apache 2.0 版权头（系统性合规缺口）

- **位置**：以下文件第 1 行均直接为 `package ...`，无许可证头：`f_redis/src/client/ErrorPropagation_test.cj:1`、`PendingReply_test.cj:1`、`SingleClient_test.cj:1`、`f_redis/src/exception/Exception_test.cj:1`、`f_redis/src/facade/FacadeKickUnavailable_test.cj:1`、`FacadeTopology_test.cj:1`、`Facade_test.cj:1`、`f_redis/src/integration/RealRedisSmoke_test.cj:1`、`f_redis/src/cluster/ClusterClient_test.cj:1`、`Crc16_test.cj:1`、`SlotTable_test.cj:1`、`f_redis/src/command/Command_test.cj:1`、`f_redis/src/convert/Convert_test.cj:1`、`f_redis/src/ring/Aggregate_test.cj:1`、`Keys_test.cj:1`、`Ring_test.cj:1`、`f_redis/src/value/Value_test.cj:1`、`f_redis/src/pool/Broadcast_test.cj:1`、`ClientPoolBlocking_test.cj:1`、`ClientPoolProbe_test.cj:1`、`ClientPoolRegular_test.cj:1`、`CommandWire_test.cj:1`、`ConcurrentBroadcast_test.cj:1`、`IsAliveChecker_test.cj:1`、`KeyIterator_test.cj:1`、`MasterSlavePool_test.cj:1`、`MasterSlaveReadSplit_test.cj:1`、`MultiKeyExec_test.cj:1`、`MultiMasterSlavePool_test.cj:1`、`MultiPoolCommand_test.cj:1`、`MultiPoolTopology_test.cj:1`、`MultiPoolUnavailable_test.cj:1`、`MultiPool_test.cj:1`、`SyncCounterConcurrency_test.cj:1`、`f_redis/src/resp/ConnectTimeout_test.cj:1`、`Encoder_test.cj:1`、`Handshake_test.cj:1`、`MultiSubscription_test.cj:1`、`Normalize_test.cj:1`、`Pipeline_test.cj:1`、`PushDispatch_test.cj:1`、`Resp2Decoder_test.cj:1`、`Resp3Decoder_test.cj:1`、`Resp3Null_test.cj:1`、`RespSocket_test.cj:1`、`RespTypes_test.cj:1`、`Subscription_test.cj:1`、`Timeout_test.cj:1`、`f_redis/src/sentinel/SentinelClient_test.cj:1`
- **来源**：本次改动（49 个文件均为 feature/redis 分支新增，`git diff --name-status master` 全部为 `A`）
- **判据**：fountain-baseline §3（Apache 2.0 全文位于 package 之前）；review-checklist §10/§13
- **描述**：本模块新增测试文件系统性缺 Apache 2.0 版权/许可证头，发布仓库时存在合规与归属风险；该根因在 part05/06/07/08/09/10/11/17/18 均独立出现，合并为一条。

### [一般][存量] f_redis.cj 缺少 Apache 2.0 版权头

- **位置**：`f_redis/src/f_redis.cj:1-3`
- **来源**：存量（`master` 已存在该文件；`git blame` 为提交 `3071bbfdd`）
- **判据**：fountain-baseline §3（Apache 2.0 文件头）
- **描述**：存量入口文件遗漏许可证头，与 `cjpm.toml` 的 `Apache-2.0` 声明不一致

### [一般] （F4）`Redis.broadcast` 注释称“跨拓扑统一入口”，但对 `SentinelClient` / `ClusterClient` 直接抛错

- **位置**：`f_redis/src/facade/facade.cj:269-282`（判定分支 `:272-281`，抛错 `:281`）；缺失面：`f_redis/src/sentinel/` 与 `f_redis/src/cluster/` 下无任何 `broadcast`/`rawExecute` 方法
- **来源**：本次改动
- **判据**：review-checklist §14.1（承诺了但没实现）/ §13（文档与实现不符）
- **描述**：经 `Redis.sentinel(...)`（动态发现、含多 `masterName`）或 `Redis.cluster(...)` 建立的客户端同样是多节点拓扑，调用 `Redis.broadcast` 会得到语义错误的提示（“requires a multi-node pool client”）；而这两类客户端也没有别的广播/逃生入口，导致集群与哨兵拓扑下 `DBSIZE`/`FLUSHALL` 等全局操作完全不可达，与文档承诺相反。

### [一般] 全局 `mutex` 内包含网络 I/O 与连接池关闭等待，且每一条命令都要争用同一把锁

- **位置**：`f_redis/src/cluster/cluster_client.cj:43`、`:102-130`、`:147-158`、`:211-240`、`:285-302`
- **来源**：本次改动（blame：`f9878b8d40` / `ce5852f4e4` / `87eaa34977`）
- **判据**：review-checklist §12.2（锁内 I/O、锁粒度过大）、§6.2（锁内做 I/O / 解析；`perf §8.3`）
- **描述**：静态确定（结构）——
  - `refreshSlotsFrom` 在 `synchronized(mutex)`（`:103`）内对每个种子执行 `Resp(seed)` 建连握手 + `execute("CLUSTER", ["SLOTS"])`（`:111-113`），单个种子阻塞上限为 `connectTimeout`（`resp.cj:58-61` 看门狗 + 读超时），多失败种子串行累加；
  - `applySlotsLocked` 也在同锁内调用 `p.close()`（`:154`），而 `ClientPool.close()` 会 `awaitTermination(timeout: 2s)` 且阻塞池同样等待（`pool/client_pool.cj:273-283`），消失 k 个节点最多持锁 2s×k 级别；
  - `poolForNode` 每次命令都在 `synchronized(mutex)` 内查 `pools`（`:212-239`），未命中时还要在锁内 `ClientPool.regular(initSize=5)` / `MasterSlavePool(...)` 构造（`:226-238`）；构造会按 `initSize` 建连（参考 `master_slave_pool.cj:129-135` 对“0 预热才不发起建连”的注释），把 TCP 建连 + HELLO 握手纳入临界区；
  - `maybeRefreshSlots()` 被 `doExecuteSlot` 每条命令调用（`cluster_client_command.cj:38`），即使未到期也要 `synchronized(mutex)` 读 `lastRefreshAt`（`:288-293`）。
  结果：一次周期刷新 / MOVED / CLUSTERDOWN / 连接失败触发的刷新（最长数秒）期间，所有槽上命中既有池的命令都被 `poolForNode` 的同一把 `mutex` 阻塞，全部节点流量停摆；稳态下每命令两次全局锁获取。延迟数值尚无测量数据，列入「待验证假设」

### [一般] MOVED 处理未按规格更新受影响槽，而是每次全量 `refreshSlots()`，`SlotTable.withRange` 未接入生产路径

- **位置**：`f_redis/src/cluster/cluster_client_command.cj:53-67`（尤其 `62-64`）；相关 `f_redis/src/cluster/cluster_client.cj:102-131`、`f_redis/src/cluster/slot_table.cj:125-147`
- **来源**：本次改动（blame：`cluster_client_command.cj:62-64` 属 `87eaa34977` 提交链）
- **判据**：review-checklist §11（契约/规格与实现不符）、§13 参照；性能面见 §6.2
- **描述**：静态确定 —— 集群规格 `doc/spec/f-redis-client/specs/f-redis/cluster-routing/spec.md:56-59` 写“收到 `MOVED` 重定向 THEN 更新受影响槽位归属后重发命令”；实现收到 MOVED 只做 `refreshSlots(); current = newSlot`（`cluster_client_command.cj:62-64`），并未用 MOVED 报文自带的 `(slot, host:port)` 更新该槽。`SlotTable.withRange(start, end, node)` 正是为此实现（`slot_table.cj:125-147`），但全仓仅被 `SlotTable_test.cj:45` 调用，生产代码零引用。后果：①每次 MOVED 都触发一次全量 `CLUSTER SLOTS` 网络请求（持全局 `mutex`，见上一条），槽迁移/重分片批量 MOVED 时放大成刷新风暴；②刷新依赖种子节点，若种子暂时不可达或返回旧拓扑，`refreshSlots()` 抛错覆盖原 MOVED，或 `slotTable` 仍指向旧节点导致继续命中旧路由；而 MOVED 已给出确定的目标节点，本可直接 `slotTable.store(slotTable.load().withRange(newSlot, newSlot, node))` 后重试（并在后台按周期/CLUSTERDOWN 校准）

### [一般] 公开参数 `kickUnavailable` 写入字段后再无任何读取，集群模式下静默失效

- **位置**：`f_redis/src/cluster/cluster_client.cj:60`、`:64`、`:70`（构造参数与赋值）；调用方 `f_redis/src/facade/facade.cj:292,310`
- **来源**：本次改动（blame：`:58-60`、`:70` 为 `ff039dca10` / `f9878b8d40`）
- **判据**：review-checklist §1（死字段 / 读了不用）、§14.1（接线缺失：配置项被传入却从未使用；开关打开后无对应分支）
- **描述**：静态确定 —— `private let kickUnavailable: Bool` 在 `init` 中赋值 `this.kickUnavailable = kickUnavailable`（`:70`），全文件（及全仓 `grep kickUnavailable`）除声明/赋值外零读取；对比 `MultiPool` / `MultiMasterSlavePool` 在不可用节点摘除路径真实读取，`facade.cj` 的 `Redis.cluster(...)` 把 `kickUnavailable` 原样透传给 `ClusterClient`（`:292,310`），但 `ClusterClient` 既未实现摘除逻辑，也未像单主路径那样调用 `notifyKickIgnoredOnce()` 提示被忽略（`facade.cj:82-84,99-101`）。调用方按门面参数语义以为“不可用节点会被摘除”，实际行为是刷新后按槽表重建，参数无效果且无提示

### [一般] 22 个分类接口与 `Command` 声明全部剥离了可选参数默认值，主契约 `Command` 无法省略任何可选参数

- **位置**：`f_redis/src/command/stringcommand.cj:45`（`set` 12 个命名参数全无默认值）等 22 个 `*command.cj` 全部方法，及 `f_redis/src/command/command.cj:24`；生成器根因 `f_redis/scripts/gen_commands.py:1003,1012,1036`；对照文档 `f_redis/docs/02-命令接口规范.md:141`、`f_redis/docs/03-命令覆盖清单/string.md:105`、实现 `f_redis/src/client/single_client.cj:4317`、README `f_redis/README.md:53,58`
- **来源**：本次改动（分支新增文件；`git blame` 9723b9d6ae 生成、7d3902ff6 修订）
- **判据**：review-checklist §10 正确性 / §11 契约与实现不符 / §13 文档与源码不一致
- **描述**：`Command` 是使用者经 `Redis.*` 拿到的唯一统一类型，但接口声明丢掉了所有可选参数默认值，导致每条命令调用都要手写全部选项标志/可选值；文档骨架、实现默认值与对外契约三方不一致，README 示例自身与第 58 行说明矛盾。是否允许接口抽象函数声明默认值需编译核验（本机未跑构建，记为待确认分支）：若语言支持则属生成器缺陷；若不支持则 docs/02 §4.2 的规则与整个门面设计目标不可达，需改文档与调用侧方案。

### [一般] `aggregate.cj` 整条跨节点聚合链路未接入任何生产命令（仅测试可达），且与设计 / 注释互相矛盾

- **位置**：`f_redis/src/ring/aggregate.cj:30-112`（`MergeMode` / `KeyPartition` / `partitionByNode` / `mergeReplies`）；调用侧 `f_redis/src/pool/multi_pool.cj:249-286`（`executeMultiKey`）；对照 `src/pool/multi_pool_command.cj:776-780,823-827,1535-1539`、`src/pool/multi_master_slave_pool_command.cj:916-920,970-974,1897-1901`
- **来源**：本次改动（提交 `4246b9c7b` 新增 aggregate.cj，`bbd6b95f4` 新增 `executeMultiKey`；后续未接入命令层）
- **判据**：review-checklist §14.1（接线缺失 / 半成品）、§1（非 public 符号仅测试引用）、§13（设计文档与实现漂移）
- **描述**：静态确定 —— 全仓搜索 `executeMultiKey` 只命中定义 `multi_pool.cj:249` 与测试 `src/pool/MultiKeyExec_test.cj:68,104`；`partitionByNode` / `mergeReplies` / `MergeMode` / `KeyPartition` 的非测试引用只有 `multi_pool.cj` 的导入与 `executeMultiKey` 内部；`MultiPoolCommand` / `MultiMasterSlavePoolCommand` 的 `del` / `exists` / `mget` 全部是 `requireSameNode(...)` + `doExecuteOn(...)`（拒绝跨节点），**没有任何生产命令调用聚合路径**；`MergeMode.AllTrue` 只在 `Aggregate_test.cj:98,107` 被使用。同时三份口径冲突：`aggregate.cj:24-28` 宣称“MGET/MSET/DEL/UNLINK/EXISTS/TOUCH 可安全拆分、并发下发、按语义合并”，`keys.cj:26-27` 宣称“f_redis 不会替用户做跨节点聚合”，`docs/04-连接池设计.md:397-405` 与 `README.md:88` 写“拒绝、不自动拆分”，而 `doc/spec/f-redis-client/design.md:263-270`（§13.8 T4.6）又要求“能拆就聚合，走 partitionByNode/mergeReplies”。使用者/维护者按 design §13.8 会以为 `MGET` 跨节点会自动聚合，实际得到 `CrossSlotException`

### [一般] `mergeReplies(AllTrue)` 把结果折叠为 0/1，与多键 `EXISTS` 的“返回命中键数”语义不符；空输入还返回 1

- **位置**：`f_redis/src/ring/aggregate.cj:104-110`（`AllTrue` 分支）、`f_redis/src/ring/aggregate.cj:49-68`（`partitionByNode` 不拒绝空 keys）；固化该契约的测试 `f_redis/src/ring/Aggregate_test.cj:93-112`
- **来源**：本次改动（`4246b9c7b` 新增）
- **判据**：review-checklist §11（语义与契约不符 / 边界）、§10 正确性
- **描述**：静态确定 —— Redis `EXISTS key [key ...]` 返回“存在键的个数 0..N”，不是布尔值。`AllTrue` 的实现是“任一节点 `asInt(r) == 0` 返回 0，否则返回 1”：
  - 单节点上 3 个键全存在 → 节点回 `ReplyInteger(3)`，合并返回 `1`（应为 3）；
  - 跨两节点分别回 `[2, 1]` → 返回 `1`（应为 3）；
  - `parts.groups` 为空（`keys = []`）时循环不进、返回 `ReplyInteger(1)`（空真）；而 `partitionByNode` 对空 keys 也不抛错，意味着聚合路径会把 `EXISTS()`/`MGET()` 空键当成合法请求并返回 1 / 空数组，与 `sameNodeOrThrow` 的 `"multi-key command requires at least one key"`（`keys.cj:32-34`）不一致。`design.md:270` 明确把 `AllTrue` 绑定到 `EXISTS` 等多键布尔语义，一旦按 T4.6 接线即为错误结果。当前仅测试可达，故定为“一般”；接线后属数据错误

### [一般] 转换器多处用 `?? ""` 把 null 静默降级为空串，违背文件头“转换失败一律抛异常”的契约

- **位置**：`f_redis/src/convert/convert.cj:128-129`（`asStringMap` 的 key/value）、`:154`（`asScoredPairs` 成员名）、`:377`（`asStringIntPairs`）、`:390`（`asIntFloatPairs`）、`:404`（`asOptStringString`）、`:416`（`asOptStringFloat`）、`:432`（`asCursorPairs`）、`:447`（`asOptKeyList`）、`:459`（`asOptKeyScored`）
- **来源**：本次改动（`3d7fb6b066`）
- **判据**：review-checklist §11（错误处理静默 / 契约与实现不符）、§10
- **描述**：静态确定 —— 文件头 `convert.cj:29-30` 写明“转换失败一律抛 `RedisErrorException`——……静默给默认值会把问题推到业务侧”，但上述位置对结构内应为字符串的位置统一写成 `asString(x) ?? ""`：若回复因解码/归一异常出现 `ReplyNull`，`asStringMap` 会插入 `""` 作为 key（多条 null 键还会互相覆盖，丢弃数据）；`asScoredPairs` / `asCursorPairs` / `asOptStringString` 等会把缺失成员/字段静默变成空串返回给业务，无法与真实空串区分。`asStringList` 的跳过 null（`:109-111`）有注释声明，属另一约定，不在此列

### [一般] `HashRing.removeSorted` 不校验目标相等，目标哈希缺失时会误删相邻虚拟节点

- **位置**：`f_redis/src/ring/ring.cj:156-161`（`removeSorted`），调用点 `ring.cj:64-74`（`removeNode`）
- **来源**：本次改动（提交 `822a774f1` / `0f238f488` 的 HashRing 实现）
- **判据**：review-checklist §11（边界校验缺失）、§1 死代码/健壮性
- **描述**：静态确定 —— `removeSorted(h)` 取 `lowerBound(h)`（第一个 `>= h` 的下标），只判断 `idx < vkeys.size` 就 `vkeys.remove(at: idx)`，**未确认 `vkeys[idx]` 真的等于 `h`**。设计文档 `design.md:178` 说明了“`UInt128 ==` 运算符不可靠”所以不能直接 `==` 判重，但 `removeNode` 的循环（`ring.cj:68-71`）同时执行 `removeSorted(h)` 与 `owner.remove(h)`：一旦某个 `h` 不在 `vkeys`（例如同一节点两次 `removeNode` 之间的状态漂移、`nodes` 表与 `vkeys` 因异常插入/哈希重复不一致），`lowerBound` 会指向**下一个更大哈希的虚拟节点**并把它删掉，同时 `owner.remove(h)` 删掉另一个 key 的属主映射——结果是某个仍存活节点的虚拟节点凭空消失且 `owner`/`vkeys` 出现悬挂条目，后续 `route` 可能返回 `None` 或把键路由错节点。当前正常 API 序列下环不变量成立，触发需状态漂移，故定“一般”

### [一般] `value/convert.cj` 的多处解析静默回退空串 / 丢尾，与文件头“转换失败一律抛 `RedisErrorException`”契约相反

- **位置**：`f_redis/src/value/convert.cj:29-30`（契约声明）对照 `convert.cj:30,38`（`parseStreamEntry` 的 `asString(...) ?? ""`）、`:104,106`（`parseClusterNode`）、`:178`（`asSearchResult` 的 id）、`:257`（`asSlowlogEntries`：`commands` 非数组时静默给空列表）、`:272-274,286-289,298-300`（`asFlatMapList` / `asFlatMap` / `asStringIntMap` 的 `while (i + 1 < flat.size)` 对奇数长度静默丢最后一个元素）、`:367-383`（`asStreamInfo`）、`:413-427`（`asOptAclUser`）
- **来源**：本次改动（文件新增：`9cab638b1` 起，`960e6bfb5` / `4b37ea062` / `6d105f74b` 等迭代）
- **判据**：review-checklist §11（语义与注释/契约不符）、§10（错误处理）；对照同文件 `parseStreamEntry:32-34`、`asSearchResult:184-186` 已对奇数长度抛错，属同类输入两种口径
- **描述**：静态确定 —— 上面各处对类型不符的元素用 `?? ""` 吞成空串；其中 `asString` 本身对 `ReplyInteger` 等是抛错的，但 null 元素会被吞成 `""`；`asFlatMap` 等对 `[k1,v1,k2]` 这类畸形回复静默产出 `{k1:v1}`，`asSlowlogEntries` 对损坏的 commands 位置静默给空命令表。而文件头明确“拿到意料之外的形状说明协议解码或归一有 bug，静默给默认值会把问题推到业务侧”。

### [一般] `XREAD`/`XREADGROUP` 超时 nil 被折叠成空列表，与设计决策 4“无结果用 `Option`，不用空列表冒充没有”冲突

- **位置**：`f_redis/src/value/convert.cj:322-335`（`asStreamReads` 对 `reply.isNull()` 返回空 `ArrayList`）；调用侧 `f_redis/src/client/single_client.cj:5862,5874,5877,5894`、接口 `f_redis/src/command/streamcommand.cj:50-51` 返回 `ArrayList<StreamRead>`；承诺源 `f_redis/doc/spec/f-redis-client/design.md:285`（13.10 决策 4）
- **来源**：本次改动（`58a6e11cf` XREAD/XREADGROUP/XINFO STREAM 定型）
- **判据**：review-checklist §13（设计规格与实现漂移）、§11（空值 / 契约不符）、§3（`case None =>` 类兜底吞语义）
- **描述**：静态确定 —— `convert.cj:329-331` 把 `reply.isNull()` 当空列表返回，`:333-335` 把空数组也当空列表；`design.md:285` 明确“无结果、键不存在均返回 `None`，不用空列表冒充没有”。`XREAD BLOCK` 超时（正常结果）与“流存在但无新条目”因此都无法与“正常空结果”区分，调用方必须另设超时标志或靠耗时猜测。

### [一般] `ClientPool.blockingPool()` 与 `close()` 未共用同步：关闭窗口内可创建出永不关闭的阻塞池（线程 + 连接泄漏）

- **位置**：`f_redis/src/pool/client_pool.cj:97-124`（`blockingPool` 锁内仅检查 `blocking.isNone()`，不检查 `pool.isClosed()`；`blocking` 为普通 `var`）、`:127-139`（`borrowBlocking` 在锁外检查 `pool.isClosed()` 后调用 `blockingPool()`）、`:141-147`（`releaseBlocking`）、`:273-284`（`close` 不取 `blockingMutex`，只读 `blockingReady.load()` 后 `match (blocking)`，普通字段跨线程读）
- **来源**：本次改动（`git blame`：`286c217569` 等；分支新增）
- **判据**：review-checklist §12.1（检查-然后-写入、惰性初始化发布、可见性）、§11（资源不对称）
- **描述**：静态确定 —— 线程 T1 `borrowBlocking` 在 `:131` 通过 `!pool.isClosed()`；T2 `close()` 执行 `pool.close()`（主池已关）并在 `:276` 读 `blockingReady` 仍为 `false`（或 `blocking` 尚 `None`），跳过阻塞池直接返回；T1 随后进入 `blockingPool()` 在 `:101` 加锁创建 `Pool<SingleClient>`，该池维护线程与后续建出的连接一直存活，`ClientPool.close()` 已幂等返回不会再次关闭它；之后 `pool.isClosed()` 为真只拦住新 `borrowBlocking`，旧阻塞池/连接保留。即便不并发，`close` 对非原子字段 `blocking` 的读取也无内存可见性保证（DCLP 发布仅靠 `blockingReady` 原子标志，字段本身非原子）。

### [一般] 三个池类型的 `closed` 均为普通 `var` 跨线程读写，且 `close()` 自身无锁/检查-然后-置位

- **位置**：`f_redis/src/pool/master_slave_pool.cj:66`（声明）、`:203,354,384,411`（无锁读），`:419`（锁内置位）；`f_redis/src/pool/multi_pool.cj:74,204,213,231,250,313,440,447`（`close` 只有 `if (closed) return; closed = true`，无锁）；`f_redis/src/pool/multi_master_slave_pool.cj:42,113,213,264,269`（同样无锁 `close`，且 `:272-275` 遍历后 `masters.clear()`）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §12.1（共享可变状态无保护、可见性、迭代与修改并发）、§11（资源释放与并发）
- **描述**：静态确定 —— `closed` 是普通 `Bool`（非 `AtomicBool`），`MasterSlavePool.close` 只在 `mutex` 内写入，但 `doExecuteRead`、`borrow`、`borrowBlocking`、`isClosed` 等全部在锁外读取，数据竞争且无可见性保证；`MultiPool.close`/`MultiMasterSlavePool.close` 连写入都不在 `mutex` 内，两个线程可同时进入 `close` 并并发遍历/清空 `HashMap`（与 `markUnavailable` 并发同样破坏迭代）。另外 `doExecuteRead` 在 `:203` 检查 `closed` 后，`:221` 的 `replicaPoolFor(rk)` 可能因关闭抛 `PoolExhaustedException`，该调用在 `try` 之外，直接中断读分流而非走下一从/回主。

### [一般] 持 `mutex` 调用 `ClientPool.close()`（内部 `awaitTermination` 最长 2s/池）会阻塞该池所有路由与可用性切换

- **位置**：`f_redis/src/pool/multi_pool.cj:151-180`（`markUnavailable` 在 `synchronized(mutex)` 内 `p.close()`（`:160,166`），恢复路径 `:176` 也在锁内建池；`:174` 先 `downNodes.remove(peer)` 再建池）、`f_redis/src/pool/multi_master_slave_pool.cj:120-149`（`:129,135` 锁内 `p.close()`；`:143-145` 先移出 `downShards` 再 `masters[peer] = buildShardPool(...)`）、`f_redis/src/pool/client_pool.cj:273-284`（`pool.close(); pool.awaitTermination(timeout: 2 * Duration.second)` 主池与阻塞池各一次）、`f_redis/src/pool/master_slave_pool.cj:414-425`（`close` 逐个 `ClientPool.close`，每个可等 2s）、`:152-167`（`replicaPoolFor` 锁内构造 `ClientPool`）、`:337`（`switchActive` 锁内 `buildPool`）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §12.2 / §6.2（临界区内阻塞等待 / 大粒度锁）
- **描述**：静态确定 —— `ClientPool.close()` 同步调用 `Pool.awaitTermination(2s)`（`f_pool/src/KeyPool.cj:633-658` 等待后台创建/巡检线程退出；创建线程可能正卡在 `Resp` 构造的 TCP 建连/握手，默认 `connectTimeout=3s`），`MasterSlavePool.close()` 对主池 + 每个从池串行等待；`MultiMasterSlavePool.markUnavailable` 又可能在锁内关闭含多个 `ClientPool` 的 `MasterSlavePool`。临界区内因此可能等待数秒，期间所有 `peerOf`/`borrow`/`markUnavailable`/键遍历路由都被串行阻塞；另外 `markUnavailable(false)` 先改 `downNodes` 再 `buildNodePool`，若构造抛异常会留下“不在 down、无池、不在环”且再次调用 `markUnavailable(false)` 因 `!downNodes.contains` 直接返回的不可恢复状态（`multi_pool.cj:174-179`、`multi_master_slave_pool.cj:143-148` 同构）。

### [一般] `MultiPool` 归还路径未处理“节点已被摘除”，`executeMultiKey` 归还循环缺 `finally`，异常会泄漏连接并掩盖原始错误

- **位置**：`f_redis/src/pool/multi_pool.cj:220-226`（`release`/`releaseBlocking` 直接 `pools[peer].xxx`，无 `get` 判空）、`:236-241`（`releaseBlockingAfterFailure` 已判 `None => client.close()`，口径不一致）、`:273-279`（`executeMultiKey` 的 `held` 释放循环直接 `pools[node]...`，无逐客户端 `try/finally`）、`:229-234`（`borrowBlockingOf` 直接 `pools[peer]`）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §11（异常路径资源不对称）、§10（错误处理）、§12.1（并发释放路径）
- **描述**：静态确定 —— `kickUnavailable=true` 时 `markUnavailable` 会 `pools.remove(peer)`；此刻已借出在途的客户端归还时 `pools[peer]` 抛键不存在异常，既不归池也不关闭（socket 泄漏），且 `releaseBlockingAfterFailure` 明明写了对 `None` 关闭客户端的路径，普通 `release`/`releaseBlocking` 未对齐。`executeMultiKey` 中一旦某节点失败，`:273-279` 对所有 `held` 逐个 `pools[node].releaseClientAfterFailure(client)`；若第一个节点的 `pools[node]` 已 missing 或释放抛错，后续 `held` 中的连接全部泄漏，且该异常替换掉 `:281` 原本要重抛的 `failure`。`broadcast` 串行路径 `:322-337` 还有 `succeeded.add(node)` 在 `releaseClient` 之前：若 release 抛错进入 `catch`，同一节点同时进 `succeeded` 与 `failed`，并再次 `releaseClientAfterFailure` 造成重复归还/剩余节点不再尝试。

### [一般] `MultiMasterSlavePool.broadcast` 在 `try` 外取分片池，分片被摘除时异常逃逸并中止其余分片（违反“单节点失败不影响其他分片”）

- **位置**：`f_redis/src/pool/multi_master_slave_pool.cj:218-234`（`:219 let pool = masters[peer]` 在 `:221 try` 之外；`:230-233` catch 内再次 `pool.releaseAfterFailure`）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §11（异常路径 / 契约与注释不符）、§12.1（并发迭代）
- **描述**：静态确定 —— 注释 `:210` 承诺“失败清单/allowPartial 语义同 MultiPool”、“单节点失败不影响其他分片”，循环内先 `sortedMasters()` 得到快照，随后逐个 `masters[peer]` 无锁查表；若期间 `markUnavailable(kick=true)` 摘掉该分片，`:219` 直接抛键不存在异常，异常不被 catch，`for` 循环中止，后续分片完全未尝试且 `BroadcastException` 契约被绕过；此外 `pool` 在归还前若该分片再次被切换/替换，`pool.release` 仍操作旧捕获引用（该部分是优点），但 `masters` 的并发修改本身属前述严重项。

### [一般] `MasterSlavePool.switchActive` 不清理/关闭目标节点原有的从池：切主后同一节点同时存在从池与主池两套连接

- **位置**：`f_redis/src/pool/master_slave_pool.cj:139,147`（`replicaPools` 懒建并保留）、`:151-167`（`replicaPoolFor` 按配置建 `ClientPool.regular(initSize/minSize)`）、`:217-220`（读分流跳过当前 active）、`:318-343`（`switchActive` 只 `buildPool(cfg)` 建新 active 池并替换 `pool`，不处理 `replicaPools[key]`）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §11（资源释放不对称 / 资源泄漏）、§10（设计合理性）
- **描述**：静态确定 —— 若目标从节点此前承载过读分流，`replicaPools[key]` 已创建并维持 `minSize`（默认 5）连接；`switchActive` 将其中选为 active 后再 `buildPool(cfg)` 建一条独立 `ClientPool`（同样 `initSize/minSize=5`），旧从池仍在 `replicaPools` 中常驻且因 `if (rk == activeNode()) continue` 永远不再被读路径使用（也不关闭），直到 `close()` 或该节点以后重新变为从节点。结果是切主后对同一节点双份连接/维护线程（默认多 5 条连接 + 池线程），切换频繁或从节点多时累积。

### [一般] `KeyIterator` 的 `seen` 去重集合随遍历键数无界增长，全库遍历大 keyspace 时有 OOM 风险

- **位置**：`f_redis/src/pool/key_iterator.cj:36`（`private let seen = HashSet<String>()`）、`:112-117`（`dedup=true` 时对每个新键 `seen.add(k)`，从不清理/限容）、`:63-65,74-75`（`byScan`/`byKeys` 默认 `dedup: Bool = true`）
- **来源**：本次改动（`git blame`：`4a17abd753` 首次引入去重分支；文件新增）
- **判据**：review-checklist §5（无界容器 / 缺少拒绝路径）、§7（生命周期与内存）
- **描述**：静态确定（量级为估算）—— 每次遍历都会把所有产出过的键字符串长期保留到迭代器释放：10M 个平均 32B 键（String 对象头+内容约 60–80B + `HashSet` 槽位）约 0.8–1.2GB 常驻峰值；`SCAN` 全库遍历本来就是 `KeyIterator` 的主用途（`MultiPool.keyIteratorByScan` / `MultiMasterSlavePool.keyIteratorByScan`），调用方默认无法关闭除非显式传 `dedup: false`（但该参数文档只提“默认去重”，未提示内存代价）。无容量上限与拒绝路径，keyspace 越大单调上涨；`byKeys` 还会一次性持有单节点全部键（已在文档提示仅小库，可接受）。

### [一般] 固定字节脚本假服务器与池后台巡检（每 100ms PING）竞态：脚本回复会被空闲连接巡检消费，测试存在时序性假失败/连接抖动

- **位置**：
  - `f_redis/src/pool/MasterSlavePool_test.cj:13-29`（`serve` 对每条 accept 连接一次性写入整段脚本 `:33` 的 `%1...\r\n+PONG\r\n+PONG\r\n$1\r\nv\r\n`）
  - `f_redis/src/pool/MultiKeyExec_test.cj:16-31`（同样固定脚本，`:50` MGET 脚本、`:88` DEL 脚本）
  - `f_redis/src/pool/MultiPool_test.cj:14-30`（`serveCounted` 同样固定脚本，`:33`）
- **来源**：本次改动（分支新增）
- **判据**：review-checklist §11（测试/工具与运行时契约不符、边界/时序）、§12.1（测试内并发正确性）；依据 `TestFakeRedis.cj:22-26` 明确记载的同类失败模式
- **描述**：静态确定（失败频率需实测）—— `ClientPool.regular` 固定 `.setChecker({ c: SingleClient => c.isAlive() })`、`.setCheckInterval(100 * Duration.millisecond)`（`f_redis/src/pool/client_pool.cj:71,78`）；`KeyPool` 巡检线程每轮对 idle 项调用 checker（`f_pool/src/KeyPool.cj:432-445`）；`SingleClient.isAlive()` 发 `PING` 并要求 `PONG`（`f_redis/src/client/single_client.cj:53-61`）。脚本里只有两个 `+PONG`：握手阶段 `HELLO` 后 `PING` 消费一个（`f_redis/src/resp/handshake.cj:102-111`），`checkOnBorrowing=true`（默认）借出校验再消费一个。若池创建到命令之间耗时超过 100ms（慢 CI / GC 停顿；`MultiKeyExec_test.cj:53-66,90-103` 建池后还要跑 O(n²) 的 `peerOf` 键搜索，每次进 `MultiPool.mutex`），后台巡检 PING 会吃掉后续脚本字节（命令回复），`isAlive()` 判假 → 销毁连接并重建，消耗 `accepts` 配额（仅 8 个/节点，`MultiKeyExec_test.cj:34-35`、`MasterSlavePool_test.cj:36-37`、`MultiPool_test.cj:36-37`）；多次错位或配额耗尽后命令超时失败。`TestFakeRedis` 的存在正是为消除该问题（`TestFakeRedis.cj:22-26`），但这 3 个文件仍用固定脚本。

### [一般] TS.ADD/TS.ALTER/TS.CREATE/TS.DECRBY/TS.INCRBY 把重复策略 `BLOCK` 建模成 `?Duration`，无法表达合法的 `BLOCK` 令牌

- **位置**：`src/pool/client_pool_command.cj:2019`（`tsAdd`，`bLOCK!: ?Duration` / `bLOCK2!: ?Duration`）、`:2023`（`tsAlter`）、`:2027`（`tsCreate`）、`:2035`（`tsDecrby`）、`:2051`（`tsIncrby`）
- **来源**：本次改动（blame：`:2019` 等为 `d7631c04e7`）
- **判据**：review-checklist §11（契约与实现不符）、§10 正确性
- **描述**：静态确定 —— 命令语法 `docs/03-命令覆盖清单/timeseries.md:12-14,16,22` 为 `[DUPLICATE_POLICY BLOCK | FIRST | LAST | MIN | MAX | SUM]` / `[ON_DUPLICATE BLOCK | FIRST | ...]`，`BLOCK` 是枚举令牌，不带时长；但 `src/client/single_client.cj:4941,4948` 等在 `bLOCK`/`bLOCK2` 有值时输出 `a.add("BLOCK"); a.add(elem(x))`，强制追加一个数值。传 `bLOCK: Some(...)` 会发出非法的 `DUPLICATE_POLICY BLOCK 0.100`；只传 `dUPLICATEPOLICY: true` 则发出缺值的 `DUPLICATE_POLICY`；合法的 `BLOCK` 策略无法表达（本文件公开签名同样暴露错误契约，根因在接口 / SingleClient 与生成器）

### [一般] `doExecuteOn` / `doExecuteBlockingOn` 在归还阶段重复查 `pools[peer]` 且归还置于 `try` 内：节点被摘除时丢失已完成结果、替换原始异常并泄漏客户端

- **位置**：`f_redis/src/pool/multi_pool_command.cj:35-45`（`:36` 借出查表、`:39` `pools[peer].releaseClient`、`:42` catch 内 `pools[peer].releaseClientAfterFailure`）、`:61-71`（`:62 borrowBlockingOf(peer)`、`:65` `releaseBlocking(node, client)`、`:68` `releaseBlockingAfterFailure`）；同源查表位置 `:1390-1399`（`keys()` 内 `pools[__n].keys(pattern)`）
- **来源**：本次改动（分支新增；blame `78768ad222`、`a10d1a890`）
- **判据**：review-checklist §11（异常路径资源不对称、错误传播）、§12.1（共享可变状态无保护、检查-然后-写入）、§10（正确性）
- **描述**：静态确定（触发需并发 `markUnavailable`）—— `pools` 是普通 `HashMap`（`multi_pool.cj:63`），`markUnavailable(peer, unavailable=true)` 在 `kickUnavailable=true` 时会在 `mutex` 内 `p.close()` 后 `pools.remove(peer)`（`multi_pool.cj:156-163`）；本文件辅助函数在 `peerOf`/`requireSameNode` 返回 `peer` 后不再持锁，且不捕获 `ClientPool` 引用而是一次借出/一次成功归还/一次失败归还共三次 `pools[peer]` 查表：
  1. 窗口命中在借出前：`pools[peer]` 抛 HashMap 未命中异常（不是 `PoolExhaustedException`/`RedisException`），调用方按库异常类型捕获不到；
  2. 窗口命中在 `body(client)` 成功之后（对 `BLPOP`/`BLMOVE` 等阻塞命令，阻塞窗口可达数秒至 `timeout`，与 Sentinel 摘节点高度重叠）：`:39`/`:65` 查表抛异常进入 `catch`，**已拿到的返回值被丢弃**（阻塞命令已从 Redis 弹出元素，调用方却收到异常，业务感知为数据丢失），再抛出的也不是原命令结果；
  3. `doExecuteOn` 的 `catch` 里 `:42` 再次 `pools[peer]` 查表同样抛未命中异常：异常逃出 `catch`，`client` 既未归还也未 `close()`（池已关闭，连接不在池项里，只能等连接对象释放），且原始异常被替换；若 `:39` 的 `releaseClient` 本身抛错（如归还清理回调异常），`catch` 又执行一次 `releaseClientAfterFailure`，同一连接两次 `giveBack`；
  4. `doExecuteBlockingOn` 的 `catch` 走 `MultiPool.releaseBlockingAfterFailure`（`multi_pool.cj:236-241`）会 `None => client.close()`，连接能关闭，但仍用查表异常替换了阻塞命令结果（问题 2）。

### [一般] #12 握手凭据判定不一致：`hasCredentials()` 只看 password，而 HELLO/AUTH 参数构造看 user

- **位置**：`f_redis/src/resp/handshake.cj:53-63`（HELLO 内联 AUTH 按 `config.user` 分支）、`:69-79`（AUTH 参数同样按 user）、`:131-133`（`hasCredentials()` 只判 `config.password != None`）
- **来源**：本次改动
- **判据**：review-checklist §11（边界 / 空值 / 逻辑不一致）
- **描述**：静态确定 —— `EndpointConfig` 的 `user` 与 `password` 独立可选且无校验（`config/endpoint.cj:35-45`）。配置 `user: Some("u"), password: None` 时：RESP3 路径发送 `HELLO 3 AUTH u`（缺 password 参数，Redis 报 wrong number of arguments）；RESP2 回落路径因 `hasCredentials()` 为 false 直接跳过 AUTH，行为自相矛盾

### [一般] #13 MultiSubscription 构造部分失败泄漏已创建的 Subscription；`psubscribe` 缺少与 `subscribe` 一致的失败关闭处理

- **位置**：`f_redis/src/resp/multi_subscription.cj:35-37`（循环 `subs.add(Subscription(n))` 无 try/回滚）、`:46-56`（subscribe 捕获异常并 `close()`）、`:58-62`（psubscribe 无 try/catch，失败直接向上抛且不关闭其它节点）
- **来源**：本次改动
- **判据**：review-checklist §11（资源释放不对称 / 错误处理不完善）
- **描述**：静态确定 —— `Subscription(n)` 构造成功即启动后台 `readLoop` 线程并持有 socket；若第 2 个节点构造抛错，第 1 个 Subscription 只在局部 `subs` 中，构造函数异常退出后无人 `close()`，其线程与连接泄漏（闭包持有 `this` 不会被 GC）。`psubscribe` 与 `subscribe` 语义注释都称“任一节点失败整体关闭”，实现却只对 subscribe 做

### [一般] #14 `isClosed()` 无锁读取共享可变字段 `closed`（Subscription / MultiSubscription）

- **位置**：`f_redis/src/resp/subscription.cj:148-150`（读）vs `:170,198-199`（mutex 内写）；`f_redis/src/resp/multi_subscription.cj:90-92`（读）vs `:99`（mutex 内写）
- **来源**：本次改动
- **判据**：review-checklist §12.1（可见性：普通字段当跨线程信号）
- **描述**：静态确定 —— 写端在 `synchronized(mutex)` 内修改 `closed`，读端 `isClosed()` 完全不加锁/不用原子；跨线程不保证可见性（调用方可能在另一线程 close 后长期读到 false）

### [一般] #15 Resp 建连 `socket.connect()` 在 try 之外且未使用超时参数：失败抛原生异常、socket 延迟关闭并泄漏对象

- **位置**：`f_redis/src/resp/resp.cj:43-54`（`socket.connect()` 在 `:53`，try 从 `:55` 才开始；看门狗在 `:46-52`）
- **来源**：本次改动
- **判据**：review-checklist §11（错误处理 / 资源释放不对称）、§13（docs/08:130 要求连接超时抛 `ConnectionException`）
- **描述**：静态确定 —— 连接被拒/超时时 `connect()` 抛 `std.net.SocketException`/`SocketTimeoutException`，不是 `ConnectionException`；异常绕过 catch，socket 不立即关闭，`closed` 仍 false，只有看门狗睡满 `connectTimeout`（默认 3s）后才关 socket，期间闭包持有未构造完成的 `this` 与句柄。另外跨线程 `close()` 能否可靠打断阻塞 `connect` 系统调用并无保证，而 std 已有 `connect(timeout!: ?Duration)`

### [一般] #16 pipeline 遇错即止后不关闭连接也不排空剩余回复，且与设计文档语义冲突

- **位置**：`f_redis/src/resp/resp.cj:150-155`（注释称遇错即止与 design §15.4 一致）、`:200-217`（`:213-215` 循环内 `ensureNotError` 遇错抛出，剩余回复留在 socket；`:211` 写无异常包装）；docs/08-RESP层设计.md:124（明确“不中断，把错误作为该项返回”）、:38（签名带 `timeout!`）
- **来源**：本次改动
- **判据**：review-checklist §11（错误处理 / 连接错位）、§13（文档与实现不一致）
- **描述**：静态确定 —— 一条 `-ERR` 回复抛 `RedisErrorException` 后，后续命令的回复仍留在连接缓冲区/内核缓冲区，`Resp` 未关闭也未标记不可用；调用方若复用同一连接，下一条命令会读到上一条的残留回复。`pipeline` 当前仅被 `Pipeline_test` 调用，属潜在生产缺陷；docs/08 §6 与代码注释/测试期望正好相反

### [一般] #17 手写十进制解析无溢出检查；bulk/body 读取不校验结尾 CRLF

- **位置**：`f_redis/src/resp/resp2_decoder.cj:108-129`（`parseNumber`）、`:131-142`（`parseBulk`）；`f_redis/src/resp/resp3_decoder.cj:119-140`（`parseInteger`）、`:225-232`（`readBody`）
- **来源**：本次改动
- **判据**：review-checklist §11（边界差一/输入校验）
- **描述**：静态确定 —— `value = value * 10 + digit` 不检查 Int64 溢出：`:9223372036854775808` 回绕为负数；`$`/`*` 长度回绕后可能被当 null 或使 `pos + len + 2` 溢出为负，绕过 `> buf.size` 检查后在 `slice` 抛非预期异常。`parseBulk`/`readBody` 直接 `pos = pos + len + 2`，不验证这两个字节确实是 `\r\n`，畸形帧被静默接受并造成后续错位

### [一般] #18 推送分发（`onPush`/`PushFrame`/`droppedPushCount`）生产未接线，`CLIENT TRACKING` 失效通知被静默丢弃

- **位置**：`f_redis/src/resp/resp.cj:220-227,270-275`；`f_redis/src/resp/resp_types.cj:218-224`；全仓搜索 `onPush` 仅 `PushDispatch_test.cj:33,60` 调用，`droppedPushCount` 仅测试读取；承诺源：docs/01-总体设计.md:137（Push → PubSubMessage / 推送回调，CLIENT TRACKING）、docs/08-RESP层设计.md:40,118
- **来源**：本次改动
- **判据**：review-checklist §14.1（接线缺失 / 承诺了但没实现）
- **描述**：静态确定 —— 生产代码没有任何地方注册 `onPush` 回调，也没有对外暴露推送回调入口；`SingleClient.clientTracking(...)`（`single_client.cj:1095`）是公开 API，开启后服务端发来的 RESP3 `>` 失效通知帧只会走 `dispatchPush` 的 `case None => droppedPush += 1`，计数也无可读公开接口，调用方完全收不到失效通知

### [一般] #19 `Reply` 声明为 `public`，与“resp 包不对外暴露、Reply 不出现在公开签名”的设计冲突

- **位置**：`f_redis/src/resp/resp_types.cj:47`（`public abstract class Reply`）；对照 docs/08-RESP层设计.md:13-16（`Reply` 为 `protected`，本包无公开 API）、docs/01-总体设计.md:124、docs/02-命令接口规范.md:109；另 `SingleClient.rawExecute/rawExecuteBytes` 为 `public` 且返回 `Reply`（`src/client/single_client.cj:82-84`，范围外引用）
- **来源**：本次改动
- **判据**：review-checklist §13（文档与代码不一致）、§10 设计合理性
- **描述**：静态确定 —— 源码中 `Reply` 是 `public abstract class`，其子类为 `protected`；resp 包另有 `public` 的 `Subscription`/`MultiSubscription`/`PubSubMessage`（README 亦从该包导入），与 docs/08:16“本包没有任何公开 API”相反。公开方法返回 `Reply` 把内部协议类型带入对外契约

### [一般] 两个负向解码用例恒真：`@Fail` 抛出的 `AssertException` 被 `catch (e: Exception)` 捕获

- **位置**：`f_redis/src/resp/Resp2Decoder_test.cj:164-172`、`f_redis/src/resp/Resp3Decoder_test.cj:176-184`
- **来源**：本次改动
- **判据**：review-checklist §1 恒真分支 / §10 正确性；std.unittest 文档 `AssertException <: Exception`
- **描述**：即使 `Resp2Decoder.next()` / `Resp3Decoder.next()` 对非法前缀（`%`、`Q`）不抛异常（返回 `None` 或错误类型），`@Fail` 也会被同一 `catch` 接住并让用例通过；两个负向用例无法验证“非法前缀被拒绝”，属于永久绿灯。

### [一般] `RecordingPeer.requests` 跨线程无同步读写

- **位置**：`f_redis/src/resp/Subscription_test.cj:50`、`:58-74`（`:72` 写）、`:169-177`（`:170` 读）
- **来源**：本次改动
- **判据**：review-checklist §12.1 并发安全（共享可变状态无保护）
- **描述**：并发 add 与迭代可能读到不一致状态、漏判 `UNSUBSCRIBE`（用例偶发失败）或在扩容时崩溃/未定义行为，测试结果不稳定。

### [一般] `Handshake_test` 未覆盖“仅 user 无 password”的回落 AUTH 路径，掩盖源实现漏判

- **位置**：`f_redis/src/resp/Handshake_test.cj:35-44`、`:78-104`、`:148-158`（缺该场景用例）
- **来源**：本次改动
- **判据**：review-checklist §11 / 测试覆盖缺口（分支零覆盖暴露实际缺陷）
- **描述**：测试矩阵漏掉 user-only 回落分支，使“HELLO 回落时用户名认证被跳过”的缺陷未被发现；后续修源码也缺少回归保护。

### [一般] 订阅相关公开 API 多处零用例覆盖

- **位置**：`f_redis/src/resp/Subscription_test.cj:104-180`、`f_redis/src/resp/MultiSubscription_test.cj:71-137`
- **来源**：本次改动
- **判据**：review-checklist §14 功能完备性（公开能力无验收）/ 测试覆盖缺口
- **描述**：退订状态维护（`subChannels`/`subPatterns` 增删、空数组退订全部）、模式订阅确认/消息、`PUNSUBSCRIBE` 关闭路径与 `isStopped` 返回值均无断言保护，回归无法被测试发现。

### [一般] `syncMaster()` 多主分支无视拓扑是否变化：每次调用都关闭并重建全部数据池

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:527-533`（契约注释 `:520-525`）
- **来源**：本次改动
- **判据**：review-checklist §11 契约与实现不符 / §10 设计合理性
- **描述**：调用 `syncMaster()` 做周期性哨兵同步的多主用户，每次调用（即使拓扑未变）都会关闭所有健康连接池并重新探测建池；这期间并发命令被 `poolMutex` 阻塞（见下条），且关闭池会中断/重建连接，和单主分支“未变返回 false 不动池”的语义不一致，也不满足方法注释承诺。

### [一般] `rebuildLocked()` 先关闭旧池再建新池，建池失败即丢弃健康数据池且无失败节流

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:326-338`（调用点 `:300`、`:316`、`:531`、`:549`、`:560`）
- **来源**：本次改动
- **判据**：review-checklist §11 错误处理 / §10 设计合理性；design.md:93“构造新实例 → store → 关闭旧实例”
- **描述**：控制面瞬时故障会连带销毁仍可用的数据面连接池；恢复前所有命令由“可用”变为报错，并且每次命令都重复探测网络。

### [一般] 按 `replicaAddrs`（含被排除的不可达从）判断提升节点，`switchActive` 可能抛未知节点异常

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:367-381`（`replicaAddrs` 收集）与 `:552-563`（`syncMaster` 复用）
- **来源**：本次改动
- **判据**：review-checklist §11 边界/错误路径不正确
- **描述**：Sentinel 在故障期间把原不可达从提升为主属于常见恢复路径；`syncMaster` 会抛异常中断，需人工 `refreshShard()` 才能恢复，自动切换退化。

### [一般] `buildMultiShard` 返回单分片 `ClientPool` 时未设置 `activeAddr`，手动 `markUnavailable` 恒抛异常、`isUnavailable` 恒为 false

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:469`、`:478-490`、`:741-744`、`:770-789`
- **来源**：本次改动
- **判据**：review-checklist §11 状态字段未同步 / §10 一致性
- **描述**：多主降级到单健康主（常见于部分分片故障）时，手动主节点可用性开关完全不可用，且不能通过 `isUnavailable` 观测；与 design §18.3 单主池替换/恢复语义不一致。

### [一般] `eventLoop` 在 `psubscribe` 成功瞬间重置退避，连接抖动时退化为固定 1s 重连

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:655-656`、`:697-714`
- **来源**：本次改动
- **判据**：review-checklist §11 错误处理/重连策略与注释不符（`:583` 声称 1s→2s→4s…上限 30s 指数退避）
- **描述**：短连接/频繁掉线场景下后台线程以 1s 固定周期重连并触发刷新，形成额外控制面流量与探测压力，与“断线指数退避”的设计承诺不符；对端持续“接受后立即断开”时会长期制造重连风暴。

### [一般] 全量命令读路径与刷新/探测共用一把 `poolMutex`，且网络 I/O 与关池等待在锁内

- **位置**：`f_redis/src/sentinel/sentinel_client.cj:291-338`、`:305-323`、`:527-577`、`:726-789`；对照 `f_redis/doc/spec/f-redis-client/design.md:93`
- **来源**：本次改动
- **判据**：review-checklist §12.2 锁粒度（锁内 I/O/回调、读路径无锁要求）/ §6.2 大粒度锁；design.md:93 明确要求“构造新实例 → store → 关闭旧实例，读路径无锁”
- **描述**：健康路径每条命令也要获取/释放全局 `poolMutex`；刷新、同步、降级重建、手动开关期间持锁跨越多个网络往返与最长数秒的关池等待，其他线程的业务命令全部阻塞。当前实现与 design 的无锁快照读路径不符，锁竞争和尾延迟影响需实测（见待验证假设）。

---

## 统计

- 严重：33 条
- 一般：65 条（其中存量 1 条）
- 存量统计：严重 0 / 一般 1


## 二、审查总结（review_summary.md）

# f_redis 审查总结

## 1. 审查范围与基线

- **审查日期**：2026-12-19
- **项目根**：`/storage/Users/currentUser/Documents/cangjie/projects/fountain/.worktrees/redis`
- **审查范围**：`f_redis`（本轮清单仅此 1 个模块）
- **基线**：分支 `feature/redis` → `master` 的 diff；`f_redis` 为新增模块，除标注「存量」外均属本次改动
- **报告**：`docs/review/2026-12-19/f_redis.md`（v1，已合并 `reviews/202612191914_f_redis/parts/f_redis.part01.md`…`part20.md` 共 20 份子轮报告）
- **过程清单**：`reviews/202612191914_f_redis/modules.md`、`files/f_redis.txt`（164 个文件：120 个 `.cj` + 44 个 `.md`）
- **审查方式**：只读静态审查（不构建、不跑测试、未连接真实 Redis）；对照 review-checklist §10/§11/§12/§13/§14 与模块规格/README 逐文件、逐方法核对
- **筛选口径（todo.md）**：仅收「严重」「一般」；忽略「轻微」「优化可行性方案」「待验证假设」；保留题目/位置/来源/判据/描述，忽略建议

## 2. 模块清单与状态

| # | 模块 | 相对路径 | .cj | .md | 合计 | 文件清单 | 报告文件 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | f_redis | `.` | 120 | 44 | 164 | `files/f_redis.txt` | `docs/review/2026-12-19/f_redis.md` | 已审 |

**文件覆盖核对**：报告「文件覆盖」表 164 行与 `files/f_redis.txt` 164 行逐行比对 **一致**——序号 1–164、文件名顺序、类型（120 `.cj` / 44 `.md`）、已读标记（全部 ✅）均对应，无漏行、无重复、无缺失文件，差异数 0。

## 3. 数量统计

| 模块 | 严重 | 一般 | 轻微 | 优化方案（堆内存 / CPU） | 待验证假设 | 存量 |
| --- | --- | --- | --- | --- | --- | --- |
| f_redis | 33 | 65（含存量 1） | 78 | 19（8 / 11） | 54（不计入） | 1 |
| **总计** | **33** | **65** | **78** | **19（8 / 11）** | **54** | **1** |

- 缺陷合计（进 `todo.md`）：98 条（严重 33 / 一般 65）
- 存量统计：严重 0 / 一般 1（`f_redis/src/f_redis.cj` 缺 Apache 2.0 版权头；另有「07 待确认清单」一条为混合来源、其中含存量部分，未单列为纯存量）
- 覆盖自检维度：§1 死代码 12、§2 重复逻辑 12、§3 空实现 0、§4 栈溢出 1、§5 OOM 4、§6.2 大粒度锁 3、§11 存量 BUG 1、§12 并发安全与锁粒度 18、§13 文档一致性 28、§14 功能完备性 20

## 4. 主要风险（按主题）

### 4.1 协议正确性与命令语义（约 9 条严重）
- 参数拼装缺失选项组引导关键字（`ZINTER*` 缺 `AGGREGATE`、`FT.CREATE` 缺 `ON`/`INDEXALL`、`CLIENT LIST/KILL`、`COMMAND LIST`、`MODULE LOADEX`、JSON `FORMAT`/`FPHA`、`FT.HYBRID` `POLICY`、`TS.MRANGE` `BUCKETTIMESTAMP`、`CLUSTER MIGRATION/SYNCSLOTS`），启用选项即发非法命令。
- 回复转换与真实回复形状不符：JSON 全族统一 `asJson`（integer/array/OK 必抛）；`CLIENT ID`/`CLUSTER KEYSLOT`/`LCS`/`ZRANGE WITHSCORES`/`XPENDING`/`PUBSUB NUMSUB` 等成功即抛或静默错乱；接口返回类型根因层（`bloomcommand`/`clustercommand`/`connectioncommand`/`stringcommand`/`streamcommand`）。
- 毫秒级超时按秒编码（`CLIENT PAUSE`/`WAIT`/`WAITAOF`/`MIGRATE`/`FT.*`/`TS.* BLOCK` 偏移 1000 倍），`CLIENT UNBLOCK` 多拼数值参数。
- 转换器边界：`asFloat` 手写 `parseF64` 不支持指数与 `inf` 且静默忽略尾随字符；`LuaValue.isArray()/str()` 违背「错形状返回 None」契约；`normalizeReply` 将 `ZRANGE WITHSCORES` 折成嵌套对但读侧用 `asStringList`；解码协议错误不回滚 `pos`/不关连接导致错位缓冲回池。

### 4.2 并发正确性与锁粒度（约 7 条严重）
- Cluster：`closed`/`isClosed()` 与 `pools` 并发无同步，`close()` 非终态且与 `poolForNode`/刷新竞态；`HashMap` 读写并发。
- Pool：`MasterSlavePool` 的 `active` 与 `pool` 两份独立原子引用，锁外分别取快照产生「旧节点 + 新池」错配；`MultiPool`/`MultiMasterSlavePool` 拓扑容器只在写侧加锁、读侧大量无锁访问（`partitionByNode` 锁外读环、`where maps`/闭包/广播/关闭）；`MultiPool.broadcastConcurrentImpl` 的 `done.dec()` 不在 `finally`，子线程异常导致调用线程永久阻塞；`MultiMasterSlavePool` 委派层无锁读 `masters`/重复查表，并发摘分片时丢结果、泄连接、HashMap 竞态。
- RESP/订阅：`Subscription` 写 socket 无锁（`mutex` 只保护本地集合）；`Resp` 写失败置 `closed=true` 却不关 socket、`close()` 又跳过关闭 → fd 泄漏。
- Sentinel：`closed`、监听线程与 `dataPool` 关闭路径缺同步；`sendSentinel` 未传 `timeout`，Sentinel 无响应时无限阻塞拖死数据面。
- 另有多处大粒度锁：Cluster 全局 `mutex`/Sentinel `poolMutex` 内包含网络 I/O 与关池等待（`ClientPool.close` 最长 2s/池），读路径与刷新/探测共用一把锁。

### 4.3 读写分离、读己之写与拓扑路由（约 8 条严重）
- 连接级有状态/事务命令经共享池逐次借还产生跨借用串扰；`TS.READ` 带 `BLOCK` 未走独立阻塞池。
- 写标记：阻塞写/多键目的键/批量写/手工变体大面积漏标；只读命令（Ro 脚本/LCS key2/XREAD 非阻塞读）判定漏键；`*STORE` 标错源键、只读命令过标。
- 路由校验：`PFMERGE`/`CMS.MERGE`/`SORT ... STORE`（含 `BY`/`GET` 模式键）在 Cluster/MultiPool/MultiMasterSlavePool 三层均只按目标键路由，跨节点/分片静默错误。
- 拓扑：刷新不更新已存在主节点的从节点配置，从节点变更后读分流继续用旧拓扑；多主拓扑中「主不可达且无可达从」的分片被直接剔除，哈希环缩容致键迁移到错误主节点。

### 4.4 资源生命周期与泄漏（约 4 条严重）
- 刷新槽表失败路径未关闭 `Resp` 连接，失败重试路径 TCP 句柄无界泄漏。
- `Resp` 写失败仅置 `closed=true` 不关 socket，`close()` 在 `closed=true` 时又跳过 `socket.close()`；pipeline 写异常完全未处理。
- Sentinel/Sentinel 监听线程关闭路径缺同步（见 4.2），以及池内 `borrow/release` 异常路径漏关客户端（部分列一般）。

### 4.5 内存边界与 RESP 健壮性（约 8 条严重）
- 每条带超时命令 `spawn` 一个休眠看门狗线程，线程数随 QPS×超时线性增长。
- 解码器按服务端声明长度直接 `ArrayList(size)` 预分配，无最大帧/行上限；嵌套聚合解析递归无深度上限（可打爆栈）；RESP3 double 解析不支持 `inf/nan` 且指数循环由输入决定无上限。
- 订阅：RESP2 回落连接静默丢弃全部订阅消息与确认；非 UTF-8 payload 使读线程因未捕获异常死亡、订阅假死；订阅队列无界增长必然 OOM。

### 4.6 一般缺陷（65 条）主题分布
- **文档/规格与实现漂移**（约 30 条）：README 连接预算、design §13 阻塞池/`maxSize=64`、Sentinel 定期全量刷新承诺、docs/09 门面 API 示例不可编译、`retryOnWrite` 契约不存在、一致性哈希环与虚拟节点命名、KeyIterator 公开 API、RESP 可见性/归一化、docs/03 覆盖清单 607/599 口径与骨架双路径漂移、`scripts/README.md` 与 `gen_commands.py` 不符等。
- **契约/健壮性**（约 15 条）：`Command` 接口剥离可选参数默认值、互斥选项缺校验、`aggregate.cj` 整条链路未接线、`mergeReplies(AllTrue)` 语义错误、`?? ""` 静默降级、`HashRing.removeSorted` 不校验相等、`KeyIterator.seen` 无界、`XREAD` 超时折叠空列表、`TS.* BLOCK` 建模为 `?Duration`、`hasCredentials` 不一致等。
- **并发/资源（一般级）**（约 12 条）：`ClientPool.blockingPool()` 与 `close()` 未共用同步、各池 `closed` 普通 `var`、持 `mutex` 调用 `close()`、`MultiPool` 归还路径缺 `finally`、`MultiMasterSlavePool.broadcast` 在 `try` 外取池、`MasterSlavePool.switchActive` 不清理旧从池、`doExecuteOn` 重复查表、`Subscription`/`MultiSubscription` 构造与 `isClosed()`、`Resp` 建连在 `try` 外、pipeline 遇错即止、`onPush` 未接线、`load`/`get` 容错、`syncMaster` 每次重建、`rebuildLocked` 失败丢健康池、`eventLoop` 退避重置等。
- **测试质量**（约 8 条）：`ErrorPropagation_test` 三用例实际未执行到目标分支、恒真断言、`RecordingPeer` 跨线程无同步、`Handshake_test` 缺回落路径、订阅 API 零覆盖、49 个新增测试文件缺 Apache 2.0 头、`TestFakeRedis` 竞态等。

### 4.7 轻微 / 优化方案 / 待验证假设（不计入 todo）
- 轻微 78 条：文档过期/统计数字过期、生成器与接口未用/重复 import、死参数 `isWrite`、重复逻辑与别名、测试断言过弱/清理缺 `finally`、大批测试缺版权头等。
- 优化方案 19 条（堆内存 8 / CPU 11）：均为无基线数据的候选优化（每命令临时 `ArrayList`/`toArray()`、`normalizeReply` 每命令 `toUpperCase`、`remove(at: 0)` 出队 O(n²)、`Reply` 默认空 `attrs`、不可变快照替代全局锁等）。
- 待验证假设 54 条：仅作为下一轮实测清单，不进入 `todo.md`/`tasks.md`。

## 5. 覆盖缺口

| 项目 | 情况 |
| --- | --- |
| 未审模块 | 无。本轮范围仅 `f_redis` 1 个模块，已审 |
| 失败模块 | 无 |
| 拆分子轮未合并部分 | 无。20 份子轮报告（part01–part20）全部合并入 v1 报告，无遗留、无失败子轮 |
| 文件覆盖缺口 | 无。164/164（120 `.cj` + 44 `.md`）全部读到，报告覆盖表与 `files/f_redis.txt` 逐行一致（差异 0） |
| 动态验证缺口 | 本轮为只读静态审查：未编译、未运行测试、未连真实 Redis；`RealRedisSmoke_test` 需 `F_REDIS_SMOKE=1` 且未执行；性能/内存结论均无 `cjprof`/bench 基线（54 条待验证假设、§6.1/§6.3/§6.4 热点/串行/低效算法均判 0 命中） |
| local mode 可行性 | 无峰值内存/基线数据（§9 未评估，0 命中），`cjpm.toml` 已全局开启 `--enable-local-mode`，后续热路径分配需评估 region 上限 |
| 范围外提示（不计入统计，5 项） | `scripts/gen_commands.py` 的 `main()`/`rows_of()` 近似重复且 `--emit-client` 未文档化；`docs/03` 部分列出的可选参数在 `command/*.cj` 无对应形参；`cjpm.toml` 全局开启 local mode；`docs/04-连接池设计.md` 虚拟节点串及示例取后继方向与实现不符；`sentinel_client_command.cj` 未被生成器覆盖，614 条薄壳需人工同步 |

## 6. 整体结论

- **覆盖完整**：`f_redis` 164/164 文件全量审查、20/20 子轮全部合并，覆盖表逐行一致，无未审/失败模块，无未合并子轮。
- **合入风险偏高，不建议直接合入**：存在 33 条严重缺陷，集中在四类阻塞项——① 命令参数拼装与回复转换/接口返回类型（约 9 条）；② 读写分流、读己之写与多键/多主路由语义（约 8 条）；③ 并发正确性与锁粒度（约 7 条，Cluster/Pool/Sentinel/Subscription 共享状态无锁或锁内 I/O）；④ 资源生命周期与 RESP 安全边界（约 8 条，连接泄漏、看门狗线程膨胀、按对端长度预分配、递归无上限、订阅丢消息与无界队列）。上述应在合入前修复并补回归用例。
- **一般与轻微可排期收敛**：65 条一般以文档/规格漂移（README 连接预算、design 过期 API、docs/09 门面示例不可编译、Sentinel 定期刷新承诺、docs/03 清单与生成器双路径漂移）、接口默认值/互斥校验缺失、测试质量（虚假覆盖、断言过弱、清理缺 `finally`、版权头）为主；78 条轻微为文档/统计过期、重复逻辑、未用 import、死代码与测试粒度问题。存量缺陷仅 1 条（`f_redis.cj` 缺版权头，是否修复待决定）。
- **性能侧**：19 条优化方案与 54 条待验证假设均无基线数据，只作为下一轮实测输入，不构成当前缺陷结论。
- **建议动作**：先修 33 条严重 → 补对应单测/假服务端 arg 断言 → 统一收口文档与规格 → 排期收敛 65 条一般与 78 条轻微 → 下一轮按待验证假设采集 profile/bench 数据评估优化方案。
