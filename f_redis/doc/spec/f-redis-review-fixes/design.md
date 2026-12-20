# Design: f_redis 审查缺陷修复方案

## 1. 目标与边界

本设计覆盖 `reviews/202612191914_f_redis/todo.md` 中全部 98 条严重/一般缺陷（含 1 条存量）以及 `docs/review/2026-12-19/f_redis.md` 中 78 条轻微缺陷，共 176 条。优化可行性方案（19 条）与待验证假设（54 条）不在实施范围。

修复原则：

1. **规格优先**：以 `f_redis/doc/spec/f-redis-client/**`、`f_redis/docs/**` 与 `cluster-routing` / `connection-pooling` 等既有规格为契约源；文档与实现冲突时先判定何方正确，再同步另一方。
2. **先严重、后一般、再轻微**：严重缺陷按协议正确性 → 并发安全 → 路由语义 → 资源边界顺序修复，每批先补失败用例再改实现。
3. **不以性能优化替代正确性修复**：本变更不实施优化方案；但修复无界容器、递归、线程膨胀等缺陷时会引入明确边界。
4. **TDD 与可重复验证**：每个缺陷对应至少一个回归用例；假服务端必须支持按命令/帧应答，避免固定脚本与后台巡检竞态。

## 2. 问题分组与修复策略

### 2.1 协议与命令契约

| 问题编号 | 根因 | 修复方案 |
| --- | --- | --- |
| f_redis-1 | 生成器/包装只追加枚举字面量，缺少选项组引导关键字 | 对照 `docs/03` 语法逐条补 `AGGREGATE`/`ON`/`INDEXALL`/`FORMAT`/`FPHA`/`POLICY`/`BUCKETTIMESTAMP` 等组关键字；生成器树形记录保证 token 与子参数同组发射 |
| f_redis-2 | JSON 全族统一 `asJson`，未区分 integer/array/OK/nil/多路径回复 | 按命令真实回复逐条选择转换器；`JSON.TYPE` 按 bulk 文本返回；多路径 `JSON.ARRPOP` 按数组形态解析 |
| f_redis-3, f_redis-29 | 接口返回类型与真实回复形状不符；`normalizeReply` 与读取器不一致 | 修正 `bloomcommand`/`clustercommand`/`connectioncommand`/`stringcommand`/`streamcommand` 及 `SingleClient` 返回类型；`ZRANGE` 系列 `WITHSCORES` 统一走成对解析转换器；`XPENDING`/`PUBSUB NUMSUB` 使用匹配结构转换器 |
| f_redis-4, f_redis-79 | `elem(Duration)` 一律按秒编码；`CLIENT UNBLOCK` 多拼参数；`TS.* DUPLICATE_POLICY BLOCK` 错建模为 `?Duration` | 新增毫秒编码 helper，仅在协议要求毫秒的字段使用；`CLIENT UNBLOCK` 只发 `TIMEOUT`/`ERROR` 令牌；`TS.*` 的 `BLOCK` 改为枚举 token（与生成器、接口、文档、基线同步） |
| f_redis-9, f_redis-124, f_redis-128, f_redis-160, f_redis-161 | 手写浮点解析缺指数/`inf`/尾随校验；多份实现漂移；`ReplyBigNumber`/`ReplySimple` 边界遗漏 | 抽统一数值解析 helper（支持指数、`inf`/`-inf`/`nan`、尾随校验），`convert` 与 RESP3 解码器共用；补齐 `lenientText`/`lenientFloat`/`ReplyBigNumber` 转换出口；订阅超时改单调时钟与纳秒比较 |
| f_redis-10 | `LuaValue.isArray()/str()` 对错形状直接抛异常，map 判定自相矛盾 | 按 `lua.cj` 契约：错形状返回 `false`/`None`，`isArray` 仅认数组/集合/映射；避免重复展平 map |
| f_redis-54 | 互斥/成组选项缺少校验 | 对 `ZINTER*`、`FT.CREATE`、`SET NX/XX`、`BLMOVE`、`BITOP`、`ACL LOG` 等互斥组在参数组装阶段做计数/组合校验并抛 `RedisErrorException` |
| f_redis-64, f_redis-101, f_redis-106, f_redis-107, f_redis-108, f_redis-149 | 生成器剥离默认值、bloom token+value 拆分、畸形/编号参数名、死 `isWrite`、恒真条件、API 复制体 | 口径固定：仓颉接口不声明参数默认值，默认值由实现类（`SingleClient` 与池委派）提供，`docs/02` 说明经 `Command` 调用须显式传命名参数，同步修正 README/docs/09 示例；token+value 合并为单命名参数并修拼写；修复重复条件与 `isWrite`；确认公开别名策略后收口 `*One`/`*Legacy` 或委托主方法 |
| f_redis-67, f_redis-69, f_redis-125, f_redis-126, f_redis-127, f_redis-129, f_redis-156, f_redis-157, f_redis-158, f_redis-159, f_redis-162, f_redis-163, f_redis-30 | 转换器静默回退空串/丢尾；注释不符；重复实现；解码边界/归一化/编码器问题 | `convert`/`value.convert` 去除 `?? ""` 与奇数长度静默丢弃，统一抛 `RedisErrorException`（仅保留经文档确认的 `asStringOrEmpty` 例外）；抽小 helper 去重；`Reply` 保持模块内 `protected`，`rawExecute`/`rawExecuteBytes` 返回 `PendingReply`，`PushFrame` 公开并同步 `docs/08`；编码器拒绝所有控制字符；`hasWithScores` 只扫描选项区；解码器错误回滚 `pos` 并关闭连接 |

