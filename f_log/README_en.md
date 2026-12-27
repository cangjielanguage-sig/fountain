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
- `enabled`: log level `INFO`, looping `info(MSG)`, 102,400 calls per round; f_log uses the full pattern `[%level-%name]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m` (a `%m` simplified pattern is also compared below).

### disabled (4,000,000 calls per round)

| Threads | f_log ns/op | f_log calls/s |
| ---: | ---: | ---: |
| 1 | 29.5 | 33,855,677 |
| 2 | 15.9 | 62,853,205 |
| 4 | 10.3 | 97,392,973 |
| 8 | 9.0 | 111,170,417 |
| 16 | 5.8 | 171,899,296 |
| 32 | 5.4 | 183,583,386 |
| 64 | 5.2 | 192,110,133 |
| 128 | 4.6 | 215,296,157 |

### enabled (102,400 calls per round, full pattern)

| Threads | f_log ns/op | f_log calls/s |
| ---: | ---: | ---: |
| 1 | 2,958.3 | 338,033 |
| 2 | 1,286.4 | 777,392 |
| 4 | 574.8 | 1,739,839 |
| 8 | 728.1 | 1,373,428 |
| 16 | 1,204.3 | 830,330 |
| 32 | 1,121.4 | 891,782 |
| 64 | 1,313.7 | 761,195 |
| 128 | 1,781.3 | 561,383 |

- **Disabled level**: f_log goes from 29.5 ns/op at 1 thread to 4.6 ns/op at 128 threads (throughput 33.9M -> 215.3M calls/s); it flattens after 16-32 threads (the test machine has 22 vCPU).
- **Enabled output**: f_log peaks at 4 threads with 574.8 ns/op (1,739,839 calls/s); the `%m` simplified pattern shows the same trend (2-thread peak 2,430,763 calls/s, 128 threads 530,951 calls/s), indicating that the drop above 16 threads mainly comes from contention on the shared asynchronous queue and the single console consumer rather than date formatting.
- The benchmark uses a fixed total call count, so calls per thread shrink at high thread counts and thread creation/join is included in the timing; only the console appender is measured with output discarded to `/dev/null`, which does not represent file/network or real terminal I/O; high-thread results have scheduling noise.

### Reference: JDK 27 + Log4j2 2.26.1 (1-128 threads)

Measured on the same host with `Amazon Corretto 27.0.1.1.4` (OpenJDK 27.0.1.1+4-FR) and `Log4j2 2.26.1` (latest stable 2.x; the 3.0 line is currently beta and was not used), default JVM settings. Configuration: Console appender + AsyncAppender (`bufferSize=1024`, `blocking=true`), PatternLayout `[%p-%c]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m%n`, output redirected to `/dev/null`. The message and fixed total call counts match the tests above (disabled: 4,000,000 calls per round; enabled: 102,400 calls per round; disabled calls `debug(MSG)` at level ERROR, enabled calls `info(MSG)` at level INFO). For Java JIT, warmup uses one full round of `n` calls (f_log uses `n/10`), then 3 measured rounds report the median, sleeping 300ms after each round.

| Threads | disabled ns/op | disabled calls/s | enabled ns/op | enabled calls/s |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 0.5 | 1,878,294,940 | 845.8 | 1,182,343 |
| 2 | 0.7 | 1,348,191,300 | 1,079.4 | 926,477 |
| 4 | 0.4 | 2,846,195,171 | 1,446.2 | 691,468 |
| 8 | 0.5 | 2,046,113,254 | 2,835.2 | 352,710 |
| 16 | 0.7 | 1,372,017,363 | 3,648.0 | 274,122 |
| 32 | 1.3 | 748,420,645 | 6,122.0 | 163,344 |
| 64 | 2.0 | 491,007,263 | 6,605.4 | 151,391 |
| 128 | 3.5 | 287,999,666 | 11,181.7 | 89,432 |

- **disabled**: Log4j2 measures 0.4-3.5 ns/op. JDK JIT inlines/hoists the level check and the constant logging call, so the disabled path is close to an empty loop; with a fixed total call count, the 64/128-thread timings are dominated by Java thread creation/join (an empty 128-thread spawn measured about 12-17ms on this host, the same scale as the 13.9ms median at 128 threads). This column therefore reflects "JIT-optimized disabled calls + thread scheduling overhead" and is not directly comparable to the AOT-compiled f_log numbers.
- **enabled**: Log4j2 peaks at 1 thread with 1,182,343 calls/s (845.8 ns/op; 926,477 calls/s at 2 threads), then declines as threads increase, reaching 89,432 calls/s (11,181.7 ns/op) at 128 threads. Compared with the results above: at 1 thread Log4j2 is about 3.5x faster than f_log (338,033 calls/s); at 2 threads it is about 1.19x faster than f_log (777,392 calls/s); from 4 threads onward f_log takes the lead (at 4 threads f_log's 1,739,839 calls/s is about 2.5x Log4j2; at 128 threads f_log's 561,383 calls/s is about 6.3x Log4j2). Log4j2's high-thread decline is consistent with lock contention on the AsyncAppender queue (default buffer 1024, `blocking=true`) as producer threads increase; measurements above 16 threads show significant variance.
- Format difference: Log4j2 writes 143 bytes per line (3-digit milliseconds), while f_log's full pattern writes 149 bytes per line (9-digit nanoseconds); output sizes are in the same range.
