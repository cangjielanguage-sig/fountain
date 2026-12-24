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

import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.{BroadcastException, RedisErrorException}
import fountain::f_redis.pool.TestFakeRedis
import std.collection.ArrayList
import std.sync.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class ClusterClient_delKeys_test {
    private func bulk(s: String): String {
        return "$" + s.size.toString() + "\r\n" + s + "\r\n"
    }

    private func scanReply(cursor: String, keys: Array<String>): String {
        let parts = ArrayList<String>()
        parts.add("*2\r\n")
        parts.add(bulk(cursor))
        parts.add("*" + keys.size.toString() + "\r\n")
        for (k in keys) {
            parts.add(bulk(k))
        }
        return String.join(parts.toArray(), delimiter: "")
    }

    private func slotsReply(portA: String, portB: String): String {
        let parts = ArrayList<String>()
        parts.add("*2\r\n")
        parts.add("*3\r\n:0\r\n:8191\r\n*3\r\n$9\r\n127.0.0.1\r\n$" + portA.size.toString() + "\r\n" + portA + "\r\n$5\r\nid-a1\r\n")
        parts.add("*3\r\n:8192\r\n:16383\r\n*3\r\n$9\r\n127.0.0.1\r\n$" + portB.size.toString() + "\r\n" + portB + "\r\n$5\r\nid-b1\r\n")
        return String.join(parts.toArray(), delimiter: "")
    }

    private func nodeHandler(key: String, scans: AtomicInt64, dels: AtomicInt64,
                             portA: AtomicReference<Box<UInt16>>, portB: AtomicReference<Box<UInt16>>,
                             failScan: Bool): (String, ArrayList<String>) -> String {
        return { c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "CLUSTER") {
                slotsReply(portA.load().value.toString(), portB.load().value.toString())
            } else if (c == "SCAN") {
                scans.fetchAdd(1)
                if (failScan) {
                    "-ERR scan failed\r\n"
                } else {
                    scanReply("0", [key])
                }
            } else if (c == "DEL") {
                dels.fetchAdd(1)
                ":" + (a.size - 1).toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        }
    }

    private func keyInSlotRange(prefix: String, low: Int64, highInclusive: Int64): String {
        for (i in 0..100000) {
            let k = prefix + ":" + i.toString()
            let slot = slotOf(k)
            if (slot >= low && slot <= highInclusive) {
                return k
            }
        }
        return prefix + ":0"
    }

    @TestCase
    public func delKeysCoversAllSlotMasterNodes(): Unit {
        let keyA = keyInSlotRange("ka", 0, 8191)
        let keyB = keyInSlotRange("kb", 8192, 16383)
        let scansA = AtomicInt64(0)
        let delsA = AtomicInt64(0)
        let scansB = AtomicInt64(0)
        let delsB = AtomicInt64(0)
        let portA = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let portB = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let fakeA = TestFakeRedis(nodeHandler(keyA, scansA, delsA, portA, portB, false))
        let fakeB = TestFakeRedis(nodeHandler(keyB, scansB, delsB, portA, portB, false))
        portA.store(Box<UInt16>(fakeA.port))
        portB.store(Box<UInt16>(fakeB.port))
        let seeds: Array<EndpointConfig> = [EndpointConfig("127.0.0.1", fakeA.port)]
        let client = ClusterClient(seeds,
                                   commandTimeout: Some(1 * Duration.second),
                                   initSize: 1, minSize: 1, maxSize: 1)
        try {
            // 构造后尚未路由过任何键（pools 为空），仍必须覆盖槽表中的两个主节点
            @Assert(2, client.delKeys(10, "k*"))
            @Assert(1, scansA.load())
            @Assert(1, delsA.load())
            @Assert(1, scansB.load())
            @Assert(1, delsB.load())
        } finally {
            client.close()
            fakeA.close()
            fakeB.close()
        }
    }

    @TestCase
    public func delKeysAggregatesFailureAndStillProcessesOtherNode(): Unit {
        let keyB = keyInSlotRange("kb", 8192, 16383)
        let scansA = AtomicInt64(0)
        let delsA = AtomicInt64(0)
        let scansB = AtomicInt64(0)
        let delsB = AtomicInt64(0)
        let portA = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let portB = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let fakeA = TestFakeRedis(nodeHandler("ka:0", scansA, delsA, portA, portB, true))
        let fakeB = TestFakeRedis(nodeHandler(keyB, scansB, delsB, portA, portB, false))
        portA.store(Box<UInt16>(fakeA.port))
        portB.store(Box<UInt16>(fakeB.port))
        let seeds: Array<EndpointConfig> = [EndpointConfig("127.0.0.1", fakeA.port)]
        let client = ClusterClient(seeds,
                                   commandTimeout: Some(1 * Duration.second),
                                   initSize: 1, minSize: 1, maxSize: 1)
        try {
            var thrown = false
            var message = ""
            try {
                client.delKeys(10, "k*")
            } catch (e: BroadcastException) {
                thrown = true
                message = e.message
            }
            @Assert(true, thrown)
            @Assert(true, message.contains("127.0.0.1:" + fakeA.port.toString()))
            @Assert(true, message.contains("scan failed"))
            @Assert(1, delsB.load())
        } finally {
            client.close()
            fakeA.close()
            fakeB.close()
        }
    }

    private func multiKeyDelHandler(keys: Array<String>, scans: AtomicInt64, dels: AtomicInt64,
                                    portA: AtomicReference<Box<UInt16>>,
                                    portB: AtomicReference<Box<UInt16>>): (String, ArrayList<String>) -> String {
        return { c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "CLUSTER") {
                slotsReply(portA.load().value.toString(), portB.load().value.toString())
            } else if (c == "SCAN") {
                scans.fetchAdd(1)
                scanReply("0", keys)
            } else if (c == "DEL") {
                var bad = false
                if (a.size > 1) {
                    let firstSlot = slotOf(a[1])
                    for (i in 2..a.size) {
                        if (slotOf(a[i]) != firstSlot) {
                            bad = true
                        }
                    }
                }
                if (bad) {
                    "-CROSSSLOT Keys in request don't hash to the same slot\r\n"
                } else {
                    dels.fetchAdd(1)
                    ":" + (a.size - 1).toString() + "\r\n"
                }
            } else {
                "+OK\r\n"
            }
        }
    }

    @TestCase
    public func delKeysGroupsPageBySlotAndAvoidsCrossSlotDel(): Unit {
        let keys: Array<String> = ["k:a", "k:b", "k:c", "k:d", "k:e"]
        var distinct = false
        for (i in 1..keys.size) {
            if (slotOf(keys[i]) != slotOf(keys[0])) {
                distinct = true
            }
        }
        @Assert(true, distinct)
        let scansA = AtomicInt64(0)
        let delsA = AtomicInt64(0)
        let scansB = AtomicInt64(0)
        let delsB = AtomicInt64(0)
        let portA = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let portB = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let fakeA = TestFakeRedis(multiKeyDelHandler(keys, scansA, delsA, portA, portB))
        let fakeB = TestFakeRedis(multiKeyDelHandler(keys, scansB, delsB, portA, portB))
        portA.store(Box<UInt16>(fakeA.port))
        portB.store(Box<UInt16>(fakeB.port))
        let seeds: Array<EndpointConfig> = [EndpointConfig("127.0.0.1", fakeA.port)]
        let client = ClusterClient(seeds, commandTimeout: Some(1 * Duration.second),
                                   initSize: 1, minSize: 1, maxSize: 1)
        try {
            @Assert(10, client.delKeys(10, "k*"))
            @Assert(true, delsA.load() + delsB.load() >= 2)
        } finally {
            client.close()
            fakeA.close()
            fakeB.close()
        }
    }

    @TestCase
    public func clusterScanStillUnsupported(): Unit {
        let scansA = AtomicInt64(0)
        let delsA = AtomicInt64(0)
        let scansB = AtomicInt64(0)
        let delsB = AtomicInt64(0)
        let portA = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let portB = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let fakeA = TestFakeRedis(nodeHandler("a1", scansA, delsA, portA, portB, false))
        let fakeB = TestFakeRedis(nodeHandler("b1", scansB, delsB, portA, portB, false))
        portA.store(Box<UInt16>(fakeA.port))
        portB.store(Box<UInt16>(fakeB.port))
        let seeds: Array<EndpointConfig> = [EndpointConfig("127.0.0.1", fakeA.port)]
        let client = ClusterClient(seeds,
                                   commandTimeout: Some(1 * Duration.second),
                                   initSize: 1, minSize: 1, maxSize: 1)
        try {
            var message = ""
            try {
                client.scan(0)
            } catch (e: RedisErrorException) {
                message = e.message
            }
            @Assert(true, message.contains("SCAN is not supported on a cluster client"))
        } finally {
            client.close()
            fakeA.close()
            fakeB.close()
        }
    }
}
