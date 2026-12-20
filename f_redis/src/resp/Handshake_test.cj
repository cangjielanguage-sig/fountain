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
package fountain::f_redis.resp

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.RedisErrorException
import std.collection.ArrayList
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Handshake_test {
    private func cfg(): EndpointConfig {
        return EndpointConfig("10.0.0.1", 6379, user: Some("u"), password: Some("p"), db: 2)
    }

    private func helloOk(): Reply {
        return ReplyMap(ArrayList<(Reply, Reply)>())
    }

    @TestCase
    public func helloFirstWithAuthAndSetName(): Unit {
        let h = Handshake(EndpointConfig("h", 6379, user: Some("u"), password: Some("p"), db: 0, clientName: Some("cli")))
        let cmd = h.current()
        if (let Some((name, args)) <- cmd) {
            @Assert("HELLO", name)
            @Assert(true, contains(args, "3"))
            @Assert(true, contains(args, "AUTH"))
            @Assert(true, contains(args, "SETNAME"))
            @Assert(true, contains(args, "cli"))
        } else {
            @Fail("expected HELLO command")
        }
    }

    @TestCase
    public func helloWithoutCredentialsOmitsAuth(): Unit {
        let h = Handshake(EndpointConfig("h", 6379))
        if (let Some((name, args)) <- h.current()) {
            @Assert("HELLO", name)
            @Assert(false, contains(args, "AUTH"))
        } else {
            @Fail("expected HELLO command")
        }
    }

    @TestCase
    public func resp3HappyPathSelectsDbThenEndsWithPing(): Unit {
        let h = Handshake(cfg())
        h.onReply(helloOk())
        @Assert(RespProtocol.Resp3, h.protocol())
        if (let Some((name, args)) <- h.current()) {
            @Assert("SELECT", name)
            @Assert("2", args[0])
        } else {
            @Fail("expected SELECT")
        }
        h.onReply(ReplySimple("OK"))
        if (let Some((name, _)) <- h.current()) {
            @Assert("PING", name)
        } else {
            @Fail("expected PING")
        }
        h.onReply(ReplySimple("PONG"))
        @Assert(true, h.isDone())
    }

    @TestCase
    public func resp3DefaultDbSkipsSelect(): Unit {
        let h = Handshake(EndpointConfig("h", 6379))
        h.onReply(helloOk())
        if (let Some((name, _)) <- h.current()) {
            @Assert("PING", name)
        } else {
            @Fail("expected PING")
        }
    }

    @TestCase
    public func unknownHelloFallsBackToResp2(): Unit {
        let h = Handshake(cfg())
        h.onReply(ReplyError("ERR unknown command 'HELLO'"))
        @Assert(RespProtocol.Resp2, h.protocol())
        if (let Some((name, args)) <- h.current()) {
            @Assert("AUTH", name)
            @Assert(2, args.size)
        } else {
            @Fail("expected AUTH")
        }
        h.onReply(ReplySimple("OK"))
        if (let Some((name, args)) <- h.current()) {
            @Assert("SELECT", name)
            @Assert("2", args[0])
        } else {
            @Fail("expected SELECT")
        }
        h.onReply(ReplySimple("OK"))
        if (let Some((name, _)) <- h.current()) {
            @Assert("PING", name)
        } else {
            @Fail("expected PING")
        }
        h.onReply(ReplySimple("PONG"))
        @Assert(true, h.isDone())
    }

    @TestCase
    public func noprotoAlsoFallsBack(): Unit {
        let h = Handshake(EndpointConfig("h", 6379, password: Some("p")))
        h.onReply(ReplyError("NOPROTO unsupported protocol version"))
        @Assert(RespProtocol.Resp2, h.protocol())
    }

    @TestCase
    public func userOnlyFallsBackAndAuthenticates(): Unit {
        let h = Handshake(EndpointConfig("h", 6379, user: Some("u"), db: 0))
        // RESP3 HELLO 内联 AUTH 必须带 user + 空密码占位，避免非法参数个数
        if (let Some((name, args)) <- h.current()) {
            @Assert("HELLO", name)
            @Assert(true, contains(args, "AUTH"))
            @Assert(true, contains(args, "u"))
            @Assert(4, args.size)
        } else {
            @Fail("expected HELLO command")
        }
        h.onReply(ReplyError("ERR unknown command 'HELLO'"))
        @Assert(RespProtocol.Resp2, h.protocol())
        if (let Some((name, args)) <- h.current()) {
            @Assert("AUTH", name)
            @Assert(2, args.size)
            @Assert("u", args[0])
            @Assert("", args[1])
        } else {
            @Fail("expected AUTH")
        }
        h.onReply(ReplySimple("OK"))
        if (let Some((name, _)) <- h.current()) {
            @Assert("PING", name)
        } else {
            @Fail("expected PING")
        }
        h.onReply(ReplySimple("PONG"))
        @Assert(true, h.isDone())
    }

    @TestCase
    public func wrongPasswordIsFatal(): Unit {
        let h = Handshake(cfg())
        try {
            h.onReply(ReplyError("WRONGPASS invalid username-password pair"))
            @Fail("expected RedisErrorException")
        } catch (e: RedisErrorException) {
            @Assert(true, e.message.size > 0)
        }
    }

    @TestCase
    public func noauthIsFatal(): Unit {
        let h = Handshake(cfg())
        try {
            h.onReply(ReplyError("NOAUTH Authentication required."))
            @Fail("expected RedisErrorException")
        } catch (e: RedisErrorException) {
            @Assert(true, e.message.size > 0)
        }
    }

    @TestCase
    public func nonPongFailsHandshake(): Unit {
        let h = Handshake(cfg())
        h.onReply(helloOk())
        h.onReply(ReplySimple("OK"))   // RESP3 下 db!=0 先发 SELECT
        try {
            h.onReply(ReplySimple("NOPE"))
            @Fail("expected RedisErrorException")
        } catch (e: RedisErrorException) {
            @Assert(true, e.message.size > 0)
        }
    }

    @TestCase
    public func selectSkippedWhenDbIsZero(): Unit {
        let h = Handshake(EndpointConfig("h", 6379, password: Some("p"), db: 0))
        h.onReply(ReplyError("ERR unknown command 'HELLO'"))
        h.onReply(ReplySimple("OK"))
        if (let Some((name, _)) <- h.current()) {
            @Assert("PING", name)
        } else {
            @Fail("expected PING（db=0 应跳过 SELECT）")
        }
    }

    private func contains(args: Array<String>, target: String): Bool {
        for (a in args) {
            if (a == target) {
                return true
            }
        }
        return false
    }
}
