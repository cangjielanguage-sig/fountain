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
import fountain::f_data.*
import fountain::f_data.macros.DataAssist
import fountain::f_redis.command.resetHasJsonCmdForTest
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.resp.Resp
import std.collection.ArrayList
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@DataAssist[equal hash tostring props fields]
public class ObjJsonSample {
    private var id: Int64 = 0
    private var name: String = ""

    public init() {}

    public init(id: Int64, name: String) {
        this.id = id
        this.name = name
    }
}

@Test
public class SingleClient_objectjson_test {
    private let expireAt = DateTime.ofUTC(year: 2026, month: 1, dayOfMonth: 1)
    private let expireAtUnix: Int64 = 1767225600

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
    public func jsonPluginReadsAndDecodesObject(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    bulk("{\"id\":7,\"name\":\"alpha\"}")
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            let got = client.getObjectFromJson<ObjJsonSample>("obj:1")
            @Assert(true, got.isSome())
            let obj = got.getOrThrow()
            @Assert(7, obj.id)
            @Assert("alpha", obj.name)
            @Assert("JSON.GET|obj:1", log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func jsonPluginReadWithExpireRefreshesTtl(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    bulk("{\"id\":1,\"name\":\"a\"}")
                } else if (c == "EXPIRE") {
                    ":1\r\n"
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            @Assert(true, client.getObjectFromJson<ObjJsonSample>("obj:1", 60).isSome())
            @Assert("JSON.GET|obj:1;EXPIRE|obj:1|60", log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func jsonPluginReadWithExpireAtRefreshesTtl(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    bulk("{\"id\":1,\"name\":\"a\"}")
                } else if (c == "EXPIREAT") {
                    ":1\r\n"
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            @Assert(true, client.getObjectFromJson<ObjJsonSample>("obj:1", expireAt).isSome())
            @Assert("JSON.GET|obj:1;EXPIREAT|obj:1|" + expireAtUnix.toString(), log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func jsonPluginSupplierMissingWritesWithJsonSet(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let supplied = AtomicInt64(0)
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    "$-1\r\n"
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            let got = client.getObjectFromJson<ObjJsonSample>("obj:2", { =>
                supplied.fetchAdd(1)
                ObjJsonSample(3, "gamma")
            })
            @Assert(3, got.id)
            @Assert("gamma", got.name)
            @Assert(1, supplied.load())
            let seen = log.load().value
            @Assert(true, seen.contains("JSON.GET|obj:2;JSON.SET|obj:2|$|"))
            @Assert(true, seen.contains("3"))
            @Assert(true, seen.contains("gamma"))
            @Assert(true, !seen.contains("EXPIRE"))
            @Assert(true, !seen.contains(";SET|"))
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func jsonPluginSupplierWithExpireSetsExpireAfterSet(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    "$-1\r\n"
                } else if (c == "EXPIRE") {
                    ":1\r\n"
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            let got = client.getObjectFromJson<ObjJsonSample>("obj:3", 60, { => ObjJsonSample(4, "delta") })
            @Assert(4, got.id)
            let seen = log.load().value
            @Assert(true, seen.contains("JSON.GET|obj:3;JSON.SET|obj:3|$|"))
            @Assert(true, seen.contains(";EXPIRE|obj:3|60"))
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func jsonPluginSupplierWithExpireAtSetsExpireAtAfterSet(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    "$-1\r\n"
                } else if (c == "EXPIREAT") {
                    ":1\r\n"
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            let got = client.getObjectFromJson<ObjJsonSample>("obj:4", expireAt, { => ObjJsonSample(5, "epsilon") })
            @Assert(5, got.id)
            let seen = log.load().value
            @Assert(true, seen.contains("JSON.GET|obj:4;JSON.SET|obj:4|$|"))
            @Assert(true, seen.contains(";EXPIREAT|obj:4|" + expireAtUnix.toString()))
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func jsonUnknownCommandFallsBackToGet(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    "-ERR unknown command 'JSON.GET'\r\n"
                } else if (c == "GET") {
                    bulk("{\"id\":8,\"name\":\"zeta\"}")
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            let got = client.getObjectFromJson<ObjJsonSample>("obj:1")
            @Assert(true, got.isSome())
            @Assert(8, got.getOrThrow().id)
            @Assert("JSON.GET|obj:1;GET|obj:1", log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func jsonUnknownCommandWithExpireFallsBackToGetexEx(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    "-ERR unknown command 'JSON.GET'\r\n"
                } else if (c == "GETEX") {
                    bulk("{\"id\":9,\"name\":\"eta\"}")
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            @Assert(9, client.getObjectFromJson<ObjJsonSample>("obj:1", 60).getOrThrow().id)
            @Assert("JSON.GET|obj:1;GETEX|obj:1|EX|60", log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func jsonUnknownCommandWithExpireAtFallsBackToGetexExat(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    "-ERR unknown command 'JSON.GET'\r\n"
                } else if (c == "GETEX") {
                    bulk("{\"id\":10,\"name\":\"theta\"}")
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            @Assert(10, client.getObjectFromJson<ObjJsonSample>("obj:1", expireAt).getOrThrow().id)
            @Assert("JSON.GET|obj:1;GETEX|obj:1|EXAT|" + expireAtUnix.toString(), log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func jsonNonUnknownErrorPropagatesWithoutFallback(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    "-WRONGTYPE Operation against a key holding the wrong kind of value\r\n"
                } else if (c == "GET") {
                    bulk("{\"id\":1,\"name\":\"a\"}")
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            var thrown = false
            try {
                client.getObjectFromJson<ObjJsonSample>("obj:1")
            } catch (e: RedisErrorException) {
                thrown = true
                @Assert(true, e.message.contains("WRONGTYPE"))
            }
            @Assert(true, thrown)
            @Assert("JSON.GET|obj:1", log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func jsonUnknownCommandSupplierFallsBackToSetWithExpire(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let supplied = AtomicInt64(0)
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    "-ERR unknown command 'JSON.GET'\r\n"
                } else if (c == "JSON.SET") {
                    "-ERR unknown command 'JSON.SET'\r\n"
                } else if (c == "GETEX") {
                    "$-1\r\n"
                } else if (c == "SET") {
                    "+OK\r\n"
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            let got = client.getObjectFromJson<ObjJsonSample>("obj:5", 60, { =>
                supplied.fetchAdd(1)
                ObjJsonSample(11, "iota")
            })
            @Assert(11, got.id)
            @Assert(1, supplied.load())
            let seen = log.load().value
            @Assert(true, seen.contains("JSON.GET|obj:5;GETEX|obj:5|EX|60;SET|obj:5|"))
            @Assert(true, seen.contains("|EX|60"))
            @Assert(true, !seen.contains(";EXPIRE"))
            @Assert(true, !seen.contains("JSON.SET"))
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func jsonUnknownCommandSupplierFallsBackToSetWithExpireAt(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    "-ERR unknown command 'JSON.GET'\r\n"
                } else if (c == "JSON.SET") {
                    "-ERR unknown command 'JSON.SET'\r\n"
                } else if (c == "GETEX") {
                    "$-1\r\n"
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            let got = client.getObjectFromJson<ObjJsonSample>("obj:6", expireAt, { => ObjJsonSample(12, "kappa") })
            @Assert(12, got.id)
            let seen = log.load().value
            @Assert(true, seen.contains("JSON.GET|obj:6;GETEX|obj:6|EXAT|" + expireAtUnix.toString() + ";SET|obj:6|"))
            @Assert(true, seen.contains("|EXAT|" + expireAtUnix.toString()))
            @Assert(true, !seen.contains("JSON.SET"))
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func supplierHitDoesNotCallSupplierOrWrite(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let supplied = AtomicInt64(0)
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    bulk("{\"id\":13,\"name\":\"hit\"}")
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            let got = client.getObjectFromJson<ObjJsonSample>("obj:7", { =>
                supplied.fetchAdd(1)
                ObjJsonSample(99, "should-not-run")
            })
            @Assert(13, got.id)
            @Assert("hit", got.name)
            @Assert(0, supplied.load())
            @Assert("JSON.GET|obj:7", log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func supplierExceptionPropagatesWithoutWrite(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    "$-1\r\n"
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            var message = ""
            try {
                let _ = client.getObjectFromJson<ObjJsonSample>("obj:8", { =>
                    throw RedisErrorException("supplier boom")
                })
            } catch (e: RedisErrorException) {
                message = e.message
            }
            @Assert("supplier boom", message)
            @Assert("JSON.GET|obj:8", log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func missingWithoutSupplierReturnsNoneAndWritesNothing(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    "$-1\r\n"
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            @Assert(true, client.getObjectFromJson<ObjJsonSample>("missing").isNone())
            @Assert(true, client.getObjectFromJson<ObjJsonSample>("missing2", 60).isNone())
            let seen = log.load().value
            @Assert("JSON.GET|missing;JSON.GET|missing2", seen)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func noExpireOverloadDoesNotSendExpire(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    bulk("{\"id\":1,\"name\":\"a\"}")
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            @Assert(true, client.getObjectFromJson<ObjJsonSample>("obj:1").isSome())
            @Assert("JSON.GET|obj:1", log.load().value)
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func invalidJsonThrowsAndIsNotTreatedAsMissing(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let supplied = AtomicInt64(0)
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    bulk("not-json")
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            var thrown = false
            try {
                let _ = client.getObjectFromJson<ObjJsonSample>("bad:1")
            } catch (e: Exception) {
                thrown = true
            }
            @Assert(true, thrown)
            var thrown2 = false
            try {
                let _ = client.getObjectFromJson<ObjJsonSample>("bad:1", { =>
                    supplied.fetchAdd(1)
                    ObjJsonSample(1, "x")
                })
            } catch (e: Exception) {
                thrown2 = true
            }
            @Assert(true, thrown2)
            @Assert(0, supplied.load())
            @Assert(true, !log.load().value.contains("SET"))
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func fallbackInvalidJsonThrowsAndDoesNotCallSupplier(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let supplied = AtomicInt64(0)
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    "-ERR unknown command 'JSON.GET'\r\n"
                } else if (c == "GET") {
                    bulk("not-json")
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            var thrown = false
            try {
                let _ = client.getObjectFromJson<ObjJsonSample>("bad:3", { =>
                    supplied.fetchAdd(1)
                    ObjJsonSample(1, "x")
                })
            } catch (e: Exception) {
                thrown = true
            }
            @Assert(true, thrown)
            @Assert(0, supplied.load())
            @Assert(true, !log.load().value.contains("SET"))
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func schemaMismatchThrowsAndDoesNotCallSupplier(): Unit {
        resetHasJsonCmdForTest()
        let log = AtomicReference<Box<String>>(Box<String>(""))
        let supplied = AtomicInt64(0)
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                logCmd(log, a)
                if (c == "JSON.GET") {
                    bulk("{\"id\":\"oops\",\"name\":123}")
                } else {
                    "+OK\r\n"
                }
            }
        })
        try {
            var thrown = false
            try {
                let _ = client.getObjectFromJson<ObjJsonSample>("bad:2", { =>
                    supplied.fetchAdd(1)
                    ObjJsonSample(1, "x")
                })
            } catch (e: Exception) {
                thrown = true
            }
            @Assert(true, thrown)
            @Assert(0, supplied.load())
            @Assert(true, !log.load().value.contains("SET"))
        } finally {
            resetHasJsonCmdForTest()
            client.close()
            fake.close()
        }
    }
}
