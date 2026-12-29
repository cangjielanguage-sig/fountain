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

internal func keyPath(parts: Array<String>): TomlKeyPath {
    TomlKeyPath(parts)
}

@Test
public class TomlTableResolver_test {
    @TestCase
    public func rootKeysAndDuplicates(): Unit {
        let resolver = TomlTableResolver()
        resolver.defineKey(keyPath(["a", "b"]))
        resolver.defineKey(keyPath(["a", "c"]))
        resolver.defineKey(keyPath(["b"]))
        assertTomlError({=> resolver.defineKey(keyPath(["b"]))}, kind: TomlErrorKind.DuplicateKey)
        assertTomlError({=> resolver.defineKey(keyPath(["a", "b"]))}, kind: TomlErrorKind.DuplicateKey)
        assertTomlError({=> resolver.defineKey(keyPath(["a"]))}, kind: TomlErrorKind.DuplicateKey)
    }

    @TestCase
    public func standardTablesAndImplicitParents(): Unit {
        let resolver = TomlTableResolver()
        resolver.openStandardTable(keyPath(["a", "b"]))
        resolver.defineKey(keyPath(["x"]))
        resolver.openStandardTable(keyPath(["a"]))
        resolver.defineKey(keyPath(["y"]))
        assertTomlError(
            {=> resolver.openStandardTable(keyPath(["a", "b"]))},
            kind: TomlErrorKind.TableConflict
        )
        assertTomlError(
            {=> resolver.openStandardTable(keyPath(["a"]))},
            kind: TomlErrorKind.TableConflict
        )
        let duplicate = TomlTableResolver()
        duplicate.openStandardTable(keyPath(["a"]))
        assertTomlError(
            {=> duplicate.openStandardTable(keyPath(["a"]))},
            kind: TomlErrorKind.TableConflict
        )
    }

    @TestCase
    public func headerThroughScalarOrArrayConflicts(): Unit {
        let resolver = TomlTableResolver()
        resolver.defineKey(keyPath(["a"]))
        assertTomlError(
            {=> resolver.openStandardTable(keyPath(["a", "b"]))},
            kind: TomlErrorKind.TableConflict
        )
        assertTomlError(
            {=> resolver.openArrayTable(keyPath(["a", "b"]))},
            kind: TomlErrorKind.TableConflict
        )
    }

    @TestCase
    public func depthLimitAppliesToPaths(): Unit {
        let options = TomlParserOptions(maxNestingDepth: 2)
        let resolver = TomlTableResolver(options: options)
        resolver.defineKey(keyPath(["a", "b"]))
        assertTomlError(
            {=> resolver.defineKey(keyPath(["a", "b", "c"]))},
            kind: TomlErrorKind.LimitExceeded
        )
        assertTomlError(
            {=> resolver.openStandardTable(keyPath(["x", "y", "z"]))},
            kind: TomlErrorKind.LimitExceeded
        )
    }

    @TestCase
    public func arrayTablesAppendAndNest(): Unit {
        let resolver = TomlTableResolver()
        resolver.openArrayTable(keyPath(["a", "b"]))
        resolver.defineKey(keyPath(["x"]))
        resolver.openArrayTable(keyPath(["a", "b"]))
        resolver.defineKey(keyPath(["x"]))
        resolver.openStandardTable(keyPath(["a", "b", "c"]))
        resolver.defineKey(keyPath(["y"]))
        let deep = TomlTableResolver()
        deep.openArrayTable(keyPath(["a"]))
        deep.openArrayTable(keyPath(["a", "b"]))
        deep.defineKey(keyPath(["x"]))
        deep.openArrayTable(keyPath(["a", "b"]))
        deep.defineKey(keyPath(["x"]))
    }

    @TestCase
    public func arrayElementSubtablesDoNotLeak(): Unit {
        let resolver = TomlTableResolver()
        resolver.openArrayTable(keyPath(["fruits"]))
        resolver.defineKey(keyPath(["name"]))
        resolver.openStandardTable(keyPath(["fruits", "physical"]))
        resolver.defineKey(keyPath(["color"]))
        resolver.openArrayTable(keyPath(["fruits"]))
        resolver.defineKey(keyPath(["name"]))
        resolver.openStandardTable(keyPath(["fruits", "physical"]))
        resolver.defineKey(keyPath(["color"]))
    }

