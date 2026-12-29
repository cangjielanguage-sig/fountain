# f_cjrepo

Implementation of the Cangjie central repository protocol (`fountain::f_cjrepo.base` / `.client` / `.server`): artifact index/metadata models, local cache layout, `/pkg` and `/index` HTTP endpoints, `tar.gz` artifacts and `sha256` checks, following the cjpm documentation and source.

## Dependencies

| Module | Purpose |
|---|---|
| `f_base` | Basic utilities and path handling |
| `f_toml` | Reading `cangjie-repo.toml` configuration |

## Packages

| Package | Contents |
|---|---|
| `fountain::f_cjrepo.base` | `MetaData` / `ArtifactIndex` / `IndexDep` with JSON conversion; `RepositoryConfig` (reads `[repository.cache] path` and `[repository.home] registry` / `token` from `~/.cjpm/cangjie-repo.toml` by default); cache layout and protocol helpers (`encodeFrame` / `decodeFrame` / `encodePublishBody` / `extractCjp` / `sha256Hex` / `compactJson`, etc.) |
| `fountain::f_cjrepo.client` | `CentralRepoClient`: `updateIndex` / `indexText` / `download` / `publish`; `fromGlobalConfig()` builds one from the global config |
| `fountain::f_cjrepo.server` | `CentralRepoServer`: `/index` and `/pkg` HTTP server; data is stored under `storageRoot` |

## Client

```cangjie
import fountain::f_cjrepo.base.*
import fountain::f_cjrepo.client.*

// reads ~/.cjpm/cangjie-repo.toml; or pass RepositoryConfig(cachePath, registry: ..., token: ...) directly
let client = CentralRepoClient.fromGlobalConfig()
let index = client.indexText("f_example", "acme")        // downloads and caches the index when absent locally
let dir = client.download("f_example", "acme", "1.0.0")  // verifies sha256, then extracts into the source directory
client.publish("f_example", "acme", metaBytes, tarballBytes)
```

- `updateIndex(name, org)` downloads `GET <registry>/index/<first>/<second>/<name>[?organization=org]` and writes the local index cache, returning its path; `indexText` calls `updateIndex` first when the file is absent locally.
- `download(name, org, version)` looks up the version's `sha256sum` in the index, verifies it, then extracts the `tar.gz` artifact into `source/<org>/<name>-<version>` and returns that directory; an existing directory is reused.
- `publish(name, org, metaBytes, tarballBytes)` `POST`s two frames (metadata + tarball) to `<registry>/pkg/<name>[?organization=org]` with header `Authorization: <token>`.

## Server

```cangjie
import fountain::f_cjrepo.server.*

let server = CentralRepoServer("/data/cjrepo", token: "secret", host: "127.0.0.1", port: 0)
// server.port is the actual listening port (port: 0 lets the OS choose)
// call server.serve() on a background thread; call server.close() when done
```

| Endpoint | Behaviour |
|---|---|
| `GET /index/<first>/<second>/<name>[?organization=org]` | Returns the module's artifact index text (one JSON object per line); 404 when absent |
| `GET /pkg/<name>/<version>[?organization=org]` | Returns the `.cjp` artifact; 404 when absent |
| `POST /pkg/<name>[?organization=org]` | Uploads an artifact: when `token` is non-empty the `Authorization` header must match (401 otherwise); the body is a metadata frame followed by a tarball frame; metadata `name` / `organization` must match the request, an existing version returns 409; on success writes the artifact and index line and returns 200 `ok` |

## Known limits

- `.cjp` artifacts are `tar.gz` and must contain an inner `<name>-<version>` directory; extraction follows the same layout in `extractCjp`.
- Only index lookup and artifact download/upload are provided; there is no delete or yank endpoint.

---

## Other public API

The declarations below are not expanded above; they are grouped by module level and by type (members declared in `extend` blocks are listed under the extended type). See the corresponding files under `src/` for the full semantics.

- Module level: `CjRepoException` (class), `public let INDEX_VERSION_BYTE: UInt8 = 1`, `META_DATA_VERSION_BYTE` (let), `public let TARBALL_VERSION_BYTE: UInt8 = 1`, `artifactSourceDir` (func), `gitStorageDir` (func), `indexPath` (func), `localRepoDir` (func), `normalizedRegistry` (func), `orgDirName` (func), `public func registryHash(registry: String): String`, `sourceRootDir` (func), `validateArtifactName` (func), `validateVersion` (func)
- `ArtifactIndex`: `var cjcVersion: String =`, `var dependencies: ArrayList<IndexDep> = ArrayList<IndexDep>()`, `var indexVersion: UInt8 = INDEX_VERSION_BYTE`, `var scriptDependencies: ArrayList<IndexDep> = ArrayList<IndexDep>()`, `var testDependencies: ArrayList<IndexDep> = ArrayList<IndexDep>()`, `var yanked: Bool = false`
- `IndexDep`: `var depType: ?String`, `var outputType: ?String`, `var requirement: String`, `var target: ?String`
- `MetaData`: `var artifactType: String =`, `var authors: ArrayList<String> = ArrayList<String>()`, `var category: ArrayList<String> = ArrayList<String>()`, `var cjcVersion: String =`, `var description: String =`, `var documentation: String =`, `var executable: Bool = false`, `var homepage: String =`, `var license: ArrayList<String> = ArrayList<String>()`, `var metaVersion: UInt8 = META_DATA_VERSION_BYTE`, `var tag: ArrayList<String> = ArrayList<String>()`
