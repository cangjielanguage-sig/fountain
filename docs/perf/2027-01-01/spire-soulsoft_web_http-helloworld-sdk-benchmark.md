# Spire soulsoft_web_http `GET /helloworld` 性能测试报告（2027-01-01）

## 1. 测试目标与环境

按要求在 WSL Ubuntu 24.04 中测试 `/mnt/d/docs/work/cangjie/projects/spire/soulsoft_web_http` 的 `GET /helloworld` 性能，并发级别为 1、2、4、8、16、32、64、128，分别使用最新版官方 SDK 与 cjcj SDK，串行执行。

`soulsoft_web_http` 本身是 HTTP 抽象库（README 明确说明其不直接用于应用程序），实际可运行服务由 Spire 最小的必需 Web 核心模块组成：`soulsoft_web_http` + `soulsoft_web_routing` + `soulsoft_web_hosting`，以及注入/配置/日志等基础模块，**不引入 `soulsoft_web_mvc`**。测试应用代码位于临时目录 `/mnt/d/tmp/spire-http-perf-20261231`，核心代码如下：

```cangjie
let builder = WebHost.createBuilder(args)
builder.configuration["HTTP_PORTS"] = "8089"
builder.services.addRouting()
let host = builder.build()
let app: ApplicationBuilder = host
app.useRouting()
let routes: EndpointRouteBuilder = host
routes.mapGet("/helloworld") { ctx =>
    ctx.response.contentType = "text/plain"
    ctx.response.write("helloworld")
}
host.run()
```

- Spire 源码：`D:/docs/work/cangjie/projects/spire` 当前 `main`，HEAD `42e8b53f`，仓库保持干净；测试使用其临时源码副本 `/mnt/d/tmp/spire-http-perf-20261231/src`（复制 `soulsoft_*` 模块并移除 `unittests` 目录），未修改 Spire 仓库。
- 操作系统：WSL2 Ubuntu 24.04，Intel Core Ultra 7 155H（22 vCPU），15 GiB RAM。
- 官方 SDK：`Cangjie Compiler: 1.3.0-alpha.20261231001009 (cjnative)`，`cjpm 1.3.0-alpha.17`。
- cjcj SDK：`Cangjie Compiler: 0.0.9 (cjcj)`，`cjpm 1.3.0-alpha.08`。
- 编译：沿用 Spire 各模块 `cjpm.toml` 默认编译选项（`-Woff unused --diagnostic-format=noColor -Woff deprecated -ldl`），未额外追加 `-O2`；应用清单与 Spire 模块相同。cjcj 0.0.9 直接编译未修改的 Spire 源码成功，无需 0.0.8 时期的 dynamic 化、删除 `-lcangjie-dynamicLoader-opensslFFI` 或删除单元测试等适配。
- 运行时统一参数：`cjHeapSize=8GB`、`cjSoftMaxHeapSize=8GB`。
- 压测工具：`wrk 4.1.0`，参数为 `-t<min(N,8)> -c<N> -d10s --timeout 10s --latency -H "Accept: text/plain"`，目标 `http://127.0.0.1:8089/helloworld`；每档 2s 预热 + 3 轮 × 10s 取中位数；正式档位前额外执行一次 `-t8 -c16 -d10s` 全局预热。
- 验证：每轮压测前 `curl` 验证返回 `HTTP/1.1 200 OK`、`content-type: text/plain`、响应体 `helloworld`（响应使用 chunked 编码）；全部档位 `non-2xx = 0`。部分轮次 `wrk` 统计到与并发数相近的收尾阶段 `timeout`（`connect/read/write` 均为 0），与此前 fdemo/Spire 测试现象一致。

## 2. 测试结果

