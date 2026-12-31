# Spire soulsoft_web_mvc `GET /helloworld` 性能测试报告（2027-01-01，`-O2 --lto=full --dy-std` 重测）

## 1. 测试目标与环境

按最新要求，使用与 `fountain::f_mvc` 相同的编译参数 `-O2 --lto=full --dy-std` 重新测试 `/mnt/d/docs/work/cangjie/projects/spire/soulsoft_web_mvc` 的 `GET /helloworld` 性能，并发级别为 1、2、4、8、16、32、64、128，分别使用最新版官方 SDK 与 cjcj 0.0.9，串行执行。

测试应用为 Spire MVC 最小应用：特征路由控制器 `@Route["helloworld"]` + `@HttpGet` 返回 `content("helloworld", "text/plain")`，无事务、数据库或业务 Service 调用；启动 `WebHost.createBuilder(args)`（`HTTP_PORTS=8089`）、`useRouting()`、`mapControllers()`、`host.run()`。

- Spire 源码：`D:/docs/work/cangjie/projects/spire`，当前 `main` HEAD `42e8b53f`，仓库未修改；临时源码副本位于 `/mnt/d/tmp/spire-o2-perf-20261231/src`。
- 操作系统：WSL2 Ubuntu 24.04，Intel Core Ultra 7 155H（22 vCPU），15 GiB RAM。
- 官方 SDK：`Cangjie Compiler: 1.3.0-alpha.20261231001009 (cjnative)`，`cjpm 1.3.0-alpha.17`。
- cjcj SDK：`Cangjie Compiler: 0.0.9 (cjcj)`，`cjpm 1.3.0-alpha.08`。
- 编译参数：所有 `soulsoft_*` 模块与应用清单设置为 `-O2 --lto=full --dy-std`（保留原 `-Woff unused --diagnostic-format=noColor -Woff deprecated -ldl`），所有模块 `output-type` 由 `static` 改为 `dynamic`；cjcj 编译使用 `-j 1` 及编译期堆参数。
- 运行时统一参数：`cjHeapSize=8GB`、`cjSoftMaxHeapSize=8GB`。
- 压测工具：`wrk 4.1.0`，`-t<min(N,8)> -c<N> -d10s --timeout 10s --latency -H "Accept: text/plain"`，目标 `http://127.0.0.1:8089/helloworld`；每档 2s 预热 + 3 轮 × 10s 取中位数，正式档位前额外执行一次 `-t8 -c16 -d10s` 全局预热。
- 验证：全部档位返回 `HTTP/1.1 200 OK`、`content-type: text/plain`、chunked 编码响应体 `helloworld`，`non-2xx = 0`；部分轮次存在与并发数相近的收尾阶段 `timeout`（`connect/read/write` 均为 0），与之前测试一致。

### 1.1 O2/LTO 下的必要适配

1. **启动日志注册**：Spire `soulsoft_extensions_hosting/src/Host.cj` 的 `configureLogging` 默认注册 `addConsole()` 与 `addConfiguration(...)`；官方 SDK 在 `-O2 --lto=full` 下该注册会在启动时触发反射元数据缺失（`InfoNotFoundException`/`extensionData is nullptr`，涉及 `ConsoleLoggerOptions` / `IConfigurationBinding`）。临时副本中将该注册改为 `services.addLogging { _ => }`，两个 SDK 共用同一源码；只影响启动日志，不在请求路径上。
2. **控制器注册方式**：官方 SDK + `--lto=full` 下 `addControllers("spire_mvc_hello.controllers")` 通过字符串调用 `PackageInfo.get(...)` 会抛 `InfoNotFoundException: Cannot find specified package`。测试应用把 `HelloController` 放在主包 `spire_mvc_hello` 中，并通过 MVC 公开 API 显式注册程序集部件：`mvc.addApplicationPart(AssemblyPart("spire_mvc_hello", [TypeInfo.of<HelloController>()]))`，再 `useRouting()` + `mapControllers()`；两个 SDK 使用同一应用代码，MVC 控制器发现、参数绑定与 `content()` 响应路径保持一致。

## 2. 测试结果（`-O2 --lto=full --dy-std`）

