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
package fountain::f_redis.command

import fountain::f_redis.exception.UnavailableNodeException
import std.sync.AtomicInt64
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Command_test {
    @TestCase
    public func unavailableThrowsWithNodeMessage(): Unit {
        let c = UnavailableNodeCommand("10.0.0.1", 6379)
        try {
            c.get("k")
            @Fail("expected UnavailableNodeException")
        } catch (e: UnavailableNodeException) {
            @Assert("10.0.0.1:6379", e.message)
        }
    }

    @TestCase
    public func unavailableCoversOtherGroups(): Unit {
        let c = UnavailableNodeCommand("h", 1)
        var hit = 0
        try {
            c.bfAdd("k", "item")
        } catch (e: UnavailableNodeException) {
            hit += 1
        }
        try {
            c.zcard("k")
        } catch (e: UnavailableNodeException) {
            hit += 1
        }
        try {
            c.publish("ch", "m")
        } catch (e: UnavailableNodeException) {
            hit += 1
        }
        @Assert(3, hit)
    }

    @TestCase
    public func unavailableIsAssignableToCommand(): Unit {
        let c: Command = UnavailableNodeCommand("h", 2)
        @Assert(false, c.isClosed())
    }

    @TestCase
    public func closeOnUnavailableIsNoOp(): Unit {
        let c = UnavailableNodeCommand("h", 3)
        @Assert(false, c.isClosed())
        c.close()
        @Assert(false, c.isClosed())
    }

    @TestCase
    public func unavailableCoverVariantMethods(): Unit {
        let c: Command = UnavailableNodeCommand("h", 4)
        var hit = 0
        try { c.sortStore("k", "dst", byPattern: None, limitOffset: None, limitCount: None, getPatterns: [], asc: false, desc: false, alphaSorting: false); } catch (e: UnavailableNodeException) { hit += 1 }
        try { c.bitfieldOps("k", []); } catch (e: UnavailableNodeException) { hit += 1 }
        try { c.zrandmemberOne("k"); } catch (e: UnavailableNodeException) { hit += 1 }
        try { c.lpopCount("k", 2); } catch (e: UnavailableNodeException) { hit += 1 }
        try { c.hrandfieldCount("k", 2); } catch (e: UnavailableNodeException) { hit += 1 }
        try { c.zrankWithScore("k", "m"); } catch (e: UnavailableNodeException) { hit += 1 }
        @Assert(6, hit)
    }

    @TestCase
    public func unavailableDelKeysThrowsWithNodeMessage(): Unit {
        let c: Command = UnavailableNodeCommand("10.0.0.9", 6380)
        var hits = 0
        var msg1 = ""
        try {
            c.delKeys(10, "k:*")
            @Fail("expected UnavailableNodeException for 2-arg delKeys")
        } catch (e: UnavailableNodeException) {
            hits += 1
            msg1 = e.message
        }
        @Assert("10.0.0.9:6380", msg1)
        var msg2 = ""
        try {
            c.delKeys("k:*")
            @Fail("expected UnavailableNodeException for 1-arg delKeys")
        } catch (e: UnavailableNodeException) {
            hits += 1
            msg2 = e.message
        }
        @Assert("10.0.0.9:6380", msg2)
        @Assert(2, hits)
    }

    @TestCase
    public func unavailableGetObjectFromJsonThrowsWithNodeMessage(): Unit {
        resetHasJsonCmdForTest()
        try {
            let c: Command = UnavailableNodeCommand("10.0.0.10", 6381)
            let expireAt = DateTime.ofUTC(year: 2026, month: 1, dayOfMonth: 1)
            var hits = 0
            let supplied = AtomicInt64(0)
            let supplier: () -> Int64 = { =>
                supplied.fetchAdd(1)
                7
            }
            try {
                c.getObjectFromJson<Int64>("k")
                @Fail("expected UnavailableNodeException for getObjectFromJson(key)")
            } catch (e: UnavailableNodeException) {
                hits += 1
                @Assert("10.0.0.10:6381", e.message)
            }
            try {
                c.getObjectFromJson<Int64>("k", 60)
                @Fail("expected UnavailableNodeException for getObjectFromJson(key, expire)")
            } catch (e: UnavailableNodeException) {
                hits += 1
                @Assert("10.0.0.10:6381", e.message)
            }
            try {
                c.getObjectFromJson<Int64>("k", expireAt)
                @Fail("expected UnavailableNodeException for getObjectFromJson(key, expireAt)")
            } catch (e: UnavailableNodeException) {
                hits += 1
                @Assert("10.0.0.10:6381", e.message)
            }
            try {
                c.getObjectFromJson<Int64>("k", supplier)
                @Fail("expected UnavailableNodeException for getObjectFromJson(key, supplier)")
            } catch (e: UnavailableNodeException) {
                hits += 1
                @Assert("10.0.0.10:6381", e.message)
            }
            try {
                c.getObjectFromJson<Int64>("k", 60, supplier)
                @Fail("expected UnavailableNodeException for getObjectFromJson(key, expire, supplier)")
            } catch (e: UnavailableNodeException) {
                hits += 1
                @Assert("10.0.0.10:6381", e.message)
            }
            try {
                c.getObjectFromJson<Int64>("k", expireAt, supplier)
                @Fail("expected UnavailableNodeException for getObjectFromJson(key, expireAt, supplier)")
            } catch (e: UnavailableNodeException) {
                hits += 1
                @Assert("10.0.0.10:6381", e.message)
            }
            @Assert(6, hits)
            @Assert(0, supplied.load())
        } finally {
            resetHasJsonCmdForTest()
        }
    }
}
