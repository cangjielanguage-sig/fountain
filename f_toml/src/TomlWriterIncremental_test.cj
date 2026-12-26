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
public class TomlWriterIncremental_test {
    @TestCase
    public func rootKeysAndTrailingFormatting(): Unit {
        let output = RecordingOutputStream()
        let writer = TomlWriter(output)
        writer.keyValue(TomlKeyPath(["a"]), TomlValue.IntegerValue(1))
        writer.keyValue(TomlKeyPath(["b"]), TomlValue.StringValue("x"))
        writer.close()
        @Assert(output.text() == "a = 1\nb = \"x\"\n")

        let crlfOutput = RecordingOutputStream()
        let crlf = TomlWriter(crlfOutput, options: TomlWriterOptions(
            newline: "\r\n",
            trailingNewline: false,
            spacesAroundEquals: false
        ))
        crlf.keyValue(TomlKeyPath(["a"]), TomlValue.IntegerValue(1))
        crlf.close()
        @Assert(crlfOutput.text() == "a=1")
    }

    @TestCase
    public func nestedTablesRelativeHeaderPaths(): Unit {
        let output = RecordingOutputStream()
        let writer = TomlWriter(output)
        writer.startTable(TomlKeyPath(["server"]))
        writer.keyValue(TomlKeyPath(["host"]), TomlValue.StringValue("a"))
        writer.startTable(TomlKeyPath(["tls"]))
        writer.keyValue(TomlKeyPath(["enabled"]), TomlValue.BooleanValue(true))
        writer.endTable()
        writer.endTable()
        writer.startTable(TomlKeyPath(["a", "b"]))
        writer.keyValue(TomlKeyPath(["x"]), TomlValue.IntegerValue(1))
        writer.endTable()
        writer.close()
        let expected = "[server]\nhost = \"a\"\n[server.tls]\nenabled = true\n" +
            "[a.b]\nx = 1\n"
        @Assert(output.text() == expected)
    }

    @TestCase
    public func arrayTablesIncremental(): Unit {
        let output = RecordingOutputStream()
        let writer = TomlWriter(output)
        writer.startTable(TomlKeyPath(["items"]), array: true)
        writer.keyValue(TomlKeyPath(["id"]), TomlValue.IntegerValue(1))
        writer.startTable(TomlKeyPath(["meta"]))
        writer.keyValue(TomlKeyPath(["tag"]), TomlValue.StringValue("one"))
        writer.endTable()
        writer.endTable()
        writer.startTable(TomlKeyPath(["items"]), array: true)
        writer.keyValue(TomlKeyPath(["id"]), TomlValue.IntegerValue(2))
        writer.endTable()
        writer.close()
        let expected = "[[items]]\nid = 1\n[items.meta]\ntag = \"one\"\n" +
            "[[items]]\nid = 2\n"
        @Assert(output.text() == expected)
    }

    @TestCase
    public func inlineAndDottedKeyValues(): Unit {
        let inline = TomlTable(kind: TomlTableKind.Inline)
        inline.set("x", TomlValue.IntegerValue(1))
        let output = RecordingOutputStream()
        let writer = TomlWriter(output)
        writer.keyValue(TomlKeyPath(["a", "b"]), TomlValue.IntegerValue(1))
        writer.keyValue(TomlKeyPath(["cfg"]), TomlValue.TableValue(inline))
        writer.close()
        @Assert(output.text() == "a.b = 1\ncfg = { x = 1 }\n")
    }

    @TestCase
    public func matchesWholeTreeOutput(): Unit {
        let doc = TomlDocument()
        doc.root.set("title", TomlValue.StringValue("demo"))
        let server = TomlTable(kind: TomlTableKind.Standard)
        server.set("host", TomlValue.StringValue("a"))
        let tls = TomlTable(kind: TomlTableKind.Standard)
        tls.set("enabled", TomlValue.BooleanValue(true))
        server.set("tls", TomlValue.TableValue(tls))
        doc.root.set("server", TomlValue.TableValue(server))

        let first = TomlTable(kind: TomlTableKind.ArrayElement)
        first.set("id", TomlValue.IntegerValue(1))
        let second = TomlTable(kind: TomlTableKind.ArrayElement)
        second.set("id", TomlValue.IntegerValue(2))
        doc.root.set("items", TomlValue.ArrayValue(TomlArray(items: [
            TomlValue.TableValue(first),
            TomlValue.TableValue(second)
        ])))

        let output = RecordingOutputStream()
        let writer = TomlWriter(output)
        writer.keyValue(TomlKeyPath(["title"]), TomlValue.StringValue("demo"))
        writer.startTable(TomlKeyPath(["server"]))
        writer.keyValue(TomlKeyPath(["host"]), TomlValue.StringValue("a"))
        writer.startTable(TomlKeyPath(["tls"]))
        writer.keyValue(TomlKeyPath(["enabled"]), TomlValue.BooleanValue(true))
        writer.endTable()
        writer.endTable()
        writer.startTable(TomlKeyPath(["items"]), array: true)
        writer.keyValue(TomlKeyPath(["id"]), TomlValue.IntegerValue(1))
        writer.endTable()
        writer.startTable(TomlKeyPath(["items"]), array: true)
        writer.keyValue(TomlKeyPath(["id"]), TomlValue.IntegerValue(2))
        writer.endTable()
        writer.close()
        @Assert(output.text() == writeDocText(doc))
    }

