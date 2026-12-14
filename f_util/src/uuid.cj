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
package fountain::f_util

import std.convert.Parsable
import std.fs.{File, Directory, OpenMode}
import std.io.{SeekPosition, StringReader}
import std.math.numeric.BigInt
import std.sync.{AtomicUInt16, AtomicInt64, Mutex}
import std.time.{DateTime, TimeZone}
import stdx.crypto.crypto.*
import stdx.crypto.digest.{MD5, SHA1}
import fountain::f_base.{HashBuilder, StringGenerator}
import fountain::f_data.*
import fountain::f_data.exception.DataException
import fountain::f_exception.UnreachableException
import fountain::f_random.*
import fountain::f_util.exception.UUIDException

/**
 * reference https://www.ietf.org/archive/id/draft-ietf-uuidrev-rfc4122bis-00.html
 */
public struct UUID <: Hashable & LocalComparable<UUID> & ToString & Parsable<UUID> & DataParsable<UUID> & DataFields<UUID> {
    private let h: Int64
    /** RFC 4122bis 附录 B.2 预定义命名空间 */
    public static let NAMESPACE_DNS = parse('6ba7b810-9dad-11d1-80b4-00c04fd430c8')
    public static let NAMESPACE_URL = parse('6ba7b811-9dad-11d1-80b4-00c04fd430c8')
    public static let NAMESPACE_OID = parse('6ba7b812-9dad-11d1-80b4-00c04fd430c8')
    public static let NAMESPACE_X500 = parse('6ba7b814-9dad-11d1-80b4-00c04fd430c8')
    UUID(private let values!: Array<Byte> = Array<Byte>(16, repeat: 0)) {
        h = HashBuilder().append<Byte, Array<Byte>>(values).build()
    }
    /** local 构造：HashBuilder 的泛型 append 在 local 上下文无法实例化，
        这里复用它的整型混合函数 HashBuilder.doHash 逐字节累积；
        与普通构造（对整段数组做 append）结果不同，相等比较走 localCompare，不依赖 h */
    public exclave init(this @ local!, values: Array<Byte> @ local!) {
        this.values = values
        var hh = 0
        for (b in values) {
            hh = HashBuilder.doHash(hh, b.hashCode())
        }
        this.h = hh
    }


    /** 原始 16 字节（同包内测试与序列化使用，不对外暴露） */
    func rawValues(): Array<Byte> {
        values.clone()
    }
    public func toData(): Data {
        toString().toData()
    }
    public static func tryFromData(data: Data, flag: DataConversionFlag): Any {
        match(data){
            case x: DataAny => tryFromData(x.data, flag)
            case x: DataString => 
                match(UUID.tryParse(x.data)){
                    case Some(x) => x
                    case _ where (flag & IGNORE_FIELD_NOT_CONVERTABLE) > 0 => None<UUID>
                    case _ => throw DataException('data ${data} which type is ${TypeInfo.of(data)} cannot converted to UUID')
                }
            case _  where (flag & IGNORE_NONE) > 0 || (flag & IGNORE_FIELD_TYPE_NOT_MATCH) > 0 => None<UUID>
            case _ => throw DataException('data ${data} which type is ${TypeInfo.of(data)} cannot converted to UUID')
        }
    }

    public func hashCode(): Int64 {
        h
    }
    /**
     * local 实例的比较（f_base.LocalComparable）。
     *
     * 与普通 [compare] 同一语义：按 16 字节字典序。只对 local 视图调用，
     * 普通实例走 [compare]，避免把普通实例当 local 视图去碰非 Copyable 字段。
     */
    public func localCompare(this @ local?, other: UUID @ local?): Ordering {
        let v1 = this.values
        let v2 = other.values
        for (i in 0..16) {
            match (v1[i].compare(v2[i])) {
                case EQ => continue
                case x => return x
            }
        }
        Ordering.EQ
    }

    public static let Nil = UUID()
    public static let Max = UUID(values: Array<Byte>(16, repeat: 0xff))

