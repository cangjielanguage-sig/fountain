# Spring Boot 与 fdemo 的 GET /helloworld 并发性能对比测试报告（2026-12-26）

## 结论摘要

- 在同一台 WSL Ubuntu 24.04（22 vCPU、15 GiB RAM）上，**Spring Boot 4.2.1 + JDK 27（Corretto 27.0.1.1）** 的 `GET /helloworld` 吞吐随并发单调上升：1 并发 11,397 req/s，128 并发 244,013 req/s（中位数），p50 从 0.074 ms 升到 0.441 ms，p99 从 0.235 ms 升到 2.63 ms，全程 0 非 2xx、0 socket error；128 并发时服务端平均占用约 10.6 个 CPU 核。

- **fdemo 现有 `/helloworld` 在 boot.sh 默认配置下**（控制台 DEBUG 日志、fountain 连接池 `MaxSize=1`、每次请求经 `@Transactional` 调用 `sayHello` 并 `println`）在 2 并发即达到约 1.8k req/s 的平台，128 并发时吞吐仍只有 1,805 req/s，平均延迟 72.2 ms、p99 220.5 ms；吞吐仅为 Spring Boot 的 0.7%（c=128）。

- 调整 fdemo 为 **WARN 日志 + 连接池 32** 后，`/helloworld` 峰值提升到 **15,046 req/s（c=64）**，是默认配置的 8.3 倍；但每请求仍做实库事务（`BEGIN/COMMIT`）和 `println`，128 并发回落到 12,170 req/s。

- 为隔离 HTTP 栈本身，在 fdemo 中临时加入纯返回端点 `/helloworld_raw`（无事务、无 `println`、日志 ERROR、输出丢弃）后，Cangjie 侧达到 **8,852 req/s（c=1）→ 65,981 req/s（c=16）峰值**，之后在 c=32/64/128 回落到 65,377 / 38,867 / 25,955 req/s。相对 Spring Boot 的吞吐比值从 c=1 的 0.78× 降到 c=128 的 0.11×；峰值约为 Spring Boot 的 27%。同时约 1/4 的 10 秒轮次出现 1.2–1.7 秒的长尾停顿。

- 结论：**两者当前并不是同一语义的“hello world”**。fdemo 样例端点包含事务、日志和 stdout 输出，默认配置下与 Spring Boot 差约 135 倍；即使剥离业务逻辑只看纯 HTTP 栈，Cangjie stdx.net.http 侧峰值仍约为 Spring Boot 的 1/3.7，且高并发扩展性下降。对 fountain 应用的优先优化项是日志级别/输出、去掉无必要的每请求事务、连接池大小，以及定位 fdemo 在高并发下的长尾停顿。

## 1. 目标与范围

在 WSL Ubuntu-24.04 中安装最新 JDK，用最新 Spring Boot 创建含 `@GetMapping("/helloworld")` 的 controller 项目；启动 fdemo，使用相同并发等级（1、2、4、8、16、32、64、128）测试两者 `GET /helloworld` 的性能并产出对比报告。

fdemo 源码（当前 `HEAD = 6811c127f`）的 `/helloworld` 实现为：

```25:34:fdemo/user/src/controller/HellowordController.cj
@Controller
public class HellowordController {
    private let helloworldService = lookup<HelloworldService>()
    
    @GetMapping[path:"/helloworld", produces:'text/plain', consumes:'application/x-www-form-urlencoded']
    @IgnoreSecurity //@IgnoreSecurity @IgnorePrivilege @IgnoreAuth
    public func helloworld(): String {
        helloworldService.sayHello('haha')
        return "helloworld"
    }
```

其中 `sayHello` 在 `HelloworldServiceImpl` 上标有 `@Transactional`，方法体是 `println("BBBBBBBBBBBBBBB hello ${name}")`。因此该端点每次请求会开启数据库事务并写 stdout。

为区分“业务/配置开销”与“HTTP 框架开销”，报告同时给出 fdemo 的四个测量配置（详见第 3 节）：默认 `/helloworld`、调优 `/helloworld`、以及临时最小端点 `/helloworld_raw`。`/helloworld_raw` 仅为对照实验添加，测试后已回退，不在交付源码中。

## 2. 测试环境

| 项目 | 值 |
| --- | --- |
| WSL 发行版 / 内核 | Ubuntu 24.04.4 LTS / `6.18.58.1-microsoft-standard-WSL2` x86_64 |
| CPU / 内存 | Intel Core Ultra 7 155H，WSL 可见 22 vCPU，15 GiB RAM |
| JDK | Amazon Corretto **27.0.1.1.4**（OpenJDK 27.0.1.1+4-FR，2026-11-17），解压安装于 `~/.local/jdk/amazon-corretto-27.0.1.1.4-linux-x64` |
| Spring Boot | **4.2.1**（start.spring.io 当前默认稳定版；`spring-boot-starter-webmvc`，Maven 3.10.0，fat jar 20 MB，默认 JVM 参数启动） |
| Cangjie SDK | **Cangjie Compiler 1.3.0-alpha.20261226001009 (cjnative)** |
| fountain 源码 | `6811c127f`（2026-12-26，sts/1.3.x）；fdemo 构建选项来自 `fdemo/cjpm.toml`：`-O2 --lto=full --dy-std -Woff unused` |
| 数据库 | 本机 PostgreSQL 18（仅 fdemo `/helloworld` 的事务使用；`Spring Boot` 与 `/helloworld_raw` 不使用数据库） |
| 压测工具 | wrk 4.1.0（Ubuntu noble `wrk 4.1.0-4build2` 包解压使用，未装系统包） |
| 网络 | 服务端与压测客户端同机，`127.0.0.1` loopback；HTTP/1.1 keep-alive |

