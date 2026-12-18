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
package fountain::f_base

import std.unittest.*
import std.unittest.testmacro.*

/**
 * HashBuilder 的泛型 append 按参数 mode 提供 @~local / @local? / @local! 三套重载：
 * 普通上下文走 @~local，local 上下文走 @local!，逐字节结果应与非泛型 append 一致。
 */
@Test
public class HashBuilder_test {
    @TestCase
    public func normalContextGenericAppendMatchesBytewise(): Unit {
        let values: Array<Byte> = [1u8, 2u8, 3u8]
        let viaGeneric = HashBuilder().append<Byte, Array<Byte>>(values).build()
        let viaBytewise = HashBuilder().append(1u8).append(2u8).append(3u8).build()
        @Assert(viaGeneric == viaBytewise)
    }

    @TestCase
    public func localContextGenericAppendMatchesBytewise(): Unit {
        let values = Array<Byte>(3, {_ => 1u8}) @ local!
        let viaGeneric = HashBuilder().append<Byte, Array<Byte>>(values).build()
        let viaBytewise = HashBuilder().append(1u8).append(1u8).append(1u8).build()
        @Assert(viaGeneric == viaBytewise)
    }
}
