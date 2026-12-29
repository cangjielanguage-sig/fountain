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
public class TomlDateTime_test {
    @TestCase
    public func dateFormattingAndEquality(): Unit {
        let date = TomlDate(1, 2, 3)
        @Assert(date.toString() == "0001-02-03")
        @Assert(TomlDate(1979, 5, 27).toString() == "1979-05-27")
        @Assert(date == TomlDate(1, 2, 3))
        @Assert(date != TomlDate(1, 2, 4))
    }

    @TestCase
    public func timeFormattingAndFraction(): Unit {
        @Assert(TomlTime(7, 32, 0).toString() == "07:32:00")
        @Assert(TomlTime(0, 0, 5, fraction: "500").toString() == "00:00:05.500")
        @Assert(TomlTime(7, 32, 0, fraction: "500") == TomlTime(7, 32, 0, fraction: "500"))
        @Assert(TomlTime(7, 32, 0, fraction: "500") != TomlTime(7, 32, 0, fraction: "5"))
        @Assert(TomlTime(0, 0, 0) != TomlTime(0, 0, 1))
    }

    @TestCase
    public func offsetDateTimeFormatting(): Unit {
        let date = TomlDate(1979, 5, 27)
        let time = TomlTime(7, 32, 0, fraction: "500")
        let west = TomlOffsetDateTime(date, time, -300)
        @Assert(west.toString() == "1979-05-27T07:32:00.500-05:00")
        @Assert(TomlOffsetDateTime(date, TomlTime(7, 32, 0), 0).toString() == "1979-05-27T07:32:00Z")
        @Assert(TomlOffsetDateTime(date, TomlTime(7, 32, 0), 330).toString() == "1979-05-27T07:32:00+05:30")
        @Assert(west == TomlOffsetDateTime(date, time, -300))
        @Assert(west != TomlOffsetDateTime(date, time, 0))
        @Assert(west != TomlOffsetDateTime(date, TomlTime(7, 32, 0), -300))
    }

    @TestCase
    public func localDateTimes(): Unit {
        let date = TomlDate(1979, 5, 27)
        let time = TomlTime(7, 32, 0, fraction: "999")
        let ldt = TomlLocalDateTime(date, time)
        @Assert(ldt.toString() == "1979-05-27T07:32:00.999")
        @Assert(ldt == TomlLocalDateTime(date, time))
        @Assert(ldt != TomlLocalDateTime(date, TomlTime(7, 32, 1, fraction: "999")))
        let ld = TomlLocalDate(date)
        @Assert(ld.toString() == "1979-05-27")
        @Assert(ld == TomlLocalDate(date))
        @Assert(ld != TomlLocalDate(TomlDate(1979, 5, 28)))
        let lt = TomlLocalTime(time)
        @Assert(lt.toString() == "07:32:00.999")
        @Assert(lt == TomlLocalTime(time))
        @Assert(lt != TomlLocalTime(TomlTime(7, 32, 0, fraction: "99")))
    }
}
