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
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.base.*

func encodeRawWithFilter(width: Int64, height: Int64, channels: Int64, pixels: Array<Byte>, filterForRow: (Int64) -> Int64): Array<Byte> {
    let rowBytes = width * channels
    let stride = rowBytes + 1
    let raw = Array<Byte>(stride * height, repeat: 0)
    var prev = Array<Byte>(rowBytes, repeat: 0)
    for (y in 0..height) {
        let f = filterForRow(y)
        let base = y * stride
        raw[base] = UInt8(f)
        let cur = Array<Byte>(rowBytes, repeat: 0)
        for (i in 0..rowBytes) {
            cur[i] = pixels[y * rowBytes + i]
        }
        for (i in 0..rowBytes) {
            let x = Int64(cur[i])
            let a: Int64 = if (i >= channels) { Int64(cur[i - channels]) } else { 0 }
            let b: Int64 = Int64(prev[i])
            let c: Int64 = if (i >= channels) { Int64(prev[i - channels]) } else { 0 }
            var pred: Int64 = 0
            match (f) {
                case 0 => pred = 0
                case 1 => pred = a
                case 2 => pred = b
                case 3 => pred = (a + b) / 2
                case 4 => pred = paeth(a, b, c)
                case _ => pred = 0
            }
            raw[base + 1 + i] = UInt8((x - pred) & 0xFF)
        }
        prev = cur
    }
    raw
}

