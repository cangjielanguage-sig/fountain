# fmq

MQ server executable: `fmq server` and `fmq manager`.
Depends on `f_mq` (shared API), `f_io` (segmented log), `f_net` / `f_protocol` (inter-node transport).

## Build and run

```bash
cjpm build          # artifact: target/release/bin/main
cjpm install        # installs $HOME/.cjpm/bin/fmq

export mqClient_hosts="127.0.0.1:2350,127.0.0.1:2351,127.0.0.1:2352"
export mqServer_port=2350
fmq server
```

### Start/stop script (recommended)

`fmq.sh` keeps process management and all configuration in one place:

```bash
bash fmq.sh start     # starts in background; pid in fmq.pid, output appended to fmq.log
bash fmq.sh stop      # SIGTERM; graceful shutdown via the f_base exit hook
bash fmq.sh restart   # stop, then start
```

The script exports every configuration key: `mqClient_hosts` is required and left uncommented,
while keys with defaults are commented out — uncomment to override; each key has a comment above it.
The executable is resolved as `$FMQ_BIN` → `fmq` on `PATH` → this repository's
`target/release/bin/main`; `metas/` still follows the executable directory.
The default `mqServer_segmentedLogDir` / `mqServer_deadMsgDir` live under `/var/log/fmq`, so a
non-root user should point them to a writable directory first.

`mqClient_hosts` is both the client node table and the server cluster node table. The
server matches its own index by `mqServer_port`; a port missing from the table or listed
twice fails startup.

`protocol_hostId` (an f_protocol setting, exported as `1` by the script) is **mandatory and
must be unique per machine**: it is part of `MessageID` equality/hash, and leaving it unset
(or `0`) makes `MessageID` throw `IllegalArgumentException` — `(pid, tid, timestamp)` repeats
across hosts, so `hostId` is the only cluster-wide discriminator.

Configuration (environment variables or command-line options):

| Key | Default |
| --- | --- |
| `mqServer_port` | 2350 |
| `mqServer_ackTimeout` | 10s |
| `mqServer_deadMsgThreshold` | 3 |
| `mqServer_deadMsgTTL` | 72h |
| `mqServer_segmentedLogDir` | `/var/log/fmq/segmentedLogs` |
| `mqServer_deadMsgDir` | `/var/log/fmq/deadMsgs` |
| `mqServer_segmentedLogMaxSize` | 1G |
| `mqServer_segmentedLogTTL` | 72h |
| `mqServer_backup` | 0 (disabled) |
| `mqServer_tombstoneTTL` | 7d (delete-tombstone retention) |
| `mqServer_antiEntropyInterval` | 30s (anti-entropy sync interval) |
| `mqClient_hosts` | required node table |

With `mqServer_backup = N`, each commit is replicated asynchronously to the next N nodes in
the ring (excluding itself, at most `nodeCount-1`). Replicas are stored only and never
delivered. The publish path only enqueues; a dedicated worker sends batches of 64 records or
every 100ms, re-queues failed batches, and drops them after 3 attempts with an ERROR. Backup
writes are dropped with a WARN when the queue is full or the store is shutting down, so the
publish path never blocks. Backup payloads carry real per-group cursors, so a restore never
replays acknowledged messages; backup segments are reclaimed by those cursors and
`segmentedLogTTL`. `fmq server --help` prints all options.

## Cluster roles, node monitoring and failover

The server node table is still `mqClient_hosts` (order defines indexes). Each node runs a `ClusterCoordinator`:

- **Continuous monitoring**: every probe interval (default 5s, `MQServerOptions.clusterProbeInterval`)
  probes every other node; nodes already marked dead stay in the probe set. A node is marked dead only after
  `clusterFailureThreshold` consecutive failures (default 3), and a single successful probe restores it.
- **Primary/standby and terms**: node 0 becomes the initial primary (`term = 1`) when no higher term is known;
  others are standbys. Nodes adopt higher terms and the smaller primary index on ties.
