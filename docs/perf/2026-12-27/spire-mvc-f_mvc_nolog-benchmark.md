# Spire MVC / f_mvc_nolog 四组对比实验报告（2026-12-27）

## 环境与统一规程

- 主机：WSL2 Ubuntu 24.04.4，Intel Core Ultra 7 155H（22 vCPU），15 GiB RAM。
- 工具链：`cjc 0.0.7 (cjcj)`、`cjpm 1.3.0-alpha.08`，stdx `stdx/cjcj/linux_x86_64_cjnative`。
- 构建：`-O2 --dy-std -ldl`（工作区 target 另含 `--lto=full`）；Spire 源码副本统一将模块 `output-type` 由 `static` 改为 `dynamic`（规避 cjcj 静态链接反射 `TypeInfo` 缺失），并移除 ld.lld 找不到的 `-lcangjie-dynamicLoader-opensslFFI` 链接项。
- 压测：wrk 4.1.0，`-t<min(N,8)> -c<N> -d10s --timeout 10s --latency -H "Accept: text/plain"`；每档 2s 预热 + 3 轮 × 10s 取中位数；串行测量，同一时间只运行一个被测服务；原始输出与 CPU 采样在 `.autocode/perf/results/`。
- 端点：均为 `GET /helloworld`，返回 200、body `helloworld`、`text/plain`，0 non-2xx / 0 socket errors。
- 说明：所有变体在 24 轮测量中均有 7–8 轮出现 >1s 长尾停顿（约 2s 量级），为前序测试中已观察到的仓颉运行时 / WSL 公共现象；下表 RPS 为中位数，`p99` 为中位数，停顿会拉高部分档位平均值。

## 1. Spire MVC（soulsoft_web_mvc）控制器版本

工作区 `.autocode/perf/spire-mvc-workspace`：`HelloController <: Controller`，`@HttpGet["/helloworld"]` 返回 `content("helloworld", "text/plain")`；`WebHost.createBuilder` + `services.addControllers("spire_mvc_hello.controllers")` + `app.useRouting(); app.mapControllers()`，监听 8089。

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | CPU 核 |
| --- | --- | --- | --- | --- | --- |
| 1 | 11,790 | 9,697–12,143 | 0.073 | 0.263 | 1.10 |
| 2 | 24,161 | 18,901–24,802 | 0.073 | 0.279 | 2.20 |
| 4 | 33,430 | 26,859–34,362 | 0.097 | 0.398 | 3.91 |
| 8 | 47,340 | 36,979–48,086 | 0.147 | 0.510 | 7.98 |
| 16 | 80,936 | 64,694–82,374 | 0.168 | 0.662 | 11.07 |
| 32 | 113,693 | 107,873–114,241 | 0.232 | 1.160 | 13.05 |
| 64 | 132,753 | 106,762–136,375 | 0.394 | 2.620 | 14.10 |
| 128 | **142,520** | 109,398–142,566 | 0.820 | 5.410 | 15.08 |

相比前次 Spire minimal API（`app.mapGet`，峰值 184,999 @128，1 用户为 13,656/10 级为 94,674/64 级 163,088/128 级 184,999），MVC 控制器管线带来约 7%–23% 的吞吐损失（c=128 为 0.77×，c=64 为 0.81×）。Spire MVC 默认无逐请求日志；本次运行服务日志 1204 行均为压测结束连接关闭时的 broken-pipe 异常栈，`MVC.accessLog` 行数为 0。

## 2. f_mvc_nolog（复制 f_mvc 并去除全部日志依赖）

在 worktree 中复制 `f_mvc` 为 `f_mvc_nolog`：

