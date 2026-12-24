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
package fountain::f_redis.integration

import std.collection.ArrayList
import std.env.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_redis.cluster.ClusterClient
import fountain::f_redis.convert.{asInt, asString}
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.facade.Redis
import fountain::f_redis.exception.{RedisErrorException, UnavailableNodeException}
import fountain::f_redis.pool.{ClientPool, MasterSlavePool, MultiPool}
import fountain::f_redis.resp.{MultiSubscription, Subscription}
import fountain::f_redis.sentinel.SentinelClient

/**
 * 真实 redis-server 集成冒烟（T10.3）：**仅在 `F_REDIS_SMOKE=1` 时执行**，否则直接返回。
 *
 * 需要的外部环境（由 scripts/smoke_real_redis.sh 启动）：
 * - 6390 / 6395：两个独立单机
 * - 6391 主 + 6392 从（REPLICAOF 6391）
 * - 26390：Sentinel 监控 mymaster=6391
 * - 7000/7001/7002：三主无从集群
 */
@Test
public class RealRedisSmoke_test {
    private func enabled(): Bool {
        return match (getVariable("F_REDIS_SMOKE")) {
            case Some(v) => v == "1"
            case None => false
        }
    }

    private func cfg(port: UInt16): EndpointConfig {
        return EndpointConfig("127.0.0.1", port)
    }

    private func waitReplicated(seconds: Int64): Unit {
        sleep(seconds * Duration.millisecond)
    }

    @TestCase
    public func singleNodeReal(): Unit {
        if (!enabled()) {
            return
        }
        let p = ClientPool.regular(cfg(6390), initSize: 1, minSize: 1, maxSize: 4,
                                   commandTimeout: Some(2 * Duration.second))
        try {
            @Assert("PONG", p.ping())
            @Assert(true, p.set("smoke:k", "v1"))
            @Assert(Some("v1"), p.get("smoke:k"))
            @Assert(true, p.set("smoke:k", "v2"))
            @Assert(Some("v2"), p.get("smoke:k"))
        } finally {
            p.close()
        }
    }

    @TestCase
    public func masterSlaveReplicationAndSwitch(): Unit {
        if (!enabled()) {
            return
        }
        let ms = MasterSlavePool(cfg(6391), [cfg(6392)], initSize: 1, minSize: 1, maxSize: 4,
                                 commandTimeout: Some(2 * Duration.second))
        try {
            @Assert(true, ms.set("smoke:rep", "from-master"))
            waitReplicated(400)
            // 从节点应已同步同值（独立连接直接验证复制生效）
            let replica = ClientPool.regular(cfg(6392), initSize: 1, minSize: 1, maxSize: 2,
                                             commandTimeout: Some(2 * Duration.second))
            try {
                @Assert(Some("from-master"), replica.get("smoke:rep"))
            } finally {
                replica.close()
            }
            // active 切到从节点后读走从节点
            ms.switchActive("127.0.0.1", 6392)
            @Assert(Some("from-master"), ms.get("smoke:rep"))
            // 切回主节点可写
            ms.switchActive("127.0.0.1", 6391)
            @Assert(true, ms.set("smoke:rep2", "x"))
            // 标记主不可用：写抛 UnavailableNodeException（指明主节点），读降级到从成功；恢复后可写
            ms.markUnavailable("127.0.0.1:6391")
            var wfail = false
            try {
                ms.set("smoke:rep3", "y")
            } catch (e: UnavailableNodeException) {
                wfail = true
            }
            @Assert(true, wfail)
            @Assert(Some("from-master"), ms.get("smoke:rep"))
            ms.markUnavailable("127.0.0.1:6391", unavailable: false)
            @Assert(true, ms.set("smoke:rep3", "y"))
        } finally {
            ms.close()
        }
    }

