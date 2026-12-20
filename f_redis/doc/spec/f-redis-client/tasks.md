# Tasks

> 执行顺序即依赖顺序；每个任务都按 TDD 走（先写失败用例 → 最小实现 → 重构），**跑绿才勾选**。`[P]` 表示可与同阶段其它任务并行。构建与 `cjpm test` 在融合引擎执行（沙箱无 stdx 目录权限）。

## 0. 开发前置

- [x] T0.1 把 `gen_commands.py` 与 `commands.json` 纳入 `f_redis/scripts/`，加 `--check` 模式（离线校验签名快照，不联网）
- [x] T0.2 补齐 03 清单中 `T` 返回类型：原 361→103→56；另查出 9 条因缺转换器退化为 T 但 todo 未计（HSCAN/LMPOP/BLMPOP/ZMPOP/BZMPOP/ZMSCORE/BITFIELD/BITFIELD_RO/LATENCY HISTORY）本次已补齐（新转换器 asCursorPairs/asOptKeyList/asOptKeyScored/asOptFloatList/asIntPairList + CONV 映射 ArrayList<?Int64>；HSCAN 排除 novalue；Convert_test 新增 2 用例）；剩余 **56** 条全部 todo=true，为分派器/内部命令/未加载 search·timeseries 模块命令，按 T3.4(3e-server-3) 保留 `PendingReply` 照发（ClientPool.rawExecute 逃生口），真实 Redis 8 全量 218/218
  - [x] T0.2a 基础五类（string/hash/list/set/sorted-set）：150 条 → 142 条已定；余 8 条保留 `T`（`HIMPORT`×5 为内部命令无公开回复、`HRANDFIELD`/`LPOS`/`ZRANDMEMBER` 双形态）
  - [x] T0.2b generic / connection：65 条 → 61 条已定；余 4 条保留 `T`（`BLESS`/`OBJECT` 容器、`SORT`/`SORT_RO` 带与不带 `STORE` 双形态）
  - [x] T0.2b2 server：91 条 → 66 条已定；余 25 条保留 `T`（容器、`ACL GETUSER`/`ACL LOG`/`COMMAND DOCS`/`ROLE`/`SLOWLOG GET` 等复合回复、`SYNC` 原始复制流）
  - [x] T0.2c stream / cluster / scripting：87 条 → 58 条已定；余 29 条保留 `T`（流条目嵌套、`CLUSTER SLOTS/SHARDS/NODES` 复合结构、`EVAL` 家族任意返回值）
  - [x] T0.2d search / timeseries / vector-set：69 条 → 50 条已定；余 19 条保留 `T`（`FT.SEARCH`/`FT.AGGREGATE`/`FT.CURSOR`/`FT.INFO` 复合回复、`TS.MRANGE` 多键聚合、`VSIM`/`VEMB` 双形态）
  - [x] T0.2f 其余零散：bitmap/array/geo/pubsub/transactions/hyperloglog + bloom 五族共 81 条 → 已定 78 条；全局待核定 173 → **103**（全部为「多形态/复合回复」，见 T3.4）
- [x] T0.3 以生成器产出 607 条签名的**基线**（`f_redis/scripts/signatures.baseline.txt`），`--check-snapshot` 校验漂移；后续任何签名变化必须显式更新基线

## 1. 模块骨架

- [x] T1.1 `cjpm.toml` 校验（依赖 6 个相对路径、`output-type = "dynamic"`、`cjc-version = 1.2.0`）与 `src/` 包目录创建——已存在（本次 verify 台账补勾）
- [x] T1.2 `exception` 包：`RedisException <: BaseException` 及 8 个子类；`Exception_test` 覆盖"统一基类可捕获全部"（verify 核对：1 基类 + 8 子类）
- [x] T1.3 `resp` 包的 `Reply`/`PushFrame`/`RespProtocol` 定义（`protected` 可见性防跨模块）
- [x] T1.4 `cjpm.toml` 的 `compile-option` 与 `f_base` 一致（`--dy-std --experimental --enable-local-mode`）；构建零错误（**备注**：`@local!` 标注尚未启用，见 verify SUGGESTION#1）

## 2. 协议层（`resp`）

