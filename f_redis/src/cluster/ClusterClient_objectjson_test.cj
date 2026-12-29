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

import std.collection.{ArrayList, HashMap}
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_base.UnsafeBytes
import fountain::f_redis.command.resetHasJsonCmdForTest
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.pool.TestFakeRedis

private class ObjJsonNode {
    public var port: UInt16 = 0
    public let log = AtomicReference<Box<String>>(Box<String>(""))
    public var jsonUnknown = false
    public var missing = false

    private func bulk(s: String): String {
        return "$" + s.unsafeBytes().size.toString() + "\r\n" + s + "\r\n"
    }

    private func logCmd(args: ArrayList<String>): Unit {
        let line = String.join(args.toArray(), delimiter: "|")
        let prev = log.load().value
        log.store(Box<String>(if (prev.size == 0) { line } else { prev + ";" + line }))
    }

    public func handle(c: String, a: ArrayList<String>): String {
        if (c == "HELLO") {
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (c == "PING") {
            return "+PONG\r\n"
        }
        if (c == "CLUSTER") {
            let p = this.port.toString()
            return "*1\r\n*3\r\n:0\r\n:16383\r\n" +
                   "*3\r\n$9\r\n127.0.0.1\r\n$" + p.size.toString() + "\r\n" + p + "\r\n$5\r\nid-a1\r\n"
        }
        logCmd(a)
        if (c == "JSON.GET") {
            if (jsonUnknown) { return "-ERR unknown command 'JSON.GET'\r\n" }
            if (missing) { return "$-1\r\n" }
            return bulk("{\"a\":1}")
        }
        if (c == "JSON.SET") {
            if (jsonUnknown) { return "-ERR unknown command 'JSON.SET'\r\n" }
            return "+OK\r\n"
        }
        if (c == "GET") {
            return bulk("{\"a\":2}")
        }
        if (c == "GETEX") {
            if (missing) { return "$-1\r\n" }
            return bulk("{\"a\":2}")
        }
        if (c == "EXPIRE" || c == "EXPIREAT") {
            return ":1\r\n"
        }
        return "+OK\r\n"
    }
}

@Test
public class ClusterClient_objectjson_test {
    private func build(): (ClusterClient, TestFakeRedis, ObjJsonNode) {
        resetHasJsonCmdForTest()
        let node = ObjJsonNode()
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> => node.handle(c, a) })
        node.port = fake.port
        let client = ClusterClient([EndpointConfig("127.0.0.1", fake.port)])
        return (client, fake, node)
    }

    @TestCase
    public func clusterDefaultMethodUsesJsonPluginAndRoutesKey(): Unit {
        let (client, fake, node) = build()
        try {
            let got = client.getObjectFromJson<HashMap<String, Int64>>("ck", 45)
            @Assert(true, got.isSome())
            @Assert(Some(1), got.getOrThrow().get("a"))
            @Assert("JSON.GET|ck;EXPIRE|ck|45", node.log.load().value)

            node.log.store(Box<String>(""))
            node.missing = true
            let supplied = AtomicInt64(0)
            let created = client.getObjectFromJson<HashMap<String, Int64>>("new", 30, { =>
                supplied.fetchAdd(1)
                let m = HashMap<String, Int64>()
                m.add("b", 1)
                m
            })
            @Assert(Some(1), created.get("b"))
            @Assert(1, supplied.load())
            let seen = node.log.load().value
            @Assert(true, seen.contains("JSON.GET|new;JSON.SET|new|$|"))
            @Assert(true, seen.contains(";EXPIRE|new|30"))
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func clusterDefaultMethodFallsBackToStringCommands(): Unit {
        let (client, fake, node) = build()
        try {
            node.jsonUnknown = true
            let got = client.getObjectFromJson<HashMap<String, Int64>>("ck")
            @Assert(true, got.isSome())
            @Assert(Some(2), got.getOrThrow().get("a"))
            @Assert("JSON.GET|ck;GET|ck", node.log.load().value)

            node.log.store(Box<String>(""))
            node.missing = true
            let supplied = AtomicInt64(0)
            let created = client.getObjectFromJson<HashMap<String, Int64>>("new", 20, { =>
                supplied.fetchAdd(1)
                let m = HashMap<String, Int64>()
                m.add("b", 3)
                m
            })
            @Assert(Some(3), created.get("b"))
            @Assert(1, supplied.load())
            let seen = node.log.load().value
            @Assert(true, seen.contains("GETEX|new|EX|20;SET|new|"))
            @Assert(true, seen.contains("|EX|20"))
            @Assert(true, !seen.contains("JSON."))
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }
}
