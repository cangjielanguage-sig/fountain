# f_redis

Redis client in Cangjie: RESP3, a unified `Command` interface (605 commands), six deployment topologies, and pub/sub.

## Capabilities

| Area | Notes |
|---|---|
| Commands | `Command` interface of 605 commands (implemented by `SingleClient` and every pool). `DBSIZE`/`FLUSHALL` are not in the interface; global operations go through `broadcast(rawExecute)` |
| Protocol | RESP3 (handshake `HELLO 3` + `PING` check); RESP2 frames are also parsed |
| Pools | Liveness check on borrow (`isAlive()`: `PING == "PONG"`); after a command throws, liveness decides reuse vs. close; blocking connections are created lazily |
| Topologies | single / master-replica / multi-master (consistent hashing) / multi-master-multi-replica / Sentinel / Cluster |
| Pub/Sub | `Subscription` (dedicated connection), `MultiSubscription` (one per node; any disconnect closes the whole group) |
| Facade | `Redis` static factories (`fountain::f_redis.facade`) + `MasterSlaves` value type, all returning `Command` |

### Semantics of the command layer

- **Keyed commands** route to the owning node/shard by hash (or slot).
- **Keyless commands** are explicitly unsupported on multi-node pools/cluster clients (`RedisErrorException("<CMD> is not supported on a multi-node pool")`): a single return value cannot express per-node results, and returning one arbitrary node's value is misleading. Use `broadcast` for global work (returns `BroadcastResult` with per-node success/failure).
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
single.set("k", "v")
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
| Blocking connections | Dedicated blocking pool created lazily on first blocking borrow (no prewarm, max 4, fails fast after 100 ms) |
| `MasterSlavePool` | Pools **only the active node**; on switch a new active pool is built and the old one closed |
| `ClusterClient` | One pool per slot-owning shard (master-only → `ClientPool`, master+replicas → `MasterSlavePool`); slot refresh replaces the whole table |
| `SentinelClient` | 1 control connection + 1 lazily built data pool |
| `Subscription` / `MultiSubscription` | 1 dedicated connection per subscription, outside command pools |
| Facade factories | **No caching**: every call creates a new instance; caller must `close()` |

## Not supported

- **TLS**: no `net.tls` transport (`EndpointConfig` is TCP only).
- **`ASK` redirection**: the `Command` delegation layer in `ClusterClient` handles `MOVED` (refresh slots and retry) only. `ASK` requires `ASKING` on the same connection, which the delegation layer cannot express, so the original exception is rethrown.
- **Cross-slot multi-key commands**: cluster clients require all keys in one slot (`CrossSlotException`); `MultiPool` requires keys on the same node.
- **Keyless commands on multi-node pools**: see above.

## Testing

```bash
cjpm test                                  # 189 unit tests against in-process fake servers (default)
bash scripts/smoke_real_redis.sh           # integration smoke on real redis-server 8.12.2 (single/master-replica/Sentinel/cluster/pub-sub)
```

The integration script expects `redis-server`/`redis-cli`/`redis-sentinel` on PATH and starts instances on ports 6390/6395/6391/6392/26390/7000-7002. Integration tests are skipped unless `F_REDIS_SMOKE=1` is set.
