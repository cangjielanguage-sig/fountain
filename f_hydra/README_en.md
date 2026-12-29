# f_hydra

In-process vector store (dynamic library): `collection → record → three-way vectors`, persisted through `f_store`, **no database required**.

It is the default content family of f_llm (`llm_memoryStore=f_hydra`); for remote deployments `fhydra` exposes the same capability over JSON-RPC.

## Build and test

```bash
cd f_hydra
cjpm build
cjpm test        # 37/37
```

## API

```cangjie
public interface VectorStore {
    func upsert(collection: String, record: VectorRecord): Unit
    func get(collection: String, id: String): ?VectorRecord
    func remove(collection: String, id: String): Bool

    func searchDense(query: VectorQuery): ArrayList<VectorHit>          // default dense
    func searchDenseField(query: VectorQuery, field: String): ArrayList<VectorHit>  // title / content
    func searchSparse(query: SparseQuery): ArrayList<VectorHit>
    func rerank(collection: String, ids: ArrayList<String>,
                queryColbert: Array<Array<Float64>>): ArrayList<VectorHit>

    func count(collection: String): Int64
    func ids(collection: String, offset: Int64, limit: Int64): ArrayList<String>    // ascending by (saveTime, id)
    func buildIndex(collection: String, clusters!: Int64): Int64                    // IVF train / rebuild
    func buildIndex(collection: String, clusters!: Int64, kmeansIterations!: Int64,  // with iterations and growth policy
                    rebuildGrowthRatio!: Float64): Int64
    func indexClusters(collection: String): Int64

    func recover(collection: String): Int64                     // clean up half-written records
    func setTtl(collection: String, seconds: Int64): Unit       // <=0 expires immediately, <0 cancels
    func ttlOf(collection: String): Int64
    func purgeExpired(collection: String): Int64
    func exportTo(collection: String, target: VectorStore, targetCollection: String): Int64
}
```

`VectorRecord` fields: `id`, `payload` (opaque JSON), `dense`, `sparse`, `colbert`,
`filters` (whitelisted fields, `kind`/`save_day`/`tags` by default, configurable), `vectors` (named dense, scheme C), `saveTime`.

`VectorQuery` fields: `collection`, `dense`, `limit`, `filters`, `nprobe` (default 8; `<=0` falls back to 8), `nprobeRatio` (default 0 = off; `>0` overrides `nprobe`), `exact` (default false), `probeTargetCandidates` (default 0 = off); defaults live in `VectorTuning`.

## Storage layout

Prefix `h:{collection}:`, isolated from other business keys:

| key | Content |
|---|---|
| `d:{id}` | payload |
| `v:d:{id}` | default dense (f32 little endian) |
| `v:f:{name}:{id}` | named dense (title / content) |
| `vf:{id}` | list of named dense fields (cleaned up on overwrite/delete) |
| `v:s:{id}` | sparse (`token:weight,...` text) |
| `v:c:{id}:{part}` | colbert shard (each shard ≤ 64KB) |
| `i:t:{token}:{id}` | sparse inverted posting |
| `f:{field}:{value}:{id}` | filter index (whitelisted fields, kind / save_day / tags by default) |
| `fl:{id}` | **all** filters of the record (`field\u0001value` joined by `\u0002`) |
| `hc:{collection}` | collection registry (used to enumerate when rebuilding postings in bulk) |
| `h:__sys:filterFields` | whitelist in effect last time (compared at startup; rebuilt when changed) |
| `m:ivf` / `m:cent:{i}` / `i:c:{i}:{id}` / `i:r:{id}` | IVF config / centroids / bucket members / back-pointers |
| `m:ivfGrowth` / `m:ivfBuiltN` / `m:ivfAdded` / `m:ivfIter` | auto-rebuild policy: ratio / record count at build / new-record counter since build / k-means iterations |
| `m:ttl` | collection TTL (epoch seconds) |
| `r:{id}` | ready marker (last step of the two-phase write) |
| `t:{id}` | saveTime (epoch seconds) |

## Encoding and semantics