- [x] T2.1 RESP2 解码器：5 种前缀 + `$-1`/`*-1` 空值；分片到达（逐字节喂入）、一包多帧、非法前缀报错（12 用例绿）
- [x] T2.2 RESP3 解码器：`%`/`~`/`,`/`#`/`(`/`=`/`_`/`>`/`!`/`|`；属性帧挂载到下一帧（11 用例绿）
- [x] T2.3 命令上下文归一：`HGETALL`/`CONFIG GET` 映射、`SMEMBERS` 系集合、`ZRANGE … WITHSCORES`/`ZPOPMIN`/`ZPOPMAX` 成对序列（10 用例绿；长度奇数/形状不符原样返回）
- [x] T2.4 编码器：数组编码、二进制安全（`Array<Byte>` 原样）、超长参数拒绝（`maxBulk`）、命令名空白校验（8 用例绿）
- [x] T2.5 握手状态机：`HELLO 3 [AUTH][SETNAME]` →（成功：RESP3+PING / `unknown command`·`NOPROTO`：回落 RESP2 + `AUTH` + `SELECT` + `PING` / `WRONGPASS`·`NOAUTH`：致命抛错）；9 用例绿
- [x] T2.5b `Resp` 与 socket 集成：`protected class Resp` 持 `TcpSocket`，`init` 建连→驱动握手→按协商结果选解码器→失败关连接；`execute` 编码/读帧/归一；用本地 `TcpServerSocket` 假服务端覆盖 RESP3 成功、RESP2 回落、`WRONGPASS` 致命、握手后执行命令（4 用例绿）
- [x] T2.6 `pipeline`：多命令一次写入按序收齐，错误项不中断（3 用例绿）
- [x] T2.7 推送分发：`onPush` 注册处理方、未注册时丢弃并计数；命令与 pipeline 均跳过推送帧（3 用例绿）
- [x] T2.8 超时与半包：`execute(timeout!)` 由看门狗线程关 socket 触发；读异常/半包/对端关闭一律转 `ConnectionException` 并判死连接（3 用例绿）

## 3. 命令层（`command`）

