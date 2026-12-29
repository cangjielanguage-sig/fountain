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
public class TomlFloat_test {
    @TestCase
    public func validFloats(): Unit {
        @Assert(expectFloat("1.0") == 1.0)
        @Assert(expectFloat("-2e-3") == -0.002)
        @Assert(expectFloat("6.626e-34") == 6.626e-34)
        @Assert(expectFloat("224_617.445_991_228") == 224617.445991228)
        @Assert(expectFloat("1e06") == 1.0e6)
        @Assert(expectFloat("+1.0") == 1.0)
        @Assert(expectFloat("0.0") == 0.0)
        @Assert(expectFloat("0.5") == 0.5)
        @Assert(expectFloat("1E2") == 100.0)
        @Assert(expectFloat("1.7976931348623157e308") == 1.7976931348623157e308)
    }

    @TestCase
    public func negativeZeroPreserved(): Unit {
        let value = expectFloat("-0.0")
        @Assert(value == 0.0)
        @Assert(1.0 / value < 0.0)
        @Assert(1.0 / expectFloat("0.0") > 0.0)
    }

    @TestCase
    public func specialFloats(): Unit {
        @Assert(expectFloat("inf") == Float64.Inf)
        @Assert(expectFloat("+inf") == Float64.Inf)
        @Assert(expectFloat("-inf") == -Float64.Inf)
        @Assert(expectFloat("nan").isNaN())
        @Assert(expectFloat("+nan").isNaN())
        @Assert(expectFloat("-nan").isNaN())
    }

    @TestCase
    public func invalidFloats(): Unit {
        let bad = [
            "1.", ".5", "1e", "1e+", "01.0", "1._0", "1_.0", "1.0_", "1e_1", "1e+_1", "1e1_",
            "1.0.0", "1e400", "INF", "NaN", "Inf", "inF"
        ]
        for (text in bad) {
            assertTomlError({=> readTomlValue(text)}, kind: TomlErrorKind.InvalidValue)
        }
    }
}
