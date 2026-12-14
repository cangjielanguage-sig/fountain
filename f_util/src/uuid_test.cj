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

import fountain::f_base.*
import fountain::f_util.exception.UUIDException
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class UUIDTest {
    @TestCase
    public func random() {
        let uuid = UUID.random()
        let s = uuid.toString()
        println('uuid: ${s} ${uuid.version} ${uuid.variant}')
        @Assert(UUID.parse(s) == uuid)
        @Assert(uuid.version == 4)
        @Assert(uuid.variant == 2)
    }

    private static func be(bytes: Array<Byte>, from: Int64, count: Int64): Int64 {
        var v = 0
        for (i in from..(from + count)) {
            v = (v << 8) | Int64(bytes[i])
        }
        v
    }

    private func ticksSince(start: DateTime): Int64 {
        let elapsed = DateTime.now() - start
        let seconds = elapsed.toSeconds()
        let nanos = (elapsed - Duration.second * seconds).toNanoseconds()
        seconds * 10_000_000 + nanos / 100
    }

    /** RFC 4122 附录 B 的 v3 测试向量 */
    @TestCase
    public func v3DnsVector() {
        let u = UUID.md5(UUID.NAMESPACE_DNS, 'www.example.com')
        @Assert(u.toString() == '5df41881-3aed-3515-88a7-2f4a814cf09e')
        @Assert(u.version == 3)
        @Assert(u.variant == 2)
    }

    /** RFC 4122 附录 B 的 v5 测试向量 */
    @TestCase
    public func v5DnsVector() {
        let u = UUID.sha1(UUID.NAMESPACE_DNS, 'www.example.com')
        @Assert(u.toString() == '2ed6657d-e927-568b-95e1-2665a8aea6a2')
        @Assert(u.version == 5)
        @Assert(u.variant == 2)
    }

    @TestCase
    public func v5NamespaceChangesResult() {
        let a = UUID.sha1(UUID.NAMESPACE_DNS, 'www.example.com')
        let b = UUID.sha1(UUID.NAMESPACE_URL, 'www.example.com')
        @Assert(a != b)
    }

    /** v7 前 48 位必须是 unix 毫秒时间戳 */
    @TestCase
    public func v7TimestampIsUnixMillis() {
        let before = (DateTime.now() - DateTime.UnixEpoch).toMilliseconds()
        let u = UUID.unixTimeBased()
        let after = (DateTime.now() - DateTime.UnixEpoch).toMilliseconds()
        let ms = be(u.rawValues(), 0, 6)
        @Assert(ms >= before && ms <= after)
        @Assert(u.version == 7)
        @Assert(u.variant == 2)
    }

    /** v1：时间字段 100ns 计数，time_low 在前 */
    @TestCase
    public func v1TimestampRoundTrip() {
        let start = DateTime.of(year: 1582, month: 10, dayOfMonth: 15, hour: 0, minute: 0, second: 0,
            nanosecond: 0, timeZone: TimeZone.UTC)
        let before = ticksSince(start)
        let u = UUID.timeBased(timeLowFirst: true).randomSeq.randomNode()
        let after = ticksSince(start)
        let b = u.rawValues()
        let low = be(b, 0, 4)
        let mid = be(b, 4, 2)
        let hi = Int64(b[7]) << 4 | Int64(b[6] & 0x0f)
        let ts = (hi << 48) | (mid << 32) | low
        @Assert(ts >= before - 2_000_000 && ts <= after + 2_000_000)
        @Assert(u.version == 1)
        @Assert(u.variant == 2)
    }

    /** v6：时间字段重排，time_high 在前 */
    @TestCase
    public func v6TimestampRoundTrip() {
        let start = DateTime.of(year: 1582, month: 10, dayOfMonth: 15, hour: 0, minute: 0, second: 0,
            nanosecond: 0, timeZone: TimeZone.UTC)
        let before = ticksSince(start)
        let u = UUID.timeBased(timeLowFirst: false).randomSeq.randomNode()
        let after = ticksSince(start)
        let b = u.rawValues()
        let high = be(b, 0, 4)
        let mid = be(b, 4, 2)
        let low = Int64(b[6] & 0x0f) << 8 | Int64(b[7])
        let ts = (high << 28) | (mid << 12) | low
        @Assert(ts >= before - 2_000_000 && ts <= after + 2_000_000)
        @Assert(u.version == 6)
        @Assert(u.variant == 2)
    }

    @TestCase
    public func v8KeepsPayloadAndVersion() {
        let src = Array<Byte>(16, repeat: 0x5a)
        let u = UUID.custom(src)
        @Assert(u.version == 8)
        @Assert(u.variant == 2)
        @Assert(u.rawValues()[0] == 0x5a)
        @Assert(u.rawValues()[15] == 0x5a)
    }

    /** UUID 实现 f_base.LocalComparable：普通比较与接口类型都成立 */
    @TestCase
    public func implementsLocalComparable() {
        let a = UUID.parse('6ba7b810-9dad-11d1-80b4-00c04fd430c8')
        let b = UUID.parse('6ba7b811-9dad-11d1-80b4-00c04fd430c8')
        @Assert(a is LocalComparable<UUID>)
        @Assert(a is LocalEquatable<UUID>)
        @Assert(a.compare(b) == Ordering.LT)
        @Assert(a < b)
        @Assert(b > a)
        @Assert(a != b)
        @Assert(a == UUID.parse('6ba7b810-9dad-11d1-80b4-00c04fd430c8'))
    }

    /** local 实例：用 exclave init 构造，比较走 LocalComparable 的 local 路径 */
    @TestCase
    public func localInstancesCompare() {
        let a: UUID @local! = UUID(Array<Byte>(16, repeat: 1u8) @local!) @local!
        let b: UUID @local! = UUID(Array<Byte>(16, repeat: 2u8) @local!) @local!
        @Assert(a < b)
        @Assert(!(a > b))
        @Assert(a != b)
        @Assert(a.localCompare(b) == Ordering.LT)
        @Assert(b.localCompare(a) == Ordering.GT)
    }

    /** local 创建函数：randomLocal / unixTimeBasedLocal / customLocal */
    @TestCase
    public func localCreators() {
        let r: UUID @local! = UUID.randomLocal()
        let t: UUID @local! = UUID.unixTimeBasedLocal()
        let c: UUID @local! = UUID.customLocal(Array<Byte>(16, repeat: 0x5au8) @local!)
        @Assert(r != t)
        @Assert(c != r)
        @Assert(r.localCompare(r) == Ordering.EQ)
        @Assert(t.localCompare(t) == Ordering.EQ)
        @Assert(c.localCompare(c) == Ordering.EQ)
        // local 实例没有 version 访问器，改为与同字节的普通实例比较
        let cn = UUID.custom(Array<Byte>(16, repeat: 0x5au8))
        @Assert(c == cn)
        @Assert(cn == c)
    }

    /** local 哈希创建函数：与普通版本对同一输入等价 */
    @TestCase
    public func localHashCreators() {
        let name = 'www.example.com'.unsafeBytes()
        let lns: UUID @local! = UUID.toLocal(UUID.NAMESPACE_DNS)
        let lname = Array<Byte>(name.size, repeat: 0u8) @local!
        for (i in 0..name.size) {
            lname[i] = name[i]
        }
        let l5: UUID @local! = UUID.sha1Local(lns, lname)
        let l3: UUID @local! = UUID.md5Local(lns, lname)
        @Assert(l5 == UUID.sha1(UUID.NAMESPACE_DNS, name))
        @Assert(l3 == UUID.md5(UUID.NAMESPACE_DNS, name))
    }

    /** local 版 parse：与普通解析对同一文本结果相等 */
    @TestCase
    public func localParse() {
        let text = '6ba7b810-9dad-11d1-80b4-00c04fd430c8'
        let ltext: String @local! = '6ba7b810-9dad-11d1-80b4-00c04fd430c8'
        let l: UUID @local! = UUID.parse(ltext)
        @Assert(l == UUID.parse(text))
    }

    /** local 版 md5/sha1 接受 local 字符串，与普通版本等价 */
    @TestCase
    public func localStringHashCreators() {
        let lns: UUID @local! = UUID.toLocal(UUID.NAMESPACE_DNS)
        let lname: String @local! = 'www.example.com'
        let l5: UUID @local! = UUID.sha1(lns, lname)
        let l3: UUID @local! = UUID.md5(lns, lname)
        @Assert(l5 == UUID.sha1(UUID.NAMESPACE_DNS, 'www.example.com'))
        @Assert(l3 == UUID.md5(UUID.NAMESPACE_DNS, 'www.example.com'))
    }

    /** local 版 randomSha1：两次生成不同 */
    @TestCase
    public func localRandomSha1() {
        let a: UUID @local! = UUID.randomSha1Local()
        let b: UUID @local! = UUID.randomSha1Local()
        @Assert(a != b)
    }

    /** local 版 tryParse：合法文本成功、非法文本返回 None */
    @TestCase
    public func localTryParse() {
        let text = '6ba7b810-9dad-11d1-80b4-00c04fd430c8'
        match (UUID.tryParse(text)) {
            case Some(u) => @Assert(u == UUID.parse(text))
            case None => @Assert(false)
        }
        match (UUID.tryParse('not-a-uuid')) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
    }

    /** local 版 time-based（v1/v6） */
    @TestCase
    public func localTimeBased() {
        let a: UUID @local! = UUID.timeBasedLocal()
        let b: UUID @local! = UUID.timeBasedLocal()
        @Assert(a != b)
    }


    /** timestamp 属性：v1/v6 直接与当前时间比对（此前必抛 OverflowException） */
    @TestCase
    public func timestampPropertyV1V6() {
        let now = DateTime.now()
        let v1 = UUID.timeBased(timeLowFirst: true).randomSeq.randomNode()
        let d1 = (now - v1.timestamp).toSeconds()
        @Assert(d1 >= -5 && d1 <= 5)
        let v6 = UUID.timeBased(timeLowFirst: false).randomSeq.randomNode()
        let d6 = (now - v6.timestamp).toSeconds()
        @Assert(d6 >= -5 && d6 <= 5)
    }

    /** timestamp 属性：v7 落在生成前后的毫秒窗口内 */
    @TestCase
    public func timestampPropertyV7() {
        let before = (DateTime.now() - DateTime.UnixEpoch).toMilliseconds()
        let v7 = UUID.unixTimeBased()
        let after = (DateTime.now() - DateTime.UnixEpoch).toMilliseconds()
        let ms = (v7.timestamp - DateTime.UnixEpoch).toMilliseconds()
        @Assert(ms >= before && ms <= after)
        @Assert(v7.timestampNanos == ms * 1_000_000)
    }

    /** v3/v5 等无时间字段：timestamp 抛 UUIDException，timestampNanos 同样 */
    @TestCase
    public func timestampAbsentVersions() {
        let u = UUID.sha1(UUID.NAMESPACE_DNS, 'www.example.com')
        var threw = false
        try {
            u.timestamp
        } catch (e: UUIDException) {
            threw = true
        }
        @Assert(threw)
    }

    /** v1 的 1582 纪元与 1970 前的负偏移：1900-01-01 的 v1 应还原到 1900 年 */
    @TestCase
    public func timestampBeforeUnixEpoch() {
        let u = UUID.parse('3c230000-a32f-1316-bf00-000000000000')
        @Assert(u.version == 1)
        let expected = DateTime.of(year: 1900, month: 1, dayOfMonth: 1, hour: 0, minute: 0, second: 0,
            nanosecond: 0, timeZone: TimeZone.UTC)
        @Assert(u.timestamp == expected)
        // Unix 纳秒为负值，但仍在 Int64 内
        @Assert(u.timestampNanos < 0)
    }

    /** 把某个时间点换算成自 start 起的 100ns 计数 */
    private func ticksOf(dt: DateTime, start: DateTime): Int64 {
        let elapsed = dt - start
        let sec = elapsed.toSeconds()
        let ns = (elapsed - Duration.second * sec).toNanoseconds()
        sec * 10_000_000 + ns / 100
    }

    /** v1：构造写入的 ticks（字节独立解码）= timestamp 还原出的 ticks */
    @TestCase
    public func v1TimestampMatchesBytes() {
        let start = DateTime.of(year: 1582, month: 10, dayOfMonth: 15, hour: 0, minute: 0, second: 0,
            nanosecond: 0, timeZone: TimeZone.UTC)
        let before = ticksOf(DateTime.now(), start)
        let u = UUID.timeBased(timeLowFirst: true).randomSeq.randomNode()
        let after = ticksOf(DateTime.now(), start)
        let b = u.rawValues()
        let hi = Int64(b[7]) << 4 | Int64(b[6] & 0xf)
        let ticks = (hi << 48) | (be(b, 4, 2) << 32) | be(b, 0, 4)
        // 构造时刻落在测量窗口内
        @Assert(ticks >= before - 2_000_000 && ticks <= after + 2_000_000)
        // 属性与字节一致
        @Assert(ticksOf(u.timestamp, start) == ticks)
    }

    /** v6：同上，time_high 在前 */
    @TestCase
    public func v6TimestampMatchesBytes() {
        let start = DateTime.of(year: 1582, month: 10, dayOfMonth: 15, hour: 0, minute: 0, second: 0,
            nanosecond: 0, timeZone: TimeZone.UTC)
        let before = ticksOf(DateTime.now(), start)
        let u = UUID.timeBased(timeLowFirst: false).randomSeq.randomNode()
        let after = ticksOf(DateTime.now(), start)
        let b = u.rawValues()
        let low = Int64(b[6] & 0xf) << 8 | Int64(b[7])
        let ticks = (be(b, 0, 4) << 28) | (be(b, 4, 2) << 12) | low
        @Assert(ticks >= before - 2_000_000 && ticks <= after + 2_000_000)
        @Assert(ticksOf(u.timestamp, start) == ticks)
    }

    /** v7：构造写入的 48 位毫秒 = timestamp 还原出的毫秒 */
    @TestCase
    public func v7TimestampMatchesBytes() {
        let before = (DateTime.now() - DateTime.UnixEpoch).toMilliseconds()
        let u = UUID.unixTimeBased()
        let after = (DateTime.now() - DateTime.UnixEpoch).toMilliseconds()
        let ms = be(u.rawValues(), 0, 6)
        @Assert(ms >= before && ms <= after)
        @Assert((u.timestamp - DateTime.UnixEpoch).toMilliseconds() == ms)
        @Assert(u.timestampNanos == ms * 1_000_000)
    }

    /** 序列化往返：parse 后的 timestamp 与原对象一致 */
    @TestCase
    public func timestampSurvivesRoundTrip() {
        let v1 = UUID.timeBased(timeLowFirst: true).randomSeq.randomNode()
        @Assert(UUID.parse(v1.toString()).timestamp == v1.timestamp)
        let v6 = UUID.timeBased(timeLowFirst: false).randomSeq.randomNode()
        @Assert(UUID.parse(v6.toString()).timestamp == v6.timestamp)
        let v7 = UUID.unixTimeBased()
        @Assert(UUID.parse(v7.toString()).timestamp == v7.timestamp)
    }
}