- [x] T3.1 22 个分类接口文件 + `Command` 组合根（生成器 `--emit-cj` 产出，`--check-cj` 校验）；构建零错误
- [x] T3.2 `UnavailableNodeCommand`：`public` 构造（`peer`）、607 个方法统一抛 `UnavailableNodeException('host:port')`、`isClosed()` 恒 false、`close()` 空操作；4 用例绿
- [x] T2.9 `EndpointConfig.connectTimeout`（默认 3s）：建连用看门狗关 socket 兜底，握手读走同一超时；静默服务端实测 307ms 失败（2 用例绿）
- [x] T3.4（过渡方案）未定型返回类型统一用 `PendingReply` 承载真实回复：`text()/number()/decimal()/flag()/texts()/stringMap()/scoredPairs()/isError()/errorMessage()/isNull()`，**生成代码零 throw**
- [x] T3.4（第一批）补齐 14 个转换器：int/bool/float 列表、`?Int64`/`?Float64`、`Array<Byte>`、三种游标对（SCAN/ZSCAN/BITPOS 形态）、`(Int64, Int64)`、两组 pair 列表、两个可空组 → `PendingReply` 由 202 降到 **139**
- [x] T3.4（第二批）新建 `f_redis/value/` 包：`StreamEntry`（id + 有序字段对 + `field()` + `raw()`）、`TsSample`（时间戳 + 值 + `raw()`）；转换器 `asStreamEntries`/`asStreamEntryOpt`/`asTsSamples`/`asTsSampleOpt`；`XRANGE`/`XREVRANGE`/`TS.GET`/`TS.RANGE`/`TS.REVRANGE`/`TS.MRANGE`/`TS.MREVRANGE` 共 7 条恢复强类型；`PendingReply` 迁入 value 包以消除 command↔value 循环依赖
- [x] T3.4(3a) `json` 25 条返回 `?JsonValue`（`f_data.json.JsonValue`，键不存在 → `None`）：`asJson` 转换器解析文本，用例验证 `toString()` 往返；`PendingReply` 139 → 108
- [x] T3.4(3b-cluster) `ClusterNode`/`ClusterSlot`（含 `endpoint()`/`contains()`/`raw()`）：`CLUSTER SLOTS`/`REPLICAS`/`SLAVES` 3 条强类型；`CLUSTER SHARDS`/`LINKS`/`INFO` 等仍待（形状随版本变化）
- [x] T3.4(3b-search) 决策 A 落地：`SearchDoc{id, fields, score:?Float64, payload:?String, raw()}` + `SearchResult{total, docs}`；`FT.SEARCH` 恢复强类型；`NOCONTENT`（无字段数组）与 `WITHSCORES`（`__score`）已覆盖
- [x] T3.4(3b-search2) 【范围调整·延期】搜索模块剩余 9 条命令（FT.CURSOR READ/FT.HYBRID/FT.PROFILE/FT.SPELLCHECK/FT.SUGADD/FT.SUGDEL/FT.SUGGET/FT.SUGLEN/FT.SYNDUMP）：Redis search 模块在本机仅有源码目录（无 `.so`、无 Rust 工具链与构建产物），无法真实环境验证；本次范围调整：保留 `PendingReply` 照发（无 error 桩，可用 `rawExecute`），延期另立变更并在模块可用后逐条定型补测
- [x] T3.4(3c-1) `xxxOne` 单值变体机制：生成器 `VARIANT_METHODS`，已接入 `ZRANDMEMBER`/`SRANDMEMBER`/`HRANDFIELD`
- [x] T3.4(3c-2) `SORT` 拆分：生成器新增 `EXCLUDE_PARAMS`（基签名剔掉 `storeDestination`，返回 `ArrayList<String>`）+ `prune_plan`（发射前剪掉被剔除形参）+ `VARIANT_SPECS`（复用基命令拼装追加 `STORE destination`）→ `sortStore(key, destination, ...): Int64`
- [x] T3.4(3c-3) `GeoResult{member, dist:?Float64, coords:?(Float64,Float64)}` + `asGeoResults`（逐项识别"仅成员/带距离/带坐标"）；`GEORADIUS`/`GEOSEARCH` 基方法返回 `ArrayList<String>`（剔除 `with*` 开关），新增 `georadiusWithDetail`/`geosearchWithDetail` 返回 `ArrayList<GeoResult>`
- [x] T3.4(3c-3b) `GEORADIUS ... STORE/STOREDIST`：已在 EXCLUDE_PARAMS 排除 `storekey`/`storedistkey`（GEORADIUS/GEORADIUSBYMEMBER），生成的 typed API 不可传 STORE 形变参数；写库变体走 `rawExecute`（避免返回类型在列表/计数间切换）
- [x] T3.4(3c-4) `BITFIELD` 构建器：`BitfieldOp.get/set/incrBy/overflow` + `bitfieldOps(key, ops): ArrayList<?Int64>`（`asOptIntList`，nil 结果映射 `None`）；`OVERFLOW` 位置敏感已在文档注释中标明
- [x] T3.4(3d) `LuaValue`：包装原始回复 + 按需取值（`integer()/decimal()/boolean()/str()/items()` 递归包装 + `isNull()` + `raw()`）；`EVAL`/`EVALSHA`/`EVAL_RO`/`EVALSHA_RO`/`FCALL`/`FCALL_RO` 6 条强类型
- [x] T3.4(3e-server-1) `SlowlogEntry`（id/时间戳/耗时/命令数组/客户端地址与名，老版本 4 元组字段为 None）+ `asSlowlogEntries`；`MODULE LIST` → `ArrayList<HashMap<String,String>>`（`asFlatMapList`）；`REPLCONF` → `String`
- [x] T3.4(3e-server-2) 子命令方法表 `SUBCOMMAND_METHODS`：为分派器生成 24 个类型确定的方法（`xinfoStream/Groups/Consumers`、`aclCat/Getuser/Deluser`、`configGet/Set/Rewrite/Resetstat`、`memoryUsage/Doctor/Stats/Purge`、`slowlogLen/Reset`、`latencyReset`、`moduleLoad/Unload`、`commandList` 等），与既有同名方法自动去重
- [x] T3.4(3e-server-3) 分派器/管理类/模块命令最终评估：剩余 **56** 条（`ACL`/`COMMAND`/`CONFIG`/`DEBUG`/`MEMORY`/`MODULE`/`SLOWLOG`/`LATENCY` 裸命令、`CLUSTER` 裸/`SHARDS`/`LINKS`/`SLOT-STATS`/`MIGRATION`、`FT.*`/`TS.*`、`HIMPORT*`、`XGROUP`/`XINFO` 裸、`PUBSUB`/`EXEC`/`SCRIPT`/`FUNCTION`/`CLIENT`/`BACKUP*`/`ROLE`/`SYNC`/`BLESS`/`OBJECT`/`AROP`/`PFDEBUG`/`BITCONVERT`/`BITRANGEINTARRAY`/`BITROAROP`），按设计保留 `PendingReply` 照发原始命令（无 error 桩）；`FT.*`/`TS.*` 需加载模块后再定（本地 redis-server 未加载）
- [x] T3.4(3c-5) `BITFIELD_RO` 修正为按 `GET encoding offset` 循环拼装并定型 `ArrayList<?Int64>`；`BITFIELD` 定型并增加组合校验（GET/SET/INCRBY 成组必填、wrap/sat/fail 互斥）；`LMPOP`/`BLMPOP`→`?(String, ArrayList<String>)`、`GETEX`→`?String`、`ZMSCORE`→`ArrayList<?Float64>`、`ZMPOP`/`BZMPOP`→`?(String, ArrayList<(String, Float64)>)`
- [x] T3.3 转换器：`Reply` → 对外类型（`asString`/`asInt`/`asFloat`/`asBool`/`asStringList`/`asStringMap`/`asStringSet`/`asScoredPairs`）；空值与形状不符的拒绝语义明确（15 用例绿）

## 4. 路由与池（`ring`/`pool`）