## 3. 测试方法

### 3.1 服务端与端口

- Spring Boot：`java -jar target/helloworld-0.0.1-SNAPSHOT.jar`，端口 `8081`；`HelloController` 只做 `return "helloworld"`，无业务逻辑、无每请求日志；验证返回 `200`、body `helloworld`、`Content-Type: text/plain;charset=UTF-8`。
- fdemo：`fboot run .../fdemo/release --dylibPattern='(boot|user\.util\.(auth|cron)|\.(controller|service\.impl)|postgres_driver)'`，端口 `8080`（由 `fdemo/boot.sh` 的 exports 配置），返回 `200`、body `helloworld`、`content-type: text/plain`。
- fdemo 的 `@GetMapping` 声明了 `consumes:'application/x-www-form-urlencoded'`，不带该请求头的 GET 会返回 415，因此压测对两个服务统一发送：
  `-H "Accept: text/plain" -H "Content-Type: application/x-www-form-urlencoded"`（Spring Boot 忽略多余的 Content-Type 头）。
- fdemo 的运行目录放在 WSL 本机 `/tmp/fdemo-run`（日志/标准输出落到 ext4），避免把仓库所在 9p 挂载 `/mnt/d` 的写入延迟混入测量；实测同一 fdemo 在 `/mnt/d` 下重定向 stdout 时吞吐只有约 9 req/s 且出现 1 秒级停顿，属于 9p 文件写入干扰。

### 3.2 fdemo 的四个测量配置

| 名称 | 端点 | 日志级别（控制台/文件） | 连接池 MaxSize | 说明 |
| --- | --- | --- | --- | --- |
| `fdemo_default` | `/helloworld` | DEBUG / INFO（boot.sh 默认） | 1（boot.sh 默认） | 按仓库默认启动脚本运行 |
| `fdemo_tuned` | `/helloworld` | WARN / WARN | 32 | 只调日志与池，不改业务代码 |
| `fdemo_raw` | `/helloworld_raw` | ERROR / ERROR，stdout 丢弃 | 32（未使用） | 临时最小的 `return "helloworld"`，隔离 HTTP 栈性能 |
| `fdemo_raw_h4g`（补充） | `/helloworld_raw` | 同 `fdemo_raw` | 32 | 仅把 `cjHeapSize=4gb`，用于排查长尾停顿，只测 16/32/64/128 并发 |

### 3.3 压测规程

- 命令模板：`wrk -t<min(N,8)> -c<N> -d10s --timeout 10s --latency -H ... <url>`，其中 N ∈ {1,2,4,8,16,32,64,128}，`-c` 为并发连接数（对应题目“N 线程并发”），`-t` 为客户端线程数（取 N 与 8 的较小值，避免 128 个 wrk 线程反过来压垮客户端）。
- 每个服务测量前先做一次 10 秒（c=16）全局预热；每个并发档位再预热 2 秒（不计入结果），随后连续跑 3 轮 × 10 秒；表中 RPS、延迟、CPU 取 3 轮中位数，并给出 RPS 最小–最大范围。
- 统计字段：wrk 的 `Requests/sec`、`Latency` avg、Latency Distribution 的 p50/p90/p99、Max、`Non-2xx or 3xx responses`、`Socket errors`。同时通过 `/proc/<pid>/stat` 的 utime+stime 在每轮前后采样，换算为服务端进程平均占用的 CPU 核数。
- 所有测量串行执行，测一个服务时关闭另一个服务进程；编译、日志清理均在测量窗口外完成。原始输出、耗时与解析脚本见 `.autocode/perf/results/`、`.autocode/perf/parse_results.py`。

## 4. 测试结果

### 4.1 Spring Boot 4.2.1（JDK 27）`GET /helloworld`

| 并发 | RPS（中位） | RPS 范围 | 平均 ms | p50 ms | p90 ms | p99 ms | Max ms | 服务端 CPU 核 | 错误 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 11,397 | 9,736–11,936 | 0.088 | 0.074 | 0.129 | 0.235 | 1.72 | 0.92 | 0 |
| 2 | 23,176 | 18,839–23,354 | 0.088 | 0.077 | 0.127 | 0.233 | 2.34 | 1.64 | 0 |
| 4 | 36,926 | 33,324–38,394 | 0.110 | 0.098 | 0.162 | 0.273 | 2.58 | 2.95 | 0 |
| 8 | 65,315 | 64,125–65,539 | 0.127 | 0.111 | 0.184 | 0.454 | 2.70 | 4.68 | 0 |
| 16 | 114,688 | 102,435–117,978 | 0.146 | 0.119 | 0.215 | 0.664 | 4.87 | 7.15 | 0 |
| 32 | 173,132 | 147,113–176,087 | 0.191 | 0.155 | 0.299 | 0.920 | 4.78 | 9.10 | 0 |
| 64 | 216,368 | 209,238–217,374 | 0.316 | 0.248 | 0.522 | 1.640 | 6.09 | 9.84 | 0 |
| 128 | 244,013 | 220,526–253,100 | 0.553 | 0.441 | 0.920 | 2.630 | 18.01 | 10.56 | 0 |

所有档位 0 non-2xx、0 socket error。吞吐随并发持续增长，延迟缓慢上升；128 并发时服务端占 10.56 核，加上 wrk 客户端自身消耗，已接近 22 vCPU 的整机能力，因此 244k req/s 更接近该同机压测条件下的下界/上限平衡点，而非 Spring Boot 单方面的绝对极限。

