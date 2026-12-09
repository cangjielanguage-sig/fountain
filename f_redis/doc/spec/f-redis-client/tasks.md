# Tasks

> 执行顺序即依赖顺序；每个任务都按 TDD 走（先写失败用例 → 最小实现 → 重构），**跑绿才勾选**。`[P]` 表示可与同阶段其它任务并行。构建与 `cjpm test` 在融合引擎执行（沙箱无 stdx 目录权限）。

## 0. 开发前置

- [x] T0.1 把 `gen_commands.py` 与 `commands.json` 纳入 `f_redis/scripts/`，加 `--check` 模式（离线校验签名快照，不联网）
- [ ] T0.2 补齐 03 清单中 `T` 返回类型（当前剩 361 条，分五批；每批先定类型再改生成器、重生成并更新基线）
  - [x] T0.2a 基础五类（string/hash/list/set/sorted-set）：150 条 → 142 条已定；余 8 条保留 `T`（`HIMPORT`×5 为内部命令无公开回复、`HRANDFIELD`/`LPOS`/`ZRANDMEMBER` 双形态）
  - [x] T0.2b generic / connection：65 条 → 61 条已定；余 4 条保留 `T`（`BLESS`/`OBJECT` 容器、`SORT`/`SORT_RO` 带与不带 `STORE` 双形态）
  - [x] T0.2b2 server：91 条 → 66 条已定；余 25 条保留 `T`（容器、`ACL GETUSER`/`ACL LOG`/`COMMAND DOCS`/`ROLE`/`SLOWLOG GET` 等复合回复、`SYNC` 原始复制流）
  - [x] T0.2c stream / cluster / scripting：87 条 → 58 条已定；余 29 条保留 `T`（流条目嵌套、`CLUSTER SLOTS/SHARDS/NODES` 复合结构、`EVAL` 家族任意返回值）
  - [x] T0.2d search / timeseries / vector-set：69 条 → 50 条已定；余 19 条保留 `T`（`FT.SEARCH`/`FT.AGGREGATE`/`FT.CURSOR`/`FT.INFO` 复合回复、`TS.MRANGE` 多键聚合、`VSIM`/`VEMB` 双形态）
  - [x] T0.2f 其余零散：bitmap/array/geo/pubsub/transactions/hyperloglog + bloom 五族共 81 条 → 已定 78 条；全局待核定 173 → **103**（全部为「多形态/复合回复」，见 T3.4）
  - [ ] T0.2c stream / cluster / scripting
  - [ ] T0.2d search / timeseries / vector-set
  - [ ] T0.2e bloom 剩余
- [x] T0.3 以生成器产出 607 条签名的**基线**（`f_redis/scripts/signatures.baseline.txt`），`--check-snapshot` 校验漂移；后续任何签名变化必须显式更新基线

## 1. 模块骨架

- [ ] T1.1 `cjpm.toml` 校验（依赖 6 个相对路径、`output-type = "dynamic"`、`cjc-version`）与 `src/` 包目录创建
- [ ] T1.2 `exception` 包：`RedisException <: BaseException` 及 8 个子类；用例覆盖"统一基类可捕获全部"
- [ ] T1.3 `resp` 包的 `Reply`/`PushFrame`/`RespProtocol` 定义（`protected` 可见性编译验证：跨模块不可见）
- [ ] T1.4 `cjpm.toml` 的 `compile-option` 与 `f_base` 一致（`--dy-std --experimental --enable-local-mode`）；按 design §12 区分 `@local!` 的内部类型与不加修饰的公开类型，构建零错误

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
- [ ] T2.9 `Resp` 握手阶段超时：建连与握手当前无超时（`commandTimeout=None` 时永久阻塞），需引入 `connectTimeout`（默认 3s）覆盖 `connect` 与握手读
- [ ] T3.4 为 103 条 `T` 定义专用返回结构：流条目（`XRANGE`/`XREAD`/`XCLAIM`/`XAUTOCLAIM`）、搜索结果（`FT.SEARCH`/`FT.AGGREGATE`/`FT.CURSOR`/`FT.INFO`）、地理结果（`GEORADIUS*`/`GEOPOS`/`GEOSEARCH`）、集群描述（`CLUSTER SLOTS`/`SHARDS`/`NODES`/`LINKS`/`REPLICAS`）、多形态（`HRANDFIELD`/`LPOS`/`ZRANDMEMBER`/`SORT`/`VEMB`/`VSIM`/`TS.MRANGE`）、脚本任意值（`EVAL`/`FCALL`）、管理类复合（`ACL LOG`/`COMMAND DOCS`/`ROLE`/`SLOWLOG GET`）、内部命令（`HIMPORT*`/`PFDEBUG`/`SYNC`）；定型后回填本清单与签名基线
- [x] T3.3 转换器：`Reply` → 对外类型（`asString`/`asInt`/`asFloat`/`asBool`/`asStringList`/`asStringMap`/`asStringSet`/`asScoredPairs`）；空值与形状不符的拒绝语义明确（15 用例绿）

## 4. 路由与池（`ring`/`pool`）

