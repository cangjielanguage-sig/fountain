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

import std.collection.ArrayList

internal func eventLogOfPull(text: String, options!: TomlParserOptions = TomlParserOptions()): Array<String> {
    let parser = TomlPullParser(MemoryInputStream(text), options: options)
    let events = ArrayList<String>()
    while (let Some(event) <- parser.nextEvent()) {
        events.add(event.toString())
    }
    parser.close()
    events.toArray()
}

internal func eventLogText(text: String, options!: TomlParserOptions = TomlParserOptions()): String {
    joinStrings(eventLogOfPull(text, options: options), sep: "\n")
}

internal func assertEventLog(text: String, expected: Array<String>): Unit {
    let actual = eventLogOfPull(text)
    let expectedText = joinStrings(expected, sep: "\n")
    let actualText = joinStrings(actual, sep: "\n")
    assertTrue(actualText == expectedText, "事件日志不一致：\n期望:\n${expectedText}\n实际:\n${actualText}")
}

internal func parseDocText(text: String, options!: TomlParserOptions = TomlParserOptions()): TomlDocument {
    TomlParser.parse(text, options: options)
}

internal func parseDocUnit(text: String, options!: TomlParserOptions = TomlParserOptions()): Unit {
    let doc = TomlParser.parse(text, options: options)
    doc.get("__never__")
}

internal func pullUnit(text: String, options!: TomlParserOptions = TomlParserOptions()): Unit {
    let parser = TomlPullParser(MemoryInputStream(text), options: options)
    while (let Some(_) <- parser.nextEvent()) {}
    parser.close()
}
