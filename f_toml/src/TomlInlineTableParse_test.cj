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
public class TomlInlineTableParse_test {
    @TestCase
    public func emptyAndSimpleInlineTables(): Unit {
        @Assert(expectTableValue("{}").entries.size == 0)
        @Assert(expectTableValue("{ }").entries.size == 0)
        let table = expectTableValue("{ a = 1, b = \"x\" }")
        @Assert(table.kind == TomlTableKind.Inline)
        @Assert(joinStrings(table.keys()) == "a,b")
        @Assert(intAt(table.get("a")) == 1)
        @Assert(strAt(table.get("b")) == "x")
    }

    @TestCase
    public func nestedAndDottedInlineTables(): Unit {
        let nested = expectTableValue("{ a = { b = 2 }, c = [1, 2] }")
        @Assert(nested.getPath(["a", "b"]).isSome())
        @Assert(intAt(nested.getPath(["a", "b"])) == 2)
        match (nested.get("c")) {
            case Some(TomlValue.ArrayValue(arr)) => @Assert(arr.size() == 2)
            case _ => fail("c 应为数组")
        }
        let dotted = expectTableValue("{ a.b = 1, a.c = 2 }")
        @Assert(intAt(dotted.getPath(["a", "b"])) == 1)
        @Assert(intAt(dotted.getPath(["a", "c"])) == 2)
        let noSpaces = expectTableValue("{a=1,b=2}")
        @Assert(joinStrings(noSpaces.keys()) == "a,b")
    }

    @TestCase
    public func structuralNewlineCommentAndTrailingCommaRejected(): Unit {
        assertTomlError({=> readTomlValue("{ a = 1, }")}, kind: TomlErrorKind.Syntax)
        assertTomlError({=> readTomlValue("{ a = 1,\n b = 2 }")}, kind: TomlErrorKind.Syntax)
        assertTomlError({=> readTomlValue("{\n a = 1 }")}, kind: TomlErrorKind.Syntax)
        assertTomlError({=> readTomlValue("{ a = 1, # c\n b = 2 }")}, kind: TomlErrorKind.Syntax)
        assertTomlError({=> readTomlValue("{ a = 1 # c\n}")}, kind: TomlErrorKind.Syntax)
        assertTomlError({=> readTomlValue("{ a = 1 b = 2 }")}, kind: TomlErrorKind.Syntax)
        assertTomlError({=> readTomlValue("{ a = }")}, kind: TomlErrorKind.Syntax)
        assertTomlError({=> readTomlValue("{ a }")}, kind: TomlErrorKind.Syntax)
    }

    @TestCase
    public func nestedValueNewlinesAllowed(): Unit {
        let table = expectTableValue("{ a = [\n 1,\n 2\n] }")
        match (table.get("a")) {
            case Some(TomlValue.ArrayValue(arr)) => @Assert(arr.size() == 2)
            case _ => fail("a 应为数组")
        }
        let withMultiline = expectTableValue("{ s = \"\"\"a\nb\"\"\" }")
        @Assert(strAt(withMultiline.get("s")) == "a\nb")
    }

    @TestCase
    public func duplicateAndConflictInsideInlineTable(): Unit {
        assertTomlError({=> readTomlValue("{ a = 1, a = 2 }")}, kind: TomlErrorKind.DuplicateKey)
        assertTomlError({=> readTomlValue("{ a.b = 1, a.b = 2 }")}, kind: TomlErrorKind.DuplicateKey)
        assertTomlError({=> readTomlValue("{ a = 1, a.b = 2 }")}, kind: TomlErrorKind.TableConflict)
        assertTomlError({=> readTomlValue("{ a = { b = 1 }, a.c = 2 }")}, kind: TomlErrorKind.TableConflict)
        let kindTable = expectTableValue("{ a.b = 1 }")
        match (kindTable.get("a")) {
            case Some(TomlValue.TableValue(inner)) => @Assert(inner.kind == TomlTableKind.Inline)
            case _ => fail("a 应为内联子表")
        }
    }
}
