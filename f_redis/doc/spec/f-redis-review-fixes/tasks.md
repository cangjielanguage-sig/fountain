# Tasks: f_redis 审查缺陷修复

> 执行顺序即依赖顺序；每组任务按 TDD 执行：先补失败用例 → 最小修复 → 回归与重构，**跑绿才勾选**。`[P]` 表示可与同阶段其他任务并行。问题编号：严重/一般为 `f_redis-1` ~ `f_redis-98`（存量项 `f_redis-59S`，替代一般项 59 号），轻微为 `f_redis-99` ~ `f_redis-176`；每条编号在文末「问题编号映射表」中给出唯一主任务。首轮 `opsx-verify` 复核发现的 13 项（V1–V13）映射到第 6 节 T6.x 与文末「复核问题映射表」。

## 0. 基线与测试基础设施

- [x] T0.1 确认 `feature/redis` 基线、只读输入报告与 `git diff master` 范围；建立问题编号台账（176 条，含存量 `f_redis-59S`）并与 `todo.md` / 报告核对无遗漏
- [x] T0.2 扩展 `TestFakeRedis` 为命令级应答假服务端：原子运行状态、accept 异常捕获、连接跟踪与关闭、按完整 RESP 命令（处理拆包/粘包）匹配应答；迁移 `MasterSlavePool_test`/`MultiKeyExec_test`/`MultiPool_test` 固定脚本（`f_redis-78`）
- [x] T0.3 建立测试清理模板（`try/finally` 关闭池、假服务端、监听 socket）与异步结果采集 helper（区分未完成/`None`/异常、保存 Future、带超时诊断），用于后续全部用例（`f_redis-141`, `f_redis-144`, `f_redis-145`）

## 1. 协议与命令契约

- [x] T1.1 修复命令参数拼装：选项组引导关键字、互斥/成组选项校验、毫秒超时编码、`CLIENT UNBLOCK` 参数、`TS.* BLOCK` 枚举 token（`f_redis-1`, `f_redis-4`, `f_redis-54`, `f_redis-55`, `f_redis-79`）
- [x] T1.2 修复回复形状与返回类型：JSON 全族按真实回复转换、`CLIENT ID`/`CLUSTER KEYSLOT`/`CLUSTER BUMPEPOCH`/`ClientKill`/`FT.TAGVALS`/`LCS`/`PUBSUB NUMSUB`/`ZRANGE* WITHSCORES`/`ZSCAN`/`XPENDING`、接口返回类型与 `XREAD` 空结果语义（`f_redis-2`, `f_redis-3`, `f_redis-29`, `f_redis-70`）
- [x] T1.3 修复转换器与值层：统一浮点解析（指数/`inf`/`nan`/尾随校验）、`LuaValue.isArray/str` 错形状语义、去除 `?? ""` 与奇数长度静默丢尾、`lenientText/Float` 边界、`ReplyBigNumber` 出口、`raw()` 粒度统一、注释对齐（`f_redis-9`, `f_redis-10`, `f_redis-67`, `f_redis-69`, `f_redis-124`, `f_redis-125`, `f_redis-126`, `f_redis-127`, `f_redis-128`, `f_redis-130`, `f_redis-158`, `f_redis-160`, `f_redis-161`）
- [x] T1.4 修复生成器与 `Command` 接口：可选参数默认值口径（仓颉接口不声明默认值，实现类提供默认值，`docs/02` 说明经 `Command` 调用须显式传命名参数）、可重复 block 参数、选项可达入口、`auth` 等签名与计数、互斥/重复条件、参数命名、`isWrite` 死参数、`*One`/`*Legacy` 收口方案；同步重新生成 22 个接口、SingleClient、池委派与 03 清单（`f_redis-46`, `f_redis-48`, `f_redis-49`, `f_redis-50`, `f_redis-53`, `f_redis-64`, `f_redis-101`, `f_redis-106`, `f_redis-107`, `f_redis-108`, `f_redis-149`）

## 2. RESP 健壮性、连接与订阅

- [x] T2.1 解码器安全边界：最大帧/行/预分配/递归深度/指数上限、RESP2 bulk 显式长度上限（预留 T6.4 收口）、十进制溢出检查、CRLF 校验、协议错误回滚 `pos` 并关闭连接、`ReplyBigNumber` 与编码器控制字符校验、握手 `hasCredentials` 统一（`f_redis-21`, `f_redis-22`, `f_redis-23`, `f_redis-30`, `f_redis-81`, `f_redis-86`, `f_redis-159`）
- [x] T2.2 超时与连接生命周期：移除每命令休眠看门狗线程、`Resp` 建连使用超时并统一异常、写失败关闭 socket、`close()` 幂等释放、pipeline 语义与异常处理（`f_redis-20`, `f_redis-28`, `f_redis-84`, `f_redis-85`, `f_redis-88`）
- [x] T2.3 订阅与推送：RESP2 订阅帧解析、非 UTF-8 payload 处理/二进制安全、队列上限、写 socket 锁、`MultiSubscription` 构造回滚与 `psubscribe` 失败关闭、`isClosed` 原子、公开 `onPush`/`droppedPushCount` 生产接线、`Reply` 保持模块内 `protected` 且 `rawExecute`/`rawExecuteBytes` 返回 `PendingReply`、`PushFrame` 公开并同步 `docs/08`（`f_redis-24`, `f_redis-25`, `f_redis-26`, `f_redis-27`, `f_redis-82`, `f_redis-83`, `f_redis-87`）

## 3. 池并发、生命周期与读写分离

