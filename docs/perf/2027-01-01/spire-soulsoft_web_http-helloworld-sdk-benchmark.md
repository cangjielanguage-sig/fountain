# Spire soulsoft_web_http `GET /helloworld` 性能测试报告（2027-01-01，`-O2 --lto=full --dy-std` 重测）

## 1. 测试目标与环境

按最新要求，使用与 `fountain::f_mvc` 相同的编译参数 `-O2 --lto=full --dy-std` 重新测试 `/mnt/d/docs/work/cangjie/projects/spire/soulsoft_web_http` 的 `GET /helloworld` 性能，并发级别为 1、2、4、8、16、32、64、128，分别使用最新版官方 SDK 与 cjcj 0.0.9，串行执行。

`soulsoft_web_http` 本身是 HTTP 抽象库，实际可运行服务由 Spire 最小 Web 核心模块 `soulsoft_web_http` + `soulsoft_web_routing` + `soulsoft_web_hosting` 及注入/配置/日志等基础模块组成，不引入 `soulsoft_web_mvc`。测试应用与上次相同，使用 `WebHost.createBuilder(args)`（`HTTP_PORTS=8089`）、`addRouting()`、`useRouting()`、`mapGet("/helloworld")` 写入 `contentType="text/plain"` + `"helloworld"`。

- Spire 源码：`D:/docs/work/cangjie/projects/spire`，当前 `main` HEAD `42e8b53f`，仓库未修改；测试使用临时副本 `/mnt/d/tmp/spire-o2-perf-20261231/src`。
- 操作系统：WSL2 Ubuntu 24.04，Intel Core Ultra 7 155H（22 vCPU），15 GiB RAM。
- 官方 SDK：`Cangjie Compiler: 1.3.0-alpha.20261231001009 (cjnative)`，`cjpm 1.3.0-alpha.17`。
- cjcj SDK：`Cangjie Compiler: 0.0.9 (cjcj)`，`cjpm 1.3.0-alpha.08`。
- 编译参数：所有 `soulsoft_*` 模块与应用清单均追加/设置为 `-O2 --lto=full --dy-std`（连同 Spire 原有的 `-Woff unused --diagnostic-format=noColor -Woff deprecated -ldl`），所有模块的 `output-type` 由 `static` 改为 `dynamic`（与 `f_mvc`/fboot 的动态库形态一致，并规避 LTO 静态链接下反射元数据丢失）；cjcj 使用 `-j 1` 并设置编译期堆参数。
- 运行时统一参数：`cjHeapSize=8GB`、`cjSoftMaxHeapSize=8GB`。
- 压测工具：`wrk 4.1.0`，`-t<min(N,8)> -c<N> -d10s --timeout 10s --latency -H "Accept: text/plain"`，目标 `http://127.0.0.1:8089/helloworld`；每档 2s 预热 + 3 轮 × 10s 取中位数，正式档位前额外执行一次 `-t8 -c16 -d10s` 全局预热。
- 验证：全部档位返回 `HTTP/1.1 200 OK`、`content-type: text/plain`、chunked 编码响应体 `helloworld`，`non-2xx = 0`；部分轮次存在与并发数相近的收尾阶段 `timeout`（`connect/read/write` 均为 0），与之前测试一致。

### 1.1 O2/LTO 下的必要适配

Spire `soulsoft_extensions_hosting/src/Host.cj` 的 `configureLogging` 默认调用 `builder.addConsole()` 与 `builder.addConfiguration(...)`。在官方 SDK `1.3.0-alpha.20261231001009` 使用 `-O2 --lto=full` 时，该默认日志注册会在启动阶段触发反射元数据缺失（静态模块时报 `InfoNotFoundException: TypeInfo 'soulsoft_extensions_options.IConfigureAfterOptions<...ConsoleLoggerOptions>' not found`，动态模块时报 `extensionData is nullptr, ti: ...ConsoleLoggerOptions, itf: ...IConfigurationBinding`），进程无法启动。为使两个 SDK 能在同一 O2/LTO 编译参数下运行，临时源码副本中将 `Host.configureLogging` 的服务注册改为 `services.addLogging { _ => }`（不注册控制台日志提供者与配置绑定），两个 SDK 使用同一份修改后的源码；该改动只影响启动日志，请求路径无日志调用，不影响 `GET /helloworld` 响应与路由逻辑。

## 2. 测试结果（`-O2 --lto=full --dy-std`）