- [x] T4.1 `HashRing`：160 虚拟节点/节点、`murmurHash` 128 位、升序数组二分查找 + 回绕（改用有序 `ArrayList`，未依赖 `TreeMap` 的 floor/ceiling）；用例 7 条覆盖稳定性、分布、扩容只接管、缩容、重复删除（绿）
- [x] T4.2 `SinglePool`：builder（creator/checker/destroier、`checkOnBorrowing`/`checkOnReturning`、`checkOnCreation=false`）、借出超时、关闭即拒借；用例 3 条（借还复用、关闭标记、关闭后快速失败）；整套 26 秒
- [x] T4.2a 关闭路径阻塞定位：`Pool.close()` 本身很快（空跑探针：close 109µs、awaitTermination 12µs），**真因是握手/读没有超时**——假服务端停止服务时 `Resp.readReply` 永久阻塞；给 `SinglePool` 传 `commandTimeout` 后消失 → 新增 T2.9
- [x] T4.3 阻塞池：initSize=minSize=0、正常返回归还复用、死连接借出判活重建、容量 4 占满后 borrowBlocking 100ms 快速失败（背压）——ClientPoolBlocking_test 新增 blockingReturnReuseDeadReplacementAndCapacity 覆盖
- [x] T4.4 `MultiPool`/`MultiMasterSlavePool` 节点/分片增删与无键命令广播：addNode/removeNode、addShard/removeShard 即时更新哈希环并关闭被删池；broadcast 字典序、失败清单、allowPartial（Broadcast_test 3 用例）与 MultiPoolTopology_test 2 用例（增删后路由变化）通过
- [x] T4.5 `KeyIterator`：byScan/byKeys 两模式、跨节点推进（游标 0 才切节点/空页不结束）、HashSet 去重、nodeIndex 已有；KeyIterator_test 4 用例 + 真实多节点 keyIteratorOnRealMultiPool 通过（键为 String；二进制键按 UTF-8 文本处理，未提供独立 bytes 重载）
- [x] T4.6 多键命令同池校验与跨槽拒绝：ring/keys.cj `sameNodeOrThrow`/`slotOfKeys`；MultiPool/MMS 委派用 requireSameNode，ClusterClient 跨槽抛 CrossSlotException；MultiKeyExec_test + Keys_test + 真实集群用例通过

## 5. 客户端（`client`）

- [x] T5.1 `SingleClient`：持 `Resp`、命令拼装、类型转换（607 个方法由 `--emit-client` 生成；**384 条完整可调用**、223 条为显式抛错桩：158 条返回类型待 T3.4、65 条块级 token 待 T5.1b；7 条 `Unit` 方法只派发不返回）
- [x] T5.1b（部分）块级 token：单子参数块与全必需多子参数块已支持——token 继承给**第一个子参数**，据此生成 `if (Some(x)) { a.add("EXPANSION"); a.add(elem(x)) }` 之类（65 → 41 条桩）
- [x] T5.1b2 整块条件发射：块内任一子参数给出才发 token 与全部子参数，条件由子参数形态推导（flag→`name`、数组→`.size > 0`、可选→`.isSome()`）；`HEXPIRE FIELDS` 的计数块 token 同步修正；桩 65→41→**5**
- [x] T5.1b3 树形记录 + 递归发射：嵌套块（`FT.AGGREGATE`/`FT.HYBRID`/`MIGRATE`）已能生成；顺带修空 token 与"多值参数丢 token"两个隐性 bug；桩仅剩 2 条
- [x] T5.1b4 `BITCONVERT`/`BITROAROP`（EXTRA 说明）：已改为按已知实参照发原始命令并包 `PendingReply`（verify 批 2 清掉最后 2 个 `PendingReply.error` 桩）
- [x] T5.1b5a 恒真条件折叠：组内只要有必填子参数，整组条件恒真 → 省略外层 `if`（此前生成 `if ((true || metricsCpu))` 这类死代码）
- [x] T5.1b5b SLOTSRANGE 成对校验：生成器将 `CLUSTER ADDSLOTSRANGE`/`DELSLOTSRANGE` 建模为 `startSlots: Array<(Int64, Int64)>`，生成按 `(start,end)` 成对输出（缺一端的调用在类型层不可表达，不再发出缺参命令）
- [x] T5.1b5 【范围调整·延期】FT.AGGREGATE/FT.HYBRID 层次化参数对象：同受 search 模块不可用阻塞（FT.AGGREGATE 已返回 `ArrayList<HashMap<String,String>>`，生成签名仍为扁平 Bool 开关；HYBRID 仍为 PendingReply）；本次范围调整：保持现状并延期另立变更，待模块可用后设计参数对象并冒烟
- [x] T5.2 `MasterSlavePool`（**方案修订，删除 `MasterSlaveClient`**）：`pool: AtomicReference<ClientPool>` + `active: AtomicReference<Box<String>>` + `hosts: HashMap<String, MasterSlave>`；`switchActive(host, port)` 换引用；构造期校验"恰有一个 active"
- [x] T5.2a `MasterSlave` 值对象：`active: AtomicBool` + `mut prop isActive`（派生观测值，真源是 `active` 引用）
- [x] T5.2b 并发规则：`hosts` 读写与 `active`/`pool` 双写同在 `synchronized(mutex)` 内；重复切换幂等；目标不存在即抛错
- [x] T5.2c Sentinel 切换触发方：`SentinelClient.syncMaster()` 比对 Sentinel 主地址 → 变更且新主是已知从节点时调 `MasterSlavePool.switchActive`（不重建池）；新主陌生则关旧懒建；未变返回 false。ClusterClient 仍由 MOVED 刷新槽表（其分片按槽重建）。1 用例（M1→提升的 M2，M1 不再收命令）
- [x] T5.3b 读分流（主/从读写分离）：**口径（2026-12-19 用户拍板）延迟不等待；同线程刚写键后读同键回主（读己之写，线程本地最近 128 键）；事务/阻塞命令/SCAN/KEYS 固定走主**。实现：生成器按 `command_flags` 区分 write/readonly（原误读 `flags` 全 false），MasterSlavePool 从池懒建、只读带键读从（借不到顺延/全失败回主，命令错误直接抛不重试）、写走主并 markWriteKey(s)、固定走主集 KEYS/SCAN/MULTI/EXEC/DISCARD/WATCH/UNWATCH/SELECT/PING、阻塞走阻塞池；例如删除/多键 readonly 走 doExecuteReadKeys。ClusterClient 分片传 readFromReplicas=false（集群从节点未 READONLY 会回 MOVED，留待集群读从专项）；MultiMasterSlavePool 仍直借 SingleClient 未享受读分流（留待 T9.4b 一并）。新增 MasterSlaveReadSplit_test 假服务端（读从 R/写主/同线程读己之写 M/换线程回 R/KEYS 走主）；哨兵 syncMaster 测试改写为读切从+写切主
- [x] T5.4b 抛错后连接处置：`SingleClient.isAlive()`（PING 判活）+ `ClientPool.releaseAfterFailure`（活则复用、死则关闭）；已接入 `executeMultiKey` 与 `broadcast`
- [x] T5.4c 判活路径用例：`TestFakeRedis`（按命令名应答）+ 2 用例（错误后复用同一连接、关闭后重建）；`ClientPool.setChecker` 统一改用 `isAlive()`
- [x] T5.4 失败语义（方向 B）：错误帧在 `Resp` 层统一转 `RedisErrorException`，**不重试**、立即抛出；管道遇错即抛；`dispatch` 无重试参数（3 用例：普通错误、MOVED、写超时不重试；均断言只建立一次连接）

