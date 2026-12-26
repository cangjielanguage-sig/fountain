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

internal func valueKindName(value: TomlValue): String {
    match (value) {
        case TomlValue.StringValue(_) => "string"
        case TomlValue.IntegerValue(_) => "integer"
        case TomlValue.FloatValue(_) => "float"
        case TomlValue.BooleanValue(_) => "boolean"
        case TomlValue.OffsetDateTimeValue(_) => "offset-datetime"
        case TomlValue.LocalDateTimeValue(_) => "local-datetime"
        case TomlValue.LocalDateValue(_) => "local-date"
        case TomlValue.LocalTimeValue(_) => "local-time"
        case TomlValue.ArrayValue(_) => "array"
        case TomlValue.TableValue(_) => "table"
    }
}

internal func intAt(value: ?TomlValue): Int64 {
    match (value) {
        case Some(TomlValue.IntegerValue(n)) => n
        case _ => -999999
    }
}

internal func strAt(value: ?TomlValue): String {
    match (value) {
        case Some(TomlValue.StringValue(s)) => s
        case _ => "<not-string>"
    }
}

@Test
public class TomlModel_test {
    @TestCase
    public func valueBranchesAreExhaustive(): Unit {
        let date = TomlDate(2020, 1, 2)
        let time = TomlTime(3, 4, 5)
        let values = [
            TomlValue.StringValue("s"),
            TomlValue.IntegerValue(1),
            TomlValue.FloatValue(1.5),
            TomlValue.BooleanValue(true),
            TomlValue.OffsetDateTimeValue(TomlOffsetDateTime(date, time, 0)),
            TomlValue.LocalDateTimeValue(TomlLocalDateTime(date, time)),
            TomlValue.LocalDateValue(TomlLocalDate(date)),
            TomlValue.LocalTimeValue(TomlLocalTime(time)),
            TomlValue.ArrayValue(TomlArray()),
            TomlValue.TableValue(TomlTable())
        ]
        let names = ["string", "integer", "float", "boolean", "offset-datetime", "local-datetime", "local-date", "local-time", "array", "table"]
        for (i in 0..values.size) {
            @Assert(valueKindName(values[i]) == names[i])
        }
    }

    @TestCase
    public func tableKindValues(): Unit {
        let values = [TomlTableKind.Root, TomlTableKind.Standard, TomlTableKind.ArrayElement, TomlTableKind.Inline]
        let names = ["Root", "Standard", "ArrayElement", "Inline"]
        for (i in 0..values.size) {
            @Assert(values[i] == values[i])
            @Assert(values[i].toString() == names[i])
            for (j in 0..values.size) {
                @Assert((values[i] == values[j]) == (i == j))
            }
        }
        @Assert(TomlTable(kind: TomlTableKind.Root).kind == TomlTableKind.Root)
        @Assert(TomlTable().kind == TomlTableKind.Standard)
    }

    @TestCase
    public func tableOrderAndOverwrite(): Unit {
        let table = TomlTable()
        table.set("b", TomlValue.IntegerValue(2))
        table.set("a", TomlValue.IntegerValue(1))
        table.set("c", TomlValue.IntegerValue(3))
        @Assert(joinStrings(table.keys()) == "b,a,c")
        @Assert(table.contains("a"))
        @Assert(!table.contains("z"))
        @Assert(intAt(table.get("a")) == 1)
        table.set("b", TomlValue.IntegerValue(9))
        @Assert(joinStrings(table.keys()) == "b,a,c")
        @Assert(intAt(table.get("b")) == 9)
        @Assert(table.entries.size == 3)
        @Assert(table.entries[0].key == "b")
    }

    @TestCase
    public func tableNestedLookupAndPath(): Unit {
        let inner = TomlTable()
        inner.set("x", TomlValue.IntegerValue(7))
        let mid = TomlTable()
        mid.set("b", TomlValue.TableValue(inner))
        let root = TomlTable(kind: TomlTableKind.Root)
        root.set("a", TomlValue.TableValue(mid))
        let arr = TomlArray()
        arr.add(TomlValue.StringValue("x"))
        root.set("list", TomlValue.ArrayValue(arr))

        @Assert(root.table("a").isSome())
        @Assert(root.table("missing").isNone())
        @Assert(root.table("list").isNone())
        if (let Some(found) <- root.table("a")) {
            @Assert(found.table("b").isSome())
        } else {
            fail("应找到子表 a")
        }
        @Assert(root.array("list").isSome())
        @Assert(root.array("a").isNone())
        @Assert(intAt(root.getPath(["a", "b", "x"])) == 7)
        @Assert(root.getPath(["a", "b", "missing"]).isNone())
        @Assert(root.getPath(["a", "x"]).isNone())
        @Assert(root.getPath(["a", "b"]).isSome())
    }

    @TestCase
    public func arrayHeterogeneousAndBounds(): Unit {
        let arr = TomlArray()
        let same = arr.add(TomlValue.IntegerValue(1)).add(TomlValue.StringValue("s")).add(TomlValue.BooleanValue(true))
        @Assert(same.items.size == 3)
        @Assert(arr.size() == 3)
        @Assert(intAt(arr.get(0)) == 1)
        @Assert(strAt(arr.get(1)) == "s")
        match (arr.get(2)) {
            case Some(TomlValue.BooleanValue(v)) => @Assert(v)
            case _ => fail("索引 2 应为布尔值")
        }
        @Assert(arr.get(3).isNone())
        @Assert(arr.get(-1).isNone())
        let copied = TomlArray(items: [TomlValue.IntegerValue(5)])
        @Assert(copied.size() == 1)
        @Assert(intAt(copied.get(0)) == 5)
    }

    @TestCase
    public func documentRootAndQueries(): Unit {
        let doc = TomlDocument()
        @Assert(doc.root.kind == TomlTableKind.Root)
        @Assert(doc.root.entries.size == 0)
        @Assert(doc.get("x").isNone())

        let server = TomlTable()
        server.set("port", TomlValue.IntegerValue(8080))
        doc.root.set("server", TomlValue.TableValue(server))
        @Assert(doc.get("server").isSome())
        @Assert(intAt(doc.getPath(["server", "port"])) == 8080)
        @Assert(doc.getPath(["server", "missing"]).isNone())

        let customRoot = TomlTable(kind: TomlTableKind.Root)
        customRoot.set("a", TomlValue.IntegerValue(1))
        let custom = TomlDocument(customRoot)
        @Assert(intAt(custom.get("a")) == 1)
    }
}
