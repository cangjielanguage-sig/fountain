# f_redis

Redis client in Cangjie: RESP3, a unified `Command` interface (599 commands), six deployment topologies, and pub/sub.

## Capabilities

| Area | Notes |
|---|---|
| Commands | `Command` interface of 599 commands (implemented by `SingleClient` and every pool). `DBSIZE`/`FLUSHALL` are not in the interface; global operations go through `broadcast(rawExecute)`. Untyped/dispatcher commands forward raw commands wrapped in `PendingReply`; `ClientPool.rawExecute`/`rawExecuteBytes` return `PendingReply` as the general escape hatch |
| Protocol | RESP3 (handshake `HELLO 3` + `PING` check); RESP2 frames are also parsed |
| Pools | Liveness check on borrow (`isAlive()`: `PING == "PONG"`); after a command throws, liveness decides reuse vs. close; blocking connections are created lazily |
| Topologies | single / master-replica / multi-master (consistent hashing) / multi-master-multi-replica / Sentinel / Cluster |
| Pub/Sub | `Subscription` (dedicated connection, bounded queue), `MultiSubscription` (one per node; any disconnect closes the whole group); `PubSubMessage.payload` is binary-safe `Array<Byte>` |
| Key iteration | `KeyIterator`: `keyIteratorByKeys` (one-shot) and `keyIteratorByScan` (cursor batches) on `MultiPool`/`MultiMasterSlavePool`, with cross-node dedup, `dedup` switch and `bytesNext` binary keys |
| Global broadcast | `Redis.broadcast(client, command, args, allowPartial!)` supports `MultiPool`, `MultiMasterSlavePool`, `SentinelClient` (including static sentinel unwrap) and `ClusterClient`; returns per-node `BroadcastResult` |
| Static sentinel & recovery | `Redis.sentinel(shards: Array<MasterSlaves>)` returns `StaticSentinelClient` without a control connection; dynamic `SentinelClient` supports `startEventListener()`/`stopEventListener()` topology events plus periodic full refresh, and manual `markUnavailable(peer, unavailable!)`/`isUnavailable(peer)` |
| Push dispatch | `SingleClient` and `ClientPool` expose `onPush((PushFrame) -> Unit)` and `droppedPushCount(): Int64` (covering RESP3 `CLIENT TRACKING` pushes; pool counts aggregate main + lazily built blocking connections) |
| Facade | `Redis` static factories (`fountain::f_redis.facade`) + `MasterSlaves` value type, all returning `Command`; subscriptions use `Redis.subscription(cfg)` / `Redis.multiSubscription(nodes)` dedicated-connection handles |

### Semantics of the command layer

- **Keyed commands** route to the owning node/shard by hash (or slot).
- **Keyless commands** are explicitly unsupported on multi-node pools/cluster clients (`RedisErrorException("<CMD> is not supported on a multi-node pool")`): a single return value cannot express per-node results, and returning one arbitrary node's value is misleading. Use `broadcast` for global work (supports `MultiPool`, `MultiMasterSlavePool`, `SentinelClient` and `ClusterClient`; returns `BroadcastResult` with per-node success/failure).
- **`PING`** is implemented only on single-node pools (`ClientPool`/`MasterSlavePool`); multi-node pools rely on their inner single-node pools for liveness.
- **Timeouts**: facade factories default `commandTimeout` to `Some(30s)`. With `None`, a half frame or lost reply blocks forever.

## Six topologies

