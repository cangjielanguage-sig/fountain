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
public class TomlPullParser_test {
    @TestCase
    public func rootAndStandardTableEvents(): Unit {
        assertEventLog(
            "x = 1\n[server]\nhost = \"a\"\n",
            [
                "START document",
                "START table [] Root",
                "VALUE [x] 1",
                "START table [server] Standard",
                "VALUE [server.host] \"a\"",
                "END table [server]",
                "END table []",
                "END document"
            ]
        )
    }

    @TestCase
    public func eventToStringAndEndOfStream(): Unit {
        @Assert(TomlEvent.StartDocument.toString() == "START document")
        @Assert(TomlEvent.StartTable(TomlKeyPath([]), TomlTableKind.Root).toString() == "START table [] Root")
        @Assert(TomlEvent.StartTable(TomlKeyPath(["a.b"]), TomlTableKind.Standard).toString() ==
            "START table [\"a.b\"] Standard")
        @Assert(TomlEvent.KeyValue(TomlKeyPath(["a"]), TomlValue.IntegerValue(1)).toString() == "VALUE [a] 1")
        @Assert(TomlEvent.KeyValue(TomlKeyPath(["s"]), TomlValue.StringValue("x")).toString() == "VALUE [s] \"x\"")
        @Assert(TomlEvent.EndTable(TomlKeyPath(["a"])).toString() == "END table [a]")
        @Assert(TomlEvent.EndDocument.toString() == "END document")

        let parser = TomlPullParser(MemoryInputStream("a = 1"))
        var count: Int64 = 0
        while (let Some(_) <- parser.nextEvent()) {
            count++
        }
        @Assert(count == 5)
        @Assert(parser.nextEvent().isNone())
        @Assert(parser.nextEvent().isNone())
        parser.close()
    }

    @TestCase
    public func dottedKeyAbsolutePathEvents(): Unit {
        assertEventLog(
            "a.b = 1\n[t]\nc.d = 2\n",
            [
                "START document",
                "START table [] Root",
                "VALUE [a.b] 1",
                "START table [t] Standard",
                "VALUE [t.c.d] 2",
                "END table [t]",
                "END table []",
                "END document"
            ]
        )
    }

    @TestCase
    public func inlineTableIsSingleValueEvent(): Unit {
        assertEventLog(
            "t = { a = 1, b = [true, \"x\"] }",
            [
                "START document",
                "START table [] Root",
                "VALUE [t] { a = 1, b = [true, \"x\"] }",
                "END table []",
                "END document"
            ]
        )
    }

    @TestCase
    public func arrayTableEvents(): Unit {
        assertEventLog(
            "[[fruits]]\nname = \"apple\"\n[fruits.physical]\ncolor = \"red\"\n[[fruits]]\nname = \"banana\"\n",
            [
                "START document",
                "START table [] Root",
                "START table [fruits] ArrayElement",
                "VALUE [fruits.name] \"apple\"",
                "END table [fruits]",
                "START table [fruits.physical] Standard",
                "VALUE [fruits.physical.color] \"red\"",
                "END table [fruits.physical]",
                "START table [fruits] ArrayElement",
                "VALUE [fruits.name] \"banana\"",
                "END table [fruits]",
                "END table []",
                "END document"
            ]
        )
    }

    @TestCase
    public func implicitParentAndChildAfterParent(): Unit {
        assertEventLog(
            "[a.b]\ny = 2\n",
            [
                "START document",
                "START table [] Root",
                "START table [a.b] Standard",
                "VALUE [a.b.y] 2",
                "END table [a.b]",
                "END table []",
                "END document"
            ]
        )
        assertEventLog(
            "[a]\nx = 1\n[a.b]\ny = 2\n",
            [
                "START document",
                "START table [] Root",
                "START table [a] Standard",
                "VALUE [a.x] 1",
                "END table [a]",
                "START table [a.b] Standard",
                "VALUE [a.b.y] 2",
                "END table [a.b]",
                "END table []",
                "END document"
            ]
        )
    }

    @TestCase
    public func emptyAndCommentOnlyDocuments(): Unit {
        let expected = ["START document", "START table [] Root", "END table []", "END document"]
        assertEventLog("", expected)
        assertEventLog("  \n\t\n# only comment\n", expected)
    }

    @TestCase
    public func headerAndStatementSyntaxErrors(): Unit {
        let badHeaders = ["[ [a] ]", "[a] x = 1", "[a", "[[a]", "[a] # c\nmore"]
        for (text in badHeaders) {
            assertTomlError({=> pullUnit(text)}, kind: TomlErrorKind.Syntax)
        }
        assertTomlError({=> pullUnit("a = 1 b = 2")}, kind: TomlErrorKind.Syntax, line: 1)
        assertTomlError(
            {=> pullUnit("a = 1\na = 2")},
            kind: TomlErrorKind.DuplicateKey,
            line: 2
        )
        assertTomlError(
            {=> pullUnit("a = 1\n[a]\nb = 2\n[a]")},
            kind: TomlErrorKind.TableConflict,
            line: 2
        )
        assertTomlError(
            {=> pullUnit("[t]\na = 1\n[t.a]\nx = 2")},
            kind: TomlErrorKind.TableConflict,
            line: 3
        )
    }
}
