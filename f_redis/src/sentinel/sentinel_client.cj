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
import fountain::f_redis.pool.{ClientPool, MasterSlavePool, MultiPool, MultiMasterSlavePool}
import fountain::f_redis.resp.{Reply, Resp, Subscription}

/**
 * Sentinel 客户端：**拓扑发现 + 业务命令**。
 *
 * - 控制面：`masterAddr`/`replicas`/`sentinels` 直连 Sentinel 节点；
 * - 数据面：按发现结果建一个主从池（一主多从 → `MasterSlavePool`，一主无从 → `ClientPool`），
 *   599 条 `Command` 方法全部委派给它（`extend SentinelClient <: Command`）。
 *
 * 数据池**懒创建**：只做发现不触发建连；`refreshShard()` 可重新发现并重建（主切换后调用）。
 */
public class SentinelClient {
    private let sentinelConfigs: ArrayList<EndpointConfig>
    private var control: ?Resp = None
    private var ctrlIdx: Int64 = 0
    private let controlMutex = Mutex()
    private let masterName: String
    private let masterNames: ArrayList<String>
    private let timeout: ?Duration
    private let initSize: Int64
    private let minSize: Int64
    private let maxSize: Int64
    private let borrowTimeout: Duration
    private let checkOnCreation: Bool
    private let checkOnBorrowing: Bool
    private let checkOnReturning: Bool
    /** 同拓扑重复刷新去抖窗口（窗口内同签名不重建池）。 */
    private let debounceWindow: Duration
    private var topologySignature = ""
    private var lastBuildAt = MonoTime.now()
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
    /** 事件监听线程状态与当前订阅连接。 */
    private let listenerRunning = AtomicBool(false)
    private let listenerClosed = AtomicBool(false)
    private let listenerMutex = Mutex()
    private var listenerSub: ?Subscription = None
    private var placeholderPeer = ""

    public init(config: EndpointConfig, masterName: String, timeout!: ?Duration = None,
                kickUnavailable!: Bool = false, debounceWindow!: Duration = 1 * Duration.second,
                initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                borrowTimeout!: Duration = Duration.Max,
                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                checkOnReturning!: Bool = false) {
        this.sentinelConfigs = ArrayList<EndpointConfig>()
        this.sentinelConfigs.add(config)
        this.masterName = masterName
        this.masterNames = ArrayList<String>()
        this.masterNames.add(masterName)
        this.timeout = timeout
        this.initSize = initSize
        this.minSize = minSize
        this.maxSize = maxSize
        this.borrowTimeout = borrowTimeout
        this.checkOnCreation = checkOnCreation
        this.checkOnBorrowing = checkOnBorrowing
        this.checkOnReturning = checkOnReturning
        this.kickUnavailable = kickUnavailable
        this.debounceWindow = debounceWindow
        this.connectControl()
    }

    /** 多 Sentinel 地址：构造时依次探活直到一个可达；运行期命令失败自动轮转到下一个地址。 */
    public init(sentinels: Array<EndpointConfig>, masterName: String, timeout!: ?Duration = None,
                kickUnavailable!: Bool = false, debounceWindow!: Duration = 1 * Duration.second,
                initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                borrowTimeout!: Duration = Duration.Max,
                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                checkOnReturning!: Bool = false) {
        if (sentinels.size == 0) {
            throw RedisErrorException("sentinel list must not be empty")
        }
        this.sentinelConfigs = ArrayList<EndpointConfig>()
        for (s in sentinels) {
            this.sentinelConfigs.add(s)
        }
        this.masterName = masterName
        this.masterNames = ArrayList<String>()
        this.masterNames.add(masterName)
        this.timeout = timeout
        this.initSize = initSize
        this.minSize = minSize
        this.maxSize = maxSize
        this.borrowTimeout = borrowTimeout
        this.checkOnCreation = checkOnCreation
        this.checkOnBorrowing = checkOnBorrowing
        this.checkOnReturning = checkOnReturning
        this.kickUnavailable = kickUnavailable
        this.debounceWindow = debounceWindow
        this.connectControl()
    }

