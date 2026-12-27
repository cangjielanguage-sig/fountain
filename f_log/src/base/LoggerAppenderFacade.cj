/*
Copyright (c) 2025 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
 */
package fountain::f_log.base

import std.sync.AtomicReference
import std.time.DateTime
import stdx.log.{LogLevel, LogRecord}
import fountain::f_io.DummyOutputStream

public class LoggerAppenderFacade <: AbstractLogger {
    private let appenders: AtomicReference<Box<Array<AbstractLogger>>>
    public init(name: String, appenders: Array<AbstractLogger>) {
        super(name, LogLevel.ALL, LogPattern.default, DummyOutputStream.THROW_ON_ACCESSING,
            'f_log.LoggerAppenderFacade_${name}')
        this.appenders = AtomicReference<Box<Array<AbstractLogger>>>(Box<Array<AbstractLogger>>(appenders))
    }
    private func loadAppenders(): Array<AbstractLogger> {
        appenders.load().value
    }
    func isEmpty(): Bool {
        loadAppenders().isEmpty()
    }
    public func logLevelEnabled(level: LogLevel): Bool {
        for (appender in loadAppenders() where appender.logLevelEnabled(level)) {
            return true
        }
        return false
    }
    public open func log(record: LogRecord): Unit {
        for (appender in loadAppenders()) {
            if (appender.logLevelEnabled(record.level)) {
                appender.log(record)
            }
        }
    }
    protected func appendString(level: LogLevel, message: String, now: DateTime, tid: Int64, ex: ?Exception): Unit {
        for (appender in loadAppenders()) {
            appender.appendString(level, message, now, tid, ex)
        }
    }
    protected func append(level: LogLevel, message: () -> String, now: DateTime, tid: Int64, ex: Option<Exception>): Unit {
        for (appender in loadAppenders()) {
            appender.append(level, message, now, tid, ex)
        }
    }
    public func close(): Unit {
        let appenders = loadAppenders()
        this.appenders.store(Box<Array<AbstractLogger>>([]))
        for (appender in appenders where !appender.isClosed()) {
            try {
                appender.close()
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
    }
}
