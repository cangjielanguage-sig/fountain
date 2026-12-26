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
public class TomlWriterEscape_test {
    @TestCase
    public func stringEscaping(): Unit {
        @Assert(TomlValue.StringValue("a\"b\\c").toString() == "\"a\\\"b\\\\c\"")
        let controls = String(Rune(8)) + String(Rune(9)) + String(Rune(10)) + String(Rune(12)) + String(Rune(13))
        @Assert(TomlValue.StringValue(controls).toString() == "\"\\b\\t\\n\\f\\r\"")
        let lowControls = String(Rune(1)) + String(Rune(0x1F)) + String(Rune(0x7F))
        @Assert(TomlValue.StringValue(lowControls).toString() == "\"\\u0001\\u001f\\u007f\"")
        @Assert(TomlValue.StringValue("中文😀").toString() == "\"中文😀\"")
        @Assert(TomlValue.StringValue("").toString() == "\"\"")
    }

    @TestCase
    public func keySegmentQuoting(): Unit {
        @Assert(TomlKeyPath(["ok_1", "a-b"]).toString() == "ok_1.a-b")
        @Assert(TomlKeyPath(["a.b", "a b", ""]).toString() == "\"a.b\".\"a b\".\"\"")
        @Assert(TomlKeyPath(["a\"b", "c\\d"]).toString() == "\"a\\\"b\".\"c\\\\d\"")
        let controlKey = TomlKeyPath(["a" + String(Rune(1)) + "b"]).toString()
        @Assert(controlKey == "\"a\\u0001b\"")
    }

    @TestCase
    public func inlineValueToString(): Unit {
        @Assert(TomlValue.IntegerValue(42).toString() == "42")
        @Assert(TomlValue.BooleanValue(true).toString() == "true")
        @Assert(TomlValue.BooleanValue(false).toString() == "false")
        @Assert(TomlValue.FloatValue(1.0).toString() == "1.0")
        @Assert(TomlValue.FloatValue(0.1).toString() == "0.1")
        let arr = TomlArray()
        arr.add(TomlValue.IntegerValue(1))
        arr.add(TomlValue.StringValue("x"))
        arr.add(TomlValue.BooleanValue(true))
        @Assert(arr.toString() == "[1, \"x\", true]")
        @Assert(TomlValue.ArrayValue(arr).toString() == "[1, \"x\", true]")
        let inline = TomlTable(kind: TomlTableKind.Inline)
        inline.set("a", TomlValue.IntegerValue(1))
        inline.set("b", TomlValue.StringValue("x"))
        @Assert(TomlValue.TableValue(inline).toString() == "{ a = 1, b = \"x\" }")
        @Assert(TomlValue.TableValue(TomlTable(kind: TomlTableKind.Inline)).toString() == "{}")
    }
}
