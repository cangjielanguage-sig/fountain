# 门面 API 设计（`fountain::f_redis.facade.Redis`）

## 1. 定位

`Redis` 是无状态的静态工厂集合（`public class Redis`，无实例构造器），所有入口以 `EndpointConfig` 描述节点连接参数（host/port/user/password/db/clientName/connectTimeout），并返回统一的 `Command`（哨兵入口返回具体客户端类型，便于调用 `syncMaster`/`markUnavailable`）。

- 不缓存实例：每次调用新建客户端，调用方负责 `close()`。
- 不持有连接：工厂本身无 `close()`。
- `kickUnavailable` 仅在多主拓扑（`MultiPool`/`MultiMasterSlavePool`、动态多主 Sentinel）生效；单主/静态单分片/集群入口会忽略它并全局提示一次。

## 2. 工厂方法（实际签名）

```cangjie
public class Redis {
    public static func single(config: EndpointConfig, initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                              borrowTimeout!: Duration = Duration.Max, commandTimeout!: ?Duration = Some(30 * Duration.second),
                              checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true, checkOnReturning!: Bool = false,
                              kickUnavailable!: Bool = false, blocking!: ?BlockingPoolOptions = None): Command

    public static func masterSlave(master: EndpointConfig, replicas!: Array<EndpointConfig> = [],
                                   initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                                   borrowTimeout!: Duration = Duration.Max, commandTimeout!: ?Duration = Some(30 * Duration.second),
                                   checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true, checkOnReturning!: Bool = false,
                                   kickUnavailable!: Bool = false, blocking!: ?BlockingPoolOptions = None): Command

    public static func multi(nodes: Array<EndpointConfig>, initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                             borrowTimeout!: Duration = Duration.Max, commandTimeout!: ?Duration = Some(30 * Duration.second),
                             checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true, checkOnReturning!: Bool = false,
                             kickUnavailable!: Bool = false, blocking!: ?BlockingPoolOptions = None): Command

    public static func multiMasterSlave(shards: Array<MasterSlaves>, initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                                        borrowTimeout!: Duration = Duration.Max, commandTimeout!: ?Duration = Some(30 * Duration.second),
                                        checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true, checkOnReturning!: Bool = false,
                                        kickUnavailable!: Bool = false, blocking!: ?BlockingPoolOptions = None): Command

    public static func sentinel(config: EndpointConfig, masterName: String,
                                ...,
                                periodicRefreshInterval!: Duration = 30 * Duration.second,
                                debounceWindow!: Duration = 1 * Duration.second,
                                ...,
                                blocking!: ?BlockingPoolOptions = None): SentinelClient
    public static func sentinel(sentinels: Array<EndpointConfig>, masterName: String, ...): SentinelClient
    public static func sentinel(sentinels: Array<EndpointConfig>, masterNames: Array<String>, ...): SentinelClient
    public static func sentinel(shards: Array<MasterSlaves>, ..., blocking!: ?BlockingPoolOptions = None): StaticSentinelClient

    public static func cluster(seeds: Array<EndpointConfig>, ...,
                               periodicRefreshInterval!: ?Duration = Some(60 * Duration.second),
                               ...,
                               blocking!: ?BlockingPoolOptions = None): Command
    public static func cluster(shards: Array<MasterSlaves>, ...,
                               periodicRefreshInterval!: ?Duration = Some(60 * Duration.second),
                               ...,
                               blocking!: ?BlockingPoolOptions = None): Command

    public static prop command: Command

    public static func subscription(config: EndpointConfig): Subscription
    public static func multiSubscription(nodes: Array<EndpointConfig>): MultiSubscription
    public static func broadcast(client: Command, command: String, args: Array<String>,
                                 allowPartial!: Bool = false): BroadcastResult
}
```

## 2.1 配置驱动入口 `Redis.command`

`Redis.command` 每次访问都实时读取 `RedisConfig`，构造带认证/DB/客户端名/连接超时的 `EndpointConfig` 与普通池/阻塞池参数，按 `redisMode` 返回对应拓扑的新客户端（`single` / `multi` / `sentinel` / `cluster`）；不缓存客户端、连接或配置快照。`single` 使用主机列表首个地址，其余模式使用完整列表；`sentinel` 缺少 `redisMasterName` 抛 `RedisErrorException`。