> 口径补充（T1.2）：`LCS` 默认/`LEN`/`IDX` 的异构回复统一经 `PendingReply` 承载；`XREAD`/`XREADGROUP` 无新条目或 `BLOCK` 超时返回 `None`（`?ArrayList<StreamRead>`），不折叠为空列表；`f_redis-26` 仅归属 §2.2 订阅队列条目。

### 2.2 RESP 健壮性、连接生命周期与订阅

| 问题编号 | 修复方案 |
| --- | --- |
| f_redis-20 | 移除每命令 `spawn` 睡满超时的看门狗线程，改用有界超时机制（socket 读超时/共享定时器或 epoll 超时），确保命令返回后不残留线程，且避免返回成功与关连接的竞态 |
| f_redis-21, f_redis-22, f_redis-23, f_redis-86 | 解码器增加最大帧/行/容器预分配上限、最大嵌套深度、指数上限与非指数数字解析；十进制解析加溢出检查；bulk/body 校验结尾 CRLF；超限抛 `RedisErrorException` |
| f_redis-24, f_redis-25, f_redis-26, f_redis-27, f_redis-28, f_redis-30, f_redis-85 | `Resp` 写失败统一关闭 socket，`close()` 始终幂等释放；pipeline 写异常包装并能正确处置连接，遇错语义与文档统一；`Subscription` 写操作统一加锁、RESP2 数组帧按订阅消息解析、非 UTF-8 payload 不杀死读线程并按二进制安全契约处理、队列加上限/丢弃策略；`MultiSubscription` 构造失败回滚并统一 `psubscribe` 关闭处理、队列有界并暴露丢弃计数 |
| f_redis-31, f_redis-32, f_redis-33 | `SentinelClient` 用 `AtomicBool`/锁统一 `closed` 与 `close()` 终态，关闭时停止监听线程并回收 `dataPool`；控制命令透传 `timeout`；多主失联但 `kickUnavailable=false` 时保留环位置与不可用状态，仅 `true` 时摘环；`refreshShard`/`shard` 降级重探测/`close` 的网络 I/O 与旧池关闭移出 `poolMutex`（构造新池→原子替换→锁外关闭旧池），新增构造参数 `periodicRefreshInterval!: Duration = 30s` 并透传门面/静态工厂 |
| f_redis-87, f_redis-88 | 推送分发公开 `onPush(handler: (PushFrame) -> Unit)` 与 `droppedPushCount(): Int64`（无回调时丢弃并计数），覆盖 `CLIENT TRACKING` 场景，并扩展至 `ClientPool` 等池委派入口；`Reply` 保持模块内 `protected`，`rawExecute`/`rawExecuteBytes` 返回 `PendingReply`，`PushFrame` 作为公开回调载荷类型可见，同步 `docs/08` 与 `docs/01`/`docs/07` |
| f_redis-135, f_redis-136, f_redis-137, f_redis-138, f_redis-139, f_redis-156, f_redis-157, f_redis-158, f_redis-159, f_redis-160 | 修正注释/契约漂移与 `ClientPool` 默认等待截断说明；补 `KeyIterator` 去重/`byKeys` 测试；`TestFakeRedis` 使用原子状态、捕获 accept 异常并跟踪连接；收窄仅测试入口或补文档 |

