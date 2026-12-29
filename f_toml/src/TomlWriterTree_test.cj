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
public class TomlWriterTree_test {
    @TestCase
    public func rootEntriesBeforeTableHeaders(): Unit {
        let doc = TomlDocument()
        doc.root.set("z", TomlValue.IntegerValue(1))
        let table = TomlTable(kind: TomlTableKind.Standard)
        table.set("x", TomlValue.IntegerValue(3))
        let child = TomlTable(kind: TomlTableKind.Standard)
        child.set("y", TomlValue.IntegerValue(4))
        table.set("sub", TomlValue.TableValue(child))
        doc.root.set("tbl", TomlValue.TableValue(table))
        doc.root.set("a", TomlValue.IntegerValue(2))
        let expected = "z = 1\na = 2\n[tbl]\nx = 3\n[tbl.sub]\ny = 4\n"
        @Assert(writeDocText(doc) == expected)
    }

    @TestCase
    public func emptyDocumentAndEmptyTable(): Unit {
        @Assert(writeDocText(TomlDocument()) == "")
        let doc = TomlDocument()
        doc.root.set("empty", TomlValue.TableValue(TomlTable(kind: TomlTableKind.Standard)))
        @Assert(writeDocText(doc) == "[empty]\n")
        let parent = TomlTable(kind: TomlTableKind.Standard)
        let child = TomlTable(kind: TomlTableKind.Standard)
        child.set("x", TomlValue.IntegerValue(1))
        parent.set("b", TomlValue.TableValue(child))
        let nested = TomlDocument()
        nested.root.set("a", TomlValue.TableValue(parent))
        @Assert(writeDocText(nested) == "[a]\n[a.b]\nx = 1\n")
    }

    @TestCase
    public func arrayOfTablesLayout(): Unit {
        let first = TomlTable(kind: TomlTableKind.ArrayElement)
        first.set("id", TomlValue.IntegerValue(1))
        let firstDetail = TomlTable(kind: TomlTableKind.Standard)
        firstDetail.set("color", TomlValue.StringValue("red"))
        first.set("detail", TomlValue.TableValue(firstDetail))
        let second = TomlTable(kind: TomlTableKind.ArrayElement)
        second.set("id", TomlValue.IntegerValue(2))
        let secondDetail = TomlTable(kind: TomlTableKind.Standard)
        secondDetail.set("color", TomlValue.StringValue("blue"))
        second.set("detail", TomlValue.TableValue(secondDetail))
        let products = TomlArray(items: [TomlValue.TableValue(first), TomlValue.TableValue(second)])
        let doc = TomlDocument()
        doc.root.set("products", TomlValue.ArrayValue(products))
        let expected = "[[products]]\nid = 1\n[products.detail]\ncolor = \"red\"\n" +
            "[[products]]\nid = 2\n[products.detail]\ncolor = \"blue\"\n"
        @Assert(writeDocText(doc) == expected)
    }

    @TestCase
    public func tableRelativeOrderAndInlineValues(): Unit {
        let doc = TomlDocument()
        let t1 = TomlTable(kind: TomlTableKind.Standard)
        t1.set("a", TomlValue.IntegerValue(1))
        let arrTable = TomlTable(kind: TomlTableKind.ArrayElement)
        arrTable.set("id", TomlValue.IntegerValue(2))
        let arr = TomlArray(items: [TomlValue.TableValue(arrTable)])
        let t2 = TomlTable(kind: TomlTableKind.Standard)
        t2.set("b", TomlValue.IntegerValue(3))
        doc.root.set("t1", TomlValue.TableValue(t1))
        doc.root.set("arr", TomlValue.ArrayValue(arr))
        doc.root.set("t2", TomlValue.TableValue(t2))

        let inline = TomlTable(kind: TomlTableKind.Inline)
        inline.set("x", TomlValue.IntegerValue(1))
        let arr2 = TomlArray(items: [
            TomlValue.TableValue(inline),
            TomlValue.TableValue(TomlTable(kind: TomlTableKind.Inline))
        ])
        doc.root.set("cfg", TomlValue.TableValue(inline))
        doc.root.set("objs", TomlValue.ArrayValue(arr2))

        let expected = "cfg = { x = 1 }\nobjs = [{ x = 1 }, {}]\n" +
            "[t1]\na = 1\n[[arr]]\nid = 2\n[t2]\nb = 3\n"
        @Assert(writeDocText(doc) == expected)
    }

    @TestCase
    public func writeTableAsRoot(): Unit {
        let table = TomlTable(kind: TomlTableKind.Standard)
        table.set("a", TomlValue.IntegerValue(1))
        @Assert(writeTableText(table) == "a = 1\n")
        @Assert(writeTableText(TomlTable(kind: TomlTableKind.Standard)) == "")
    }
}
