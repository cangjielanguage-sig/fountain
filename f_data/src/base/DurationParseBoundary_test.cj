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
package fountain::f_data.base

import std.unittest.*
import std.unittest.testmacro.*

/**
 * `Duration.parse` / `toString` 的边界回归用例。
 *
 * 解析实现见 DataParsable.cj 的 `extend Duration`。这些用例补的是
 * 「toString 输出能否被 parse 读回」这条往返性质在数值极值附近的表现：
 * - 常规值、复合单位串、正负号；
 * - `Max` / `Min` / `second * Int64.Max` / `second * Int64.Min`；
 * - `Min` 之后不足一秒的区间（下边界，历史上最容易出问题的位置）；
 * - 中等范围的伪随机抽样，防止只盯极值漏掉普通值。
 *
 * 原先有 4 条失败用例。testRoundTripMinPlusOneNano / testRoundTripMinPlusCompoundFraction
 * 已由 DataParsable.cj 的 doTryParse（秒与纳秒分开累加、最后一次性构造）修复转绿；
 * testAddNegativeSubsecondNearMin / testSubtractToMin 钉的是 Cangjie 1.3.0 标准库
 * Duration 加减法本身在 Int64.Min 秒边界的误报溢出，fountain 侧无法修复，已 @Skip 并留待办。
 */
@Test
public class DurationParseBoundaryTest {
    private func assertRoundTrip(d: Duration): Unit {
        let s = d.toString()
        // 不直接比较 Option<Duration>：本模块对此有链接期泛型实例化的坑（见 DataParsable_test）
        match (Duration.tryParse(s)) {
            case Some(v) => @Assert(d, v)
            case None => @Assert("Some(${s})", "None")
        }
    }

    @TestCase
    public func testRoundTripCanonical(): Unit {
        for (d in [
            Duration.Zero,
            Duration.nanosecond,
            Duration.nanosecond * -1,
            Duration.microsecond,
            Duration.millisecond,
            Duration.second,
            Duration.minute,
            Duration.hour,
            Duration.day,
            Duration.second * 90, // 1m30s
            Duration.millisecond * 1000, // 1s
            Duration.second + Duration.nanosecond, // 1s1ns
            Duration.second * -1 + Duration.nanosecond, // -999ms999us999ns
            Duration.second * -1 + Duration.nanosecond * -1, // -1s1ns
            Duration.day + Duration.hour * 2 + Duration.minute * 3 + Duration.second * 4 +
                Duration.millisecond * 5 + Duration.microsecond * 6 + Duration.nanosecond * 7
        ]) {
            assertRoundTrip(d)
        }
    }

    @TestCase
    public func testRoundTripLimits(): Unit {
        assertRoundTrip(Duration.Min)
        assertRoundTrip(Duration.Max)
        assertRoundTrip(Duration.second * Int64.Max)
        assertRoundTrip(Duration.second * Int64.Min)
        assertRoundTrip(Duration.Max - Duration.nanosecond)
        assertRoundTrip(Duration.Min + Duration.second)
    }

    /**
     * `Min` 往上但仍是整秒/单段小数，当前实现可以往返。
     * 这条与下面两条失败用例对照，可把缺陷范围缩到「Min 之后一秒内、且小数由多段组成」。
     */
    @TestCase
    public func testRoundTripMinWholeOrSingleFractionSegment(): Unit {
        assertRoundTrip(Duration.Min + Duration.second)
        assertRoundTrip(Duration.Min + Duration.millisecond) // -...7s999ms
        assertRoundTrip(Duration.Min + Duration.nanosecond * 999999999) // -...7s1ns
        // 越过 (Min, Min+1s) 这一段后，多段小数也能往返
        assertRoundTrip(Duration.Min + Duration.second + Duration.nanosecond)
    }

    /**
     * 缺陷：`Duration.Min + 1ns` 的 toString 是合法且可表示的
     * `-106751991167300d15h30m7s999ms999us999ns`，但 tryParse 返回 None。
     * 预期 Some(同值)，实际 None。
     */
    @TestCase
    public func testRoundTripMinPlusOneNano(): Unit {
        assertRoundTrip(Duration.Min + Duration.nanosecond)
    }

    /**
     * 缺陷：小数部分有多段时同样失败（ms + ns 两段即触发）。
     * 预期 Some(...)，实际 None。
     */
    @TestCase
    public func testRoundTripMinPlusCompoundFraction(): Unit {
        assertRoundTrip(Duration.Min + Duration.nanosecond * 999999)
    }

    /**
     * 根因对照：同样的数值用一次加法构造是成功的，说明值可表示，
     * 失败来自 `Duration` 对「负的小数段」逐步相加时的边界判断。
     * 预期 Some(Min+1us)，实际抛 ArithmeticException。
     *
     * TODO: 标准库缺陷（Cangjie 1.3.0）：`(Min+1ms) + (-999us)` 抛 ArithmeticException，
     * 但值可表示。fountain 侧无法修复；待 SDK 修复后去掉 @Skip。
     */
    @TestCase
    @Skip
    public func testAddNegativeSubsecondNearMin(): Unit {
        let base = Duration.Min + Duration.millisecond
        let result = try {
            Some(base + Duration.microsecond * -999)
        } catch (_: ArithmeticException) {
            None<Duration>
        }
        match (result) {
            case Some(v) => @Assert(Duration.Min + Duration.microsecond, v)
            case None => @Assert("expected Some(Min+1us)", "but got ArithmeticException")
        }
    }

    /**
     * 根因对照：`(Min + 1s) - 1s` 的结果就是 Min，可表示，但减法抛异常。
     * 预期 Some(Min)，实际 ArithmeticException。
     *
     * TODO: 标准库缺陷（Cangjie 1.3.0）：`(Min+1s) - 1s` 抛 ArithmeticException，
     * 而 `(Min+1s) + (-1s)` 正常。fountain 侧无法修复；待 SDK 修复后去掉 @Skip。
     */
    @TestCase
    @Skip
    public func testSubtractToMin(): Unit {
        let result = try {
            Some(Duration.Min + Duration.second - Duration.second)
        } catch (_: ArithmeticException) {
            None<Duration>
        }
        match (result) {
            case Some(v) => @Assert(Duration.Min, v)
            case None => @Assert("expected Some(Min)", "but got ArithmeticException")
        }
    }

    /**
     * 中等范围伪随机往返：s 取 ±40 亿秒以内，n 取 0..999999999 纳秒。
     * 这段范围覆盖正负小数、跨秒进位，用来证明缺陷是极值特有而非普遍解析错误。
     */
    @TestCase
    public func testRoundTripRandomModerate(): Unit {
        var state: Int64 = 20261130
        var failures = 0
        var firstFailure = ""
        for (_ in 0..1000) {
            state = (state * 1103515245 + 12345) % 2147483648
            let s = state % 4_000_000_000 - 2_000_000_000
            state = (state * 1103515245 + 12345) % 2147483648
            let n = state % 1_000_000_000
            let d = Duration.second * s + Duration.nanosecond * n
            let text = d.toString()
            let ok = match (Duration.tryParse(text)) {
                case Some(v) => v == d
                case None => false
            }
            if (!ok) {
                failures++
                if (firstFailure.isEmpty()) {
                    firstFailure = text
                }
            }
        }
        let summary = "${failures} failures, first=${firstFailure}"
        // 0 失败时 summary 恰为 "0 failures, first="
        @Assert(summary, "0 failures, first=")
    }
}