### 2.3 并发安全、池与生命周期

| 问题编号 | 修复方案 |
| --- | --- |
| f_redis-5, f_redis-6, f_redis-61, f_redis-62, f_redis-63, f_redis-98 | `ClusterClient`：`refreshSlotsFrom` 在 `try/finally` 关闭每次创建的 `Resp`；`closed` 改原子并纳入 `mutex` 终态判断，`close()` 提交终态后快照关闭 pool；`poolForNode`/刷新检查关闭态；刷新在网络 I/O 期间不持有全局路由锁（可先构造新表/池再原子替换），`MOVED` 使用 `SlotTable.withRange` 更新单槽并重试；`kickUnavailable` 明确实现或按门面契约提示/接入 |
| f_redis-7 | Cluster 刷新比较主节点从节点集合变化：复用池条件包含从节点集合一致，否则关闭旧池并重建 `MasterSlavePool` |
| f_redis-11, f_redis-71, f_redis-72, f_redis-73, f_redis-76 | `MasterSlavePool` 把 `active` 与 `pool` 合并为单次原子快照（或在锁内读取不可变快照），借还使用同一快照；`switchActive` 清理目标节点原从池；三个池的 `closed` 改原子/锁保护，`close()` 检查并置位原子化；`ClientPool.blockingPool()` 与 `close()` 共用同步；避免持锁调用 `ClientPool.close()`/`awaitTermination` |
| f_redis-12, f_redis-19, f_redis-74, f_redis-75 | `MultiPool`/`MultiMasterSlavePool` 拓扑容器改为不可变快照或读路径加锁，闭包/广播/排序/`partitionByNode` 均基于快照；委派层一次获取池引用，归还路径处理节点被摘除并在 `finally` 归还/关闭；`broadcast` 取池放入 `try`，单分片失败不影响其他分片；`executeMultiKey` 归还循环逐客户端 `finally` |
| f_redis-13 | `broadcastConcurrentImpl` 在 `finally` 中 `done.dec()`，并保证客户端归还/关闭 |
| f_redis-14 | 共享池委派层对连接级有状态/事务命令（`multi`/`exec`/`discard`/`watch`/`unwatch`/`select`/`auth`/`hello`/`client tracking`/`readonly`/`monitor`/`psync`/`sync`/`quit`/`reset` 等）按 `ClusterClient` 口径显式拒绝，避免跨借用串扰 |
| f_redis-15 | `TS.READ` 带 `BLOCK` 以及 `XREAD`/`XREADGROUP` 带 `BLOCK` 走独立阻塞池（`ClientPoolCommand` / `MasterSlavePoolCommand` / `MultiPoolCommand` / `MultiMasterSlavePoolCommand`） |
| f_redis-16, f_redis-17, f_redis-18 | 读己之写：为阻塞写、多键/目的键、批量写、手工变体补齐 `markWriteKey(s)`；`*STORE`/`bitop`/`sortStore` 等只标真正写入的目标键；Ro 脚本/LCS/XREAD 传全部键判定；移除只读命令过标 |
| f_redis-77 | `KeyIterator.seen` 增加容量上限/可配置去重窗口并在文档说明内存代价 |
| f_redis-78, f_redis-110, f_redis-111, f_redis-112, f_redis-113, f_redis-114, f_redis-119, f_redis-120, f_redis-123, f_redis-131, f_redis-132, f_redis-133, f_redis-134, f_redis-135, f_redis-136, f_redis-138, f_redis-140 | 修复假服务端脚本竞态（改用 `TestFakeRedis` 按命令应答）；门面 `notifyKickIgnoredOnce` 用 CAS；注释/文档截断；抽公共参数转换与默认值表；`GroupOptions` 注释对齐；清理死代码/重复逻辑与未用 import；`parseNode`/`parsePort` 支持 `[IPv6]:port` 并校验端口范围 |

### 2.4 路由、多键校验与超时

