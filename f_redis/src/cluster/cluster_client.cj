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
import fountain::f_redis.command.Command
import fountain::f_redis.config.{EndpointConfig, GroupOptions}
import fountain::f_redis.exception.{CrossSlotException, RedisErrorException}
import fountain::f_redis.pool.{ClientPool, MasterSlavePool}
import fountain::f_redis.resp.Resp
import fountain::f_redis.value.{ClusterSlot, asClusterSlots}

/**
 * 集群客户端：**槽表路由 + `MOVED` 重定向**，整体实现 `Command`。
 *
 * 分片（每个槽归属节点）本身可能是 `ClientPool`（一主无从）或 `MasterSlavePool`（一主多从），
 * 两者都实现 `Command`，所以委派层统一调 `Command` 的同名方法，不需要知道分片拓扑。
 *
 * 重定向（`MOVED`/`ASK`）规则：
 * - `MOVED`：刷新槽表 → 按新槽重试（上限 `maxRedirects`）；
 * - `ASK`：需要**同一连接**先发 `ASKING` 再发命令，`Command` 委派层拿不到"同连接"语义，
 *   因此**不处理**——抛回原异常（需要 ASK 迁移时用连接级 API）。
 */
public class ClusterClient {
    private let seeds: ArrayList<EndpointConfig>
    let pools: HashMap<String, Command>            // 分片：key = 主节点 host:port
    private let table: ArrayList<String>           // 16384 项：槽 → 主节点 host:port
    private let replicas: HashMap<String, ArrayList<EndpointConfig>>
    private let mutex = Mutex()
    let maxRedirects: Int64
    private let commandTimeout: ?Duration
    private var closed = false
    /** 门面下发的不可用节点摘除开关（仅内部多主分片池将来使用）。 */
    private let kickUnavailable: Bool

    public init(seeds: Array<EndpointConfig>, maxRedirects!: Int64 = 5,
                commandTimeout!: ?Duration = None,
                options!: ?GroupOptions = None, kickUnavailable!: Bool = false) {
        this.kickUnavailable = kickUnavailable
        if (seeds.size == 0) {
            throw RedisErrorException("cluster seeds must not be empty")
        }
        this.seeds = ArrayList<EndpointConfig>()
        for (s in seeds) {
            this.seeds.add(s)
        }
        this.pools = HashMap<String, Command>()
        this.table = ArrayList<String>()
        for (_ in 0..SLOT_COUNT) {
            this.table.add("")
        }
        this.replicas = HashMap<String, ArrayList<EndpointConfig>>()
        this.maxRedirects = maxRedirects
        this.commandTimeout = commandTimeout
        refreshSlots()
    }

    /** 拉取 `CLUSTER SLOTS` 重建槽表（任一种子成功即可）。 */
    public func refreshSlots(): Unit {
        synchronized(mutex) {
            var lastError: ?Exception = None
            for (seed in seeds) {
                try {
                    let resp = Resp(seed)
                    let reply = resp.execute("CLUSTER", ["SLOTS"])
                    resp.close()
                    applySlots(asClusterSlots(reply))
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

    /** 槽 → 分片（`Command`）；未覆盖时刷新一次再查。 */
    func shardAt(slot: Int64): Command {
        var node = table[slot]
        if (node.size == 0) {
            refreshSlots()
            node = table[slot]
            if (node.size == 0) {
                throw RedisErrorException("slot ${slot} is not covered by CLUSTER SLOTS")
            }
        }
        match (pools.get(node)) {
            case Some(c) => return c
            case None => ()
        }
        // 一主无从 → ClientPool；一主多从 → MasterSlavePool（从节点由槽表给出）
        let slaves = match (replicas.get(node)) {
            case Some(list) => list
            case None => ArrayList<EndpointConfig>()
        }
        let parts = splitBy(node, 58)   // ':'
        if (parts.size != 2) {
            throw RedisErrorException("invalid node address: " + node)
        }
        let port = match (Int64.tryParse(parts[1])) {
            case Some(v) => UInt16(v)
            case None => throw RedisErrorException("invalid node port: " + parts[1])
        }
        let master = EndpointConfig(parts[0], port)
        let shard: Command = if (slaves.size == 0) {
            ClientPool.regular(master, initSize: 1, minSize: 1, maxSize: 8,
                               commandTimeout: commandTimeout)
        } else {
            MasterSlavePool(master, slaves.toArray(), initSize: 1, minSize: 1, maxSize: 8, readFromReplicas: false,
                            commandTimeout: commandTimeout)
        }
        pools[node] = shard
        return shard
    }

    /** 多键命令：全部键必须同槽，否则抛 `CrossSlotException`。 */
    func slotOfKeys(keys: Array<String>): Int64 {
        if (keys.size == 0) {
            throw RedisErrorException("multi-key command requires at least one key")
        }
        let first = slotOf(keys[0])
        for (i in 1..keys.size) {
            if (slotOf(keys[i]) != first) {
                throw CrossSlotException("multi-key command spans multiple slots")
            }
        }
        return first
    }

    /** 解析 `MOVED <slot> host:port` / `ASK <slot> host:port`。 */
    func parseRedirect(message: String): ?(Bool, Int64, String) {
        let fields = splitBy(message, 32)
        if (fields.size < 3) {
            return None
        }
        let moved = if (fields[0] == "MOVED") {
            true
        } else if (fields[0] == "ASK") {
            false
        } else {
            return None
        }
        let slot = match (Int64.tryParse(fields[1])) {
            case Some(v) => v
            case None => return None
        }
        return Some((moved, slot, fields[2]))
    }

    public func isClosed(): Bool {
        return closed
    }

    public func close(): Unit {
        if (closed) {
            return
        }
        closed = true
        for ((_, p) in pools) {
            p.close()
        }
        pools.clear()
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
            out.add(String.fromUtf8(sliceBytes(bytes, start, i)))
            start = i + 1
        }
        i += 1
    }
    out.add(String.fromUtf8(sliceBytes(bytes, start, bytes.size)))
    return out
}

private func sliceBytes(bytes: Array<Byte>, from: Int64, to: Int64): Array<Byte> {
    let out = ArrayList<Byte>()
    for (i in from..to) {
        out.add(bytes[i])
    }
    return out.toArray()
}
