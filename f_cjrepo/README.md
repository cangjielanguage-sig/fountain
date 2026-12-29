# f_cjrepo

仓颉中心仓协议实现（`fountain::f_cjrepo.base` / `.client` / `.server`）：制品索引与元数据模型、中心仓缓存布局、`/pkg` 与 `/index` HTTP 接口、`tar.gz` 制品包与 `sha256` 校验。协议以 cjpm 文档与源码为准。

## 依赖

| 模块 | 用途 |
|---|---|
| `f_base` | 基础工具与路径处理 |
| `f_toml` | 读取 `cangjie-repo.toml` 配置 |

## 包结构

| 包 | 内容 |
|---|---|
| `fountain::f_cjrepo.base` | `MetaData` / `ArtifactIndex` / `IndexDep` 与 JSON 互转；`RepositoryConfig`（默认读 `~/.cjpm/cangjie-repo.toml` 的 `[repository.cache] path` 与 `[repository.home] registry` / `token`）；缓存路径与协议编解码辅助（`encodeFrame` / `decodeFrame` / `encodePublishBody` / `extractCjp` / `sha256Hex` / `compactJson` 等） |
| `fountain::f_cjrepo.client` | `CentralRepoClient`：`updateIndex` / `indexText` / `download` / `publish`；`fromGlobalConfig()` 用全局配置构造 |
| `fountain::f_cjrepo.server` | `CentralRepoServer`：`/index`、`/pkg` HTTP 服务端；数据落盘到 `storageRoot` |

## 客户端

```cangjie
import fountain::f_cjrepo.base.*
import fountain::f_cjrepo.client.*

// 读 ~/.cjpm/cangjie-repo.toml；也可直接给 RepositoryConfig(cachePath, registry: ..., token: ...)
let client = CentralRepoClient.fromGlobalConfig()
let index = client.indexText("f_example", "acme")        // 本地不存在时先下载并缓存索引
let dir = client.download("f_example", "acme", "1.0.0")  // 校验 sha256 后解压到 source 目录
client.publish("f_example", "acme", metaBytes, tarballBytes)
```

- `updateIndex(name, org)` 下载 `GET <registry>/index/<first>/<second>/<name>[?organization=org]` 并写入本地索引缓存，返回路径；`indexText` 在本地不存在时先 `updateIndex`。
- `download(name, org, version)` 从索引中取出对应版本的 `sha256sum`，校验一致后按制品包 `tar.gz` 解压到本地 `source/<org>/<name>-<version>`，返回该目录；目录已存在直接复用。
- `publish(name, org, metaBytes, tarballBytes)` 以两段帧（元数据 + 制品包）`POST <registry>/pkg/<name>[?organization=org]`，请求头 `Authorization: <token>`。

## 服务端

```cangjie
import fountain::f_cjrepo.server.*

let server = CentralRepoServer("/data/cjrepo", token: "secret", host: "127.0.0.1", port: 0)
// server.port 取实际监听端口（port: 0 由系统分配）
// 在后台线程调用 server.serve()；结束时 server.close()
```

| 接口 | 说明 |
|---|---|
| `GET /index/<first>/<second>/<name>[?organization=org]` | 返回该模块的制品索引文本（每行一个 JSON 对象）；不存在返回 404 |
| `GET /pkg/<name>/<version>[?organization=org]` | 返回 `.cjp` 制品包；不存在返回 404 |
| `POST /pkg/<name>[?organization=org]` | 上传制品：`token` 非空时校验 `Authorization`（不匹配 401）；body 依次为元数据帧与 tarball 帧，校验元数据 `name` / `organization` 与请求一致，版本已存在返回 409；成功写入制品与索引行并返回 200 `ok` |

## 已知边界

- 制品包 `.cjp` 为 `tar.gz`，内部需含与包同名的 `<name>-<version>` 目录；解压按 `extractCjp` 的同名目录布局。
- 只提供索引查询与制品下载/上传，不提供删除或 yank 接口。

---

## 其他公开 API

以下声明未在上文展开，按「模块级 / 类型」分组列出（`extend` 里的成员归到被扩展的类型）；完整语义见 `src/` 下对应文件。

- 模块级：`CjRepoException`（class）、`public let INDEX_VERSION_BYTE: UInt8 = 1`、`META_DATA_VERSION_BYTE`（let）、`public let TARBALL_VERSION_BYTE: UInt8 = 1`、`artifactSourceDir`（func）、`gitStorageDir`（func）、`indexPath`（func）、`localRepoDir`（func）、`normalizedRegistry`（func）、`orgDirName`（func）、`public func registryHash(registry: String): String`、`sourceRootDir`（func）、`validateArtifactName`（func）、`validateVersion`（func）
- `ArtifactIndex`：`var cjcVersion: String =`、`var dependencies: ArrayList<IndexDep> = ArrayList<IndexDep>()`、`var indexVersion: UInt8 = INDEX_VERSION_BYTE`、`var scriptDependencies: ArrayList<IndexDep> = ArrayList<IndexDep>()`、`var testDependencies: ArrayList<IndexDep> = ArrayList<IndexDep>()`、`var yanked: Bool = false`
- `IndexDep`：`var depType: ?String`、`var outputType: ?String`、`var requirement: String`、`var target: ?String`
- `MetaData`：`var artifactType: String =`、`var authors: ArrayList<String> = ArrayList<String>()`、`var category: ArrayList<String> = ArrayList<String>()`、`var cjcVersion: String =`、`var description: String =`、`var documentation: String =`、`var executable: Bool = false`、`var homepage: String =`、`var license: ArrayList<String> = ArrayList<String>()`、`var metaVersion: UInt8 = META_DATA_VERSION_BYTE`、`var tag: ArrayList<String> = ArrayList<String>()`