| 问题编号 | 修复方案 |
| --- | --- |
| f_redis-8, f_redis-53, f_redis-153, f_redis-154, f_redis-151 | 在 Cluster / `MultiPool` / `MultiMasterSlavePool` 三层为 `PFMERGE`、`CMS.MERGE`、`SORT ... STORE`（含 `BY`/`GET` 外部键模式）补齐所有相关键的同节点/同分片/同槽校验；抽公共校验 helper 减少模板复制；`keys()` 复用 `KeyIterator` 并改 `HashSet` 去重 |
| f_redis-46, f_redis-47, f_redis-48, f_redis-49, f_redis-50, f_redis-51, f_redis-52, f_redis-54, f_redis-55, f_redis-56, f_redis-57, f_redis-58, f_redis-59S, f_redis-60, f_redis-65, f_redis-66, f_redis-68, f_redis-70, f_redis-72, f_redis-80 | 按文档/规格统一 API 与行为：修正 `UnavailableNodeCommand` 构造/消息、关闭态异常类型、可重复 block 参数、文档默认值与清单；`aggregate.cj` 接入生产或按设计删除未用链路，修正 `AllTrue` 语义与空输入；`HashRing.removeSorted` 校验相等；`XREAD` 空结果保留 `None` 语义；转换器/委派层重复查表修正；`docs/02` 二进制重载承诺与实现对齐 |
| f_redis-81, f_redis-82, f_redis-83, f_redis-84, f_redis-89, f_redis-90, f_redis-91, f_redis-92, f_redis-93, f_redis-94, f_redis-95, f_redis-96, f_redis-97 | 握手 `hasCredentials()` 与构造统一按 user/password；`MultiSubscription` 构造回滚与 `psubscribe` 关闭；`isClosed` 原子；`Resp` 建连使用超时并统一 `ConnectionException`；修复恒真负向用例/`RecordingPeer` 同步/补 user-only 与订阅覆盖；`syncMaster` 多主拓扑未变不重建；`rebuildLocked` 先建后换并加失败节流；提升节点按可达从判断；单分片 `ClientPool` 同步 `activeAddr`；`eventLoop` 仅在稳定后重置退避 |

### 2.5 文档、生成器、测试与合规

| 问题编号 | 修复方案 |
| --- | --- |
| f_redis-34 ~ f_redis-52, f_redis-58, f_redis-59S, f_redis-60, f_redis-99, f_redis-100, f_redis-102, f_redis-103, f_redis-104, f_redis-105, f_redis-109, f_redis-115, f_redis-116, f_redis-117, f_redis-118, f_redis-121, f_redis-122, f_redis-130, f_redis-137, f_redis-139, f_redis-141, f_redis-142, f_redis-143, f_redis-144, f_redis-145, f_redis-146, f_redis-147, f_redis-148, f_redis-150, f_redis-152, f_redis-155, f_redis-164, f_redis-165, f_redis-166, f_redis-167, f_redis-168, f_redis-169, f_redis-170, f_redis-171, f_redis-172, f_redis-173, f_redis-174, f_redis-175, f_redis-176 | 同步全部文档/规格与实现或明确例外；修复生成器双路径与 `--check`/`--check-cj` 校验范围；统一 49 个测试文件 + 存量 `f_redis.cj` 的完整 Apache 2.0 头；补版权头短版文件；修弱断言、死分支/死字段、测试清理 `try/finally`、假服务端 TCP 粘包/拆包与资源跟踪；补齐严重缺陷对应的回归用例 |

### 2.6 verify 复核发现（第二轮）

首轮 apply 后 `opsx-verify` 复核为 1 CRITICAL / 10 WARNING / 2 SUGGESTION，纳入本轮规划并补充为 T6.x：