- **Automatic failover**: when the primary is marked dead, the lowest-index alive standby promotes
  (`term + 1`) and announces its state; other standbys adopt the new primary. A failed standby does not
  change roles while the primary stays alive.
- **Recovery and role swap**: a recovered node adopts the current term/primary and becomes a standby; the old
  primary does not preempt back and steps down when it learns the higher term.
- **Sync before serving**: until the data sync completes (pull a metadata snapshot from the current primary,
  reopen local queues from the latest assignment, flush), `serving = false`: external business commands
  (publish/subscribe/consume/ack, manager register/deregister/stats) return
  `ERROR(INTERNAL, "node not ready: data sync in progress")`, while cluster control, metadata replication and
  backup replication are still allowed. A failed sync keeps the gate closed and is retried every probe period.
- Cluster control reuses `REGISTER` + `MQInternalMessage{kind = "cluster"}`; no new protocol command is added.

`SIGTERM`/`SIGINT` triggers graceful shutdown: the exit hook calls `MQServer.close()`, which
releases server → timers → anti-entropy → cluster coordinator → backup → cleaner → consume → subscribers → backup store → queues.sync → queues
→ dead letters → metadata → node connections. A failing step does not block the others, and
calling `close()` again retries only the failed steps.

## Local mode and `cjLocalRegionMaxSize`

This module enables `--experimental --enable-local-mode` in `cjpm.toml`'s `compile-option`. **Only non-Copyable objects use local mode**: primitive types (`Int64`, `Bool`, `Float64`, `UInt8`, `Rune`, `Unit`, etc.) are not annotated `@ local!`; for `String`, `Array<T>`, `ArrayList`/`HashMap`/`HashSet`, `StringBuilder` and module classes, function parameters, return types and local variables on localizable call chains use `@ local!` / `@ local?`, with `@ local!` at creation sites; objects are released as one region at function return without entering the GC heap.

Implemented object-level changes:

- `manager/MQManagerOutput.cj`: `topicList` / `stats` / `assignments` / `table` remain heap-returning public entry points; internal `topicListLocal` / `statsLocal` / `assignmentsLocal` / `tableLocal` / `renderRow` use local `StringBuilder` and local width arrays to build local results directly; `stats` keeps heap `split` results for TSV lines/fields instead of defensive `String(value)` copies, and public entry points copy once when returning heap `String`.
- `meta/MQFileNames.cj`: `escape(name @ local?)` / `unescape(name @ local?)` use local `ArrayList<Byte>` / `Array<Byte>` and return local `String.fromUtf8(...)` directly; `BackupStore` performs the single `String(...)` copy at the heap filename boundary.
- `cluster/BackupReplicator.cj`: `joinNodes(nodes @ local?)` uses a local `StringBuilder` and returns local `String` directly; `sendBatch` keeps failed `ArrayList<Int64>` local and copies it into a heap array before storing retry items.
- `server/ConsumeService.cj`: `stats` is the heap-returning entry point; internal `statsLocal` uses a local `StringBuilder` and returns the local result directly, with one copy at the entry boundary.
- `meta/MetaStore.cj`, `queue/CursorCatalog.cj`, `queue/GroupCursor.cj`, `queue/QueueLog.cj` only add explicit `Bool` local types; no `@ local!` annotations and no object copy changes.

Escape boundaries: message-plane payloads and metadata (`MQMessageRecord`/`QueueLog`/`MetaStore`) cross threads or enter dependency heap structures and cannot be `@ local!`; public management APIs keep `@ ~local` signatures. `cjLocalRegionMaxSize` is sized mainly for manager/stats output chains.

### `cjLocalRegionMaxSize`

