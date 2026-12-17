# fhydra

The JSON-RPC service for `f_hydra` (an executable with its own `main`; the HTTP layer uses `f_jsonrpc`).

## Build and run

```bash
cd fhydra
cjpm build

export hydra_dataPath=./data/fhydra     # data directory (default ./data/fhydra)
export hydra_secret=change-me           # shared secret; without it everything except health is rejected
export mvc_port=18081                   # HTTP port (f_mvc convention)
./target/release/bin/main
```

Running requires the dynamic libraries (`f_hydra` / `f_mvc` / `f_jsonrpc` etc.), so `LD_LIBRARY_PATH` must be set; see `scripts/e2e.sh` for a working example.

## Local mode and `cjLocalRegionMaxSize`

This module enables `--experimental --enable-local-mode` in `cjpm.toml`'s `compile-option`. **Only non-Copyable objects use local mode**: primitive types (`Int64`, `Bool`, `Float64`, `UInt8`, `Rune`, `Unit`, etc.) are not annotated `@ local!`; non-primitive objects such as `String`, `Array<T>`, `ArrayList`/`HashMap` and `StringBuilder` use `@ local!` / `@ local?` for function parameters, return types and local variables on localizable call chains, with `@ local!` at creation sites and release as one region at function return without entering the GC heap.

Implemented object-level changes:

- `HydraConfig.cj`, `HydraAuth.cj`: internal object parameters/returns/locals use `@ local!`; `filterFields` is an `exclave` directly returning local `Array<String>`, environment strings are copied into local values at the boundary, and single-append `StringBuilder` wrappers were removed; `HydraRpc.configure` copies a heap array only once at the external `FStoreVectorStore.applyFilterFields` boundary.
- `HydraRpc.cj`: internal local strings are localized; read-only `titleDense`/`contentDense` use `unsafeData()`; the unused private `hitsJson/jsonQuote` helpers were removed.
- Visibility/boundaries: production declarations default to `protected`; `@JsonRpc` registration requires `HydraRpc`, its RPC methods and `@DataAssist` DTOs (class plus no-arg constructor) to stay `public`; `@JsonRpc`/`@DataAssist` reflection entry points and external `f_hydra`/`f_mvc` calls keep heap parameters/returns as language/framework-required heap boundaries.

Escape boundaries: DTOs (`UpsertParam`/`HitsDto`/`RecordDto`) are created by `f_jsonrpc` reflection and returned to the framework, `FStoreVectorStore` state/vectors enter `f_hydra` heap structures, and request objects cross `f_mvc`/`f_hydra` boundaries; these cannot be `@ local!` and public APIs keep `@ ~local` signatures. Most memory of `hydra.*` requests lives in dependency GC/native heaps; `cjLocalRegionMaxSize` only needs to cover local scratch regions.

### `cjLocalRegionMaxSize`

- Meaning: upper bound for **all active local regions across all threads combined** (including nested calls); default `256MB`.
- Setting: set the environment variable before process start with an explicit unit (`KB` / `MB` / `GB`): `export cjLocalRegionMaxSize=64MB`.
- On overflow: allocating a local object throws `LocalRegionOutOfMemoryError`; leave headroom for large batch vector requests or high concurrency.
- Observability: `std.runtime.getAllocatedLocalObjectSize()` returns the active local-region footprint (it pauses Cangjie threads, so use it only for benchmarks/diagnostics); local objects are released when the function returns.

### Measurements and production recommendations (WSL Ubuntu 24.04 + Linux SDK 1.3.0-alpha.20261208001013)

Workload: `HydraConfig.filterFields` (`hydra_filterFields=kind,namespace,userId,category,tags`, returning a local `Array<String>` directly with each call wrapped in a helper so the local region is released on return; covering split/trim, local list and local array return; `-O2` test binary, `LocalModeBench_test`, 5000 iterations per thread; `—` means `LocalRegionOutOfMemoryError`):

| `cjLocalRegionMaxSize` | 1-thread QPS | 4-thread QPS | 16-thread QPS | Result |
| --- | --- | --- | --- | --- |
| 4KB | 454545 | — | — | 4/16-thread failure |
| 16KB | 500000 | 1176470 | — | 16-thread failure |
| 64KB | 454545 | 1052631 | 952380 | pass |
| 256KB | 454545 | 1176470 | 963855 | pass |
| 1MB | 454545 | 1000000 | 1000000 | pass |
| 16MB | 555555 | 1176470 | 963855 | pass |

Finding: peak active local size per config parse is about 1–4 KB (4KB fails at 4/16-way concurrency, 16KB fails at 16-way concurrency and 64KB passes); from 64KB upward 16-way throughput is ~950k–1,000k QPS and larger limits do not add throughput. Using `in-flight local formatting/config requests × 4 KB × 2 safety factor` plus request-chain headroom:

