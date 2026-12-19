/*
Copyright (c) 2026 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0
 */
package fountain::f_redis.sentinel

import std.collection.ArrayList
import std.convert.*
import std.sync.*
import std.time.*
import fountain::f_redis.command.Command
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.convert.{asString, itemsOf}
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.pool.{ClientPool, MasterSlavePool}
import fountain::f_redis.resp.{Reply, Resp}

/**
 * Sentinel 客户端：**拓扑发现 + 业务命令**。
 *
 * - 控制面：`masterAddr`/`replicas`/`sentinels` 直连 Sentinel 节点；
 * - 数据面：按发现结果建一个主从池（一主多从 → `MasterSlavePool`，一主无从 → `ClientPool`），
 *   605 条 `Command` 方法全部委派给它（`extend SentinelClient <: Command`）。
 *
 * 数据池**懒创建**：只做发现不触发建连；`refreshShard()` 可重新发现并重建（主切换后调用）。
 */
public class SentinelClient {
    private let resp: Resp
    private let masterName: String
    private let timeout: ?Duration
    /** 数据池（`Command`）：包内可见，`extend` 委派需要。 */
    var dataPool: ?Command = None
    private let poolMutex = Mutex()
    private var closed = false
    /** 不可用主节点摘除开关（T9.4d 生效）。 */
    private let kickUnavailable: Bool
    /** 当前数据池主节点地址 `host:port`；在 `syncMaster` 时与 Sentinel 返回比对。 */
    private var activeAddr = ""
    /** 上次发现时的从节点地址集合（新主若是其中之一，切 active 而不是重建池）。 */
    private let replicaAddrs = ArrayList<String>()
    /** 当前数据池若为主从池则记录（`syncMaster` 对新主执行 `switchActive`）。 */
    private var masterSlave: ?MasterSlavePool = None

    public init(config: EndpointConfig, masterName: String, timeout!: ?Duration = None,
                kickUnavailable!: Bool = false) {
        this.kickUnavailable = kickUnavailable
        this.resp = Resp(config)
        this.masterName = masterName
        this.timeout = timeout
    }

    /** `SENTINEL GET-MASTER-ADDR-BY-NAME <name>` → `(host, port)`。 */
    public func masterAddr(): (String, UInt16) {
        let reply = resp.execute("SENTINEL", ["GET-MASTER-ADDR-BY-NAME", masterName])
        let parts = itemsOf(reply)
        if (parts.size != 2) {
            throw RedisErrorException("sentinel master address must be [host, port], got ${parts.size} elements")
        }
        let host = asString(parts[0]) ?? ""
        let port = parsePort(asString(parts[1]) ?? "")
        return (host, port)
    }

    /** `SENTINEL REPLICAS <name>` → 从节点列表（取 `ip`/`port` 两字段）。 */
    public func replicas(): ArrayList<(String, UInt16)> {
        return parseNodeList(resp.execute("SENTINEL", ["REPLICAS", masterName]))
    }

    /** `SENTINEL SENTINELS <name>` → 其他 Sentinel 列表。 */
    public func sentinels(): ArrayList<(String, UInt16)> {
        return parseNodeList(resp.execute("SENTINEL", ["SENTINELS", masterName]))
    }

    /** 重新发现拓扑并重建数据池（关闭旧池）。 */
    public func refreshShard(): Unit {
        synchronized(poolMutex) {
            match (dataPool) {
                case Some(p) =>
                    p.close()
                    dataPool = None
                case None => ()
            }
            masterSlave = None
            activeAddr = ""
            replicaAddrs.clear()
            dataPool = Some(buildShard())
        }
    }

    /** 取数据池（懒创建）。 */
    func shard(): Command {
        synchronized(poolMutex) {
            match (dataPool) {
                case Some(p) => return p
                case None => ()
            }
            let p = buildShard()
            dataPool = Some(p)
            return p
        }
    }

    private func buildShard(): Command {
        let (host, port) = masterAddr()
        let master = EndpointConfig(host, port)
        activeAddr = host + ":" + port.toString()
        replicaAddrs.clear()
        let slaves = ArrayList<EndpointConfig>()
        for ((h, p) in replicas()) {
            slaves.add(EndpointConfig(h, p))
            replicaAddrs.add(h + ":" + p.toString())
        }
        if (slaves.size == 0) {
            masterSlave = None
            return ClientPool.regular(master, commandTimeout: timeout)
        }
        let msp = MasterSlavePool(master, slaves.toArray(), commandTimeout: timeout)
        masterSlave = Some(msp)
        return msp
    }

    /**
     * 探测 Sentinel 主地址是否变化（T5.2c）：变化时**通知池切换**，由调用方决定调用时机。
     *
     * - 新主是上次发现到的从节点 → 对已有 `MasterSlavePool` 调 `switchActive(host, port)`
     *   （保留池与连接，不重建）；
     * - 新主陌生（如新加入的节点）或无从判断 → 关旧池，下次命令按新拓扑懒建；
     * - 主地址未变 → 返回 `false`，不动池。
     */
    public func syncMaster(): Bool {
        synchronized(poolMutex) {
            let (host, port) = masterAddr()
            let target = host + ":" + port.toString()
            if (target == activeAddr) {
                return false
            }
            match (masterSlave) {
                case Some(msp) =>
                    if (replicaAddrs.contains(target)) {
                        msp.switchActive(host, port)
                        activeAddr = target
                        return true
                    }
                case None => ()
            }
            // 新主不在已知从节点中：整池重建（懒建）
            match (dataPool) {
                case Some(p) =>
                    p.close()
                    dataPool = None
                case None => ()
            }
            masterSlave = None
            activeAddr = ""
            return true
        }
    }

    public func isClosed(): Bool {
        return closed
    }

    public func close(): Unit {
        if (closed) {
            return
        }
        closed = true
        match (dataPool) {
            case Some(p) => p.close()
            case None => ()
        }
        resp.close()
    }

    private func parsePort(text: String): UInt16 {
        match (Int64.tryParse(text)) {
            case Some(v) => return UInt16(v)
            case None => throw RedisErrorException("invalid port in sentinel reply: " + text)
        }
    }

    /** 每个元素是 `[字段名, 值, ...]` 的扁平键值对；只关心 `ip` 与 `port`。 */
    private func parseNodeList(reply: Reply): ArrayList<(String, UInt16)> {
        let out = ArrayList<(String, UInt16)>()
        for (item in itemsOf(reply)) {
            let flat = itemsOf(item)
            var host = ""
            var port: UInt16 = 0
            var i = 0
            while (i + 1 < flat.size) {
                let key = asString(flat[i]) ?? ""
                let value = asString(flat[i + 1]) ?? ""
                if (key == "ip") {
                    host = value
                } else if (key == "port") {
                    port = parsePort(value)
                }
                i += 2
            }
            if (host.size > 0 && port > 0) {
                out.add((host, port))
            }
        }
        return out
    }
}