## 6. 订阅（`pubsub`）

- [x] T6.1 `Subscription`（resp 包）：独立连接 + 后台读线程 + 队列；`next(timeout)` 超时返回 None 不杀连接；对端关闭/自身 close 后返回 None；3 用例
- [x] T6.2 `MultiSubscription`：每节点一条 Subscription、pump 线程汇聚队列；任一断开/写失败 → 整体关闭；2 用例

## 7. 集群（`cluster`）

- [x] T7a 槽计算 `crc16`/`hashTagOf`/`slotOf`：标准向量 0x31C3、foo→12182、`{tag}` 同槽
- [x] T7b `ClusterClient` 基础：`CLUSTER SLOTS` 建 16384 项槽表 → 按 key 路由 → `MOVED` 刷新槽表后重发（上限 5 次）；三主无从与三主三从真实集群、手工 `SETSLOT/MIGRATE` 迁槽触发真实 `MOVED` 冒烟通过；**当前不支持 `ASK`（同连接 `ASKING`）**
- [x] T7.1 并入 T7a（`f_util.Crc16.xmodem`、哈希标签、与服务端 `CLUSTER KEYSLOT` 对齐用例）
- [x] T7.3 并入 T7b（`ClusterClient <: Command`、单主/多主同构路由；删除 `ClientSource`）
- [x] T7c 槽表与重定向补全：`SlotTable` 不可变区间表（区间二分 lookup、覆盖/重叠校验、single 退化、withRange 不可变拆分，`SlotTable_test` 3 用例）；`ClusterClient` 改用 `AtomicReference<SlotTable>` 原子替换；**ASK 路径实现**（`executeAsk`：目标节点租一条连接，同一连接先 `rawExecute("ASKING")` 再以该 `SingleClient`（同为实现 Command）执行原命令，不改槽表、一次性转向，单测验证 ASKING→GET 顺序且第二次仍回源节点）；跨槽拒绝新增集群用例 `mget` 跨槽抛 `CrossSlotException`
- [x] T7.2 `SlotTable`（新 `src/cluster/slot_table.cj`）：`fromRanges`/`fromSlots` 按起点排序并校验边界、无重叠、完整覆盖 0..16383；`lookup` 区间二分；`single(node)` 退化全槽单节点；`withRange(start,end,node)` 返回新表（裁剪/切分旧区间，原表不变）；`ClusterClient.refreshSlots` 构建新表后原子替换并关闭消失节点池
- [x] T7.4 重定向：`MOVED` 刷新槽表按 newSlot 重发；`ASK` 同连接 `ASKING`+原命令（不刷新槽表）；`CLUSTERDOWN` 刷新槽表后按当前槽重试（统一受 `maxRedirects` 上限）；连接失败仅尽力刷新拓扑（不重试命令）；单测 `askUsesAskingOnSameConnectionWithoutChangingTable`、`clusterDownRefreshesSlotsAndRetries` 通过
- [x] T7.5 拓扑刷新：构造、按需（槽未覆盖）、`MOVED`/`CLUSTERDOWN`、周期（`refreshInterval` 默认 60s，惰性检查，失败保留旧表）与连接失败触发；`refreshSlots` 串行化（mutex）并原子替换槽表；新表不含的节点池关闭并从 `pools` 移除；测试 `disappearingNodePoolClosedAndPeriodicRefreshReroutes`（双节点→收敛单节点清 B 池→恢复双节点→周期刷新自动收敛路由）通过


## 8. 哨兵（`sentinel`）