- [x] T3.1 Cluster 并发与资源：刷新失败关闭 `Resp`、`closed` 终态与 `pools` 同步、关闭后禁建池、从节点变更重建池、锁内 I/O 与关池等待外移、MOVED 用 `withRange` 单槽更新、`kickUnavailable` 语义（`f_redis-5`, `f_redis-6`, `f_redis-7`, `f_redis-61`, `f_redis-62`, `f_redis-63`, `f_redis-98`）
- [x] T3.2 池并发与生命周期：`MasterSlavePool` 单一快照、`switchActive` 清理旧从池、三池 `closed` 原子化、`blockingPool` 与 `close` 同步、拓扑容器快照化/加锁、委派层一次取池与 `finally` 归还、广播并发 `done.dec()`、移除锁内关池等待、`borrowTimeout` 契约明确（`f_redis-11`, `f_redis-12`, `f_redis-13`, `f_redis-19`, `f_redis-71`, `f_redis-72`, `f_redis-73`, `f_redis-74`, `f_redis-75`, `f_redis-76`, `f_redis-136`, `f_redis-148`）
- [x] T3.3 连接级命令隔离与读己之写：共享池拒绝事务/有状态命令、`TS.READ BLOCK` 走阻塞池、写命令写键标记补全与纠错、只读命令键参数补全、`KeyIterator.seen` 有界、`doExecuteOn`/`doExecuteBlockingOn` 归还修正、清理重复借还模板（`f_redis-14`, `f_redis-15`, `f_redis-16`, `f_redis-17`, `f_redis-18`, `f_redis-77`, `f_redis-80`）

## 4. 多键路由、Ring 与 Sentinel

- [x] T4.1 多键同节点/同分片/同槽校验与 Ring：三层补齐 `PFMERGE`/`CMS.MERGE`/`SORT ... STORE` 及 `BY`/`GET` 外部键校验、抽出校验 helper、`HashRing.removeSorted` 校验相等、`aggregate` 链路按设计接入或移除并修正 `AllTrue` 空输入语义、`keys()` 复用 `KeyIterator`（`f_redis-8`, `f_redis-65`, `f_redis-66`, `f_redis-68`, `f_redis-151`, `f_redis-153`, `f_redis-154`）
- [x] T4.2 Sentinel 修复：关闭/监听/`dataPool` 同步与终态、控制命令超时、多主失联分片保留或摘环、定期全量刷新（`periodicRefreshInterval` 默认 30s，构造参数可配置由 T6.3 收口）、`syncMaster` 幂等、`rebuildLocked` 先建后换与节流、提升节点按可达从判断、单分片 `activeAddr`、监听退避重置、端口解析与状态字段一致（`f_redis-31`, `f_redis-32`, `f_redis-33`, `f_redis-36`, `f_redis-93`, `f_redis-94`, `f_redis-95`, `f_redis-96`, `f_redis-97`, `f_redis-173`, `f_redis-176`）
- [x] T4.3 节点地址与端口解析：`parseNode`/`parseRedirect`/`parsePort` 支持 `[IPv6]:port` 与 `1..65535` 校验（`f_redis-120`, `f_redis-173`）

## 5. 文档、门面、合规与测试

- [x] T5.1 文档与规格同步：README 连接预算/公开 API/测试数/订阅说明、design/tasks 过期陈述、docs/01~09（含 docs/08 协议类型可见性）、03 清单、07 待确认清单、docs/README、scripts/README、模块规格（`f_redis-34`, `f_redis-35`, `f_redis-37`, `f_redis-38`, `f_redis-39`, `f_redis-40`, `f_redis-41`, `f_redis-42`, `f_redis-43`, `f_redis-44`, `f_redis-45`, `f_redis-47`, `f_redis-51`, `f_redis-52`, `f_redis-99`, `f_redis-100`, `f_redis-102`, `f_redis-103`, `f_redis-104`, `f_redis-111`, `f_redis-114`, `f_redis-135`, `f_redis-162`）
- [x] T5.2 门面修复：`Redis.cluster` 的 `kickUnavailable` 生效/提示、`Redis.broadcast` 多拓扑能力或如实契约、`notifyKickIgnoredOnce` CAS、`Redis` 文档注释绑定、抽公共默认值/转换 helper、`GroupOptions` 注释对齐（`f_redis-57`, `f_redis-60`, `f_redis-110`, `f_redis-112`, `f_redis-113`, `f_redis-114`, `f_redis-135`）
- [x] T5.3 合规与静态清理：49 个测试文件与存量 `f_redis.cj` 补完整 Apache 2.0 头、6 个截断头补齐、未使用/重复 import 清理、死代码与重复逻辑清理（`Pool`/`Sentinel`/`Resp`/测试辅助/构造器/`parsePort` 等）、重复条件与死字段清理（`f_redis-58`, `f_redis-59S`, `f_redis-105`, `f_redis-109`, `f_redis-119`, `f_redis-123`, `f_redis-131`, `f_redis-132`, `f_redis-133`, `f_redis-134`, `f_redis-138`, `f_redis-140`, `f_redis-150`, `f_redis-152`, `f_redis-155`, `f_redis-156`, `f_redis-157`, `f_redis-171`, `f_redis-172`, `f_redis-175`）
- [x] T5.4 测试质量与覆盖：修虚假覆盖与恒真断言、`RecordingPeer` 同步、`Handshake_test` user-only、订阅公开 API、Session/Cluster/Sentinel/门面缺失场景、弱断言与白盒/时序/清理问题、占位命令表驱动覆盖（`f_redis-56`, `f_redis-89`, `f_redis-90`, `f_redis-91`, `f_redis-92`, `f_redis-115`, `f_redis-116`, `f_redis-117`, `f_redis-118`, `f_redis-121`, `f_redis-122`, `f_redis-129`, `f_redis-137`, `f_redis-139`, `f_redis-141`, `f_redis-142`, `f_redis-143`, `f_redis-144`, `f_redis-145`, `f_redis-146`, `f_redis-147`, `f_redis-163`, `f_redis-164`, `f_redis-165`, `f_redis-166`, `f_redis-167`, `f_redis-168`, `f_redis-169`, `f_redis-170`, `f_redis-174`）
- [x] T5.5 总体验收：全量 `cjpm test`、生成器 `--check`/`--check-cj`/`--check-snapshot`、文档示例编译与公开 API 核对；逐条确认 176 条编号已闭环（优化方案与待验证假设保持未纳入）