    @TestCase
    public func multiStandaloneHashRouting(): Unit {
        if (!enabled()) {
            return
        }
        let multiCfgs = ArrayList<EndpointConfig>()
        multiCfgs.add(cfg(6390))
        multiCfgs.add(cfg(6395))
        let mb = MultiPool(multiCfgs, initSize: 1, minSize: 1, maxSize: 4,
                           commandTimeout: Some(2 * Duration.second))
        try {
            @Assert(true, mb.set("smoke:m1", "one"))
            @Assert(true, mb.set("smoke:m2", "two"))
            @Assert(Some("one"), mb.get("smoke:m1"))
            @Assert(Some("two"), mb.get("smoke:m2"))
            var thrown = false
            try {
                mb.ping()
            } catch (e: Exception) {
                thrown = true
            }
            @Assert(true, thrown)
            // 公开广播 API：无键命令向每个节点发送并汇总结果
            let br = mb.broadcast("DBSIZE", [])
            @Assert(true, br.isComplete())
            @Assert(2, br.succeeded.size)
        } finally {
            mb.close()
        }
    }

    @TestCase
    public func sentinelDiscoversRealTopology(): Unit {
        if (!enabled()) {
            return
        }
        let sc = SentinelClient(cfg(26390), "mymaster", timeout: Some(2 * Duration.second), kickUnavailable: true)
        try {
            let addr = sc.masterAddr()
            @Assert(6391, addr[1])
            let reps = sc.replicas()
            @Assert(true, reps.size >= 1)
            @Assert(true, sc.set("smoke:sent", "sv"))
            @Assert(Some("sv"), sc.get("smoke:sent"))
        } finally {
            sc.close()
        }
    }

    @TestCase
    public func clusterRoutesAcrossRealSlots(): Unit {
        if (!enabled()) {
            return
        }
        let cc = ClusterClient([cfg(7000), cfg(7001), cfg(7002)], commandTimeout: Some(2 * Duration.second))
        try {
            // 写 20 个键，落点必然横跨多个槽/节点；再逐个读回
            for (i in 0..20) {
                let k = "smoke:ck" + i.toString()
                @Assert(true, cc.set(k, "v" + i.toString()))
            }
            for (i in 0..20) {
                let k = "smoke:ck" + i.toString()
                @Assert(Some("v" + i.toString()), cc.get(k))
            }
        } finally {
            cc.close()
        }
    }

    @TestCase
    public func subscriptionReceivesRealPublish(): Unit {
        if (!enabled()) {
            return
        }
        let sub = Redis.subscription(cfg(6390))
        try {
            sub.subscribe(["smoke:chan"])
            let pub = ClientPool.regular(cfg(6390), initSize: 1, minSize: 1, maxSize: 2,
                                         commandTimeout: Some(2 * Duration.second))
            try {
                // 等到订阅确认（README：确认帧作为 subscribe 消息进队列）
                let confirm = sub.next(timeout: Some(2 * Duration.second))
                @Assert(true, confirm.isSome())
                @Assert("subscribe", confirm.getOrThrow().kind)
                sleep(100 * Duration.millisecond)
                pub.publish("smoke:chan", "hello-real")
                let m = sub.next(timeout: Some(2 * Duration.second))
                @Assert(true, m.isSome())
                @Assert("message", m.getOrThrow().kind)
                @Assert("hello-real", m.getOrThrow().payloadText().getOrThrow())
            } finally {
                pub.close()
            }
        } finally {
            sub.close()
        }
    }

    @TestCase
    public func multiSubscriptionAggregatesTwoRealNodes(): Unit {
        if (!enabled()) {
            return
        }
        let ms = Redis.multiSubscription([cfg(6390), cfg(6395)])
        try {
            ms.subscribe(["smoke:mchan"])
            let p1 = ClientPool.regular(cfg(6390), initSize: 1, minSize: 1, maxSize: 2,
                                        commandTimeout: Some(2 * Duration.second))
            try {
                let p2 = ClientPool.regular(cfg(6395), initSize: 1, minSize: 1, maxSize: 2,
                                            commandTimeout: Some(2 * Duration.second))
                try {
                    // 先收两条 subscribe 确认
                    for (_ in 0..2) {
                        let c = ms.next(timeout: Some(2 * Duration.second))
                        @Assert(true, c.isSome())
                        @Assert("subscribe", c.getOrThrow().kind)
                    }
                    sleep(100 * Duration.millisecond)
                    p1.publish("smoke:mchan", "A")
                    p2.publish("smoke:mchan", "B")
                    var got = ""
                    for (_ in 0..2) {
                        let m = ms.next(timeout: Some(2 * Duration.second))
                        @Assert(true, m.isSome())
                        got += m.getOrThrow().payloadText().getOrThrow()
                    }
                    @Assert(true, got == "AB" || got == "BA")
                } finally {
                    p2.close()
                }
            } finally {
                p1.close()
            }
        } finally {
            ms.close()
        }
    }