    private static let hex = [r'0', r'1', r'2', r'3', r'4', r'5', r'6', r'7', r'8', r'9', r'a', r'b', r'c', r'd', r'e',
        r'f']
    public func toString(): String {
        toString(true)
    }
    private func toString(withDash: Bool) {
        //00 00 00 00-00 00-00 00-00 00-00 00 00 00 00 00
        //0  1  2  3  4  5  6  7  8  9  10 11 12 13 14 15
        let builder = StringGenerator()
        for (i in 0..values.size) {
            let v = values[i]
            builder.append(hex[Int64((v >> 4) & 0xf)])
            builder.append(hex[Int64(v & 0xf)])
            if (withDash && (i == 3 || i == 5 || i == 7 || i == 9)) {
                builder.append(r'-')
            }
        }
        builder.toString()
    }
    public func toString(radix: Int64) {
        if (radix == 16) {
            return toString(false)
        }
        BigInt(true, values).toString(radix: radix)
    }
    public func toHexString(): String {
        toString(false)
    }
    public prop version: Int64 {
        get() {
            Int64(values[6] >> 4)
        }
    }
    public prop timestampNanos: Int64 {
        get() {
            var n = 0
            match (version) {
                case 1 =>
                    n |= Int64(values[6] & 0xf)
                    n <<= 8
                    n |= Int64(values[7])
                    n <<= 8
                    n |= Int64(values[4])
                    n <<= 8
                    n |= Int64(values[5])
                    n <<= 8
                    n |= Int64(values[0])
                    n <<= 8
                    n |= Int64(values[1])
                    n <<= 8
                    n |= Int64(values[2])
                    n <<= 8
                    n |= Int64(values[3])
                case 6 =>
                    n |= Int64(values[0])
                    n <<= 8
                    n |= Int64(values[1])
                    n <<= 8
                    n |= Int64(values[2])
                    n <<= 8
                    n |= Int64(values[3])
                    n <<= 8
                    n |= Int64(values[4])
                    n <<= 8
                    n |= Int64(values[5])
                    n <<= 8
                    n |= Int64(values[6] & 0xf)
                    n <<= 8
                    n |= Int64(values[7])
                case 7 =>
                    n |= Int64(values[0])
                    n <<= 8
                    n |= Int64(values[1])
                    n <<= 8
                    n |= Int64(values[2])
                    n <<= 8
                    n |= Int64(values[3])
                    n <<= 8
                    n |= Int64(values[4])
                    n <<= 8
                    n |= Int64(values[5])
                    n <<= 8
                    n |= Int64(values[6] & 0xf)
                    n <<= 8
                    n |= Int64(values[7])
                    n * 10000
                case _ => 0
            }
            n * 100
        }
    }
    public prop timestamp: DateTime {
        get() {
            let v = version
            match (v) {
                case 7 => DateTime.UnixEpoch
                case 1 | 6 => TimestampSequenceBuilder.timeStart
                case _ => throw UUIDException("current version is without timestamp and version is ${v}")
            } + timestampNanos * Duration.nanosecond
        }
    }
    public prop variant: Int64 {
        get() {
            Int64(values[8] >> 6)
        }
    }
    public static func parse(uuid: String): UUID {
        tryParse(uuid).getOrThrow {IllegalArgumentException("error uuid ${uuid}")}
    }
    /** 把 local 实例的 16 字节拷成普通数组（local 面访问器共用） */
    private func toNormalFromLocal(this @ local?): Array<Byte> {
        let out = Array<Byte>(16, repeat: 0u8)
        for (i in 0..16) {
            let x: Byte = values[i]
            out[i] = x
        }
        out
    }

    /** local 面的版本号（prop 的 getter 不能带 local this） */
    public func versionLocal(this @ local?): Int64 {
        UUID(values: toNormalFromLocal()).version
    }

    /** local 面的 variant */
    public func variantLocal(this @ local?): Int64 {
        UUID(values: toNormalFromLocal()).variant
    }

    /** local 面的十六进制串（无连字符） */
    public func toHexStringLocal(this @ local?): String {
        UUID(values: toNormalFromLocal()).toHexString()
    }

    /** local 面的标准串（带连字符） */
    public func toStringLocal(this @ local?): String {
        UUID(values: toNormalFromLocal()).toString()
    }

