# f_log

## STDX依赖

配置环境变量：`export CANGJIE_STDX_DYNAMIC_PATH=/path/to/dynamic_stdx`

日志模块：`LoggerFactory`按名称或类型取`Logger`，日志通过appender（控制台、文件、轮转文件、Unix域套接字、UDP、TCP等）输出，记录动作默认异步执行。

也可以使用`fountain::fountain.log`包使用本模块的同名API。

## 配置

```bash
    # export cjHeapSize=4GB
    # pattern可省略，有默认值
    # %level 记录当前日志级别
    # %name 记录当前日志名称
    # %app 记录应用名（f_version.AppVersion.name）
    # %appver 记录应用版本号（f_version.AppVersion.version）
    # %d 记录当前日志时间，花括号内是时间格式
    # %m 记录当前日志消息文本
    # %tid 记录当前线程ID
    # %pid 记录当前进程ID
#    export loggerAsyncBufsize=2 # 异步日志缓存池的初始化大小，默认是1024
    export logger_appender_console=FDemoConsole # 这是控制台日志记录器的名称，可以任意起名，名称得符合标识符规范
    export logger_appender_FDemoConsole_level=DEBUG # 控制台日志名
    export logger_appender_FDemoConsole_pattern='[%level-%name]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m' # 控制台日志格式，可以不指定这个是默认值
    export logger_appender_file=FDemoFile # 这是文件日志记录器的名称，可以任意起名
    export logger_appender_FDemoFile_level=INFO # 文件日志名
    export logger_appender_FDemoFile_pattern='[%level-%name]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m' # 文件日志格式，这个是默认值
    export logger_appender_FDemoFile_path=./log/fdemo.log # 日志文件路径
    export logger_appender_FDemoFile_rotateDuration=DAY # 按自然天切割日志
#    export logger_appender_FDemoFile_rotateSize=100000000 # 按日志文件大小切割日志，日志文件字节数达到这个值将重命名并创建新的日志文件
```

配置键的统一形态是`logger_appender_<配置名>=<appender名>`声明一个appender，再用`logger_appender_<appender名>_<字段>`配置它的字段。

## 使用

```cj
import fountain::f_log.*
private static let log1 = LoggerFactory.getLogger<TypeName>()
private static let log2 = LoggerFactory.getLogger('LoggerName')

public func foo(name: String): Unit {
    try{
        log1.info{'log message: ${name}'}
        log1.info('log message')
        log1.debug{'log message: ${name}'}
        log1.debug('log message')
        log1.warn{'log message: ${name}'}
        log1.warn('log message')
    }catch(e: Exception){
        log1.error(e){'log message: ${name}'}
        log1.error('log message', e)
        log1.warn(e){'log message: ${name}'}
        log1.warn('log message', e)
        log1.info(e){'log message: ${name}'}
        log1.info('log message', e)
        log1.debug(e){'log message: ${name}'}
        log1.debug('log message', e)
    }
}
```

## Appender类型

`logger_appender_<kind>`是以逗号分隔的appender名列表（`kind`见下标），再用`logger_appender_<appender名>_<字段>`配置每个appender：

| kind | 参数类 | 输出目标 | 专有配置字段 |
|---|---|---|---|
| `console` | `ConsoleLoggerParams` | 标准输出 | `pattern`、`level`、`closable` |
| `file` | `FileLoggerParams`（基类`RotatableFileParams`） | 文件 | `path`（默认`<工作目录>/logs/<命令名>.log`）、`rotateDuration`（默认`DAY`）、`rotateSize`（默认`Int64.Max`）、`compressFormat`、`url`；参数类公开字段`fileSize`/`timeunit`/`compress` |
| `unix` | `UnixLoggerParams` | Unix域套接字 | `host`/`port` |
| `unixDatagram` | `UnixDatagramLoggerParams` | Unix域数据报 | `host`/`port` |
| `udp` | `UdpLoggerParams` | UDP | `host`、`port` |
| `tcp` | `TcpLoggerParams` | TCP | `host`、`port` |
| （程序内） | `NoneLogAppender` | 丢弃 | `closable` |

其他配置项：`loggerAsyncBufsize`（异步缓冲池初始大小，默认1024）、`logger_asyncWaitTimeout`（等待异步队列的时间）；`LoggerConfig.filter`可设置`LogFilter`。

`LogPattern`/`LogPart`是日志格式的可编程形式；`LogFileCompressFormat`用于指定轮转文件的压缩格式（含`NonCompression`）。

## 注意事项

- 日志写入由各 appender 的异步队列完成（`AsyncLogger` 子类），`LoggerAppenderFacade` 只负责分发给已启用的 appender；队列满时按 `loggerAsyncTimeout`/`loggerAsyncTimeoutPolicy` 策略处理，`loggerAsyncBufsize`只影响异步缓冲的初始容量。
- `Logger.level`是`mut prop`，可以在运行期调整；`traceEnabled`/`debugEnabled`/... 用于避免构造昂贵的日志参数。
- `%app`/`%appver`取自`f_version.AppVersion`，应用未调用`AppVersion.set`时为空字符串。

## 性能

2026-12-27 在同一台 WSL2 Ubuntu 24.04（Intel Core Ultra 7 155H，22 vCPU，15 GiB RAM）上用 `cjc 0.0.7 (cjcj)`、`-O2 --dy-std -ldl` 测量 `f_log` 的 console appender 异步日志性能。基准消息为 104 字节的 `MVC.accessLog:GET:/helloworld?; consumes:None; params:[]; returned:helloworld; status:200; elapsed:123us`；控制台 appender 输出重定向到 `/dev/null`；每轮前预热 `n/10` 次，正式 3 轮取中位数，每轮后 `sleep(300ms)` 排空异步队列。