- 所有包名改名为 `fountain::f_mvc_nolog*`（含 `macros`、`exception`、`health`、`macros` 宏包），`cjpm.toml` 的 `name` 改为 `f_mvc_nolog`，删除 `"fountain::f_log"` 依赖；
- 从 `imports.cj` 移除 `public import fountain::f_log.impl.*`；
- 删除 8 个文件中的所有日志字段与日志调用：`AcceptQueue.cj`、`MVCStarter.cj`、`OverallStopwatch.cj`、`FileDownload.cj`、`MultiRequestMethodHandler.cj`、`WSMeta.cj`、`RequestMeta.cj`（含删除 `RequestMeta.accessLog` 实现，保留空方法以兼容宏生成的控制器代码与 `OverallStopwatch` 的 logger 字段）；`MVCStarter` 不再向 `ServerBuilder` 注入 f_log 的 `stdx.net.http` logger。
- 验证：`grep -rn "f_log\|LoggerFactory\|AbstractLogger\|log\." f_mvc_nolog/src --include=*.cj`（排除测试文件）无命中；`f_mvc_nolog` 编译成功。
- 因 cjcj 0.0.7 编译器仍在调用 `@Controller`/`@DataAssist` 宏时发生 `Mutator to be fini should not be in saferegion` SIGABRT 崩溃（与上一轮相同），构建副本使用预展开源码：`fnolog-expanded-HelloController.cj`、`fnolog-prebuilt/HealthData.cj`、`fnolog-prebuilt/MVCHealthMonitor.cj`；源码侧工作区保留原始注解版本，构建脚本 `prep_fnolog.sh` 自动替换。工作区 `.autocode/perf/f-mvc-nolog-workspace` 依赖 `f_mvc_nolog`。

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | CPU 核 |
| --- | --- | --- | --- | --- | --- |
| 1 | 14,821 | 11,855–14,854 | 0.054 | 0.211 | 1.19 |
| 2 | 29,023 | 23,527–29,242 | 0.057 | 0.220 | 2.23 |
| 4 | 42,736 | 33,225–43,399 | 0.083 | 0.269 | 3.77 |
| 8 | 65,470 | 51,431–66,033 | 0.115 | 0.349 | 7.18 |
| 16 | 106,390 | 89,888–113,808 | 0.126 | 0.536 | 9.26 |
| 32 | 159,881 | 133,006–164,216 | 0.164 | 0.704 | 10.86 |
| 64 | 187,125 | 168,602–213,592 | 0.258 | 1.160 | 11.36 |
| 128 | **256,785** | 197,679–257,139 | 0.449 | 2.360 | 13.25 |

对比此前同 cjcj 0.0.7 的带日志 f_mvc 干净 workspace（`prof_base`，c=1/8/16/32/64/128 中位 RPS 9,704 / 49,419 / 83,958 / 106,204 / 116,468 / 71,850）：f_mvc_nolog 分别提升 1.53× / 1.32× / 1.27× / 1.51× / 1.61× / **3.57×**；c=128 达到 256,785 req/s，略高于此前同机 Spring Boot 4.2.1 的 244,013（约 1.05×），也高于 Spire minimal API 184,999。对比 Spire MVC 基线（142,520 @128），本项在全部档位领先 1.20×–1.80×。结论：**f_mvc 的日志依赖（f_log 逐请求 accessLog/调试日志/异步队列）是此前 f_mvc 吞吐与高并发扩展性的主要瓶颈**；去除后 f_mvc 的 HTTP 管线和 stdx 服务器能力可达到与 Spring Boot 同量级。

## 3. Spire 日志模块 vs fountain f_log 微基准

程序 `.autocode/perf/log-bench`：同进程 O2 构建，单线程循环，消息为 145 字节的 `MVC.accessLog` 风格文本；控制台 appender，stdout 重定向到 `/dev/null`；每轮 3 次，轮间 300ms 排空异步队列。`disabled` 为配置日志级别 ERROR 时调用 `debug(msg)`（100 万次/轮），`enabled` 为级别 INFO 时调用 `info(msg)`（10 万次/轮）。

| 库 | 模式 | 3 轮耗时（ms） | 中位 ns/op | 吞吐（单线程） |
| --- | --- | --- | --- | --- |
| f_log | disabled | 121.8 / 105.3 / 116.9 | **116.9 ns/op** | — |
| Spire logging | disabled | 59.1 / 51.8 / 52.0 | **52.0 ns/op** | — |
| f_log | enabled | 357.4 / 356.4 / 346.9 | **3,563.5 ns/op** | ≈280,600 条/s |
| Spire logging | enabled | 374.1 / 365.1 / 365.3 | **3,652.9 ns/op** | ≈273,800 条/s |

- **关闭/未启用级别调用**：Spire 比 f_log 快约 **2.25×**（52 ns vs 117 ns/op）。差异与代码一致：Spire 在 `Logger` / `ConsoleLogger.log` 入口按 `isEnabled` 过滤，未命中直接返回；f_log 的 `LoggerAppenderFacade.append` 在入队前不检查级别，即使级别为 ERROR 也会构造消息闭包并投递到 `ArrayBlockingQueue`（由后台线程消费后丢弃）。
- **启用控制台输出**：两者基本持平（f_log 略快 2.5%，在噪声范围内），都被控制台格式化 + 异步队列/后台写线程限制在约 27–28 万条/s（单线程生产端）。说明 Spire 日志模块的优势主要在“未启用时的短路”，而不是输出路径的绝对速度。

## 4. 为 Spire MVC 增加逐请求访问日志后复测

在 spire worktree（分支 `perf/mvc-access-log`）修改 `soulsoft_web_mvc`：