    /**
     * 多 masterName 拓扑：同一 Sentinel/多个 Sentinel 上按名称逐个发现主从；
     * CREATION 按健康节点数选择 `ClientPool`/`MasterSlavePool`/`MultiPool`/`MultiMasterSlavePool`/占位。
     */
    public init(sentinels: Array<EndpointConfig>, masterNames: Array<String>, timeout!: ?Duration = None,
                kickUnavailable!: Bool = false, debounceWindow!: Duration = 1 * Duration.second,
                initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                borrowTimeout!: Duration = Duration.Max,
                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                checkOnReturning!: Bool = false) {
        if (sentinels.size == 0 || masterNames.size == 0) {
            throw RedisErrorException("sentinel list and master names must not be empty")
        }
        this.sentinelConfigs = ArrayList<EndpointConfig>()
        for (s in sentinels) {
            this.sentinelConfigs.add(s)
        }
        this.masterNames = ArrayList<String>()
        for (n in masterNames) {
            this.masterNames.add(n)
        }
        this.masterName = masterNames[0]
        this.timeout = timeout
        this.initSize = initSize
        this.minSize = minSize
        this.maxSize = maxSize
        this.borrowTimeout = borrowTimeout
        this.checkOnCreation = checkOnCreation
        this.checkOnBorrowing = checkOnBorrowing
        this.checkOnReturning = checkOnReturning
        this.kickUnavailable = kickUnavailable
        this.debounceWindow = debounceWindow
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

    /** `SENTINEL GET-MASTER-ADDR-BY-NAME <name>` → `(host, port)`（默认第一个 masterName）。 */
    public func masterAddr(): (String, UInt16) {
        return masterAddrOf(masterName)
    }

    func masterAddrOf(name: String): (String, UInt16) {
        let reply = sendSentinel(["GET-MASTER-ADDR-BY-NAME", name])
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
        return replicasOf(masterName)
    }

    func replicasOf(name: String): ArrayList<(String, UInt16)> {
        return parseNodeList(sendSentinel(["REPLICAS", name]))
    }

    /** 数据节点 EndpointConfig：优先命中 Sentinel 种子配置，否则继承首个 Sentinel 的连接参数（认证/DB/名称/超时）。 */
    private func resolvedEndpoint(host: String, port: UInt16): EndpointConfig {
        for (s in sentinelConfigs) {
            if (s.host == host && s.port == port) {
                return s
            }
        }
        let base = sentinelConfigs[0]
        return EndpointConfig(host, port, user: base.user, password: base.password, db: base.db,
                              clientName: base.clientName, connectTimeout: base.connectTimeout)
    }

    /** `SENTINEL SENTINELS <name>` → 其他 Sentinel 列表。 */
    public func sentinels(): ArrayList<(String, UInt16)> {
        return parseNodeList(sendSentinel(["SENTINELS", masterName]))
    }

    /** 当前 Sentinel 上报拓扑的签名（仅地址/从列表，不含探活结果；用于刷新去抖）。 */
    private func currentSignature(): String {
        let parts = ArrayList<String>()
        for (name in masterNames) {
            let (host, port) = masterAddrOf(name)
            if (host.size == 0 || port == 0) {
                return ""
            }
            let keys = ArrayList<String>()
            for ((h, p) in replicasOf(name)) {
                keys.add(h + ":" + p.toString())
            }
            parts.add(name + "=" + host + ":" + port.toString() + "[" +
                      String.join(keys.toArray(), delimiter: ",") + "]")
        }
        return String.join(parts.toArray(), delimiter: "|")
    }

    /**
     * 重新发现拓扑并重建数据池（关闭旧池）；探测后不可达节点不建池，全不可达则占位。
     * 去抖：窗口内且拓扑签名未变、非降级态时直接返回，不重复探测/重建池。
     */
    public func refreshShard(): Unit {
        synchronized(poolMutex) {
            if (!degraded && dataPool.isSome()) {
                let sig = currentSignature()
                if (sig.size > 0 && sig == topologySignature &&
                    MonoTime.now() - lastBuildAt < debounceWindow) {
                    return
                }
            }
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
     * 发现拓扑后**先探测可达性，确认可达才建池**（CREATION 决策）：
     * 单 masterName 保持原有行为；多 masterName 按健康节点数在多主池/多主多从池/单池/占位间选择。
     */
    private func buildShard(): Command {
        if (masterNames.size == 1) {
            return buildSingleShard(masterNames[0])
        }
        return buildMultiShard()
    }

    /**
     * 单主拓扑：
     * - 主可达：只把可达从节点放进池（无从 → `ClientPool`；有可达从 → `MasterSlavePool`）；
     * - 主不可达、有可达从：`MasterSlavePool(primaryUnavailable: true)`；
     * - 主从全不可达：`UnavailableNodeCommand(masterAddr)` 占位（`degraded=true`）。
     */
    private func buildSingleShard(name: String): Command {
        let (host, port) = masterAddrOf(name)
        if (host.size == 0 || port == 0) {
            throw RedisErrorException("sentinel returned no master address for " + name)
        }
        let master = resolvedEndpoint(host, port)
        activeAddr = master.peer()
        replicaAddrs.clear()
        let replicaConfigs = ArrayList<EndpointConfig>()
        let replicaKeys = ArrayList<String>()
        for ((h, p) in replicasOf(name)) {
            let rk = h + ":" + p.toString()
            replicaAddrs.add(rk)
            replicaKeys.add(rk)
            if (rk != master.peer()) {
                replicaConfigs.add(resolvedEndpoint(h, p))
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
        lastBuildAt = MonoTime.now()
        topologySignature = name + "=" + master.peer() + "[" +
                            String.join(replicaKeys.toArray(), delimiter: ",") + "]"
        if (masterOk) {
            degraded = false
            placeholderPeer = ""
            if (reachable.size == 0) {
                masterSlave = None
                return ClientPool.regular(master, initSize: initSize, minSize: minSize, maxSize: maxSize,
                                              borrowTimeout: borrowTimeout, commandTimeout: timeout,
                                              checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                              checkOnReturning: checkOnReturning)
            }
            let msp = MasterSlavePool(master, reachable.toArray(), initSize: initSize, minSize: minSize, maxSize: maxSize,
                                         borrowTimeout: borrowTimeout, commandTimeout: timeout,
                                         checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                         checkOnReturning: checkOnReturning)
            masterSlave = Some(msp)
            return msp
        }
        degraded = true
        if (reachable.size > 0) {
            placeholderPeer = ""
            let msp = MasterSlavePool(master, reachable.toArray(), initSize: initSize, minSize: minSize, maxSize: maxSize,
                                      borrowTimeout: borrowTimeout, commandTimeout: timeout,
                                      checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                      checkOnReturning: checkOnReturning, primaryUnavailable: true)
            masterSlave = Some(msp)
            return msp
        }
        masterSlave = None
        placeholderPeer = master.peer()
        return UnavailableNodeCommand(master.peer())
    }

    /** 多主拓扑 CREATION：按健康主/从数量选 MultiPool / MultiMasterSlavePool / 单池 / 占位。 */
    private func buildMultiShard(): Command {
        let shardTuples = ArrayList<(EndpointConfig, Array<EndpointConfig>)>()
        let unreachableMasters = ArrayList<String>()
        let reachableMasters = ArrayList<EndpointConfig>()
        let sigParts = ArrayList<String>()
        var fallbackPeer = ""
        var anyDown = false
        for (name in masterNames) {
            let (host, port) = masterAddrOf(name)
            if (host.size == 0 || port == 0) {
                throw RedisErrorException("sentinel returned no master address for " + name)
            }
            let master = resolvedEndpoint(host, port)
            let peer = master.peer()
            if (fallbackPeer.size == 0) {
                fallbackPeer = peer
            }
            let replicaConfigs = ArrayList<EndpointConfig>()
            let replicaKeys = ArrayList<String>()
            for ((h, p) in replicasOf(name)) {
                let rk = h + ":" + p.toString()
                replicaKeys.add(rk)
                if (rk != peer) {
                    replicaConfigs.add(resolvedEndpoint(h, p))
                }
            }
            sigParts.add(name + "=" + peer + "[" +
                         String.join(replicaKeys.toArray(), delimiter: ",") + "]")
            let masterOk = ClientPool.probe(master, timeout: timeout)
            let reachable = ArrayList<EndpointConfig>()
            for (cfg in replicaConfigs) {
                if (ClientPool.probe(cfg, timeout: timeout)) {
                    reachable.add(cfg)
                }
            }
            if (masterOk || reachable.size > 0) {
                shardTuples.add((master, reachable.toArray()))
                reachableMasters.add(master)
                if (!masterOk) {
                    anyDown = true
                    unreachableMasters.add(peer)
                }
            } else {
                anyDown = true
            }
        }
        lastProbeAt = MonoTime.now()
        lastBuildAt = MonoTime.now()
        topologySignature = String.join(sigParts.toArray(), delimiter: "|")
        masterSlave = None
        activeAddr = ""
        replicaAddrs.clear()
        if (shardTuples.size == 0) {
            degraded = true
            placeholderPeer = fallbackPeer
            return UnavailableNodeCommand(fallbackPeer)
        }
        placeholderPeer = ""
        degraded = anyDown
        if (shardTuples.size == 1) {
            let only = shardTuples[0]
            if (only[1].size == 0) {
                if (unreachableMasters.contains(only[0].peer())) {
                    return MasterSlavePool(only[0], [], initSize: initSize, minSize: minSize, maxSize: maxSize,
                                              borrowTimeout: borrowTimeout, commandTimeout: timeout,
                                              checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                              checkOnReturning: checkOnReturning, primaryUnavailable: true)
                }
                return ClientPool.regular(only[0], initSize: initSize, minSize: minSize, maxSize: maxSize,
                                              borrowTimeout: borrowTimeout, commandTimeout: timeout,
                                              checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                              checkOnReturning: checkOnReturning)
            }
            let msp = MasterSlavePool(only[0], only[1], initSize: initSize, minSize: minSize, maxSize: maxSize,
                                      borrowTimeout: borrowTimeout, commandTimeout: timeout,
                                      checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                      checkOnReturning: checkOnReturning,
                                      primaryUnavailable: unreachableMasters.contains(only[0].peer()))
            masterSlave = Some(msp)
            return msp
        }
        var hasReplica = false
        for (t in shardTuples) {
            if (t[1].size > 0) {
                hasReplica = true
                break
            }
        }
        if (!hasReplica && unreachableMasters.size == 0) {
            return MultiPool(reachableMasters, initSize: initSize, minSize: minSize, maxSize: maxSize,
                             borrowTimeout: borrowTimeout, commandTimeout: timeout,
                             checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                             checkOnReturning: checkOnReturning, kickUnavailable: kickUnavailable)
        }
        return MultiMasterSlavePool(shardTuples.toArray(), initSize: initSize, minSize: minSize, maxSize: maxSize,
                                    borrowTimeout: borrowTimeout, commandTimeout: timeout,
                                    checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                    checkOnReturning: checkOnReturning, kickUnavailable: kickUnavailable,
                                    unavailableShards: unreachableMasters.toArray())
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
            if (masterNames.size > 1) {
                let before = topologySignature
                let _ = rebuildLocked()
                return topologySignature != before
            }
            let (host, port) = masterAddr()
            if (host.size == 0 || port == 0) {
                throw RedisErrorException("sentinel returned no master address for " + masterName)
            }
            let target = host + ":" + port.toString()
            if (target == activeAddr) {
                if (!degraded) {
                    // 主地址未变时也检查从节点列表变化（+slave/-slave 需重建池）
                    let sig = currentSignature()
                    if (sig.size == 0 || sig == topologySignature) {
                        return false
                    }
                    let _ = rebuildLocked()
                    return true
                }
                let _ = rebuildLocked()
                return !degraded
            }
            match (masterSlave) {
                case Some(msp) =>
                    if (replicaAddrs.contains(target) &&
                        ClientPool.probe(resolvedEndpoint(host, port), timeout: timeout)) {
                        msp.switchActive(host, port)
                        activeAddr = target
                        degraded = false
                        lastProbeAt = MonoTime.now()
                        lastBuildAt = MonoTime.now()
                        topologySignature = currentSignature()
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

    /**
     * 启动 Sentinel 事件监听（后台单线程，事件串行处理）：
     * - 订阅 `PSUBSCRIBE *`，收到拓扑相关事件（`+switch-master`/`±sdown`/`±slave`/`±odown`/`±sentinel` 等）触发 `refreshShard()`；
     * - 订阅连接断开后按 1s→2s→4s…（上限 30s）退避重连并轮转 Sentinel 地址，重连成功立即全量刷新拓扑；
     * - 事件抖动由 `refreshShard` 的拓扑签名去抖窗口合并。
     */
    public func startEventListener(): Unit {
        if (closed) {
            return
        }
        var started = false
        synchronized(listenerMutex) {
            if (!listenerRunning.load()) {
                listenerRunning.store(true)
                listenerClosed.store(false)
                started = true
            }
        }
        if (started) {
            spawn { this.eventLoop() }
        }
    }

    /** 停止事件监听（关闭订阅连接并等待后台线程退出，最多约 2 秒）。 */
    public func stopEventListener(): Unit {
        listenerClosed.store(true)
        synchronized(listenerMutex) {
            match (listenerSub) {
                case Some(sub) =>
                    try {
                        sub.close()
                    } catch (e: Exception) {
                        ()
                    }
                    listenerSub = None
                case None => ()
            }
        }
        var waited = 0
        while (listenerRunning.load() && waited < 200) {
            sleep(10 * Duration.millisecond)
            waited += 1
        }
    }

    private func handleSentinelEvent(channel: String): Unit {
        let isTopologyEvent = channel.startsWith("+switch-master") ||
            channel.startsWith("+sdown") || channel.startsWith("-sdown") ||
            channel.startsWith("+odown") || channel.startsWith("-odown") ||
            channel.startsWith("+slave") || channel.startsWith("-slave") ||
            channel.startsWith("+sentinel") || channel.startsWith("-sentinel") ||
            channel.startsWith("+promoted-slave") || channel.startsWith("-promoted-slave")
        if (!isTopologyEvent) {
            return
        }
        try {
            refreshShard()
        } catch (e: Exception) {
            // 事件处理失败不终止监听；重连/下次事件会全量刷新补齐
            ()
        }
    }

    private func eventLoop(): Unit {
        var idx = 0
        var backoff = 1 * Duration.second
        while (!listenerClosed.load()) {
            let cfg = sentinelConfigs[idx % sentinelConfigs.size]
            var sub: ?Subscription = None
            try {
                let s = Subscription(cfg)
                sub = Some(s)
                synchronized(listenerMutex) {
                    listenerSub = Some(s)
                }
                s.psubscribe(["*"])
                backoff = 1 * Duration.second
                // 首次连接/重连成功：全量刷新拓扑（补齐断线期间漏掉的变化）
                try {
                    refreshShard()
                } catch (e: Exception) {
                    ()
                }
                while (!listenerClosed.load()) {
                    match (s.next(timeout: Some(200 * Duration.millisecond))) {
                        case Some(m) =>
                            if (m.kind == "pmessage" || m.kind == "message") {
                                handleSentinelEvent(m.channel)
                            }
                        case None =>
                            if (s.isClosed() || s.isStopped()) {
                                break
                            }
                    }
                }
                try {
                    s.close()
                } catch (e: Exception) {
                    ()
                }
            } catch (e: Exception) {
                match (sub) {
                    case Some(s) =>
                        try {
                            s.close()
                        } catch (ex: Exception) {
                            ()
                        }
                    case None => ()
                }
            }
            synchronized(listenerMutex) {
                listenerSub = None
            }
            if (listenerClosed.load()) {
                break
            }
            // 断线重连：指数退避并轮转下一个 Sentinel 地址
            idx += 1
            var remain = backoff
            while (remain > Duration.Zero && !listenerClosed.load()) {
                let step = if (remain > 50 * Duration.millisecond) {
                    50 * Duration.millisecond
                } else {
                    remain
                }
                sleep(step)
                remain = remain - step
            }
            let doubled = backoff * 2
            backoff = if (doubled > 30 * Duration.second) {
                30 * Duration.second
            } else {
                doubled
            }
        }
        listenerRunning.store(false)
    }

    /**
     * 显式主节点可用性开关（T8/T9.4b）：转发到当前数据池。
     * - 主从池 / 多主池 / 多主多从池：调用各自的 `markUnavailable(peer, unavailable)`；
     * - 单主 ClientPool：不可用时关闭池并替换为 `UnavailableNodeCommand(peer)`，恢复时重新探测建池；
     * - 占位态：标记恢复（`unavailable=false`）触发重新探测建池。
     */
    public func markUnavailable(peer: String, unavailable!: Bool = true): Unit {
        synchronized(poolMutex) {
            match (dataPool) {
                case Some(p) =>
                    if (let msp: MasterSlavePool <- p) {
                        msp.markUnavailable(peer, unavailable: unavailable)
                        return
                    }
                    if (let mp: MultiPool <- p) {
                        mp.markUnavailable(peer, unavailable: unavailable)
                        return
                    }
                    if (let mms: MultiMasterSlavePool <- p) {
                        mms.markUnavailable(peer, unavailable: unavailable)
                        return
                    }
                    if (let cp: ClientPool <- p) {
                        if (peer != activeAddr) {
                            throw RedisErrorException("unknown or non-active node in sentinel client: " + peer)
                        }
                        if (unavailable) {
                            cp.close()
                            degraded = true
                            placeholderPeer = peer
                            dataPool = Some(UnavailableNodeCommand(peer))
                        } else {
                            let _ = rebuildLocked()
                        }
                        return
                    }
                    if (let up: UnavailableNodeCommand <- p) {
                        if (peer != placeholderPeer) {
                            throw RedisErrorException("unknown node in sentinel placeholder: " + peer)
                        }
                        if (!unavailable) {
                            let _ = rebuildLocked()
                        }
                        return
                    }
                case None => throw RedisErrorException("sentinel data pool is not initialized")
            }
        }
    }

    /** 查询某节点是否被标记/判定不可用。 */
    public func isUnavailable(peer: String): Bool {
        synchronized(poolMutex) {
            match (dataPool) {
                case Some(p) =>
                    if (let msp: MasterSlavePool <- p) {
                        return msp.isUnavailable(peer)
                    }
                    if (let mp: MultiPool <- p) {
                        return mp.isUnavailable(peer)
                    }
                    if (let mms: MultiMasterSlavePool <- p) {
                        return mms.isUnavailable(peer)
                    }
                    if (let up: UnavailableNodeCommand <- p) {
                        return peer == placeholderPeer
                    }
                    return false
                case None => return false
            }
        }
    }

    public func isClosed(): Bool {
        return closed
    }

    public func close(): Unit {
        if (closed) {
            return
        }
        stopEventListener()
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