    @TestCase
    public func geoVariantsOnRealRedis(): Unit {
        if (!enabled()) {
            return
        }
        let p = ClientPool.regular(cfg(6390), initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second))
        try {
            p.geoadd("smoke:geo:city", [(13.361389, 38.115556, "Palermo")])
            p.geoadd("smoke:geo:city", [(15.087269, 37.502669, "Catania")])
            // 三个 GEO 变体都返回成员列表（ArrayList<String>）
            let r1 = p.georadiusbymember("smoke:geo:city", "Palermo", 200.0, km: true)
            @Assert(true, r1.size >= 1)
            let r2 = p.georadiusRo("smoke:geo:city", 15.0, 37.0, 200.0, km: true)
            @Assert(true, r2.size >= 1)
            let r3 = p.georadiusbymemberRo("smoke:geo:city", "Palermo", 200.0, km: true)
            @Assert(true, r3.size >= 1)
        } finally {
            p.close()
        }
    }

    @TestCase
    public func geoposMemoryStatsAclLogOnRealRedis(): Unit {
        if (!enabled()) {
            return
        }
        let p = ClientPool.regular(cfg(6390), initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second))
        try {
            // MEMORY STATS：扁平标量 map
            let mem = p.memoryStats()
            @Assert(true, mem.size >= 10)
            // GEOPOS：存在成员给 (lon, lat)，不存在给 None
            p.geoadd("smoke:geo:city", [(13.361389, 38.115556, "Palermo")])
            let gp = p.geopos("smoke:geo:city", members: ["Palermo", "NoSuchMember"])
            @Assert(2, gp.size)
            @Assert(true, gp[0].isSome())
            let lon = gp[0].getOrThrow()[0]
            let lat = gp[0].getOrThrow()[1]
            @Assert(true, lon > 13.0 && lon < 13.5)
            @Assert(true, lat > 38.0 && lat < 38.2)
            @Assert(true, gp[1].isNone())
            // ACL LOG：触发一次失败认证后应有条目（字段全是标量）
            var failed = false
            let (node, raw) = p.borrow()
            try {
                try {
                    raw.auth("badpass", username: "nosuchuser")
                } catch (e: Exception) {
                    failed = true
                }
                p.release(node, raw)
            } catch (e: Exception) {
                p.releaseAfterFailure(node, raw)
                throw e
            }
            @Assert(true, failed)
            let logs = p.aclLog()
            @Assert(true, logs.size >= 1)
        } finally {
            p.close()
        }
    }

    @TestCase
    public func streamXinfoAndCommandCountOnRealRedis(): Unit {
        if (!enabled()) {
            return
        }
        let p = ClientPool.regular(cfg(6390), initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second))
        try {
            // COMMAND COUNT：单值整数
            @Assert(true, p.commandCount() > 50)
            // 流 + 消费组：XADD/XGROUP CREATE 后 XINFO GROUPS 为 map 列表
            let id1 = p.xadd("smoke:stream", [("f", "v1")], id: "*")
            @Assert(true, id1.isSome())
            p.xgroupCreate("smoke:stream", "g1", id: "$", mkstream: true)
            let id2 = p.xadd("smoke:stream", [("f", "v2")], id: "*")
            @Assert(true, id2.isSome())
            let groups = p.xinfoGroups("smoke:stream")
            @Assert(1, groups.size)
            @Assert("g1", groups[0]["name"])
            p.xgroupCreateconsumer("smoke:stream", "g1", "c1")
            let consumers = p.xinfoConsumers("smoke:stream", "g1")
            @Assert(1, consumers.size)
            @Assert("c1", consumers[0]["name"])
        } finally {
            p.close()
        }
    }

    @TestCase
    public func streamReadAndInfoOnRealRedis(): Unit {
        if (!enabled()) {
            return
        }
        let p = ClientPool.regular(cfg(6390), initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second))
        try {
            let k = "smoke:stream:read"
            @Assert(true, p.xadd(k, [("f", "v1")], id: "*").isSome())
            @Assert(true, p.xadd(k, [("g", "v2")], id: "*").isSome())
            // XREAD：RESP3 map {stream: [entries]} → StreamRead 列表
            let readsOpt = p.xread([k], ["0"], count: 2)
            @Assert(true, readsOpt.isSome())
            let reads = readsOpt.getOrThrow()
            @Assert(1, reads.size)
            @Assert(k, reads[0].stream)
            @Assert(2, reads[0].entries.size)
            @Assert(Some("v1"), reads[0].entries[0].field("f"))
            // XINFO STREAM：顶层标量 + 首尾条目
            let info = p.xinfoStream(k)
            @Assert(2, info.length)
            @Assert(true, info.firstEntry.isSome())
            @Assert(true, info.lastEntry.isSome())
            @Assert(Some("v2"), info.lastEntry.getOrThrow().field("g"))
            // XREADGROUP：消费组读到全部条目
            p.xgroupCreate(k, "g2", id: "0")
            let rdOpt = p.xreadgroup("g2", "c1", [k], [">"], count: 2)
            @Assert(true, rdOpt.isSome())
            let rd = rdOpt.getOrThrow()
            @Assert(1, rd.size)
            @Assert(2, rd[0].entries.size)
        } finally {
            p.close()
        }
    }

    @TestCase
    public func streamClaimOnRealRedis(): Unit {
        if (!enabled()) {
            return
        }
        let p = ClientPool.regular(cfg(6390), initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second))
        try {
            let k = "smoke:stream:claim"
            let id = p.xadd(k, [("f", "v1")], id: "*").getOrThrow()
            p.xgroupCreate(k, "gc", id: "0")
            let firstOpt = p.xreadgroup("gc", "c1", [k], [">"], count: 1)
            @Assert(true, firstOpt.isSome())
            let first = firstOpt.getOrThrow()
            @Assert(1, first.size)
            // XCLAIM 返回条目列表；pending 归属转到 c2
            let claimed = p.xclaim(k, "gc", "c2", 0, [id])
            @Assert(1, claimed.size)
            @Assert(Some("v1"), claimed[0].field("f"))
            // XAUTOCLAIM 三元组：nextId / entries / deletedIds
            let auto = p.xautoclaim(k, "gc", "c3", 0, id, count: 1)
            @Assert(1, auto.entries.size)
            @Assert(Some("v1"), auto.entries[0].field("f"))
            @Assert(0, auto.deletedIds.size)
            @Assert(true, auto.nextId.size > 0)
        } finally {
            p.close()
        }
    }

    @TestCase
    public func aclAndLatencyOnRealRedis(): Unit {
        if (!enabled()) {
            return
        }
        let p = ClientPool.regular(cfg(6390), initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second))
        try {
            // ACL GETUSER：存在用户 → Some（flags 为列表、commands/keys/channels 字符串）；不存在 → None
            let u = p.aclGetuser("default")
            @Assert(true, u.isSome())
            let au = u.getOrThrow()
            @Assert(true, au.flags.contains("on"))
            @Assert(true, au.commands.size > 0)
            @Assert(true, au.keys.size > 0)
            @Assert(true, p.aclGetuser("nosuch:user").isNone())
            // LATENCY LATEST：开阈值 + 慢脚本制造事件 → 至少一条 LatencyEvent 四元组
            p.configSet([("latency-monitor-threshold", "1")])
            p.eval("local x=0 for i=1,3000000 do x=x+i end return x")
            let events = p.latencyLatest()
            @Assert(true, events.size >= 1)
            @Assert(true, events[0].name.size > 0)
            @Assert(true, events[0].latestMs >= 0)
        } finally {
            p.close()
        }
    }

    @TestCase
    public func vectorSetAndSortOnRealRedis(): Unit {
        if (!enabled()) {
            return
        }
        let p = ClientPool.regular(cfg(6390), initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second))
        try {
            // 造数用逃生口 rawExecute（VADD 的 VALUES 多实参尚未类型化）
            p.rawExecute("VADD", ["smoke:vec", "VALUES", "3", "1", "0", "0", "a"])
            p.rawExecute("VADD", ["smoke:vec", "VALUES", "3", "0", "1", "0", "b"])
            // VEMB：Float64 列表
            let emb = p.vemb("smoke:vec", "a")
            @Assert(3, emb.size)
            @Assert(true, emb[0] > 0.9)
            // VLINKS：层嵌套列表，至少一层
            let links = p.vlinks("smoke:vec", "a")
            @Assert(true, links.size >= 1)
            // VRANDMEMBER（无 count）：单个成员
            let rand = p.vrandmember("smoke:vec")
            @Assert(true, rand.isSome())
            // VSIM ELE：近邻元素列表
            let sim = p.vsim("smoke:vec", "a", ele: true, count: 2)
            @Assert(true, sim.size >= 1)
            // SORT_RO：列表排序
            p.rpush("smoke:sort", ["3", "1", "2"])
            let sorted = p.sortRo("smoke:sort")
            @Assert(3, sorted.size)
            @Assert("1", sorted[0])
            @Assert("3", sorted[2])
        } finally {
            p.close()
        }
    }

    @TestCase
    public func randomMemberAndLposOnRealRedis(): Unit {
        if (!enabled()) {
            return
        }
        let p = ClientPool.regular(cfg(6390), initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second))
        try {
            p.hset("smoke:h", [("f1", "v1"), ("f2", "v2")])
            let hf = p.hrandfield("smoke:h")
            @Assert(true, hf.isSome())
            @Assert(true, hf.getOrThrow() == "f1" || hf.getOrThrow() == "f2")
            p.zadd("smoke:z", [(1.0, "a"), (2.0, "b")])
            let zr = p.zrandmember("smoke:z")
            @Assert(true, zr.isSome())
            @Assert(true, zr.getOrThrow() == "a" || zr.getOrThrow() == "b")
            p.rpush("smoke:l", ["x", "y", "x"])
            @Assert(Some(0), p.lpos("smoke:l", "x"))
            @Assert(true, p.lpos("smoke:l", "nope").isNone())
        } finally {
            p.close()
        }
    }

    @TestCase
    public func clusterReplicasAndRealMovedOnRealRedis(): Unit {
        if (!enabled()) {
            return
        }
        // 三主三从集群（7100-7102 主 / 7103-7105 从）
        let cc = ClusterClient([cfg(7100), cfg(7101), cfg(7102)], commandTimeout: Some(3 * Duration.second))
        try {
            let pa = ClientPool.regular(cfg(7100), initSize: 1, minSize: 1, maxSize: 2, commandTimeout: Some(3 * Duration.second))
            try {
                let pb = ClientPool.regular(cfg(7101), initSize: 1, minSize: 1, maxSize: 2, commandTimeout: Some(3 * Duration.second))
                try {
                    let pc = ClientPool.regular(cfg(7102), initSize: 1, minSize: 1, maxSize: 2, commandTimeout: Some(3 * Duration.second))
                    try {
                        // 基本读写（拓扑含 replicas → 分片为 MasterSlavePool）
                        let key = "smoke:moved:key:1"
                        @Assert(true, cc.set(key, "mv1"))
                        @Assert(Some("mv1"), cc.get(key))
                        // 找槽与当前持有该键的主节点
                        let slot = asInt(pa.rawExecuteReply("CLUSTER", ["KEYSLOT", key]))
                        let ca = asInt(pa.rawExecuteReply("CLUSTER", ["COUNTKEYSINSLOT", slot.toString()]))
                        let cb = asInt(pb.rawExecuteReply("CLUSTER", ["COUNTKEYSINSLOT", slot.toString()]))
                        let ccnt = asInt(pc.rawExecuteReply("CLUSTER", ["COUNTKEYSINSLOT", slot.toString()]))
                        var owner = pa
                        var target = pb
                        var ownerPort = 7100
                        var targetPort = 7101
                        if (cb > 0) {
                            owner = pb
                            target = pc
                            ownerPort = 7101
                            targetPort = 7102
                        } else if (ccnt > 0) {
                            owner = pc
                            target = pa
                            ownerPort = 7102
                            targetPort = 7100
                        } else {
                            @Assert(true, ca > 0)
                        }
                        let pidOwner = asString(owner.rawExecuteReply("CLUSTER", ["MYID"])) ?? ""
                        let pidTarget = asString(target.rawExecuteReply("CLUSTER", ["MYID"])) ?? ""
                        // 手工迁移该槽：目标 IMPORTING → 源 MIGRATING → MIGRATE 键 → 各主 SETSLOT NODE 目标
                        target.rawExecuteReply("CLUSTER", ["SETSLOT", slot.toString(), "IMPORTING", pidOwner])
                        owner.rawExecuteReply("CLUSTER", ["SETSLOT", slot.toString(), "MIGRATING", pidTarget])
                        owner.rawExecuteReply("MIGRATE", ["127.0.0.1", targetPort.toString(), key, "0", "5000"])
                        for (m in [pa, pb, pc]) {
                            m.rawExecuteReply("CLUSTER", ["SETSLOT", slot.toString(), "NODE", pidTarget])
                        }
                        // cc 缓存仍指向旧主：命令触发 MOVED → refreshSlots → 新主重试成功
                        let v = cc.get(key)
                        @Assert(Some("mv1"), v)
                    } finally {
                        pc.close()
                    }
                } finally {
                    pb.close()
                }
            } finally {
                pa.close()
            }
        } finally {
            cc.close()
        }
    }

    @TestCase
    public func blockingAndContainerArgsOnRealRedis(): Unit {
        if (!enabled()) {
            return
        }
        let p = ClientPool.regular(cfg(6390), initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second))
        try {
            // 阻塞命令走独立阻塞池（普通池连接不受影响）：空列表 BLPOP 超时返回 None
            let bl = p.blpop(["smoke:bl:empty"], 20 * Duration.millisecond)
            @Assert(true, bl.isNone())
            @Assert("PONG", p.ping())
            // 容器分派器透传 args：ACL WHOAMI → default
            let who = p.acl(["WHOAMI"])
            @Assert(false, who.isError())
            @Assert(Some("default"), who.text())
        } finally {
            p.close()
        }
    }

    @TestCase
    public func delKeysOnRealRedis(): Unit {
        if (!enabled()) {
            return
        }
        let p = ClientPool.regular(cfg(6390), initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second))
        try {
            let _ = p.delKeys("smoke:del:*")
            for (i in 0..1205) {
                @Assert(true, p.set("smoke:del:${i}", "v"))
            }
            @Assert(true, p.set("smoke:keep:1", "v"))
            // 单页 1205 键超过 1000 上限：内部按 1000 + 205 分批 DEL
            @Assert(1205, p.delKeys(500, "smoke:del:*"))
            @Assert(0, p.delKeys("smoke:del:*"))
            @Assert(Some("v"), p.get("smoke:keep:1"))
            @Assert(1, p.delKeys("smoke:keep:*"))
            var thrown = false
            try {
                p.delKeys(0, "*")
            } catch (e: RedisErrorException) {
                thrown = e.message == "scanSize must be positive"
            }
            @Assert(true, thrown)
        } finally {
            p.close()
        }
    }

    @TestCase
    public func keyIteratorOnRealMultiPool(): Unit {
        if (!enabled()) {
            return
        }
        let nodes = ArrayList<EndpointConfig>()
        nodes.add(cfg(6390))
        nodes.add(cfg(6395))
        let mb = MultiPool(nodes, initSize: 1, minSize: 1, maxSize: 4,
                           commandTimeout: Some(2 * Duration.second))
        try {
            // 两个节点都放同一个键：验证 KEYS 与两种迭代器都去重为 1 条
            let br = mb.broadcast("SET", ["smoke:iter:both", "1"])
            @Assert(true, br.isComplete())
            let ks = mb.keys("smoke:iter:*")
            @Assert(1, ks.size)
            @Assert("smoke:iter:both", ks[0])
            let itKeys = mb.keyIteratorByKeys("smoke:iter:*")
            @Assert(Some("smoke:iter:both"), itKeys.next())
            @Assert(true, itKeys.next().isNone())
            let itScan = mb.keyIteratorByScan(matchPattern: Some("smoke:iter:*"), count: 10)
            var got = 0
            while (true) {
                match (itScan.next()) {
                    case Some(k) =>
                        @Assert("smoke:iter:both", k)
                        got += 1
                    case None => break
                }
            }
            @Assert(1, got)
        } finally {
            mb.close()
        }
    }
}
