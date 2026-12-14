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

import fountain::f_base.UnsafeData
import std.collection.*
import std.unittest.*
import std.unittest.testmacro.*

/*
 * Duration 解析/格式化的属性测试。
 *
 * 语料两路：
 *   1) DurationProperty_cases_gen.cj：gen_cases.py --count 300 --seed 20261130 生成，
 *      去重后 294 条，再剔除 3 条含 `$` 紧跟 `{`（仓颉插值语法）的串，实存 291 条；
 *   2) genDurations()：同一 seed（20261130）驱动的线性同余抽样，外加显式的
 *      Zero/±1ns/±1us/±1ms/±1s/Max/Min 与 Min、Max 的邻域阶梯。
 *
 * 三条性质：
 *   P1 往返：d.toString() 必须能被 tryParse 读回同一个值（含语料里恰好能解析的串）；
 *   P2 畸形输入：tryParse 不得抛异常；parse 只能返回、或抛 NoneValueException/ArithmeticException；
 *   P3 符号等价：规范串加 `+` 值不变，加 `-` 得到取负值。
 */
@Test
public class DurationPropertyTest {
    // 定义域：Duration 值。极值邻域用「加」构造，不用减法（Duration 的 - 在 Min 附近会误报溢出）
    private func genDurations(): Array<Duration> {
        let out = ArrayList<Duration>()
        let fixed = [
            Duration.Zero,
            Duration.nanosecond, Duration.nanosecond * -1,
            Duration.microsecond, Duration.microsecond * -1,
            Duration.millisecond, Duration.millisecond * -1,
            Duration.second, Duration.second * -1,
            Duration.minute, Duration.hour, Duration.day,
            Duration.Max, Duration.Min,
            Duration.second * Int64.Max, Duration.second * Int64.Min,
            Duration.day + Duration.hour * 2 + Duration.minute * 3 + Duration.second * 4 +
                Duration.millisecond * 5 + Duration.microsecond * 6 + Duration.nanosecond * 7
        ]
        for (d in fixed) {
            out.add(d)
        }
        // Min 上方一秒内：历史上解析失败的区间（整秒部分落到 -9223372036854775807）
        for (k in [0, 1, 2, 3, 7, 999, 999999, 999999999, 1000000000]) {
            out.add(Duration.Min + Duration.nanosecond * k)
        }
        for (k in [1, 2, 999999, 999999999]) {
            out.add(Duration.Min + Duration.microsecond * k)
        }
        for (k in [1, 2, 999]) {
            out.add(Duration.Min + Duration.millisecond * k)
        }
        for (k in [0, 1, 999999, 999999999]) {
            out.add(Duration.Min + Duration.second + Duration.nanosecond * k)
        }
        // Max 下方一秒内
        for (k in [0, 1, 2, 999999999]) {
            out.add(Duration.second * Int64.Max + Duration.nanosecond * (999999999 - k))
        }
        // 同 seed 的伪随机抽样：秒 ∈ [-2e9, 2e9)，纳秒 ∈ [0, 1e9)
        var state: Int64 = 20261130
        for (_ in 0..500) {
            state = (state * 1103515245 + 12345) % 2147483648
            let sec = state % 4_000_000_001 - 2_000_000_000
            state = (state * 1103515245 + 12345) % 2147483648
            let ns = state % 1_000_000_000
            out.add(Duration.second * sec + Duration.nanosecond * ns)
        }
        out.unsafeData()
    }

    private func canonicalRoundTrips(d: Duration): Bool {
        match (Duration.tryParse(d.toString())) {
            case Some(v) => v == d
            case None => false
        }
    }

    // 性质一：往返。任何能解析的串所代表的值，其 toString 必须能解析回同一个值
    @TestCase
    public func roundTrip(): Unit {
        var checked = 0
        var failures = 0
        var first = ""
        for (s in genCases()) {
            match (Duration.tryParse(s)) {
                case Some(d) =>
                    checked++
                    if (!canonicalRoundTrips(d)) {
                        failures++
                        if (first.isEmpty()) {
                            first = "input=<${s}> canon=<${d.toString()}>"
                        }
                    }
                case None => ()
            }
        }
        for (d in genDurations()) {
            checked++
            if (!canonicalRoundTrips(d)) {
                failures++
                if (first.isEmpty()) {
                    first = "duration=<${d}> canon=<${d.toString()}>"
                }
            }
        }
        @Assert(checked > 0) // 防止性质被静默跳过
        @Assert("${failures} failures, first: ${first}", "0 failures, first: ")
    }