## 6. verify 复核修复（第二轮）

> 首轮 apply 后 `opsx-verify` 复核结果：1 CRITICAL / 10 WARNING / 2 SUGGESTION（V1–V13，见 design §2.6）。按 TDD 先补失败用例再修复，跑绿才勾选。

- [x] T6.1 [严重] `MultiPoolCommand` 阻塞分流：`tsRead`/`xread`/`xreadgroup` 在 `blockMilliseconds` 为 `Some` 时改走独立阻塞池路径（保留多键同节点校验），补单测断言阻塞命令不占用普通池（V1）
- [x] T6.2 [一般] 写键标记与外部键校验纠错：`MasterSlavePoolCommand`/`MultiMasterSlavePoolCommand` 的 `cmsMerge` 仅标记目标键 `key`、不标记只读源键；`jsonMset` 在支持的池（`ClientPool`/`MasterSlavePool`）标记全部 triplet 首项键；Cluster/`MultiPool`/`MultiMasterSlavePool` 的 `sort`/`sortStore` 将 `BY`/`GET` 外部键纳入同槽/同节点校验；补回归用例（V2, V3）
- [x] T6.3 [一般] Sentinel 锁粒度与周期参数：`refreshShard`/`shard` 降级重探测/`rebuildLocked`/`close` 的网络探活、建池与旧池关闭移出 `poolMutex`（构造新池→原子替换→锁外关闭旧池）；`periodicRefreshInterval` 改为构造参数（默认 30s）并透传门面/静态工厂；补并发刷新/关闭、周期刷新与配置透传用例（V4, V7）
- [x] T6.4 [一般] 协议与订阅边界：清理剩余静默降级转换（`convert.cj` 等 `?? ""`、null 跳过、奇数长度丢尾，仅保留文档化的 `asStringOrEmpty` 例外）；`MultiSubscription` 暴露 `droppedCount()` 并补有界队列丢弃用例；RESP2 `parseBulk` 增加显式 bulk 长度上限并在等待数据前拒绝；补超限/丢弃用例（V5, V6）
- [x] T6.5 [一般] 文档示例与测试清理：修正 `README.md`/`README_en.md`/`docs/09` 的 `single.set("k","v")` 示例（`Command` 接口不声明默认值，改为显式传命名参数或具体客户端变量）并编译核对；测试关键路径补 `try/finally` 清理（假服务端/池/监听 socket）与失败路径；补 Cluster 从节点变更/MOVED、RESP 边界、Sentinel 刷新/关闭、Command 委派等回归缺口（V8, V9, V10）
- [x] T6.6 [轻微] 静态清理与文档对齐：移除 `single_client.cj` 重复 import；处理 `ClusterClient.kickUnavailable` 死字段（按门面契约生效或移除并统一提示）；同步 `docs/08`（及 `docs/01`/`docs/07`）中 `PushFrame` 公开可见性与 `Reply`/`rawExecute` 返回 `PendingReply` 的描述（V11, V12, V13）
- [x] T6.7 复核验收：全量 `cjpm test`、真实 Redis 8 冒烟、`gen_commands.py --check`/`--check-cj`/`--check-snapshot` 全绿；重跑 `opsx-verify` 确认 CRITICAL 清零、WARNING 收敛；同步 `f_redis/doc/spec/f-redis-review-fixes/`

## 7. verify 第二轮复核修复（W1–W9）

> 第二轮 apply 后 `opsx-verify` 复核结果：2 CRITICAL / 6 WARNING / 1 SUGGESTION。按 TDD 先补失败用例再修复，跑绿才勾选。