- [x] T4.1 `HashRing`：160 虚拟节点/节点、`murmurHash` 128 位、升序数组二分查找 + 回绕（改用有序 `ArrayList`，未依赖 `TreeMap` 的 floor/ceiling）；用例 7 条覆盖稳定性、分布、扩容只接管、缩容、重复删除（绿）
- [x] T4.2 `SinglePool`：builder（creator/checker/destroier、`checkOnBorrowing`/`checkOnReturning`、`checkOnCreation=false`）、借出超时、关闭即拒借；用例 3 条（借还复用、关闭标记、关闭后快速失败）；整套 26 秒
- [x] T4.2a 关闭路径阻塞定位：`Pool.close()` 本身很快（空跑探针：close 109µs、awaitTermination 12µs），**真因是握手/读没有超时**——假服务端停止服务时 `Resp.readReply` 永久阻塞；给 `SinglePool` 传 `commandTimeout` 后消失 → 新增 T2.9
- [ ] T4.3 阻塞池：`initSize = minSize = 0`、正常返回归还、超时/断连销毁、容量背压
- [ ] T4.4 `MultiPool`/`MultiMasterSlavePool`：节点增删与三步下线顺序、无键命令广播（字典序 + 失败清单 + `allowPartial`）
- [ ] T4.5 `KeyIterator`：`byScan`/`byKeys` 两模式、跨节点推进、去重、二进制键
- [ ] T4.6 多键命令：同池校验与跨槽拒绝

## 5. 客户端（`client`）

- [x] T5.1 `SingleClient`：持 `Resp`、命令拼装、类型转换（607 个方法由 `--emit-client` 生成；**384 条完整可调用**、223 条为显式抛错桩：158 条返回类型待 T3.4、65 条块级 token 待 T5.1b；7 条 `Unit` 方法只派发不返回）
- [x] T5.1b（部分）块级 token：单子参数块与全必需多子参数块已支持——token 继承给**第一个子参数**，据此生成 `if (Some(x)) { a.add("EXPANSION"); a.add(elem(x)) }` 之类（65 → 41 条桩）
- [ ] T5.1b2 剩余 41 条多子参数可选块：`HEXPIRE FIELDS …`、`XREAD BLOCK/COUNT`、`FT.AGGREGATE`、`CLUSTER SYNCSLOTS`、`BITFIELD GET/SET/INCRBY`、`MIGRATE` 等需"整块条件发射"（任一子参数给出才发 token 与全部子参数）
- [ ] T5.2 `MasterSlaveClient`：主 1 + 每从 1、`masterAlive` 开关、`lastAvailable` 记忆、读降级与写直接失败
- [ ] T5.3 `MasterSlavePool`：`Pool<MasterSlaveClient>`、`members` 维护、`switchMaster` 广播（含空闲项）
- [ ] T5.4 重试矩阵：`MOVED`/`ASK` 必重试、`TRYAGAIN`/`CLUSTERDOWN` 看开关、超时/断连写命令永不重试

## 6. 订阅（`pubsub`）

- [ ] T6.1 `Subscription`：独立连接、`next(timeout)`、退订/关闭顺序、断线返回无消息
- [ ] T6.2 多节点订阅聚合：每主一条、任一断开整体关闭

## 7. 集群（`cluster`）

- [ ] T7.1 `slotOf`：CRC16-XMODEM（复用 `f_util.Crc16.xmodem`）、哈希标签、与服务端 `CLUSTER KEYSLOT` 对齐用例（`foo` → 12182）
- [ ] T7.2 `SlotTable`：区间二分、覆盖校验、`single(...)` 单主退化、`withRange` 不可变更新
- [ ] T7.3 `ClusterClient`：键→槽→`Command`、单主/多主同构路径
- [ ] T7.4 重定向：`MOVED` 刷新槽表重发（上限）、`ASK` 单次转向不改表、`CLUSTERDOWN` 刷新后重试
- [ ] T7.5 拓扑刷新：四种触发时机、串行化、节点消失时关闭池

## 8. 哨兵（`sentinel`）

- [ ] T8.1 拓扑获取：`get-master-addr-by-name`/`replicas`/`sentinels` 解析与探活
- [ ] T8.2 CREATION 决策：4 种拓扑 → 4 种池；抖动抑制
- [ ] T8.3 状态迁移：主地址变化、主不可用（单主 vs 主从差异）、从节点增减、环摘除开关
- [ ] T8.4 事件监听与自愈：订阅事件、断线重连后全量刷新、串行处理

## 9. 门面

- [ ] T9.1 `MasterSlaves` 值语义与从节点顺序
- [ ] T9.2 `Redis` 工厂：6 个入口 + 参数原样下发（含 `retryOnWrite`、`kickUnavailable`）+ 不缓存；`kickUnavailable` 仅在多主生效，单主忽略并提示
- [ ] T9.3 静态拓扑哨兵（`sentinel(Array<MasterSlaves>)`）不建控制连接；`cluster(Array<MasterSlaves>)` 仍取槽表

## 10. 文档与收尾

- [ ] T10.1 `f_redis/README.md` 与 `README_en.md` 中英成对：能力、六种拓扑示例、连接预算、不支持 TLS
- [ ] T10.2 `f_redis/doc/spec/f-redis-client/` 落盘四件套（proposal / specs / design / tasks）
- [ ] T10.3 集成冒烟：单节点、主从、环、Sentinel、集群、伪集群各一组
- [ ] T10.4 `cjpm test` 全量绿 + `opsx:verify` 无 CRITICAL，再提交 / 建 tag
