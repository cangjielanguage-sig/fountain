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
public class TomlException_test {
    @TestCase
    public func errorKindEqualityAndText(): Unit {
        let values = [
            TomlErrorKind.Syntax,
            TomlErrorKind.DuplicateKey,
            TomlErrorKind.TableConflict,
            TomlErrorKind.InvalidValue,
            TomlErrorKind.InvalidUtf8,
            TomlErrorKind.LimitExceeded,
            TomlErrorKind.WriterState
        ]
        let names = ["Syntax", "DuplicateKey", "TableConflict", "InvalidValue", "InvalidUtf8", "LimitExceeded", "WriterState"]
        for (i in 0..values.size) {
            @Assert(values[i] == values[i])
            @Assert(values[i].toString() == names[i])
            for (j in 0..values.size) {
                @Assert((values[i] == values[j]) == (i == j))
            }
        }
    }

    @TestCase
    public func exceptionWithoutPosition(): Unit {
        let e = TomlException("boom")
        @Assert(e.line == 0)
        @Assert(e.column == 0)
        @Assert(e.kind == TomlErrorKind.Syntax)
        @Assert(e.message == "boom")
    }

    @TestCase
    public func exceptionWithPosition(): Unit {
        let e = TomlException("坏值", 2, 3, kind: TomlErrorKind.InvalidValue)
        @Assert(e.line == 2)
        @Assert(e.column == 3)
        @Assert(e.kind == TomlErrorKind.InvalidValue)
        @Assert(e.message.contains("坏值"))
        @Assert(e.message.contains("第 2 行第 3 列"))
    }

    @TestCase
    public func parserOptionsDefaultsAndCustom(): Unit {
        let defaults = TomlParserOptions()
        @Assert(defaults.maxNestingDepth == 256)
        @Assert(defaults.maxStringBytes == 16 * 1024 * 1024)
        let custom = TomlParserOptions(maxNestingDepth: 3, maxStringBytes: 8)
        @Assert(custom.maxNestingDepth == 3)
        @Assert(custom.maxStringBytes == 8)
    }

    @TestCase
    public func writerOptionsDefaultsAndCustom(): Unit {
        let defaults = TomlWriterOptions()
        @Assert(defaults.newline == "\n")
        @Assert(defaults.trailingNewline)
        @Assert(defaults.spacesAroundEquals)
        let custom = TomlWriterOptions(newline: "\r\n", trailingNewline: false, spacesAroundEquals: false)
        @Assert(custom.newline == "\r\n")
        @Assert(!custom.trailingNewline)
        @Assert(!custom.spacesAroundEquals)
    }
}
