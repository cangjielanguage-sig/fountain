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
package fountain::f_redis.pool

import std.collection.{ArrayList, HashMap}
import fountain::f_base.{ExtendThreadLocal, UnsafeData}
import std.sync.*
import std.time.*
import fountain::f_log.*
import fountain::f_redis.client.SingleClient
import fountain::f_redis.config.{BlockingPoolOptions, EndpointConfig}
import fountain::f_redis.exception.{ConnectionException, PoolExhaustedException, RedisErrorException, UnavailableNodeException}

/** 主从组里的一个节点。`isActive` 是**派生观测值**，真源是 `MasterSlavePool.state`。 */
protected class MasterSlave {
    private let active: AtomicBool

    public MasterSlave(active: Bool, public let host: String, public let port: UInt16) {
        this.active = AtomicBool(active)
    }

    protected mut prop isActive: Bool {
        get() {
            active.load()
        }
        set(value) {
            active.store(value)
        }
    }

    public func key(): String {
        return host + ":" + port.toString()
    }
}

/** 一次借用的目标快照（节点标识 + 池）：切换时整体替换，避免 active/pool 错配。 */
protected class ActiveSnapshot {
    let key: String
    let pool: ClientPool

    init(key: String, pool: ClientPool) {
        this.key = key
        this.pool = pool
    }
}

/**
 * 主从池：只为当前 active 节点建普通池；从节点池在首次读分流时懒建。
 */
public class MasterSlavePool <: UnavailableSwitch {
    private static let log = LoggerFactory.getLogger('fountain::f_redis.pool')
    private static let DEL_KEYS_BATCH_SIZE: Int64 = 1000
    private let state: AtomicReference<ActiveSnapshot>
    private let hosts: HashMap<String, MasterSlave>
    private let configs: HashMap<String, EndpointConfig>
    private let mutex = Mutex()
    private let switchMutex = Mutex()
    /** 从节点池（懒建；读写受 mutex 保护）。包内可见（测试校验配置下传）。 */
    let replicaPools: HashMap<String, ClientPool>
    private let replicaOrder: ArrayList<String>
    /** 本线程刚写过的键（读己之写）：命中则同线程读同一键回主读；每条线程最多保留 128 个。 */
    private let recentWrites = ThreadLocal<ArrayList<String>>()
    private let closed = AtomicBool(false)
    private let initSize: Int64
    private let minSize: Int64
    private let maxSize: Int64
    private let borrowTimeout: Duration
    private let commandTimeout: ?Duration
    private let checkOnCreation: Bool
    private let checkOnBorrowing: Bool
    private let checkOnReturning: Bool
    private let blocking: ?BlockingPoolOptions
    /** 是否启用读分流到从节点。 */
    private let readFromReplicas: Bool
    /** 读从前是否先向从连接发送 `READONLY`。 */
    private let readonlyOnReplicas: Bool
    /** 主节点是否被标记不可用：写/固定走主立即失败，读降级到从。 */
    private let primaryDown: AtomicBool

