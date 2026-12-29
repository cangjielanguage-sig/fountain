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
                              kickUnavailable!: Bool = false): Command

    public static func masterSlave(master: EndpointConfig, replicas!: Array<EndpointConfig> = [],
                                   initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                                   borrowTimeout!: Duration = Duration.Max, commandTimeout!: ?Duration = Some(30 * Duration.second),
                                   checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true, checkOnReturning!: Bool = false,
                                   kickUnavailable!: Bool = false): Command

    public static func multi(nodes: Array<EndpointConfig>, initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                             borrowTimeout!: Duration = Duration.Max, commandTimeout!: ?Duration = Some(30 * Duration.second),
                             checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true, checkOnReturning!: Bool = false,
                             kickUnavailable!: Bool = false): Command

    public static func multiMasterSlave(shards: Array<MasterSlaves>, initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                                        borrowTimeout!: Duration = Duration.Max, commandTimeout!: ?Duration = Some(30 * Duration.second),
                                        checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true, checkOnReturning!: Bool = false,
                                        kickUnavailable!: Bool = false): Command

    public static func sentinel(config: EndpointConfig, masterName: String, ...): SentinelClient
    public static func sentinel(sentinels: Array<EndpointConfig>, masterName: String, ...): SentinelClient
    public static func sentinel(sentinels: Array<EndpointConfig>, masterNames: Array<String>, ...): SentinelClient
    public static func sentinel(shards: Array<MasterSlaves>, ...): StaticSentinelClient

    public static func cluster(seeds: Array<EndpointConfig>, ...): Command
    public static func cluster(shards: Array<MasterSlaves>, ...): Command

    public static func subscription(config: EndpointConfig): Subscription
    public static func multiSubscription(nodes: Array<EndpointConfig>): MultiSubscription
    public static func broadcast(client: Command, command: String, args: Array<String>,
                                 allowPartial!: Bool = false): BroadcastResult
}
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

single.close(); ms.close(); multi.close(); mms.close()
sentinel.close(); staticSentinel.close(); cluster.close()
```

## 7. 生命周期

- 所有工厂产物均实现 `Resource`：`close()` 幂等；关闭后调用命令抛 `ConnectionException`（`UnavailableNodeCommand` 占位除外）。
- 池参数均原样透传到底层；`borrowTimeout = Duration.Max` 时底层等待上限使用 30s 默认 `maxWaiting`。
- 认证/DB/名称/连接超时由 `EndpointConfig` 承载，数据节点/哨兵数据池继承种子配置。