- [x] T7.1 [严重] 修复恒真负向解码用例：`Resp2Decoder_test.cj` / `Resp3Decoder_test.cj` 的非法前缀用例只捕获并断言 `RedisErrorException`（含期望消息），`@Fail` 移出 `try` 或改用标志位，确保解码器不抛错时用例失败（W1）
- [x] T7.2 [严重] 修复 `ErrorPropagation_test` 虚假覆盖与资源泄漏：假服务端脚本分离为「成功握手（HELLO+PONG）+ 指定命令错误帧」，保留并 `try/finally` 关闭 `server`，断言命令路径确实执行且错误来自命令帧（W2）
- [x] T7.3 [一般] 关键路径测试补 `try/finally` 清理：覆盖 `Subscription_test`、`CommandWire_test`、`ConnectTimeout_test`、`MultiPoolTopology_test`、`Broadcast_test`、`ConcurrentBroadcast_test`、`ClientPoolBlocking_test`、`SingleClient_test` 等创建 socket/池/订阅/`Resp` 的用例，并补失败路径清理断言（W3）
- [x] T7.4 [一般] 文档与实现/统计同步：`docs/01`/`docs/04` 对象模型（`SinglePool`/`MasterSlaveClient`/`PoolOptions`）；`docs/07`/`docs/08` 的 `retryOnWrite` 标为未实现例外或移除；`docs/README` 计数；`docs/08` 代码示例 `timeout!: ?Duration = None`；`docs/03/json.md` 待核定计数与返回列；README/README_en 测试数（292=274+18）及公开能力（`KeyIterator`、`Redis.broadcast`、`StaticSentinelClient`、事件监听、手动可用性开关）（W4）
- [x] T7.5 [一般] 转换器严格化：`value/convert.cj` 的 `lenientText` 对 `ReplyNull`/不支持形状改抛 `RedisErrorException`（或为扁平映射/搜索结果/地理/流/ACL/延迟路径提供严格文本 helper 并替换）；补 `asFlatMap`/`asStringIntMap` 的 null 与奇数长度回归（W5）
- [x] T7.6 [一般] RESP3 double 数字位数上限：`resp/number_text.cj` 的 `parseRespDouble` 增加最大尾数数字位数常量并在累加时立即拒绝，抛 `RedisErrorException`；补超长尾数/前导零/指数边界测试（W6）
- [x] T7.7 [一般] 推送分发在池入口补全：`ClientPool` 补 `droppedPushCount()`（覆盖主/阻塞/销毁连接或按设计主池）并在各池 `Command` 委派（或 `ClientPool` 公开入口）暴露 `onPush`/`droppedPushCount`，同步 design/docs/08；补 `SingleClient`/`ClientPool` 的 `CLIENT TRACKING` 推送接线用例（W7）
- [x] T7.8 [一般] 场景回归补齐：IPv6/端口边界（`parseNodeAddress`/`parsePort`）、`Handshake_test` user-only 回落、Sentinel 假死超时轮转与多主 `kickUnavailable=false` 保留环位、Cluster 种子 `CLUSTER SLOTS` 异常关闭临时 `Resp`、高频带超时命令线程数不线性增长、`Subscription` 队列上限/丢弃计数/并发订阅与关闭、`MasterSlavePool` 并发 `switchActive` 借还、`Resp` 写失败后 `close` 幂等（W8）
- [x] T7.9 [轻微] `ring/aggregate.cj` 的 `MergeMode.AllTrue` 更名（`Sum`/`HitCount`）或删除未用模式并同步注释与 `Aggregate_test` 用例名（W9）
- [x] T7.10 复核验收：全量 `cjpm test`、真实 Redis 8 冒烟、`gen_commands.py --check`/`--check-cj`/`--check-snapshot` 全绿；重跑 `opsx-verify` 确认 CRITICAL 清零、WARNING 收敛；同步 doc/spec 副本

## 8. 场景覆盖与集成清理（第三次复核）

> 第二轮复核后再次 `opsx-verify`：CRITICAL 0、6 WARNING（场景用例覆盖不足 + 集成冒烟无 finally）、1 SUGGESTION（文档追溯）。按 TDD 补齐，跑绿才勾选。

- [x] T8.1 补「多组重复参数」线协议断言：`geoadd`/`jsonMset`/`tsMadd` 一次携带全部组（在 `CommandWire_test` 或 `Command_test`）
- [x] T8.2 补「互斥选项」用例：`SET NX/XX`、`BLMOVE LEFT/RIGHT`、`BITOP` 多操作符均抛 `RedisErrorException`
- [x] T8.3 补「毫秒超时与特殊令牌」编码断言：`wait`/`waitaof`/`migrate`/`ftAggregate(timeout:)`/`tsAdd(duplicatePolicyBLOCK:)`
- [x] T8.4 补「LCS 多形态回复」用例：`lcs(..., len: true)` 与 `idx: true` 经 `PendingReply` 正确读取
- [x] T8.5 补「协议解析中途失败」Resp 层用例：假服务端返回畸形帧后 `Resp.isClosed()` 为真且再次 `execute` 抛 `ConnectionException`
- [x] T8.6 `RealRedisSmoke_test.cj` 的 18 个集成用例统一补 `try/finally` 资源清理（或抽取清理 helper）
- [x] T8.7 复核验收：全量 `cjpm test`、真实 Redis 8 冒烟、生成器三项 `--check` 全绿；重跑 `opsx-verify` 确认 WARNING 收敛；同步 doc/spec 副本

## 问题编号映射表

> 编号规则：`todo.md` 顺序编号严重 1–33、一般 34–98；存量项为 `f_redis-59S`；报告轻微项顺序编号 99–176。主任务列为该编号的主要落点。

