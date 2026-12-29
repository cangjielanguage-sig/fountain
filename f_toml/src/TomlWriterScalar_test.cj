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
public class TomlWriterScalar_test {
    @TestCase
    public func integersAndBooleans(): Unit {
        let doc = TomlDocument()
        doc.root.set("a", TomlValue.IntegerValue(42))
        doc.root.set("b", TomlValue.BooleanValue(true))
        doc.root.set("c", TomlValue.BooleanValue(false))
        @Assert(writeDocText(doc) == "a = 42\nb = true\nc = false\n")
    }

    @TestCase
    public func specialFloatsAndRoundTrip(): Unit {
        @Assert(writeSingleDoc("a", TomlValue.FloatValue(1.0)) == "a = 1.0\n")
        @Assert(writeSingleDoc("a", TomlValue.FloatValue(-0.0)) == "a = -0.0\n")
        @Assert(writeSingleDoc("a", TomlValue.FloatValue(Float64.Inf)) == "a = inf\n")
        @Assert(writeSingleDoc("a", TomlValue.FloatValue(-Float64.Inf)) == "a = -inf\n")
        @Assert(writeSingleDoc("a", TomlValue.FloatValue(Float64.NaN)) == "a = nan\n")
        @Assert(writeSingleDoc("a", TomlValue.FloatValue(0.1)) == "a = 0.1\n")

        let values: Array<Float64> = [0.1, 1e-7, 1e20, 1.7976931348623157e308, 6.626e-34, 2.2250738585072014e-308]
        for (original in values) {
            let text = writeSingleDoc("v", TomlValue.FloatValue(original))
            let parsed = TomlParser.parse(text)
            match (parsed.get("v")) {
                case Some(TomlValue.FloatValue(restored)) => @Assert(restored == original)
                case _ => fail("浮点往返失败：${text}")
            }
        }
    }

    @TestCase
    public func dateTimesCanonicalOutput(): Unit {
        let date = TomlDate(1979, 5, 27)
        let time = TomlTime(7, 32, 0, fraction: "500")
        let doc = TomlDocument()
        doc.root.set("odt", TomlValue.OffsetDateTimeValue(TomlOffsetDateTime(date, TomlTime(7, 32, 0), 0)))
        doc.root.set("ldt", TomlValue.LocalDateTimeValue(TomlLocalDateTime(date, time)))
        doc.root.set("ld", TomlValue.LocalDateValue(TomlLocalDate(date)))
        doc.root.set("lt", TomlValue.LocalTimeValue(TomlLocalTime(time)))
        let expected = "odt = 1979-05-27T07:32:00Z\n" +
            "ldt = 1979-05-27T07:32:00.500\n" +
            "ld = 1979-05-27\n" +
            "lt = 07:32:00.500\n"
        @Assert(writeDocText(doc) == expected)
    }

    @TestCase
    public func invalidDateTimeFieldsRejected(): Unit {
        assertTomlError(
            {=> writeSingleDoc("t", TomlValue.LocalTimeValue(TomlLocalTime(TomlTime(24, 0, 0))))},
            kind: TomlErrorKind.InvalidValue
        )
        assertTomlError(
            {=> writeSingleDoc("t", TomlValue.LocalTimeValue(TomlLocalTime(TomlTime(7, 60, 0))))},
            kind: TomlErrorKind.InvalidValue
        )
        assertTomlError(
            {=> writeSingleDoc("t", TomlValue.LocalTimeValue(TomlLocalTime(TomlTime(7, 32, 0, fraction: "abc"))))},
            kind: TomlErrorKind.InvalidValue
        )
        assertTomlError(
            {=> writeSingleDoc("d", TomlValue.LocalDateValue(TomlLocalDate(TomlDate(2023, 2, 29))))},
            kind: TomlErrorKind.InvalidValue
        )
        assertTomlError(
            {=> writeSingleDoc("o", TomlValue.OffsetDateTimeValue(
                TomlOffsetDateTime(TomlDate(2024, 1, 1), TomlTime(0, 0, 0), 1440)))},
            kind: TomlErrorKind.InvalidValue
        )
    }

    @TestCase
    public func arraysAndInlineTablesSingleLine(): Unit {
        let arr = TomlArray(items: [TomlValue.IntegerValue(1), TomlValue.IntegerValue(2)])
        let inline = TomlTable(kind: TomlTableKind.Inline)
        inline.set("a", TomlValue.IntegerValue(1))
        inline.set("b", TomlValue.StringValue("x"))
        let doc = TomlDocument()
        doc.root.set("arr", TomlValue.ArrayValue(arr))
        doc.root.set("emptyArr", TomlValue.ArrayValue(TomlArray()))
        doc.root.set("tbl", TomlValue.TableValue(inline))
        doc.root.set("emptyTbl", TomlValue.TableValue(TomlTable(kind: TomlTableKind.Inline)))
        let expected = "arr = [1, 2]\nemptyArr = []\ntbl = { a = 1, b = \"x\" }\nemptyTbl = {}\n"
        @Assert(writeDocText(doc) == expected)
    }
}
