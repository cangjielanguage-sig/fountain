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

internal func writeDocText(doc: TomlDocument, options!: TomlWriterOptions = TomlWriterOptions()): String {
    let output = RecordingOutputStream()
    let writer = TomlWriter(output, options: options)
    writer.write(doc)
    writer.close()
    output.text()
}

internal func writeTableText(table: TomlTable, options!: TomlWriterOptions = TomlWriterOptions()): String {
    let output = RecordingOutputStream()
    let writer = TomlWriter(output, options: options)
    writer.write(table)
    writer.close()
    output.text()
}

internal func writeSingleDoc(
    key: String,
    value: TomlValue,
    options!: TomlWriterOptions = TomlWriterOptions()
): String {
    let doc = TomlDocument()
    doc.root.set(key, value)
    writeDocText(doc, options: options)
}

internal func writeDuplicateDoc(): String {
    let doc = TomlDocument()
    doc.root.entries.add(TomlEntry("a", TomlValue.IntegerValue(1)))
    doc.root.entries.add(TomlEntry("a", TomlValue.IntegerValue(2)))
    writeDocText(doc)
}

internal func makeWriterWithNewline(newline: String): Unit {
    let output = RecordingOutputStream()
    let writer = TomlWriter(output, options: TomlWriterOptions(newline: newline))
    writer.close()
}

internal func writeCycleDoc(): String {
    let node = TomlTable(kind: TomlTableKind.Standard)
    node.set("self", TomlValue.TableValue(node))
    let doc = TomlDocument()
    doc.root.set("a", TomlValue.TableValue(node))
    writeDocText(doc)
}