| 配置键 | 默认值 | 说明 |
| --- | --- | --- |
| `redisMode` | `single` | `single|multi|sentinel|cluster`（忽略大小写/空白，其他值抛异常） |
| `redisHost` | `127.0.0.1:6379` | 逗号分隔 `ip:port` 或 `[IPv6]:port`；空串按未配置；非法项抛异常 |
| `redisAuth` / `redisUser` / `redisMasterName` / `redisClientName` | 无（`None`） | 可选文本；空串视为未配置 |
| `redisDb` | `0` | 非负整数，非法或负数回落默认 |
| `redisConnectTimeout` | `3s` | `Duration` 文本；非法或负值回落默认 |
| `redisKickUnavailable` | `false` | `true`/`false`/`1`/`0`（忽略大小写与空白） |
| `redisPeriodicRefreshInterval` | `30s` | `sentinel` 定期刷新；`cluster` 周期刷新也使用该值 |
| `redisDebounceWindow` | `1s` | `sentinel` 拓扑重建去抖窗口 |
| `redisRegular*`（8 项） | `5/5/64/Duration.Max/30s/false/true/false` | 依次为 InitSize/MinSize/MaxSize/BorrowTimeout/CommandTimeout/CheckOnCreation/CheckOnBorrowing/CheckOnReturning |
| `redisBlocking*`（8 项） | `0/0/4/100ms/30s/false/true/true` | 同上 8 项；组装为 `BlockingPoolOptions` 下传到所有拓扑 |

计数/超时/布尔非法或越界（负尺寸、`maxSize <= 0`、非法/负时长、非法布尔）回落各自默认值。门面工厂的 `blocking` 参数默认 `None`（等价 `BlockingPoolOptions()` 默认值）；动态哨兵 `debounceWindow` 默认 `1s`，集群 `periodicRefreshInterval` 显式传值时覆盖默认周期，未指定时保持 `Some(60s)`。

```cangjie
import fountain::f_redis.facade.Redis

let cmd = Redis.command
let v = cmd.get("k")
cmd.close()
```

## 3. `MasterSlaves`

`public class MasterSlaves` 是纯值对象：`init(master: EndpointConfig, replicas!: Array<EndpointConfig> = [])`，`replicas` 返回防御性副本；用于 `multiMasterSlave`、静态 `sentinel(shards)` 与 `cluster(shards)`。

## 4. 静态拓扑哨兵

`Redis.sentinel(shards: Array<MasterSlaves>)` 不建立 Sentinel 控制连接，直接按分片数量创建：

- 1 主无从 → `ClientPool`；1 主多从 → `MasterSlavePool`；
- 多主无从 → `MultiPool`；多主多从 → `MultiMasterSlavePool`；
- 返回 `StaticSentinelClient`，支持 `markUnavailable`/`isUnavailable` 转发到内部池（非 `UnavailableSwitch` 内层统一抛 `RedisErrorException`）。
- 空分片抛 `RedisErrorException`。

## 5. 广播

`Redis.broadcast(client, command, args, allowPartial)` 支持：

- `StaticSentinelClient`（解包内部 Command 递归分发）；
- `MultiPool` / `MultiMasterSlavePool`（`broadcast`）；
- `SentinelClient`（多主拓扑转发；单池发给当前主节点）；
- `ClusterClient`（向槽表内全部节点广播）。

其他单池客户端不支持多节点广播，抛 `RedisErrorException`；单个节点失败在 `allowPartial=false` 时汇总抛 `BroadcastException`。

## 6. 示例

```cangjie
import std.time.*
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.facade.{Redis, MasterSlaves}

let cfg = EndpointConfig("127.0.0.1", 6379)

let single = Redis.single(cfg)
single.set("k", "v", nx: false, xx: false, ifeqValue: None, ifneValue: None, ifdeqDigest: None, ifdneDigest: None, get: false, exSeconds: None, pxMilliseconds: None, exatUnixTimeSeconds: None, pxatUnixTimeMilliseconds: None, keepttl: false)

let ms = Redis.masterSlave(cfg, replicas: [EndpointConfig("127.0.0.1", 6380)])

let multi = Redis.multi([cfg, EndpointConfig("127.0.0.1", 6381)])
let mms = Redis.multiMasterSlave([
    MasterSlaves(EndpointConfig("127.0.0.1", 7000), replicas: [EndpointConfig("127.0.0.1", 7001)])
])

let sentinel = Redis.sentinel(cfg, "mymaster", commandTimeout: Some(30 * Duration.second))
sentinel.syncMaster()

let staticSentinel = Redis.sentinel([MasterSlaves(cfg)])

let cluster = Redis.cluster([EndpointConfig("127.0.0.1", 7000)])

// 每次访问按 RedisConfig 构造对应拓扑的新客户端
let configured = Redis.command

single.close(); ms.close(); multi.close(); mms.close()
sentinel.close(); staticSentinel.close(); cluster.close(); configured.close()
```

## 7. 生命周期

- 所有工厂产物均实现 `Resource`：`close()` 幂等；关闭后调用命令抛 `ConnectionException`（`UnavailableNodeCommand` 占位除外）。
- 池参数均原样透传到底层；`borrowTimeout = Duration.Max` 时底层等待上限使用 30s 默认 `maxWaiting`。
- 阻塞池参数通过可选 `blocking`（`BlockingPoolOptions`）透传到底层所有节点/分片/重建路径；未提供时默认 `0/0/4/100ms/None/false/true/true`，命令超时继承所属普通池命令超时。
- `Redis.command` 每次访问读取最新配置并返回新实例；调用方同样负责 `close()`。
- 认证/DB/名称/连接超时由 `EndpointConfig` 承载，数据节点/哨兵数据池继承种子配置。
