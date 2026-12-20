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
package fountain::f_redis.exception

import fountain::f_base.BaseException
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Exception_test {
    @TestCase
    public func unavailableCarriesNodeMessage(): Unit {
        let e = UnavailableNodeException("10.0.0.1:6379")
        @Assert("10.0.0.1:6379", e.message)
    }

    @TestCase
    public func allExceptionsShareBase(): Unit {
        let list: Array<BaseException> = [
            RedisErrorException("-ERR unknown command"),
            ConnectionException("peer closed"),
            PoolExhaustedException("no connection in 10ms"),
            CrossSlotException("multi keys cross slot"),
            MovedRedirectException("MOVED 3999 10.0.0.2:6379"),
            AskRedirectException("ASK 3999 10.0.0.2:6379"),
            BroadcastException("node 10.0.0.3:6379 failed"),
            UnavailableNodeException("10.0.0.1:6379")
        ]
        @Assert(8, list.size)
    }

    @TestCase
    public func serverErrorKeepsOriginalText(): Unit {
        let e = RedisErrorException("-WRONGTYPE Operation against a key holding the wrong kind of value")
        @Assert("-WRONGTYPE Operation against a key holding the wrong kind of value", e.message)
    }
}
