# fhydra

`f_hydra` 的 JSON-RPC 服务（可执行文件，自带 `main`，HTTP 层用 `f_jsonrpc`）。

## 构建与运行

```bash
cd fhydra
cjpm build

export hydra_dataPath=./data/fhydra     # 数据目录（默认 ./data/fhydra）
export hydra_secret=change-me           # 共享密钥；未配置时除 health 外全部拒绝
export mvc_port=18081                   # HTTP 端口（f_mvc 约定）
./target/release/bin/main
```

运行依赖动态库（`f_hydra` / `f_mvc` / `f_jsonrpc` 等），需要设置 `LD_LIBRARY_PATH`；
可直接参考 `scripts/e2e.sh` 的写法。

## local mode 与 `cjLocalRegionMaxSize`

本模块在 `cjpm.toml` 的 `compile-option` 中开启 `--experimental --enable-local-mode`。**只对非 Copyable 对象使用 local mode**：`Int64`、`Bool`、`Float64`、`UInt8`、`Rune`、`Unit` 等基本类型不标注 `@ local!`；`String`、`Array<T>`、`ArrayList`/`HashMap`、`StringBuilder` 等非基本对象在可本地化调用链中的形参、返回类型与局部变量使用 `@ local!` / `@ local?`，创建点使用 `@ local!`，随函数返回整块释放，不进入 GC 堆。

已落地的对象级改造：

- `HydraConfig.cj`、`HydraAuth.cj`：内部对象参数/返回/局部变量使用 `@ local!`；`filterFields` 为 `exclave` 直接返回 local `Array<String>`，环境变量字符串在边界构造 local 副本，去掉单次 append 的 `StringBuilder`；`HydraRpc.configure` 只在交给外部 `FStoreVectorStore.applyFilterFields` 时单点复制堆数组。
- `HydraRpc.cj`：内部局部字符串按 local 处理，`titleDense`/`contentDense` 只读数组改用 `unsafeData()`；原未使用的私有 `hitsJson/jsonQuote` 已删除。
- 可见性/边界：生产代码默认改为 `protected`；`@JsonRpc` 注册要求 `HydraRpc` 及其 RPC 方法与 `@DataAssist` DTO（类与无参构造）保持 `public`，`@JsonRpc`/`@DataAssist` 反射入口与外部 `f_hydra`/`f_mvc` 调用保持堆参数/堆返回（语言/框架强制的堆边界）。

逃逸边界：`UpsertParam`/`HitsDto`/`RecordDto` 等 DTO 由 `f_jsonrpc` 反射创建并返回框架、`FStoreVectorStore` 的状态与向量写入 `f_hydra` 的堆结构、请求对象跨越 `f_mvc`/`f_hydra` 边界，不能标 `@ local!`；这些公开 API 保持 `@ ~local` 签名。`hydra.*` 请求的主体分配在依赖库堆/native 堆，`cjLocalRegionMaxSize` 只需覆盖模块内 local 临时区。

### `cjLocalRegionMaxSize`

- 含义：**所有线程当前活跃 local region（含嵌套调用各层）合计**的内存上限，默认 `256MB`。
- 设置：进程启动前用环境变量配置，必须带单位（`KB` / `MB` / `GB`）：`export cjLocalRegionMaxSize=64MB`。
- 超限：创建 local 对象时抛 `LocalRegionOutOfMemoryError`；大向量批量请求或高并发时需留足余量。
- 观测：`std.runtime.getAllocatedLocalObjectSize()` 返回当前活跃 local region 占用字节数（会暂停所有仓颉线程，只适合基准/诊断）；local 对象在函数返回时释放。

### 实测与生产建议（WSL Ubuntu 24.04 + Linux SDK 1.3.0-alpha.20261208001013）

负载：`HydraConfig.filterFields`（`hydra_filterFields=kind,namespace,userId,category,tags`，直接返回 local `Array<String>`，每次调用包在 helper 内使局部区随返回释放；覆盖 split/trim、local 列表与 local 数组返回；`-O2` 测试二进制，`LocalModeBench_test`，每档 5000 次/线程；`—` 表示触发 `LocalRegionOutOfMemoryError`）：

| `cjLocalRegionMaxSize` | 1 线程 QPS | 4 线程 QPS | 16 线程 QPS | 结果 |
| --- | --- | --- | --- | --- |
| 4KB | 454545 | — | — | 4/16 线程失败 |
| 16KB | 500000 | 1176470 | — | 16 线程失败 |
| 64KB | 454545 | 1052631 | 952380 | 通过 |
| 256KB | 454545 | 1176470 | 963855 | 通过 |
| 1MB | 454545 | 1000000 | 1000000 | 通过 |
| 16MB | 555555 | 1176470 | 963855 | 通过 |

