# f_log

## STDX dependency

Configure the environment variable: `export CANGJIE_STDX_DYNAMIC_PATH=/path/to/dynamic_stdx`

Logging module: `LoggerFactory` fetches a `Logger` by name or by type, logs are output through appenders (console, file, rotating file, Unix domain socket, UDP, TCP, etc.), and the logging action is asynchronous by default.

You can also use the same-named APIs of this module through the `fountain::fountain.log` package.

## Configuration

```bash
    # export cjHeapSize=4GB
    # pattern may be omitted; there is a default value
    # %level records the current log level
    # %name records the current log name
    # %app records the application name (f_version.AppVersion.name)
    # %appver records the application version number (f_version.AppVersion.version)
    # %d records the current log time; the braces contain the time format
    # %m records the current log message text
    # %tid records the current thread ID
    # %pid records the current process ID
#    export loggerAsyncBufsize=2 # Initial size of the asynchronous log buffer pool, 1024 by default
    export logger_appender_console=FDemoConsole # Name of this console log appender; any name is allowed as long as it is a valid identifier
    export logger_appender_FDemoConsole_level=DEBUG # Console log level
    export logger_appender_FDemoConsole_pattern='[%level-%name]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m' # Console log format; you may omit this, it is the default
    export logger_appender_file=FDemoFile # Name of this file log appender; any name is allowed
    export logger_appender_FDemoFile_level=INFO # File log level
    export logger_appender_FDemoFile_pattern='[%level-%name]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m' # File log format; this is the default
    export logger_appender_FDemoFile_path=./log/fdemo.log # Log file path
    export logger_appender_FDemoFile_rotateDuration=DAY # Rotate the log by calendar day
#    export logger_appender_FDemoFile_rotateSize=100000000 # Rotate the log by file size; once the log file reaches this many bytes it is renamed and a new log file is created
```

The uniform shape of the configuration keys is `logger_appender_<config name>=<appender name>` to declare an appender, and then `logger_appender_<appender name>_<field>` to configure its fields.

## Usage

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

## Appender types

`logger_appender_<kind>` is a comma-separated list of appender names (`kind` is given in the table below), and then `logger_appender_<appender name>_<field>` configures each appender:

| kind | Parameter class | Output target | Dedicated configuration fields |
|---|---|---|---|
| `console` | `ConsoleLoggerParams` | Standard output | `pattern`, `level`, `closable` |
| `file` | `FileLoggerParams` (base class `RotatableFileParams`) | File | `path` (default `<working directory>/logs/<command name>.log`), `rotateDuration` (default `DAY`), `rotateSize` (default `Int64.Max`), `compressFormat`, `url`; the parameter class exposes the fields `fileSize`/`timeunit`/`compress` |
| `unix` | `UnixLoggerParams` | Unix domain socket | `host`/`port` |
| `unixDatagram` | `UnixDatagramLoggerParams` | Unix domain datagram | `host`/`port` |
| `udp` | `UdpLoggerParams` | UDP | `host`, `port` |
| `tcp` | `TcpLoggerParams` | TCP | `host`, `port` |
| (in-process) | `NoneLogAppender` | Discard | `closable` |

Other configuration items: `loggerAsyncBufsize` (initial size of the asynchronous buffer pool, 1024 by default), `logger_asyncWaitTimeout` (time to wait for the asynchronous queue); `LoggerConfig.filter` can set a `LogFilter`.

`LogPattern`/`LogPart` are the programmable form of the log format; `LogFileCompressFormat` specifies the compression format of rotated files (including `NonCompression`).

## Notes

- Log writes go through each appender's asynchronous queue (`AsyncLogger` subclasses), and `LoggerAppenderFacade` only dispatches to enabled appenders; when the queue is full, entries are handled according to `loggerAsyncTimeout`/`loggerAsyncTimeoutPolicy`; `loggerAsyncBufsize` only affects the initial async buffer capacity.
- `Logger.level` is a `mut prop` and can be adjusted at runtime; `traceEnabled`/`debugEnabled`/... are used to avoid building expensive log arguments.
- `%app`/`%appver` come from `f_version.AppVersion` and are empty strings when the application has not called `AppVersion.set`.

## Performance

Measured on 2026-12-27 on the same WSL2 Ubuntu 24.04 host (Intel Core Ultra 7 155H, 22 vCPU, 15 GiB RAM) with `cjc 0.0.7 (cjcj)` and `-O2 --dy-std -ldl`, measuring `f_log`'s console appender asynchronous logging. The benchmark message is the 104-byte `MVC.accessLog:GET:/helloworld?; consumes:None; params:[]; returned:helloworld; status:200; elapsed:123us`; console appender output is redirected to `/dev/null`; each run warms up with `n/10` calls, then measures 3 rounds and reports the median, sleeping 300ms after each round to drain the asynchronous queue.

