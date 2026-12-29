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
public class TomlKeyPath_test {
    @TestCase
    public func rootAndChild(): Unit {
        let root = TomlKeyPath([])
        @Assert(root.isRoot())
        @Assert(root.segments.size == 0)
        @Assert(root.toString() == "")
        let path = root.child("a").child("b")
        @Assert(!path.isRoot())
        @Assert(path.segments.size == 2)
        @Assert(path.segments[0] == "a" && path.segments[1] == "b")
        @Assert(root.segments.size == 0)
        @Assert(TomlKeyPath("x").segments.size == 1)
    }

    @TestCase
    public func equalityBySegments(): Unit {
        @Assert(TomlKeyPath(["a.b", "c"]) == TomlKeyPath(["a.b", "c"]))
        @Assert(TomlKeyPath(["a.b", "c"]) != TomlKeyPath(["a", "b.c"]))
        @Assert(TomlKeyPath(["a"]) != TomlKeyPath(["a", "b"]))
        @Assert(TomlKeyPath([]) == TomlKeyPath([]))
    }

    @TestCase
    public func toDottedStringWithQuoting(): Unit {
        @Assert(TomlKeyPath(["ok_1", "a-b"]).toString() == "ok_1.a-b")
        @Assert(TomlKeyPath(["a.b", "c d", ""]).toString() == "\"a.b\".\"c d\".\"\"")
        @Assert(TomlKeyPath(["a\"b", "c\\d"]).toString() == "\"a\\\"b\".\"c\\\\d\"")
    }
}
