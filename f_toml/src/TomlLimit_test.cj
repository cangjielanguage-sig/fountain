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

internal func nestedArrayText(depth: Int64): String {
    repeatText("[", depth) + "1" + repeatText("]", depth)
}

@Test
public class TomlLimit_test {
    @TestCase
    public func defaultNestingDepthBoundary(): Unit {
        let doc = TomlParser.parse("v = " + nestedArrayText(256))
        @Assert(doc.get("v").isSome())
        assertTomlError(
            {=> parseDocUnit("v = " + nestedArrayText(257))},
            kind: TomlErrorKind.LimitExceeded
        )
    }

    @TestCase
    public func deepNestingDoesNotOverflowStack(): Unit {
        let text = "v = " + nestedArrayText(10000)
        assertTomlError(
            {=> parseDocUnit(text)},
            kind: TomlErrorKind.LimitExceeded
        )
        assertTomlError(
            {=> parseDocUnit("v = " + repeatText("[[[[[", 5000))},
            kind: TomlErrorKind.LimitExceeded
        )
    }

    @TestCase
    public func stringByteLimitThroughParser(): Unit {
        let options = TomlParserOptions(maxStringBytes: 4)
        let mixed = TomlParser.parse("s = \"1234\"\nt = \"中\"", options: options)
        @Assert(strAt(mixed.get("s")) == "1234")
        @Assert(strAt(mixed.get("t")) == "中")
        let ok = TomlParser.parse("s = \"1234\"", options: options)
        @Assert(strAt(ok.get("s")) == "1234")
        assertTomlError(
            {=> parseDocUnit("s = \"12345\"", options: options)},
            kind: TomlErrorKind.LimitExceeded
        )
        assertTomlError(
            {=> parseDocUnit("\"中\" = \"ok\"", options: TomlParserOptions(maxStringBytes: 2))},
            kind: TomlErrorKind.LimitExceeded
        )
    }

    @TestCase
    public func pathDepthLimitsThroughParser(): Unit {
        let options = TomlParserOptions(maxNestingDepth: 2)
        @Assert(intAt(TomlParser.parse("a.b = 1", options: options).getPath(["a", "b"])) == 1)
        assertTomlError(
            {=> parseDocUnit("a.b.c = 1", options: options)},
            kind: TomlErrorKind.LimitExceeded
        )
        assertTomlError(
            {=> parseDocUnit("[a.b.c]\nx = 1", options: options)},
            kind: TomlErrorKind.LimitExceeded
        )
    }

    @TestCase
    public func parserOptionsAreInstanceScoped(): Unit {
        let tight = TomlParserOptions(maxStringBytes: 2)
        let loose = TomlParserOptions(maxStringBytes: 16)
        for (_ in 0..2) {
            assertTomlError(
                {=> parseDocUnit("s = \"abc\"", options: tight)},
                kind: TomlErrorKind.LimitExceeded
            )
            let ok = TomlParser.parse("s = \"abc\"", options: loose)
            @Assert(strAt(ok.get("s")) == "abc")
            let okAfter = TomlParser.parse("s = \"ab\"", options: tight)
            @Assert(strAt(okAfter.get("s")) == "ab")
        }
    }
}
