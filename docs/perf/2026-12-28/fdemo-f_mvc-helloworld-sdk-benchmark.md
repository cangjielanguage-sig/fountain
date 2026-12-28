# fdemo / f_mvc / Spire MVC 性能测试报告（2026-12-28）

## 1. 测试目标与环境

按任务要求，在三组对象上分别用仓颉官方 SDK 与 cjcj SDK 测试 `GET /helloworld` 在 1、2、4、8、16、32、64、128 并发下的性能：

1. fdemo：日志级别改为 OFF（修改 `fdemo/boot.sh`、`fdemo/boot-macos.sh`、`fdemo/boot-win-gitbash.sh` 中 FDemoConsole / FDemoFile 级别为 OFF）。
2. 在临时 git worktree 中移除 `f_mvc` 的全部日志 API 调用后，用 fdemo 测试同一端点；测试完成后该 worktree 与分支已删除。
3. 最新 Spire MVC（`D:/docs/work/cangjie/projects/spire` 当前 main，HEAD `a8698ee2`）的最小 `HelloController` 应用。

环境与统一规程：

- WSL2 Ubuntu 24.04，Intel Core Ultra 7 155H（22 vCPU），15 GiB RAM。
- 官方 SDK：`Cangjie Compiler: 1.3.0-alpha.20261228001010 (cjnative)`，`cjpm 1.3.0-alpha.16`。
- cjcj SDK：`Cangjie Compiler: 0.0.8 (cjcj)`，`cjpm 1.3.0-alpha.08`。
- 构建：`-O2 --lto=full --dy-std -Woff unused`（fdemo / f_mvc 应用）；Spire 模块默认编译选项见第 4 节。
- 压测：`wrk 4.1.0`，`-t<min(N,8)> -c<N> -d10s --timeout 10s --latency -H "Accept: text/plain"`（fdemo 另带 `-H "Content-Type: application/x-www-form-urlencoded"`）；每档 2s 预热 + 3 轮 × 10s 取中位数；全部测试串行执行，同一时间仅运行一个被测服务。
- 统一运行时环境：为规避 cjcj 0.0.8 默认 256MB 堆下的 GC 崩溃/吞吐骤降，所有压测服务（含官方 SDK）统一设置 `cjHeapSize=8GB`、`cjSoftMaxHeapSize=8GB`。该设置只影响 GC 触发频率，不改变业务逻辑。
- 所有档位 `non-2xx = 0`；部分轮次 wrk 统计到 `Socket errors: timeout = N`（与并发数相当，推测为收尾阶段连接超时），`connect/read/write` 均为 0。

## 2. 任务 1：fdemo 日志级别 OFF

测试对象为仓库当前 fdemo：`HellowordController.helloworld()` 直接返回 `"helloworld"`，无事务、无服务调用；`fdemo/boot.sh` 中两个 appender 级别改为 OFF。官方 SDK 使用仓库原源码构建；cjcj SDK 为兼容 cjcj 0.0.8 做了临时适配（仅构建副本，仓库源码已恢复，详见第 5 节）。

### 2.1 官方 SDK

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 11,360.5 | 10,916.8–11,589.5 | 0.072 | 0.268 | 1.01 |
| 2 | 22,792.5 | 22,704.7–25,431.4 | 0.073 | 0.258 | 1.96 |
| 4 | 33,017.9 | 32,988.1–37,345.9 | 0.101 | 0.346 | 3.52 |
| 8 | 45,135.6 | 44,771.0–45,389.8 | 0.168 | 0.437 | 6.72 |
| 16 | 68,451.8 | 67,803.0–72,055.2 | 0.206 | 0.828 | 9.74 |
| 32 | 82,882.3 | 81,600.8–90,664.1 | 0.291 | 2.370 | 11.35 |
| 64 | 81,789.1 | 79,031.1–89,876.9 | 0.442 | 6.890 | 11.35 |
| 128 | 80,372.0 | 80,007.1–88,127.2 | 0.544 | 16.940 | 11.33 |

### 2.2 cjcj SDK

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 13,102.7 | 12,189.0–13,181.4 | 0.069 | 107.070 | 0.76 |
| 2 | 21,618.5 | 21,238.6–21,919.7 | 0.075 | 100.360 | 1.32 |
| 4 | 32,717.4 | 32,552.7–36,604.2 | 0.093 | 101.490 | 2.53 |
| 8 | 43,385.6 | 42,530.4–47,451.2 | 0.143 | 99.690 | 4.71 |
| 16 | 71,315.4 | 63,716.8–71,633.6 | 0.173 | 142.940 | 7.88 |
| 32 | 80,895.9 | 79,738.0–86,737.2 | 0.245 | 156.250 | 7.93 |
| 64 | 86,834.5 | 83,532.2–90,866.0 | 0.406 | 196.790 | 8.00 |
| 128 | 85,838.1 | 85,657.3–92,370.7 | 0.681 | 207.180 | 8.39 |

