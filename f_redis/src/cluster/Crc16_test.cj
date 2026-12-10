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
        // 空 tag 不参与：{}foo 按整键算
        @Assert(slotOf("{}foo"), slotOf("{}foo"))
        @Assert(true, slotOf("{}foo") != slotOf("foo"))
        // 槽号范围
        @Assert(true, slotOf("a") >= 0 && slotOf("a") < SLOT_COUNT)
    }
}
