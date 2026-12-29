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

internal func readStringText(text: String, options!: TomlParserOptions = TomlParserOptions()): String {
    TomlScanner(text, options: options).readStringLiteral()
}

@Test
public class TomlString_test {
    @TestCase
    public func basicEscapesAndUnicode(): Unit {
        let input = "\"a\\tb\\nc\\\"d\\\\e\\u4F60\\U0001F600\""
        @Assert(readStringText(input) == "a\tb\nc\"d\\e你😀")
        @Assert(readStringText("\"\"") == "")
        @Assert(readStringText("\"a\tb\"") == "a\tb")
    }

    @TestCase
    public func invalidEscapesAndUnicode(): Unit {
        let bad = [
            "\"\\/\"",
            "\"\\x41\"",
            "\"\\v\"",
            "\"\\u12\"",
            "\"\\uD800\"",
            "\"\\uDFFF\"",
            "\"\\U00110000\"",
            "\"\\uZZZZ\"",
            "\"abc\\"
        ]
        for (text in bad) {
            assertTomlError({=> readStringText(text)}, kind: TomlErrorKind.InvalidValue)
        }
    }

    @TestCase
    public func unterminatedAndControlCharacters(): Unit {
        assertTomlError({=> readStringText("\"abc")}, kind: TomlErrorKind.Syntax)
        assertTomlError({=> readStringText("\"a\nb\"")}, kind: TomlErrorKind.Syntax)
        let ctrl = "\"a" + String(Rune(0x01)) + "b\""
        assertTomlError({=> readStringText(ctrl)}, kind: TomlErrorKind.Syntax)
        let del = "\"a" + String(Rune(0x7F)) + "b\""
        assertTomlError({=> readStringText(del)}, kind: TomlErrorKind.Syntax)
    }

    @TestCase
    public func literalStrings(): Unit {
        @Assert(readStringText("'a\\b'") == "a\\b")
        @Assert(readStringText("''") == "")
        @Assert(readStringText("'a\tb'") == "a\tb")
        assertTomlError({=> readStringText("'a\nb'")}, kind: TomlErrorKind.Syntax)
        let ctrl = "'a" + String(Rune(0x01)) + "b'"
        assertTomlError({=> readStringText(ctrl)}, kind: TomlErrorKind.Syntax)
        assertTomlError({=> readStringText("'abc")}, kind: TomlErrorKind.Syntax)
    }
}
