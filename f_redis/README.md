# f_redis

仓颉实现的 Redis 客户端：RESP3 协议、统一的 `Command` 命令接口（599 条）、六种部署拓扑与订阅。

## 能力

| 能力 | 说明 |
|---|---|
| 命令覆盖 | `Command` 接口 599 条命令（`SingleClient` 与各类池均实现）；`DBSIZE`/`FLUSHALL` 不在接口内，全局操作走 `broadcast(rawExecute)`（支持多主池/多主多从池/SentinelClient/ClusterClient）；未定型/分派器命令照发原始命令并包 `PendingReply`（`ClientPool.rawExecute`/`rawExecuteBytes` 为通用逃生口） |
| 协议 | RESP3（握手 `HELLO 3` + `PING` 校验）；兼容 RESP2 帧解析 |
| 连接池 | 借出判活（`isAlive()`：`PING == "PONG"`）、命令抛错后**判活决定复用或关闭**、阻塞连接按需懒创建 |
| 拓扑 | 单节点 / 主从 / 多主（一致性哈希）/ 多主多从 / Sentinel / Cluster |
| 订阅 | `Subscription`（独立连接，有界队列）、`MultiSubscription`（每节点一条，任一断开整体关闭）；`PubSubMessage.payload` 为二进制安全 `Array<Byte>` |
| 键遍历 | `KeyIterator`：`MultiPool`/`MultiMasterSlavePool` 的 `keyIteratorByKeys`（一次性）与 `keyIteratorByScan`（游标分批），支持跨节点去重、`dedup` 与 `bytesNext` 二进制键 |
| 全局广播 | `Redis.broadcast(client, command, args, allowPartial!)`：支持 `MultiPool`、`MultiMasterSlavePool`、`SentinelClient`（含静态哨兵解包）、`ClusterClient`；返回逐节点成功/失败清单 `BroadcastResult` |
| 静态哨兵与自愈 | `Redis.sentinel(shards: Array<MasterSlaves>)` 返回 `StaticSentinelClient`（不建控制连接）；动态 `SentinelClient` 支持 `startEventListener()`/`stopEventListener()` 订阅拓扑事件并定期全量刷新，`markUnavailable(peer, unavailable!)`/`isUnavailable(peer)` 手动开关节点可用性 |
| 推送分发 | `SingleClient` 与 `ClientPool` 公开 `onPush((PushFrame) -> Unit)` 与 `droppedPushCount(): Int64`（覆盖 RESP3 `CLIENT TRACKING` 推送；池共享计数取主池与懒建阻塞池之和） |
| 门面 | `Redis` 静态工厂（`fountain::f_redis.facade`）+ `MasterSlaves` 值对象，统一返回 `Command`；订阅走 `Redis.subscription(cfg)` / `Redis.multiSubscription(nodes)` 独立连接句柄 |

### 命令层语义约定

- **有键命令**：按哈希（或集群槽）定位节点/分片后执行；
- **无键命令**：多节点池/集群客户端**显式不支持**（抛 `RedisErrorException("<CMD> is not supported on a multi-node pool")`）——单返回值无法表达"每节点结果"，返回任意一个节点的值会误导调用方；全局操作请用 `broadcast`（返回 `BroadcastResult`，含每节点成功/失败清单）；
- **`PING`**：只在单节点池（`ClientPool`/`MasterSlavePool`）实现；多节点池的判活由内部各单节点池承担；
- **超时**：门面工厂 `commandTimeout` 默认 `Some(30s)`；不设超时（`None`）时半包/丢帧会永久阻塞。

## 六种拓扑示例

