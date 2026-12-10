/*
Copyright (c) 2026 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0
 */
package fountain::f_redis.cluster

import std.collection.{ArrayList, HashMap}
import std.convert.*
import std.sync.*
import std.time.*
import fountain::f_redis.client.SingleClient
import fountain::f_redis.config.{EndpointConfig, GroupOptions}
import fountain::f_redis.value.{ClusterSlot, PendingReply, asClusterSlots}
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.pool.{ClientPool, ClientSource, MasterSlavePool}
import fountain::f_redis.resp.Reply

/**
 * 集群客户端：槽表路由 + `MOVED`/`ASK` 重定向处理。
 *
 * 三条规则来自 Redis Cluster 规范：
 * - **MOVED**：槽的归属已变更 → 刷新整个槽表，然后在**新节点**重发（可重试多次）；
 * - **ASK**：槽正在迁移 → 只对**本次**目标节点先发 `ASKING` 再发命令，**不刷新槽表**；
 * - 重定向次数有上限（默认 5），超过即抛错，避免环路。
 *
 * 本类只负责路由与重定向；槽表之外的能力（多键跨槽、集群管理命令）不在范围内。
 */
public class ClusterClient {
    private let seeds: ArrayList<EndpointConfig>
    private let pools: HashMap<String, ClientSource>
    private let table: ArrayList<String>            // 16384 项，每项是 "host:port"
    private let replicas: HashMap<String, ArrayList<EndpointConfig>>
    private let mutex = Mutex()
    private let maxRedirects: Int64
    private let commandTimeout: ?Duration
    private let broadcastConcurrent: Bool
    private var closed = false

    public init(seeds: Array<EndpointConfig>, maxRedirects!: Int64 = 5,
                commandTimeout!: ?Duration = None,
                options!: ?GroupOptions = None) {
        if (seeds.size == 0) {
            throw RedisErrorException("cluster seeds must not be empty")
        }
        this.seeds = ArrayList<EndpointConfig>()
        for (s in seeds) {
            this.seeds.add(s)
        }
        this.pools = HashMap<String, ClientSource>()
        this.replicas = HashMap<String, ArrayList<EndpointConfig>>()
        this.table = ArrayList<String>()
        for (_ in 0..SLOT_COUNT) {
            this.table.add("")
        }
        this.maxRedirects = maxRedirects
        this.commandTimeout = commandTimeout
        this.broadcastConcurrent = match (options) {
            case Some(o) => o.broadcastConcurrent
            case None => false
        }
        refreshSlots()
    }

    /** 按键路由执行；`MOVED`/`ASK` 在内部消化。 */
    public func executeByKey(key: String, command: String, args: Array<String>): PendingReply {
        if (closed) {
            throw RedisErrorException("cluster client is closed")
        }
        var redirects: Int64 = 0
        var slot = slotOf(key)
        var target = nodeOf(slot)
        var asking = false
        while (true) {
            let (node, client) = poolOf(target).borrow()
            var reply: ?Reply = None
            var failure: ?Exception = None
            try {
                if (asking) {
                    client.rawExecute("ASKING", [])
                }
                reply = Some(client.rawExecute(command, args))
            } catch (e: Exception) {
                failure = e
            }
            match (failure) {
                case None =>
                    poolOf(target).release(node, client)
                    return PendingReply(reply.getOrThrow())
                case Some(e) =>
                    // 失败连接交给池判活：服务端错误可复用，超时/断连会被关闭
                    poolOf(target).releaseAfterFailure(node, client)
                    redirects += 1
                    if (redirects > maxRedirects) {
                        throw e
                    }
                    match (parseRedirect(e.message)) {
                        case Some((moved, redirectSlot, node)) =>
                            if (moved) {
                                refreshSlots()
                                slot = redirectSlot
                                target = node
                                asking = false
                            } else {
                                // ASK：只对本次目标发 ASKING，不动槽表
                                target = node
                                asking = true
                            }
                        case None => throw e
                    }
            }
        }
        throw RedisErrorException("unreachable: redirect loop must return or throw")
    }

