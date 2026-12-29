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
public class TomlRoundTrip_test {
    private let sample = "# comment\ntitle = \"demo\" # tail\nenabled = true\nratio = 0.1\ncount = 42\n" +
        "hexv = 0x10\nodt = 1979-05-27T07:32:00Z\nldt = 1979-05-27T07:32:00.5\nld = 1979-05-27\n" +
        "lt = 07:32:00.500\narr = [1, \"two\", [true], { x = 1 }]\nfruit.apple.color = \"red\"\n" +
        "[server]\nhost = \"a\"\n[server.tls]\nenabled = false\n" +
        "[[items]]\nid = 1\n[items.meta]\ntag = \"one\"\n" +
        "[[items]]\nid = 2\n[items.meta]\ntag = \"two\"\n"

    @TestCase
    public func comprehensiveRoundTrip(): Unit {
        let doc1 = TomlParser.parse(this.sample)
        let text1 = writeDocText(doc1)
        @Assert(!text1.contains("#"))
        @Assert(text1.contains("hexv = 16\n"))
        let doc2 = TomlParser.parse(text1)
        let text2 = writeDocText(doc2)
        @Assert(text1 == text2)
        @Assert(doc1.toString() == text1)
        @Assert(doc2.toString() == text2)

        @Assert(joinStrings(doc1.root.keys()) ==
            "title,enabled,ratio,count,hexv,odt,ldt,ld,lt,arr,fruit,server,items")
        @Assert(joinStrings(doc2.root.keys()) == joinStrings(doc1.root.keys()))
        @Assert(doc1.root.table("fruit").getOrThrow().kind == TomlTableKind.Standard)
        @Assert(doc1.root.table("fruit").getOrThrow().table("apple").getOrThrow().kind ==
            TomlTableKind.Standard)
        let items = doc1.root.array("items").getOrThrow()
        @Assert(items.size() == 2)
        match (items.get(0)) {
            case Some(TomlValue.TableValue(first)) =>
                @Assert(first.kind == TomlTableKind.ArrayElement)
                @Assert(strAt(first.getPath(["meta", "tag"])) == "one")
            case _ => fail("items[0] 应为表")
        }
        match (items.get(1)) {
            case Some(TomlValue.TableValue(second)) =>
                @Assert(second.kind == TomlTableKind.ArrayElement)
                @Assert(strAt(second.getPath(["meta", "tag"])) == "two")
            case _ => fail("items[1] 应为表")
        }
        match (doc1.getPath(["arr"])) {
            case Some(TomlValue.ArrayValue(arr)) =>
                @Assert(arr.size() == 4)
                match (arr.get(3)) {
                    case Some(TomlValue.TableValue(inline)) => @Assert(inline.kind == TomlTableKind.Inline)
                    case _ => fail("arr[3] 应为内联表")
                }
            case _ => fail("arr 应为数组")
        }
    }

    @TestCase
    public func tableAndDocumentToStringMatchWriter(): Unit {
        let table = TomlTable(kind: TomlTableKind.Standard)
        table.set("a", TomlValue.IntegerValue(1))
        table.set("b", TomlValue.StringValue("x"))
        @Assert(table.toString() == "a = 1\nb = \"x\"\n")
        @Assert(table.toString() == writeTableText(table))
        @Assert(TomlDocument().toString() == "")
    }
}
