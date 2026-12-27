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
public class TomlArrayParse_test {
    @TestCase
    public func emptyAndMultilineArrays(): Unit {
        let empty = expectArrayValue("[]")
        @Assert(empty.size() == 0)
        let text = "[\n  1, # one\n  \"two\",\n  [true],\n]"
        let arr = expectArrayValue(text)
        @Assert(arr.size() == 3)
        @Assert(intAt(arr.get(0)) == 1)
        @Assert(strAt(arr.get(1)) == "two")
        match (arr.get(2)) {
            case Some(TomlValue.ArrayValue(inner)) =>
                @Assert(inner.size() == 1)
                match (inner.get(0)) {
                    case Some(TomlValue.BooleanValue(v)) => @Assert(v)
                    case _ => fail("嵌套数组元素应为 true")
                }
            case _ => fail("第三个元素应为数组")
        }
    }

    @TestCase
    public func nestedAndWhitespaceArrays(): Unit {
        let arr = expectArrayValue("[ [1, 2] , [3] ]")
        @Assert(arr.size() == 2)
        match (arr.get(0)) {
            case Some(TomlValue.ArrayValue(inner)) =>
                @Assert(inner.size() == 2)
                @Assert(intAt(inner.get(1)) == 2)
            case _ => fail("应为嵌套数组")
        }
        @Assert(expectArrayValue("[1, 2, ]").size() == 2)
        @Assert(expectArrayValue("[ # c\n ]").size() == 0)
    }

    @TestCase
    public func invalidArrays(): Unit {
        let bad = ["[1 2]", "[1,,2]", "[1", "[1, ", "[,1]", "[1 # c"]
        for (text in bad) {
            assertTomlError({=> readTomlValue(text)}, kind: TomlErrorKind.Syntax)
        }
        let controlComment = "[1, # " + String(Rune(0x01)) + "\n]"
        assertTomlError({=> readTomlValue(controlComment)}, kind: TomlErrorKind.Syntax)
    }

    @TestCase
    public func nestingDepthLimit(): Unit {
        let options = TomlParserOptions(maxNestingDepth: 2)
        @Assert(expectArrayValue("[1]", options: options).size() == 1)
        @Assert(expectArrayValue("[[1]]", options: options).size() == 1)
        assertTomlError(
            {=> readTomlValue("[[[1]]]", options: options)},
            kind: TomlErrorKind.LimitExceeded
        )
    }
}