### 4.2 fdemo 默认配置 `/helloworld`（DEBUG 日志 + 连接池 1）

| 并发 | RPS（中位） | RPS 范围 | 平均 ms | p50 ms | p90 ms | p99 ms | Max ms | 服务端 CPU 核 | 错误 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 1,327 | 1,183–1,366 | 0.752 | 0.722 | 0.910 | 1.250 | 3.50 | 2.50 | 0 |
| 2 | 1,803 | 1,581–1,816 | 1.120 | 1.070 | 1.350 | 1.850 | 19.21 | 3.37 | 0 |
| 4 | 1,778 | 1,555–1,831 | 2.270 | 2.050 | 3.390 | 5.230 | 11.56 | 3.39 | 0 |
| 8 | 1,768 | 1,719–1,813 | 4.760 | 3.960 | 8.610 | 14.930 | 33.14 | 3.45 | 0 |
| 16 | 1,780 | 1,570–1,787 | 9.870 | 7.910 | 19.710 | 36.480 | 50.77 | 3.56 | 0 |
| 32 | 1,759 | 1,549–1,789 | 19.300 | 16.480 | 39.120 | 50.550 | 51.79 | 4.06 | 0 |
| 64 | 2,023 | 1,992–2,054 | 31.720 | 31.970 | 50.650 | 67.760 | 144.29 | 5.92 | 0 |
| 128 | 1,805 | 1,523–1,837 | 72.220 | 53.860 | 123.680 | 220.470 | 453.63 | 5.31 | 0 |

2 并发之后吞吐基本锁死在 1.8k req/s 左右，延迟随并发线性增长，说明存在强串行段。过程中 stdout（DEBUG 控制台日志 + `println`）在 240 秒测量窗口共写出约 2.38 GB（约 42.1 万请求，平均 **约 5.5 KB/请求**），每请求同时有数据库事务连接池上限 1 的串行化。

### 4.3 fdemo 调优配置 `/helloworld`（WARN 日志 + 连接池 32）

| 并发 | RPS（中位） | RPS 范围 | 平均 ms | p50 ms | p90 ms | p99 ms | Max ms | 服务端 CPU 核 | 错误 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 1,362 | 1,135–1,451 | 0.733 | 0.705 | 0.890 | 1.240 | 2.69 | 1.20 | 0 |
| 2 | 2,966 | 2,470–3,121 | 0.670 | 0.635 | 0.850 | 1.180 | 4.25 | 2.09 | 0 |
| 4 | 5,175 | 4,215–5,380 | 0.771 | 0.739 | 0.970 | 1.290 | 8.02 | 3.58 | 0 |
| 8 | 8,528 | 8,490–8,543 | 1.000 | 0.900 | 1.130 | 1.610 | 43.38 | 6.76 | 0 |
| 16 | 11,300 | 9,972–11,449 | 3.930 | 1.130 | 14.070 | 33.910 | 60.97 | 8.41 | 0 |
| 32 | 14,260 | 12,726–14,466 | 5.460 | 1.720 | 20.260 | 36.370 | 71.16 | 9.14 | 0 |
| 64 | 15,046 | 14,946–15,209 | 7.770 | 3.170 | 25.660 | 41.430 | 78.73 | 9.67 | 0 |
| 128 | 12,170 | 11,125–12,909 | 14.420 | 8.170 | 39.230 | 58.530 | 122.23 | 9.16 | 0 |

去掉每请求 DEBUG 日志并把连接池从 1 放到 32 后，峰值提升到 15,046 req/s（×8.3）。c=1 时吞吐与默认配置接近（1,362），但并发升高后事务可并行；瓶颈随后转移到逐请求的 PostgreSQL `BEGIN/COMMIT`（以及 `println`），平均延迟开始抬升，128 并发吞吐回落，说明 32 个连接/事务路径开始产生争用。

### 4.4 fdemo 最小端点 `/helloworld_raw`（静默日志，无事务/无 println）

| 并发 | RPS（中位） | RPS 范围 | 平均 ms | p50 ms | p90 ms | p99 ms | Max ms | 服务端 CPU 核 | 错误 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 8,852 | 6,678–9,052 | 0.116 | 0.092 | 0.183 | 0.336 | 5.59 | 1.60 | 0 |
| 2 | 18,373 | 18,141–19,174 | 0.110 | 0.091 | 0.171 | 0.305 | 2.19 | 2.85 | 0 |
| 4 | 27,299 | 22,310–27,887 | 0.148 | 0.135 | 0.238 | 0.360 | 5.45 | 4.81 | 0 |
| 8 | 41,896 | 35,393–42,959 | 0.194 | 0.179 | 0.287 | 0.482 | 7.11 | 8.29 | 0 |
| 16 | 65,981 | 56,580–66,439 | 0.299 | 0.208 | 0.386 | 1.520 | 24.25 | 11.71 | 0 |
| 32 | 65,377 | 54,976–65,677 | 1.010 | 0.351 | 1.520 | 18.460 | 41.17 | 11.18 | 0 |
| 64 | 38,867 | 37,830–44,514 | 65.570 | 1.450 | 8.810 | 1,250.00 | 1,420.00 | 7.20 | 0 |
| 128 | 25,955 | 22,376–26,499 | 5.890 | 4.960 | 13.400 | 24.290 | 78.92 | 6.05 | 0 |

关键观察：

