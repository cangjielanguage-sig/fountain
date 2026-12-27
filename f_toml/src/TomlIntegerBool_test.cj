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
public class TomlIntegerBool_test {
    @TestCase
    public func integerFormatsAndSigns(): Unit {
        @Assert(expectInt("1_000") == 1000)
        @Assert(expectInt("0xdead_beef") == 3735928559)
        @Assert(expectInt("0o755") == 493)
        @Assert(expectInt("0b1101_0010") == 210)
        @Assert(expectInt("-17") == -17)
        @Assert(expectInt("+99") == 99)
        @Assert(expectInt("0") == 0)
        @Assert(expectInt("+0") == 0)
        @Assert(expectInt("-0") == 0)
        @Assert(expectInt("0x00") == 0)
        @Assert(expectInt("0xDEADBEEF") == 3735928559)
        @Assert(expectInt("9223372036854775807") == Int64.Max)
        @Assert(expectInt("-9223372036854775808") == Int64.Min)
    }

    @TestCase
    public func invalidIntegers(): Unit {
        let bad = [
            "1__0", "_1", "1_", "01", "-01", "+01", "0_1", "+0x10", "-0x10", "0x", "0x_1", "0x1_",
            "0x1__2", "0o8", "0b2", "0X10", "0B1", "1a", "+", "-", "1.", "9223372036854775808",
            "-9223372036854775809", "0xFFFFFFFFFFFFFFFF", "0x8000000000000000"
        ]
        for (text in bad) {
            assertTomlError({=> readTomlValue(text)}, kind: TomlErrorKind.InvalidValue)
        }
    }

    @TestCase
    public func booleans(): Unit {
        @Assert(expectBool("true"))
        @Assert(!expectBool("false"))
        assertTomlError({=> readTomlValue("True")})
        assertTomlError({=> readTomlValue("FALSE")})
        let bad = ["tru", "truex", "falsee"]
        for (text in bad) {
            assertTomlError({=> readTomlValue(text)}, kind: TomlErrorKind.Syntax)
        }
    }
}