```cangjie
import fountain::f_redis.facade.{Redis, MasterSlaves}
import fountain::f_redis.config.EndpointConfig

let cfg = EndpointConfig("127.0.0.1", 6379)

// 1. 单节点
let single = Redis.single(cfg)

// 2. 主从（一主多从；一主无从等价于单节点）
let ms = Redis.masterSlave(cfg, replicas: [EndpointConfig("127.0.0.1", 6380)])

// 3. 多主（无主从）
let multi = Redis.multi([EndpointConfig("127.0.0.1", 7000), EndpointConfig("127.0.0.1", 7001)])

// 4. 多主多从
let mms = Redis.multiMasterSlave([
    MasterSlaves(EndpointConfig("127.0.0.1", 7000), replicas: [EndpointConfig("127.0.0.1", 7001)])
])

// 5. Sentinel（自动发现主从）
let sentinel = Redis.sentinel(EndpointConfig("127.0.0.1", 26379), "mymaster")
sentinel.syncMaster()   // 主变更时通知主从池 switchActive

// 6. Cluster（种子节点，槽表取 CLUSTER SLOTS）
let cluster = Redis.cluster([EndpointConfig("127.0.0.1", 7000), EndpointConfig("127.0.0.1", 7001)])

// 统一按 Command 使用；用完 close
single.set("k", "v", nx: false, xx: false, ifeqValue: None, ifneValue: None, ifdeqDigest: None, ifdneDigest: None, get: false, exSeconds: None, pxMilliseconds: None, exatUnixTimeSeconds: None, pxatUnixTimeMilliseconds: None, keepttl: false)
let v: ?String = single.get("k")
single.close()
```

> `Redis.*` 工厂返回 `Command` 接口；默认值参数（如 `set` 的可选参数）需经具体池类型调用，或按接口签名显式给出。

### 订阅

```cangjie
import fountain::f_redis.resp.{Subscription, MultiSubscription}

let sub = Subscription(cfg)
sub.subscribe(["news"])                       // 确认帧以 kind="subscribe" 进入队列
let m = sub.next(timeout: Some(2 * Duration.second))
sub.close()

let multi = MultiSubscription([cfgA, cfgB])   // 每节点一条；任一断开 → 全部关闭
```

## 连接预算

| 对象 | 连接 |
|---|---|
| `ClientPool.regular(initSize, minSize, maxSize)` | 预热 `initSize`，上限 `maxSize`（默认 5/5/64） |
| 阻塞连接 | 首次调用阻塞借用时懒创建独立阻塞池（不预热、上限 4、借不到 100ms 快速失败；归还前探活） |
| `MasterSlavePool` | active 主节点 `ClientPool`（默认 `initSize=5`）+ 每个从节点首次读分流时懒建 `ClientPool`；连接上界 `maxSize × (1 + 被访问从节点数)`；`switchActive` 时替换 active 主池并关闭旧池 |
| `ClusterClient` | 每个槽归属分片按其主节点建池（一主无从 `ClientPool`，一主多从 `MasterSlavePool`）；刷新槽表为整表替换 |
| `SentinelClient` | 1 条控制连接 + 1 个数据池（懒建） |
| `Subscription` / `MultiSubscription` | 每订阅独立 1 条连接，不占命令池 |
| 门面工厂 | **不缓存实例**：每次调用新建，调用方负责 `close()` |

## 不支持

- **TLS**：未实现 `net.tls` 连接（`EndpointConfig` 仅 TCP）。
- **多键跨槽**：集群客户端多键命令要求同槽（否则 `CrossSlotException`）；`MultiPool` 要求同节点。
- **无键命令多节点执行**：见上。

## 测试

```bash
cjpm test                                  # 316 条测试：298 假服务端单测 + 18 真实集成（集成在 F_REDIS_SMOKE≠1 时直接返回）
bash scripts/smoke_real_redis.sh           # 真实 redis-server 8.12.2 全量：起实例 → F_REDIS_SMOKE=1 cjpm test → 清理
```

真实集成需要本机有 `redis-server`/`redis-cli`/`redis-sentinel`。脚本起：单机 6390/6395、主从 6391/6392、Sentinel 26390、三主无从集群 7000-7002、三主三从集群 7100-7105。真实覆盖：单机读写、主从复制与 `switchActive`、多主哈希、Sentinel 发现与 `syncMaster`、集群槽路由、三主三从拓扑、**真实 `MOVED` 重路由**（手工 `SETSLOT IMPORTING/MIGRATING` + `MIGRATE` + `SETSLOT NODE` 迁移槽后由缓存旧主的客户端触发）、`XREAD`/`XREADGROUP`/`XINFO STREAM`/`XCLAIM`/`XAUTOCLAIM`、`GEOPOS`/GEO 变体、`ACL GETUSER`/`ACL LOG`/`LATENCY LATEST`、`MEMORY STATS`、`VEMB`/`VLINKS`/`VSIM`、`ZRANDMEMBER`/`HRANDFIELD`/`LPOS`、真实 pub/sub 与多节点订阅。