1. 纯 HTTP 栈在 c=1 为 8.9k req/s，略低于 Spring Boot 的 11.4k（0.78×）；到 c=16 达到 66k 峰值（Spring Boot 的 0.58×）。
2. c≥32 后吞吐不升反降（65k→39k→26k），服务端 CPU 从 11.7 核回落到 6 核，说明高并发下存在锁竞争/线程调度/GC 或 stdx.net.http 内部串行开销，而不是单纯 CPU 饱和。
3. **间歇性长尾停顿**：在 8 个并发档 × 3 轮的 24 轮测量中，有 6 轮出现 Max 约 1.4–1.7 秒的停顿（例如 c=8 第 2 轮、c=16 第 1 轮、c=32 第 1 轮、c=64 第 1/3 轮、c=128 第 3 轮），导致该轮 RPS 下降约 15–50%、p99 跳到 1.25–1.6 秒；其余轮次 p99 多在 1–25 ms。该现象在补充测试 `fdemo_raw_h4g`（`cjHeapSize=4gb`，只测 16/32/64/128 各 3 轮）中仍出现 4/12 轮，峰值 67,480 req/s（c=32），说明简单调大堆上限不能消除停顿，具体原因（Cangjie GC、线程创建/退出、WSL 调度、stdx.net.http 实现）需要 profile 进一步确认。

### 4.5 二者对比

以最小语义对齐的 `Spring Boot /helloworld` 对比 `fdemo /helloworld_raw`，并列出 fdemo 两种 `/helloworld` 实测供参考：

| 并发 | Spring Boot RPS | fdemo_raw RPS | raw / SB | SB p50 ms | raw p50 ms | SB p99 ms | raw p99 ms | fdemo_tuned /helloworld RPS | fdemo_default /helloworld RPS |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 11,397 | 8,852 | 0.78× | 0.074 | 0.092 | 0.235 | 0.336 | 1,362 | 1,327 |
| 2 | 23,176 | 18,373 | 0.79× | 0.077 | 0.091 | 0.233 | 0.305 | 2,966 | 1,803 |
| 4 | 36,926 | 27,299 | 0.74× | 0.098 | 0.135 | 0.273 | 0.360 | 5,175 | 1,778 |
| 8 | 65,315 | 41,896 | 0.64× | 0.111 | 0.179 | 0.454 | 0.482 | 8,528 | 1,768 |
| 16 | 114,688 | 65,981 | 0.58× | 0.119 | 0.208 | 0.664 | 1.520 | 11,300 | 1,780 |
| 32 | 173,132 | 65,377 | 0.38× | 0.155 | 0.351 | 0.920 | 18.460 | 14,260 | 1,759 |
| 64 | 216,368 | 38,867 | 0.18× | 0.248 | 1.450 | 1.640 | 1,250.00 | 15,046 | 2,023 |
| 128 | 244,013 | 25,955 | 0.11× | 0.441 | 4.960 | 2.630 | 24.290 | 12,170 | 1,805 |

倍率（Spring Boot / fdemo 同条件）：

- 纯 HTTP 栈（fdemo_raw）：c=1 为 1.29×，c=16 为 1.74×，c=64 为 5.57×，c=128 为 9.40×；峰值对比 244,013 / 65,981 ≈ 3.7×。
- 对 fdemo 默认 `/helloworld`：c=1 为 8.59×，c=8 为 36.9×，c=64 为 107×，c=128 为 135×。
- 对 fdemo 调优 `/helloworld`：c=1 为 8.37×，c=64 为 14.4×，c=128 为 20.1×。

## 5. 瓶颈分析与说明

### 5.1 Spring Boot 侧

- 使用默认配置即获得 11.4k→244k req/s 的扩展曲线；Tomcat/Spring MVC 的线程池无需调整（默认 200 线程足以覆盖 128 并发）。128 并发下 p99 2.63 ms、Max 18 ms，未出现错误。
- 服务端 CPU 占用从 0.92 核升到 10.56 核，属于正常的并行扩展；吞吐增长在 c≥64 开始变缓，同时客户端（8 个 wrk 线程）与同机服务端共享 22 个 vCPU，因此 244k 是“同机压测”约束下的测得值，真实上限可能更高。客户端 CPU 未单独采样，这是本报告的一个测量局限。

### 5.2 fdemo 现有 `/helloworld` 的瓶颈拆解

从三组数据可看出层级：

| 配置 | 峰值 RPS | 相对上一级 | 主要限制 |
| --- | --- | --- | --- |
| `fdemo_default`（DEBUG + pool 1） | 2,023（c=64） | — | 每请求约 5.5 KB 控制台 DEBUG 日志 + stdout 输出；单连接事务池串行化 |
| `fdemo_tuned`（WARN + pool 32） | 15,046（c=64） | ×8.3（峰值）/ ×6.7（c=128） | 每请求 `@Transactional` 的 PostgreSQL BEGIN/COMMIT + `println` + HTTP 栈 |
| `fdemo_raw`（ERROR + 无事务/无 println） | 65,981（c=16） | ×4.4（峰值）/ ×2.1（c=128） | stdx.net.http 高并发扩展性与长尾停顿 |

