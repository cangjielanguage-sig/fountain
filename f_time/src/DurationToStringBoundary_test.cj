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
package fountain::f_time

import std.unittest.*
import std.unittest.testmacro.*

/**
 * f_time 里与 Duration 字符串形态相关的边界用例。
 *
 * 说明：f_time 自身不实现 `Duration.parse`（该 static func 由 f_data 的
 * `extend Duration <: DataParsable` 提供，而 f_data 依赖 f_time，反向不能引），
 * 所以这里锁 `Duration.toString()` 的格式契约，以及 f_time 对 Duration 的扩展；
 * parse 往返用例见 f_data/src/base/DurationParseBoundary_test.cj。
 */
@Test
public class DurationToStringBoundaryTest {
    @TestCase
    public func testCanonicalUnits(): Unit {
        @Assert("0s", Duration.Zero.toString())
        @Assert("1ns", Duration.nanosecond.toString())
        @Assert("1us", Duration.microsecond.toString())
        @Assert("1ms", Duration.millisecond.toString())
        @Assert("1s", Duration.second.toString())
        @Assert("1m", Duration.minute.toString())
        @Assert("1h", Duration.hour.toString())
        @Assert("1d", Duration.day.toString())
    }

    @TestCase
    public func testCompoundAndCarry(): Unit {
        // 90 秒必须进位成 1m30s，而不是 90s
        @Assert("1m30s", (Duration.second * 90).toString())
        // 1000ms 必须归一到 1s
        @Assert("1s", (Duration.millisecond * 1000).toString())
        @Assert("1s1ns", (Duration.second + Duration.nanosecond).toString())
        @Assert("1ms1us1ns",
            (Duration.millisecond + Duration.microsecond + Duration.nanosecond).toString())
        @Assert("1d2h3m4s5ms6us7ns",
            (Duration.day + Duration.hour * 2 + Duration.minute * 3 + Duration.second * 4 +
                Duration.millisecond * 5 + Duration.microsecond * 6 +
                Duration.nanosecond * 7).toString())
    }

    @TestCase
    public func testNegativeFormatting(): Unit {
        @Assert("-1ns", (Duration.nanosecond * -1).toString())
        @Assert("-1s", (Duration.second * -1).toString())
        @Assert("-1m30s", (Duration.second * -90).toString())
        // -1s + 1ns = -999ms999us999ns，负值也必须是「绝对值」形式
        @Assert("-999ms999us999ns",
            (Duration.second * -1 + Duration.nanosecond).toString())
        // -1s - 1ns = -1s1ns
        @Assert("-1s1ns",
            (Duration.second * -1 + Duration.nanosecond * -1).toString())
    }

    @TestCase
    public func testLimits(): Unit {
        @Assert("-106751991167300d15h30m8s", Duration.Min.toString())
        @Assert("106751991167300d15h30m7s999ms999us999ns", Duration.Max.toString())
        @Assert("-106751991167300d15h30m7s999ms999us999ns",
            (Duration.Min + Duration.nanosecond).toString())
    }

    @TestCase
    public func testDurationExtensionBeforeAfter(): Unit {
        let base = DateTime.ofUTC(year: 2024, month: 1, dayOfMonth: 15)
        @Assert(base - Duration.day, Duration.day.before(base))
        @Assert(base + Duration.day, Duration.day.after(base))
        @Assert(base - Duration.nanosecond, Duration.nanosecond.before(base))
        @Assert(base + Duration.nanosecond, Duration.nanosecond.after(base))
    }

    @TestCase
    public func testTimeUnitDurationBoundary(): Unit {
        // 定长单位：Some
        match (1.day.duration) {
            case Some(d) => @Assert(Duration.day, d)
            case None => @Assert("Some(1d)", "None")
        }
        match (1.nanosecond.duration) {
            case Some(d) => @Assert(Duration.nanosecond, d)
            case None => @Assert("Some(1ns)", "None")
        }
        // 不定长单位：文档承诺 None
        @Assert(true, 1.week.duration.isNone())
        @Assert(true, TU.MONTH.duration(1).isNone())
        @Assert(true, TU.YEAR.duration(1).isNone())
    }

    @TestCase
    public func testTimeUnitParseToStringRoundTrip(): Unit {
        for (u in [
            TU.NANOSECOND, TU.MICROSECOND, TU.MILLISECOND, TU.SECOND, TU.MINUTE,
            TU.HOUR, TU.DAY, TU.WEEK, TU.MONTH, TU.YEAR
        ]) {
            let s = u.toString()
            // TimeUnit 未实现 Equatable，按字符串比较
            @Assert(s, TU.parse(s).toString())
            @Assert(s, u.name())
        }
        // parse 大小写不敏感
        @Assert("MINUTE", TU.parse("minute").toString())
        @Assert("MINUTE", TU.parse("MiNuTe").toString())
        // 非单位字符串必须失败
        var thrown = false
        try {
            TU.parse("minutes")
        } catch (_: IllegalArgumentException) {
            thrown = true
        }
        @Assert(true, thrown)
        @Assert(true, TU.tryParse(" DAY").isNone())
        @Assert(true, TU.tryParse("").isNone())
    }
}
