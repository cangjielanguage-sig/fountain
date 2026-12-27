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

import std.unittest.*
import std.unittest.testmacro.*

@Test
public class TomlDateTimeParse_test {
    private func date(year: Int64, month: Int64, day: Int64): TomlDate {
        TomlDate(year, month, day)
    }

    private func time(hour: Int64, minute: Int64, second: Int64, fraction!: String = ""): TomlTime {
        TomlTime(hour, minute, second, fraction: fraction)
    }

    @TestCase
    public func offsetDateTimes(): Unit {
        @Assert(expectOffsetDateTime("1979-05-27T07:32:00Z") ==
            TomlOffsetDateTime(date(1979, 5, 27), time(7, 32, 0), 0))
        @Assert(expectOffsetDateTime("1979-05-27t07:32:00z") ==
            TomlOffsetDateTime(date(1979, 5, 27), time(7, 32, 0), 0))
        @Assert(expectOffsetDateTime("1979-05-27 07:32:00Z") ==
            TomlOffsetDateTime(date(1979, 5, 27), time(7, 32, 0), 0))
        @Assert(expectOffsetDateTime("1979-05-27T00:32:00-07:00") ==
            TomlOffsetDateTime(date(1979, 5, 27), time(0, 32, 0), -420))
        @Assert(expectOffsetDateTime("1979-05-27T00:32:00+05:30") ==
            TomlOffsetDateTime(date(1979, 5, 27), time(0, 32, 0), 330))
        @Assert(expectOffsetDateTime("1979-05-27T00:32:00.999999-07:00") ==
            TomlOffsetDateTime(date(1979, 5, 27), time(0, 32, 0, fraction: "999999"), -420))
    }

    @TestCase
    public func localDateTimesDatesTimes(): Unit {
        @Assert(expectLocalDateTime("1979-05-27T07:32:00") ==
            TomlLocalDateTime(date(1979, 5, 27), time(7, 32, 0)))
        @Assert(expectLocalDateTime("1979-05-27 07:32:00.5") ==
            TomlLocalDateTime(date(1979, 5, 27), time(7, 32, 0, fraction: "5")))
        @Assert(expectLocalDate("1979-05-27") == TomlLocalDate(date(1979, 5, 27)))
        @Assert(expectLocalDate("2024-02-29") == TomlLocalDate(date(2024, 2, 29)))
        @Assert(expectLocalTime("07:32:00") == TomlLocalTime(time(7, 32, 0)))
        @Assert(expectLocalTime("00:32:00.999999") == TomlLocalTime(time(0, 32, 0, fraction: "999999")))
        @Assert(expectLocalTime("07:32:60") == TomlLocalTime(time(7, 32, 60)))
        @Assert(expectLocalTime("23:59:59") == TomlLocalTime(time(23, 59, 59)))
    }

    @TestCase
    public func invalidCalendarAndClockValues(): Unit {
        let bad = [
            "2023-02-29", "2024-02-30", "2023-13-01", "2023-00-10", "2023-01-00", "2023-04-31",
            "24:00:00", "07:60:00", "07:32:61", "07:32", "07:32:00Z",
            "1979-05-27T24:00:00Z", "1979-05-27T07:60:00Z", "1979-05-27T07:32:00+24:00",
            "1979-05-27T07:32:00+05:60", "1979-05-27T07:32:00+5:00", "1979-05-27T07:32:00Zx",
            "1979-05-27x", "1979-05-27 07:32:00x"
        ]
        for (text in bad) {
            assertTomlError(
                {=> readTomlValue(text)},
                kind: TomlErrorKind.InvalidValue,
                line: 1,
                column: 1
            )
        }
    }

    @TestCase
    public func fractionalSecondsPreserveDigits(): Unit {
        @Assert(expectLocalTime("07:32:00.10") == TomlLocalTime(time(7, 32, 0, fraction: "10")))
        @Assert(expectLocalTime("07:32:00.0100") == TomlLocalTime(time(7, 32, 0, fraction: "0100")))
    }
}