- **日志与 stdout**：默认配置下 fdemo 对每个 HTTP 请求输出 `stdx.net.http` 的 DEBUG 日志（连接接入、请求行、请求头、响应等），加上 `println` 与事务钩子 INFO 日志，导致约 5.5 KB/请求的写盘/写 stdout 开销，单这一项把峰值压到约 2k req/s。把日志级别调到 WARN 后 c=64 吞吐提升 8.3 倍。
- **每请求事务**：`HelloworldServiceImpl.sayHello` 上的 `@Transactional` 使每个 `/helloworld` 请求都走 `TransactionAspect`（`ORM.executor(...).execute` 开启事务，再提交），连接池 `MaxSize=1` 时完全串行，放开到 32 时峰值也只有约 15k，且 c=128 回落；从 tuned 到 raw 峰值再提升 4.4 倍、c=128 提升 2.1 倍。
- **纯 HTTP 栈**：fdemo_raw 在 c=16 达到 66k 后不再提升，服务端 CPU 反而从 11.7 核降到 6 核；从日志中可见 `stdx.net.http` 每次连接/请求会产生新线程 ID（测量期间线程号到 4,598），thread-per-connection 模型与高并发下的线程创建/回收、锁竞争或 GC 都可能是原因。报告明确区分**已观测事实**（吞吐回落、CPU 核数回落、~1.4–1.7s 间歇停顿、4GB 堆未消除停顿）与**待验证假设**（GC/线程模型/网络栈）。

## 6. 结论与建议

1. 若以“纯 hello world 的 HTTP 吞吐”衡量：Spring Boot 4.2.1 + JDK 27 在本机明显领先，1 并发领先 29%，128 并发领先 9.4 倍（244k vs 26k）；Cangjie/fd fountain 峰值 66k 出现在 16 并发，约为 Spring Boot 峰值的 27%。Spring Boot 的扩展性、低延迟和稳定性（无长尾停顿、无错误）均更好。
2. 若以“现有 fdemo 示例端点开箱即用”衡量：默认配置 `/helloworld` 峰值 2.0k req/s，128 并发时平均 72 ms、p99 220 ms，比 Spring Boot 慢约 135 倍；主要原因是每请求 DEBUG 日志 + 单连接事务池 + `println`，而不是 HTTP 框架本身。把日志调到 WARN、连接池调到 32 后可提升到 15k req/s（8.3 倍），但事务本身仍把上限锁在 10k–15k 级。
3. 对 fountain 项目的直接建议（按收益排序）：
   - 默认示例/生产启动配置不要把控制台日志开到 DEBUG，并避免每请求 `println`；
   - `HelloworldServiceImpl.sayHello` 这类无数据库操作的演示方法不要加 `@Transactional`；真实业务中按需缩小事务边界并设置合理的连接池大小；
   - 单独 profile `fdemo_raw` 在 c≥32 的吞吐回落与 ~1.5s 停顿（优先看 Cangjie GC 日志、线程创建数量、stdx.net.http 连接线程模型及 WSL 调度）；在定位前不要把高并发长尾归因于 Spring 侧优势之外的因素；
   - 由于本测试仅覆盖单机 loopback 和 HTTP/1.1 无 TLS，上线前应在真实网络、TLS、多进程/多机条件下复测，并增加客户端 CPU 采样以排除同机压测客户端成为瓶颈。

## 7. 局限性与复现说明

### 7.1 局限性

- 服务端与 wrk 客户端运行在同一 WSL 虚拟机的 22 vCPU 上，高并发时共享 CPU，测得的 Spring Boot 244k req/s 可能受客户端限制；未测 wrk 客户端自身 CPU 上限。
- 仅测 HTTP/1.1 keep-alive 小响应（body 10 字节），未测 HTTPS/TLS、数据库真实业务查询、JSON 序列化、POST 或不同 Keep-Alive 配置。
- 每档 3 轮 × 10 秒、取中位数；fdemo_raw 存在偶发秒级停顿，使中位 p99/RPS 的代表性受影响，报告已给出每次范围；需要更长时间（分钟级）连续压测与 profiling 才能确认停顿根因。
- Spring Boot 与 fdemo 均未做额外 JVM/运行调优（除 fdemo_tuned 的日志与连接池配置），Spring Boot 使用默认 JVM 参数；Cangjie fdemo 使用 `-O2 --lto=full` 发布构建。
- fdemo_default 的 stdout 日志写到 `/tmp`（ext4）而不是终端/9p，这是在测试基础设施层面对两者都尽量公平的处理；真实终端下默认配置可能更慢。

### 7.2 构建兼容性发现（重要，复现前必读）

使用当前源码 `6811c127f` 搭配当前每日 SDK `1.3.0-alpha.20261226001009` 时，直接构建/运行 fdemo 遇到两处版本兼容问题（与性能无关，但阻塞实验）：

1. **编译失败**：`f_data/src/base/Data.cj:18` 的 `Data <: ... & DataParsable<Data>` 在当前编译器报
   `error: can not instantiate 'Generics-T' by interface or abstract class 'Interface-Data' for it has unimplemented static member`。本地临时在 `Data` 接口补了 `parse/tryParse` 的默认实现（抛异常/返回 None）后编译通过。
2. **启动运行失败**：启动时 `ConsoleLoggerParams.newParams` 经 `HashBuilder().append(level)` 对 stdx 的 `LogLevel` 调用 `toString()`，在当前 SDK 的 local mode 运行期报
   `UnimplementedException: Current Type does not implement 'toString' method for its @local? instance`。本地临时把 6 个 logger appender 中的 `append(level)` 改为 `append(level.toString())` 后启动成功。

以上补丁仅用于本次本地构建取证，**已全部回退，当前仓库跟踪文件无改动**；补丁保存在 `.autocode/perf/compat.patch`。若要用当前 HEAD 重跑复现，需要先应用该补丁（或换用与源码匹配的 SDK 版本）。

另外 Spring Initializr 当前默认返回的 `4.2.1.RELEASE` 版本号在 Maven Central 不存在（实际版本为 `4.2.1`），生成项目后需把 `pom.xml` 中 `spring-boot-starter-parent` 的 `<version>` 由 `4.2.1.RELEASE` 改为 `4.2.1` 才能构建成功。