| 编号 | 级别 | 问题摘要 | 主任务 |
| --- | --- | --- | --- |
| f_redis-1 | 严重 | 命令参数拼装缺选项组引导关键字 | T1.1 |
| f_redis-2 | 严重 | JSON 系列统一 `asJson`，真实回复抛异常 | T1.2 |
| f_redis-3 | 严重 | 多条命令回复转换与接口返回类型不符 | T1.2 |
| f_redis-4 | 严重 | 毫秒超时按秒编码；`CLIENT UNBLOCK` 多拼参数 | T1.1 |
| f_redis-5 | 严重 | 刷新槽表失败未关闭 `Resp` 连接 | T3.1 |
| f_redis-6 | 严重 | Cluster `close/isClosed` 与 `pools` 无同步、非终态 | T3.1 |
| f_redis-7 | 严重 | 拓扑刷新不更新已有主节点从节点配置 | T3.1 |
| f_redis-8 | 严重 | 多键同节点/分片校验漏检（三层） | T4.1 |
| f_redis-9 | 严重 | `parseF64` 不支持指数/`inf` 且忽略尾随字符 | T1.3 |
| f_redis-10 | 严重 | `LuaValue.isArray/str` 违背错形状契约 | T1.3 |
| f_redis-11 | 严重 | `MasterSlavePool` `active`/`pool` 双原子错配 | T3.2 |
| f_redis-12 | 严重 | `MultiPool`/`MultiMasterSlavePool` 拓扑容器读侧无锁 | T3.2 |
| f_redis-13 | 严重 | `broadcastConcurrentImpl` `done.dec()` 不在 `finally` | T3.2 |
| f_redis-14 | 严重 | 连接级有状态/事务命令经共享池串扰 | T3.3 |
| f_redis-15 | 严重 | `TS.READ BLOCK` 未走独立阻塞池 | T3.3 |
| f_redis-16 | 严重 | 写命令读己之写标记大面积漏标 | T3.3 |
| f_redis-17 | 严重 | 只读命令读己之写判定遗漏键参数 | T3.3 |
| f_redis-18 | 严重 | 写命令读己之写标记与实际写键不一致 | T3.3 |
| f_redis-19 | 严重 | 委派层无锁/重复查 `masters` | T3.2 |
| f_redis-20 | 严重 | 每条带超时命令 spawn 休眠看门狗线程 | T2.2 |
| f_redis-21 | 严重 | 解码器按服务端长度预分配且无帧/行上限 | T2.1 |
| f_redis-22 | 严重 | 嵌套聚合解析递归无深度上限 | T2.1 |
| f_redis-23 | 严重 | RESP3 double 不支持 inf/nan 且指数无限 | T2.1 |
| f_redis-24 | 严重 | RESP2 回落订阅静默丢弃消息与确认 | T2.3 |
| f_redis-25 | 严重 | 非 UTF-8 订阅负载杀死读线程、payload 类型不符 | T2.3 |
| f_redis-26 | 严重 | 订阅队列无界增长 | T2.3 |
| f_redis-27 | 严重 | `Subscription` 写 socket 无锁 | T2.3 |
| f_redis-28 | 严重 | `Resp` 写失败不关 socket、`close` 跳过关闭、pipeline 未处理 | T2.2 |
| f_redis-29 | 严重 | `normalizeReply` ZRANGE WITHSCORES 与 `asStringList` 冲突 | T1.2 |
| f_redis-30 | 严重 | 解码协议错误不回滚 `pos`、不关闭连接 | T2.1 |
| f_redis-31 | 严重 | Sentinel `closed`/监听线程/`dataPool` 关闭竞态 | T4.2 |
| f_redis-32 | 严重 | `sendSentinel` 未传 `timeout` 无限阻塞 | T4.2 |
| f_redis-33 | 严重 | 多主失联分片被剔除导致哈希环缩容迁键 | T4.2 |
| f_redis-34 | 一般 | `MasterSlavePool` 连接预算文档与实现相反 | T5.1 |
| f_redis-35 | 一般 | design §13.6/§13.7 阻塞池与默认值不符 | T5.1 |
| f_redis-36 | 一般 | Sentinel 规格承诺定期全量刷新未实现 | T4.2 |
| f_redis-37 | 一般 | README 未覆盖公开关键 API/能力 | T5.1 |
| f_redis-38 | 一般 | docs/09 门面 API 全面不符、示例不可编译 | T5.1 |
| f_redis-39 | 一般 | 池/主从对象模型与默认值文档漂移 | T5.1 |
| f_redis-40 | 一般 | `retryOnWrite` 与重试契约实现不存在 | T5.1 |
| f_redis-41 | 一般 | 一致性哈希环数据结构/命名/方向与文档不符 | T5.1 |
| f_redis-42 | 一般 | `KeyIterator` 公开 API 与能力未实现 | T5.1 |
| f_redis-43 | 一般 | RESP 层可见性/归一化范围/pipeline 签名不符 | T5.1 |
| f_redis-44 | 一般 | `RedisValue/T/PendingReply` 返回类型契约矛盾 | T5.1 |
| f_redis-45 | 一般 | Sentinel(05)/Cluster(06) 文档类型 API 不符 | T5.1 |
| f_redis-46 | 一般 | 03 清单计数/签名与实现不一致 | T1.4 |
| f_redis-47 | 一般 | 07 待确认清单状态/统计/约束过期矛盾 | T5.1 |
| f_redis-48 | 一般 | docs/02 二进制 `Array<Byte>` 重载未实现 | T1.4 |
| f_redis-49 | 一般 | `UnavailableNodeCommand` 声明/构造契约不符 | T1.4 |
| f_redis-50 | 一般 | 关闭后调用命令异常类型与 §5.7 不符 | T1.4 |
| f_redis-51 | 一般 | 03 清单接口骨架与 `src/command` 大面积不一致 | T5.1 |
| f_redis-52 | 一般 | `scripts/README.md` 与 `gen_commands.py` 不符 | T5.1 |
| f_redis-53 | 一般 | 可重复 block（GEOADD/JSON.MSET/TS.MADD）被压平 | T1.4 |
| f_redis-54 | 一般 | 03 文档选项在 `Command` 无可达入口 | T1.1 |
| f_redis-55 | 一般 | 互斥/成组选项缺少校验 | T1.1 |
| f_redis-56 | 一般 | `ErrorPropagation_test` 虚假覆盖 | T5.4 |
| f_redis-57 | 一般 | `Redis.cluster` 的 `kickUnavailable` 静默忽略 | T5.2 |
| f_redis-58 | 一般 | 49 个新增测试文件缺 Apache 2.0 版权头 | T5.3 |
| f_redis-59S | 一般(存量) | `f_redis.cj` 缺 Apache 2.0 版权头 | T5.3 |
| f_redis-60 | 一般 | `Redis.broadcast` 对 Sentinel/Cluster 直接抛错 | T5.2 |
| f_redis-61 | 一般 | Cluster 全局 `mutex` 内网络 I/O 与关池等待 | T3.1 |
| f_redis-62 | 一般 | MOVED 每次全量刷新、`withRange` 未接线 | T3.1 |
| f_redis-63 | 一般 | 公开参数 `kickUnavailable` 写入后无读取 | T3.1 |
| f_redis-64 | 一般 | 22 接口与 `Command` 剥离可选参数默认值 | T1.4 |
| f_redis-65 | 一般 | `aggregate.cj` 未接入生产且口径矛盾 | T4.1 |
| f_redis-66 | 一般 | `mergeReplies(AllTrue)` 折叠 0/1、空输入返回 1 | T4.1 |
| f_redis-67 | 一般 | 转换器 `?? ""` 静默降级空串 | T1.3 |
| f_redis-68 | 一般 | `HashRing.removeSorted` 未校验目标相等 | T4.1 |
| f_redis-69 | 一般 | `value/convert.cj` 多处解析静默回退/丢尾 | T1.3 |
| f_redis-70 | 一般 | `XREAD/XREADGROUP` 超时 nil 折叠为空列表 | T1.2 |
| f_redis-71 | 一般 | `ClientPool.blockingPool()` 与 `close()` 未同步 | T3.2 |
| f_redis-72 | 一般 | 三个池 `closed` 为普通 `var`、`close()` 无锁 | T3.2 |
| f_redis-73 | 一般 | 持 `mutex` 调 `ClientPool.close()` 阻塞路由 | T3.2 |
| f_redis-74 | 一般 | `MultiPool` 归还路径缺 `finally`/摘除处理 | T3.2 |
| f_redis-75 | 一般 | `MultiMasterSlavePool.broadcast` 在 `try` 外取池 | T3.2 |
| f_redis-76 | 一般 | `MasterSlavePool.switchActive` 不关闭旧从池 | T3.2 |
| f_redis-77 | 一般 | `KeyIterator.seen` 无界增长 | T3.3 |
| f_redis-78 | 一般 | 固定脚本假服务器与巡检 100ms PING 竞态 | T0.2 |
| f_redis-79 | 一般 | TS.* 重复策略 `BLOCK` 错建模为 `?Duration` | T1.1 |
| f_redis-80 | 一般 | `doExecuteOn/BlockingOn` 重复查 `pools`、归还位置错 | T3.3 |
| f_redis-81 | 一般 | `hasCredentials()` 只看 password | T2.1 |
| f_redis-82 | 一般 | `MultiSubscription` 构造泄漏、`psubscribe` 缺关闭 | T2.3 |
| f_redis-83 | 一般 | `isClosed()` 无锁读 `closed` | T2.3 |
| f_redis-84 | 一般 | `Resp` 建连在 `try` 外且未用超时参数 | T2.2 |
| f_redis-85 | 一般 | pipeline 遇错即止不关闭/不排空且文档冲突 | T2.2 |
| f_redis-86 | 一般 | 十进制解析无溢出检查、body 不校验 CRLF | T2.1 |
| f_redis-87 | 一般 | `onPush`/`PushFrame` 生产未接线 | T2.3 |
| f_redis-88 | 一般 | `Reply` 为 `public` 与设计冲突 | T2.2 |
| f_redis-89 | 一般 | 两个负向解码用例恒真 | T5.4 |
| f_redis-90 | 一般 | `RecordingPeer.requests` 跨线程无同步 | T5.4 |
| f_redis-91 | 一般 | `Handshake_test` 缺 user-only 回落路径 | T5.4 |
| f_redis-92 | 一般 | 订阅公开 API 多处零覆盖 | T5.4 |
| f_redis-93 | 一般 | `syncMaster()` 多主每次重建全部池 | T4.2 |
| f_redis-94 | 一般 | `rebuildLocked()` 先关后建、失败丢健康池 | T4.2 |
| f_redis-95 | 一般 | 按含不可达从的 `replicaAddrs` 判断提升 | T4.2 |
| f_redis-96 | 一般 | 单分片 `ClientPool` 未设 `activeAddr` | T4.2 |
| f_redis-97 | 一般 | `eventLoop` 订阅成功即重置退避 | T4.2 |
| f_redis-98 | 一般 | 全量读路径与刷新共用 `poolMutex` 且锁内 I/O | T3.1 |
| f_redis-99 | 轻微 | README 测试数量过期 | T5.1 |
| f_redis-100 | 轻微 | design/tasks 过期或自相矛盾陈述 | T5.1 |
| f_redis-101 | 轻微 | 03/bloom 参数展开冲突与畸形形参名 | T1.4 |
| f_redis-102 | 轻微 | docs/01 RESP2 开关/07 rediss 无实现支撑 | T5.1 |
| f_redis-103 | 轻微 | docs/README 索引数据过期 | T5.1 |
| f_redis-104 | 轻微 | 03/bloom 多值查询返回类型矛盾 | T5.1 |
| f_redis-105 | 轻微 | 跨文件未使用/重复 import | T5.3 |
| f_redis-106 | 轻微 | 死参数 `isWrite` 615 处 | T1.4 |
| f_redis-107 | 轻微 | 同一表达式恒真条件 7 处 | T1.4 |
| f_redis-108 | 轻微 | `*One`/`*Legacy` 与复制体公开 API 重复 | T1.4 |
| f_redis-109 | 轻微 | 6 个源文件版权头为截断短版 | T5.3 |
| f_redis-110 | 轻微 | `notifyKickIgnoredOnce` 先查后写非原子 | T5.2 |
| f_redis-111 | 轻微 | `Redis` 类文档注释被截断 | T5.2 |
| f_redis-112 | 轻微 | 10 个门面工厂复制默认值表 | T5.2 |
| f_redis-113 | 轻微 | 门面 4 处 shards/nodes 转换循环重复 | T5.2 |
| f_redis-114 | 轻微 | `GroupOptions` 注释与实际漂移 | T5.2 |
| f_redis-115 | 轻微 | 门面 3 个 public 重载与 broadcast 失败零覆盖 | T5.4 |
| f_redis-116 | 轻微 | 门面单测断言偏弱/名实不符 | T5.4 |
| f_redis-117 | 轻微 | 测试时序假设脆弱（固定 sleep/read 次数） | T5.4 |
| f_redis-118 | 轻微 | `ErrorPropagation_test` 丢弃 server、accept 永久阻塞 | T5.4 |
| f_redis-119 | 轻微 | 死代码与未用声明（局部变量/import/单位命名） | T5.3 |
| f_redis-120 | 轻微 | `parseNode` 不支持 IPv6、端口无范围处理 | T4.3 |
| f_redis-121 | 轻微 | Cluster 关键失败与并发路径缺测试 | T5.4 |
| f_redis-122 | 轻微 | 占位命令测试仅覆盖 10/614 方法与 8/22 组 | T5.4 |
| f_redis-123 | 轻微 | `asIntFloatPairs`/`HashRing.nodeCount` 等死代码 | T5.3 |
| f_redis-124 | 轻微 | 浮点解析重复漂移、转换器多处同构 | T1.3 |
| f_redis-125 | 轻微 | 转换器注释与实现不符 | T1.3 |
| f_redis-126 | 轻微 | 死代码 protected 转换/`PendingReply.ok/error` | T1.3 |
| f_redis-127 | 轻微 | 扁平键值扫描与按键查找重复 | T1.3 |
| f_redis-128 | 轻微 | `lenientText/Float` 漏 `ReplyBigNumber`/`ReplySimple` | T1.3 |
| f_redis-129 | 轻微 | 解析器测试覆盖不足 | T5.4 |
| f_redis-130 | 轻微 | `raw()` 逃生口粒度不一致（待确认） | T1.3 |
| f_redis-131 | 轻微 | `MultiPool.nodes()` 等死代码与只写 `isActive` | T5.3 |
| f_redis-132 | 轻微 | MultiPool/MMS 拓扑逻辑逐行复制 | T5.3 |
| f_redis-133 | 轻微 | 池构造参数块 4 处复制 | T5.3 |
| f_redis-134 | 轻微 | `ClientPool` 执行/归还方法结构重复 | T5.3 |
| f_redis-135 | 轻微 | 注释/契约与实现漂移 4 处 | T5.1 |
| f_redis-136 | 轻微 | `borrowTimeout=Duration.Max` 被 maxWaiting 截断 | T3.2 |
| f_redis-137 | 轻微 | KeyIterator 去重/byKeys 缺测、计数断言易抖 | T5.4 |
| f_redis-138 | 轻微 | `TestFakeRedis` 运行状态竞态与资源跟踪 | T5.3 |
| f_redis-139 | 轻微 | 仅测试使用的包内/受保护入口可见性建议 | T5.3 |
| f_redis-140 | 轻微 | 测试死代码与未用符号 | T5.3 |
| f_redis-141 | 轻微 | 测试辅助/键搜索/异步采集模板重复 | T5.4 |
| f_redis-142 | 轻微 | 断言偏弱/名实不符/异常断言过宽 | T5.4 |
| f_redis-143 | 轻微 | 白盒访问池内部表、绕过锁修改 | T5.4 |
| f_redis-144 | 轻微 | 测试清理普遍缺 `try/finally` | T5.4 |
| f_redis-145 | 轻微 | 异步采集空串判完成、线程无收尾 | T5.4 |
| f_redis-146 | 轻微 | `MultiPool_test.twoNodes` 配置不自洽 | T5.4 |
| f_redis-147 | 轻微 | 读分流/不可用恢复/拓扑/合并覆盖缺口 | T5.4 |
| f_redis-148 | 轻微 | 借还/异常归还模板多文件重复 | T3.2 |
| f_redis-149 | 轻微 | 生成器公开具名参数命名失真/编号后缀 | T1.4 |
| f_redis-150 | 轻微 | `doExecuteMaster` 与 `execMaster` 逐字相同 | T5.3 |
| f_redis-151 | 轻微 | `MultiPool.keys` 重复实现且 O(N²) 去重 | T4.1 |
| f_redis-152 | 轻微 | `doExecuteBlockingKeyed` 无调用者/未用 import | T5.3 |
| f_redis-153 | 轻微 | 多键同节点校验模板复制与数组拷贝 | T4.1 |
| f_redis-154 | 轻微 | `keys()` 重复 KeyIterator 跨分片遍历/O(N²) | T4.1 |
| f_redis-155 | 轻微 | 未使用私有辅助函数与 import | T5.3 |
| f_redis-156 | 轻微 | #20 `peerName`/`RespProtocol.!=`/CONFIG GET 等死代码 | T5.3 |
| f_redis-157 | 轻微 | #21 两套解码器与两套订阅实现大段复制 | T5.3 |
| f_redis-158 | 轻微 | #22 `hasWithScores` 扫描全部参数误判 | T1.3 |
| f_redis-159 | 轻微 | #23 编码器命令名校验未拒绝所有控制字符 | T2.1 |
| f_redis-160 | 轻微 | #24 订阅超时墙上时钟与毫秒截断 | T1.3 |
| f_redis-161 | 轻微 | #26 `ReplyBigNumber` 无转换出口 | T1.3 |
| f_redis-162 | 轻微 | #27 订阅关闭顺序/PubSubMessage/README 漂移 | T5.1 |
| f_redis-163 | 轻微 | 解码器/归一化/编码器非主路径未覆盖 | T5.4 |
| f_redis-164 | 轻微 | 多处断言只验形状/数量/消息非空 | T5.4 |
| f_redis-165 | 轻微 | `Subscription_test` 重复断言、pmessage channel 未校验 | T5.4 |
| f_redis-166 | 轻微 | `MultiSubscription_test` 冗余恒真断言 | T5.4 |
| f_redis-167 | 轻微 | 假服务端按单次 `read()` 整包匹配 | T5.4 |
| f_redis-168 | 轻微 | 断言失败未关闭假服务端/监听 socket | T5.4 |
| f_redis-169 | 轻微 | `Normalize_test.argv2` 无调用者 | T5.4 |
| f_redis-170 | 轻微 | 测试辅助 `serve` 的 `holdOpen=false` 死分支 | T5.4 |
| f_redis-171 | 轻微 | 多主分支恒假判断与测试辅助只写字段 | T5.3 |
| f_redis-172 | 轻微 | 构造器初始化与发现/探测模板复制 | T5.3 |
| f_redis-173 | 轻微 | `parsePort` 未校验 `UInt16` 范围 | T4.3 |
| f_redis-174 | 轻微 | 连接超时继承/多主降级/多主 syncMaster 缺测 | T5.4 |
| f_redis-175 | 轻微 | `isClosed/close` 恒真类型判断与不可达 return | T5.3 |
| f_redis-176 | 轻微 | `isUnavailable` 与 `markUnavailable` 退化语义不一致 | T4.2 |