- Meaning: upper bound for **all active local regions across all threads combined** (including nested calls); default `256MB`.
- Setting: set the environment variable before process start with an explicit unit (`KB` / `MB` / `GB`): `export cjLocalRegionMaxSize=64MB`.
- On overflow: allocating a local object throws `LocalRegionOutOfMemoryError`; leave headroom for large tables/batch control-plane requests.
- Observability: `std.runtime.getAllocatedLocalObjectSize()` returns the active local-region footprint (it pauses Cangjie threads, so use it only for benchmarks/diagnostics); local objects are released when the function returns.

### Measurements and production recommendations (WSL Ubuntu 24.04 + Linux SDK 1.3.0-alpha.20261208001013)

Workload: `MQManagerOutput.table` (7 columns × 3 rows, representing stats/list/manager output; `-O2` test binary, `LocalModeBench_test`, 1000 iterations per thread; `—` means `LocalRegionOutOfMemoryError`):

| `cjLocalRegionMaxSize` | 1-thread QPS | 4-thread QPS | 16-thread QPS | Result |
| --- | --- | --- | --- | --- |
| 4KB | — | — | — | failure |
| 16KB | 125000 | 363636 | — | 16-thread failure |
| 64KB | 111111 | 444444 | 761904 | pass |
| 256KB | 125000 | 400000 | 727272 | pass |
| 1MB | 111111 | 250000 | 761904 | pass |
| 16MB | 125000 | 307692 | 727272 | pass |

Finding: peak active local size per control-plane render is about 1–4 KB (16-way concurrency fails at 16KB and passes at 64KB); from 64KB upward 16-way throughput is ~720k–760k QPS. The message data plane returns payloads to the GC heap at the `f_io`/protocol boundary and is not bounded by `cjLocalRegionMaxSize`. Size it from manager/stats output concurrency using `in-flight control-plane requests × 4 KB × 2`:

| Target throughput (manager/stats output) | Recommended `cjLocalRegionMaxSize` |
| --- | --- |
| ≤ 1,000 QPS | 1MB |
| ≤ 10,000 QPS | 4MB |
| ≤ 50,000 QPS | 16MB |
| > 50,000 QPS or large tables/batch manager requests | 64MB (default 256MB is also safe) |

Note: when production traffic is mainly message pub/sub, the default 256MB or 16–64MB is enough; raise it only for heavy manager output or many concurrent management commands.

## Manager

```bash
fmq manager --server=127.0.0.1:2350 registerTopic /order 4
fmq manager --server=127.0.0.1:2350 registerTopic /reminder 2 delaying=1m1s
fmq manager --server=127.0.0.1:2350 registerSubscriber /order grp1
fmq manager --server=127.0.0.1:2350 listTopics
fmq manager --server=127.0.0.1:2350 listSubscribeGroups /order
fmq manager --server=127.0.0.1:2350 deleteSubscribeGroup /order grp1
fmq manager --server=127.0.0.1:2350 deleteTopic /order
fmq manager --server=127.0.0.1:2350 stats /order
fmq manager --server=127.0.0.1:2350 stats
```

`--server` may appear before or after the subcommand. Without it, the manager connects to
`127.0.0.1:<mqServer_port>`. On connection failure it prints `无法连接消息队列服务` and
exits 1. `listTopics` prints topic, queueNum, delaying and the queue-to-node assignment;
`listSubscribeGroups` prints the groups (an empty name is shown as the default group).

## Consumption semantics

- A topic has `queueNum` queues assigned round-robin across nodes at registration time;
  each queue is an independent segmented log.
- Subscribe groups are registered per `(topic, group)`; one group cursor is kept per
  `(topic, queueIndex, group)` and shared by the subscriptions in the group (in-flight
  entries are owned by a specific subscription), with **at-least-once** delivery.
- `ack` advances the queue's `committed` position; messages not acknowledged within
  `mqServer_ackTimeout` are redelivered.
- A message whose delivery count exceeds `mqServer_deadMsgThreshold` is moved to the dead
  letter queue and no longer delivered; dead-letter segments are retained per
  `mqServer_deadMsgTTL`.
