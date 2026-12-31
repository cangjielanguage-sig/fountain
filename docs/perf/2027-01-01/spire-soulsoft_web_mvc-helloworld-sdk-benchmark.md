# Spire soulsoft_web_mvc `GET /helloworld` 性能测试报告（2027-01-01）

## 1. 测试目标与环境

按要求在 WSL Ubuntu 24.04 中测试 `/mnt/d/docs/work/cangjie/projects/spire/soulsoft_web_mvc` 的 `GET /helloworld` 性能，并发级别为 1、2、4、8、16、32、64、128，分别使用最新版官方 SDK 与 cjcj SDK，串行执行。

测试应用为使用 `soulsoft_web_mvc` 的最小 Spire MVC 应用，位于临时目录 `/mnt/d/tmp/spire-mvc-perf-20261231`，使用特征路由控制器（`@Route["helloworld"]` + `@HttpGet`），直接返回 `content("helloworld", "text/plain")`，不包含事务、数据库或业务 Service 调用：

```cangjie
package spire_mvc_hello.controllers

import soulsoft_web_mvc.*

@Route["helloworld"]
public class HelloController <: Controller {
    @HttpGet
    public func helloworld(): IActionResult {
        return content("helloworld", "text/plain")
    }
}
```

启动代码使用 `WebHost.createBuilder(args)`，配置 `HTTP_PORTS=8089`，调用 `addControllers("spire_mvc_hello.controllers")`、`useRouting()` 与 `mapControllers()` 后 `host.run()`。

- Spire 源码：`D:/docs/work/cangjie/projects/spire` 当前 `main`，HEAD `42e8b53f`，仓库保持干净；测试使用其临时源码副本 `/mnt/d/tmp/spire-mvc-perf-20261231/src`（由 `soulsoft_*` 模块的 `cjpm.toml` 与 `src` 组成，移除 `unittests` 目录），未修改 Spire 仓库。
- 操作系统：WSL2 Ubuntu 24.04，Intel Core Ultra 7 155H（22 vCPU），15 GiB RAM。
- 官方 SDK：`Cangjie Compiler: 1.3.0-alpha.20261231001009 (cjnative)`，`cjpm 1.3.0-alpha.17`。
- cjcj SDK：`Cangjie Compiler: 0.0.9 (cjcj)`，`cjpm 1.3.0-alpha.08`。
- 编译：沿用 Spire 各模块 `cjpm.toml` 默认编译选项（`-Woff unused --diagnostic-format=noColor -Woff deprecated -ldl`），未额外追加 `-O2`；官方 SDK 与 cjcj SDK 使用相同的应用与模块清单。cjcj 0.0.9 直接编译未修改的 Spire MVC 源码成功，且不再出现 0.0.8 时期启动阶段 `InstanceCollection` 反射构造 SIGSEGV，无需 dynamic 化、删除 `-lcangjie-dynamicLoader-opensslFFI` 或删除单元测试等兼容适配。
- 运行时统一参数：`cjHeapSize=8GB`、`cjSoftMaxHeapSize=8GB`。
- 压测工具：`wrk 4.1.0`，参数为 `-t<min(N,8)> -c<N> -d10s --timeout 10s --latency -H "Accept: text/plain"`，目标 `http://127.0.0.1:8089/helloworld`；每档 2s 预热 + 3 轮 × 10s 取中位数；正式档位前额外执行一次 `-t8 -c16 -d10s` 全局预热。
- 验证：每轮压测前 `curl` 验证返回 `HTTP/1.1 200 OK`、`content-type: text/plain`、响应体 `helloworld`（响应使用 chunked 编码）；全部档位 `non-2xx = 0`。部分轮次 `wrk` 统计到与并发数相近的收尾阶段 `timeout`（`connect/read/write` 均为 0），与此前测试现象一致。

## 2. 测试结果