cjcj 的 RPS 中位数与官方 SDK 相当（约 0.95×–1.15×），但 p99 存在约 100ms 的周期性长尾，平均延迟被拉高到 2.75–19.34 ms，且高并发下服务端 CPU 核数只到约 8 核就停止增长。这与 cjcj 0.0.8 当前的分代 GC（minor 收集为 STW、单次约百毫秒）及 CPU 占用偏低一致；cjcj 的 release notes 也注明该版本 GC 吞吐与崩溃率尚未收敛。未设置 8GB 堆时，cjcj 默认 256MB 堆下该应用会明显变慢并在高并发下段错误，因此必须使用统一的堆配置才能得到完整 1–128 并发数据。

## 3. 任务 2：移除 f_mvc 日志 API 调用（临时 worktree）

在 `.worktrees/perf-mvc-nolog-20261228`（分支 `perf/mvc-nolog-20261228`）中移除 `f_mvc` 的日志依赖与全部日志调用：

- `f_mvc/cjpm.toml` 移除 `fountain::f_log` 依赖；`f_mvc/src/imports.cj` 移除 `public import fountain::f_log.impl.*`。
- `AcceptQueue.cj`、`MVCStarter.cj`、`OverallStopwatch.cj`、`FileDownload.cj`、`MultiRequestMethodHandler.cj`、`WSMeta.cj`、`RequestMeta.cj`：删除 `LoggerFactory` / `AbstractLogger` 字段与 debug/info/warn/error 日志调用；`RequestMeta.accessLog` 保留为仅处理异常响应的空实现（保证异常时仍返回 500）；`OverallStopwatch` 改为空实现；`MVCStarter` 不再向 `ServerBuilder` 注入 `stdx.net.http` logger。
- worktree 中 fdemo 日志级别同样为 OFF。测试完成后 worktree 与分支已删除，仓库源码未保留该改动。

### 3.1 官方 SDK

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 15,483.2 | 15,427.2–16,846.2 | 0.052 | 0.220 | 1.03 |
| 2 | 32,261.5 | 31,376.5–35,351.7 | 0.052 | 0.206 | 1.99 |
| 4 | 42,096.6 | 39,716.8–46,986.3 | 0.076 | 0.295 | 3.44 |
| 8 | 59,013.3 | 58,839.5–65,028.5 | 0.130 | 0.332 | 6.54 |
| 16 | 104,536.6 | 94,790.7–105,209.1 | 0.147 | 0.462 | 9.73 |
| 32 | 138,946.5 | 136,594.4–144,471.8 | 0.202 | 0.796 | 10.95 |
| 64 | 177,602.1 | 174,516.9–193,533.9 | 0.309 | 1.460 | 12.25 |
| 128 | 204,347.3 | 200,796.9–221,117.6 | 0.541 | 2.930 | 13.34 |

与任务 1（fdemo 日志 OFF、保留 f_mvc 日志调用，官方 SDK）相比，移除 f_mvc 日志调用后的 RPS 提升为：1.36× / 1.42× / 1.28× / 1.31× / 1.53× / 1.68× / 2.17× / 2.54×（并发 1/2/4/8/16/32/64/128）。说明即便 f_log 已对禁用级别做短路，f_mvc 每请求仍存在 `LoggerFactory.getLogger`、闭包构造、ThreadLocal/Timer 读取等固定开销；移除日志调用后吞吐接近翻倍，128 并发达到 204,347 req/s。

### 3.2 cjcj SDK

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 15,790.2 | 15,730.6–17,430.5 | 0.052 | 78.710 | 0.64 |
| 2 | 29,403.3 | 28,133.5–32,111.7 | 0.057 | 91.140 | 1.28 |
| 4 | 43,140.4 | 41,549.7–46,526.0 | 0.074 | 84.200 |2.62 |
| 8 | 61,422.7 | 60,236.7–65,320.3 | 0.112 | 81.790 | 5.27 |
| 16 | 99,342.0 | 96,366.9–106,522.0 | 0.122 | 95.820 | 7.56 |
| 32 | 138,748.5 | 136,044.8–147,971.2 | 0.163 | 94.930 | 8.66 |
| 64 | 168,926.8 | 164,487.0–191,807.8 | 0.233 | 97.310 | 9.33 |
| 128 | 166,979.6 | 162,206.9–200,764.5 | 0.408 | 100.910 | 9.40 |