- `autoAck` subscriptions advance the cursor on delivery, so clients need not `ack`.
- Not-yet-due delayed messages are not delivered, do not advance the cursor, and block
  later records in the same queue (FIFO).
- A record that matches no subscription in the group is marked "not applicable" and skipped
  (DEBUG log); when no subscription is online the position stays pending and the cursor does
  not advance.
- An unevaluable BODY (unregistered object type plus a non-empty filter) is skipped and the
  consumer that triggered the scan receives one `FILTER_UNSUPPORTED_BODY`; the same position
  is never reported twice and the group never stalls.

## Metrics and delayed delivery

`stats [topic]` reports metrics for the **current node**. Columns:
`topic / group / queueNum / delaying / backlog / lagMs / delivered / acked / redelivered / deadLettered /
skippedUnreadable / skippedNoMatch / skippedUnsupported`.

- `backlog`: records after the group's `committed` position in the topic's local queues
  (including delivered-but-unacknowledged and not-yet-due delayed records).
- `lagMs`: age of the oldest backlog record in milliseconds; `0` when there is no backlog.
- `delivered` / `acked` / `redelivered` / `deadLettered`: process-lifetime counters that
  reset on restart; `autoAck` deliveries also count as `acked`, and deleting a topic/group
  clears its counters.
- If scanning fails (corrupted segment) `stats` returns `ERROR(INTERNAL)` instead of faking
  `backlog=0`; `lagMs` is clamped to `0`.
- A topic with no subscribe group yields one zero row with an empty `group`; `stats`
  without a topic aggregates the topics owned by this node.

Query each node separately; the manager does not aggregate. `backlog` / `lagMs` are
computed by scanning at query time, so a very large backlog costs some time.

`registerTopic` accepts an optional `delaying=<DurationString>` (for example `1m1s`,
default `0s`). A record is delivered only after its publish time plus the delay.
Not-yet-due records are not delivered, do not advance the cursor, and block later records
in the same queue (FIFO). The publish time comes from the UTC timestamp in the messageId,
so the delay survives restarts; producer and server clocks must be synchronized (NTP).
Records with a non-standard messageId are treated as due and logged at WARN.

## Storage layout

```
<exe dir>/metas/
├── assign.meta
├── revision.meta                       # Lamport counter
├── topics/<topicEsc>.meta
├── groups/<topicEsc>/<groupEsc>.meta
├── tombstones/t_<topicEsc>.meta         # topic tombstone
├── tombstones/g_<topicEsc>_<groupEsc>.meta
└── offsets/<topicEsc>/<queueIndex>/<groupEsc>.cursor
<segmentedLogDir>/<topicEsc>/<queueIndex>/log_<seq>.log
<segmentedLogDir>/backup/<ownerIndex>/<topicEsc>/<queueIndex>/log_<seq>.log
<segmentedLogDir>/backup/<ownerIndex>/<topicEsc>/<queueIndex>/cursors/<groupEsc>.cursor
<deadMsgDir>/log_<seq>.log
```

Topic names use percent-encoding (only `[A-Za-z0-9._-]`, empty → `%00`); metadata and cursor
writes use `.tmp` + `fsync` + rename + parent-directory `fsync`, so a power loss never leaves
an empty file.

## Naming and length limits

