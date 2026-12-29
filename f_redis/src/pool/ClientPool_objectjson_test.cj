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
package fountain::f_redis.pool

import std.collection.{ArrayList, HashMap}
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_base.UnsafeBytes
import fountain::f_redis.command.resetHasJsonCmdForTest
import fountain::f_redis.config.EndpointConfig

@Test
public class ClientPool_objectjson_test {
    private func bulk(s: String): String {
        return "$" + s.unsafeBytes().size.toString() + "\r\n" + s + "\r\n"
    }

    private func logCmd(log: AtomicReference<Box<String>>, args: ArrayList<String>): Unit {
        let line = String.join(args.toArray(), delimiter: "|")
        let prev = log.load().value
        log.store(Box<String>(if (prev.size == 0) { line } else { prev + ";" + line }))
    }

    @TestCase
    public func clientPoolInheritsFallbackReadAndSupplierWrite(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let supplied = AtomicInt64(0)
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                let key = if (a.size > 1) { a[1] } else { "" }
                if (c == "JSON.GET") {
                    "-ERR unknown command 'JSON.GET'\r\n"
                } else if (c == "JSON.SET") {
                    "-ERR unknown command 'JSON.SET'\r\n"
                } else if (c == "GET") {
                    if (key == "hit") { bulk("{\"a\":1}") } else { "$-1\r\n" }
                } else if (c == "GETEX") {
                    "$-1\r\n"
                } else if (c == "SET") {
                    "+OK\r\n"
                } else {
                    "+OK\r\n"
                }
            }
        })
        let pool = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port),
                                      initSize: 1, minSize: 1, maxSize: 1,
                                      commandTimeout: Some(3 * Duration.second))
        try {
            let hit = pool.getObjectFromJson<HashMap<String, Int64>>("hit")
            @Assert(true, hit.isSome())
            @Assert(Some(1), hit.getOrThrow().get("a"))
            @Assert("JSON.GET|hit;GET|hit", log.load().value)

            log.store(Box<String>(""))
            let created = pool.getObjectFromJson<HashMap<String, Int64>>("miss", 30, { =>
                supplied.fetchAdd(1)
                let m = HashMap<String, Int64>()
                m.add("b", 2)
                m
            })
            @Assert(Some(2), created.get("b"))
            @Assert(1, supplied.load())
            let seen = log.load().value
            @Assert(true, seen.contains("GETEX|miss|EX|30;SET|miss|"))
            @Assert(true, seen.contains("|EX|30"))
            @Assert(true, !seen.contains("JSON."))
        } finally {
            resetHasJsonCmdForTest()
            pool.close()
            fake.close()
        }
    }

    @TestCase
    public func clientPoolInheritsJsonPluginReadWithExpire(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    bulk("{\"a\":5}")
                } else if (c == "EXPIRE") {
                    ":1\r\n"
                } else {
                    "+OK\r\n"
                }
            }
        })
        let pool = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port),
                                      initSize: 1, minSize: 1, maxSize: 1,
                                      commandTimeout: Some(3 * Duration.second))
        try {
            let got = pool.getObjectFromJson<HashMap<String, Int64>>("hit", 10)
            @Assert(true, got.isSome())
            @Assert(Some(5), got.getOrThrow().get("a"))
            @Assert("JSON.GET|hit;EXPIRE|hit|10", log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            pool.close()
            fake.close()
        }
    }
}
