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
import std.collection.ArrayList

internal func drainChars(stream: TomlCharStream): String {
    let out = ArrayList<Rune>()
    while (let Some(r) <- stream.advance()) {
        out.add(r)
    }
    String(out.toArray())
}

@Test
public class TomlCharStream_test {
    @TestCase
    public func validUtf8AcrossChunks(): Unit {
        for (chunk in [0, 1, 2, 3]) {
            let source = MemoryInputStream("中😀a", chunkSize: chunk)
            let stream = TomlCharStream(source)
            @Assert(stream.line == 1 && stream.column == 1)
            @Assert(drainChars(stream) == "中😀a")
            @Assert(stream.line == 1 && stream.column == 4)
        }
        let textStream = TomlCharStream("中😀a")
        @Assert(drainChars(textStream) == "中😀a")
    }

    @TestCase
    public func peekAndAdvance(): Unit {
        let stream = TomlCharStream("ab")
        @Assert(stream.peek().isSome())
        @Assert(stream.peek(0) == Some(r'a'))
        @Assert(stream.peek(1) == Some(r'b'))
        @Assert(stream.peek(2).isNone())
        @Assert(stream.line == 1 && stream.column == 1)
        @Assert(stream.advance() == Some(r'a'))
        @Assert(stream.line == 1 && stream.column == 2)
        @Assert(stream.advance() == Some(r'b'))
        @Assert(stream.advance().isNone())
        @Assert(stream.peek(0).isNone())
    }

    @TestCase
    public func bomIsIgnored(): Unit {
        let withBom = String(Rune(0xFEFF)) + "a=1"
        @Assert(drainChars(TomlCharStream(withBom)) == "a=1")
        let bytes = withBom.toArray()
        @Assert(drainChars(TomlCharStream(MemoryInputStream(bytes))) == "a=1")
        let secondBom = "a=" + String(Rune(0xFEFF)) + "1"
        @Assert(drainChars(TomlCharStream(secondBom)) == secondBom)
    }

    @TestCase
    public func crlfNormalizedAndBareCrRejected(): Unit {
        let stream = TomlCharStream("a\r\nb")
        @Assert(drainChars(stream) == "a\nb")
        @Assert(stream.line == 2 && stream.column == 2)
        assertTomlError({=> drainChars(TomlCharStream("a\rb"))}, kind: TomlErrorKind.Syntax, line: 1, column: 2)
        assertTomlError({=> drainChars(TomlCharStream("a\r"))}, kind: TomlErrorKind.Syntax, line: 1, column: 2)
    }

    @TestCase
    public func tabCountsAsOneColumn(): Unit {
        let stream = TomlCharStream("a\tb")
        @Assert(stream.line == 1 && stream.column == 1)
        stream.advance()
        @Assert(stream.line == 1 && stream.column == 2)
        stream.advance()
        @Assert(stream.line == 1 && stream.column == 3)
        stream.advance()
        @Assert(stream.line == 1 && stream.column == 4)
    }

    @TestCase
    public func invalidUtf8Rejected(): Unit {
        let cases: Array<(Array<Byte>, Int64)> = [
            ([0xE4, 0xB8], 1),
            ([0xC0, 0xAF], 1),
            ([0xED, 0xA0, 0x80], 1),
            ([0xF4, 0x90, 0x80, 0x80], 1),
            ([0x80], 1),
            ([0x61, 0xC0, 0xAF], 2)
        ]
        for ((data, column) in cases) {
            assertTomlError(
                {=> drainChars(TomlCharStream(MemoryInputStream(data, chunkSize: 1)))},
                kind: TomlErrorKind.InvalidUtf8,
                line: 1,
                column: column
            )
        }
    }

    @TestCase
    public func closeForwardsToResource(): Unit {
        let input = TrackingInputStream("x")
        let stream = TomlCharStream(input)
        stream.close()
        @Assert(input.closeCount == 1)
        stream.close()
        @Assert(input.closeCount == 2)
    }
}
