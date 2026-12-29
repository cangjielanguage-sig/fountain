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
- `enabled`：日志级别 `INFO`，循环调用 `info(MSG)`，每轮 102,400 次；f_log 使用完整 pattern `[%level-%name]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m`。

### f_log（每轮 disabled 4,000,000 次 / enabled 102,400 次）

| 线程 | disabled ns/op | disabled 条/s | enabled ns/op | enabled 条/s |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 2.18 | 459,265,345 | 517.7 | 1,931,670 |
| 2 | 1.11 | 896,860,987 | 426.1 | 2,346,682 |
| 4 | 0.67 | 1,483,652,560 | 661.9 | 1,510,847 |
| 8 | 0.65 | 1,542,928,316 | 720.0 | 1,388,989 |
| 16 | 0.50 | 2,002,641,484 | 890.0 | 1,123,620 |
| 32 | 0.46 | 2,176,971,452 | 1,006.4 | 993,613 |
| 64 | 0.43 | 2,319,190,139 | 1,165.4 | 858,067 |
| 128 | 0.47 | 2,111,086,423 | 1,746.8 | 572,481 |

- **禁用级别**：f_log 从 1 线程 2.18 ns/op 到 64 线程 0.43 ns/op（吞吐 459M → 2,319M 条/s）；16 线程后进入 0.4–0.5 ns/op 区间（测试机为 22 vCPU）。
- **启用输出**：f_log 在 1 线程 517.7 ns/op（1,931,670 条/s），2 线程达到峰值 426.1 ns/op（2,346,682 条/s），128 线程 1,746.8 ns/op（572,481 条/s）；16 线程以上的吞吐下降主要来自共享异步队列与单一控制台消费者竞争。
- 测试口径为固定总调用数，高线程数时每线程调用量减少，线程创建/join 计入耗时；仅测 console appender 且输出丢弃到 `/dev/null`，不代表文件/网络或真实终端 I/O；高线程数结果存在调度波动。

### 参考：JDK 27 + Log4j2 2.26.1（1–128 线程）

同一主机上另测 `Amazon Corretto 27.0.1.1.4`（OpenJDK 27.0.1.1+4-FR）与 `Log4j2 2.26.1`（2.x 最新稳定版；3.0 系列当前为 beta，未采用），默认 JVM 参数。配置：Console appender + AsyncAppender（`bufferSize=1024`、`blocking=true`），PatternLayout 为 `[%p-%c]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m%n`，输出重定向到 `/dev/null`。测试消息和固定总调用数与上文相同（disabled 每轮 4,000,000 次，enabled 每轮 102,400 次；disabled 在级别 ERROR 调用 `debug(MSG)`，enabled 在级别 INFO 调用 `info(MSG)`）。考虑 Java JIT，预热改为一整轮 `n` 次（f_log 为 `n/10`），正式 3 轮取中位数，轮间 `sleep(300ms)`。

| 线程 | disabled ns/op | disabled 条/s | enabled ns/op | enabled 条/s |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 0.5 | 1,843,754,696 | 891.1 | 1,122,155 |
| 2 | 0.6 | 1,723,327,521 | 990.1 | 1,010,020 |
| 4 | 0.5 | 1,839,313,862 | 1,258.3 | 794,709 |
| 8 | 0.5 | 2,082,620,687 | 2,047.0 | 488,515 |
| 16 | 0.6 | 1,677,264,181 | 3,042.3 | 328,702 |
| 32 | 1.4 | 700,001,313 | 5,708.9 | 175,165 |
| 64 | 1.9 | 520,973,548 | 9,164.0 | 109,122 |
| 128 | 3.5 | 283,480,902 | 12,383.5 | 80,752 |

- **disabled**：Log4j2 为 0.5–3.5 ns/op。JDK JIT 会把级别检查和常量日志调用内联/提升，禁用路径接近空循环；且固定总调用数下，64/128 线程的耗时主要来自 Java 线程创建/join（本机 128 线程空转测试约 12–17 ms，与 128 线程中位耗时 14.1 ms 同量级），因此该列反映的是“JIT 优化后的禁用调用 + 线程调度开销”，不宜与 AOT 编译的 f_log 数值直接比较。f_log 在 16 线程及以上已快于 Log4j2（0.50 vs 0.6 ns/op 起，128 线程 0.47 vs 3.5 ns/op），1–8 线程仍略慢（0.65–2.18 vs 0.5–0.6 ns/op）。
- **enabled**：Log4j2 在 1 线程达到峰值 1,122,155 条/s（891.1 ns/op，2 线程 1,010,020 条/s），之后随线程数增加持续下降，128 线程仅 80,752 条/s（12,383.5 ns/op）。对比上文：f_log 在 1–128 线程全部比 Log4j2 快，吞吐比为 1.72×–7.86×（1 线程 1,931,670 vs 1,122,155 条/s，2 线程 2,346,682 vs 1,010,020 条/s，64 线程 858,067 vs 109,122 条/s 达 7.86×，128 线程 572,481 vs 80,752 条/s 为 7.09×）。Log4j2 的高线程下降与 AsyncAppender 默认 1024 缓冲、`blocking=true` 队列在生产者线程增多时的锁竞争一致；16 线程以上测量波动较大。
- 格式差异：Log4j2 每行 143 字节（毫秒 3 位），f_log 完整 pattern 每行 149 字节（纳秒 9 位）；两者输出量级接近。