    @TestCase
    public func parentSealedAfterChildAndRootSealedAfterTable(): Unit {
        let output = RecordingOutputStream()
        let writer = TomlWriter(output)
        writer.startTable(TomlKeyPath(["a"]))
        writer.keyValue(TomlKeyPath(["x"]), TomlValue.IntegerValue(1))
        writer.startTable(TomlKeyPath(["b"]))
        writer.endTable()
        assertTomlError(
            {=> writer.keyValue(TomlKeyPath(["y"]), TomlValue.IntegerValue(2))},
            kind: TomlErrorKind.WriterState
        )
        writer.endTable()
        assertTomlError(
            {=> writer.keyValue(TomlKeyPath(["z"]), TomlValue.IntegerValue(3))},
            kind: TomlErrorKind.WriterState
        )
        writer.close()
    }

    @TestCase
    public func duplicateKeyAndTableConflicts(): Unit {
        let output = RecordingOutputStream()
        let writer = TomlWriter(output)
        writer.keyValue(TomlKeyPath(["a"]), TomlValue.IntegerValue(1))
        assertTomlError(
            {=> writer.keyValue(TomlKeyPath(["a"]), TomlValue.IntegerValue(2))},
            kind: TomlErrorKind.WriterState
        )
        writer.keyValue(TomlKeyPath(["t", "x"]), TomlValue.IntegerValue(1))
        assertTomlError(
            {=> writer.keyValue(TomlKeyPath(["t", "x"]), TomlValue.IntegerValue(2))},
            kind: TomlErrorKind.WriterState
        )
        writer.startTable(TomlKeyPath(["s"]))
        writer.keyValue(TomlKeyPath(["k"]), TomlValue.IntegerValue(1))
        writer.endTable()
        assertTomlError(
            {=> writer.startTable(TomlKeyPath(["s"]))},
            kind: TomlErrorKind.WriterState
        )
        writer.startTable(TomlKeyPath(["arr"]), array: true)
        writer.endTable()
        assertTomlError(
            {=> writer.startTable(TomlKeyPath(["arr"]))},
            kind: TomlErrorKind.WriterState
        )
        writer.close()
    }

    @TestCase
    public func endTableAndUnclosedCloseErrors(): Unit {
        let output = RecordingOutputStream()
        let writer = TomlWriter(output)
        assertTomlError({=> writer.endTable()}, kind: TomlErrorKind.WriterState)
        writer.startTable(TomlKeyPath(["a"]))
        assertTomlError({=> writer.close()}, kind: TomlErrorKind.WriterState)
        writer.endTable()
        writer.close()
        @Assert(output.text() == "[a]\n")
    }

    @TestCase
    public func mixingTreeAndIncrementalRejected(): Unit {
        let doc = TomlDocument()
        doc.root.set("a", TomlValue.IntegerValue(1))

        let output = RecordingOutputStream()
        let incremental = TomlWriter(output)
        incremental.keyValue(TomlKeyPath(["a"]), TomlValue.IntegerValue(1))
        assertTomlError({=> incremental.write(doc)}, kind: TomlErrorKind.WriterState)
        incremental.close()

        let output2 = RecordingOutputStream()
        let tree = TomlWriter(output2)
        tree.write(doc)
        assertTomlError(
            {=> tree.startTable(TomlKeyPath(["a"]))},
            kind: TomlErrorKind.WriterState
        )
        assertTomlError(
            {=> tree.keyValue(TomlKeyPath(["b"]), TomlValue.IntegerValue(1))},
            kind: TomlErrorKind.WriterState
        )
        assertTomlError({=> tree.endTable()}, kind: TomlErrorKind.WriterState)
        tree.close()
    }

    @TestCase
    public func closedWriterRejectsIncrementalAndInlineValueRules(): Unit {
        let output = RecordingOutputStream()
        let writer = TomlWriter(output)
        let inline = TomlTable(kind: TomlTableKind.Inline)
        inline.set("x", TomlValue.IntegerValue(1))
        writer.keyValue(TomlKeyPath(["cfg"]), TomlValue.TableValue(inline))
        assertTomlError(
            {=> writer.keyValue(TomlKeyPath(["cfg", "y"]), TomlValue.IntegerValue(2))},
            kind: TomlErrorKind.WriterState
        )
        writer.close()
        assertTomlError(
            {=> writer.keyValue(TomlKeyPath(["a"]), TomlValue.IntegerValue(1))},
            kind: TomlErrorKind.WriterState
        )
        assertTomlError(
            {=> writer.startTable(TomlKeyPath(["a"]))},
            kind: TomlErrorKind.WriterState
        )
        assertTomlError({=> writer.endTable()}, kind: TomlErrorKind.WriterState)

        let output2 = RecordingOutputStream()
        let writer2 = TomlWriter(output2)
        let bad = TomlTable(kind: TomlTableKind.Inline)
        let arr = TomlArray(items: [TomlValue.TableValue(TomlTable(kind: TomlTableKind.ArrayElement))])
        bad.set("x", TomlValue.ArrayValue(arr))
        assertTomlError(
            {=> writer2.keyValue(TomlKeyPath(["cfg"]), TomlValue.TableValue(bad))},
            kind: TomlErrorKind.WriterState
        )
        assertTomlError(
            {=> writer2.keyValue(
                TomlKeyPath(["t"]),
                TomlValue.LocalTimeValue(TomlLocalTime(TomlTime(24, 0, 0)))
            )},
            kind: TomlErrorKind.InvalidValue
        )
        writer2.close()
    }
}