    /**
     * local 面的时间戳：直接按字节解析。
     *
     * 不复用 timestamp 属性——它的 timestampNanos 会 Int64 溢出（n*10000 后再 n*100，
     * 再由 Duration.nanosecond 放大），当前对 v1/v6/v7 都会抛 OverflowException。
     */
    public func timestampLocal(this @ local?): DateTime {
        let b = toNormalFromLocal()
        func be(from: Int64, count: Int64): Int64 {
            var v = 0
            for (i in from..(from + count)) {
                v = (v << 8) | Int64(b[i])
            }
            v
        }
        match (b[6] >> 4) {
            case 7 => DateTime.UnixEpoch + Duration.millisecond * be(0, 6)
            case 1 =>
                let ticks = ((Int64(b[6] & 0xf) << 8 | Int64(b[7])) << 48) | (be(4, 2) << 32) | be(0, 4)
                TimestampSequenceBuilder.timeStart + Duration.millisecond * (ticks / 10_000)
            case 6 =>
                let ticks = (be(0, 4) << 28) | (be(4, 2) << 12) | (Int64(b[6] & 0xf) << 8 | Int64(b[7]))
                TimestampSequenceBuilder.timeStart + Duration.millisecond * (ticks / 10_000)
            case v => throw UUIDException('current version is without timestamp and version is ')
        }
    }

    /** 把普通 16 字节拷进 local 区域并构造 local 实例 */
    private exclave static func intoLocal(src: Array<Byte>): UUID @local! {
        let bytes = Array<Byte>(16, repeat: 0u8) @local!
        let n = if (src.size < 16) {
            src.size
        } else {
            16
        }
        src.copyTo(bytes, 0, 0, n)
        UUID(bytes) @local!
    }

    /** 把普通实例转成 local 实例（16 字节逐字节搬入 local 区域） */
    public exclave static func toLocal(value: UUID): UUID @local! {
        intoLocal(value.values)
    }

    /** 十六进制字符转半字节；非法字符抛 IllegalArgumentException */
    private static func hexNibble(r: Rune): Int64 {
        match (r) {
            case r'0' => 0
            case r'1' => 1
            case r'2' => 2
            case r'3' => 3
            case r'4' => 4
            case r'5' => 5
            case r'6' => 6
            case r'7' => 7
            case r'8' => 8
            case r'9' => 9
            case r'a' | r'A' => 10
            case r'b' | r'B' => 11
            case r'c' | r'C' => 12
            case r'd' | r'D' => 13
            case r'e' | r'E' => 14
            case r'f' | r'F' => 15
            case _ => throw IllegalArgumentException('error uuid')
        }
    }

    /** local 版本：解析（结果在调用方 local 区域内构造） */
    public exclave static func parse(uuid: String @local!): UUID @local! {
        if (uuid.size != 36) {
            throw IllegalArgumentException('error uuid')
        }
        let bytes = Array<Byte>(16, repeat: 0u8) @local!
        var bi = 0
        var hi = -1
        var pos = 0
        for (r in uuid.runes()) {
            pos += 1
            if (pos == 9 || pos == 14 || pos == 19 || pos == 24) {
                continue
            }
            let v = hexNibble(r)
            if (hi < 0) {
                hi = v
            } else {
                bytes[bi] = UInt8((hi << 4) | v)
                bi += 1
                hi = -1
            }
        }
        UUID(bytes) @local!
    }

    /** local 版本：解析失败返回 None（结果在 local 区域内构造） */
    public exclave static func tryParse(uuid: String @local!): ?UUID @local! {
        if (uuid.size != 36) {
            return None
        }
        let bytes = Array<Byte>(16, repeat: 0u8) @local!
        var bi = 0
        var hi = -1
        var pos = 0
        for (r in uuid.runes()) {
            pos += 1
            if (pos == 9 || pos == 14 || pos == 19 || pos == 24) {
                continue
            }
            let v = try {
                hexNibble(r)
            } catch (e: IllegalArgumentException) {
                return None
            }
            if (hi < 0) {
                hi = v
            } else {
                bytes[bi] = UInt8((hi << 4) | v)
                bi += 1
                hi = -1
            }
        }
        Some(UUID(bytes) @local!)
    }