### 7.3 复现命令与产物位置

- 报告文件：`docs/perf/2026-12-26/springboot-vs-fdemo-helloworld.md`
- 测试脚本与结果：
  - `.autocode/perf/springboot-helloworld/`：Spring Boot 4.2.1 + JDK 27 项目（`HelloController`、`application.properties`、jar 产物在 `target/`）
  - `.autocode/perf/results/`：4 个配置的 wrk 原始输出、每轮 CPU 采样、`summary.md`、`summary.json`；`.autocode/perf/results_h4g/` 为 4GB 堆补充测试
  - `.autocode/perf/bench_wrk.sh`、`parse_results.py`、`compare.py`、`build_springboot.sh`、`install_jdk.sh`、`run_fdemo_*.sh` 等
- 核心复现步骤：
  1. `bash .autocode/perf/install_jdk.sh`（下载 Corretto 27.0.1.1.4 到 `~/.local/jdk`）
  2. `bash .autocode/perf/build_springboot.sh`（Maven 3.10.0 + Huawei 镜像 settings-perf.xml；若重跑需确保 pom 为 4.2.1）
  3. `bash .autocode/perf/run_springboot.sh`（8081）→ `bash .autocode/perf/run_bench_springboot.sh`
  4. fdemo 需先按 7.2 应用兼容补丁并重建（`build_fboot.sh` 安装隔离 fboot 到 `/mnt/d/docs/work/cangjie/installed-perf`，`build_fdemo_manual.sh` 在 fdemo 目录 `cjpm build --target-dir=.../fdemo`），然后分别用 `run_fdemo_local.sh`（default）、`run_fdemo_tuned.sh`（需 `make_tuned_boot.sh`）、`run_fdemo_raw.sh`（需按脚本生成 `/tmp/fdemo-run/boot_raw.sh`）启动，再调用 `run_bench_fdemo.sh <name> <url>`。启动前确保 PostgreSQL 18 在 `127.0.0.1:5432` 运行且 `fountain` 库可连接。
  5. 汇总：`parse_results.py springboot fdemo_default fdemo_tuned fdemo_raw`。

## 8. 补充：干净 f_mvc workspace（-O2）复核

为排除 fdemo 的 boot/模块/配置干扰，另建了最小 workspace `.autocode/perf/clean-workspace`（`fboot workspace` + `fboot module boot/hello`）：

- `hello/src/controller/HelloController.cj`：只声明 `@Controller` + `@GetMapping[path: "/helloworld", produces: 'text/plain']`，方法体仅 `return "helloworld"`；
- 依赖 `fountain::f_base`、`fountain::f_version`、`fountain::f_mvc`（本地 path）；
- 构建：workspace 编译选项 `-O2 --dy-std -Woff unused --experimental --enable-local-mode`，`[target.x86_64-unknown-linux-gnu]` 为 `-O2 --lto=full --dy-std -Woff unused -ldl`；运行日志级别 ERROR，端口 8080，仅加载 `hello.controller`；
- 压测与主报告完全同规程：wrk `-c N -d10s --latency`，每档预热 2s + 3 轮 × 10s 取中位数，发送 `Accept: text/plain`（该端点未声明 `consumes`，带 `Content-Type: application/x-www-form-urlencoded` 会返回 415，故不带该头）。
- 注意：`/tmp/fountain-clean` 为迁到 WSL 本机 ext4 的源码副本用于快速编译（仓库内 `.autocode/perf/clean-workspace` 为同源 workspace）；仍需 7.2 的 `compat.patch`。

| 并发 | RPS（中位） | RPS 范围 | 平均 ms | p50 ms | p90 ms | p99 ms | Max ms | 服务端 CPU 核 | 错误 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 9,339 | 8,397–9,405 | 0.110 | 0.087 | 0.174 | 0.316 | 2.48 | 1.60 | 0 |
| 2 | 18,664 | 18,282–19,118 | 0.110 | 0.089 | 0.172 | 0.319 | 2.85 | 2.74 | 0 |
| 4 | 27,955 | 23,604–28,362 | 0.145 | 0.131 | 0.234 | 0.372 | 4.10 | 4.46 | 0 |
| 8 | 42,298 | 37,575–43,954 | 0.194 | 0.176 | 0.289 | 0.550 | 5.87 | 7.98 | 0 |
| 16 | 68,156 | 59,875–68,392 | 0.242 | 0.202 | 0.368 | 0.870 | 6.88 | 11.19 | 0 |
| 32 | 73,536 | 63,468–73,782 | 0.820 | 0.316 | 1.230 | 15.060 | 38.21 | 11.38 | 0 |
| 64 | 48,744 | 45,752–52,853 | 62.610 | 1.120 | 7.400 | 1,220.00 | 1,380.00 | 8.15 | 0 |
| 128 | 30,876 | 26,886–32,286 | 5.120 | 4.190 | 11.930 | 22.180 | 57.15 | 6.47 | 0 |

结论：干净 workspace 的曲线与 `fdemo_raw` 基本一致——峰值提高到 **73,536 req/s（c=32）**，为 Spring Boot 峰值 244,013 的 **30.1%**，c=1 为 9,339（Spring Boot 的 0.82×）；c=16/32 达到 68k/73.5k 后，c=64/128 回落到 48.7k/30.9k，服务端 CPU 核从 11.38 回落到 8.15/6.47。24 轮测量中仍有 8 轮出现 1.27–1.49 s 长尾停顿（含 c=1 第 3 轮），且无任何业务逻辑/日志/事务。由此可以排除 fdemo 代码与默认配置的影响，确认该峰值与回落来自 **f_mvc / stdx.net.http / Cangjie 运行时（或本机 WSL 环境对 fboot 进程的调度）**本身；具体根因仍需 profile（GC/线程模型/网络栈）。