| Item | Rule |
| --- | --- |
| Topic | Non-empty, starts with `/`, does not end with `/`, no empty segment (`//`); no control characters or Unicode blanks (`INVALID_TOPIC`) |
| Group | Empty string is the default group; at most `MQGroup.MAX_LENGTH` (255) bytes; no control characters/Unicode blanks and no `/` `\` `:` `%`; must not start or end with `.` (`INVALID_GROUP`) |
| Tags | At most `MQTags.MAX_COUNT` (64); each 1..`MQTags.MAX_LENGTH` (128) bytes; no control characters/Unicode blanks (`INVALID_TAGS`) |
| Single record | At most `min(QueueLog.MAX_RECORD_SIZE, segmentedLogMaxSize - 4)` (i.e. `QueueLog.effectiveMaxRecord`); rejected before write |

## Known limits

- At-least-once delivery; unacknowledged messages may be redelivered.
- Cluster roles are coordination leadership only: queue ownership is not migrated and no quorum is
  implemented, so the failed primary's queues are not taken over by others and network partitions may leave
  both sides believing they are primary.
- Manager and clients share the same TCP protocol; isolation relies on API capability
  (clients cannot register).
- If an active subscription has a non-empty filter and the BODY is an unregistered object
  type, publishing fails with `FILTER_UNSUPPORTED_BODY` and nothing is persisted; empty
  filters never require the server to decode the BODY.
- ACK targets the cursor by `(topic, queueIndex, group)`; a missing or non-local queue
  index yields `ACK_UNKNOWN`.
- If a cursor's segment was removed by TTL cleanup, it jumps forward to the start of the
  next existing segment with a larger index and persists the new position (WARN, rate
  limited per position); when no segment is readable it returns empty instead of failing
  forever.
- Backup writes may be dropped during shutdown: writes arriving after `BackupStore` closes
  are discarded with a WARN trace (rate limited to one per second) so the publish path never
  blocks; writes acknowledged before close are persisted.
- Segment retention is bounded by the minimum persisted cursor of every registered group: a
  group that never consumed pins the floor at the oldest segment. Delete the group (or lower
  `segmentedLogTTL` and accept the semantic change) to reclaim history.
- Tombstones are kept for 7 days by default. A node offline longer than
  `mqServer_tombstoneTTL` cannot converge incrementally and needs a metadata rebuild (clear
  its `metas/` and restart to pull a snapshot).
- Full support for large records (>4096 bytes) requires every node to be upgraded: an old
  node still degrades them to empty, so finish the rolling upgrade before publishing large
  messages.
- The set of retired subscription ids is bounded (4096 by default, FIFO eviction); an
  evicted id is treated as an unknown id and throws `MQServiceException`, without touching
  server state.

## Tests

```bash
cd fmq && cjpm build && cjpm test
cd .. && ./scripts/mq_e2e.sh    # 3-node e2e, prints E2E_OK
```

For a minimal single-node walkthrough see [`fmqdemo`](../fmqdemo): both the publisher and the
consumer are fboot-loaded dynamic libraries, and `bash fmqdemo/run-demo.sh` runs the whole
"start fmq → register topic/group → publish → consume & ack → verify" flow in one command.

---

## Other public API

The declarations below are not expanded above; they are grouped by module level and by type (members declared in `extend` blocks are listed under the extended type). See the corresponding files under `src/` for the full semantics.

- Module level: `MQManager` (class), `MQManagerArgs` (struct), `MQManagerOutput` (class), `MQUsage` (class), `MetaApplyResult` (enum), `QueueCorruptionException` (class), `backupCursors` (func), `backupStates` (func), `execute` (func), `installExitHooks` (func), `isAlive` (func), `isClosed` (func), `isKnownDead` (func), `next` (func), `pendingCount` (prop), `selfIndex` (prop), `send` (func), `successors` (func)
- `MQManager`: `deleteSubscribeGroup` (func), `deleteTopic` (func), `registerSubscriber` (func)
- `MQManagerArgs`: `let command: String`, `helpText` (func), `let operands: Array<String>`, `parse` (func)
- `MQManagerOutput`: `EMPTY` (let), `ERROR_PREFIX` (let), `STATS_HEADER` (let), `assignments` (func), `error` (func), `registeredTopic` (func), `table` (func), `topicList` (func), `width` (func)
- `MQServer`: `isClosed` (func)
- `MQUsage`: `managerHelp` (func), `root` (func), `serverHelp` (func)