    /** local 版 time-based（v1/v6）：内部用普通构建器取时间与序列，结果落在 local 区 */
    public exclave static func timeBasedLocal(timeLowFirst!: Bool = true): UUID @local! {
        intoLocal(timeBased(timeLowFirst: timeLowFirst).randomSeq.randomNode().values)
    }

    /** local 版随机 SHA1（v5） */
    public exclave static func randomSha1Local(bytes!: Int64 = 20): UUID @local! {
        intoLocal(randomSha1(bytes: bytes).values)
    }

    /** local 版本（version 3）：命名空间与名字都在 local 区域内 */
    public exclave static func md5(nameSpace: UUID @local!, name: String @local!): UUID @local! {
        let nsBytes = toNormalBytes(nameSpace.values)
        let nameBytes = toNormalBytes(name.toArray())
        intoLocal(md5(UUID(values: nsBytes), nameBytes).values)
    }

    /** local 版本（version 5）：命名空间与名字都在 local 区域内 */
    public exclave static func sha1(nameSpace: UUID @local!, name: String @local!): UUID @local! {
        let nsBytes = toNormalBytes(nameSpace.values)
        let nameBytes = toNormalBytes(name.toArray())
        intoLocal(sha1(UUID(values: nsBytes), nameBytes).values)
    }

    /** local 版本（version 4）：结果在调用方 local 区域内构造 */
    public exclave static func randomLocal(): UUID @local! {
        intoLocal(random().values)
    }

    /** local 版本（version 7） */
    public exclave static func unixTimeBasedLocal(): UUID @local! {
        intoLocal(unixTimeBased().values)
    }

    /** local 版本（version 8）：全程在 local 区域内完成 */
    /** 逐字节把 local 数组拷成普通数组（Byte 是 Copyable，可以逐元素搬） */
    private exclave static func toNormalBytes(src: Array<Byte> @local!): Array<Byte> {
        let out = Array<Byte>(src.size, repeat: 0u8)
        for (i in 0..src.size) {
            out[i] = src[i]
        }
        out
    }

    /** local 版本（version 5）：SHA1(nameSpace ‖ name)，name 取字节 */
    public exclave static func sha1Local(nameSpace: UUID @local!, name: Array<Byte> @local!): UUID @local! {
        let nsBytes = toNormalBytes(nameSpace.values)
        let nameBytes = toNormalBytes(name)
        intoLocal(sha1(UUID(values: nsBytes), nameBytes).values)
    }

    /** local 版本（version 3）：MD5(nameSpace ‖ name)，name 取字节 */
    public exclave static func md5Local(nameSpace: UUID @local!, name: Array<Byte> @local!): UUID @local! {
        let nsBytes = toNormalBytes(nameSpace.values)
        let nameBytes = toNormalBytes(name)
        intoLocal(md5(UUID(values: nsBytes), nameBytes).values)
    }

    public exclave static func customLocal(values: Array<Byte> @local!): UUID @local! {
        let bytes = Array<Byte>(16, repeat: 0u8) @local!
        let n = if (values.size < 16) {
            values.size
        } else {
            16
        }
        values.copyTo(bytes, 0, 0, n)
        bytes[6] = (bytes[6] & 0xf) | (8 << 4)
        bytes[8] = (bytes[8] & 0x3f) | (2 << 6)
        UUID(bytes) @local!
    }

