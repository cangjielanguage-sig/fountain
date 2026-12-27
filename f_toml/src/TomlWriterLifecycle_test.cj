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
public class TomlWriterLifecycle_test {
    @TestCase
    public func formattingOptions(): Unit {
        let crlf = TomlWriterOptions(newline: "\r\n", trailingNewline: true, spacesAroundEquals: false)
        @Assert(writeSingleDoc("a", TomlValue.IntegerValue(1), options: crlf) == "a=1\r\n")
        let compact = TomlWriterOptions(newline: "\n", trailingNewline: false, spacesAroundEquals: true)
        @Assert(writeSingleDoc("a", TomlValue.IntegerValue(1), options: compact) == "a = 1")
        assertTomlError({=> makeWriterWithNewline("\r")}, kind: TomlErrorKind.WriterState)
    }

    @TestCase
    public func flushCloseAndClosedState(): Unit {
        let output = RecordingOutputStream()
        let writer = TomlWriter(output)
        let doc = TomlDocument()
        doc.root.set("a", TomlValue.IntegerValue(1))
        writer.write(doc)
        writer.flush()
        @Assert(output.text() == "a = 1\n")
        @Assert(output.flushCount >= 1)
        writer.close()
        @Assert(output.closeCount == 1)
        assertTomlError({=> writer.flush()}, kind: TomlErrorKind.WriterState)
        assertTomlError({=> writer.write(doc)}, kind: TomlErrorKind.WriterState)
    }

    @TestCase
    public func writeTwiceAndDuplicateKeysRejected(): Unit {
        let output = RecordingOutputStream()
        let writer = TomlWriter(output)
        let doc = TomlDocument()
        doc.root.set("a", TomlValue.IntegerValue(1))
        writer.write(doc)
        assertTomlError({=> writer.write(doc)}, kind: TomlErrorKind.WriterState)
        assertTomlError({=> writeDuplicateDoc()}, kind: TomlErrorKind.WriterState)
    }

    @TestCase
    public func invalidTableKindsRejected(): Unit {
        let directArrayElement = TomlDocument()
        directArrayElement.root.set("x", TomlValue.TableValue(TomlTable(kind: TomlTableKind.ArrayElement)))
        assertTomlError({=> writeDocText(directArrayElement)}, kind: TomlErrorKind.WriterState)

        let directRoot = TomlDocument()
        directRoot.root.set("x", TomlValue.TableValue(TomlTable(kind: TomlTableKind.Root)))
        assertTomlError({=> writeDocText(directRoot)}, kind: TomlErrorKind.WriterState)

        let mixed = TomlArray(items: [
            TomlValue.TableValue(TomlTable(kind: TomlTableKind.ArrayElement)),
            TomlValue.IntegerValue(1)
        ])
        let mixedDoc = TomlDocument()
        mixedDoc.root.set("arr", TomlValue.ArrayValue(mixed))
        assertTomlError({=> writeDocText(mixedDoc)}, kind: TomlErrorKind.WriterState)

        let nestedElement = TomlArray(items: [
            TomlValue.TableValue(TomlTable(kind: TomlTableKind.ArrayElement))
        ])
        let inline = TomlTable(kind: TomlTableKind.Inline)
        inline.set("x", TomlValue.ArrayValue(nestedElement))
        let nestedDoc = TomlDocument()
        nestedDoc.root.set("cfg", TomlValue.TableValue(inline))
        assertTomlError({=> writeDocText(nestedDoc)}, kind: TomlErrorKind.WriterState)
    }

    @TestCase
    public func cycleRejected(): Unit {
        assertTomlError({=> writeCycleDoc()}, kind: TomlErrorKind.WriterState)
        let node = TomlTable(kind: TomlTableKind.Standard)
        let arr = TomlArray(items: [TomlValue.TableValue(node)])
        node.set("self", TomlValue.ArrayValue(arr))
        let doc = TomlDocument()
        doc.root.set("a", TomlValue.TableValue(node))
        assertTomlError({=> writeDocText(doc)}, kind: TomlErrorKind.WriterState)
    }

    @TestCase
    public func bufferedBulkWrite(): Unit {
        let doc = TomlDocument()
        for (i in 0..5000) {
            doc.root.set("key${i}", TomlValue.IntegerValue(i))
        }
        let output = RecordingOutputStream()
        let writer = TomlWriter(output)
        writer.write(doc)
        writer.close()
        @Assert(output.writeCount > 0)
        @Assert(output.writeCount < 100)
        let text = output.text()
        @Assert(text.startsWith("key0 = 0\n"))
        @Assert(text.endsWith("key4999 = 4999\n"))
    }
}