```cangjie
import fountain::f_redis.facade.{Redis, MasterSlaves}
import fountain::f_redis.config.EndpointConfig

let cfg = EndpointConfig("127.0.0.1", 6379)

// 1. Single node
let single = Redis.single(cfg)

// 2. Master-replica (no replicas == single node semantics)
let ms = Redis.masterSlave(cfg, replicas: [EndpointConfig("127.0.0.1", 6380)])

// 3. Multi-master without replicas
let multi = Redis.multi([EndpointConfig("127.0.0.1", 7000), EndpointConfig("127.0.0.1", 7001)])

// 4. Multi-master with replicas
let mms = Redis.multiMasterSlave([
    MasterSlaves(EndpointConfig("127.0.0.1", 7000), replicas: [EndpointConfig("127.0.0.1", 7001)])
])

// 5. Sentinel (discovered master/replicas)
let sentinel = Redis.sentinel(EndpointConfig("127.0.0.1", 26379), "mymaster")
sentinel.syncMaster()   // on master change, tells the master-replica pool to switchActive

// 6. Cluster (seed nodes; slot table comes from CLUSTER SLOTS)
let cluster = Redis.cluster([EndpointConfig("127.0.0.1", 7000), EndpointConfig("127.0.0.1", 7001)])

// Use through Command uniformly; close when done
single.set("k", "v", nx: false, xx: false, ifeqValue: None, ifneValue: None, ifdeqDigest: None, ifdneDigest: None, get: false, exSeconds: None, pxMilliseconds: None, exatUnixTimeSeconds: None, pxatUnixTimeMilliseconds: None, keepttl: false)
let v: ?String = single.get("k")
single.close()
```

> `Redis.*` factories return `Command`. Optional parameters with defaults (e.g. on `set`) must be passed explicitly through the interface, or call a concrete pool type to use its defaults.

### Pub/Sub

```cangjie
import fountain::f_redis.resp.{Subscription, MultiSubscription}

let sub = Subscription(cfg)
sub.subscribe(["news"])                       // confirmation arrives as kind="subscribe"
let m = sub.next(timeout: Some(2 * Duration.second))
sub.close()

let multi = MultiSubscription([cfgA, cfgB])   // one connection per node; any disconnect closes all
```

## Connection budget

| Object | Connections |
|---|---|
| `ClientPool.regular(initSize, minSize, maxSize)` | Prewarms `initSize`, bounded by `maxSize` (default 5/5/64) |
| Blocking connections | Dedicated blocking pool created lazily on first blocking borrow (no prewarm, max 4, fails fast after 100 ms, liveness check on return) |
| `MasterSlavePool` | Active master `ClientPool` (default `initSize=5`) + lazily built `ClientPool` per replica on first replica read; bound `maxSize × (1 + accessed replicas)`; `switchActive` swaps the active pool and closes the old one |
| `ClusterClient` | One pool per slot-owning shard (master-only → `ClientPool`, master+replicas → `MasterSlavePool`); slot refresh replaces the whole table |
| `SentinelClient` | 1 control connection + 1 lazily built data pool |
| `Subscription` / `MultiSubscription` | 1 dedicated connection per subscription, outside command pools |
| Facade factories | **No caching**: every call creates a new instance; caller must `close()` |

## Not supported

- **TLS**: no `net.tls` transport (`EndpointConfig` is TCP only).
- **Cross-slot multi-key commands**: cluster clients require all keys in one slot (`CrossSlotException`); `MultiPool` requires keys on the same node.
- **Keyless commands on multi-node pools**: see above.

## Testing

```bash
cjpm test                                  # 316 tests: 298 fake-server unit tests + 18 real integration tests (integration returns early unless F_REDIS_SMOKE=1)
bash scripts/smoke_real_redis.sh           # full real redis-server 8.12.2 run: start instances -> F_REDIS_SMOKE=1 cjpm test -> cleanup
```

The integration script expects `redis-server`/`redis-cli`/`redis-sentinel` on PATH and starts: standalone 6390/6395, master-replica 6391/6392, Sentinel 26390, masters-only cluster 7000-7002, and 3-master/3-replica cluster 7100-7105. Real coverage: single-node R/W, replication and `switchActive`, multi-master hashing, Sentinel discovery and `syncMaster`, cluster slot routing, 3m3r topology, **real `MOVED` rerouting** (manual `SETSLOT IMPORTING/MIGRATING` + `MIGRATE` + `SETSLOT NODE` slot migration then a client with stale cache triggers `MOVED`), `XREAD`/`XREADGROUP`/`XINFO STREAM`/`XCLAIM`/`XAUTOCLAIM`, `GEOPOS`/GEO variants, `ACL GETUSER`/`ACL LOG`/`LATENCY LATEST`, `MEMORY STATS`, `VEMB`/`VLINKS`/`VSIM`, `ZRANDMEMBER`/`HRANDFIELD`/`LPOS`, real pub/sub and multi-node subscriptions.
