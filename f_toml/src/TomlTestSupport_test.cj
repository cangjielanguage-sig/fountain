/*
Copyright (c) 2026 WuJingrun（吴京润）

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
package fountain::f_toml

import std.io.{InputStream, OutputStream}
import std.collection.ArrayList

/** 测试用内存输入流；可限制每次 read 返回的字节数，用于跨块边界测试。 */
internal class MemoryInputStream <: InputStream {
    private let data: Array<Byte>
    private let chunkSize: Int64
    private var pos: Int64 = 0
    var closeCount: Int64 = 0
    var readCount: Int64 = 0

    init(data: Array<Byte>, chunkSize!: Int64 = 0) {
        this.data = data
        this.chunkSize = chunkSize
    }

    init(text: String, chunkSize!: Int64 = 0) {
        this.data = text.toArray()
        this.chunkSize = chunkSize
    }

    public func read(buffer: Array<Byte>): Int64 {
        this.readCount++
        if (this.pos >= this.data.size) {
            return 0
        }
        var n = this.data.size - this.pos
        if (n > buffer.size) {
            n = buffer.size
        }
        if (this.chunkSize > 0 && n > this.chunkSize) {
            n = this.chunkSize
        }
        for (i in 0..n) {
            buffer[i] = this.data[this.pos + i]
        }
        this.pos += n
        n
    }

    public func close(): Unit {
        this.closeCount++
    }

    func consumed(): Int64 {
        this.pos
    }
}

/** 记录 close 次数的输入流（实现 Resource）。 */
internal class TrackingInputStream <: InputStream & Resource {
    private let data: Array<Byte>
    private let chunkSize: Int64
    private var pos: Int64 = 0
    var closeCount: Int64 = 0
    var readCount: Int64 = 0

    init(text: String, chunkSize!: Int64 = 0) {
        this.data = text.toArray()
        this.chunkSize = chunkSize
    }

    init(data: Array<Byte>, chunkSize!: Int64 = 0) {
        this.data = data
        this.chunkSize = chunkSize
    }

    public func read(buffer: Array<Byte>): Int64 {
        this.readCount++
        if (this.pos >= this.data.size) {
            return 0
        }
        var n = this.data.size - this.pos
        if (n > buffer.size) {
            n = buffer.size
        }
        if (this.chunkSize > 0 && n > this.chunkSize) {
            n = this.chunkSize
        }
        for (i in 0..n) {
            buffer[i] = this.data[this.pos + i]
        }
        this.pos += n
        n
    }

    public func close(): Unit {
        this.closeCount++
    }

    public func isClosed(): Bool {
        this.closeCount > 0
    }
}

/** 记录写入次数、flush 次数与全部字节的输出流。 */
internal class RecordingOutputStream <: OutputStream & Resource {
    private let sink = ArrayList<Byte>()
    var writeCount: Int64 = 0
    var flushCount: Int64 = 0
    var closeCount: Int64 = 0

    public func write(buffer: Array<Byte>): Unit {
        this.writeCount++
        this.sink.add(all: buffer)
    }

    public func flush(): Unit {
        this.flushCount++
    }

    public func close(): Unit {
        this.closeCount++
    }

    public func isClosed(): Bool {
        this.closeCount > 0
    }

    func bytes(): Array<Byte> {
        this.sink.toArray()
    }

    func text(): String {
        String.fromUtf8(this.sink.toArray())
    }

    func reset(): Unit {
        this.sink.clear()
        this.writeCount = 0
        this.flushCount = 0
    }
}

internal func assertTrue(cond: Bool, message: String): Unit {
    if (!cond) {
        fail(message)
    }
}

/** 断言抛出 TomlException，并可校验分类、行列号与消息片段。 */
internal func assertTomlError(
    body: () -> Unit,
    kind!: ?TomlErrorKind = None,
    line!: Int64 = -1,
    column!: Int64 = -1,
    fragment!: String = ""
): TomlException {
    try {
        body()
    } catch (e: TomlException) {
        if (let Some(k) <- kind) {
            assertTrue(e.kind == k, "错误分类应为 ${k}，实际为 ${e.kind}（${e.message}）")
        }
        if (line >= 0) {
            assertTrue(e.line == line, "错误行号应为 ${line}，实际为 ${e.line}（${e.message}）")
        }
        if (column >= 0) {
            assertTrue(e.column == column, "错误列号应为 ${column}，实际为 ${e.column}（${e.message}）")
        }
        if (fragment != "") {
            assertTrue(e.message.contains(fragment), "异常消息应包含「${fragment}」，实际为「${e.message}」")
        }
        return e
    }
    assertTrue(false, "应抛 TomlException，实际未抛")
    throw TomlException("unreachable")
}

internal func repeatText(text: String, times: Int64): String {
    let out = ArrayList<Rune>()
    for (_ in 0..times) {
        for (r in text.runes()) {
            out.add(r)
        }
    }
    String(out.toArray())
}

internal func joinStrings(items: Array<String>, sep!: String = ","): String {
    var out = ""
    for (i in 0..items.size) {
        if (i > 0) {
            out += sep
        }
        out += items[i]
    }
    out
}
