/*
Copyright (c) 2027 WuJingrun（吴京润）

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
package fountain::f_font.ttf

/** 带边界检查的大端字节读取器；偏移相对 `base`，越界统一抛 `InvalidFont`。 */
class FontReader {
    let data: Array<Byte>
    let base: Int64
    let length: Int64

    init(data: Array<Byte>, base: Int64, length: Int64) {
        if (base < 0 || length < 0 || base > data.size || length > data.size - base) {
            throw FontException(InvalidFont, "表范围越界：base=${base}, length=${length}, size=${data.size}")
        }
        this.data = data
        this.base = base
        this.length = length
    }

    func ensure(off: Int64, n: Int64): Unit {
        if (off < 0 || n < 0 || off > this.length || n > this.length - off) {
            throw FontException(InvalidFont, "读取越界：offset=${off}, bytes=${n}, length=${this.length}")
        }
    }

    func u8(off: Int64): Int64 {
        this.ensure(off, 1)
        Int64(this.data[this.base + off])
    }

    func i8(off: Int64): Int64 {
        let v = this.u8(off)
        if (v >= 128) { v - 256 } else { v }
    }

    func u16(off: Int64): Int64 {
        this.ensure(off, 2)
        let hi = Int64(this.data[this.base + off])
        let lo = Int64(this.data[this.base + off + 1])
        (hi << 8) | lo
    }

    func i16(off: Int64): Int64 {
        let v = this.u16(off)
        if (v >= 32768) { v - 65536 } else { v }
    }

    func u32(off: Int64): Int64 {
        this.ensure(off, 4)
        let b0 = Int64(this.data[this.base + off])
        let b1 = Int64(this.data[this.base + off + 1])
        let b2 = Int64(this.data[this.base + off + 2])
        let b3 = Int64(this.data[this.base + off + 3])
        (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
    }

    func i32(off: Int64): Int64 {
        let v = this.u32(off)
        if (v >= 2147483648) { v - 4294967296 } else { v }
    }

    func f2dot14(off: Int64): Float64 {
        Float64(this.i16(off)) / 16384.0
    }

    func sub(off: Int64, len: Int64): FontReader {
        this.ensure(off, len)
        FontReader(this.data, this.base + off, len)
    }

    func copyBytes(off: Int64, len: Int64): Array<Byte> {
        this.ensure(off, len)
        let out = Array<Byte>(len, repeat: 0)
        for (i in 0..len) {
            out[i] = this.data[this.base + off + i]
        }
        out
    }
}