- `src/infrastructure/ControllerRequestDelegateFactory.cj`：`ControllerActionInvoker.apply()` 开头记录 `MonoTime.now()`，通过 DI 的 `ILoggerFactory` 按控制器类型名取 logger；执行动作后记录状态码，最后以 INFO 输出与 f_mvc 同字段/同格式的单行日志：
  `MVC.accessLog:${method}:${path}?; consumes:${contentType}; params:[]; returned:${returned}; status:${statusCode}; elapsed:${elapsed}`
  （样例：`MVC.accessLog:GET:/helloworld?; consumes:None; params:[]; returned:helloworld; status:200; elapsed:453us748ns`）
- `src/core/ContentResult.cj`：增加 `content` 只读属性供日志读取返回文本；
- `cjpm.toml`：补充 `soulsoft_extensions_logging` 依赖。

| 并发 | Spire MVC 无日志 RPS | Spire MVC + 访问日志 RPS | 变化 | 带日志 p50 / p99 ms |
| --- | --- | --- | --- | --- |
| 1 | 11,790 | 8,689 | -26.3% | 0.097 / 0.316 |
| 2 | 24,161 | 17,719 | -26.7% | 0.097 / 0.355 |
| 4 | 33,430 | 25,525 | -23.7% | 0.142 / 0.456 |
| 8 | 47,340 | 37,597 | -20.6% | 0.183 / 0.595 |
| 16 | 80,936 | 60,007 | -25.9% | 0.230 / 0.870 |
| 32 | 113,693 | 71,424 | -37.2%（该档含停顿噪声） | 0.336 / 2220 |
| 64 | 132,753 | 102,733 | -22.6% | 0.497 / 2.990 |
| 128 | 142,520 | 104,923 | -26.4% | 1.080 / 7.090 |

- 加入逐请求访问日志后 Spire MVC 吞吐整体下降约 **23%–27%**（c=32 受停顿轮次影响更大）；服务端 stdout 日志文件在 325 秒压测内写出约 **2.8 GB**。其绝对水平（105k @128）低于 f_mvc_nolog（256.8k @128），也低于无日志 f_mvc 基准的部分档位；但仍高于带完整 f_log 的 f_mvc（59k @128）。
- 注意本次 Spire 日志在默认 INFO 级别实际输出到控制台文件；f_mvc 基线中日志级别配置为 ERROR（虽然 f_log 仍因无短路而入队），因此该对比同时包含“是否实际写日志”的差异。任务 3 的微基准已单独分离了禁用/启用调用开销。

## 5. 结论汇总

| 实现 | 峰值 RPS（并发） | 峰值 CPU 核 | 备注 |
| --- | --- | --- | --- |
| f_mvc_nolog（去日志 f_mvc） | **256,785（128）** | 13.25 | 较带日志 f_mvc 提升 3.57×（c=128），略高于同机 Spring Boot 244k |
| Spire minimal API（前次） | 184,999（128） | 14.44 | `app.mapGet` |
| Spire MVC 无日志 | 142,520（128） | 15.08 | MVC 管线较 minimal API 低约 23% |
| Spire MVC + 访问日志 | 104,923（128） | 15.53 | 日志导致约 -25% |
| f_mvc（带 f_log，前次 cjcj 0.0.7） | 71,850（128，c64 116,468） | — | 高并发崩溃式回落，f_log 日志栈为主因 |

- 对 fountain 的直接优化方向：**移除/重写 f_mvc 热路径中的 f_log 访问日志与调试日志依赖**（或至少像 Spire 一样在入队前按级别短路、将 accessLog 改为可选并按需启用），预计可把 f_mvc 吞吐从 72k（c=128）提高到约 257k（+3.5×）。
- Spire 的日志模块在禁用级别调用上明显更快（2.25×），但启用输出后两者同受控制台异步管线限制（~27 万条/s/生产线程）。
- 为 Spire MVC 增加访问日志的改动已落在 spire worktree；f_mvc_nolog 模块及测试 workspace 在 fountain worktree 分支 `perf/f_mvc_nolog`。所有相关进程已停止。

## 产物位置

- fountain worktree：`.worktrees/perf-f_mvc_nolog/`
  - 新模块 `f_mvc_nolog/`（去日志 f_mvc）
  - 构建/压测脚本与结果：`.autocode/perf/`（`results/`、`logbench_results/`、`samples/spire_mvc_access_log_sample.txt`、`f-mvc-nolog-workspace/`、`spire-mvc-workspace/`、`log-bench/`）
- spire worktree：`D:/docs/work/cangjie/projects/spire/.worktrees/perf-mvc-logging/`（分支 `perf/mvc-access-log`，修改 `soulsoft_web_mvc` 的 3 个文件）
