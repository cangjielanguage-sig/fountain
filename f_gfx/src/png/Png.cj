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
package fountain::f_gfx.png

import std.io.ByteBuffer
import std.collection.ArrayList
import stdx.compress.zlib.{CompressOutputStream, DecompressInputStream, WrapType}
import fountain::f_gfx.base.*

public class PngEncoder {
    public static func encode(bitmap: Bitmap): Array<Byte> {
        encodeColorType(bitmap, 6)
    }

    public static func encodeRgb8(bitmap: Bitmap): Array<Byte> {
        encodeColorType(bitmap, 2)
    }

    public static func encodeGray(bitmap: Bitmap): Array<Byte> {
        encodeColorType(bitmap, 0)
    }

    public static func encodeGrayAlpha(bitmap: Bitmap): Array<Byte> {
        encodeColorType(bitmap, 4)
    }

    static func encodeColorType(bitmap: Bitmap, colorType: Int64): Array<Byte> {
        let channels: Int64 = match (colorType) {
            case 0 => 1
            case 2 => 3
            case 4 => 2
            case 6 => 4
            case _ => throw GfxException(GfxErrorKind.Unsupported, "不支持的 PNG 颜色类型")
        }
        let rowBytes = bitmap.width * channels
        let stride = rowBytes + 1
        let raw = Array<Byte>(stride * bitmap.height, repeat: 0)
        for (y in 0..bitmap.height) {
            let base = y * stride
            raw[base] = 0
            for (x in 0..bitmap.width) {
                let idx = (y * bitmap.width + x) * 4
                let r = bitmap.pixels[idx]
                let g = bitmap.pixels[idx + 1]
                let b = bitmap.pixels[idx + 2]
                let a = bitmap.pixels[idx + 3]
                let gray = UInt8((Int64(r) + Int64(g) * 2 + Int64(b)) / 4)
                let dst = base + 1 + x * channels
                match (colorType) {
                    case 6 =>
                        raw[dst] = r; raw[dst + 1] = g; raw[dst + 2] = b; raw[dst + 3] = a
                    case 2 =>
                        raw[dst] = r; raw[dst + 1] = g; raw[dst + 2] = b
                    case 0 =>
                        raw[dst] = gray
                    case 4 =>
                        raw[dst] = gray; raw[dst + 1] = a
                    case _ => ()
                }
            }
        }
        buildPng(bitmap.width, bitmap.height, colorType, 8, 0, raw)
    }
}

public class DecodeBudget {
    public var remaining: Int64

    public init(totalPixels: Int64) {
        if (totalPixels <= 0) {
            throw GfxException(GfxErrorKind.InvalidArgument, "解码像素预算必须为正")
        }
        this.remaining = totalPixels
    }

    public func consume(pixels: Int64): Unit {
        if (pixels > this.remaining) {
            throw GfxException(GfxErrorKind.SizeLimit, "PNG 累计解码像素预算耗尽")
        }
        this.remaining -= pixels
    }
}

public class PngDecoder {
    public static func decode(bytes: Array<Byte>, limits!: GfxLimits = GFX_DEFAULT_LIMITS): Bitmap {
        decodeWithBudget(bytes, limits: limits, budget: None)
    }