    // 性质二：畸形输入不得崩溃。tryParse 不抛异常；parse 只允许两类受检异常
    @TestCase
    public func malformedNeverCrashes(): Unit {
        var checked = 0
        var failures = 0
        var first = ""
        for (s in genCases()) {
            checked++
            var d: ?Duration = None
            var threw = false
            try {
                d = Duration.tryParse(s)
            } catch (e: Exception) {
                threw = true
                failures++
                if (first.isEmpty()) {
                    first = "tryParse threw <${e}> on <${s}>"
                }
            }
            if (threw) {
                continue
            }
            match (d) {
                case Some(v) =>
                    // tryParse 成功时 parse 必须返回同一个值
                    try {
                        if (Duration.parse(s) != v) {
                            failures++
                            if (first.isEmpty()) {
                                first = "parse != tryParse on <${s}>"
                            }
                        }
                    } catch (e: Exception) {
                        failures++
                        if (first.isEmpty()) {
                            first = "parse threw <${e}> on <${s}>"
                        }
                    }
                case None =>
                    // tryParse 失败时 parse 必须抛 NoneValueException 或 ArithmeticException
                    var kind = 0
                    try {
                        Duration.parse(s)
                        kind = 1 // 不应返回
                    } catch (e: Exception) {
                        kind = match (e) {
                            case _: NoneValueException => 2
                            case _: ArithmeticException => 2
                            case _ => 3
                        }
                    }
                    if (kind != 2) {
                        failures++
                        if (first.isEmpty()) {
                            first = "None input <${s}> produced parse kind ${kind}"
                        }
                    }
            }
        }
        @Assert(checked > 0)
        @Assert("${failures} failures, first: ${first}", "0 failures, first: ")
    }

    // 性质三：符号等价。规范串加 `+` 值不变，加 `-` 得到取负值
    @TestCase
    public func signPrefixEquivalence(): Unit {
        var checked = 0
        var failures = 0
        var first = ""
        for (s in genCases()) {
            // 只取没有符号前缀、且能解析的串，避免构造出 "++1s"/"+-1s" 这类非法串
            if (s.isEmpty() || s[0] == b'+' || s[0] == b'-') {
                continue
            }
            match (Duration.tryParse(s)) {
                case Some(d) =>
                    checked++
                    let text = d.toString()
                    match (Duration.tryParse("+" + text)) {
                        case Some(v) =>
                            if (v != d) {
                                failures++
                                if (first.isEmpty()) {
                                    first = "'+${text}' != <${d}>"
                                }
                            }
                        case None =>
                            failures++
                            if (first.isEmpty()) {
                                first = "'+${text}' returned None"
                            }
                    }
                    // 规范串非负时 d 才可安全取负（Max 取负即 P1 里的 Min+1ns，不在此重复）
                    if (d < Duration.Max) {
                        match (Duration.tryParse("-" + text)) {
                            case Some(v) =>
                                if (v != d * -1) {
                                    failures++
                                    if (first.isEmpty()) {
                                        first = "'-${text}' != -<${d}>"
                                    }
                                }
                            case None =>
                                failures++
                                if (first.isEmpty()) {
                                    first = "'-${text}' returned None"
                                }
                        }
                    }
                case None => ()
            }
        }
        for (d in genDurations()) {
            if (d < Duration.Zero || d >= Duration.Max) {
                continue // 定义域过滤：非负且远离 Max（取负会贴近 Min）
            }
            checked++
            let text = d.toString()
            match (Duration.tryParse("+" + text)) {
                case Some(v) =>
                    if (v != d) {
                        failures++
                        if (first.isEmpty()) {
                            first = "'+${text}' != <${d}>"
                        }
                    }
                case None =>
                    failures++
                    if (first.isEmpty()) {
                        first = "'+${text}' returned None"
                    }
            }
            match (Duration.tryParse("-" + text)) {
                case Some(v) =>
                    if (v != d * -1) {
                        failures++
                        if (first.isEmpty()) {
                            first = "'-${text}' != -<${d}>"
                        }
                    }
                case None =>
                    failures++
                    if (first.isEmpty()) {
                        first = "'-${text}' returned None"
                    }
            }
        }
        @Assert(checked > 0)
        @Assert("${failures} failures, first: ${first}", "0 failures, first: ")
    }

    /*
     * 回归：属性测试 roundTrip 缩小出的反例。
     * 27 字符的 `-9223372036854775807s1us1ns`（值 = Min + 999998999ns）与 Min+1ns 的 toString
     * 都表示 Min 上方一秒内的值：秒部分恰好是 Int64.Min + 1，再累加两段负的小数时，
     * Duration 的加法会误报溢出，修复前的 tryParse 因此返回 None。
     * 解析改为「秒/纳秒分开累加、最后构造一次」后应能读回。
     */
    @TestCase
    public func regressionMinBoundary(): Unit {
        match (Duration.tryParse("-9223372036854775807s1us1ns")) {
            case Some(v) => @Assert(Duration.Min + Duration.nanosecond * 999998999, v)
            case None => @Assert("Some(Min+999998999ns)", "None")
        }
        match (Duration.tryParse("-9223372036854775807s999999us")) {
            case Some(v) => @Assert(Duration.Min + Duration.microsecond, v)
            case None => @Assert("Some(Min+1us)", "None")
        }
        for (d in [
            Duration.Min + Duration.nanosecond,
            Duration.Min + Duration.microsecond,
            Duration.Min + Duration.millisecond,
            Duration.Min + Duration.microsecond * 999999,
            Duration.Min + Duration.second + Duration.nanosecond
        ]) {
            match (Duration.tryParse(d.toString())) {
                case Some(v) => @Assert(d, v)
                case None => @Assert("Some(<${d}>) from <${d.toString()}>", "None")
            }
        }
        // 越界仍必须拒绝：Min 再减 1ns 不可表示
        @Assert(Duration.tryParse("-9223372036854775808s1ns").isNone())
    }
}
