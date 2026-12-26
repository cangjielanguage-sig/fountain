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
public class TomlKey_test {
    @TestCase
    public func bareKeys(): Unit {
        @Assert(TomlScanner("abc").readKeyPath() == TomlKeyPath(["abc"]))
        @Assert(TomlScanner("A-z_09").readKeyPath() == TomlKeyPath(["A-z_09"]))
        @Assert(TomlScanner("1234").readKeyPath() == TomlKeyPath(["1234"]))
    }

    @TestCase
    public func quotedAndDottedKeys(): Unit {
        @Assert(TomlScanner("\"a b\".'c.d'.e").readKeyPath() == TomlKeyPath(["a b", "c.d", "e"]))
        let spaced = TomlScanner("a . b\t.\t\"c.d\" . 'e f'").readKeyPath()
        @Assert(spaced == TomlKeyPath(["a", "b", "c.d", "e f"]))
        @Assert(TomlScanner("\"\"").readKeyPath() == TomlKeyPath([""]))
        @Assert(TomlScanner("''").readKeyPath() == TomlKeyPath([""]))
    }

    @TestCase
    public func escapedQuotedKey(): Unit {
        @Assert(TomlScanner("\"a\\tb\"").readKeyPath() == TomlKeyPath(["a\tb"]))
    }

    @TestCase
    public func invalidBareAndEmptySegments(): Unit {
        let bad = ["é", "?", "a..b", ".a", "a.", ".", "a. .b"]
        for (text in bad) {
            assertTomlError({=> TomlScanner(text).readKeyPath()}, kind: TomlErrorKind.Syntax)
        }
    }

    @TestCase
    public func pathDepthLimit(): Unit {
        let options = TomlParserOptions(maxNestingDepth: 2)
        @Assert(TomlScanner("a.b", options: options).readKeyPath() == TomlKeyPath(["a", "b"]))
        assertTomlError(
            {=> TomlScanner("a.b.c", options: options).readKeyPath()},
            kind: TomlErrorKind.LimitExceeded
        )
    }
}