    public static func decodeWithBudget(bytes: Array<Byte>, limits!: GfxLimits = GFX_DEFAULT_LIMITS, budget!: Option<DecodeBudget> = None): Bitmap {
        if (bytes.size > limits.maxPngStreamBytes) {
            throw GfxException(GfxErrorKind.SizeLimit, "PNG 流超过字节上限")
        }
        if (bytes.size < 8) {
            throw GfxException(GfxErrorKind.DecodeFailed, "PNG 数据过短")
        }
        let sig: Array<Byte> = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        for (i in 0..8) {
            if (bytes[i] != sig[i]) {
                throw GfxException(GfxErrorKind.DecodeFailed, "PNG 签名错误")
            }
        }
        var offset = 8
        var width: Int64 = 0
        var height: Int64 = 0
        var bitDepth: Int64 = 0
        var colorType: Int64 = -1
        var interlace: Int64 = 0
        var sawIhdr = false
        var sawIend = false
        let idat = ArrayList<Byte>()
        let palette = ArrayList<Byte>()
        let trns = ArrayList<Byte>()
        while (offset + 12 <= bytes.size) {
            let length = readU32BE(bytes, offset)
            if (length < 0 || offset + 12 + length > bytes.size) {
                throw GfxException(GfxErrorKind.DecodeFailed, "PNG 块长度越界")
            }
            let kindOffset = offset + 4
            let chunkType = String.fromUtf8(bytes[kindOffset..kindOffset + 4])
            let dataStart = offset + 8
            let dataEnd = dataStart + length
            let storedCrc = readU32BE(bytes, dataEnd)
            let computed = crc32Range(bytes, kindOffset, dataEnd)
            if (storedCrc != computed) {
                throw GfxException(GfxErrorKind.DecodeFailed, "PNG 块 CRC 校验失败：${chunkType}")
            }
            if (chunkType == "IHDR") {
                if (length != 13) {
                    throw GfxException(GfxErrorKind.DecodeFailed, "IHDR 长度非法")
                }
                let w = readU32BE(bytes, dataStart)
                let h = readU32BE(bytes, dataStart + 4)
                if (w <= 0 || h <= 0) {
                    throw GfxException(GfxErrorKind.DecodeFailed, "PNG 宽高非法")
                }
                if (w > 0x7FFFFFFF || h > 0x7FFFFFFF || w > limits.maxDecodePixelsPerImage / h) {
                    throw GfxException(GfxErrorKind.SizeLimit, "PNG 像素数超过单图上限")
                }
                width = w
                height = h
                bitDepth = Int64(bytes[dataStart + 8])
                colorType = Int64(bytes[dataStart + 9])
                let compression = Int64(bytes[dataStart + 10])
                let filter = Int64(bytes[dataStart + 11])
                interlace = Int64(bytes[dataStart + 12])
                if (bitDepth != 8) {
                    throw GfxException(GfxErrorKind.Unsupported, "仅支持 8 位 PNG（bitDepth=${bitDepth}）")
                }
                if (colorType != 0 && colorType != 2 && colorType != 3 && colorType != 4 && colorType != 6) {
                    throw GfxException(GfxErrorKind.Unsupported, "不支持的 PNG 颜色类型：${colorType}")
                }
                if (compression != 0 || filter != 0) {
                    throw GfxException(GfxErrorKind.DecodeFailed, "PNG 压缩/过滤方法非法")
                }
                if (interlace != 0) {
                    throw GfxException(GfxErrorKind.Unsupported, "不支持隔行 PNG")
                }
                sawIhdr = true
            } else if (chunkType == "PLTE") {
                for (i in dataStart..dataEnd) { palette.add(bytes[i]) }
            } else if (chunkType == "tRNS") {
                for (i in dataStart..dataEnd) { trns.add(bytes[i]) }
            } else if (chunkType == "IDAT") {
                for (i in dataStart..dataEnd) { idat.add(bytes[i]) }
            } else if (chunkType == "IEND") {
                sawIend = true
                offset = dataEnd + 4
                break
            } else if (isCriticalChunk(chunkType)) {
                throw GfxException(GfxErrorKind.DecodeFailed, "未知关键块：${chunkType}")
            }
            offset = dataEnd + 4
        }
        if (!sawIhdr) {
            throw GfxException(GfxErrorKind.DecodeFailed, "PNG 缺少 IHDR")
        }
        if (!sawIend) {
            throw GfxException(GfxErrorKind.DecodeFailed, "PNG 缺少 IEND")
        }
        if (colorType == 3 && palette.size == 0) {
            throw GfxException(GfxErrorKind.DecodeFailed, "索引 PNG 缺少 PLTE")
        }
        if (colorType == 3 && palette.size % 3 != 0) {
            throw GfxException(GfxErrorKind.DecodeFailed, "PLTE 长度不是 3 的倍数")
        }
        let pixelsCount = width * height
        match (budget) {
            case Some(b) => b.consume(pixelsCount)
            case None => ()
        }
        let channels: Int64 = match (colorType) {
            case 0 => 1
            case 2 => 3
            case 3 => 1
            case 4 => 2
            case 6 => 4
            case _ => 1
        }
        let rowBytes = width * channels
        let expected = height * (1 + rowBytes)
        let idatBytes = idat.toArray()
        if (idatBytes.size < 6) {
            throw GfxException(GfxErrorKind.DecodeFailed, "IDAT 数据过短")
        }
        let raw = inflateZlib(idatBytes, expected)
        let bitmap = Bitmap(width, height)
        var prev = Array<Byte>(rowBytes, repeat: 0)
        for (y in 0..height) {
            let base = y * (1 + rowBytes)
            let filterType = Int64(raw[base])
            let cur = Array<Byte>(rowBytes, repeat: 0)
            for (i in 0..rowBytes) {
                let x = Int64(raw[base + 1 + i])
                let a: Int64 = if (i >= channels) { Int64(cur[i - channels]) } else { 0 }
                let b: Int64 = Int64(prev[i])
                let c: Int64 = if (i >= channels) { Int64(prev[i - channels]) } else { 0 }
                var value: Int64 = 0
                match (filterType) {
                    case 0 => value = x
                    case 1 => value = x + a
                    case 2 => value = x + b
                    case 3 => value = x + (a + b) / 2
                    case 4 => value = x + paeth(a, b, c)
                    case _ => throw GfxException(GfxErrorKind.DecodeFailed, "未知 PNG filter：${filterType}")
                }
                cur[i] = UInt8(value & 0xFF)
            }
            for (x in 0..width) {
                let si = x * channels
                var r: UInt8 = 0
                var g: UInt8 = 0
                var b: UInt8 = 0
                var a: UInt8 = 255
                match (colorType) {
                    case 0 =>
                        r = cur[si]; g = r; b = r
                    case 2 =>
                        r = cur[si]; g = cur[si + 1]; b = cur[si + 2]
                    case 3 =>
                        let pi = Int64(cur[si])
                        if (pi >= palette.size / 3) {
                            throw GfxException(GfxErrorKind.DecodeFailed, "PNG 索引越界")
                        }
                        r = palette[pi * 3]; g = palette[pi * 3 + 1]; b = palette[pi * 3 + 2]
                        if (pi < trns.size) { a = trns[pi] }
                    case 4 =>
                        r = cur[si]; g = r; b = r; a = cur[si + 1]
                    case 6 =>
                        r = cur[si]; g = cur[si + 1]; b = cur[si + 2]; a = cur[si + 3]
                    case _ => ()
                }
                bitmap.setPixel(x, y, Rgba8(r, g, b, alpha: a))
            }
            prev = cur
        }
        bitmap
    }
}

