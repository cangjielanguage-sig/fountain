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

import std.collection.ArrayDeque
import std.collection.concurrent.{ArrayBlockingQueue, ConcurrentHashMap}
import std.io.OutputStream
import std.sync.AtomicInt64
import std.time.DateTime
import stdx.log.{LogLevel, LogRecord}
import fountain::f_base.Console
import fountain::f_collection.*
import fountain::f_io.DummyOutputStream
import fountain::f_log.exception.LogException

private class LineBuffer {
    var data: Array<Byte> = Array<Byte>(256, repeat: 0)
    var len: Int64 = 0
    func append(bytes: Array<Byte>): Unit {
        let needed = len + bytes.size
        if (needed > data.size) {
            var cap = data.size * 2
            while (cap < needed) {
                cap *= 2
            }
            let nd = Array<Byte>(cap, repeat: 0)
            data.copyTo(nd, 0, 0, len)
            data = nd
        }
        bytes.copyTo(data, 0, len, bytes.size)
        len += bytes.size
    }
    func takeLine(): Array<Byte> {
        let result = Array<Byte>(len, repeat: 0)
        if (len > 0) {
            data.copyTo(result, 0, 0, len)
        }
        len = 0
        result
    }
}

private struct SyncQueueStream {
    let queue: ArrayBlockingQueue<Array<Byte>>
    let lineStream: SyncQueueOutputStream
    let output: OutputStream
    let refCount = AtomicInt64(0)
    init(output: OutputStream) {
        let bufSize = LoggerConfig.getAsyncBufSize()
        let capacity = if (bufSize > 0) { bufSize * 10 } else { 10240 }
        queue = ArrayBlockingQueue<Array<Byte>>(capacity)
        lineStream = SyncQueueOutputStream(queue, LoggerConfig.getAsyncTimeout(), LoggerConfig.getAsyncTimeoutPolicy())
        this.output = output
        remove(queue, output)
    }
    private static func remove(queue: ArrayBlockingQueue<Array<Byte>>, output: OutputStream): Unit {
        spawn {
            while (true) {
                try {
                    var line = queue.remove()
                    while (true) {
                        if (!(output is DummyOutputStream)) {
                            output.write(line)
                        }
                        if (let Some(_) <- queue.peek()) {
                            line = queue.remove()
                        } else {
                            break
                        }
                    }
                    if (!(output is DummyOutputStream)) {
                        output.flush()
                    }
                } catch (e: Exception) {
                    e.printStackTrace()
                }
            }
        }
    }
}

public abstract class AsyncLogger <: AbstractLogger {
    private static let queueMap = ConcurrentHashMap<String, SyncQueueStream>()
    protected var actualOutput: OutputStream
    private let queueTag: String
    public init(
        name: String,
        level: LogLevel,
        pattern: LogPattern,
        output: OutputStream,
        queueTag: String
    ) {
        super(name, level, pattern, confirmDummy(output, queueTag), queueTag)
        this.queueTag = queueTag
        this.actualOutput = output
    }
    public open func isClosed(): Bool {
        if(let r: Resource <- actualOutput){
            r.isClosed()
        }else{
            false
        }
    }
    private static func doClose(output: OutputStream, closable: Bool, tag: String): Unit {
        if(let Some(q) <- queueMap.get(tag) && q.refCount.fetchSub(1) == 1){
            while(q.queue.size > 0){
                sleep(Duration.Zero)// 循环次数可能很多，避免当前线程长时间占用CPU
            }
            sleep(Duration.microsecond * 100)// 等待写线程能够把最后一个字节数组写出
        }
        if(closable && let r: Resource <- output &&!r.isClosed()){
            r.close()
        }
        queueMap.remove(tag)
    }
    public open func close(): Unit {
        doClose(actualOutput, closable, queueTag)
    }
    private static func confirmDummy(output: OutputStream, tag: String): OutputStream {
        queueStream(output, tag).lineStream
    }
    private static func queueStream(output: OutputStream, tag: String): SyncQueueStream {
        let q = queueMap.computeIfAbsent(tag){
            SyncQueueStream(output)
        }
        q.refCount.fetchAdd(1)
        q
    }
    public open func log(record: LogRecord): Unit {
        if (logLevelEnabled(record.level)) {
            super.log(record)
        }
    }
    protected open func appendString(level: LogLevel, message: String, now: DateTime, tid: Int64, ex: ?Exception): Unit {
        if (logLevelEnabled(level)) {
            writeLine(level, message, now, tid, ex)
        }
    }
    protected open func append(level: LogLevel, message: () -> String, now: DateTime, tid: Int64, ex: Option<Exception>): Unit {
        if (logLevelEnabled(level)) {
            writeLine(level, message(), now, tid, ex)
        }
    }
}

public struct SyncQueueOutputStream <: OutputStream {
    private let queue: ArrayBlockingQueue<Array<Byte>>
    private let timeout: Duration
    private let policy: AsyncTimeoutPolicy
    private let buffer = ThreadLocal<LineBuffer>()
    init(queue: ArrayBlockingQueue<Array<Byte>>, timeout: Duration, policy: AsyncTimeoutPolicy) {
        this.queue = queue
        this.timeout = timeout
        this.policy = policy
    }
    private func addLine(line: Array<Byte>): Unit {
        while (!queue.add(line, timeout)) {
            match (policy) {
                case AlwaysWaiting => continue
                case Discard => return
                case Abort => throw LogException("to add for current logger is timeout ${timeout}")
            }
        }
    }
    public func write(bytes: Array<Byte>): Unit {
        if (bytes.size == 0) {
            return
        }
        if (bytes[0] == b'\0') {
            if (let Some(b) <- buffer.get()) {
                if (b.len > 0) {
                    addLine(b.takeLine())
                }
            }
            return
        }
        let b = if (let Some(x) <- buffer.get()) {
            x
        } else {
            let nb = LineBuffer()
            buffer.set(nb)
            nb
        }
        b.append(bytes)
    }
}
