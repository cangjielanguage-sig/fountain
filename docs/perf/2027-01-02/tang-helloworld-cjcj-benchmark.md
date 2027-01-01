# tang 2.1.1 `GET /helloworld` 性能测试报告（2027-01-02，cjcj 0.0.9，`-O2 --lto=full --dy-std`）

## 1. 测试目标与环境

测试仓颉中心仓模块 [`tang`](https://pkg.cangjie-lang.cn/package/tang)（`https://pkg.cangjie-lang.cn/package/tang`，最新版本 2.1.1）的最小应用 `GET /helloworld` 性能，并发级别为 1、2、4、8、16、32、64、128，按要求仅使用 cjcj 0.0.9 测试，不测官方 SDK。

最小项目位于 `D:/docs/work/cangjie/projects/tang_perf`（`cjpm.toml`、`src/main.cj`、`README.md`），仅有一个路由、不挂任何中间件：

```cangjie
package tang_perf

import tang.*

main() {
    let app = Tang()
    app.get("/helloworld", { ctx => ctx.writeString("helloworld") })
    app.listen(8080u16)
}
```

- `cjpm.toml` 依赖 `"tang" = "2.1.1"`（来源为仓颉中心仓 registry），`cjpm.lock` 解析到的传递依赖为 `ystyle::tachyon 0.2.1`、`opencj::multipart 0.1.3`、`cjpminfo 1.2.1`；tang 核心零 stdx，未配置 `bin-dependencies` 的 stdx 路径。
- 运行环境：WSL2 Ubuntu 24.04，Intel Core Ultra 7 155H（22 vCPU），15 GiB RAM。
- 工具链：cjcj `Cangjie Compiler: 0.0.9 (cjcj)`，cjcj 自带 `cjpm 1.3.0-alpha.08`；`cjpm update` 从中心仓拉取依赖（使用本机 `~/.cjpm/cangjie-repo.toml` 配置的中心仓地址与 token）。
- 编译参数：`-O2 --lto=full --dy-std -Woff unused`，同时写入 `[package]` 与 `[target.x86_64-unknown-linux-gnu]` 的 `compile-option` 与 `override-compile-option`，使入口模块 `tang_perf` 与依赖模块（`tang`、`tachyon` 等）均以该参数编译；`cjpm build -j 1`，构建期堆参数 `cjHeapSize=16GB`、`cjSoftMaxHeapSize=16GB`、`cjGCThreshold=8GB`、`cjGCInterval=60s`、`cjBackupGCInterval=600s`。编译期仅有重复 `--lto` 的告警（最后一次生效，仍为 `--lto=full`）与 tachyon 源码注释中的非常规字符告警。产物 `target/release/bin/main`。
- 运行时参数：`cjHeapSize=8GB`、`cjSoftMaxHeapSize=8GB`，`LD_LIBRARY_PATH` 含 `CANGJIE_STDX_DYNAMIC_PATH`、`$CANGJIE_HOME/runtime/lib/linux_x86_64_cjnative`、`$CANGJIE_HOME/tools/lib`、`/usr/local/openssl-3.3.2/lib`。
- 压测工具：`wrk 4.1.0`，`-t<min(N,8)> -c<N> -d10s --timeout 10s --latency -H "Accept: text/plain" -H "Content-Type: application/x-www-form-urlencoded"`，目标 `http://127.0.0.1:8080/helloworld`；每档 2s 预热 + 3 轮 × 10s 取中位数，正式档位前额外执行一次 `-t8 -c16 -d10s` 全局预热。“并发 N”指 wrk 连接数 `-c N`，wrk 线程数为 `min(N, 8)`（与既有报告口径一致）。
- 验证：响应为 `HTTP/1.1 200 OK`、`Server: tang`、`Content-Type: text/plain; charset=utf-8`、`Content-Length: 10`、响应体 `helloworld`；全部档位 `non-2xx = 0`，本轮全部 wrk 输出无 `Socket errors` 行；服务端 stdout 全程为空（tang 默认不打印请求日志，启动 banner/路由打印被缓冲，未出现在文件中）。

## 2. 测试结果（cjcj 0.0.9，`-O2 --lto=full --dy-std`）

| 并发 | RPS（中位） | RPS 范围 | avg ms | p50 ms | p99 ms | max ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 21,680 | 21,605–21,943 | 0.048 | 0.040 | 0.146 | 2.31 | 0.63 |
| 2 | 41,154 | 40,719–41,702 | 0.066 | 0.044 | 0.163 | 10.18 | 1.05 |
| 4 | 43,541 | 43,058–44,450 | 1.370 | 0.051 | 9.570 | 15.39 | 1.29 |
| 8 | 78,224 | 78,080–79,228 | 0.850 | 0.085 | 9.790 | 17.60 | 2.70 |
| 16 | 169,038 | 168,727–169,733 | 0.221 | 0.079 | 5.440 | 15.47 | 5.06 |
| 32 | 356,022 | 350,535–360,487 | 0.228 | 0.071 | 5.430 | 15.10 | 8.05 |
| 64 | 534,648 | 513,543–545,258 | 0.179 | 0.092 | 2.220 | 13.29 | 9.02 |
| 128 | 642,542 | 614,828–652,893 | 0.252 | 0.134 | 1.860 | 13.81 | 9.76 |

## 3. 对比与分析

### 3.1 随并发扩展

- 中位 RPS 从 1 并发 21,680 增长到 128 并发 642,542，为 29.6 倍；相邻档位倍率依次为 1.90×（1→2）、1.06×（2→4）、1.80×（4→8）、2.16×（8→16）、2.11×（16→32）、1.50×（32→64）、1.20×（64→128）。
- 服务端 CPU 从 1 并发 0.63 核增长到 128 并发 9.76 核；64/128 并发时 CPU 稳定在约 9–10 核，低于 22 vCPU 上限，128 并发 RPS 范围已收窄到 614,828–652,893，64→128 仅提升 1.20×，开始接近该配置下的吞吐上限。
- 4/8 并发出现明显长尾：中位 p50 仅 0.051/0.085 ms，但 p99 达 9.570/9.790 ms、avg 被抬高到 1.370/0.850 ms，CPU 仅 1.29/2.70 核，吞吐也几乎停滞（2→4 仅 1.06×）。16 并发起 p99 回落到 5.440 ms 并继续降至 128 并发的 1.860 ms。
- 该长尾形态与同机既有 cjcj 0.0.9 测试一致（`f_mvc_nolog` 4/8 并发 p99 9.650/8.360 ms、`soulsoft_web_http` 4 并发 p99 9.620 ms），更可能是 cjcj 0.0.9 运行时/GC 层面的停顿而非 tang 独有；本轮未做剖析，此结论仅作关联判断，未经单独验证。
- 全程 RSS 从启动后（`VmRSS`/`VmHWM`）14,880 kB 升至全档压测结束后 387,552 kB，期间无崩溃、无错误响应；单次运行不足以判断内存是否收敛。

### 3.2 与同机既有 cjcj 0.0.9 报告对比（并发 RPS，中位）

| 并发 | tang 2.1.1 | f_mvc_nolog | f_mvc（日志 ON） | soulsoft_web_http |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 21,680 | 14,807 | 15,574 | 15,431 |
| 2 | 41,154 | 29,286 | 30,204 | 30,716 |
| 4 | 43,541 | 36,567 | 36,158 | 33,575 |
| 8 | 78,224 | 69,104 | 67,381 | 62,320 |
| 16 | 169,038 | 128,468 | 132,115 | 124,386 |
| 32 | 356,022 | 249,834 | 208,522 | 197,534 |
| 64 | 534,648 | 363,551 | 273,792 | 270,550 |
| 128 | 642,542 | 453,672 | 319,738 | 311,809 |

- 相对 `f_mvc_nolog` 各档为 1.13×–1.47×（128 并发 1.42×）；相对 `f_mvc`（日志 ON）为 1.16×–2.01×；相对 `soulsoft_web_http` 为 1.26×–2.06×（128 并发 2.06×）。
- 四份报告来自不同日期、不同项目，仅机器与压测脚本口径相同（同为 WSL2 Ubuntu 24.04、同机 wrk 4.1.0、O2/LTO 编译、cjcj 0.0.9），且测试期间宿主存在其他负载，数据仅作量级参考，不是严格同轮 A/B。
- tang 官方仓库 `docs/advanced/performance.md` 声称 tachyon 后端 `/hello` 在 128 连接、20s 两轮下为 537,095 / 522,024 QPS（作者机器，应用代码相同但 SDK、编译参数与机器未说明）；本次 cjcj 0.0.9 最小应用 128 并发中位 642,542 RPS，量级一致，但两次结果不可直接横比。

### 3.3 与 f_mvc / f_mvc_nolog 差距的原因分析

tang 相对 `f_mvc_nolog` 在各档为中位 RPS 1.13×–1.47×（多数档约 1.4–1.5×），同时按 `服务端 CPU 核 / RPS` 推算的每请求 CPU 约为 `f_mvc_nolog` 的 1/1.4–1/1.7（见下表，CPU 来自 `/proc/<pid>/stat` 采样，仅表示量级）。差距主要来自 HTTP 传输层实现不同，其次是 `f_mvc` 框架层的每请求开销；`f_log` 不是本次差距的主因（`f_mvc_nolog` 已去掉日志调用，而原始 `f_mvc` 到 `f_mvc_nolog` 只解释了高并发约 1.2×–1.4× 的差异）。

| 并发 | tang RPS | f_mvc_nolog RPS | RPS 比值 | tang µs/req | f_mvc_nolog µs/req | 每请求 CPU 比值 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 21,680 | 14,807 | 1.46× | 28.8 | 46.6 | 1.62× |
| 8 | 78,224 | 69,104 | 1.13× | 34.5 | 52.2 | 1.51× |
| 32 | 356,022 | 249,834 | 1.43× | 22.6 | 34.2 | 1.51× |
| 128 | 642,542 | 453,672 | 1.42× | 15.2 | 23.4 | 1.54× |

**主因：HTTP 层 stdx.net.http 对 tachyon**

- `f_mvc` 的 HTTP 入口是 `MVCStarter` 使用 `stdx.net.http.ServerBuilder`（`f_mvc/src/MVCStarter.cj:33`，`f_mvc/src/imports.cj` 中 `public import stdx.net.http.*`）。stdx HTTP/1.1 服务（`cangjie_stdx/src/stdx/net/http/http_server1_1.cj`）每请求都读行并生成 `Str`、构建 `HttpHeaders`（内部 `HashMap<Str, HeaderValue>`，字段名做小写化并分配新串，`http_header.cj:33`/`:50`）、`URL.parse`、`HttpRequestBuilder`/`HttpRequest`、`HttpResponseBuilder`/`HttpContext`（`http_server1_1.cj:43`、`:258`），响应经 `BufferedConn` 分多次写出；每请求还有多处 `logger.enabled(DEBUG)` 判断。
- `tang 2.1.1` 的 HTTP 层为 `ystyle::tachyon 0.2.1`：每连接一个协程，连接级对象池复用 `BufferedReader`/`BufferedWriter`/`RequestCtx`（`tachyon-0.2.1/src/server.cj:94`、`:108`、`:265`）；请求行与 header 在整块读缓冲上以 `Bytes` 视图原地扫描，写入固定容量 `HeaderTable`（`tachyon-0.2.1/src/request.cj:70`）；响应 body 直接保存 `String`（`response.cj` 的 `bodyStr`），序列化进预分配的写缓冲后一次 `flush`；`Date` 头按秒缓存（`dateCache.line()`）；默认路径上没有日志与定时器开销。
- tang 官方 `docs/advanced/performance.md` 的同机“只换 HTTP 层”测试（stdx 后端 → tachyon 后端，应用代码相同）为 256,800/244,994 → 537,095/522,024 QPS，每请求 CPU 27.5/28.6 µs → 12.3/12.7 µs（约 1/2.2）；方向与本次结果一致，但机器、SDK 与编译参数不同，只作定性佐证，不能与本次数字直接换算。

**次因：f_mvc 框架层的每请求开销**

- 路由匹配：`HttpRequestDistributorImpl.distribute` → `PathPattern.data`（`f_util/src/PathPattern.cj:463`/`:477`）每次请求做 `trimRedundantSlash`（`replace("//","/")`）、`trimExt`、`split("/")` 分配路径片段数组，再走 HashMap 树查找；随后 `MultiRequestMethodHandler` 再做方法 HashMap 查找、`Content-Type` 解析与切片、`Accept`/`produces` 校验、参数校验。tang 侧为 radix tree 路径查找加一次 handler 查表（`tang-2.1.1/src/router.cj:97` 的 `lookupTC`），但仍会为每请求创建 `TangHttpContext` 与 `Params`。
- 控制器/响应路径：`f_mvc/src/macros/Controller.cj:73` 生成的闭包每请求分配 `anyArgs` 的 `ArrayList`、构造 `AuthParam` 调用 `checkAuth`（即使 `@IgnoreSecurity`，也要经 `AuthHandlerProxy.check` 走到 `ignoreAuth && ignorePrivilege` 返回 OK）、调用 `MonoTime.now()`、在 `finally` 调用 `accessLog`（`f_mvc_nolog` 中仅保留异常分支）；`RequestMeta` 每请求设置/清理 `ThreadLocal`；响应经 `MediaTypes.tryParse` 和 `PlainTextMediaType.fromData` 做字符串→字节转换后再写 body。tang 的 handler 只有一次 `ctx.writeString("helloworld")`，最终落到 `request.cj:304` 直接给响应赋 `String`，不做字节转换。
- 构建形态：`f_mvc` 及其依赖 `f_http`/`f_data`/`f_util`/`f_base` 均为 `output-type = "dynamic"` 独立动态库，跨 `.so` 的调用无法被 `--lto=full` 内联；`tang`/`tachyon` 为静态依赖并随应用以 `-O2 --lto=full` 编译，调用链可整体优化。此项未单独量化，列为可能放大框架层开销的结构性因素。
- 4/8 并发两侧都出现约 9–10 ms 的 p99 长尾（tang 9.570/9.790 ms，`f_mvc_nolog` 9.650/8.360 ms），是 cjcj 0.0.9 运行时层面的共性，不构成两者差异。

**未定部分**：本轮没有做拆分实验，1.4× 差距中 HTTP 层与框架层各占多少不能精确归属；要定量需要同 SDK、同编译参数下做「stdx 最小 handler vs tachyon 最小 handler」对照，或对两个服务进程做 CPU 火焰图/采样剖析。`f_mvc` 侧的日志开销证据来自既有报告：cjcj 下原始 `f_mvc` → `f_mvc_nolog` 在 1–16 并发约 0.95×–1.03×，32/64/128 并发分别为 1.20×/1.33×/1.42×。

## 4. 结论与局限

最小 `tang 2.1.1` 应用（仅依赖中心仓 `tang`，底层 `tachyon 0.2.1`）在 cjcj 0.0.9、`-O2 --lto=full --dy-std` 下的 `GET /helloworld` 中位吞吐从 1 并发 21,680 RPS 扩展到 128 并发 642,542 RPS，p50 在 0.040–0.134 ms 之间；4/8 并发存在与同机其他 cjcj 0.0.9 测试一致的长尾（p99 约 9.6–9.8 ms），16 并发以后 p99 回落并随并发继续下降。本次只按用户要求测了 cjcj 0.0.9，未测官方 SDK，也未做跨并发档位的重复整轮复测与运行时剖析，长尾根因未验证。

## 5. 产物

- 最小项目源码：`D:/docs/work/cangjie/projects/tang_perf`（`cjpm.toml`、`src/main.cj`、`README.md`）。
- 原始 wrk 结果、CPU 采样与服务端输出：`/mnt/d/tmp/tang-perf-20270102/results/tang-cjcj`，汇总见同目录 `summary.json`；构建日志 `/mnt/d/tmp/tang-perf-20270102/logs/build-cjcj.log`；压测脚本 `/mnt/d/tmp/tang-perf-20270102/run_bench.sh`、`parse.py`。
- 对比数据来源：`docs/perf/2027-01-01/f_mvc_nolog-helloworld-sdk-benchmark.md`、`docs/perf/2027-01-01/spire-soulsoft_web_http-helloworld-sdk-benchmark.md`、`docs/perf/2027-01-01/spire-soulsoft_web_mvc-helloworld-sdk-benchmark.md` 等既有同机 cjcj 报告。