- `disabled`: log level `ERROR`, looping `debug(MSG)`, 4,000,000 calls per round;
- `enabled`: log level `INFO`, looping `info(MSG)`, 102,400 calls per round; f_log uses the full pattern `[%level-%name]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m`.

### f_log (4,000,000 disabled calls / 102,400 enabled calls per round)

| Threads | disabled ns/op | disabled calls/s | enabled ns/op | enabled calls/s |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 2.18 | 459,265,345 | 517.7 | 1,931,670 |
| 2 | 1.11 | 896,860,987 | 426.1 | 2,346,682 |
| 4 | 0.67 | 1,483,652,560 | 661.9 | 1,510,847 |
| 8 | 0.65 | 1,542,928,316 | 720.0 | 1,388,989 |
| 16 | 0.50 | 2,002,641,484 | 890.0 | 1,123,620 |
| 32 | 0.46 | 2,176,971,452 | 1,006.4 | 993,613 |
| 64 | 0.43 | 2,319,190,139 | 1,165.4 | 858,067 |
| 128 | 0.47 | 2,111,086,423 | 1,746.8 | 572,481 |

- **Disabled level**: f_log goes from 2.18 ns/op at 1 thread to 0.43 ns/op at 64 threads (throughput 459M -> 2,319M calls/s); from 16 threads onward it stays in the 0.4-0.5 ns/op range (the test machine has 22 vCPU).
- **Enabled output**: f_log measures 517.7 ns/op at 1 thread (1,931,670 calls/s), peaks at 2 threads with 426.1 ns/op (2,346,682 calls/s), and reaches 1,746.8 ns/op at 128 threads (572,481 calls/s); the drop above 16 threads mainly comes from contention on the shared asynchronous queue and the single console consumer.
- The benchmark uses a fixed total call count, so calls per thread shrink at high thread counts and thread creation/join is included in the timing; only the console appender is measured with output discarded to `/dev/null`, which does not represent file/network or real terminal I/O; high-thread results have scheduling noise.

### Reference: JDK 27 + Log4j2 2.26.1 (1-128 threads)

Measured on the same host with `Amazon Corretto 27.0.1.1.4` (OpenJDK 27.0.1.1+4-FR) and `Log4j2 2.26.1` (latest stable 2.x; the 3.0 line is currently beta and was not used), default JVM settings. Configuration: Console appender + AsyncAppender (`bufferSize=1024`, `blocking=true`), PatternLayout `[%p-%c]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m%n`, output redirected to `/dev/null`. The message and fixed total call counts match the tests above (disabled: 4,000,000 calls per round; enabled: 102,400 calls per round; disabled calls `debug(MSG)` at level ERROR, enabled calls `info(MSG)` at level INFO). For Java JIT, warmup uses one full round of `n` calls (f_log uses `n/10`), then 3 measured rounds report the median, sleeping 300ms after each round.

| Threads | disabled ns/op | disabled calls/s | enabled ns/op | enabled calls/s |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 0.5 | 1,843,754,696 | 891.1 | 1,122,155 |
| 2 | 0.6 | 1,723,327,521 | 990.1 | 1,010,020 |
| 4 | 0.5 | 1,839,313,862 | 1,258.3 | 794,709 |
| 8 | 0.5 | 2,082,620,687 | 2,047.0 | 488,515 |
| 16 | 0.6 | 1,677,264,181 | 3,042.3 | 328,702 |
| 32 | 1.4 | 700,001,313 | 5,708.9 | 175,165 |
| 64 | 1.9 | 520,973,548 | 9,164.0 | 109,122 |
| 128 | 3.5 | 283,480,902 | 12,383.5 | 80,752 |

- **disabled**: Log4j2 measures 0.5-3.5 ns/op. JDK JIT inlines/hoists the level check and the constant logging call, so the disabled path is close to an empty loop; with a fixed total call count, the 64/128-thread timings are dominated by Java thread creation/join (an empty 128-thread spawn measured about 12-17ms on this host, the same scale as the 14.1ms median at 128 threads). This column therefore reflects "JIT-optimized disabled calls + thread scheduling overhead" and is not directly comparable to the AOT-compiled f_log numbers. f_log is already faster than Log4j2 from 16 threads onward (from 0.50 vs 0.6 ns/op, and 0.47 vs 3.5 ns/op at 128 threads); at 1-8 threads it is still slightly slower (0.65-2.18 vs 0.5-0.6 ns/op).
- **enabled**: Log4j2 peaks at 1 thread with 1,122,155 calls/s (891.1 ns/op; 1,010,020 calls/s at 2 threads), then declines as threads increase, reaching 80,752 calls/s (12,383.5 ns/op) at 128 threads. Compared with the results above: f_log is faster than Log4j2 at all thread counts from 1 to 128, with throughput ratios of 1.72x-7.86x (at 1 thread 1,931,670 vs 1,122,155 calls/s; at 2 threads 2,346,682 vs 1,010,020 calls/s; at 64 threads 858,067 vs 109,122 calls/s, 7.86x; at 128 threads 572,481 vs 80,752 calls/s, 7.09x). Log4j2's high-thread decline is consistent with lock contention on the AsyncAppender queue (default buffer 1024, `blocking=true`) as producer threads increase; measurements above 16 threads show significant variance.
- Format difference: Log4j2 writes 143 bytes per line (3-digit milliseconds), while f_log's full pattern writes 149 bytes per line (9-digit nanoseconds); output sizes are in the same range.