    public static func tryParse(uuid: String): ?UUID {
        if (uuid.size != 36) {
            return None<UUID>
        }
        func doParse(c: Rune, i: Int64): UInt8 {
            match (c) {
                case r'0' => 0x0
                case r'1' => 0x1
                case r'2' => 0x2
                case r'3' => 0x3
                case r'4' => 0x4
                case r'5' => 0x5
                case r'6' => 0x6
                case r'7' => 0x7
                case r'8' => 0x8
                case r'9' => 0x9
                case r'a' => 0xa
                case r'b' => 0xb
                case r'c' => 0xc
                case r'd' => 0xd
                case r'e' => 0xe
                case r'f' => 0xf
                case r'-' where i == 4 || i == 6 || i == 8 || i == 10 => //i是按解析后的字节数组的索引
                    //00 00 00 00-00 00-00 00-00 00-00 00 00 00 00 00
                    //0  2  4  6  9  11 14 16 19 21 24 26 28 30 32 34 Rune
                    //0  1  2  3  4  5  6  7  8  9  10 11 12 13 14 15 array index
                    16
                case _ => 17
            }
        }
        var values = Array<Byte>(16, repeat: 0)
        let iterator = uuid.runes()
        var i = 0
        while (i < 16) { //这里不能用for-in
            var c = iterator.next()
            let b1 = match (c) {
                case Some(x) => doParse(x, i)
                case _ => return None<UUID>
            }
            if (b1 == 16) {
                continue
            } else if (b1 == 17) {
                return None<UUID>
            }
            c = iterator.next()
            let b2 = match (c) {
                case Some(x) => doParse(x, i)
                case _ => return None<UUID>
            }
            if (b2 == 16 || b2 == 17) {
                return None<UUID>
            }
            values[i] = (b1 << 4) | b2
            i++
        }
        if(values[8] >> 6 != 2){
            return None<UUID>
        }
        UUID(values: values)
    }
    /**
       version 1
       0                   1                   2                   3
       0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |                          time_low                             |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |       time_mid                | ver   | time_hi_and_version   |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |clk_seq_hi_res |  clk_seq_low  |         node (0-1)            |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |                         node (2-5)                            |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
     */
    /**
       version 2
       0                   1                   2                   3
       0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |                          time_low                             |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |       time_mid                | ver   | UID/GID_and_version   |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |clk_seq_hi_res |  clk_seq_low  |         node (0-1)            |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |                         node (2-5)                            |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
     */
    /**
       version 6
       0                   1                   2                   3
       0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |                           time_high                           |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |           time_mid            | ver   | time_low_and_version  |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |clk_seq_hi_res |  clk_seq_low  |         node (0-1)            |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |                         node (2-5)                            |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
     */
    public static func timeBased(timeLowFirst!: Bool = false): TimeBasedUUIDBuilder {
        TimeBasedUUIDBuilder(timeLowFirst)
    }
    /**
       version 3
       0                   1                   2                   3
       0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |                            md5_high                           |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |          md5_high             |  ver  |       md5_mid         |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |var|                        md5_low                            |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |                            md5_low                            |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
     */
    public static func md5(value: String): UUID {
        md5(value.unsafeBytes())
    }
    public static func randomMd5(bytes!: Int64 = 16): UUID {
        md5(ThreadLocalRandom.current.nextBytes(bytes))
    }
    public static func md5(value: Array<Byte>): UUID {
        let md5 = MD5()
        md5.write(value)
        var md = md5.finish()
        md[6] &= 0xf
        md[6] |= 3 << 4
        md[8] &= 0x3f
        md[8] |= 2 << 6
        UUID(values: md)
    }
    /**
     * RFC 4122bis 5.3：MD5(name_space ‖ name)，取全部 128 位，再打版本 3 与 variant。
     */
    public static func md5(nameSpace: UUID, name: String): UUID {
        md5(nameSpace, name.unsafeBytes())
    }
    public static func md5(nameSpace: UUID, name: Array<Byte>): UUID {
        let md5 = MD5()
        md5.write(nameSpace.values)
        md5.write(name)
        var md = md5.finish()
        md[6] &= 0xf
        md[6] |= 3 << 4
        md[8] &= 0x3f
        md[8] |= 2 << 6
        UUID(values: md)
    }