实测结论：单次配置解析的活跃 local 峰值约 1–4 KB（4KB 在 4/16 并发失败、16KB 在 16 并发失败、64KB 通过）；16 并发下 64KB 起约 95–100 万 QPS，继续放大上限不再提升吞吐。按「同时在途的本地格式化/配置请求数 × 4 KB × 2 倍安全系数」估算，并为完整请求链路预留余量：

| 目标吞吐量（JSON-RPC 请求） | 建议 `cjLocalRegionMaxSize` |
| --- | --- |
| ≤ 10,000 QPS | 1MB |
| ≤ 100,000 QPS | 16MB |
| > 100,000 QPS 或大向量批量请求 | 64MB（默认 256MB 同样安全） |

说明：`hydra.*` 请求的主要内存占用在依赖库 GC/native 堆，若需降低整体峰值需同时控制请求体大小与并发；`cjLocalRegionMaxSize` 只需覆盖 local 临时区。

## 协议

| 项 | 约定 |
|---|---|
| 端点 | `POST /rpc`、`POST /rpc/hydra` |
| 协议 | JSON-RPC 2.0（支持批量与通知） |
| 头 | `Content-Type: application/json`、`Accept: application/json` |
| 鉴权 | `X-Hydra-Key: $hydra_secret`（`hydra.health` 除外） |
| 参数 | 方法参数是单个对象，字段名固定为 `param` |
| 向量 | `dense` 数组或 `denseB64`（f32 小端 Base64，优先） |

完整接口见 [`doc/fhydra-jsonrpc-api.md`](doc/fhydra-jsonrpc-api.md)。

## 方法（16）

`health` / `upsert` / `upsertBatch` / `get` / `remove` / `searchDense` / `searchSparse` /
`rerank` / `count` / `ids` / `buildIndex` / `indexClusters` / `recover` / `setTtl` / `ttl` /
`purgeExpired` / `export`

说明：

- 复合结果均为**对象**：`{"hits":[…]}`、`{found,id,payload,dense,titleDense,contentDense,tokenIds,weights,colbert,saveTime}`、`{ids:[…]}`；
- `upsert` 接受 `dense`/`denseB64` 与命名向量 `titleDense`/`contentDense`，并透传 `sparse`（`tokenIds`+`weights`）；
- `ids` 按 `(saveTime, id)` 升序。

## 冒烟与 conformance

```bash
# 服务自检：health / 鉴权 / upsert(denseB64) / searchDense / get / ids / count
bash scripts/e2e.sh

# 远程 conformance：起服务 → 跑 f_llm 全量测试 → 对照「进程内 f_hydra」与「远程 fhydra」
bash scripts/conformance.sh
```

`conformance.sh` 需要先 `cjpm build`（f_hydra 与本模块）；目标输出 `CONFORMANCE_OK`。

## 与 f_llm 的关系

f_llm 通过 `llm_memoryStore=fhydra` 使用本服务：

```cj
Config.set<String>([
    ('llm_memoryStore', 'fhydra'),
    ('llm_hydraUrl', 'http://127.0.0.1:18081/rpc'),
    ('llm_hydraSecret', 'change-me')
])
```

进程内默认是 `f_hydra`（`llm_hydraPath`），两者共用同一份仓库/知识实现，只换传输层。

---

## 其他公开 API

以下声明未在上文展开，按「模块级 / 类型」分组列出（`extend` 里的成员归到被扩展的类型）；完整语义见 `src/` 下对应文件。

- 模块级：`public class BuildIndexParam`、`public class CollectionParam`、`public class ExportParam`、`public class GetParam`、`public class HitDto`、`public class HitsDto`、`HydraAuth`（class）、`public class HydraRpc`、`public class IdsDto`、`public class IdsParam`、`public class RecordDto`、`public class RemoveParam`、`public class RerankParam`、`public class SearchParam`、`public class SparseParam`、`public class TtlParam`、`public class UpsertParam`
- `BuildIndexParam`：`var clusters: Int64 = 0`、`var collection: String =`
- `CollectionParam`：`var collection: String =`
- `ExportParam`：`var collection: String =`、`var targetCollection: String =`
- `GetParam`：`var collection: String =`
- `HitDto`：`var score: Float64 = 0.0`
- `HydraAuth`：`require`（func）
- `HydraRpc`：`configure`（func）
- `IdsParam`：`var collection: String =`、`filters`（var）、`var limit: Int64 = 100`、`var offset: Int64 = 0`
- `RemoveParam`：`var collection: String =`
- `RerankParam`：`var collection: String =`
- `SearchParam`：`var collection: String =`、`field`（var）、`var kind: String =`、`var limit: Int64 = 10`、`var saveDay: String =`、`var tags: String =`
- `SparseParam`：`var collection: String =`、`var kind: String =`、`var limit: Int64 = 10`、`var saveDay: String =`、`var tags: String =`
- `TtlParam`：`var collection: String =`、`var seconds: Int64 = 0`
- `UpsertParam`：`var collection: String =`、`var kind: String =`、`var saveDay: String =`、`var tags: String =`
