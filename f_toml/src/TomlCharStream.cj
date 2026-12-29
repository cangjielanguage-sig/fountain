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

import std.io.InputStream
import std.collection.ArrayList

/** 把已解码字符串当 UTF-8 字节流喂给 TomlCharStream（`parse(text)` 入口）。 */
internal class TextBytesInputStream <: InputStream {
    private let data: Array<Byte>
    private var pos: Int64 = 0

    init(text: String) {
        this.data = text.toArray()
    }

    public func read(buffer: Array<Byte>): Int64 {
        if (this.pos >= this.data.size) {
            return 0
        }
        var n = this.data.size - this.pos
        if (n > buffer.size) {
            n = buffer.size
        }
        this.data.copyTo(buffer, this.pos, 0, n)
        this.pos += n
        n
    }
}

/**
 * 严格 UTF-8 字符源。
 *
 * - 输入按需读取并严格解码；非法字节报 `InvalidUtf8`（位置为坏序列起点）；
 * - 文档开头至多一个 UTF-8 BOM 被忽略；
 * - CRLF 归一为 LF，孤立 CR 报 `Syntax`；
 * - `line` / `column` 为 1-based、按 Unicode 标量值计数（Tab 计 1 列），
 *   始终指向下一个未消费字符。
 */
internal class TomlCharStream {
    private let input: InputStream
    private var pending: Array<Byte> = []
    private var pendingPos: Int64 = 0
    private var byteBuf = Array<Byte>(8192, repeat: 0)
    private var bytePos: Int64 = 0
    private var byteLen: Int64 = 0
    private var byteEof: Bool = false
    private var runes = ArrayList<Rune>()
    private var normalizedEof: Bool = false

    var line: Int64 = 1
    var column: Int64 = 1

    init(input: InputStream) {
        this.input = input
        this.setupPrefix()
    }

    init(text: String) {
        this.input = TextBytesInputStream(text)
        this.setupPrefix()
    }

    private func setupPrefix(): Unit {
        let prefix = Array<Byte>(3, repeat: 0)
        var count: Int64 = 0
        let one = Array<Byte>(1, repeat: 0)
        while (count < 3) {
            let n = this.input.read(one)
            if (n <= 0) {
                break
            }
            prefix[count] = one[0]
            count++
        }
        var skip: Int64 = 0
        if (count == 3 && Int64(prefix[0]) == 0xEF && Int64(prefix[1]) == 0xBB && Int64(prefix[2]) == 0xBF) {
            skip = 3
        }
        let remaining = Array<Byte>(count - skip, repeat: 0)
        for (i in 0..(count - skip)) {
            remaining[i] = prefix[skip + i]
        }
        this.pending = remaining
        this.pendingPos = 0
    }

    private func readRawByte(): Int64 {
        if (this.pendingPos < this.pending.size) {
            let b = this.pending[this.pendingPos]
            this.pendingPos++
            return Int64(b)
        }
        while (this.bytePos >= this.byteLen) {
            if (this.byteEof) {
                return -1
            }
            let n = this.input.read(this.byteBuf)
            if (n <= 0) {
                this.byteEof = true
                return -1
            }
            this.bytePos = 0
            this.byteLen = n
        }
        let b = this.byteBuf[this.bytePos]
        this.bytePos++
        Int64(b)
    }

    private func readRune(errorLine: Int64, errorColumn: Int64): Int64 {
        let b0 = this.readRawByte()
        if (b0 < 0) {
            return -1
        }
        if (b0 < 0x80) {
            return b0
        }
        if (b0 >= 0xC2 && b0 <= 0xDF) {
            let b1 = this.readRawByte()
            if (b1 < 0x80 || b1 > 0xBF) {
                throw TomlException("非法 UTF-8 字节序列", errorLine, errorColumn, kind: TomlErrorKind.InvalidUtf8)
            }
            return ((b0 & 0x1F) << 6) | (b1 & 0x3F)
        }
        if (b0 >= 0xE0 && b0 <= 0xEF) {
            let b1 = this.readRawByte()
            let b2 = this.readRawByte()
            if (b1 < 0x80 || b1 > 0xBF || b2 < 0x80 || b2 > 0xBF) {
                throw TomlException("非法 UTF-8 字节序列", errorLine, errorColumn, kind: TomlErrorKind.InvalidUtf8)
            }
            if (b0 == 0xE0 && b1 < 0xA0) {
                throw TomlException("非法 UTF-8 字节序列（overlong）", errorLine, errorColumn, kind: TomlErrorKind.InvalidUtf8)
            }
            if (b0 == 0xED && b1 > 0x9F) {
                throw TomlException("非法 UTF-8 字节序列（代理区）", errorLine, errorColumn, kind: TomlErrorKind.InvalidUtf8)
            }
            return ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
        }
        if (b0 >= 0xF0 && b0 <= 0xF4) {
            let b1 = this.readRawByte()
            let b2 = this.readRawByte()
            let b3 = this.readRawByte()
            if (b1 < 0x80 || b1 > 0xBF || b2 < 0x80 || b2 > 0xBF || b3 < 0x80 || b3 > 0xBF) {
                throw TomlException("非法 UTF-8 字节序列", errorLine, errorColumn, kind: TomlErrorKind.InvalidUtf8)
            }
            if (b0 == 0xF0 && b1 < 0x90) {
                throw TomlException("非法 UTF-8 字节序列（overlong）", errorLine, errorColumn, kind: TomlErrorKind.InvalidUtf8)
            }
            if (b0 == 0xF4 && b1 > 0x8F) {
                throw TomlException("非法 UTF-8 字节序列（超出 U+10FFFF）", errorLine, errorColumn, kind: TomlErrorKind.InvalidUtf8)
            }
            return ((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F)
        }
        throw TomlException("非法 UTF-8 字节序列", errorLine, errorColumn, kind: TomlErrorKind.InvalidUtf8)
    }

    private func fillOne(): Bool {
        if (this.normalizedEof) {
            return false
        }
        var errorLine = this.line
        var errorColumn = this.column
        for (r in this.runes) {
            if (r.position() == 10) {
                errorLine++
                errorColumn = 1
            } else {
                errorColumn++
            }
        }
        let cp = this.readRune(errorLine, errorColumn)
        if (cp < 0) {
            this.normalizedEof = true
            return false
        }
        if (cp == 0x0D) {
            let next = this.readRawByte()
            if (next != 0x0A) {
                throw TomlException("非法换行：孤立的 CR", errorLine, errorColumn, kind: TomlErrorKind.Syntax)
            }
            this.runes.add(Rune(0x0A))
            return true
        }
        this.runes.add(Rune(cp))
        true
    }

    func peek(): ?Rune {
        this.peek(0)
    }

    func peek(offset: Int64): ?Rune {
        if (offset < 0) {
            return None
        }
        while (this.runes.size <= offset) {
            if (!this.fillOne()) {
                break
            }
        }
        if (offset < this.runes.size) {
            Some(this.runes[offset])
        } else {
            None
        }
    }

    func advance(): ?Rune {
        match (this.peek(0)) {
            case Some(r) =>
                this.runes.remove(at: 0)
                if (r.position() == 10) {
                    this.line++
                    this.column = 1
                } else {
                    this.column++
                }
                Some(r)
            case None => None
        }
    }

    func close(): Unit {
        if (let resource: Resource <- this.input) {
            resource.close()
        }
    }
}