    /**
     * version 4
     */
    public static func random(): UUID {
        let rand = ThreadLocalRandom.current.nextBytes(16)
        rand[6] &= 0xf
        rand[6] |= 4 << 4
        rand[8] &= 0x3f
        rand[8] |= 2 << 6
        UUID(values: rand)
    }
    /**
       version 5
       0                   1                   2                   3
       0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |                            sha_high                           |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |          sha_high             |  ver  |       sha_mid         |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |var|                        sha_low                            |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |                            sha_low                            |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       最后的sha_low在原文是md5_low，此处应该是一个错误
     */
    public static func sha1(value: String): UUID {
        sha1(value.unsafeBytes())
    }
    public static func randomSha1(bytes!: Int64 = 20): UUID {
        sha1(ThreadLocalRandom.current.nextBytes(bytes))
    }
    public static func sha1(value: Array<Byte>): UUID {
        let sha1 = SHA1()
        sha1.write(value)
        let sha = sha1.finish()
        let values = Array<Byte>(16, repeat: 0u8)
        sha.copyTo(values, 0, 0, 6)
        values[6] = (sha[6] & 0xf) | (5 << 4)
        values[7] = sha[7]
        values[8] = sha[8] & 0x3f | (2 << 6)
        sha.copyTo(values, 9, 9, 7)
        UUID(values: values)
    }
    /**
     * RFC 4122bis 5.5：SHA1(name_space ‖ name)，取最左 128 位（多余 32 位丢弃），
     * 再打版本 5 与 variant。
     */
    public static func sha1(nameSpace: UUID, name: String): UUID {
        sha1(nameSpace, name.unsafeBytes())
    }
    public static func sha1(nameSpace: UUID, name: Array<Byte>): UUID {
        let sha1 = SHA1()
        sha1.write(nameSpace.values)
        sha1.write(name)
        let sha = sha1.finish()
        let values = Array<Byte>(16, repeat: 0u8)
        sha.copyTo(values, 0, 0, 6)
        values[6] = (sha[6] & 0xf) | (5 << 4)
        values[7] = sha[7]
        values[8] = sha[8] & 0x3f | (2 << 6)
        sha.copyTo(values, 9, 9, 7)
        UUID(values: values)
    }

    /**
       version 7
       0                   1                   2                   3
       0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |                           unix_ts_ms                          |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |          unix_ts_ms           |  ver  |       rand_a          |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |var|                        rand_b                             |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |                            rand_b                             |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
     */
    public static func unixTimeBased(): UUID {
        let millis = (DateTime.now() - DateTime.UnixEpoch).toMilliseconds()
        let rand = ThreadLocalRandom.current.nextBytes(10)
        let values = Array<Byte>(16, repeat: 0u8)
        for (i in 0 .. 6) {
            values[i] = UInt8((millis >> (40 - i * 8)) & 0xff)
        }
        values[6] = (rand[0] & 0xf) | (7 << 4)
        values[7] = rand[1]
        values[8] = (rand[2] & 0x3f) | (2 << 6)
        rand.copyTo(values, 3, 9, 7)
        UUID(values: values)
    }
    /**
       version 8
       0                   1                   2                   3
       0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |                           custom_a                            |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |          custom_a             |  ver  |       custom_b        |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |var|                       custom_c                            |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       |                           custom_c                            |
       +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
       只取参数的前16字节
     */
    public static func custom(values: Array<Byte>): UUID {
        let s = values.size
        let val = if (s < 16) {
            let v = Array<Byte>(16, repeat: 0u8)
            values.copyTo(v, 0, 0, s)
            v
        } else {
            values.clone(0 .. 16)
        }
        val[6] = (val[6] & 0xf) | (8 << 4)
        val[8] = (val[8] & 0x3f) | (2 << 6)
        UUID(values: val)
    }
}