### 2.1 官方 SDK

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 7,761 | 7,720–8,381 | 0.108 | 0.428 | 1.01 |
| 2 | 15,183 | 15,175–15,326 | 0.110 | 0.443 | 1.95 |
| 4 | 23,371 | 22,826–25,603 | 0.152 | 0.523 | 3.65 |
| 8 | 32,535 | 32,497–35,766 | 0.221 | 0.670 | 7.27 |
| 16 | 48,570 | 46,958–52,484 | 0.295 | 1.250 | 10.94 |
| 32 | 53,910 | 52,076–56,992 | 0.471 | 5.000 | 12.66 |
| 64 | 52,224 | 51,816–52,885 | 0.790 | 10.370 | 12.50 |
| 128 | 52,584 | 51,080–55,953 | 1.220 | 15.600 | 12.49 |

### 2.2 cjcj SDK（0.0.9）

| 并发 | RPS（中位） | RPS 范围 | p50 ms | p99 ms | 服务端 CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 11,532 | 11,456–12,638 | 0.076 | 0.294 | 0.82 |
| 2 | 22,121 | 21,504–25,072 | 0.082 | 0.278 | 1.52 |
| 4 | 29,313 | 29,073–29,454 | 0.099 | 10.060 | 2.28 |
| 8 | 51,150 | 49,871–55,908 | 0.145 | 0.408 | 5.04 |
| 16 | 95,941 | 93,843–104,643 | 0.144 | 0.577 | 9.15 |
| 32 | 130,357 | 130,220–132,492 | 0.194 | 2.530 | 10.48 |
| 64 | 163,229 | 162,871–178,298 | 0.290 | 3.810 | 11.95 |
| 128 | 189,648 | 188,948–211,799 | 0.492 | 5.150 | 13.34 |

## 3. 结果对比与分析

| 并发 | cjcj / 官方 RPS | 官方 p99 ms | cjcj p99 ms | 官方 CPU 核 | cjcj CPU 核 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 1.49× | 0.428 | 0.294 | 1.01 | 0.82 |
| 2 | 1.46× | 0.443 | 0.278 | 1.95 | 1.52 |
| 4 | 1.25× | 0.523 | 10.060 | 3.65 | 2.28 |
| 8 | 1.57× | 0.670 | 0.408 | 7.27 | 5.04 |
| 16 | 1.98× | 1.250 | 0.577 | 10.94 | 9.15 |
| 32 | 2.42× | 5.000 | 2.530 | 12.66 | 10.48 |
| 64 | 3.13× | 10.370 | 3.810 | 12.50 | 11.95 |
| 128 | 3.61× | 15.600 | 5.150 | 12.49 | 13.34 |

- cjcj 0.0.9 各档中位 RPS 为官方 SDK 的 1.25×–3.61×；128 并发达到 189,648 RPS（官方 52,584 RPS），cjcj 128 并发 p99 为 5.15ms（官方 15.60ms）。
- 官方 SDK 在 32 并发后进入约 52k–54k RPS 的平台期（CPU 约 12.5 核，p99 升至 15.60ms）；cjcj 在 16–128 并发持续扩展，CPU 利用率达到 13.3 核。
- cjcj 在 4 并发档出现一次数毫秒级长尾（p99 10.06ms，p50 仅 0.099ms），8 并发档 p99 回到 0.41ms；16 并发及以上 p99 为 0.58–5.15ms，无 0.0.8 时期约 80–100ms 的周期性 GC 停顿。
- 与 2026-12-28 的 Spire MVC 同应用官方结果（默认编译选项，128 并发 53,319 RPS、p99 23.39ms）相比，本次官方 SDK 128 并发 52,584 RPS、p99 15.60ms，吞吐基本持平；当时 cjcj 0.0.8 在启动阶段崩溃未产出数据，本次 cjcj 0.0.9 已可完整运行。
- 与同日（2027-01-01）`soulsoft_web_http` 最小 `mapGet` 应用结果对比：官方 SDK 128 并发从 109,584 降至 52,584 RPS（MVC 路径约为 `web_http` 最小路径的 0.48×），cjcj 从 248,732 降至 189,648 RPS（约 0.76×），反映控制器发现、参数模型绑定与 ActionResult 分发层的开销。

## 4. 产物与清理

- 原始 wrk 结果、CPU 采样与服务端输出位于 `/mnt/d/tmp/spire-mvc-perf-20261231/results`，汇总见同目录 `summary.json`。
- Spire 源码仓库测试期间未修改；fountain 仓库仅新增本次报告文件。