internal func buildPng(width: Int64, height: Int64, colorType: Int64, bitDepth: Int64, interlace: Int64, raw: Array<Byte>): Array<Byte> {
    let out = ByteBuffer()
    out.write([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    let header = Array<Byte>(13, repeat: 0)
    writeU32BE(header, 0, width)
    writeU32BE(header, 4, height)
    header[8] = UInt8(bitDepth)
    header[9] = UInt8(colorType)
    header[10] = 0
    header[11] = 0
    header[12] = UInt8(interlace)
    writeChunkTo(out, "IHDR", header)
    let deflated = deflateBytes(raw)
    let idat = ArrayList<Byte>()
    idat.add(0x78); idat.add(0x9C)
    for (b in deflated) { idat.add(b) }
    let adler = adler32(raw)
    let ab = Array<Byte>(4, repeat: 0)
    writeU32BE(ab, 0, adler)
    for (b in ab) { idat.add(b) }
    writeChunkTo(out, "IDAT", idat.toArray())
    writeChunkTo(out, "IEND", Array<Byte>())
    out.bytes()
}

internal func writeChunkTo(out: ByteBuffer, kind: String, data: Array<Byte>): Unit {
    let len = Array<Byte>(4, repeat: 0)
    writeU32BE(len, 0, Int64(data.size))
    out.write(len)
    let kb = asciiBytes(kind)
    out.write(kb)
    out.write(data)
    let combined = Array<Byte>(kb.size + data.size, repeat: 0)
    var i = 0
    for (b in kb) { combined[i] = b; i += 1 }
    for (b in data) { combined[i] = b; i += 1 }
    let crc = crc32Array(combined, 0, combined.size)
    let cb = Array<Byte>(4, repeat: 0)
    writeU32BE(cb, 0, crc)
    out.write(cb)
}

func asciiBytes(s: String): Array<Byte> {
    let arr = Array<Byte>(s.size, repeat: 0)
    for (i in 0..s.size) {
        arr[i] = UInt8(UInt32(s[i]) & 0xFF)
    }
    arr
}

internal func writeU32BE(target: Array<Byte>, offset: Int64, value: Int64): Unit {
    let v = value & 0xFFFFFFFF
    target[offset] = UInt8((v >> 24) & 0xFF)
    target[offset + 1] = UInt8((v >> 16) & 0xFF)
    target[offset + 2] = UInt8((v >> 8) & 0xFF)
    target[offset + 3] = UInt8(v & 0xFF)
}

internal func readU32BE(bytes: Array<Byte>, offset: Int64): Int64 {
    Int64(bytes[offset]) * 16777216 + Int64(bytes[offset + 1]) * 65536 +
        Int64(bytes[offset + 2]) * 256 + Int64(bytes[offset + 3])
}

internal func crc32Range(bytes: Array<Byte>, start: Int64, end: Int64): Int64 {
    crc32Array(bytes, start, end)
}

internal func crc32Array(bytes: Array<Byte>, start: Int64, end: Int64): Int64 {
    var crc: Int64 = 0xFFFFFFFF
    for (i in start..end) {
        crc = crc ^ Int64(bytes[i])
        for (_ in 0..8) {
            if ((crc & 1) != 0) {
                crc = (crc >> 1) ^ 0xEDB88320
            } else {
                crc = crc >> 1
            }
        }
    }
    (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF
}

internal func adler32(data: Array<Byte>): Int64 {
    var a: Int64 = 1
    var b: Int64 = 0
    for (byte in data) {
        a = (a + Int64(byte)) % 65521
        b = (b + a) % 65521
    }
    b * 65536 + a
}

internal func deflateBytes(data: Array<Byte>): Array<Byte> {
    let buffer = ByteBuffer()
    let compressor = CompressOutputStream(buffer, wrap: WrapType.DeflateFormat)
    compressor.write(data)
    compressor.close()
    buffer.bytes()
}

internal func inflateZlib(data: Array<Byte>, expected: Int64): Array<Byte> {
    if (data.size < 6) {
        throw GfxException(GfxErrorKind.DecodeFailed, "zlib 数据过短")
    }
    let cmf = Int64(data[0])
    let flg = Int64(data[1])
    if ((cmf & 0x0F) != 8) {
        throw GfxException(GfxErrorKind.DecodeFailed, "zlib 压缩方法非法")
    }
    if (((cmf * 256 + flg) % 31) != 0) {
        throw GfxException(GfxErrorKind.DecodeFailed, "zlib 头校验失败")
    }
    if ((flg & 0x20) != 0) {
        throw GfxException(GfxErrorKind.Unsupported, "不支持带预置字典的 zlib 数据")
    }
    let expectedAdler = readU32BE(data, data.size - 4)
    let body = data[2..data.size - 4]
    let input = ByteBuffer(body)
    let decompressor = DecompressInputStream(input, wrap: WrapType.DeflateFormat, bufLen: 4096)
    let out = ByteBuffer()
    let buf = Array<Byte>(4096, repeat: 0)
    var totalRead: Int64 = 0
    while (true) {
        let n = decompressor.read(buf)
        if (n <= 0) { break }
        totalRead += n
        if (totalRead > expected) {
            throw GfxException(GfxErrorKind.DecodeFailed, "PNG 解压数据超过预期长度")
        }
        out.write(buf[0..n])
    }
    decompressor.close()
    let raw = out.bytes()
    if (raw.size != expected) {
        throw GfxException(GfxErrorKind.DecodeFailed, "PNG 解压长度不符：${raw.size} != ${expected}")
    }
    if (adler32(raw) != expectedAdler) {
        throw GfxException(GfxErrorKind.DecodeFailed, "PNG Adler-32 校验失败")
    }
    raw
}

func paeth(a: Int64, b: Int64, c: Int64): Int64 {
    let p = a + b - c
    let pa = if (p >= a) { p - a } else { a - p }
    let pb = if (p >= b) { p - b } else { b - p }
    let pc = if (p >= c) { p - c } else { c - p }
    if (pa <= pb && pa <= pc) { a } else if (pb <= pc) { b } else { c }
}

func isCriticalChunk(chunkType: String): Bool {
    if (chunkType.size == 0) { return true }
    // 首字母小写为辅助块
    let first = UInt8(chunkType[0])
    first >= 65 && first <= 90
}