### 2.1 官方 SDK

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 11,119 | 11,086–12,023 | 0.077 | 0.312 | 1.01 |
| 2 | 23,349 | 23,133–25,366 | 0.077 | 0.293 | 1.99 |
| 4 | 35,983 | 33,568–37,402 | 0.098 | 0.402 | 3.84 |
| 8 | 43,925 | 42,458–47,911 | 0.165 | 0.528 | 7.22 |
| 16 | 74,956 | 74,619–77,396 | 0.185 | 0.680 | 9.84 |
| 32 | 107,976 | 107,549–119,472 | 0.254 | 1.120 | 11.73 |
| 64 | 130,754 | 121,377–145,133 | 0.410 | 2.120 | 13.03 |
| 128 | 135,359 | 135,323–137,640 | 0.746 | 4.020 | 13.76 |

### 2.2 cjcj SDK（0.0.9）

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 15,431 | 14,736–16,776 | 0.055 | 0.236 | 0.76 |
| 2 | 30,716 | 29,356–31,444 | 0.058 | 0.267 | 1.49 |
| 4 | 33,575 | 33,376–37,353 | 0.075 | 9.620 | 1.80 |
| 8 | 62,320 | 60,940–68,516 | 0.120 | 0.395 | 4.64 |
| 16 | 124,386 | 123,925–136,537 | 0.108 | 0.414 | 7.92 |
| 32 | 197,534 | 196,932–218,613 | 0.127 | 1.520 | 9.53 |
| 64 | 270,550 | 260,746–291,078 | 0.181 | 2.620 | 11.03 |
| 128 | 311,809 | 311,584–330,533 | 0.278 | 3.340 | 11.94 |

## 3. 结果对比与分析

### 3.1 与默认编译选项（未加 `-O2`/`--lto`）对比

| 128 并发 | 默认编译选项 RPS | `-O2 --lto=full --dy-std` RPS | 提升 |
| --- | ---: | ---: | ---: |
| 官方 SDK | 109,584 | 135,359 | +23.5% |
| cjcj 0.0.9 | 248,732 | 311,809 | +25.4% |

- 各档 O2 相对默认选项提升：官方约 +9.5%–+29.4%（128 并发 +23.5%），cjcj 其余档位约 +6.7%–+34.7%（128 并发 +25.4%；4 并发因 cjcj 偶发长尾，中位 RPS 33,575 低于默认选项的 34,542，约 -2.8%）。
- cjcj O2 相对官方 O2 的中位 RPS 比为 0.93×–2.30×（4 并发因长尾 0.93×，其余 1.32×–2.30×）；官方在 32 并发后 CPU 约 13–13.8 核，cjcj 128 并发 CPU 11.94 核、p99 3.34ms。

### 3.2 与 `fountain::f_mvc`（同 `-O2 --lto=full --dy-std`，日志 OFF）对比

| 并发 | 官方 web_http | 官方 f_mvc | cjcj web_http | cjcj f_mvc |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 11,119 | 11,166 | 15,431 | 15,574 |
| 2 | 23,349 | 22,226 | 30,716 | 30,204 |
| 4 | 35,983 | 33,334 | 33,575 | 36,158 |
| 8 | 43,925 | 45,647 | 62,320 | 67,381 |
| 16 | 74,956 | 68,143 | 124,386 | 132,115 |
| 32 | 107,976 | 85,027 | 197,534 | 208,522 |
| 64 | 130,754 | 86,012 | 270,550 | 273,792 |
| 128 | 135,359 | 83,407 | 311,809 | 319,738 |

- 统一编译参数后，官方 SDK 的 `soulsoft_web_http` 在 2/4/16/32/64/128 并发均不低于 `f_mvc`，128 并发达到 `f_mvc` 的 1.62×（135,359 vs 83,407），1/8 并发基本持平（0.96×–1.00×）。
- cjcj 0.0.9 下 `soulsoft_web_http` 与 `f_mvc` 基本持平：128 并发 311,809 vs 319,738（0.98×；首轮曾达 330,533，中位取三轮），其余档位约 0.93×–1.02×。此前默认编译选项下的 248,732（约为 `f_mvc` 的 0.78×）主要受未开启 `-O2 --lto=full` 影响，O2 后差距基本消除。

## 4. 产物

- 原始 wrk 结果、CPU 采样与服务端输出位于 `/mnt/d/tmp/spire-o2-perf-20261231/results`，汇总见同目录 `summary.json`。
- Spire 源码仓库未修改；fountain 仓库本报告已更新为 O2/LTO 重测数据。
