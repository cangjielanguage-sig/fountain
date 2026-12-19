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
import fountain::f_redis.command.{Command, UnavailableNodeCommand}
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.convert.{asString, itemsOf}
import fountain::f_redis.exception.{ConnectionException, RedisErrorException}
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
    private let sentinelConfigs: ArrayList<EndpointConfig>
    private var control: ?Resp = None
    private var ctrlIdx: Int64 = 0
    private let controlMutex = Mutex()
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
    /** 数据池处于降级状态（主不可达：占位或主从池主不可用），用于节流重探测。 */
    private var degraded = false
    /** 上次探测/刷新时间（降级态下 `shard()` 据此节流重探测）。 */
    private var lastProbeAt = MonoTime.now()
    private let reprobeInterval: Duration = 1 * Duration.second

    public init(config: EndpointConfig, masterName: String, timeout!: ?Duration = None,
                kickUnavailable!: Bool = false) {
        this.sentinelConfigs = ArrayList<EndpointConfig>()
        this.sentinelConfigs.add(config)
        this.masterName = masterName
        this.timeout = timeout
        this.kickUnavailable = kickUnavailable
        this.connectControl()
    }

    /** 多 Sentinel 地址：构造时依次探活直到一个可达；运行期命令失败自动轮转到下一个地址。 */
    public init(sentinels: Array<EndpointConfig>, masterName: String, timeout!: ?Duration = None,
                kickUnavailable!: Bool = false) {
        if (sentinels.size == 0) {
            throw RedisErrorException("sentinel list must not be empty")
        }
        this.sentinelConfigs = ArrayList<EndpointConfig>()
        for (s in sentinels) {
            this.sentinelConfigs.add(s)
        }
        this.masterName = masterName
        this.timeout = timeout
        this.kickUnavailable = kickUnavailable
        this.connectControl()
    }

    private func connectControl(): Unit {
        synchronized(controlMutex) {
            var lastError: ?Exception = None
            for (i in 0..sentinelConfigs.size) {
                try {
                    let r = Resp(sentinelConfigs[i])
                    control = Some(r)
                    ctrlIdx = i
                    return
                } catch (e: Exception) {
                    lastError = e
                }
            }
            throw ConnectionException("no sentinel reachable: " +
                (match (lastError) {
                    case Some(e) => e.message
                    case None => "empty"
                }))
        }
    }

    /** 访问任一可达 Sentinel：当前控制连接失败则关闭并轮转其他地址（全不可达抛 ConnectionException）。 */
    private func sendSentinel(args: Array<String>): Reply {
        synchronized(controlMutex) {
            var lastError: ?Exception = None
            var attempts = 0
            while (attempts < sentinelConfigs.size) {
                let idx = (ctrlIdx + attempts) % sentinelConfigs.size
                let cfg = sentinelConfigs[idx]
                var reuse = false
                match (control) {
                    case Some(_) => reuse = idx == ctrlIdx
                    case None => ()
                }
                try {
                    if (!reuse) {
                        match (control) {
                            case Some(old) => old.close()
                            case None => ()
                        }
                        control = None
                        control = Some(Resp(cfg))
                        ctrlIdx = idx
                    }
                    return control.getOrThrow().execute("SENTINEL", args)
                } catch (e: Exception) {
                    lastError = e
                    match (control) {
                        case Some(old) => old.close()
                        case None => ()
                    }
                    control = None
                    attempts += 1
                }
            }
            throw ConnectionException("no sentinel reachable: " +
                (match (lastError) {
                    case Some(e) => e.message
                    case None => "empty"
                }))
        }
    }

    /** `SENTINEL GET-MASTER-ADDR-BY-NAME <name>` → `(host, port)`。 */
    public func masterAddr(): (String, UInt16) {
        let reply = sendSentinel(["GET-MASTER-ADDR-BY-NAME", masterName])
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
        return parseNodeList(sendSentinel(["REPLICAS", masterName]))
    }

    /** `SENTINEL SENTINELS <name>` → 其他 Sentinel 列表。 */
    public func sentinels(): ArrayList<(String, UInt16)> {
        return parseNodeList(sendSentinel(["SENTINELS", masterName]))
    }

    /** 重新发现拓扑并重建数据池（关闭旧池）；探测后不可达节点不建池，全不可达则占位。 */
    public func refreshShard(): Unit {
        synchronized(poolMutex) {
            let _ = rebuildLocked()
        }
    }

    /** 取数据池（懒创建）。降级态（占位 / 主不可用）按节流间隔重探测，恢复后自动替换为真实池。 */
    func shard(): Command {
        synchronized(poolMutex) {
            match (dataPool) {
                case Some(p) =>
                    if (!degraded) {
                        return p
                    }
                    let elapsed = MonoTime.now() - lastProbeAt
                    if (elapsed < reprobeInterval) {
                        return p
                    }
                    return rebuildLocked()
                case None => ()
            }
            let p = buildShard()
            dataPool = Some(p)
            return p
        }
    }

    /** 关闭旧池并按最新 Sentinel 拓扑重新探测建池（调用方持 poolMutex）。 */
    private func rebuildLocked(): Command {
        match (dataPool) {
            case Some(p) => p.close()
            case None => ()
        }
        dataPool = None
        masterSlave = None
        activeAddr = ""
        replicaAddrs.clear()
        let p = buildShard()
        dataPool = Some(p)
        return p
    }

    /**
     * 发现拓扑后**先探测可达性，确认可达才建池**：
     * - 主可达：只把可达从节点放进池（无从 → `ClientPool`；有可达从 → `MasterSlavePool`）；
     * - 主不可达、有可达从：`MasterSlavePool(primaryUnavailable: true)`（不为主建连接；读降级到从、写/固定主失败）；
     * - 主从全不可达：`UnavailableNodeCommand(masterAddr)` 占位（`degraded=true`，等待刷新恢复）。
     * 只有 Sentinel 不可达 / 无有效主地址时抛异常，且不装占位。
     */
    private func buildShard(): Command {
        let (host, port) = masterAddr()
        if (host.size == 0 || port == 0) {
            throw RedisErrorException("sentinel returned no master address for " + masterName)
        }
        let master = EndpointConfig(host, port)
        activeAddr = master.peer()
        replicaAddrs.clear()
        let replicaConfigs = ArrayList<EndpointConfig>()
        for ((h, p) in replicas()) {
            let rk = h + ":" + p.toString()
            replicaAddrs.add(rk)
            // 从列表里若出现主自身则不再作为从节点放进池（避免重复节点）
            if (rk != master.peer()) {
                replicaConfigs.add(EndpointConfig(h, p))
            }
        }
        let masterOk = ClientPool.probe(master, timeout: timeout)
        let reachable = ArrayList<EndpointConfig>()
        for (cfg in replicaConfigs) {
            if (ClientPool.probe(cfg, timeout: timeout)) {
                reachable.add(cfg)
            }
        }
        lastProbeAt = MonoTime.now()
        if (masterOk) {
            degraded = false
            if (reachable.size == 0) {
                masterSlave = None
                return ClientPool.regular(master, commandTimeout: timeout)
            }
            let msp = MasterSlavePool(master, reachable.toArray(), commandTimeout: timeout)
            masterSlave = Some(msp)
            return msp
        }
        degraded = true
        if (reachable.size > 0) {
            let msp = MasterSlavePool(master, reachable.toArray(), commandTimeout: timeout,
                                      primaryUnavailable: true)
            masterSlave = Some(msp)
            return msp
        }
        masterSlave = None
        return UnavailableNodeCommand(master.peer())
    }

    /**
     * 探测 Sentinel 主地址是否变化（T5.2c / T9.4d）：
     * - 主地址未变且未降级 → 返回 `false`，不动池；
     * - 主地址未变但处于降级态（占位 / 主不可用）→ 重新探测；恢复则替换真实池并返回 `true`；
     * - 新主是已知从节点且探测可达 → `MasterSlavePool.switchActive`（不重建）；
     * - 否则关旧池清状态，下次命令按新拓扑重新探测建池。
     */
    public func syncMaster(): Bool {
        synchronized(poolMutex) {
            let (host, port) = masterAddr()
            if (host.size == 0 || port == 0) {
                throw RedisErrorException("sentinel returned no master address for " + masterName)
            }
            let target = host + ":" + port.toString()
            if (target == activeAddr) {
                if (!degraded) {
                    return false
                }
                let _ = rebuildLocked()
                return !degraded
            }
            match (masterSlave) {
                case Some(msp) =>
                    if (replicaAddrs.contains(target) &&
                        ClientPool.probe(EndpointConfig(host, port), timeout: timeout)) {
                        msp.switchActive(host, port)
                        activeAddr = target
                        degraded = false
                        lastProbeAt = MonoTime.now()
                        return true
                    }
                case None => ()
            }
            // 新主不可达或不在已知从节点中：关旧池，待下次命令按新拓扑重新探测建池
            match (dataPool) {
                case Some(p) => p.close()
                case None => ()
            }
            dataPool = None
            masterSlave = None
            activeAddr = ""
            degraded = false
            replicaAddrs.clear()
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
        synchronized(controlMutex) {
            match (control) {
                case Some(r) =>
                    r.close()
                    control = None
                case None => ()
            }
        }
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