    @TestCase
    public func arrayTableConflicts(): Unit {
        let tableFirst = TomlTableResolver()
        tableFirst.openStandardTable(keyPath(["a"]))
        assertTomlError(
            {=> tableFirst.openArrayTable(keyPath(["a"]))},
            kind: TomlErrorKind.TableConflict
        )
        let arrayFirst = TomlTableResolver()
        arrayFirst.openArrayTable(keyPath(["a"]))
        assertTomlError(
            {=> arrayFirst.openStandardTable(keyPath(["a"]))},
            kind: TomlErrorKind.TableConflict
        )
        let scalarFirst = TomlTableResolver()
        scalarFirst.defineKey(keyPath(["a"]))
        assertTomlError(
            {=> scalarFirst.openArrayTable(keyPath(["a"]))},
            kind: TomlErrorKind.TableConflict
        )
        let inlineFirst = TomlTableResolver()
        inlineFirst.defineKey(keyPath(["a"]), isInline: true)
        assertTomlError(
            {=> inlineFirst.openArrayTable(keyPath(["a"]))},
            kind: TomlErrorKind.TableConflict
        )
        let implicitThenArray = TomlTableResolver()
        implicitThenArray.openStandardTable(keyPath(["a", "b"]))
        assertTomlError(
            {=> implicitThenArray.openArrayTable(keyPath(["a"]))},
            kind: TomlErrorKind.TableConflict
        )
    }

    @TestCase
    public func dottedKeysCreateAndExtendTables(): Unit {
        let resolver = TomlTableResolver()
        resolver.defineKey(keyPath(["fruit", "apple", "color"]))
        resolver.defineKey(keyPath(["fruit", "apple", "taste", "sweet"]))
        resolver.defineKey(keyPath(["fruit", "orange"]))
        assertTomlError(
            {=> resolver.openStandardTable(keyPath(["fruit", "apple"]))},
            kind: TomlErrorKind.TableConflict
        )
        assertTomlError(
            {=> resolver.openStandardTable(keyPath(["fruit", "apple", "taste"]))},
            kind: TomlErrorKind.TableConflict
        )
        resolver.openStandardTable(keyPath(["fruit", "apple", "texture"]))
        resolver.defineKey(keyPath(["smooth"]))
    }

    @TestCase
    public func dottedKeysInsideHeaderTable(): Unit {
        let resolver = TomlTableResolver()
        resolver.openStandardTable(keyPath(["fruit"]))
        resolver.defineKey(keyPath(["apple", "color"]))
        resolver.defineKey(keyPath(["apple", "taste", "sweet"]))
        assertTomlError(
            {=> resolver.openStandardTable(keyPath(["fruit", "apple"]))},
            kind: TomlErrorKind.TableConflict
        )
        resolver.openStandardTable(keyPath(["fruit", "apple", "texture"]))
        resolver.defineKey(keyPath(["smooth"]))
    }

    @TestCase
    public func dottedKeyCannotTraverseExplicitOrInline(): Unit {
        let explicit = TomlTableResolver()
        explicit.openStandardTable(keyPath(["a", "b"]))
        explicit.openStandardTable(keyPath(["a"]))
        assertTomlError(
            {=> explicit.defineKey(keyPath(["b", "x"]))},
            kind: TomlErrorKind.TableConflict
        )
        let inlineTable = TomlTableResolver()
        inlineTable.defineKey(keyPath(["x"]), isInline: true)
        assertTomlError(
            {=> inlineTable.defineKey(keyPath(["x", "y"]))},
            kind: TomlErrorKind.TableConflict
        )
        assertTomlError(
            {=> inlineTable.openStandardTable(keyPath(["x", "child"]))},
            kind: TomlErrorKind.TableConflict
        )
    }

    @TestCase
    public func dottedKeyPromotesImplicitTable(): Unit {
        let resolver = TomlTableResolver()
        resolver.openStandardTable(keyPath(["a", "b", "c"]))
        resolver.openStandardTable(keyPath(["a"]))
        resolver.defineKey(keyPath(["b", "x"]))
        assertTomlError(
            {=> resolver.openStandardTable(keyPath(["a", "b"]))},
            kind: TomlErrorKind.TableConflict
        )
        resolver.openStandardTable(keyPath(["a", "b", "child"]))
        resolver.defineKey(keyPath(["y"]))
    }
}