- **Two-phase write**: `payload → dense → sparse → colbert shards → postings → filter postings → IVF bucketing (reverse pointer, then bucket member) → ready`; overwriting removes the old `ready` first and only re-sets it after the new version is fully written; every read path checks `r:{id}` first, and `recover` cleans leftovers of crashed writes (including filter postings and IVF bucket / reverse pointers);
- **f32 little endian**, byte-compatible with `f_llm.store.ColbertCodec` (the same colbert can move between a PG column and this store);
- **colbert sharding**: 96 tokens × 1024 dims ≈ 384KB, sliced into 64KB chunks;
- **Filtering**: multiple values of one field are OR'ed, different fields are AND'ed; queries on non-whitelisted fields never match; the whitelist is configurable via `setFilterFields([...])`, and existing records need `rebuildFilterEntries(collection)` afterwards; dense / named-field queries with non-empty `filters` score exactly the id set returned by the filter postings (no IVF bucket probing; identical to brute-force filtering, and close to a full scan when the filter matches almost everything);
- **IVF**: deterministic k-means (evenly sampled initial centroids, 10 rounds), `nprobe` defaults to 8, falls back to a full scan when candidates are fewer than `limit`; `VectorQuery.nprobe` overrides the default per request (`<= 0` uses the default 8; only applies to IVF on the default `dense` field); missing or undecodable centroids make the index unusable: searches fall back to an exact full scan and incremental writes never land in misaligned buckets; `buildIndex` throws `IllegalArgumentException` when the collection mixes dense dimensions (without touching an existing index), and writing a record whose dimension differs from the built index invalidates the index (`indexClusters` returns 0; no automatic bucketing until rebuilt);
- **TTL**: reads on an expired collection return nothing; after cancelling the TTL the data becomes visible again (unless `purgeExpired` already removed it).

## Filter field configuration

Only `kind` / `save_day` / `tags` get postings by default. To filter on other fields (`namespace`, `userId`, …) server-side, do two steps:

```cangjie
store.setFilterFields(['kind', 'namespace', 'userId'])   // affects subsequent writes
store.rebuildFilterEntries('u1:global')                  // backfill the index for existing records
```

- Names are trimmed, lowercased and deduplicated; an empty array throws — a blank whitelist would make every filtered query silently return nothing;
- `filterMetaKey` keeps **all** filters while the postings only cover whitelisted fields, which is what makes a rebuild possible after changing the whitelist;
- Separators are control characters: `\u0001` between field and value, `\u0002` between entries — values containing `;` or `=` are not split;
- On the fhydra side the environment variable `hydra_filterFields` (comma separated) is read at startup, and `HydraRpc.configure()` calls `applyFilterFields`.

**Automatic rebuild at startup**: `applyFilterFields` compares the whitelist with the previous one stored in `h:__sys:filterFields`; when they differ it enumerates every collection registered under `hc:` and calls `rebuildFilterEntries` on each, then writes the new configuration back. Changing the environment variable and restarting is therefore enough — no manual rebuild. Nothing is scanned when the configuration is unchanged.

### Known limitations

| Limitation | Behaviour | Mitigation |
|---|---|---|
| **Rebuild is an O(records) full scan** | `rebuildFilterEntries` gets each record, deletes the old postings and rewrites them per the new whitelist; the larger the collection, the slower it gets, and it competes for read bandwidth | Only triggered when the whitelist really changes (no scan when unchanged); for very large stores change the configuration off-peak, or call `rebuildFilterEntries` collection by collection at your own pace |
| **Rebuild is not atomic** | No transaction/snapshot: a crash midway leaves a mix of rebuilt and stale records | The configuration is written back **after** the rebuild, so the next startup still sees "configuration changed" and scans again — self-healing; to avoid waiting, call `applyFilterFields` once manually |
| **A `,` inside a value is treated as a multi-value separator** | `filters = {"tags": "a,b"}` means `a` OR `b`, not the single value `a,b`; a value containing a comma gets split and filtering then matches the fragments | For fields whose values contain commas, use values without commas (`tag_a` / `tag_b`) or keep the field out of the whitelist and filter on the payload side |

## Tuning parameters

Defaults live in `VectorTuning` (fhydra request parameter defaults use the same values):