| Target throughput (JSON-RPC requests) | Recommended `cjLocalRegionMaxSize` |
| --- | --- |
| ≤ 10,000 QPS | 1MB |
| ≤ 100,000 QPS | 16MB |
| > 100,000 QPS or large batch vector requests | 64MB (default 256MB is also safe) |

Note: most memory of `hydra.*` requests lives in dependency GC/native heaps; control request size and concurrency as well. `cjLocalRegionMaxSize` only needs to cover local scratch regions.

## Protocol

| Item | Contract |
|---|---|
| Endpoint | `POST /rpc`, `POST /rpc/hydra` |
| Protocol | JSON-RPC 2.0 (batch and notifications supported) |
| Headers | `Content-Type: application/json`, `Accept: application/json` |
| Authentication | `X-Hydra-Key: $hydra_secret` (except `hydra.health`) |
| Parameters | Method parameters are a single object whose field name is always `param` |
| Vectors | `dense` array or `denseB64` (f32 little-endian Base64, preferred) |

The full interface is documented in [`doc/fhydra-jsonrpc-api.md`](doc/fhydra-jsonrpc-api.md).

## Methods (16)

`health` / `upsert` / `upsertBatch` / `get` / `remove` / `searchDense` / `searchSparse` /
`rerank` / `count` / `ids` / `buildIndex` / `indexClusters` / `recover` / `setTtl` / `ttl` /
`purgeExpired` / `export`

Notes:

- Composite results are always **objects**: `{"hits":[…]}` / `{found,id,payload,dense,titleDense,contentDense,tokenIds,weights,colbert,saveTime}` / `{ids:[…]}`;
- `upsert` accepts `dense` / `denseB64` plus the named vectors `titleDense` / `contentDense`, and passes `sparse` (`tokenIds` + `weights`) through;
- `ids` are ordered by `(saveTime, id)` ascending.

## Smoke tests and conformance

```bash
# Service self-check: health / auth / upsert(denseB64) / searchDense / get / ids / count
bash scripts/e2e.sh

# Remote conformance: start the service → run the full f_llm test suite → compare in-process f_hydra with remote fhydra
bash scripts/conformance.sh
```

`conformance.sh` requires `cjpm build` first (both f_hydra and this module); success prints `CONFORMANCE_OK`.

## Relationship with f_llm

f_llm uses this service through `llm_memoryStore=fhydra`:

```cj
Config.set<String>([
    ('llm_memoryStore', 'fhydra'),
    ('llm_hydraUrl', 'http://127.0.0.1:18081/rpc'),
    ('llm_hydraSecret', 'change-me')
])
```

In-process the default is `f_hydra` (`llm_hydraPath`); both share the same store / knowledge implementation and differ only in the transport.

---

## Other public API

The declarations below are not expanded above; they are grouped by module level and by type (members declared in `extend` blocks are listed under the extended type). See the corresponding files under `src/` for the full semantics.

- Module level: `public class BuildIndexParam`, `public class CollectionParam`, `public class ExportParam`, `public class GetParam`, `public class HitDto`, `public class HitsDto`, `HydraAuth` (class), `public class HydraRpc`, `public class IdsDto`, `public class IdsParam`, `public class RecordDto`, `public class RemoveParam`, `public class RerankParam`, `public class SearchParam`, `public class SparseParam`, `public class TtlParam`, `public class UpsertParam`
- `BuildIndexParam`: `var clusters: Int64 = 0`, `var collection: String =`
- `CollectionParam`: `var collection: String =`
- `ExportParam`: `var collection: String =`, `var targetCollection: String =`
- `GetParam`: `var collection: String =`
- `HitDto`: `var score: Float64 = 0.0`
- `HydraAuth`: `require` (func)
- `HydraRpc`: `configure` (func)
- `IdsParam`: `var collection: String =`, `filters` (var), `var limit: Int64 = 100`, `var offset: Int64 = 0`
- `RemoveParam`: `var collection: String =`
- `RerankParam`: `var collection: String =`
- `SearchParam`: `var collection: String =`, `field` (var), `var kind: String =`, `var limit: Int64 = 10`, `var saveDay: String =`, `var tags: String =`
- `SparseParam`: `var collection: String =`, `var kind: String =`, `var limit: Int64 = 10`, `var saveDay: String =`, `var tags: String =`
- `TtlParam`: `var collection: String =`, `var seconds: Int64 = 0`
- `UpsertParam`: `var collection: String =`, `var kind: String =`, `var saveDay: String =`, `var tags: String =`