    /** 第一个配置是主，其余为从；构造时只为主动节点建池。 */
    public init(master: EndpointConfig, slaves: Array<EndpointConfig>,
                initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                borrowTimeout!: Duration = Duration.Max, commandTimeout!: ?Duration = None,
                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                checkOnReturning!: Bool = false, readFromReplicas!: Bool = true,
                readonlyOnReplicas!: Bool = false,
                primaryUnavailable!: Bool = false,
                blocking!: ?BlockingPoolOptions = None) {
        this.primaryDown = AtomicBool(primaryUnavailable)
        this.initSize = initSize
        this.minSize = minSize
        this.maxSize = maxSize
        this.borrowTimeout = borrowTimeout
        this.commandTimeout = commandTimeout
        this.checkOnCreation = checkOnCreation
        this.checkOnBorrowing = checkOnBorrowing
        this.checkOnReturning = checkOnReturning
        this.blocking = blocking
        this.readFromReplicas = readFromReplicas
        this.readonlyOnReplicas = readonlyOnReplicas

        let hosts = HashMap<String, MasterSlave>()
        let configs = HashMap<String, EndpointConfig>()
        let all = ArrayList<EndpointConfig>()
        all.add(master)
        for (s in slaves) {
            all.add(s)
        }
        var index: Int64 = 0
        for (cfg in all) {
            let node = MasterSlave(index == 0, cfg.host, cfg.port)
            hosts[node.key()] = node
            configs[node.key()] = cfg
            index += 1
        }
        var actives = 0
        for ((_, node) in hosts) {
            if (node.isActive) {
                actives += 1
            }
        }
        if (actives != 1) {
            throw RedisErrorException("master-slave topology must have exactly one active node, got ${actives}")
        }
        let firstKey = master.host + ":" + master.port.toString()
        this.hosts = hosts
        this.configs = configs
        let eagerInit = if (primaryUnavailable) { 0 } else { initSize }
        let eagerMin = if (primaryUnavailable) { 0 } else { minSize }
        this.state = AtomicReference<ActiveSnapshot>(ActiveSnapshot(firstKey,
            ClientPool.regular(master, initSize: eagerInit, minSize: eagerMin, maxSize: maxSize,
                               borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                               checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                               checkOnReturning: checkOnReturning, blocking: blocking)))
        this.replicaPools = HashMap<String, ClientPool>()
        let order = ArrayList<String>()
        for (cfg in slaves) {
            let rk = cfg.host + ":" + cfg.port.toString()
            if (rk != firstKey && !order.contains(rk)) {
                order.add(rk)
            }
        }
        this.replicaOrder = order
        log.debug{"master-slave pool created: active=${firstKey}, replicas=${slaves.size}"}
    }

    private func buildPool(cfg: EndpointConfig): ClientPool {
        return ClientPool.regular(cfg, initSize: initSize, minSize: minSize, maxSize: maxSize,
                                  borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                                  checkOnCreation: checkOnCreation,
                                  checkOnBorrowing: checkOnBorrowing,
                                  checkOnReturning: checkOnReturning, blocking: blocking)
    }

    /** 懒建某从节点池：构造在锁外完成，锁内只处理映射与关闭竞态。 */
    private func replicaPoolFor(rk: String): ClientPool {
        synchronized(mutex) {
            if (closed.load()) {
                throw ConnectionException("master-slave pool is closed")
            }
            match (replicaPools.get(rk)) {
                case Some(p) => return p
                case None => ()
            }
        }
        let cfg = match (configs.get(rk)) {
            case Some(c) => c
            case None => throw RedisErrorException("unknown replica node in master-slave group: " + rk)
        }
        let built = buildPool(cfg)
        synchronized(mutex) {
            if (closed.load()) {
                built.close()
                throw ConnectionException("master-slave pool is closed")
            }
            match (replicaPools.get(rk)) {
                case Some(existing) =>
                    built.close()
                    return existing
                case None =>
                    replicaPools[rk] = built
                    log.debug{"replica pool created in master-slave pool: ${rk}"}
                    return built
            }
        }
    }

    /** 记录本线程写入的键（读己之写窗口；仅保留最近 128 个）。 */
    public func markWriteKey(key: String): Unit {
        let list = recentWrites.getOrCompute({ => ArrayList<String>() })
        if (list.contains(key)) {
            return
        }
        if (list.size >= 128) {
            list.remove(at: 0)
        }
        list.add(key)
    }

    public func markWriteKeys(keys: Array<String>): Unit {
        for (k in keys) {
            markWriteKey(k)
        }
    }

    public func hasPendingWrite(key: String): Bool {
        match (recentWrites.get()) {
            case Some(list) => return list.contains(key)
            case None => return false
        }
    }