---

## Other public API

The declarations below are not expanded above; they are grouped by module level and by type (members declared in `extend` blocks are listed under the extended type). See the corresponding files under `src/` for the full semantics.

- Module level: `AbstractLogger` (class), `AsyncTimeoutPolicy` (enum), `BaseLoggerParams` (class), `DummyLogFilter` (struct), `ExtendLogLevel` (interface), `LineBuffer` (class), `LineOutputStream` (interface), `LogException` (class), `LoggerAppenderCreator` (class), `LoggerWrapper` (class), `SyncQueueOutputStream` (struct)
- `AbstractLogger`: `open func close(): Unit`, `open func isClosed(): Bool`, `func withAttrs(attrs: Array<Attr>): Logger`
- `AsyncLogger`: `open func close(): Unit`, `open func isClosed(): Bool`
- `BaseLoggerParams`: `func hashCode(): Int64`
- `DummyLogFilter`: `static let instance = DummyLogFilter()`
- `LineBuffer`: `func append(bytes: Array<Byte>): Unit`, `func append2(v: Int64): Unit`, `func append3(v: Int64): Unit`, `func append4(v: Int64): Unit`, `func appendByte(b: Byte): Unit`, `func appendInt(v: Int64): Unit`, `var data: Array<Byte>`, `func ensure(extra: Int64): Unit`, `var len: Int64 = 0`, `func reset(): Unit`, `func take(): Array<Byte>`
- `LogFileCompressFormat`: `func hashCode(): Int64`, `func toString(): String`
- `LogLevel`: `prop text: String`
- `LogPattern`: `static let default = LogPattern(                                               )`, `generate` (func), `generateFast` (func), `func hashCode(): Int64`
- `Logger`: `append` (func), `prop errorEnabled: Bool`, `fatal` (func), `prop fatalEnabled: Bool`, `prop infoEnabled: Bool`, `open func logLevelEnabled(level: LogLevel): Bool`, `trace` (func), `prop warnEnabled: Bool`
- `LoggerAppenderCreator`: `static func create(name: String): LoggerAppenderFacade`, `register` (func)
- `LoggerAppenderFacade`: `func close(): Unit`, `func logLevelEnabled(level: LogLevel): Bool`
- `LoggerConfig`: `static func createFacade(name: String): LoggerAppenderFacade`, `static func getAppenders(kind: String): Array<String>`, `static func getAsyncBufSize(): Int64`, `static func getAsyncTimeout(): Duration`, `static func getAsyncTimeoutPolicy(): AsyncTimeoutPolicy`, `static func getAsyncWaitTimeout(): Duration`, `static func getLevelConf(appender: String): LogLevel`, `static func getLogFileCompressFormat(appender: String): String`, `static func getLogFilePath(appender: String): String`, `static func getLogFileRotateDuration(appender: String): String`, `static func getLogFileRotateSize(appender: String): String`, `static func getPatternConf(appender: String): LogPattern`, `getString` (func), `static func getTcpHost(appender: String): String`, `static func getTcpPort(appender: String): String`, `static func getTcpSendBufSize(appender: String): ?Int64`, `static func getUdpHost(appender: String): String`, `static func getUdpPort(appender: String): String`, `static func getUdpSendTimeout(appender: String): ?Duration`, `static func getUnixBufSize(appender: String): ?Int64`, `static func getUnixPath(appender: String): String`, `static func getUnixWriteTimeout(appender: String): ?Duration`
- `LoggerFactory`: `static func refresh()`
- `LoggerWrapper`: `func logLevelEnabled(level: LogLevel): Bool`, `func refresh()`
- `NoneLogAppender`: `static let instance = NoneLogAppender()`, `register` (func)
- `RotatableFileParams`: `func hashCode(): Int64`
- `SyncQueueOutputStream`: `func submitLine(bytes: Array<Byte>): Unit`, `func write(bytes: Array<Byte>): Unit`