| 复核项 | 级别 | 根因 | 修复方案 | 任务 |
| --- | --- | --- | --- | --- |
| V1 | 严重(CRITICAL) | `MultiPoolCommand.tsRead`/`xread`/`xreadgroup` 带 `blockMilliseconds` 仍走普通执行路径 | 按阻塞条件分流到独立阻塞池并保留同节点校验；补单测验证普通池不被阻塞占用 | T6.1 |
| V2 | 一般 | `MasterSlavePoolCommand`/`MultiMasterSlavePoolCommand` 的 `cmsMerge` 把只读源键标为写键；`MasterSlavePoolCommand.jsonMset` 漏标全部写入键 | `cmsMerge` 只标目标键 `key`；`jsonMset` 标记每个 triplet 首项键（不支持该命令的多主/集群保持拒绝）；补读己之写用例 | T6.2 |
| V3 | 一般 | Cluster/MultiPool/MMS 的 `sort`/`sortStore` 未对 `BY`/`GET` 外部键做同槽/同节点校验 | 生成器为 `sort`/`sortStore` 提取外部键并合并进同槽/同节点校验 | T6.2 |
| V4 | 一般 | Sentinel `refreshShard`/`rebuildLocked`/`close` 在 `poolMutex` 内做网络探活与旧池关闭 | 构造新池→原子替换→锁外关闭旧池；网络探活移出临界区 | T6.3 |
| V5 | 一般 | 转换器仍有 `?? ""`、null 跳过与奇数长度静默降级；`MultiSubscription` 无丢弃计数 | 清理剩余静默降级路径（保留文档化的 `asStringOrEmpty` 例外）；`MultiSubscription` 暴露 `droppedCount()` 并补有界队列用例 | T6.4 |
| V6 | 一般 | RESP2 解码器 `parseBulk` 缺显式 bulk 长度上限 | 增加 bulk 长度常量并在等待数据前拒绝超限声明；补超限用例 | T6.4 |
| V7 | 一般 | `periodicRefreshInterval` 为只读字段不可配置 | 改构造参数（默认 30s）并透传门面/静态工厂 | T6.3 |
| V8 | 一般 | README/README_en/docs/09 的 `single.set("k","v")` 经 `Command` 接口不可编译 | 示例显式传命名参数或改用具体客户端变量，并同步 `docs/02` 口径 | T6.5 |
| V9 | 一般 | 测试关键路径缺 `try/finally` 清理（49 个测试文件仅 4 个含 finally） | 统一清理模板并覆盖失败路径；补 Cluster/RESP/Sentinel/Command 回归缺口 | T6.5 |
| V10 | 一般 | Cluster/RESP/Sentinel/Command 关键场景回归覆盖不足 | 补从节点变更、槽刷新失败、RESP2 边界、Sentinel 刷新/关闭并发与命令委派用例 | T6.5 |
| V11 | 轻微 | `single_client.cj` 重复 import | 清理重复 import | T6.6 |
| V12 | 轻微 | `ClusterClient.kickUnavailable` 写入后无读取（死字段） | 按门面契约生效或移除字段并统一提示口径 | T6.6 |
| V13 | 轻微 | `docs/08` 仍称 `PushFrame` 为 `protected`/无公开 API，与 `onPush` 公开不符 | 同步 `docs/08`、`docs/01`/`docs/07` 类型可见性说明 | T6.6 |

### 2.7 verify 二次复核发现（W1–W9）

第二轮 apply 后复核：2 CRITICAL / 6 WARNING / 1 SUGGESTION，已作为 T7.1–T7.9 实施；第三次复核又指出的场景测试与文档追溯项进入第 8 节 T8.x：

| 编号 | 级别 | 问题摘要 | 修复方案 | 任务 |
| --- | --- | --- | --- | --- |
| W1 | 严重(CRITICAL) | 负向解码用例恒真（`Exception` 吞 `@Fail`） | 只捕获并断言 `RedisErrorException`，`@Fail` 移出 `try` | T7.1 |
| W2 | 严重(CRITICAL) | `ErrorPropagation_test` 虚假覆盖且泄漏假服务端 | 成功握手+命令错误帧分离，保留并关闭 `server`，断言命令路径 | T7.2 |
| W3 | 一般 | 关键路径测试缺 `try/finally` 清理 | 关键测试统一 `try/finally` 关闭资源 | T7.3 |
| W4 | 一般 | docs/README/统计与实现不一致 | 同步 docs/01、03、04、07、08、README 与计数 | T7.4 |
| W5 | 一般 | `lenientText` null 静默降级 | 严格路径改抛 `RedisErrorException`，补回归 | T7.5 |
| W6 | 一般 | `parseRespDouble` 缺尾数位数上限 | 增加位数上限常量并立即拒绝 | T7.6 |
| W7 | 一般 | 池入口推送分发不完整 | `ClientPool` 补 `droppedPushCount()` 与统一推送状态 | T7.7 |
| W8 | 一般 | 多处规格场景缺针对性测试 | 补 IPv6/端口、Handshake、Sentinel、Cluster、订阅、主从并发、Resp 关闭等用例 | T7.8 |
| W9 | 轻微 | `MergeMode.AllTrue` 命名与 Sum 语义不符 | 更名 `HitCount` 并同步注释与测试 | T7.9 |
| W10–W16 | 一般/轻微 | 第三次复核：6 类场景用例不足、集成冒烟无 `finally`、tasks 标题与 design 追溯缺漏 | 补场景回归与集成清理；校正任务标题并补本表 | T8.1–T8.7 |

## 3. 兼容性与公开 API 影响