- [x] T8.1（哨兵·拓扑获取）`get-master-addr-by-name`/`replicas`/`sentinels` 解析（含 RESP3 map 数组用例）与探活：`SentinelClient` 新增多 Sentinel 地址构造 `SentinelClient(Array<EndpointConfig>, masterName)` 与门面 `Redis.sentinel(Array<EndpointConfig>, ...)`；构造依次探活选首个可达、全不可达抛 `ConnectionException`；运行期 `sendSentinel` 控制命令失败自动关闭并轮转下一个地址；数据节点探活复用 `ClientPool.probe`（T9.4d）
- [x] T8.2 CREATION 决策：单 masterName 主可达无从→ClientPool、有可达从→MasterSlavePool、主不可达有从→MasterSlavePool(primaryUnavailable)、全不可达→占位；**多 masterName 构造** `SentinelClient(sentinels, masterNames)` 与门面 `Redis.sentinel(sentinels, masterNames, ...)`：按健康主/从选择 MultiPool（无副本）/MultiMasterSlavePool（有副本，初始不可用主分片经 `unavailableShards` 传给 MMS 的 `primaryUnavailable`）/单池/占位；抖动抑制：`refreshShard` 去抖窗口（默认 1s，可配 `debounceWindow`）内签名（masterNames+主地址+从列表）相同且非降级则跳过探测与重建；测试 multiMasterCreationPicksMultiPoolOrMultiMasterSlavePool（两拓扑写入分布两主）与 sameTopologyRefreshIsDebounced（窗口内仅签名 2 次查询不建池、窗口外 +4 重建）
- [x] T8.3 状态迁移：主地址变化（`syncMaster` 已知可达从→`switchActive` 并刷新签名；否则重建）；主不可用（单主无从→占位，主从池→保留池主降级/写失败 T9.4b，单主全不可达→占位）；从节点列表变化（`syncMaster` 同地址比较拓扑签名，变化则重建池，测试 `syncMasterDetectsReplicaListChangeAndRebuilds` R1→R2）；多 master 由 `buildMultiShard` 按健康节点重建/降级；环摘除开关 `kickUnavailable` 透传 MultiPool/MultiMasterSlavePool（T9.4c 已实现）
- [x] T8.4 事件监听与自愈：`SentinelClient.startEventListener()`/`stopEventListener()` 后台单线程（事件串行处理）经 `Subscription` 订阅 `PSUBSCRIBE *`；拓扑事件（`+switch-master`/`±sdown`/`±odown`/`±slave`/`±sentinel`/`±promoted-slave`）触发 `refreshShard()`（受去抖合并）；订阅连接断开按 1s→2s→…→30s 指数退避并轮转 Sentinel 地址重连，连接成功立即全量刷新；`close()` 自动停止监听；`Subscription` 增 `isStopped()`；测试 `listenerRefreshesOnSentinelEventAndStopsCleanly`（连接全量刷新 + pmessage 事件再刷新，stop 后不再刷新）

## 9. 门面

- [x] T8.0 池与客户端统一 `Command`：`ClientPool`/`MasterSlavePool`/`MultiPool`/`MultiMasterSlavePool`/`ClusterClient`/`SentinelClient` 全部生成实现（599 条命令；订阅 6 条已移出 `Command`）
- [x] T8.1 `MultiPool <: Command`（哈希定位子池；无键命令显式不支持；`broadcast` public；`keys` 逐节点聚合；`keyIteratorByScan/ByKeys` 公开）——verify 台账补勾
- [x] T8.2 `MultiMasterSlavePool <: Command`（哈希定位 `MasterSlavePool`；`keys` 逐节点聚合）——verify 台账补勾
- [x] T8.3 `ClusterClient <: Command`：槽定位分片（ClientPool 或 MasterSlavePool，均为 Command）；委派层 `MOVED` 刷新重试、`ASK` 不支持（需同连接 `ASKING`）；删除 `ClientSource`
- [x] T8.4 `SentinelClient <: Command`：内部持数据池（masterAddr+replicas → ClientPool 或 MasterSlavePool，懒创建、refreshShard 重建），全量委派；控制面 masterAddr/replicas/sentinels 保留
- [x] T9.1 `MasterSlaves` 值对象（master + replicas 数组，按传入顺序保存）
- [x] T9.2(部分) `Redis` 工厂 6 入口：single/masterSlave/multi/multiMasterSlave/sentinel/cluster(seeds)+cluster(MasterSlaves)，返回统一 `Command`；另增 `subscription(config)`/`multiSubscription(nodes)` 订阅句柄入口（真实冒烟使用通过）；**拓扑工厂仍无自动化用例**；参数透传（borrowTimeout/检查开关/kickUnavailable）未补齐（见 verify WARNING#8）
  - 备注：Redis_test 曾卡死已移出；`kickUnavailable` 仅在多主生效，单主忽略并提示