## 9. 补充：cjcj SDK（`cjc 0.0.4 (cjcj)`）重测

2026-12-26 晚 WSL Ubuntu 24.04 的仓颉 SDK 切换到 `cangjie-linux-bin/sdk/cjcj/cangjie`（`cjc 0.0.4 (cjcj)`、`cjpm 1.3.0-alpha.08`，stdx 为 `stdx/cjcj/linux_x86_64_cjnative`）。重新创建了独立 workspace `.autocode/perf/cjcj-workspace`（`boot` / `hello` / `runner` 三个模块，`hello/src/controller/HelloController.cj` 仅 `@Controller` + `@GetMapping[path: "/helloworld", produces: 'text/plain']` + `@IgnoreSecurity`；目标平台 `-O2 --lto=full`；因旧 `fboot` 与 cjcj 产物不兼容，用 cjcj 编译 `runner` 可执行模块加载 `f_app` 启动），其余压测规程与第 8 节完全一致（相同 22 vCPU WSL 主机、wrk `-c N -d10s --latency`、每档 2s 预热 + 3 轮 × 10s 中位数、日志 ERROR、只发 `Accept: text/plain`）。

| 并发 | RPS（中位） | RPS 范围 | 平均 ms | p50 ms | p90 ms | p99 ms | Max ms | 服务端 CPU 核 | 错误 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 9,901 | 9,645–9,903 | 0.104 | 0.085 | 0.154 | 0.312 | 2.94 | 1.53 | 0 |
| 2 | 19,263 | 16,767–20,509 | 0.107 | 0.090 | 0.164 | 0.327 | 9.21 | 2.65 | 0 |
| 4 | 30,069 | 26,229–30,762 | 0.135 | 0.123 | 0.214 | 0.351 | 2.70 | 4.28 | 0 |
| 8 | 49,124 | 41,698–49,781 | 0.166 | 0.151 | 0.255 | 0.452 | 5.47 | 7.78 | 0 |
| 16 | 78,173 | 68,028–80,484 | 0.208 | 0.172 | 0.340 | 0.694 | 4.93 | 10.35 | 0 |
| 32 | 111,261 | 106,812–112,681 | 0.303 | 0.238 | 0.558 | 1.220 | 6.05 | 12.05 | 0 |
| 64 | **112,476** | 92,875–115,020 | 0.684 | 0.445 | 1.540 | 3.620 | 14.13 | 12.00 | 0 |
| 128 | 59,030 | 51,662–69,429 | 3.300 | 1.950 | 8.580 | 17.980 | 48.23 | 8.07 | 0 |

与旧 SDK 的同语义干净 workspace（第 8 节 `clean_ws`）逐档对比（cjcj / 旧 SDK）：

| 并发 | 1 | 2 | 4 | 8 | 16 | 32 | 64 | 128 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 旧 SDK RPS | 9,339 | 18,664 | 27,955 | 42,298 | 68,156 | 73,536 | 48,744 | 30,876 |
| cjcj RPS | 9,901 | 19,263 | 30,069 | 49,124 | 78,173 | 111,261 | 112,476 | 59,030 |
| 倍数 | 1.06× | 1.03× | 1.08× | 1.16× | 1.15× | 1.51× | 2.31× | 1.91× |

- cjcj 下峰值 **112,476 req/s（c=64）**，较旧 SDK 干净 workspace 峰值 73,536 提高 **1.53×**，c=64/c=128 提升达 2.31×/1.91×；相对同机 Spring Boot 4.2.1 峰值 244,013 仍为 **46%**（c=64 为 Spring Boot 的 0.52×，c=128 为 0.24×）。
- 延迟前段（c≤32）改善有限，p50 与旧 SDK 同量级（0.085→0.238 ms）；c=128 仍出现吞吐回落（112k→59k），c=32 后服务端 CPU 达 12 核，继续加并发不再提升。
- **长尾停顿仍存在**：24 轮中有 6 轮出现 1.36–2.57 秒停顿（c=2/4/8/16/64/128 各 1 轮，c=64 第 2 轮 2.57 s），现象与旧 SDK 相同；cjcj 使用新 ZGC 风格运行时且仍是编译/运行期自研组件，说明该停顿并非旧 SDK 特有，需继续定位（HTTP 栈/运行时/宿主调度）。
- **cjcj 编译器缺陷（阻塞复现）**：cjcj 0.0.4 编译调用用户宏的包（`f_health.HealthData` 的 `@DataAssist`、`f_mvc.health.MVCHealthMonitor` 与 `hello.controller` 的 `@Controller`）时，编译器自身 GC 会 SIGABRT（`F Check failed: !mutator->InSaferegion()` / `Mutator to be fini should not be in saferegion`），单线程 GC 环境变量（`cjParallelGCThreads=1` 等）与 4GB/12GB 堆均无法稳定规避。本次构建改用旧 SDK 生成的三份宏展开 `.cj.macrocall` 作为普通源码替换后，cjcj 编译其余全部包并运行成功，产物与源码保存在 `.autocode/perf/cjcj-workspace/prebuilt/` 与 README 中说明，仓库跟踪源码未改动。
- 环境与构建记录：workspace `.autocode/perf/cjcj-workspace/`，启动脚本 `.autocode/perf/run_cjcj_ws.sh`，压测脚本 `.autocode/perf/run_bench_cjcj_ws.sh`，原始结果 `.autocode/perf/results/cjcj_ws-*`。