    /** 拉取 `CLUSTER SLOTS` 重建槽表（任一种子成功即可）。 */
    public func refreshSlots(): Unit {
        synchronized(mutex) {
            var lastError: ?Exception = None
            for (seed in seeds) {
                let key = seed.host + ":" + seed.port.toString()
                try {
                    let (node, client) = poolOf(key).borrow()
                    let reply = client.rawExecute("CLUSTER", ["SLOTS"])
                    let slots = asClusterSlots(reply)
                    applySlots(slots)
                    poolOf(key).release(node, client)
                    return
                } catch (e: Exception) {
                    lastError = e
                }
            }
            throw RedisErrorException("cannot refresh cluster slots: " +
                (match (lastError) {
                    case Some(e) => e.message
                    case None => "no seed replied"
                }))
        }
    }

    private func applySlots(slots: ArrayList<ClusterSlot>): Unit {
        for (s in slots) {
            let node = s.master.endpoint()
            let slaves = ArrayList<EndpointConfig>()
            for (r in s.replicas) {
                slaves.add(EndpointConfig(r.host, UInt16(r.port)))
            }
            replicas[node] = slaves
            var i = s.start
            while (i <= s.end && i < SLOT_COUNT) {
                table[i] = node
                i += 1
            }
        }
    }

    private func nodeOf(slot: Int64): String {
        let node = table[slot]
        if (node.size == 0) {
            refreshSlots()
            let retry = table[slot]
            if (retry.size == 0) {
                throw RedisErrorException("slot ${slot} is not covered by CLUSTER SLOTS")
            }
            return retry
        }
        return node
    }

    private func poolOf(node: String): ClientSource {
        match (pools.get(node)) {
            case Some(p) => return p
            case None => ()
        }
        let parts = split(node, 58)   // ':'
        if (parts.size != 2) {
            throw RedisErrorException("invalid node address: " + node)
        }
        let port = match (Int64.tryParse(parts[1])) {
            case Some(v) => UInt16(v)
            case None => throw RedisErrorException("invalid node port: " + parts[1])
        }
        // 一主无从 → ClientPool；一主多从 → MasterSlavePool（从节点由槽表给出）
        let master = EndpointConfig(parts[0], port)
        let slaves = replicaConfigs(node)
        let source: ClientSource = if (slaves.size == 0) {
            ClientPool.regular(master, initSize: 1, minSize: 1, maxSize: 8,
                               commandTimeout: commandTimeout)
        } else {
            MasterSlavePool(master, slaves.toArray(), initSize: 1, minSize: 1, maxSize: 8,
                            commandTimeout: commandTimeout)
        }
        pools[node] = source
        return source
    }

    /** 槽表里登记的从节点（按主节点地址索引）。 */
    private func replicaConfigs(master: String): ArrayList<EndpointConfig> {
        match (replicas.get(master)) {
            case Some(list) => return list
            case None => return ArrayList<EndpointConfig>()
        }
    }

    /** 解析 `MOVED <slot> host:port` / `ASK <slot> host:port`。 */
    private func parseRedirect(message: String): ?(Bool, Int64, String) {
        let fields = splitSpaces(message)
        if (fields.size < 3) {
            return None
        }
        let moved = if (fields[0] == "MOVED") { true } else if (fields[0] == "ASK") { false } else { return None }
        let slot = match (Int64.tryParse(fields[1])) {
            case Some(v) => v
            case None => return None
        }
        return Some((moved, slot, fields[2]))
    }

    private func split(text: String, sep: Byte): ArrayList<String> {
        return splitBy(text, sep)
    }

    private func splitSpaces(text: String): ArrayList<String> {
        return splitBy(text, 32)
    }

    public func close(): Unit {
        synchronized(mutex) {
            if (closed) {
                return
            }
            closed = true
        }
        for ((_, p) in pools) {
            p.close()
        }
    }
}

/** 按单字节分隔符切分（避免依赖 String 的高层 API）。 */
func splitBy(text: String, sep: Byte): ArrayList<String> {
    let bytes = text.toArray()
    let out = ArrayList<String>()
    var start = 0
    var i = 0
    while (i < bytes.size) {
        if (bytes[i] == sep) {
            out.add(String.fromUtf8(slice(bytes, start, i)))
            start = i + 1
        }
        i += 1
    }
    out.add(String.fromUtf8(slice(bytes, start, bytes.size)))
    return out
}

private func slice(bytes: Array<Byte>, from: Int64, to: Int64): Array<Byte> {
    let out = ArrayList<Byte>()
    for (i in from..to) {
        out.add(bytes[i])
    }
    return out.toArray()
}