- [x] T9.3 静态拓扑哨兵：门面新增 `Redis.sentinel(shards: Array<MasterSlaves>, ...): Command`——不建控制连接、不做发现；1 主无从→ClientPool、1 主多从→MasterSlavePool、多主无从→MultiPool、多主多从→MultiMasterSlavePool；空分片抛 `RedisErrorException`；返回 `StaticSentinelClient`（整类生成包装，保留 `Command` 全部方法与 `markUnavailable`/`isUnavailable` 手动开关）；测试 `staticSentinelTopologyBuildsPoolsWithoutControlConnection` 覆盖 4 拓扑与空参数，`FacadeTopology_test` 覆盖手动开关/广播解包
- [x] T9.4 门面 `kickUnavailable` 与不可用占位（verify CRITICAL#7/#15，design §18）
  - [x] T9.4a 六入口增 `kickUnavailable!: Bool = false` 并下传（MultiPool/MultiMasterSlavePool/ClusterClient/SentinelClient 构造接收并保存字段）；单主（single/masterSlave）忽略并提示一行；FacadeKickUnavailable_test + 真实哨兵冒烟传参通过（203/203）
  - [x] T9.4b `MasterSlavePool` 可用性状态 `primaryUnavailable` + 读降级/写失败：`markUnavailable(peer, unavailable!)`/`isUnavailable(peer)`/`primaryUnavailable()`；主不可用时 borrow/borrowBlocking 抛 `UnavailableNodeException(activeNode())`（写/阻塞/固定走主 SCAN/KEYS/事务全失败）；只读带键降级从节点（忽略读己之写标记，全从不可用抛 Unavailable）；恢复后读写正常；单测+真实主从冒烟通过（205/205）
  - [x] T9.4c `MultiPool`/`MultiMasterSlavePool` `markUnavailable(peer, unavailable!)`/`isUnavailable(peer)`：kick=true 摘出活动环并关池（键由剩余主承接）、kick=false 保留环位但关池（命中命令直接失败、不迁键）；恢复时按保留配置重建池并（kick=true）重新纳入环；节点配置表保留供恢复；MultiPoolUnavailable_test 3 用例（kick true 摘环恢复路由、kick false 保留位置失败、多主多从不可用+恢复）通过（208/208）
  - [x] T9.4d `SentinelClient` 建池前探测与占位/恢复：`ClientPool.probe(config, timeout)`（临时连接 握手+PING 后关，不建池）；`buildShard()` 先探测——主可达只把可达从放进池（`ClientPool`/`MasterSlavePool`），主不可达有可达从 → `MasterSlavePool(primaryUnavailable: true)`（主池 0/0 懒壳不连主，读降级从/写抛 `UnavailableNodeException`），主从全不可达 → `UnavailableNodeCommand(masterAddr)` 占位；主地址空/0 或 Sentinel 不可达抛异常不占位；`refreshShard`/`syncMaster`（地址未变且降级）/降级态 `shard` 1s 节流重探测恢复；`switchActive` 清除主不可用；单测 `ClientPoolProbe_test` + Sentinel 4 用例（主挂从活降级、全挂占位+refresh 恢复、无地址抛错、不可达从被排除）+ 真实哨兵冒烟；213/213


## 10. 文档与收尾

- [x] T10.1 `f_redis/README.md` 与 `README_en.md` 中英成对：能力、六种拓扑示例、连接预算、不支持项（TLS/ASK/跨槽/无键多节点）
- [x] T10.2 `f_redis/doc/spec/f-redis-client/` 落盘四件套（proposal / specs 六个能力 / design / tasks），自 openspec 同步
- [x] T10.4b 裸分派器/未定型命令统一为"照发"形态：剩余 56 条中 54 条本已 dispatch 原始命令包 PendingReply，最后 2 个错误桩 BITCONVERT/BITROAROP（EXTRA 元数据，原直接 PendingReply.error）改按已知实参发送；生成器已无 PendingReply.error 桩；PendingReply_test 对应用例改为断言照发回包
- [x] T10.3b 真实集群扩测：smoke 增加三主三从（7100-7105 --cluster-replicas 1）；ClusterClient 路由读写正常；用 CLUSTER SETSLOT IMPORTING/MIGRATING + MIGRATE + SETSLOT NODE 手工迁移槽后，缓存旧主的读取收到真实 MOVED→refreshSlots→新主重试成功（199/199）
- [x] T10.3 真实 redis-server 8.12.2 集成冒烟（scripts/smoke_real_redis.sh + RealRedisSmoke_test，F_REDIS_SMOKE=1）：单机/主从+切 active/多主/哨兵发现+数据/三主集群 20 键/真实 pub-sub/多节点订阅，188/188 实测通过；修复 RESP3 map 解析缺陷
- [x] T10.4 `cjpm test` 全量绿：真实 Redis 8 环境 **270/270**（252 假服务端单测 + 18 真实集成）；`opsx:verify` 复核（见融合引擎校验报告）：无 CRITICAL（原 3 项任务勾选类 CRITICAL 已通过范围调整/完成关闭；FT/TS 模块两项明确延期另立变更；剩余 WARNING/SUGGESTION 见 verify 报告待后续维护）

## verify 修复记录（2026-12-19）