    /**
     * 只读命令读分流：有从节点且有键时优先从节点（轮询尝试可用从节点），否则主节点。
     */
    public func doExecuteRead<T>(key: ?String, body: (SingleClient) -> T): T {
        if (closed.load()) {
            throw ConnectionException("master-slave pool is closed")
        }
        if (!readFromReplicas) {
            return execMaster(body)
        }
        let down = primaryDown.load()
        if (!down) {
            if (let Some(k) <- key) {
                if (hasPendingWrite(k)) {
                    return execMaster(body)
                }
            }
        }
        let activeKey = activeNode()
        for (rk in replicaOrder) {
            if (rk == activeKey) {
                continue
            }
            let rp = replicaPoolFor(rk)
            var client: ?SingleClient = None
            try {
                client = Some(rp.borrowRaw())
            } catch (e: Exception) {
                continue
            }
            let c = client.getOrThrow()
            try {
                if (readonlyOnReplicas) {
                    let _rk = c.rawExecuteReply("READONLY", [])
                }
                let r = body(c)
                try {
                    rp.releaseClient(c)
                } catch (e: Exception) {
                    c.close()
                }
                return r
            } catch (e: Exception) {
                try {
                    rp.releaseClientAfterFailure(c)
                } catch (e2: Exception) {
                    c.close()
                }
                if (let ce: ConnectionException <- e) {
                    continue
                }
                throw e
            }
        }
        if (down) {
            throw UnavailableNodeException(activeNode())
        }
        return execMaster(body)
    }

    public func doExecuteReadKeys<T>(keys: Array<String>, body: (SingleClient) -> T): T {
        if (primaryDown.load()) {
            return doExecuteRead(None, body)
        }
        for (k in keys) {
            if (hasPendingWrite(k)) {
                return execMaster(body)
            }
        }
        return doExecuteRead(None, body)
    }