| Parameter | Default | Semantics |
|---|---|---|
| `nprobe` | `DEFAULT_NPROBE = 8` | base number of probed clusters; `<= 0` falls back to 8; capped at the cluster count |
| `nprobeRatio` | `DEFAULT_NPROBE_RATIO = 0.0` | when `> 0`, probes `ceil(clusters × ratio)` clusters (clamped to 1..clusters; `>= 1` means all clusters) and overrides `nprobe`; `<= 0` disables |
| `exact` | `DEFAULT_EXACT = false` | when `true`, skips IVF and runs the exact full-scan path equivalent to no index (queries with `filters` and named vectors are already exact) |
| `probeTargetCandidates` | `DEFAULT_PROBE_TARGET_CANDIDATES = 0` | when `> 0`, keeps probing clusters by centroid cosine beyond the base probes until the number of unique candidate ids reaches the target or all clusters are probed; `<= 0` disables |
| `kmeansIterations` | `DEFAULT_KMEANS_ITERATIONS = 10` | k-means training iterations for `buildIndex`; `<= 0` falls back to 10 |
| `rebuildGrowthRatio` | `DEFAULT_REBUILD_GROWTH_RATIO = 0.0` | `buildIndex` auto-rebuild policy; `> 0` enables and persists it, `<= 0` disables and clears it |

- `VectorQuery` (and `hydra.searchDense`) uses the first four retrieval parameters; `buildIndex(collection, clusters!, kmeansIterations!, rebuildGrowthRatio!)` uses the last two; the legacy `buildIndex(collection, clusters!)` equals `kmeansIterations=10, rebuildGrowthRatio=0.0`.
- Auto-rebuild policy: when a build succeeds with `rebuildGrowthRatio > 0`, it stores `h:{c}:m:ivfGrowth` (ratio), `m:ivfBuiltN` (record count at build), `m:ivfAdded` (initially `0`) and `m:ivfIter` (normalized iterations); afterwards each **new record** write (overwrites do not count; deletes do not decrement) increments `m:ivfAdded` after `ready` is written, and once `added >= builtN × ratio` (builtN > 0) it synchronously rebuilds with the current cluster count, stored iterations and the same ratio, then resets the baseline. If the rebuild fails (e.g. mixed dimensions slipped into the store), the old index is kept, the policy is cleared and the write still succeeds; empty-collection builds, rebuilds with `rebuildGrowthRatio <= 0`, and dimension invalidation clear the policy.
- Priority: `nprobeRatio > 0` overrides `nprobe`; `exact=true`, non-empty `filters`, and named-vector fields do not use IVF probing parameters.

## Measured recall

Measured results after the recall hardening (`VectorQuery.nprobe` configurable, exact scoring for queries with `filters`, exact fallback on centroid / dimension / write-order anomalies). Method: on the same collection, run `searchDense` before building any index to get the exact brute-force top-10 baseline, then build the IVF index and run the same queries; `recall@10` is the ID overlap rate (`recall@1` is the top-1 agreement rate; limit=10). The benchmark lives in `src/IvfRecall_test.cj` and is skipped by default.

| Scenario | n / dim | clusters k | nprobe | recall@10 | recall@1 |
|---|---|---|---|---|---|
| Query with `filters` (exact scoring, no IVF) | any | any | any | **1.000** (same result set as brute-force filtering) | 1.000 |
| BGE-M3 real vectors, defaults | 800 / 1024 | 28 (√n) | 8 | 0.747 | 0.740 |
| BGE-M3 real vectors | 800 / 1024 | 28 | 16 | 0.924 | 0.940 |
| BGE-M3 real vectors | 800 / 1024 | 28 | 32 (all clusters) | 1.000 | 1.000 |
| BGE-M3 real vectors | 800 / 1024 | 16 | 8 | 0.877 | 0.900 |
| BGE-M3 real vectors | 800 / 1024 | 16 | 16 | 1.000 | 1.000 |
| Synthetic clustered (128 latent clusters) | 2000 / 128 | 44 (√n) | 8 (default) | 0.994 | 1.000 |
| Synthetic clustered | 2000 / 128 | 44 | 32 | 1.000 | 1.000 |
| Synthetic uniform random (no structure, worst case) | 2000 / 128 | 44 (√n) | 8 (default) | 0.461 | 0.500 |
| Synthetic uniform random | 2000 / 128 | 44 | 16 | 0.672 | 0.690 |
| Synthetic uniform random | 2000 / 128 | 44 | 32 | 0.930 | 0.950 |
| Synthetic uniform random | 4000 / 128 | 63 (√n) | 8 (default) | 0.362 | 0.400 |
| Synthetic uniform random | 4000 / 128 | 63 | 32 | 0.820 | 0.860 |