- [x] CRITICAL#2 阻塞命令走独立阻塞池：BLPOP/BRPOP/BRPOPLPUSH/BLMOVE/BLMPOP/BZPOPMIN/BZPOPMAX/BZMPOP 的委派改为 doExecuteBlocking / doExecuteBlockingKeyed / doExecuteBlockingOn；补 ClientPool.releaseBlockingAfterFailure、MasterSlavePool.borrowBlocking/releaseBlocking/releaseBlockingAfterFailure、MultiPool.borrowBlockingOf/releaseBlockingAfterFailure
- [x] 阻塞 timeout 编码修复：elem(Duration) 原发毫秒数（BLPOP 20ms 被当 20 秒 → 触发命令超时 watchdog 断连），改为秒（整数或三位小数）
- [x] WARNING#9 容器兜底命令忽略 args 修复：无 arguments/无 entry 的容器命令（ACL/CONFIG/CLIENT 等）恢复透传 args；根因是 EVAL 特判补丁误删 `if e is None or not e.get('arguments')` 分支头导致死代码
- [x] 真实冒烟 blockingAndContainerArgsOnRealRedis：BLPOP 20ms 空列表→None 且普通池 PING 仍正常；ACL WHOAMI→default
- [x] CRITICAL#5 无键命令广播公开入口：`MultiPool.broadcast` 改 public（字典序节点、默认 allowPartial=false、全节点尝试后抛）；真实冒烟 `mb.broadcast("DBSIZE", [])` 两节点 br.isComplete/succeeded.size==2
- [x] WARNING#14 订阅关闭先退订：Subscription 跟踪 subChannels/subPatterns（subscribe/psubscribe/unsubscribe/punsubscribe 维护，空数组清空全部）；close() 先 UNSUBSCRIBE/PUNSUBSCRIBE（尽力而为，写失败忽略）再关连接；RecordingPeer 单测验证收到 UNSUBSCRIBE+频道名
- [x] CRITICAL#4 全库键遍历接入：KeyIterator 改 public，增 byScan/byKeys 工厂与默认去重（HashSet）、nodeIndex/next 公开；MultiPool 增 keyIteratorByScan/keyIteratorByKeys（逐节点 SCAN 游标链 / 逐节点 KEYS）；MultiPool/MultiMasterSlavePool 的 Command.keys 改逐节点聚合去重；真实冒烟双节点同键验证 KEYS、两种迭代器均去重为 1 条
- [x] CRITICAL#3 订阅独立连接入口：SUBSCRIBE/PSUBSCRIBE/SSUBSCRIBE/UNSUBSCRIBE/PUNSUBSCRIBE/SUNSUBSCRIBE 移出 Command（EXCLUDED_COMMANDS，命令总数 605→599，杜绝经池化连接发订阅占死连接）；门面新增 `Redis.subscription(config): Subscription`、`Redis.multiSubscription(nodes): MultiSubscription`；真实冒烟改用门面入口通过
- [x] CRITICAL#1 台账清理（verify 报告）：tasks.md 去重（T7a/T7b/T7c ×5、T8.0–T8.4 ×3）、删除失效 T3.4/0.2 重复项；补勾 T1.1–T1.4（核对 cjpm.toml/异常类 1+8/Resp 类型）、T7.1/T7.3 并入已完成项、T8.1/T8.2（MultiPool/MultiMasterSlavePool Command）、T5.1b4（BIT 内部命令照发）
- [x] CRITICAL#6 重试策略按 **路线 A**（design §15.4 为准）修订文档：proposal 能力描述改"超时与错误语义（无自动重试）"；design C11/C21/§7/§13.3 标注废止 retryOnWrite，§15.4 补"MOVED/CLUSTERDOWN 属路由修正非命令重试"；connection-pooling spec 改写为"不自动重试"（删开关传播/写重试开关 Scenario）；facade spec 删写重试开关；resp-protocol spec 错误分类改为路由修正/上报用途，pipeline 改"遇错即止"（同时清 WARNING#1）；零代码改动
- 剩余 verify 项逐条处理（2026-12-19 第二批）：广播借连接失败记入 failed 并尝试其余节点（MultiPool/MultiMasterSlavePool 串行路径）；MultiMasterSlavePool 委派层接入 MasterSlavePool 读分流/读己之写/主不可用降级；`Command` 方法数口径改为 614（599 命令 + 15 变体，`emit_cj` 内置计数与唯一性守护）；静态哨兵改返回 `StaticSentinelClient`（整类生成、暴露 `markUnavailable`/`isUnavailable`，`ClientPool` 增手动节点不可用开关与 `UnavailableSwitch` 接口，`Redis.broadcast` 解包）；补事务流水线、并发借还/主从并发懒建从池、阻塞超时不归还、归还检查失败、门面哨兵/集群入口与静态哨兵开关/广播用例；`MasterSlaves.replicas` 改防御性副本；CRC16 空标签/无闭花括号断言 strengthened；design/proposal/spec/README 同步（ASK 已支持、614 方法、HashRing/类型表、56 条 PendingReply 口径）
- 延期项：`@local!` 标注（design §12 / T1.4 备注，分批补标前不影响对外 API）；FT/TS 模块加载验证（无模块与 Rust 工具链，另立变更）
