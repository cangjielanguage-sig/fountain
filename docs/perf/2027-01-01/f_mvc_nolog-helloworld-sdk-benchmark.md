# f_mvc_nolog（无 f_log 依赖的 f_mvc 副本）`GET /helloworld` 性能测试报告（2027-01-01）

## 1. 测试目标与模块改造

在 `.worktrees/perf-log-bench` 中从 `f_mvc` 复制出 `f_mvc_nolog` 模块，并完成：
- `f_mvc_nolog/cjpm.toml` 的模块名改为 `f_mvc_nolog`，删除 `fountain::f_log` 依赖；
- 源码内包名/导入由 `fountain::f_mvc` 改为 `fountain::f_mvc_nolog`（含 `macros`、`exception`、`health` 与 `macro package`）；
- 删除 `imports.cj` 的 `public import fountain::f_log.impl.*`，移除 `AcceptQueue`、`MVCStarter`、`OverallStopwatch`、`FileDownload`、`MultiRequestMethodHandler`、`WSMeta`、`RequestMeta` 中的日志字段与日志调用：
  - `RequestMeta.accessLog` 保留异常时的 500 响应处理，不再输出日志（也不再构造 `LoggerFactory.getLogger`、`lazyAccessLogFields` 闭包）；
  - `OverallStopwatch` 改为空实现；`MVCStarter` 不再向 `ServerBuilder` 注入日志器。

为测试 `f_mvc_nolog` 的 `GET /helloworld`，在临时源码副本 `/mnt/d/tmp/perf-20261231/src-official`、`src-cjcj` 中把 fdemo 与依赖 `f_mvc` 的模块（如 `f_security`）的 `cjpm.toml` 路径依赖及相关 import 指向 `../f_mvc_nolog` / `fountain::f_mvc_nolog`；`fdemo/boot.sh` 日志级别保持 OFF。测试完成后仓库内只新增 `.worktrees/perf-log-bench/f_mvc_nolog`，未修改原 `f_mvc` 或 fdemo。

## 2. 测试环境与方法

- 环境：WSL2 Ubuntu 24.04，Intel Core Ultra 7 155H（22 vCPU），15 GiB RAM。
- 官方 SDK：`Cangjie Compiler: 1.3.0-alpha.20261231001009 (cjnative)`，`cjpm 1.3.0-alpha.17`。
- cjcj SDK：`Cangjie Compiler: 0.0.9 (cjcj)`，`cjpm 1.3.0-alpha.08`。
- 编译：fdemo workspace `-O2 --lto=full --dy-std -Woff unused`（与之前 f_mvc 测试一致）；官方 SDK 临时副本中沿用此前对 `f_base/src/Result.cj` 可选函数字段的语义等价规避以绕过 `generic infinite instantiation` 编译错误；cjcj 0.0.9 直接编译成功。
- 运行时统一参数：`cjHeapSize=8GB`、`cjSoftMaxHeapSize=8GB`。
- 压测工具：`wrk 4.1.0`，`-t<min(N,8)> -c<N> -d10s --timeout 10s --latency -H "Accept: text/plain" -H "Content-Type: application/x-www-form-urlencoded"`，目标 `http://127.0.0.1:8080/helloworld`；每档 2s 预热 + 3 轮 × 10s 取中位数，正式档位前额外执行一次 `-t8 -c16 -d10s` 全局预热；两 SDK 串行测试。
- 验证：全部档位返回 200、`content-type: text/plain`、`content-length: 10`、响应体 `helloworld`，`non-2xx = 0`；部分轮次存在收尾阶段 `timeout`（`connect/read/write` 均为 0）。测试期间宿主存在其他负载，部分档位轮间波动较大（见 RPS 范围）。

## 3. 测试结果

### 3.1 官方 SDK

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 14,896 | 14,780–15,209 | 0.052 | 0.271 | 1.02 |
| 2 | 26,017 | 18,707–27,554 | 0.058 | 0.283 | 1.92 |
| 4 | 37,335 | 29,824–41,170 | 0.090 | 0.319 | 3.46 |
| 8 | 53,499 | 52,969–55,543 | 0.145 | 0.486 | 6.88 |
| 16 | 80,999 | 67,230–83,375 | 0.177 | 0.960 | 8.65 |
| 32 | 102,551 | 95,769–121,571 | 0.264 | 1.180 | 9.48 |
| 64 | 159,818 | 154,356–161,998 | 0.339 | 2.390 | 11.68 |
| 128 | 149,292 | 147,686–187,035 | 0.691 | 11.620 | 11.46 |

### 3.2 cjcj SDK（0.0.9）

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 14,807 | 11,321–16,727 | 0.058 | 0.199 | 0.69 |
| 2 | 29,286 | 29,174–33,137 | 0.059 | 0.202 | 1.20 |
| 4 | 36,567 | 34,877–40,707 | 0.068 | 9.650 | 1.52 |
| 8 | 69,104 | 68,438–74,293 | 0.108 | 8.360 | 3.61 |
| 16 | 128,468 | 122,616–142,830 | 0.100 | 3.270 | 6.29 |
| 32 | 249,834 | 245,429–253,426 | 0.099 | 2.290 | 8.55 |
| 64 | 363,551 | 362,326–409,242 | 0.133 | 2.930 | 10.59 |
| 128 | 453,672 | 346,104–454,805 | 0.234 | 3.080 | 10.61 |

## 4. 对比与分析

### 4.1 与同代码库 f_mvc（保留 f_log 调用，日志 OFF）对比

| 并发 | 官方 f_mvc | 官方 f_mvc_nolog | 提升 | cjcj f_mvc | cjcj f_mvc_nolog | 提升 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 11,166 | 14,896 | 1.33× | 15,574 | 14,807 | 0.95× |
| 2 | 22,226 | 26,017 | 1.17× | 30,204 | 29,286 | 0.97× |
| 4 | 33,334 | 37,335 | 1.12× | 36,158 | 36,567 | 1.01× |
| 8 | 45,647 | 53,499 | 1.17× | 67,381 | 69,104 | 1.03× |
| 16 | 68,143 | 80,999 | 1.19× | 132,115 | 128,468 | 0.97× |
| 32 | 85,027 | 102,551 | 1.21× | 208,522 | 249,834 | 1.20× |
| 64 | 86,012 | 159,818 | 1.86× | 273,792 | 363,551 | 1.33× |
| 128 | 83,407 | 149,292 | 1.79× | 319,738 | 453,672 | 1.42× |

- 官方 SDK 下 `f_mvc_nolog` 各档中位 RPS 提升约 1.12×–1.86×（64 并发 1.86×、128 并发 1.79×）；cjcj 0.0.9 低并发 1–16 并发基本持平（0.95×–1.03×），32/64/128 并发提升 1.20×/1.33×/1.42×（128 并发 453,672 RPS），且 cjcj 在 4/8 并发仍存在单次数 ms 级长尾。
- cjcj 0.0.9 相对官方 SDK 在 `f_mvc_nolog` 上各档约为 0.98×–3.04×（128 并发 453,672 vs 149,292 RPS；1/4 并发基本持平）。

## 5. 产物

- 原始 wrk 结果、CPU 采样与服务端输出位于 `/mnt/d/tmp/perf-20261231/results/f_mvc_nolog_official` 与 `/mnt/d/tmp/perf-20261231/results/f_mvc_nolog_cjcj`；汇总见 `/mnt/d/tmp/perf-20261231/results/summary.json`。
- 未提交 commit；worktree 中新增 `f_mvc_nolog/`。