### 2.1 官方 SDK

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 10,154 | 9,964–11,349 | 0.084 | 0.315 | 1.01 |
| 2 | 20,423 | 20,374–20,494 | 0.085 | 0.314 | 1.97 |
| 4 | 29,779 | 28,976–32,006 | 0.116 | 0.435 | 3.56 |
| 8 | 39,978 | 39,891–44,067 | 0.178 | 0.552 | 7.24 |
| 16 | 63,630 | 63,539–71,502 | 0.216 | 0.880 | 9.81 |
| 32 | 86,418 | 85,708–90,446 | 0.302 | 1.400 | 11.71 |
| 64 | 101,037 | 98,032–117,426 | 0.517 | 3.060 | 13.14 |
| 128 | 109,584 | 109,157–120,432 | 1.070 | 6.070 | 13.93 |

### 2.2 cjcj SDK（0.0.9）

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 14,174 | 14,069–15,635 | 0.061 | 0.239 | 0.79 |
| 2 | 26,848 | 26,524–29,244 | 0.064 | 0.260 | 1.42 |
| 4 | 34,542 | 31,195–34,807 | 0.087 | 9.890 | 2.15 |
| 8 | 58,385 | 57,046–61,995 | 0.130 | 0.380 | 4.74 |
| 16 | 111,585 | 111,021–121,248 | 0.121 | 0.460 | 8.47 |
| 32 | 155,791 | 151,353–172,438 | 0.166 | 2.180 | 9.74 |
| 64 | 200,859 | 200,082–219,121 | 0.239 | 3.370 | 11.23 |
| 128 | 248,732 | 247,412–277,123 | 0.363 | 4.310 | 12.70 |

## 3. 结果对比与分析

| 并发 | cjcj / 官方 RPS | 官方 p99 ms | cjcj p99 ms | 官方 CPU 核 | cjcj CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 1.40× | 0.315 | 0.239 | 1.01 | 0.79 |
| 2 | 1.31× | 0.314 | 0.260 | 1.97 | 1.42 |
| 4 | 1.16× | 0.435 | 9.890 | 3.56 | 2.15 |
| 8 | 1.46× | 0.552 | 0.380 | 7.24 | 4.74 |
| 16 | 1.75× | 0.880 | 0.460 | 9.81 | 8.47 |
| 32 | 1.80× | 1.400 | 2.180 | 11.71 | 9.74 |
| 64 | 1.99× | 3.060 | 3.370 | 13.14 | 11.23 |
| 128 | 2.27× | 6.070 | 4.310 | 13.93 | 12.70 |

- cjcj 0.0.9 各档中位 RPS 为官方 SDK 的 1.16×–2.27×；128 并发达到 248,732 RPS（官方 109,584 RPS），官方 p99 随并发上升至 6.07ms，cjcj 128 并发 p99 为 4.31ms。
- cjcj 在 4 并发档出现一次数毫秒级长尾（p99 9.89ms，p50 仅 0.087ms），8 并发档 p99 已回到 0.38ms；16 并发及以上 p99 为 0.46–4.31ms，未出现 0.0.8 时期约 80–100ms 的周期性 GC 停顿。
- cjcj 低并发时服务端 CPU 核数低于官方（例如 1 并发 0.79 vs 1.01 核），但高并发下吞吐更高；官方 128 并发约 13.9 核、cjcj 约 12.7 核。
- 与 2026-12-28 的 Spire MVC 最小应用官方结果（默认编译选项，128 并发 53,319 RPS、p99 23.39ms）相比，本次 `soulsoft_web_http` 最小 `mapGet` 应用官方 128 并发为 109,584 RPS（约 2.06×），符合其绕过 MVC 控制器/参数绑定层后的预期；cjcj 0.0.9 在本次最小 `web_http` 应用上可完整运行并显著领先。

## 4. 产物与清理

- 原始 wrk 结果、CPU 采样与服务端输出位于 `/mnt/d/tmp/spire-http-perf-20261231/results`，汇总见同目录 `summary.json`。
- Spire 源码仓库与 fountain 仓库测试期间均未修改；fountain 仓库仅新增本报告。
