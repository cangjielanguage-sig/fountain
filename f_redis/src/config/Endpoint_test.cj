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
package fountain::f_redis.config

import fountain::f_redis.exception.RedisErrorException
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Endpoint_test {
    @TestCase
    public func parsePortAcceptsRangeAndRejectsOutOfRange(): Unit {
        @Assert(UInt16(1), parsePort("1"))
        @Assert(UInt16(6379), parsePort("6379"))
        @Assert(UInt16(65535), parsePort("65535"))
        for (bad in ["0", "65536", "-1", "abc", ""]) {
            var rejected = false
            try {
                let _ = parsePort(bad)
            } catch (e: RedisErrorException) {
                rejected = true
            }
            @Assert(true, rejected)
        }
    }

    @TestCase
    public func parseNodeAddressSupportsIpv6AndValidatesPort(): Unit {
        let plain = parseNodeAddress("127.0.0.1:6379")
        @Assert("127.0.0.1", plain[0])
        @Assert(UInt16(6379), plain[1])
        let v6 = parseNodeAddress("[::1]:6379")
        @Assert("::1", v6[0])
        @Assert(UInt16(6379), v6[1])
        let fullV6 = parseNodeAddress("[2001:db8::1]:6380")
        @Assert("2001:db8::1", fullV6[0])
        @Assert(UInt16(6380), fullV6[1])
        for (bad in ["[::1]:0", "[::1]:65536", "[::1]", "host:", "host", ":6379", "[::1]6379"]) {
            var rejected = false
            try {
                let _ = parseNodeAddress(bad)
            } catch (e: RedisErrorException) {
                rejected = true
            }
            @Assert(true, rejected)
        }
    }
}