### 2.1 官方 SDK

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 9,025 | 8,956–9,176 | 0.093 | 0.345 | 1.01 |
| 2 | 18,106 | 17,797–19,875 | 0.095 | 0.370 | 1.97 |
| 4 | 26,598 | 25,569–28,191 | 0.126 | 0.498 | 3.71 |
| 8 | 34,323 | 34,280–34,919 | 0.208 | 0.630 | 7.36 |
| 16 | 52,982 | 52,979–57,277 | 0.262 | 1.140 | 10.72 |
| 32 | 57,657 | 57,478–62,458 | 0.421 | 10.280 | 12.19 |
| 64 | 57,811 | 56,489–63,011 | 0.664 | 8.570 | 12.25 |
| 128 | 57,293 | 56,111–63,097 | 1.050 | 17.080 | 12.18 |

### 2.2 cjcj SDK（0.0.9）

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 13,608 | 13,097–14,204 | 0.063 | 0.265 | 0.79 |
| 2 | 27,649 | 26,682–29,846 | 0.064 | 0.249 | 1.46 |
| 4 | 32,154 | 32,097–32,797 | 0.083 | 9.840 | 1.96 |
| 8 | 56,417 | 55,050–63,680 | 0.131 | 0.370 | 4.87 |
| 16 | 115,924 | 110,255–118,898 | 0.125 | 0.469 | 9.27 |
| 32 | 163,479 | 162,583–180,351 | 0.154 | 1.770 | 10.00 |
| 64 | 213,161 | 204,998–229,033 | 0.230 | 3.010 | 11.51 |
| 128 | 240,482 | 230,619–256,141 | 0.394 | 4.490 | 12.54 |

## 3. 结果对比与分析

### 3.1 与默认编译选项（未加 `-O2`/`--lto`）对比

| 128 并发 | 默认编译选项 RPS | `-O2 --lto=full --dy-std` RPS | 提升 |
| --- | ---: | ---: | ---: |
| 官方 SDK | 52,584 | 57,293 | +9.0% |
| cjcj 0.0.9 | 189,648 | 240,482 | +26.8% |

- 各档提升：官方约 +5.5%–+19.2%，cjcj 约 +9.7%–+30.6%；cjcj 在 4 并发档仍有单次数 ms 级长尾（p99 9.84ms，p50 仅 0.083ms），8 并发起 p99 0.25–4.49ms。
- 官方 SDK 在 32 并发后进入约 57k–58k RPS 平台期，CPU 约 12.2 核、p99 最高 17.08ms；cjcj 持续扩展到 128 并发 240,482 RPS（128 并发为官方 4.20×），CPU 12.54 核、p99 4.49ms。

### 3.2 与 `soulsoft_web_http` 及 `fountain::f_mvc`（同 `-O2 --lto=full --dy-std`）对比

| 并发 | 官方 MVC | 官方 web_http | 官方 f_mvc | cjcj MVC | cjcj web_http | cjcj f_mvc |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 9,025 | 11,119 | 11,166 | 13,608 | 15,431 | 15,574 |
| 2 | 18,106 | 23,349 | 22,226 | 27,649 | 30,716 | 30,204 |
| 4 | 26,598 | 35,983 | 33,334 | 32,154 | 33,575 | 36,158 |
| 8 | 34,323 | 43,925 | 45,647 | 56,417 | 62,320 | 67,381 |
| 16 | 52,982 | 74,956 | 68,143 | 115,924 | 124,386 | 132,115 |
| 32 | 57,657 | 107,976 | 85,027 | 163,479 | 197,534 | 208,522 |
| 64 | 57,811 | 130,754 | 86,012 | 213,161 | 270,550 | 273,792 |
| 128 | 57,293 | 135,359 | 83,407 | 240,482 | 311,809 | 319,738 |

- 同参数下 `soulsoft_web_mvc` 吞吐低于 `soulsoft_web_http` 最小 `mapGet`（官方 128 并发 0.42×；cjcj 0.77×）以及 `fountain::f_mvc`（官方 0.69×；cjcj 0.75×），反映 MVC 控制器发现/激活、参数绑定与 `ActionResult` 分发层的额外每请求开销。
- 此前默认编译选项下 cjcj MVC 为 189,648 RPS（约为 `f_mvc` 的 0.59×），开启 `-O2 --lto=full` 后提升至 240,482 RPS（约 0.75×），差距明显缩小但未反超；官方 SDK 则受自身高并发平台期限制，仍明显低于 `f_mvc`。

## 4. 产物

- 原始 wrk 结果、CPU 采样与服务端输出位于 `/mnt/d/tmp/spire-o2-perf-20261231/results`，汇总见同目录 `summary.json`。
- Spire 源码仓库未修改；fountain 仓库本报告已更新为 O2/LTO 重测数据。