    /** 主节点执行（读分流回退与读己之写内部使用）。 */
    private func execMaster<T>(body: (SingleClient) -> T): T {
        let (node, client) = borrow()
        try {
            let r = body(client)
            release(node, client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(node, client)
            throw e
        }
    }

    /** 当前 active 节点（"host:port"）。 */
    public func activeNode(): String {
        return state.load().key
    }

    /**
     * 主节点可用性开关：将当前 active 主节点标记不可用/恢复。
     */
    public func markUnavailable(peer: String, unavailable!: Bool = true): Unit {
        synchronized(mutex) {
            if (peer != activeNode()) {
                throw RedisErrorException("unknown or non-active node in master-slave group: " + peer)
            }
            if (primaryDown.load() != unavailable) {
                primaryDown.store(unavailable)
                if (unavailable) {
                    log.warn{"node ${peer} marked unavailable in master-slave pool"}
                } else {
                    log.debug{"node ${peer} restored in master-slave pool"}
                }
            }
        }
    }

    public func isUnavailable(peer: String): Bool {
        return peer == activeNode() && primaryDown.load()
    }

    public func primaryUnavailable(): Bool {
        return primaryDown.load()
    }

    /** 切换 active：active + pool 一次性原子替换；清理目标节点可能存在的从池并关闭旧池。 */
    public func switchActive(host: String, port: UInt16): Unit {
        let key = host + ":" + port.toString()
        synchronized(switchMutex) {
            if (closed.load()) {
                throw ConnectionException("master-slave pool is closed")
            }
            if (activeNode() == key) {
                return
            }
            let cfg = match (configs.get(key)) {
                case Some(c) => c
                case None => throw RedisErrorException("unknown node in master-slave group: " + key)
            }
            let oldActive = activeNode()
            let next = buildPool(cfg)
            var previous: ?ClientPool = None
            var staleReplica: ?ClientPool = None
            var accepted = false
            synchronized(mutex) {
                if (closed.load()) {
                    next.close()
                    throw ConnectionException("master-slave pool is closed")
                }
                if (activeNode() == key) {
                    next.close()
                    return
                }
                match (hosts.get(activeNode())) {
                    case Some(old) => old.isActive = false
                    case None => ()
                }
                let target = hosts.get(key).getOrThrow()
                target.isActive = true
                let prev = state.load()
                previous = Some(prev.pool)
                state.store(ActiveSnapshot(key, next))
                primaryDown.store(false)
                match (replicaPools.get(key)) {
                    case Some(p) =>
                        staleReplica = Some(p)
                        replicaPools.remove(key)
                    case None => ()
                }
                accepted = true
            }
            if (accepted) {
                log.debug{"master-slave active switched ${oldActive} -> ${key}"}
                match (staleReplica) {
                    case Some(p) => p.close()
                    case None => ()
                }
                match (previous) {
                    case Some(p) => p.close()
                    case None => ()
                }
            }
        }
    }

    /** 借一个 active 节点的客户端：返回同一快照下的 (节点, 客户端)。 */
    public func borrow(): (String, SingleClient) {
        if (closed.load()) {
            throw ConnectionException("master-slave pool is closed")
        }
        let st = state.load()
        if (primaryDown.load()) {
            throw UnavailableNodeException(st.key)
        }
        return (st.key, st.pool.borrowRaw())
    }

    public func releaseAfterFailure(node: String, client: SingleClient): Unit {
        let st = state.load()
        if (node != st.key) {
            client.close()
            return
        }
        try {
            st.pool.releaseClientAfterFailure(client)
        } catch (e: Exception) {
            client.close()
        }
    }

    public func release(node: String, client: SingleClient): Unit {
        let st = state.load()
        if (node == st.key) {
            try {
                st.pool.releaseClient(client)
            } catch (e: Exception) {
                client.close()
            }
        } else {
            client.close()
        }
    }

    public func borrowBlocking(): (String, SingleClient) {
        if (closed.load()) {
            throw ConnectionException("master-slave pool is closed")
        }
        let st = state.load()
        if (primaryDown.load()) {
            throw UnavailableNodeException(st.key)
        }
        return st.pool.borrowBlocking()
    }

    public func releaseBlocking(node: String, client: SingleClient): Unit {
        let st = state.load()
        if (node == st.key) {
            try {
                st.pool.releaseBlocking(node, client)
            } catch (e: Exception) {
                client.close()
            }
        } else {
            client.close()
        }
    }

    public func releaseBlockingAfterFailure(node: String, client: SingleClient): Unit {
        let st = state.load()
        if (node == st.key) {
            try {
                st.pool.releaseBlockingAfterFailure(node, client)
            } catch (e: Exception) {
                client.close()
            }
        } else {
            client.close()
        }
    }

    /**
     * 按 pattern 扫描删除：仅在 active 主连接上循环 SCAN，每页键按 1000 键上限分批 DEL，
     * 每批成功后记录写键（读己之写）；返回实际删除键数。
     */
    public func delKeys(scanSize: Int64, pattern: String): Int64 {
        if (scanSize <= 0) {
            throw RedisErrorException("scanSize must be positive")
        }
        let (node, client) = borrow()
        try {
            var deleted: Int64 = 0
            var cursor: Int64 = 0
            while (true) {
                let (next, keys) = client.scan(cursor, matchCmdPattern: Some(pattern), count: Some(scanSize))
                let rawKeys = keys.unsafeData()
                var offset: Int64 = 0
                while (offset < rawKeys.size) {
                    let end = if (offset + DEL_KEYS_BATCH_SIZE < rawKeys.size) { offset + DEL_KEYS_BATCH_SIZE } else { rawKeys.size }
                    let batch = rawKeys[offset..end]
                    deleted += client.del(batch)
                    markWriteKeys(batch)
                    offset = end
                }
                cursor = next
                if (cursor == 0) {
                    break
                }
            }
            release(node, client)
            return deleted
        } catch (e: Exception) {
            releaseAfterFailure(node, client)
            throw e
        }
    }

    public func isClosed(): Bool {
        return closed.load()
    }

    public func close(): Unit {
        var first = false
        synchronized(mutex) {
            if (!closed.load()) {
                closed.store(true)
                first = true
            }
        }
        if (!first) {
            return
        }
        let st = state.load()
        let replicas = ArrayList<ClientPool>()
        synchronized(mutex) {
            for ((_, rp) in replicaPools) {
                replicas.add(rp)
            }
            replicaPools.clear()
        }
        st.pool.close()
        for (rp in replicas) {
            rp.close()
        }
        log.debug{"master-slave pool closed (last active=${st.key})"}
    }
}
