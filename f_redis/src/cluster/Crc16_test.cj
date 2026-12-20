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
package fountain::f_redis.cluster

import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Crc16_test {
    @TestCase
    public func crc16MatchesKnownVectors(): Unit {
        // CRC-16/XMODEM 标准校验值
        @Assert(0x31C3, crc16("123456789".toArray()))
        @Assert(0x0000, crc16("".toArray()))
        @Assert(0x58E5, crc16("A".toArray()))
    }

    @TestCase
    public func slotsMatchRedisReference(): Unit {
        // Redis Cluster 官方示例：foo → 12182
        @Assert(12182, slotOf("foo"))
        // hash tag：{user1000}.following 与 user1000 同槽
        @Assert(slotOf("user1000"), slotOf("{user1000}.following"))
        @Assert(slotOf("user1000"), slotOf("{user1000}.followers"))
        // 空 tag 不参与：{}foo 按整键算（与整键 CRC16 % 16384 相等，且不等于去掉花括号的 foo）
        @Assert(Int64(crc16("{}foo".toArray())) % SLOT_COUNT, slotOf("{}foo"))
        @Assert(true, slotOf("{}foo") != slotOf("foo"))
        // 先闭后开 }{：没有位于 { 之后的 }，同样按整键算
        @Assert(Int64(crc16("}{".toArray())) % SLOT_COUNT, slotOf("}{"))
        // 正常 tag：只取花括号内内容
        @Assert(slotOf("bar"), slotOf("foo{bar}zap"))
        // 槽号范围
        @Assert(true, slotOf("a") >= 0 && slotOf("a") < SLOT_COUNT)
    }
}
