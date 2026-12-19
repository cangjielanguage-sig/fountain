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
import fountain::f_redis.command.Command
import fountain::f_redis.config.{EndpointConfig, GroupOptions}
import fountain::f_redis.exception.{CrossSlotException, RedisErrorException}
import fountain::f_redis.pool.{ClientPool, MasterSlavePool}
import fountain::f_redis.resp.Resp
import fountain::f_redis.value.{ClusterSlot, asClusterSlots}

/**
 * 集群客户端：**不可变槽表路由 + MOVED/ASK/CLUSTERDOWN 修正**，整体实现 `Command`。
 *
 * 分片（每个槽归属节点）本身可能是 `ClientPool`（一主无从）或 `MasterSlavePool`（一主多从），
 * 两者都实现 `Command`，所以委派层统一调 `Command` 的同名方法，不需要知道分片拓扑。
 *
 * 重定向规则：
 * - `MOVED`：刷新槽表 → 按新槽重试（上限 `maxRedirects`）；
 * - `ASK`：**不改槽表**，对目标节点借一条连接，同一连接先 `ASKING` 再执行原命令（一次性转向）；
 * - `CLUSTERDOWN`：刷新槽表后按当前槽重试（上限 `maxRedirects`）；
 * - 连接失败：仅触发一次拓扑刷新（不自动重试命令），随后原样上抛。
 *
 * 槽表不可变：每次刷新构造新 `SlotTable` 并原子替换；消失节点的连接池会被关闭。
 */
public class ClusterClient {
    private let seeds: ArrayList<EndpointConfig>
    let pools: HashMap<String, Command>            // 分片：key = 主节点 host:port
    private let slotTable = AtomicReference<SlotTable>(SlotTable.empty())
    private let replicas: HashMap<String, ArrayList<EndpointConfig>>
    private let mutex = Mutex()
    let maxRedirects: Int64
    private let commandTimeout: ?Duration
    private let initSize: Int64
    private let minSize: Int64
    private let maxSize: Int64
    private let borrowTimeout: Duration
    private let checkOnCreation: Bool
    private let checkOnBorrowing: Bool
    private let checkOnReturning: Bool
    /** 周期刷新间隔；`None`/零 = 不周期刷新（仅按需/MOVED/CLUSTERDOWN/连接失败触发）。 */
    private let refreshInterval: ?Duration
    private var lastRefreshAt: MonoTime = MonoTime.now()
    /** 刷新代次：并发触发时后来者看到代次已变直接复用新表，不再重复拉取。 */
    private let refreshGeneration = AtomicInt64(0)
    private var closed = false
    /** 门面下发的不可用节点摘除开关（仅内部多主分片池将来使用）。 */
    private let kickUnavailable: Bool

    public init(seeds: Array<EndpointConfig>, maxRedirects!: Int64 = 5,
                commandTimeout!: ?Duration = None,
                options!: ?GroupOptions = None, kickUnavailable!: Bool = false,
                refreshInterval!: ?Duration = Some(60 * Duration.second),
                initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                borrowTimeout!: Duration = Duration.Max,
                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                checkOnReturning!: Bool = false) {
        this.kickUnavailable = kickUnavailable
        if (seeds.size == 0) {
            throw RedisErrorException("cluster seeds must not be empty")
        }
        this.seeds = ArrayList<EndpointConfig>()
        for (s in seeds) {
            this.seeds.add(s)
        }
        this.pools = HashMap<String, Command>()
        this.replicas = HashMap<String, ArrayList<EndpointConfig>>()
        this.maxRedirects = maxRedirects
        this.commandTimeout = commandTimeout
        this.initSize = initSize
        this.minSize = minSize
        this.maxSize = maxSize
        this.borrowTimeout = borrowTimeout
        this.checkOnCreation = checkOnCreation
        this.checkOnBorrowing = checkOnBorrowing
        this.checkOnReturning = checkOnReturning
        this.refreshInterval = refreshInterval
        refreshSlots()
    }

    /** 拉取 `CLUSTER SLOTS` 构造新槽表并原子替换（任一种子成功即可）；关闭消失节点的池。 */
    public func refreshSlots(): Unit {
        refreshSlotsFrom(refreshGeneration.load())
    }

    /**
     * 仅当刷新代次仍等于 `seen` 时执行一次刷新（调用方进入刷新前观察到的代次）。
     * 并发触发时首个调用者完成刷新并推高代次，其余等待者进入后看到代次已变直接返回并读取新表。
     */
    private func refreshSlotsFrom(seen: Int64): Unit {
        synchronized(mutex) {
            if (refreshGeneration.load() != seen) {
                return
            }
            var lastError: ?Exception = None
            var ok = false
            for (seed in seeds) {
                try {
                    let resp = Resp(seed)
                    let reply = resp.execute("CLUSTER", ["SLOTS"])
                    resp.close()
                    applySlotsLocked(asClusterSlots(reply))
                    ok = true
                    break
                } catch (e: Exception) {
                    lastError = e
                }
            }
            if (!ok) {
                throw RedisErrorException("cannot refresh cluster slots: " +
                    (match (lastError) {
                        case Some(e) => e.message
                        case None => "no seed replied"
                    }))
            }
            refreshGeneration.fetchAdd(1)
            lastRefreshAt = MonoTime.now()
        }
    }