## 10. 补充：Spire（Soulsoft 天擎）`GET /helloworld` 对比测试

在同一台 WSL 主机、同一 cjcj 工具链（此时 SDK 已更新为 **`cjc 0.0.7 (cjcj)`**、`cjpm 1.3.0-alpha.08`，stdx 为 `stdx/cjcj`）上，用 Spire（`/mnt/d/docs/work/cangjie/projects/spire`）的 `soulsoft_web_hosting` / `soulsoft_web_routing` 实现最小 `GET /helloworld`（响应 `text/plain`、body `helloworld`，监听 `127.0.0.1:8088`，`-O2` 构建，无自定义中间件/日志）。

- 压测规程与前文一致：wrk `-t min(N,8) -c N -d10s --latency`，每档 2s 预热 + 3 轮 × 10s 取中位数；仅发送 `Accept: text/plain`；日志无逐请求输出（仅连接在压测结束时关闭产生 broken pipe 异常日志）。
- 构建适配（均只改 `/tmp` 副本和本 workspace，不改 spire 仓库）：spire 模块 `output-type` 从 `static` 改为 `dynamic`（cjcj 链接静态库进可执行文件时反射 `TypeInfo` 缺失，启动报 `TypeInfo 'soulsoft_extensions_logging_console.ConsoleLoggerOptions' not found`）；去掉在当前 stdx 布局下 ld.lld 找不到的 `-lcangjie-dynamicLoader-opensslFFI` 链接项；`CANGJIE_STDX_PATH` 指向 `stdx/cjcj/linux_x86_64_cjnative/dynamic/stdx`。cjcj 0.0.7 未再出现上一节 0.0.4 的编译期宏 GC 崩溃（spire 的宏包亦可直接编译）。

| 并发 | RPS（中位） | RPS 范围 | p50（无停顿轮次） | p99（无停顿轮次） | 服务端 CPU 核（中位） | 错误 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 13,656 | 10,095–13,893 | 0.062 ms | 0.25 ms | 1.09 | 0 |
| 2 | 22,064 | 19,294–27,084 | 0.065 ms | 0.272 ms | 1.71 | 0 |
| 4 | 35,016 | 30,467–35,017 | 0.090 ms | 0.386 ms | 3.97 | 0 |
| 8 | 50,995 | 42,033–51,406 | 0.134 ms | 0.487 ms | 7.92 | 0 |
| 16 | 94,674 | 76,934–96,403 | 0.142 ms | 0.587 ms | 10.93 | 0 |
| 32 | 130,391 | 112,897–138,778 | 0.196 ms | 0.875 ms | 11.96 | 0 |
| 64 | 163,088 | 136,053–166,664 | 0.245 ms | 1.21 ms | 13.14 | 0 |
| 128 | **184,999** | 154,857–186,067 | 0.617 ms | 4.00 ms | 14.44 | 0 |

对比：

| 并发 | Spire RPS | Spring Boot RPS | Spire / SB | cjcj f_mvc RPS（第 9 节） | Spire / f_mvc |
| --- | --- | --- | --- | --- | --- |
| 1 | 13,656 | 11,397 | 1.20× | 9,901 | 1.38× |
| 2 | 22,064 | 23,176 | 0.95× | 19,263 | 1.15× |
| 4 | 35,016 | 36,926 | 0.95× | 30,069 | 1.16× |
| 8 | 50,995 | 65,315 | 0.78× | 49,124 | 1.04× |
| 16 | 94,674 | 114,688 | 0.83× | 78,173 | 1.21× |
| 32 | 130,391 | 173,132 | 0.75× | 111,261 | 1.17× |
| 64 | 163,088 | 216,368 | 0.75× | 112,476 | 1.45× |
| 128 | 184,999 | 244,013 | 0.76× | 59,030 | 3.13× |

- Spire 在 c=1 略高于 Spring Boot（1.20×），c≥8 稳定在 Spring Boot 的 75%–83%，128 并发达到峰值 **184,999 req/s（洁净轮次 186,067）**，为 Spring Boot 峰值的 75.8%；相对 cjcj 下 fountain f_mvc workspace，在 c=64/c=128 领先 1.45×/3.13×，且同样随并发单调上升、未出现 f_mvc 的 c=128 吞吐回落。
- Spire 的吞吐曲线明显更接近 Spring Boot；同机 Spring Boot c=128 p99 2.63 ms（中位），Spire 洁净轮次 p99 4.24 ms，属于同一量级。
- 长尾停顿仍出现：本轮 24 次测量有 11 次出现约 2.0–2.7 秒停顿（c=2 有 2 轮），与 f_mvc/fdemo 中观察到的约 1.5–2.5 秒停顿同源，并非 Spire 独有。
- 产物：workspace `.autocode/perf/spire-workspace/`（源码 `src/main.cj`、构建/适配说明见 README.md），脚本 `.autocode/perf/{prep_spire.sh,build_spire.sh,run_spire.sh,run_bench_spire.sh}`，原始结果 `.autocode/perf/results/spire-*`。

## References

- [Amazon Corretto 27 Downloads](https://corretto.aws/downloads/latest/amazon-corretto-27-x64-linux-jdk.tar.gz)
- [Adoptium Available Releases API](https://api.adoptium.net/v3/info/available_releases)
- [Spring Initializr](https://start.spring.io/)
- [Spring Boot Starter Parent Maven Metadata](https://repo.maven.apache.org/maven2/org/springframework/boot/spring-boot-starter-parent/maven-metadata.xml)
- [wrk — Modern HTTP benchmarking tool](https://github.com/wg/wrk)
