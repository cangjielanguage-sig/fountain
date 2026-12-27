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
public class TomlMultilineString_test {
    @TestCase
    public func basicMultilineAndFirstNewlineTrim(): Unit {
        @Assert(readStringText("\"\"\"\nhello\nworld\"\"\"") == "hello\nworld")
        @Assert(readStringText("\"\"\"\r\nhello\r\nworld\"\"\"") == "hello\nworld")
        @Assert(readStringText("\"\"\"\n\"\"\"") == "")
        @Assert(readStringText("\"\"\"a\"b\"\"c\"\"\"") == "a\"b\"\"c")
    }

    @TestCase
    public func lineEndingBackslash(): Unit {
        @Assert(readStringText("\"\"\"hello \\\n   world\"\"\"") == "hello world")
        @Assert(readStringText("\"\"\"hello \\   \nworld\"\"\"") == "hello world")
        @Assert(readStringText("\"\"\"a\\\n\n   b\"\"\"") == "ab")
        @Assert(readStringText("\"\"\"a\\tb\\\n  c\"\"\"") == "a\tbc")
    }

    @TestCase
    public func literalMultiline(): Unit {
        @Assert(readStringText("'''\nC:\\Users\\new'''") == "C:\\Users\\new")
        @Assert(readStringText("'''\r\na\r\nb'''") == "a\nb")
        @Assert(readStringText("'''\n'''") == "")
    }

    @TestCase
    public func trailingQuoteRuns(): Unit {
        @Assert(readStringText("\"\"\"x\"\"\"\"") == "x\"")
        @Assert(readStringText("\"\"\"x\"\"\"\"\"") == "x\"\"")
        assertTomlError({=> readStringText("\"\"\"x\"\"\"\"\"\"")}, kind: TomlErrorKind.Syntax)
        @Assert(readStringText("'''x''''") == "x'")
        @Assert(readStringText("'''x'''''") == "x''")
        assertTomlError({=> readStringText("'''x''''''")}, kind: TomlErrorKind.Syntax)
    }

    @TestCase
    public func unterminatedAndControlCharacters(): Unit {
        assertTomlError({=> readStringText("\"\"\"abc")}, kind: TomlErrorKind.Syntax)
        assertTomlError({=> readStringText("'''abc")}, kind: TomlErrorKind.Syntax)
        let ctrlBasic = "\"\"\"a" + String(Rune(0x01)) + "b\"\"\""
        assertTomlError({=> readStringText(ctrlBasic)}, kind: TomlErrorKind.Syntax)
        let ctrlLiteral = "'''a" + String(Rune(0x0B)) + "b'''"
        assertTomlError({=> readStringText(ctrlLiteral)}, kind: TomlErrorKind.Syntax)
        let del = "\"\"\"a" + String(Rune(0x7F)) + "b\"\"\""
        assertTomlError({=> readStringText(del)}, kind: TomlErrorKind.Syntax)
    }
}