## verify 复核问题映射表（V1–V13）

| 编号 | 级别 | 问题摘要 | 主任务 |
| --- | --- | --- | --- |
| V1 | 严重(CRITICAL) | `MultiPoolCommand.tsRead`/`xread`/`xreadgroup` 带 `blockMilliseconds` 未走阻塞池 | T6.1 |
| V2 | 一般 | `cmsMerge` 误标只读源键；`jsonMset` 漏标写入键 | T6.2 |
| V3 | 一般 | Cluster/`MultiPool`/MMS 的 `sort`/`sortStore` 缺 `BY`/`GET` 外部键同槽/同节点校验 | T6.2 |
| V4 | 一般 | Sentinel 刷新/关闭在 `poolMutex` 内做网络 I/O 与关池等待 | T6.3 |
| V5 | 一般 | 转换器残留 `?? ""`/null 跳过/奇数长度静默降级；`MultiSubscription` 缺丢弃计数 | T6.4 |
| V6 | 一般 | RESP2 解码器缺显式 bulk 长度上限 | T6.4 |
| V7 | 一般 | `periodicRefreshInterval` 不可配置 | T6.3 |
| V8 | 一般 | README/README_en/docs/09 `single.set("k","v")` 示例经 `Command` 无法编译 | T6.5 |
| V9 | 一般 | 测试失败清理 `finally` 普遍缺失 | T6.5 |
| V10 | 一般 | Cluster/RESP/Sentinel/Command 关键场景回归缺口 | T6.5 |
| V11 | 轻微 | `single_client.cj` 重复 import | T6.6 |
| V12 | 轻微 | `ClusterClient.kickUnavailable` 死字段 | T6.6 |
| V13 | 轻微 | `docs/08` 中 `PushFrame` 可见性描述与公开 API 不符 | T6.6 |

## verify 第二轮复核问题映射表（W1–W9）

| 编号 | 级别 | 问题摘要 | 主任务 |
| --- | --- | --- | --- |
| W1 | 严重(CRITICAL) | 负向解码用例恒真（`Exception` 吞 `@Fail`） | T7.1 |
| W2 | 严重(CRITICAL) | `ErrorPropagation_test` 虚假覆盖且泄漏假服务端 | T7.2 |
| W3 | 一般 | 关键路径测试缺 `try/finally` 清理（35/49 文件） | T7.3 |
| W4 | 一般 | docs/01/03/04/07/08/README 与实现/统计不一致 | T7.4 |
| W5 | 一般 | `lenientText` null 静默降级违反严格转换契约 | T7.5 |
| W6 | 一般 | `parseRespDouble` 缺尾数位数上限 | T7.6 |
| W7 | 一般 | 池入口推送分发不完整（`ClientPool.droppedPushCount`/委派缺失） | T7.7 |
| W8 | 一般 | 多处规格场景缺针对性测试 | T7.8 |
| W9 | 轻微 | `MergeMode.AllTrue` 命名与 Sum 语义不符 | T7.9 |
