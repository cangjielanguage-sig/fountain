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
import std.fs.{File, OpenMode, Path, removeIfExists}
import std.env

internal func parseBytesUnit(bytes: Array<Byte>): Unit {
    let document = TomlParser.parse(bytes)
    document.get("__never__")
}

@Test
public class TomlDomParser_test {
    private func checkDoc(doc: TomlDocument): Unit {
        @Assert(doc.root.kind == TomlTableKind.Root)
        @Assert(intAt(doc.get("x")) == 1)
        @Assert(intAt(doc.getPath(["x"])) == 1)
        @Assert(strAt(doc.getPath(["server", "host"])) == "a")
        match (doc.getPath(["server", "tls", "enabled"])) {
            case Some(TomlValue.BooleanValue(v)) => @Assert(v)
            case _ => fail("server.tls.enabled 应为 true")
        }
        @Assert(doc.root.table("server").getOrThrow().kind == TomlTableKind.Standard)
        @Assert(doc.root.table("server").getOrThrow().table("tls").getOrThrow().kind ==
            TomlTableKind.Standard)
    }

    @TestCase
    public func fourEntryPointsSameResult(): Unit {
        let text = "x = 1\n[server]\nhost = \"a\"\n[server.tls]\nenabled = true\n"
        this.checkDoc(TomlParser.parse(text))
        this.checkDoc(TomlParser.parse(text.toArray()))
        this.checkDoc(TomlParser.parse(MemoryInputStream(text)))

        let path = env.getWorkingDirectory().join(".f_toml_dom_parse_test.toml")
        try {
            let file = File(path.toString(), OpenMode.Write)
            file.write(text.toArray())
            file.close()
            this.checkDoc(TomlParser.parse(path))
        } finally {
            try {
                removeIfExists(path)
            } catch (_: Exception) {}
        }
    }

    @TestCase
    public func parseInputDoesNotCloseCallerStream(): Unit {
        let input = TrackingInputStream("x = 1")
        let doc = TomlParser.parse(input)
        @Assert(intAt(doc.get("x")) == 1)
        @Assert(input.closeCount == 0)
    }

    @TestCase
    public func parsePathClosesFileOnError(): Unit {
        let path = env.getWorkingDirectory().join(".f_toml_dom_error_test.toml")
        try {
            let file = File(path.toString(), OpenMode.Write)
            file.write("a = [".toArray())
            file.close()
            assertTomlError({=> parseDocUnit("a = [")}, kind: TomlErrorKind.Syntax)
            let _ignored = TomlParser.parse(path)
            fail("应抛异常")
        } catch (e: TomlException) {
            @Assert(e.kind == TomlErrorKind.Syntax && e.line == 1)
        } finally {
            try {
                removeIfExists(path)
            } catch (_: Exception) {}
        }
    }

    @TestCase
    public func domKindsOrderAndArrayElementSubtables(): Unit {
        let text = "root = 1\ncfg = { x = 1 }\nfruit.apple.color = \"red\"\n[a]\nv = 2\n" +
            "[[items]]\nid = 1\n[items.meta]\ntag = \"one\"\n[[items]]\nid = 2\n[items.meta]\ntag = \"two\"\n"
        let doc = TomlParser.parse(text)
        @Assert(joinStrings(doc.root.keys()) == "root,cfg,fruit,a,items")
        @Assert(doc.root.table("cfg").getOrThrow().kind == TomlTableKind.Inline)
        @Assert(intAt(doc.getPath(["cfg", "x"])) == 1)
        @Assert(doc.root.table("fruit").getOrThrow().kind == TomlTableKind.Standard)
        @Assert(strAt(doc.getPath(["fruit", "apple", "color"])) == "red")
        @Assert(doc.root.table("a").getOrThrow().kind == TomlTableKind.Standard)
        @Assert(intAt(doc.getPath(["a", "v"])) == 2)

        let items = doc.root.array("items").getOrThrow()
        @Assert(items.size() == 2)
        let first = items.get(0).getOrThrow()
        let second = items.get(1).getOrThrow()
        match (first) {
            case TomlValue.TableValue(firstTable) =>
                @Assert(firstTable.kind == TomlTableKind.ArrayElement)
                @Assert(intAt(firstTable.get("id")) == 1)
                @Assert(strAt(firstTable.getPath(["meta", "tag"])) == "one")
            case _ => fail("第一个元素应为表")
        }
        match (second) {
            case TomlValue.TableValue(secondTable) =>
                @Assert(secondTable.kind == TomlTableKind.ArrayElement)
                @Assert(intAt(secondTable.get("id")) == 2)
                @Assert(strAt(secondTable.getPath(["meta", "tag"])) == "two")
            case _ => fail("第二个元素应为表")
        }
    }

    @TestCase
    public func emptyAndCommentOnlyDocuments(): Unit {
        for (text in ["", "  \n# c\n"]) {
            let doc = TomlParser.parse(text)
            @Assert(doc.root.kind == TomlTableKind.Root)
            @Assert(doc.root.entries.size == 0)
        }
    }

    @TestCase
    public func bomAndConstructedDomEquivalence(): Unit {
        let parsed = TomlParser.parse(String(Rune(0xFEFF)) + "a = 1\n[b]\nc = 2\n")
        let manual = TomlDocument()
        manual.root.set("a", TomlValue.IntegerValue(1))
        let b = TomlTable(kind: TomlTableKind.Standard)
        b.set("c", TomlValue.IntegerValue(2))
        manual.root.set("b", TomlValue.TableValue(b))
        @Assert(joinStrings(parsed.root.keys()) == joinStrings(manual.root.keys()))
        @Assert(parsed.root.table("b").getOrThrow().kind == manual.root.table("b").getOrThrow().kind)
        @Assert(intAt(parsed.getPath(["a"])) == intAt(manual.getPath(["a"])))
        @Assert(intAt(parsed.getPath(["b", "c"])) == intAt(manual.getPath(["b", "c"])))
    }

    @TestCase
    public func errorIncludesLineColumn(): Unit {
        let error = assertTomlError(
            {=> parseDocUnit("a = 1\nb = [1, 2")},
            kind: TomlErrorKind.Syntax,
            line: 2,
            column: 5
        )
        @Assert(error.message.contains("第 2 行第 5 列"))
    }

    @TestCase
    public func documentErrorsAndKinds(): Unit {
        assertTomlError({=> parseDocUnit("a = 1 b = 2")}, kind: TomlErrorKind.Syntax, line: 1)
        assertTomlError({=> parseDocUnit("a = 1\na = 2")}, kind: TomlErrorKind.DuplicateKey, line: 2)
        assertTomlError({=> parseDocUnit("a = 1\n[a]")}, kind: TomlErrorKind.TableConflict, line: 2)
        assertTomlError({=> parseDocUnit("[a]\nx = 1\n[a]")}, kind: TomlErrorKind.TableConflict, line: 3)
        assertTomlError({=> parseDocUnit("a = {}\n[a.b]")}, kind: TomlErrorKind.TableConflict, line: 2)
        let badUtf8: Array<Byte> = [0x61, 0x3D, 0x22, 0xC0, 0xAF, 0x22]
        assertTomlError({=> parseBytesUnit(badUtf8)}, kind: TomlErrorKind.InvalidUtf8, line: 1)
    }
}