- **返回值/签名修正**：`clientId`、`clusterKeyslot`、`clustermigration` 等返回真实类型；`lcs` 以 `PendingReply` 承载默认/`LEN`/`IDX` 异构回复，`xpending`、JSON 系列、`TS.*`、`ZRANGE* WITHSCORES` 等修正为与真实回复匹配的返回类型或重载；`*BLOCK` 重复策略改为可表达 `BLOCK` 令牌的签名；仓颉接口不声明默认值，默认值由实现类提供，经 `Command` 调用需显式传命名参数并由 `docs/02` 说明。
- **行为收紧**：共享池不再接受连接级有状态/事务命令；跨槽/跨分片多键命令统一抛 `CrossSlotException`/同节点异常；`XREAD` 无结果语义改为 `None`；`close` 后调用命令统一按规格异常类型。
- **文档与基线**：`scripts/signatures.baseline.txt`、`docs/03` 清单、模块规格与 README 必须随签名变更显式更新，确保 `--check` 与 `--check-cj` 同时通过。
- **无跨模块依赖变更**：不修改 `f_redis/cjpm.toml` 依赖结构。

## 4. 测试策略

1. **单元测试为主**：每个修复点先补失败用例（协议边界、转换器、命令拼装、参数校验、错误形状）。
2. **假服务端**：统一使用支持命令级应答的假服务端，覆盖 RESP2/RESP3、握手回落、订阅消息、MOVED/ASK、哨兵事件；禁止固定脚本依赖 `read` 次数。
3. **并发测试**：针对池关闭、拓扑刷新、广播、订阅写锁、Sentinel 监听等补并发用例；使用 `SyncCounter`/栅栏与可观测计数，避免脆弱时序阈值。
4. **资源断言**：连接关闭、fd 泄漏、线程数、重复 `close()` 等通过连接 EOF/计数或可注入 wrapper 验证。
5. **文档校验**：将生成器 `--check`/`--check-cj` 纳入验收，新增文档一致性检查（命令数、清单骨架、README 公开 API 覆盖）。

## 5. 风险与缓解

| 风险 | 影响 | 缓解 |
| --- | --- | --- |
| 公开 API 签名/返回类型调整破坏外部调用 | 调用方需适配 | 与现有设计规格对齐；在 tasks 中标注破坏性项；更新 README/docs 与签名基线；必要时保留兼容重载/弃用路径 |
| 共享池拒绝事务/有状态命令改变既有行为 | 依赖旧行为的调用失败 | 与 `ClusterClient` 口径统一，补充明确异常消息与迁移说明；在文档中列出允许路径 |
| Cluster/Sentinel 锁粒度与快照重构引入新并发 bug | 路由错误或死锁 | 先补并发回归用例；坚持构造新快照→原子替换→关闭旧池的顺序；不在持锁期间做网络 I/O/关池等待 |
| 编解码边界收紧误拒合法深/大回复 | 大数组/深层回复失败 | 上限设为可配置常量并给足正常业务余量；单测覆盖合法大帧与恶意帧两侧 |
| 生成器改动导致大面积签名漂移 | 清单与实现不同步 | 修改生成器后统一重新生成 22 个接口、SingleClient、池委派与 03 清单，运行 `--check`/`--check-cj` 并更新基线 |
| 测试假服务端改造工作量大 | 进度风险 | 先抽象公共假服务端能力，再批量迁移 3 个固定脚本文件与脆弱断言 |
| 优化方案混入修复 | 范围膨胀、缺少基线 | 明确不实施 19 条优化方案与 54 条假设；仅修复无界/泄漏/正确性缺陷 |

## 6. 验收标准

- `todo.md` 中 98 条严重/一般缺陷（含存量 `f_redis-59S`）全部有代码/文档/测试修复并有对应回归用例。
- 报告 78 条轻微缺陷全部处理（修复或按设计决策说明并同步文档）。
- `cjpm test` 全绿；生成器 `--check`/`--check-cj`/`--check-snapshot` 通过（签名变化已更新基线）。
- 文档与实现一致：README、docs/01~09、03 清单、doc/spec、scripts/README。
- 版权头合规：所有新增测试文件、存量 `f_redis.cj` 与 6 个截断文件均为完整 Apache 2.0 头。
- verify 复核项（`2.6` 中 V1–V13）全部有修复与回归用例；重跑 `opsx-verify` 时 CRITICAL 清零、WARNING 收敛。