public class TimeBasedUUIDBuilder <: Resource {
    private let seqGen = TimestampSequenceBuilder()
    private var version: Byte
    private var timestamp: Int64 = 0
    private var seq: UInt16 = 0
    private var uid: UInt32 = 0
    init(timeLowFirst: Bool) {
        version = if (timeLowFirst) {
            1
        } else {
            6
        }
    }
    public func isClosed(): Bool {
        seqGen.isClosed()
    }
    public func close(): Unit {
        seqGen.close()
    }
    public func registerSequenceGenerator(generator: (Int64) -> UInt16): This {
        seqGen.registerSequenceGenerator(generator)
        this
    }
    public func registerSequenceGenerator(): This {
        seqGen.registerSequenceGenerator()
        this
    }
    public func registerFileSequenceGenerator(): This {
        seqGen.registerFileSequenceGenerator()
        this
    }
    public prop randomSeq: TimeBasedUUIDBuilder {
        get() {
            genTimestampAndSequence(true)
            this
        }
    }
    public prop serialSeq: TimeBasedUUIDBuilder {
        get() {
            genTimestampAndSequence(false)
            this
        }
    }
    public func UID(uid: UInt32): TimeBasedUUIDBuilder {
        this.version = 2
        this.uid = uid
        this
    }
    public func GID(gid: UInt32): TimeBasedUUIDBuilder {
        UID(gid)
    }
    private func genTimestampAndSequence(randomSeq: Bool) {
        while (timestamp == 0 || seq == 0) {
            (timestamp, seq) = seqGen.timestampAndSequence(randomSeq)
        }
    }
    @When[os == 'Linux']
    public func eth0(){
        etherName('eth0')
    }
    @When[os == 'Linux']
    public func etherName(name: String): UUID {
        try(f = File('/sys/class/net/${name}/address', Read)){
            return ether(StringReader(f).readToEnd())
        }
        throw UnreachableException()
    }
    public func ether(ether: String): UUID {
        //00:00:00:00:00:00
        //0  1  2  3  4  5
        //0  3  6  9  12 15
        let itr = ether.runes()
        func parse(ch: ?Rune): Byte {
            match (ch) {
                case Some(c) => match (c) {
                    case r'0' => 0
                    case r'1' => 1
                    case r'2' => 2
                    case r'3' => 3
                    case r'4' => 4
                    case r'5' => 5
                    case r'6' => 6
                    case r'7' => 7
                    case r'8' => 8
                    case r'9' => 9
                    case r'a' | r'A' => 10
                    case r'b' | r'B' => 11
                    case r'c' | r'C' => 12
                    case r'd' | r'D' => 13
                    case r'e' | r'E' => 14
                    case r'f' | r'F' => 15
                    case _ => throw UnreachableException()
                }
                case _ => throw UnreachableException()
            }
        }
        generate {
            i =>
            var b = (parse(itr.next()) << 4) | (parse(itr.next()))
            if (i < 5) {
                itr.next()
            }
            b
        }
    }
    public func node(node: Int64): UUID {
        generate {
            i => UInt8((node >> (Int64(5 - i) * 8)) & 0xff)
        }
    }
    public func node(node: UInt64): UUID {
        generate {
            i => UInt8((node >> (UInt64(5 - i) * 8)) & 0xff)
        }
    }
    public func randomNode(): UUID {
        node(ThreadLocalRandom.current.nextBytes(6))
    }
    public func node(node: Array<Byte>): UUID {
        generate {i => node[i]}
    }
    private func generate(node: (Int64) -> Byte): UUID {
        let timeFn = if (version == 1 || version == 2) {
            timeLowFirst(timestamp)
        } else {
            timeHighFirst(timestamp)
        }
        UUID(
            values: Array<UInt8>(16) {
                i => if (i < 8) {
                    timeFn(i)
                } else if (i == 8) {
                    UInt8((seq >> 8) & 0x3f) | (0x2 << 6)
                } else if (i == 9) {
                    UInt8(seq & 0xff)
                } else {
                    node(i - 10)
                }
            })
    }
    private func timeLowFirst(timestamp: Int64): (Int64) -> Byte {
        {
            idx => if (idx < 4) {
                UInt8((timestamp >> ((3 - idx) * 8)) & 0xff)
            } else if(version == 1){
                match(idx){
                    case 4 => UInt8((timestamp >> 40) & 0xff)
                    case 5 => UInt8((timestamp >> 32) & 0xff)
                    case 6 => UInt8((timestamp >> 48) & 0xf) | (version << 4)
                    case 7 => UInt8((timestamp >> 52) & 0xff)
                    case _ => throw UnreachableException()
                }
            }else{
                match(idx){
                    case 4 => UInt8((uid >> 24) & 0xff)
                    case 5 => UInt8((uid >> 16) & 0xff)
                    case 6 => UInt8((uid >> 8) & 0x0f) | (version << 4)
                    case 7 => UInt8(uid & 0xff)
                    case _ => throw UnreachableException()
                }
            }
        }
    }
    public func timeHighFirst(timestamp: Int64): (Int64) -> Byte {
        {
            idx => if (idx < 4) {
                UInt8((timestamp >> ((7 - idx) * 8 - 4)) & 0xff)
            } else {
                match(idx){
                    case 4 => UInt8((timestamp >> 20) & 0xff)
                    case 5 => UInt8((timestamp >> 12) & 0xff)
                    case 6 => UInt8((timestamp >> 8) & 0xf) | (version << 4)
                    case 7 => UInt8(timestamp & 0xff)
                    case _ => throw UnreachableException()
                }
            }
        }
    }
}