- BGE-M3 data: 800 paragraphs from the fountain docs (truncated to 260 chars) as corpus and 100 queries sampled from `f_llm/eval/retrieval_queries.tsv`, limit=10; the data file is not committed.
- The default `nprobe=8` probes only `8/k` of the buckets, so recall drops as k grows (only 0.362 for 4000 uniform-random records under defaults); raising `nprobe` helps directly but candidate scoring grows linearly; for BGE-M3 with k=64, `nprobe=32` gives 0.965, and for uniform random with k=44, `nprobe=32` gives 0.930.
- Queries with `filters` skip IVF and score exactly the id set returned by the filter postings, so the result set matches brute-force filtering (ties may be ordered differently) regardless of `nprobe` or whether an index exists; when the filter matches almost everything the cost approaches a full scan.
- An unhealthy index still guarantees exact recall: missing / corrupted centroids fall back to a full scan; mixed-dimension builds are rejected; writing a record with a mismatched dimension invalidates the index (`indexClusters` returns 0); a write interrupted before `ready` is cleaned up by `recover`, never leaving a ready-but-unsearchable record.

Reproduce:

```bash
cd f_hydra
F_HYDRA_RECALL_BENCH=1 cjpm test --filter IvfRecall_test.testIvfRecallBenchmark --show-all-output
F_HYDRA_RECALL_EMBEDDINGS=/tmp/hydra_bge_bench.bin cjpm test --filter IvfRecall_test.testIvfRecallEmbeddings --show-all-output
```

`F_HYDRA_RECALL_EMBEDDINGS` points to a binary vector file (format documented at the top of `src/IvfRecall_test.cj`); the synthetic benchmark needs no external file.

## Versions

| Version | Content |
|---|---|
| v0.1 | collection/record, f_store persistence, brute-force dense |
| v0.2 | sparse inverted index + weight accumulation |
| v0.3 | colbert persistence + max-sim rerank |
| v0.3.1 | f32 binary + 64KB colbert sharding |
| v0.4 | IVF-Flat (k-means + nprobe + incremental bucketing) |
| v0.5 | two-phase write, crash recovery, TTL, export |
| v0.5.1 | filter index (kind / save_day / tags) |
| v0.6 | scheme C: multiple named dense vectors per record + saveTime ordering |
| v0.6.1 | configurable filter whitelist (`setFilterFields` / `rebuildFilterEntries`), meta keeps all filters |
| v0.6.2 | automatic rebuild on whitelist change (`applyFilterFields`), control-character separators, collection registry `hc:` |

---

## Other public API

The declarations below are not expanded above; they are grouped by module level and by type (members declared in `extend` blocks are listed under the extended type). See the corresponding files under `src/` for the full semantics.

- Module level: `FStoreVectorStore` (class), `SparseQuery` (class), `VectorCodec` (class), `VectorHit` (class), `VectorMath` (class), `VectorQuery` (class)
- `FStoreVectorStore`: `DEFAULT_FILTER_FIELDS` (let), `close` (func), `collections` (func), `idsFiltered` (func), `rebuildAllFilterEntries` (func), `storedFilterFields` (func)
- `SparseQuery`: `let tokens: HashMap<Int64, Float64>`
- `VectorCodec`: `decodeColbert` (func), `decodeDense` (func), `encodeColbert` (func), `encodeColbertParts` (func), `encodeDense` (func)
- `VectorHit`: `let score: Float64`
- `VectorMath`: `cosine` (func)