cjcj 的 RPS 与官方 SDK 接近（低并发略高、128 并发约 0.82×），但 p90/p99 长尾明显（约 80–100ms 停顿），服务端 CPU 核数约 9.4 核封顶；这与任务 1 观察到的 cjcj 分代 GC 停顿一致。

## 4. 任务 3：最新 Spire MVC

Spire 源码取自 `D:/docs/work/cangjie/projects/spire` 当前 main（HEAD `a8698ee2`）。应用 workspace 为最小 HelloController（`@HttpGet["/helloworld"]`，`content("helloworld", "text/plain")`，监听 8089）。

### 4.1 官方 SDK（可运行结果）

官方 SDK 在仓库原始 Spire 模块编译选项（未显式加 `-O2`）下构建成功并完成全部并发档位：

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 7,908.8 | 7,804.5–8,909.4 | 0.110 | 0.344 | 1.01 |
| 2 | 16,192.0 | 15,988.0–17,589.2 | 0.111 | 0.343 | 2.00 |
| 4 | 24,413.8 | 23,660.8–26,427.4 | 0.141 | 0.495 | 3.70 |
| 8 | 32,166.2 | 31,580.7–34,572.9 | 0.228 | 0.644 | 7.31 |
| 16 | 47,283.8 | 46,990.2–51,410.1 | 0.299 | 1.060 | 11.05 |
| 32 | 52,946.6 | 52,112.3–58,116.8 | 0.482 | 4.300 | 12.76 |
| 64 | 52,934.4 | 51,553.6–59,175.6 | 0.890 | 9.160 | 12.84 |
| 128 | 53,318.7 | 51,677.8–57,371.7 | 2.060 | 23.390 | 14.00 |

说明：给 Spire 模块显式追加 `-O2`（无论是否带 `--dy-std`）后，官方 `1.3.0-alpha.20261228001010` 构建的二进制在启动阶段抛出 `extensionData is nullptr, ti: soulsoft_extensions_logging_console:ConsoleLoggerOptions, itf: soulsoft_extensions_configuration:IConfigurationBinding` 并 SIGABRT，无法完成压测；因此上表是默认编译选项的实测结果，与 2026-12-27 报告中显式 `-O2` 的 cjcj 结果不是同一编译配置，不能直接横向比较。

### 4.2 cjcj SDK（受阻，未产出性能数据）

cjcj 0.0.8 对 Spire 的编译需要多处适配才能完成构建：模块 `output-type` 由 static 改为 dynamic、移除 `-lcangjie-dynamicLoader-opensslFFI`、删除 `src/unittests` 目录、显式引入扩展方法的接收者类型（`ApplicationBuilder` / `EndpointRouteBuilder` / `ServiceCollection`）等。构建成功后的二进制启动即 SIGSEGV，位置锁定在 `soulsoft_extensions_injection::InstanceCollection<T>::init(Int64)`（反射构造 `Collection<T>` 时崩溃，lldb 显示 `movq 0x30(%rcx), %rcx` 访问空指针）；尝试将 `InstanceCollection` 内部改为非泛型 `ArrayList<Any>` 存储后，崩溃仍发生在同一构造函数反射路径。cjcj 0.0.8 的 release notes 也记录其 GC/运行时稳定性尚未完全收敛。因此任务 3 的 cjcj 性能数据缺失，原因记录在此，未伪造数据。

## 5. 验证与清理

- 三个对象均按 `GET /helloworld` 实测：fdemo（OFF）和 f_mvc 去日志的官方/cjcj 共 4 组数据完整；Spire 官方 1 组有效数据，Spire cjcj 在启动阶段崩溃，未测得性能数据。
- cjcj 兼容适配仅作用于临时构建副本/临时 worktree；仓库跟踪文件中与本次性能测试相关的保留改动仅为 `fdemo/boot.sh`、`fdemo/boot-macos.sh`、`fdemo/boot-win-gitbash.sh` 的日志级别 OFF，以及 `f_mvc/README.md`、`f_mvc/README_en.md` 的性能章节更新。
- 已删除测试产生的日志文件、服务端输出与中间结果数据（`/tmp/perf`、临时构建目录、`.perf_tmp`），并按要求删除 `.worktrees/perf-mvc-nolog-20261228` 及其分支 `perf/mvc-nolog-20261228`。
- 原始 wrk 输出与 CPU 采样文件已按“只保留性能测试报告”清理；如需复测，环境、编译选项、运行参数与源码版本均已记录在上文。