    /** 将解析结果构建为不可变槽表，更新副本表并关闭消失节点的连接池（调用方持 mutex）。 */
    private func applySlotsLocked(slots: ArrayList<ClusterSlot>): Unit {
        let nextTable = SlotTable.fromSlots(slots)
        let nextReplicas = HashMap<String, ArrayList<EndpointConfig>>()
        for (s in slots) {
            let node = s.master.endpoint()
            let slaves = ArrayList<EndpointConfig>()
            for (r in s.replicas) {
                slaves.add(resolvedEndpoint(r.host, UInt16(r.port)))
            }
            nextReplicas[node] = slaves
        }
        let newNodes = nextTable.allNodes()
        let gone = ArrayList<String>()
        for ((node, _) in pools) {
            if (!newNodes.contains(node)) {
                gone.add(node)
            }
        }
        for (node in gone) {
            match (pools.get(node)) {
                case Some(p) => p.close()
                case None => ()
            }
            pools.remove(node)
        }
        replicas.clear()
        for ((k, v) in nextReplicas) {
            replicas[k] = v
        }
        slotTable.store(nextTable)
    }

    /** 解析节点地址并继承种子连接配置（认证/DB/超时）。 */
    private func resolvedEndpoint(host: String, port: UInt16): EndpointConfig {
        for (s in seeds) {
            if (s.host == host && s.port == port) {
                return s
            }
        }
        let base = seeds[0]
        return EndpointConfig(host, port, user: base.user, password: base.password, db: base.db,
                              clientName: base.clientName, connectTimeout: base.connectTimeout)
    }

    private func parseNode(node: String): EndpointConfig {
        let parts = splitBy(node, 58)   // ':'
        if (parts.size != 2) {
            throw RedisErrorException("invalid node address: " + node)
        }
        let port = match (Int64.tryParse(parts[1])) {
            case Some(v) => UInt16(v)
            case None => throw RedisErrorException("invalid node port: " + parts[1])
        }
        return resolvedEndpoint(parts[0], port)
    }

    /** 槽 → 分片（`Command`）；未覆盖时刷新一次再查。 */
    func shardAt(slot: Int64): Command {
        var node = ""
        match (slotTable.load().lookup(slot)) {
            case Some(n) => node = n
            case None => ()
        }
        if (node.size == 0) {
            refreshSlots()
            match (slotTable.load().lookup(slot)) {
                case Some(n) => node = n
                case None => ()
            }
            if (node.size == 0) {
                throw RedisErrorException("slot ${slot} is not covered by CLUSTER SLOTS")
            }
        }
        return poolForNode(node)
    }

    /** 某节点（`host:port`）的分片池；不存在则按槽表副本信息懒建（ASK 目标节点可不在槽表）。 */
    func poolForNode(node: String): Command {
        synchronized(mutex) {
            match (pools.get(node)) {
                case Some(c) => return c
                case None => ()
            }
            let master = parseNode(node)
            let slaveConfigs = ArrayList<EndpointConfig>()
            match (replicas.get(node)) {
                case Some(list) =>
                    for (cfg in list) {
                        slaveConfigs.add(cfg)
                    }
                case None => ()
            }
            let shard: Command = if (slaveConfigs.size == 0) {
                ClientPool.regular(master, initSize: initSize, minSize: minSize, maxSize: maxSize,
                                   borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                                   checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                   checkOnReturning: checkOnReturning)
            } else {
                MasterSlavePool(master, slaveConfigs.toArray(), initSize: initSize, minSize: minSize,
                                maxSize: maxSize, borrowTimeout: borrowTimeout,
                                commandTimeout: commandTimeout, checkOnCreation: checkOnCreation,
                                checkOnBorrowing: checkOnBorrowing, checkOnReturning: checkOnReturning,
                                readFromReplicas: true, readonlyOnReplicas: true)
            }
            pools[node] = shard
            return shard
        }
    }

    /**
     * ASK 一次性转向：租目标节点一条连接，**同一连接**先发 `ASKING` 再执行原命令；不修改槽表。
     * 命令通过 `SingleClient`（同时是 `Command`）执行，保证 ASKING 与原命令同连接。
     */
    func executeAsk<T>(node: String, body: (Command) -> T): T {
        let shard = poolForNode(node)
        if (let cp: ClientPool <- shard) {
            let client = cp.borrowRaw()
            try {
                let _ = client.rawExecute("ASKING", [])
                let r = body(client)
                cp.releaseClient(client)
                return r
            } catch (e: Exception) {
                cp.releaseClientAfterFailure(client)
                throw e
            }
        }
        if (let msp: MasterSlavePool <- shard) {
            let (n, client) = msp.borrow()
            try {
                let _ = client.rawExecute("ASKING", [])
                let r = body(client)
                msp.release(n, client)
                return r
            } catch (e: Exception) {
                msp.releaseAfterFailure(n, client)
                throw e
            }
        }
        throw RedisErrorException("unsupported cluster shard for ASK target: " + node)
    }

    /** 周期刷新检查（惰性触发，每命令一次时间比较；刷新失败保留旧表）。 */
    func maybeRefreshSlots(): Unit {
        let interval = match (refreshInterval) {
            case Some(d) => d
            case None => return
        }
        if (interval <= Duration.Zero) {
            return
        }
        let now = MonoTime.now()
        var due = false
        var seen: Int64 = 0
        synchronized(mutex) {
            if (now - lastRefreshAt >= interval) {
                due = true
                seen = refreshGeneration.load()
            }
        }
        if (due) {
            try {
                refreshSlotsFrom(seen)
            } catch (e: Exception) {
                synchronized(mutex) {
                    lastRefreshAt = now
                }
            }
        }
    }

    /** 连接失败触发的拓扑刷新（尽力而为，不重试命令）。 */
    func refreshSlotsQuietly(): Unit {
        try {
            refreshSlots()
        } catch (e: Exception) {
            ()
        }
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
