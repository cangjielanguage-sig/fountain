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
package fountain::f_redis.client

import fountain::f_base.UnsafeBytes
import fountain::f_redis.command.resetHasJsonCmdForTest
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.resp.Resp
import std.collection.{ArrayList, HashMap}
import std.sync.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class SingleClient_jsonprobe_test {
    private func bulk(s: String): String {
        return "$" + s.unsafeBytes().size.toString() + "\r\n" + s + "\r\n"
    }

    private func logCmd(log: AtomicReference<Box<String>>, args: ArrayList<String>): Unit {
        let line = String.join(args.toArray(), delimiter: "|")
        let prev = log.load().value
        log.store(Box<String>(if (prev.size == 0) { line } else { prev + ";" + line }))
    }

    private func open(handler: (String, ArrayList<String>) -> String): (SingleClient, MiniFakeRedis) {
        let fake = MiniFakeRedis(handler)
        let client = SingleClient(Resp(EndpointConfig("127.0.0.1", fake.port)))
        return (client, fake)
    }

    @TestCase
    public func firstJsonSuccessCachesSupportedAndSkipsFallback(): Unit {
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let mode = AtomicInt64(0)
        resetHasJsonCmdForTest()
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    if (mode.load() == 0) {
                        bulk("{\"a\":1}")
                    } else {
                        "-ERR unknown command 'JSON.GET'\r\n"
                    }
                } else if (c == "GET") {
                    bulk("{\"a\":2}")
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            let first = client.getObjectFromJson<HashMap<String, Int64>>("obj:1")
            @Assert(true, first.isSome())
            @Assert(Some(1), first.getOrThrow().get("a"))
            @Assert("JSON.GET|obj:1", log.load().value)

            // 状态已置 1：后续即使服务端返回 unknown 也直接走 JSON 路径，不回退 GET
            mode.store(1)
            log.store(Box<String>(""))
            var message = ""
            try {
                let _ = client.getObjectFromJson<HashMap<String, Int64>>("obj:2")
            } catch (e: RedisErrorException) {
                message = e.message
            }
            @Assert(true, message.contains("unknown command"))
            @Assert("JSON.GET|obj:2", log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func firstJsonUnknownCachesUnsupportedAndSkipsJsonCommands(): Unit {
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let jsonCommands = AtomicInt64(0)
        let supplied = AtomicInt64(0)
        resetHasJsonCmdForTest()
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                let key = if (a.size > 1) { a[1] } else { "" }
                if (c == "JSON.GET" || c == "JSON.SET") {
                    jsonCommands.fetchAdd(1)
                    if (c == "JSON.GET") {
                        "-ERR unknown command 'JSON.GET'\r\n"
                    } else {
                        "-ERR unknown command 'JSON.SET'\r\n"
                    }
                } else if (c == "GET") {
                    bulk("{\"a\":8}")
                } else if (c == "GETEX") {
                    if (key == "obj:1") { bulk("{\"a\":8}") } else { "$-1\r\n" }
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            let first = client.getObjectFromJson<HashMap<String, Int64>>("obj:1")
            @Assert(true, first.isSome())
            @Assert(Some(8), first.getOrThrow().get("a"))
            @Assert("JSON.GET|obj:1;GET|obj:1", log.load().value)
            @Assert(1, jsonCommands.load())

            // 状态 2：后续带 expire 读取只发 GETEX，不再尝试 JSON.*
            log.store(Box<String>(""))
            let second = client.getObjectFromJson<HashMap<String, Int64>>("obj:1", 60)
            @Assert(true, second.isSome())
            @Assert(Some(8), second.getOrThrow().get("a"))
            @Assert("GETEX|obj:1|EX|60", log.load().value)
            @Assert(1, jsonCommands.load())

            // 状态 2：带 supplier 写入直接 SET，不发送 JSON.SET
            log.store(Box<String>(""))
            let created = client.getObjectFromJson<HashMap<String, Int64>>("obj:2", 60, { =>
                supplied.fetchAdd(1)
                let m = HashMap<String, Int64>()
                m.add("b", 3)
                m
            })
            @Assert(Some(3), created.get("b"))
            @Assert(1, supplied.load())
            let seen = log.load().value
            @Assert(true, seen.contains("GETEX|obj:2|EX|60;SET|obj:2|"))
            @Assert(true, seen.contains("|EX|60"))
            @Assert(true, !seen.contains("JSON."))
            @Assert(1, jsonCommands.load())
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func wrongTypeWhileUndeterminedPropagatesAndNextCallReprobes(): Unit {
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let mode = AtomicInt64(0)
        resetHasJsonCmdForTest()
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    if (mode.load() == 0) {
                        "-WRONGTYPE Operation against a key holding the wrong kind of value\r\n"
                    } else {
                        "-ERR unknown command 'JSON.GET'\r\n"
                    }
                } else if (c == "GET") {
                    bulk("{\"a\":8}")
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            var message = ""
            try {
                let _ = client.getObjectFromJson<HashMap<String, Int64>>("obj:1")
            } catch (e: RedisErrorException) {
                message = e.message
            }
            @Assert(true, message.contains("WRONGTYPE"))
            @Assert("JSON.GET|obj:1", log.load().value)

            // 状态仍为 0：下一次调用重新探测 JSON.GET，unknown 后回退 GET 成功
            mode.store(1)
            log.store(Box<String>(""))
            let second = client.getObjectFromJson<HashMap<String, Int64>>("obj:1")
            @Assert(true, second.isSome())
            @Assert(Some(8), second.getOrThrow().get("a"))
            @Assert("JSON.GET|obj:1;GET|obj:1", log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func supportedStateNormalErrorDoesNotChangeState(): Unit {
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let mode = AtomicInt64(0)
        resetHasJsonCmdForTest()
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    if (mode.load() == 0) {
                        bulk("{\"a\":1}")
                    } else if (mode.load() == 1) {
                        "-WRONGTYPE Operation against a key holding the wrong kind of value\r\n"
                    } else if (mode.load() == 2) {
                        "$-1\r\n"
                    } else {
                        "-ERR unknown command 'JSON.GET'\r\n"
                    }
                } else if (c == "JSON.SET") {
                    if (mode.load() == 2) {
                        "-WRONGTYPE Operation against a key holding the wrong kind of value\r\n"
                    } else {
                        "+OK\r\n"
                    }
                } else if (c == "GET") {
                    bulk("{\"a\":9}")
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            let first = client.getObjectFromJson<HashMap<String, Int64>>("obj:1")
            @Assert(true, first.isSome())
            @Assert(Some(1), first.getOrThrow().get("a"))

            // 状态 1 下读取普通错误原样抛出，不改变状态
            mode.store(1)
            log.store(Box<String>(""))
            var message = ""
            try {
                let _ = client.getObjectFromJson<HashMap<String, Int64>>("obj:2")
            } catch (e: RedisErrorException) {
                message = e.message
            }
            @Assert(true, message.contains("WRONGTYPE"))
            @Assert("JSON.GET|obj:2", log.load().value)

            // 状态仍为 1：unknown 不回退 GET，而是原样抛出
            mode.store(3)
            log.store(Box<String>(""))
            var message2 = ""
            try {
                let _ = client.getObjectFromJson<HashMap<String, Int64>>("obj:3")
            } catch (e: RedisErrorException) {
                message2 = e.message
            }
            @Assert(true, message2.contains("unknown command"))
            @Assert("JSON.GET|obj:3", log.load().value)

            // 状态 1 下写入普通错误原样抛出，不回退 SET，且状态不变
            mode.store(2)
            log.store(Box<String>(""))
            var message3 = ""
            let supplied = AtomicInt64(0)
            try {
                let _ = client.getObjectFromJson<HashMap<String, Int64>>("obj:4", { =>
                    supplied.fetchAdd(1)
                    let m = HashMap<String, Int64>()
                    m.add("b", 4)
                    m
                })
            } catch (e: RedisErrorException) {
                message3 = e.message
            }
            @Assert(true, message3.contains("WRONGTYPE"))
            @Assert(1, supplied.load())
            let writeSeen = log.load().value
            @Assert(true, writeSeen.contains("JSON.GET|obj:4;JSON.SET|obj:4|$|"))
            @Assert(true, !writeSeen.contains(";SET|"))

            mode.store(0)
            log.store(Box<String>(""))
            let after = client.getObjectFromJson<HashMap<String, Int64>>("obj:5")
            @Assert(true, after.isSome())
            @Assert(Some(1), after.getOrThrow().get("a"))
            @Assert("JSON.GET|obj:5", log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func concurrentFirstProbeAllSuccessConvergesToSupported(): Unit {
        let workers = 6
        let jsonGets = AtomicInt64(0)
        let gets = AtomicInt64(0)
        let unknown = AtomicInt64(0)
        resetHasJsonCmdForTest()
        let fake = MiniFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "JSON.GET") {
                jsonGets.fetchAdd(1)
                if (unknown.load() == 1) {
                    "-ERR unknown command 'JSON.GET'\r\n"
                } else {
                    bulk("{\"a\":1}")
                }
            } else if (c == "GET") {
                gets.fetchAdd(1)
                bulk("{\"a\":2}")
            } else {
                "+OK\r\n"
            }
        })
        let clients = ArrayList<SingleClient>()
        try {
            for (_ in 0..workers) {
                let client = SingleClient(Resp(EndpointConfig("127.0.0.1", fake.port)))
                @Assert("PONG", client.ping())
                clients.add(client)
            }
            let barrier = Barrier(workers)
            let counter = SyncCounter(workers)
            let ok = AtomicInt64(0)
            let bad = AtomicInt64(0)
            for (i in 0..workers) {
                let idx = i
                let client = clients[i]
                spawn {
                    try {
                        barrier.wait()
                        let got = client.getObjectFromJson<HashMap<String, Int64>>("obj:" + idx.toString())
                        if (got.isSome() && got.getOrThrow().get("a") == Some(1)) {
                            ok.fetchAdd(1)
                        } else {
                            bad.fetchAdd(1)
                        }
                    } catch (e: Exception) {
                        bad.fetchAdd(1)
                    } finally {
                        counter.dec()
                    }
                }
            }
            counter.waitUntilZero()
            @Assert(workers, ok.load())
            @Assert(0, bad.load())
            @Assert(workers, jsonGets.load())
            @Assert(0, gets.load())

            // 所有线程收敛为状态 1：后续即使返回 unknown 也直接走 JSON 路径且不回退 GET
            unknown.store(1)
            var message = ""
            try {
                let _ = clients[0].getObjectFromJson<HashMap<String, Int64>>("after")
            } catch (e: RedisErrorException) {
                message = e.message
            }
            @Assert(true, message.contains("unknown command"))
            @Assert(workers + 1, jsonGets.load())
            @Assert(0, gets.load())
        } finally {
            for (client in clients) {
                client.close()
            }
            fake.close()
            resetHasJsonCmdForTest()
        }
    }

    @TestCase
    public func concurrentFirstProbeAllUnknownConvergesToUnsupported(): Unit {
        let workers = 6
        let jsonCmds = AtomicInt64(0)
        let gets = AtomicInt64(0)
        resetHasJsonCmdForTest()
        let fake = MiniFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "JSON.GET") {
                jsonCmds.fetchAdd(1)
                "-ERR unknown command 'JSON.GET'\r\n"
            } else if (c == "JSON.SET") {
                jsonCmds.fetchAdd(1)
                "-ERR unknown command 'JSON.SET'\r\n"
            } else if (c == "GET") {
                gets.fetchAdd(1)
                bulk("{\"a\":2}")
            } else {
                "+OK\r\n"
            }
        })
        let clients = ArrayList<SingleClient>()
        try {
            for (_ in 0..workers) {
                let client = SingleClient(Resp(EndpointConfig("127.0.0.1", fake.port)))
                @Assert("PONG", client.ping())
                clients.add(client)
            }
            let barrier = Barrier(workers)
            let counter = SyncCounter(workers)
            let ok = AtomicInt64(0)
            let bad = AtomicInt64(0)
            for (i in 0..workers) {
                let idx = i
                let client = clients[i]
                spawn {
                    try {
                        barrier.wait()
                        let got = client.getObjectFromJson<HashMap<String, Int64>>("obj:" + idx.toString())
                        if (got.isSome() && got.getOrThrow().get("a") == Some(2)) {
                            ok.fetchAdd(1)
                        } else {
                            bad.fetchAdd(1)
                        }
                    } catch (e: Exception) {
                        bad.fetchAdd(1)
                    } finally {
                        counter.dec()
                    }
                }
            }
            counter.waitUntilZero()
            @Assert(workers, ok.load())
            @Assert(0, bad.load())
            @Assert(workers, gets.load())
            @Assert(true, jsonCmds.load() >= 1 && jsonCmds.load() <= workers)

            // 所有线程收敛为状态 2：后续调用只发 GET，不再发送任何 JSON.* 命令
            let jsonBefore = jsonCmds.load()
            let getBefore = gets.load()
            let after = clients[0].getObjectFromJson<HashMap<String, Int64>>("after")
            @Assert(true, after.isSome())
            @Assert(Some(2), after.getOrThrow().get("a"))
            @Assert(jsonBefore, jsonCmds.load())
            @Assert(getBefore + 1, gets.load())
        } finally {
            for (client in clients) {
                client.close()
            }
            fake.close()
            resetHasJsonCmdForTest()
        }
    }

    @TestCase
    public func supportedStatePersistsAcrossDecodeAndExpireFailures(): Unit {
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let getCalls = AtomicInt64(0)
        let setCalls = AtomicInt64(0)
        let supplied = AtomicInt64(0)
        resetHasJsonCmdForTest()
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                let key = if (a.size > 1) { a[1] } else { "" }
                if (c == "JSON.GET") {
                    if (key == "obj:ok") {
                        bulk("{\"a\":1}")
                    } else if (key == "obj:bad-decode") {
                        bulk("[1,2]")
                    } else if (key == "obj:expire-fail") {
                        bulk("{\"a\":1}")
                    } else if (key == "obj:set-expire-fail" || key == "obj:set-ok") {
                        "$-1\r\n"
                    } else {
                        "-ERR unknown command 'JSON.GET'\r\n"
                    }
                } else if (c == "JSON.SET") {
                    "+OK\r\n"
                } else if (c == "EXPIRE") {
                    if (key == "obj:expire-fail" || key == "obj:set-expire-fail") {
                        "-ERR expire failed\r\n"
                    } else {
                        ":1\r\n"
                    }
                } else if (c == "GET") {
                    getCalls.fetchAdd(1)
                    bulk("{\"a\":99}")
                } else if (c == "SET") {
                    setCalls.fetchAdd(1)
                    "+OK\r\n"
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            // 首次 JSON.GET 成功：0 -> 1
            let first = client.getObjectFromJson<HashMap<String, Int64>>("obj:ok")
            @Assert(true, first.isSome())
            @Assert(Some(1), first.getOrThrow().get("a"))

            // 状态 1 下解码失败：异常传播且不回退 GET
            log.store(Box<String>(""))
            var decodeMessage = ""
            try {
                let _ = client.getObjectFromJson<HashMap<String, Int64>>("obj:bad-decode")
            } catch (e: Exception) {
                decodeMessage = e.message
            }
            @Assert(true, decodeMessage.contains("cannot be converted"))
            @Assert("JSON.GET|obj:bad-decode", log.load().value)
            @Assert(0, getCalls.load())

            // 状态 1 下读取 EXPIRE 失败：异常传播且不回退 GET
            log.store(Box<String>(""))
            var expireMessage = ""
            try {
                let _ = client.getObjectFromJson<HashMap<String, Int64>>("obj:expire-fail", 60)
            } catch (e: RedisErrorException) {
                expireMessage = e.message
            }
            @Assert(true, expireMessage.contains("expire failed"))
            @Assert("JSON.GET|obj:expire-fail;EXPIRE|obj:expire-fail|60", log.load().value)
            @Assert(0, getCalls.load())

            // 状态仍为 1：JSON.GET 遇到 unknown 原样抛出，而不是按状态 0 回退 GET
            log.store(Box<String>(""))
            var unknownMessage = ""
            try {
                let _ = client.getObjectFromJson<HashMap<String, Int64>>("obj:unknown-after")
            } catch (e: RedisErrorException) {
                unknownMessage = e.message
            }
            @Assert(true, unknownMessage.contains("unknown command"))
            @Assert("JSON.GET|obj:unknown-after", log.load().value)
            @Assert(0, getCalls.load())

            // 状态 1 下 JSON.SET 成功但 EXPIRE 失败：异常传播且状态保持 1
            log.store(Box<String>(""))
            var writeExpireMessage = ""
            try {
                let _ = client.getObjectFromJson<HashMap<String, Int64>>("obj:set-expire-fail", 60, { =>
                    supplied.fetchAdd(1)
                    let m = HashMap<String, Int64>()
                    m.add("b", 2)
                    m
                })
            } catch (e: RedisErrorException) {
                writeExpireMessage = e.message
            }
            @Assert(true, writeExpireMessage.contains("expire failed"))
            let writeSeen = log.load().value
            @Assert(true, writeSeen.startsWith("JSON.GET|obj:set-expire-fail;JSON.SET|obj:set-expire-fail|$|"))
            @Assert(true, writeSeen.endsWith(";EXPIRE|obj:set-expire-fail|60"))
            @Assert(true, !writeSeen.contains(";SET|"))
            @Assert(0, setCalls.load())

            // 状态仍为 1：后续写入继续直走 JSON.SET，不发送 SET
            log.store(Box<String>(""))
            let written = client.getObjectFromJson<HashMap<String, Int64>>("obj:set-ok", 60, { =>
                supplied.fetchAdd(1)
                let m = HashMap<String, Int64>()
                m.add("c", 3)
                m
            })
            @Assert(Some(3), written.get("c"))
            @Assert(2, supplied.load())
            let okSeen = log.load().value
            @Assert(true, okSeen.startsWith("JSON.GET|obj:set-ok;JSON.SET|obj:set-ok|$|"))
            @Assert(true, okSeen.endsWith(";EXPIRE|obj:set-ok|60"))
            @Assert(0, setCalls.load())
            @Assert(0, getCalls.load())
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func wrongTypeOnJsonSetWhileUndeterminedPropagatesAndReprobes(): Unit {
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let jsonGetCalls = AtomicInt64(0)
        let jsonSetCalls = AtomicInt64(0)
        let getCalls = AtomicInt64(0)
        let setCalls = AtomicInt64(0)
        let jsonSetOk = AtomicInt64(0)
        resetHasJsonCmdForTest()
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    jsonGetCalls.fetchAdd(1)
                    "$-1\r\n"
                } else if (c == "JSON.SET") {
                    jsonSetCalls.fetchAdd(1)
                    if (jsonSetOk.load() == 0) {
                        "-WRONGTYPE Operation against a key holding the wrong kind of value\r\n"
                    } else {
                        "+OK\r\n"
                    }
                } else if (c == "GET") {
                    getCalls.fetchAdd(1)
                    bulk("{\"a\":9}")
                } else if (c == "SET") {
                    setCalls.fetchAdd(1)
                    "+OK\r\n"
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            // 读取未命中把状态置 1 后，由 supplier 复位为 0，使写入处于未判定分支
            var message = ""
            try {
                let _ = client.getObjectFromJson<HashMap<String, Int64>>("obj:1", { =>
                    resetHasJsonCmdForTest()
                    let m = HashMap<String, Int64>()
                    m.add("a", 1)
                    m
                })
            } catch (e: RedisErrorException) {
                message = e.message
            }
            @Assert(true, message.contains("WRONGTYPE"))
            @Assert(1, jsonGetCalls.load())
            @Assert(1, jsonSetCalls.load())
            @Assert(0, getCalls.load())
            @Assert(0, setCalls.load())
            let firstSeen = log.load().value
            @Assert(true, firstSeen.startsWith("JSON.GET|obj:1;JSON.SET|obj:1|$|"))
            @Assert(true, !firstSeen.contains(";SET|"))

            // 状态仍为 0：下一次调用重新探测 JSON.GET / JSON.SET，而非回退 SET
            jsonSetOk.store(1)
            log.store(Box<String>(""))
            let created = client.getObjectFromJson<HashMap<String, Int64>>("obj:2", { =>
                resetHasJsonCmdForTest()
                let m = HashMap<String, Int64>()
                m.add("b", 2)
                m
            })
            @Assert(Some(2), created.get("b"))
            @Assert(2, jsonGetCalls.load())
            @Assert(2, jsonSetCalls.load())
            @Assert(0, getCalls.load())
            @Assert(0, setCalls.load())
            let secondSeen = log.load().value
            @Assert(true, secondSeen.startsWith("JSON.GET|obj:2;JSON.SET|obj:2|$|"))
            @Assert(true, !secondSeen.contains(";SET|"))
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func resetEntryReProbesAfterCached(): Unit {
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let mode = AtomicInt64(0)
        resetHasJsonCmdForTest()
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    if (mode.load() == 0) {
                        bulk("{\"a\":1}")
                    } else {
                        "-ERR unknown command 'JSON.GET'\r\n"
                    }
                } else if (c == "GET") {
                    bulk("{\"a\":7}")
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            let first = client.getObjectFromJson<HashMap<String, Int64>>("obj:1")
            @Assert(true, first.isSome())
            @Assert(Some(1), first.getOrThrow().get("a"))

            resetHasJsonCmdForTest()
            mode.store(1)
            log.store(Box<String>(""))
            let second = client.getObjectFromJson<HashMap<String, Int64>>("obj:1")
            @Assert(true, second.isSome())
            @Assert(Some(7), second.getOrThrow().get("a"))
            @Assert("JSON.GET|obj:1;GET|obj:1", log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }
}