public class TimestampSequenceBuilder <: Resource {
    private var seqGen: (Int64) -> UInt16
    private var closer: SequenceResource = SequenceResource.empty
    ~init(){
        closer.close()
    }
    init() {
        let seq = AtomicUInt16(0)
        seqGen = {_: Int64 => seq.fetchAdd(1)}
    }
    public func isClosed(): Bool {
        closer.isClosed()
    }
    public func close(): Unit {
        closer.close()
    }
    private func emptyCloser(){
        closer.close()
        closer = SequenceResource.empty
    }
    public func registerSequenceGenerator(generator: (Int64) -> UInt16) {
        emptyCloser()
        seqGen = generator
    }
    public func registerFileSequenceGenerator() {
        let dir = Directory.createTemp('/tmp')
        let file = File("${dir}/${DateTime.now().format('yyyyMMddHHmmssSSS')}", OpenMode.ReadWrite)
        closer.close()
        closer = SequenceResource({=> file.close()}, {=> file.isClosed()})
        seqGen = {
            timestamp =>
            let bytes = Array<Byte>(10, repeat: 0)
            var storedNanos = 0
            var seq = 0u16
            if (file.read(bytes) > 0) {
                for (i in 0..8) {
                    storedNanos |= Int64(bytes[i]) << ((7 - i) * 8)
                }
                seq = (UInt16(bytes[8]) << 8) | UInt16(bytes[9])
            }
            if (storedNanos >= timestamp) {
                seq
            } else {
                for (i in 0..8) {
                    bytes[i] = UInt8((timestamp >> ((7 - i) * 8)) & 0xff)
                }

                @OverflowWrapping
                func incr() {
                    seq++
                }
                incr()
                bytes[8] = UInt8(seq >> 8)
                bytes[9] = UInt8(seq & 0xff)
                let pos: SeekPosition = Begin(0)
                file.seek(pos)
                file.write(bytes)
                file.flush()
                file.seek(pos)
                seq
            }
        }
    }
    public func registerSequenceGenerator() {
        let lastNanos = AtomicInt64(0)
        let seq = AtomicUInt16(0)
        emptyCloser()
        seqGen = {
            timestamp =>
            let last = lastNanos.load()
            if (last >= timestamp) {
                seq.load()
            } else if (lastNanos.compareAndSwap(last, timestamp)) {
                seq.fetchAdd(1)
            } else {
                0
            }
        }
    }
    static let timeStart = DateTime.of(year: 1582, month: 10, dayOfMonth: 15, hour: 0, minute: 0, second: 0,
        nanosecond: 0, timeZone: TimeZone.UTC)
    private let mutex = Mutex()

    func timestampAndSequence(randomSeq: Bool): (Int64, UInt16) {
        synchronized(mutex) {
            // 1582 年至今的纳秒数超过 Int64 上限（约 292 年），必须拆成秒 + 纳秒余数
            let elapsed = DateTime.now() - timeStart
            let seconds = elapsed.toSeconds()
            let nanos = (elapsed - Duration.second * seconds).toNanoseconds()
            let timestamp = seconds * 10_000_000 + nanos / 100
            if (randomSeq) {
                (timestamp, ThreadLocalRandom.current.nextUInt16())
            } else {
                (timestamp, seqGen(timestamp))
            }
        }
    }
}
public struct SequenceResource <: Resource {
    static let empty = SequenceResource({=>}, {=> false})
    SequenceResource(
        private let closer: () -> Unit,
        private let isClosedFn: () -> Bool
    ){}
    public func isClosed(): Bool {
        isClosedFn()
    }
    public func close(): Unit {
        if(!isClosedFn()){
            closer()
        }
    }
}