- `disabled`：日志级别 `ERROR`，循环调用 `debug(MSG)`，每轮 4,000,000 次；
- `enabled`：日志级别 `INFO`，循环调用 `info(MSG)`，每轮 102,400 次；f_log 使用完整 pattern `[%level-%name]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m`（另有 `%m` 简化 pattern 对比，见下文）。

### disabled（每轮 4,000,000 次）

| 线程 | f_log ns/op | f_log 条/s |
| ---: | ---: | ---: |
| 1 | 29.5 | 33,855,677 |
| 2 | 15.9 | 62,853,205 |
| 4 | 10.3 | 97,392,973 |
| 8 | 9.0 | 111,170,417 |
| 16 | 5.8 | 171,899,296 |
| 32 | 5.4 | 183,583,386 |
| 64 | 5.2 | 192,110,133 |
| 128 | 4.6 | 215,296,157 |

### enabled（每轮 102,400 次，完整 pattern）

| 线程 | f_log ns/op | f_log 条/s |
| ---: | ---: | ---: |
| 1 | 2,958.3 | 338,033 |
| 2 | 1,286.4 | 777,392 |
| 4 | 574.8 | 1,739,839 |
| 8 | 728.1 | 1,373,428 |
| 16 | 1,204.3 | 830,330 |
| 32 | 1,121.4 | 891,782 |
| 64 | 1,313.7 | 761,195 |
| 128 | 1,781.3 | 561,383 |

- **禁用级别**：f_log 从 1 线程 29.5 ns/op 到 128 线程 4.6 ns/op（吞吐 33.9M → 215.3M 条/s）；在 16–32 线程后趋缓（测试机为 22 vCPU）。
- **启用输出**：f_log 在 4 线程达到峰值 574.8 ns/op（1,739,839 条/s）；`%m` 简化 pattern 趋势相同（2 线程峰值 2,430,763 条/s，128 线程 530,951 条/s），说明 16 线程以上的吞吐下降主要来自共享异步队列与单一控制台消费者竞争，而非日期格式化开销。
- 测试口径为固定总调用数，高线程数时每线程调用量减少，线程创建/join 计入耗时；仅测 console appender 且输出丢弃到 `/dev/null`，不代表文件/网络或真实终端 I/O；高线程数结果存在调度波动。

### 参考：JDK 27 + Log4j2 2.26.1（1–128 线程）

同一主机上另测 `Amazon Corretto 27.0.1.1.4`（OpenJDK 27.0.1.1+4-FR）与 `Log4j2 2.26.1`（2.x 最新稳定版；3.0 系列当前为 beta，未采用），默认 JVM 参数。配置：Console appender + AsyncAppender（`bufferSize=1024`、`blocking=true`），PatternLayout 为 `[%p-%c]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m%n`，输出重定向到 `/dev/null`。测试消息和固定总调用数与上文相同（disabled 每轮 4,000,000 次，enabled 每轮 102,400 次；disabled 在级别 ERROR 调用 `debug(MSG)`，enabled 在级别 INFO 调用 `info(MSG)`）。考虑 Java JIT，预热改为一整轮 `n` 次（f_log 为 `n/10`），正式 3 轮取中位数，轮间 `sleep(300ms)`。

| 线程 | disabled ns/op | disabled 条/s | enabled ns/op | enabled 条/s |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 0.5 | 1,878,294,940 | 845.8 | 1,182,343 |
| 2 | 0.7 | 1,348,191,300 | 1,079.4 | 926,477 |
| 4 | 0.4 | 2,846,195,171 | 1,446.2 | 691,468 |
| 8 | 0.5 | 2,046,113,254 | 2,835.2 | 352,710 |
| 16 | 0.7 | 1,372,017,363 | 3,648.0 | 274,122 |
| 32 | 1.3 | 748,420,645 | 6,122.0 | 163,344 |
| 64 | 2.0 | 491,007,263 | 6,605.4 | 151,391 |
| 128 | 3.5 | 287,999,666 | 11,181.7 | 89,432 |

- **disabled**：Log4j2 为 0.4–3.5 ns/op。JDK JIT 会把级别检查和常量日志调用内联/提升，禁用路径接近空循环；且固定总调用数下，64/128 线程的耗时主要来自 Java 线程创建/join（本机 128 线程空转测试约 12–17 ms，与 128 线程中位耗时 13.9 ms 同量级），因此该列反映的是“JIT 优化后的禁用调用 + 线程调度开销”，不宜与 AOT 编译的 f_log 数值直接比较。
- **enabled**：Log4j2 在 1 线程达到峰值 1,182,343 条/s（845.8 ns/op，2 线程 926,477 条/s），之后随线程数增加持续下降，128 线程仅 89,432 条/s（11,181.7 ns/op）。对比上文：1 线程 Log4j2 比 f_log（338,033 条/s）快约 3.5×；2 线程比 f_log（777,392 条/s）快约 1.19×；从 4 线程起 f_log 反超（4 线程 f_log 1,739,839 条/s 约为 Log4j2 的 2.5×；128 线程 f_log 561,383 条/s 约为 Log4j2 的 6.3×）。Log4j2 的高线程下降与 AsyncAppender 默认 1024 缓冲、`blocking=true` 队列在生产者线程增多时的锁竞争一致；16 线程以上测量波动较大。
- 格式差异：Log4j2 每行 143 字节（毫秒 3 位），f_log 完整 pattern 每行 149 字节（纳秒 9 位）；两者输出量级接近。
