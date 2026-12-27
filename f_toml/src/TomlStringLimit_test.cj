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
public class TomlStringLimit_test {
    @TestCase
    public func decodedStringBytesBoundary(): Unit {
        let four = TomlParserOptions(maxStringBytes: 4)
        @Assert(readStringText("\"1234\"", options: four) == "1234")
        assertTomlError(
            {=> readStringText("\"12345\"", options: four)},
            kind: TomlErrorKind.LimitExceeded
        )
        let three = TomlParserOptions(maxStringBytes: 3)
        @Assert(readStringText("\"中\"", options: three) == "中")
        assertTomlError(
            {=> readStringText("\"中a\"", options: three)},
            kind: TomlErrorKind.LimitExceeded
        )
        let two = TomlParserOptions(maxStringBytes: 2)
        assertTomlError(
            {=> readStringText("\"中\"", options: two)},
            kind: TomlErrorKind.LimitExceeded
        )
        let six = TomlParserOptions(maxStringBytes: 3)
        @Assert(readStringText("\"\\u4F60\"", options: six) == "你")
        assertTomlError(
            {=> readStringText("\"\\u4F60a\"", options: six)},
            kind: TomlErrorKind.LimitExceeded
        )
    }

    @TestCase
    public func quotedKeyBytesBoundary(): Unit {
        let four = TomlParserOptions(maxStringBytes: 4)
        @Assert(TomlScanner("\"1234\"", options: four).readKeyPath() == TomlKeyPath(["1234"]))
        assertTomlError(
            {=> TomlScanner("\"12345\"", options: four).readKeyPath()},
            kind: TomlErrorKind.LimitExceeded
        )
        let two = TomlParserOptions(maxStringBytes: 2)
        assertTomlError(
            {=> TomlScanner("\"中\"", options: two).readKeyPath()},
            kind: TomlErrorKind.LimitExceeded
        )
    }
}