func pngWithExtraChunks(width: Int64, height: Int64, colorType: Int64, raw: Array<Byte>, extra: Array<(String, Array<Byte>)>, includePlte: Bool): Array<Byte> {
    let out = ByteBuffer()
    out.write([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    let header = Array<Byte>(13, repeat: 0)
    writeU32BE(header, 0, width)
    writeU32BE(header, 4, height)
    header[8] = 8
    header[9] = UInt8(colorType)
    writeChunkTo(out, "IHDR", header)
    for (item in extra) {
        writeChunkTo(out, item[0], item[1])
    }
    let deflated = deflateBytes(raw)
    let idat = ArrayList<Byte>()
    idat.add(0x78); idat.add(0x9C)
    for (b in deflated) { idat.add(b) }
    let ad = Array<Byte>(4, repeat: 0)
    writeU32BE(ad, 0, adler32(raw))
    for (b in ad) { idat.add(b) }
    writeChunkTo(out, "IDAT", idat.toArray())
    writeChunkTo(out, "IEND", Array<Byte>())
    out.bytes()
}

func throwsGfx(fn: () -> Unit): GfxException {
    try {
        fn()
    } catch (e: GfxException) {
        return e
    }
    GfxException(GfxErrorKind.InvalidArgument, "no exception")
}

@Test
public class GfxPngTest {
    @TestCase
    public func encodeStructureAndDeterminism(): Unit {
        let b = Bitmap(2, 2)
        b.setPixel(0, 0, Rgba8(255, 0, 0, alpha: 255))
        b.setPixel(1, 0, Rgba8(0, 255, 0, alpha: 128))
        b.setPixel(0, 1, Rgba8(0, 0, 255, alpha: 0))
        b.setPixel(1, 1, Rgba8(250, 251, 252, alpha: 253))
        let bytes = PngEncoder.encode(b)
        @Assert(bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47)
        let bytes2 = PngEncoder.encode(b)
        @Assert(bytes.size == bytes2.size)
        for (i in 0..bytes.size) { @Assert(bytes[i] == bytes2[i]) }
        let decoded = PngDecoder.decode(bytes)
        @Assert(decoded.width == 2 && decoded.height == 2)
        for (y in 0..2) {
            for (x in 0..2) {
                let a = b.pixel(x, y)
                let c = decoded.pixel(x, y)
                @Assert(a.red == c.red && a.green == c.green && a.blue == c.blue && a.alpha == c.alpha)
            }
        }
    }

    @TestCase
    public func rgbGrayAndGrayAlphaEncodeDecode(): Unit {
        let b = Bitmap(2, 1)
        b.setPixel(0, 0, Rgba8(10, 20, 30, alpha: 255))
        b.setPixel(1, 0, Rgba8(200, 100, 50, alpha: 255))
        let rgb = PngDecoder.decode(PngEncoder.encodeRgb8(b))
        @Assert(rgb.pixel(0, 0).red == 10 && rgb.pixel(0, 0).green == 20 && rgb.pixel(0, 0).blue == 30)
        @Assert(rgb.pixel(1, 0).red == 200 && rgb.pixel(1, 0).green == 100 && rgb.pixel(1, 0).blue == 50)
        @Assert(rgb.pixel(0, 0).alpha == 255)

        let gray = PngDecoder.decode(PngEncoder.encodeGray(b))
        @Assert(gray.pixel(0, 0).red == gray.pixel(0, 0).green && gray.pixel(0, 0).green == gray.pixel(0, 0).blue)
        @Assert(gray.pixel(0, 0).alpha == 255)

        let b2 = Bitmap(2, 1)
        b2.setPixel(0, 0, Rgba8(80, 80, 80, alpha: 100))
        b2.setPixel(1, 0, Rgba8(240, 240, 240, alpha: 255))
        let ga = PngDecoder.decode(PngEncoder.encodeGrayAlpha(b2))
        @Assert(ga.pixel(0, 0).alpha == 100 && ga.pixel(0, 0).red == 80)
        @Assert(ga.pixel(1, 0).alpha == 255)
    }

    @TestCase
    public func decodeAllFilterTypes(): Unit {
        let channels: Int64 = 3
        let pixels: Array<Byte> = [
            10, 20, 30, 40, 50, 60,
            70, 80, 90, 100, 110, 120
        ]
        for (f in 1..=4) {
            let raw = encodeRawWithFilter(2, 2, channels, pixels, { y => if (y == 0) { 0 } else { f } })
            let png = buildPng(2, 2, 2, 8, 0, raw)
            let bmp = PngDecoder.decode(png)
            @Assert(bmp.pixel(0, 0).red == 10 && bmp.pixel(0, 0).green == 20 && bmp.pixel(0, 0).blue == 30)
            @Assert(bmp.pixel(1, 0).red == 40 && bmp.pixel(0, 1).red == 70)
            @Assert(bmp.pixel(1, 1).red == 100 && bmp.pixel(1, 1).green == 110 && bmp.pixel(1, 1).blue == 120)
        }
    }

    @TestCase
    public func indexedWithTrns(): Unit {
        let plte: Array<Byte> = [255, 0, 0, 0, 255, 0]
        let trns: Array<Byte> = [128]
        let raw: Array<Byte> = [0, 1, 0]  // 2x1, filter 0, indices 1, 0
        // 手工装配 PNG（含 PLTE + tRNS）
        let out = ByteBuffer()
        out.write([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let header = Array<Byte>(13, repeat: 0)
        writeU32BE(header, 0, 2)
        writeU32BE(header, 4, 1)
        header[8] = 8; header[9] = 3
        writeChunkTo(out, "IHDR", header)
        writeChunkTo(out, "PLTE", plte)
        writeChunkTo(out, "tRNS", trns)
        let deflated = deflateBytes(raw)
        let idat = ArrayList<Byte>()
        idat.add(0x78); idat.add(0x9C)
        for (b in deflated) { idat.add(b) }
        let ad = Array<Byte>(4, repeat: 0)
        writeU32BE(ad, 0, adler32(raw))
        for (b in ad) { idat.add(b) }
        writeChunkTo(out, "IDAT", idat.toArray())
        writeChunkTo(out, "IEND", Array<Byte>())
        let bmp = PngDecoder.decode(out.bytes())
        @Assert(bmp.pixel(0, 0).green == 255 && bmp.pixel(0, 0).alpha == 255)
        @Assert(bmp.pixel(1, 0).red == 255 && bmp.pixel(1, 0).alpha == 128)
    }

    @TestCase
    public func errorCases(): Unit {
        let b = Bitmap(2, 2)
        b.fill(Rgba8(1, 2, 3, alpha: 255))
        let good = PngEncoder.encode(b)

        let badSig = good[0..good.size]
        badSig[0] = 0
        let e1 = throwsGfx({ => PngDecoder.decode(badSig) })
        @Assert(e1.kind.toString() == "DecodeFailed" && e1.message.size > 0)

        let badCrc = good[0..good.size]
        badCrc[20] = UInt8((Int64(badCrc[20]) + 1) & 0xFF)
        let e2 = throwsGfx({ => PngDecoder.decode(badCrc) })
        @Assert(e2.kind.toString() == "DecodeFailed")

        let png16 = buildPng(2, 2, 6, 16, 0, Array<Byte>())
        let e3 = throwsGfx({ => PngDecoder.decode(png16) })
        @Assert(e3.kind.toString() == "Unsupported")

        let inter = buildPng(2, 2, 6, 8, 1, pngRaw(b))
        let e4 = throwsGfx({ => PngDecoder.decode(inter) })
        @Assert(e4.kind.toString() == "Unsupported")

        let trunc = good[0..good.size - 6]
        let e5 = throwsGfx({ => PngDecoder.decode(trunc) })
        @Assert(e5.kind.toString() == "DecodeFailed")

        // 未知关键块
        let pngUnknown = pngWithExtraChunks(1, 1, 6, [0, 0, 0, 0, 255], [("ABCD", [1, 2, 3])], true)
        let e6 = throwsGfx({ => PngDecoder.decode(pngUnknown) })
        @Assert(e6.kind.toString() == "DecodeFailed")

        // 索引 PNG 缺 PLTE
        let pngNoPlte = pngWithExtraChunks(1, 1, 3, [0, 0], Array<(String, Array<Byte>)>(), false)
        let e7 = throwsGfx({ => PngDecoder.decode(pngNoPlte) })
        @Assert(e7.kind.toString() == "DecodeFailed")

        let nonPng: Array<Byte> = [1, 2, 3, 4, 5]
        let e8 = throwsGfx({ => PngDecoder.decode(nonPng) })
        @Assert(e8.kind.toString() == "DecodeFailed")
    }

    @TestCase
    public func limitsAndBudget(): Unit {
        // 超大尺寸：只构造 IHDR + IEND（CRC 正确），解码应在分配前因尺寸超限拒绝
        let out = ByteBuffer()
        out.write([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let header = Array<Byte>(13, repeat: 0)
        writeU32BE(header, 0, 100000)
        writeU32BE(header, 4, 100000)
        header[8] = 8; header[9] = 6
        writeChunkTo(out, "IHDR", header)
        writeChunkTo(out, "IEND", Array<Byte>())
        let e1 = throwsGfx({ => PngDecoder.decode(out.bytes()) })
        @Assert(e1.kind.toString() == "SizeLimit")

        let b = Bitmap(4, 4)
        b.fill(Rgba8(5, 6, 7, alpha: 255))
        let png = PngEncoder.encode(b)
        let budget = DecodeBudget(20)
        let first = PngDecoder.decodeWithBudget(png, budget: Some(budget))
        @Assert(first.width == 4 && budget.remaining == 4)
        let e2 = throwsGfx({ => PngDecoder.decodeWithBudget(png, budget: Some(budget)) })
        @Assert(e2.kind.toString() == "SizeLimit")

        let lim = GfxLimits(maxDecodePixelsPerImage: 4)
        let e3 = throwsGfx({ => PngDecoder.decode(png, limits: lim) })
        @Assert(e3.kind.toString() == "SizeLimit")
    }
}

func pngRaw(b: Bitmap): Array<Byte> {
    let stride = b.width * 4 + 1
    let raw = Array<Byte>(stride * b.height, repeat: 0)
    for (y in 0..b.height) {
        let base = y * stride
        raw[base] = 0
        for (x in 0..b.width) {
            let idx = (y * b.width + x) * 4
            raw[base + 1 + x * 4] = b.pixels[idx]
            raw[base + 1 + x * 4 + 1] = b.pixels[idx + 1]
            raw[base + 1 + x * 4 + 2] = b.pixels[idx + 2]
            raw[base + 1 + x * 4 + 3] = b.pixels[idx + 3]
        }
    }
    raw
}