---

## 其他公开 API

以下声明未在上文展开，按「模块级 / 类型」分组列出（`extend` 里的成员归到被扩展的类型）；完整语义见 `src/` 下对应文件。

- 模块级：`AbstractLogger`（class）、`AsyncTimeoutPolicy`（enum）、`BaseLoggerParams`（class）、`DummyLogFilter`（struct）、`ExtendLogLevel`（interface）、`LineBuffer`（class）、`LineOutputStream`（interface）、`LogException`（class）、`LoggerAppenderCreator`（class）、`LoggerWrapper`（class）、`SyncQueueOutputStream`（struct）
- `AbstractLogger`：`open func close(): Unit`、`open func isClosed(): Bool`、`func withAttrs(attrs: Array<Attr>): Logger`
- `AsyncLogger`：`open func close(): Unit`、`open func isClosed(): Bool`
- `BaseLoggerParams`：`func hashCode(): Int64`
- `DummyLogFilter`：`static let instance = DummyLogFilter()`
- `LineBuffer`：`func append(bytes: Array<Byte>): Unit`、`func append2(v: Int64): Unit`、`func append3(v: Int64): Unit`、`func append4(v: Int64): Unit`、`func appendByte(b: Byte): Unit`、`func appendInt(v: Int64): Unit`、`var data: Array<Byte>`、`func ensure(extra: Int64): Unit`、`var len: Int64 = 0`、`func reset(): Unit`、`func take(): Array<Byte>`
- `LogFileCompressFormat`：`func hashCode(): Int64`、`func toString(): String`
- `LogLevel`：`prop text: String`
- `LogPattern`：`static let default = LogPattern(                                               )`、`generate`（func）、`generateFast`（func）、`func hashCode(): Int64`
- `Logger`：`append`（func）、`prop errorEnabled: Bool`、`fatal`（func）、`prop fatalEnabled: Bool`、`prop infoEnabled: Bool`、`open func logLevelEnabled(level: LogLevel): Bool`、`trace`（func）、`prop warnEnabled: Bool`
- `LoggerAppenderCreator`：`static func create(name: String): LoggerAppenderFacade`、`register`（func）
- `LoggerAppenderFacade`：`func close(): Unit`、`func logLevelEnabled(level: LogLevel): Bool`
- `LoggerConfig`：`static func createFacade(name: String): LoggerAppenderFacade`、`static func getAppenders(kind: String): Array<String>`、`static func getAsyncBufSize(): Int64`、`static func getAsyncTimeout(): Duration`、`static func getAsyncTimeoutPolicy(): AsyncTimeoutPolicy`、`static func getAsyncWaitTimeout(): Duration`、`static func getLevelConf(appender: String): LogLevel`、`static func getLogFileCompressFormat(appender: String): String`、`static func getLogFilePath(appender: String): String`、`static func getLogFileRotateDuration(appender: String): String`、`static func getLogFileRotateSize(appender: String): String`、`static func getPatternConf(appender: String): LogPattern`、`getString`（func）、`static func getTcpHost(appender: String): String`、`static func getTcpPort(appender: String): String`、`static func getTcpSendBufSize(appender: String): ?Int64`、`static func getUdpHost(appender: String): String`、`static func getUdpPort(appender: String): String`、`static func getUdpSendTimeout(appender: String): ?Duration`、`static func getUnixBufSize(appender: String): ?Int64`、`static func getUnixPath(appender: String): String`、`static func getUnixWriteTimeout(appender: String): ?Duration`
- `LoggerFactory`：`static func refresh()`
- `LoggerWrapper`：`func logLevelEnabled(level: LogLevel): Bool`、`func refresh()`
- `NoneLogAppender`：`static let instance = NoneLogAppender()`、`register`（func）
- `RotatableFileParams`：`func hashCode(): Int64`
- `SyncQueueOutputStream`：`func submitLine(bytes: Array<Byte>): Unit`、`func write(bytes: Array<Byte>): Unit`
