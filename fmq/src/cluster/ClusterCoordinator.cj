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
package fountain::fmq.cluster

import std.collection.ArrayList
import std.sync.{AtomicBool, Mutex, Timer}
import fountain::f_data.*
import fountain::f_data.macros.*
import fountain::f_log.*
import fountain::f_mq.base.{MQErrorCode, MQProtocol}
import fountain::f_mq.base.payload.MQInternalMessage
import fountain::f_protocol.default.{Command, Message}

/** 集群控制消息在 `MQInternalMessage` 中的 kind。 */
protected const CLUSTER_INTERNAL_KIND: String = "cluster"

/** 集群节点角色：主 / 从。 */
protected enum ClusterRole <: Equatable<ClusterRole> & ToString {
    | Primary
    | Standby

    public operator func ==(other: ClusterRole): Bool {
        match ((this, other)) {
            case (Primary, Primary) => true
            case (Standby, Standby) => true
            case _ => false
        }
    }

    public func toString(): String {
        match (this) {
            case Primary => "primary"
            case Standby => "standby"
        }
    }
}

/** 主动探测得到的节点健康状态。 */
protected enum NodeHealth <: Equatable<NodeHealth> & ToString {
    | Unknown
    | Alive
    | Dead

    public operator func ==(other: NodeHealth): Bool {
        match ((this, other)) {
            case (Unknown, Unknown) => true
            case (Alive, Alive) => true
            case (Dead, Dead) => true
            case _ => false
        }
    }

    public func toString(): String {
        match (this) {
            case Unknown => "unknown"
            case Alive => "alive"
            case Dead => "dead"
        }
    }
}

/** 集群成员状态载荷：探活请求、探活应答与角色广播共用。 */
@DataAssist[props fields]
protected class MQClusterState {
    private var senderIndex: Int64 = 0
    private var epoch: Int64 = 0
    private var primaryIndex: Int64 = -1
    private var role: String = "standby"

    public init() {}

    public init(senderIndex: Int64, term: Int64, primaryIndex: Int64, role: String) {
        this.senderIndex = senderIndex
        this.epoch = term
        this.primaryIndex = primaryIndex
        this.role = role
    }
}

/** 构造一条 `REGISTER` + `MQInternalMessage{kind = cluster}` 的集群控制消息。 */
protected func clusterStateMessage(state: MQClusterState): Message {
    let envelope = MQInternalMessage(CLUSTER_INTERNAL_KIND, MQProtocol.encodePayload<MQClusterState>(state))
    Message.register<MQInternalMessage>(data: envelope)
}

/**
 * 集群协调：持续探测节点、主从角色与任期、自动故障转移、数据同步门禁。
 *
 * 角色/任期/健康状态由 `Mutex` 保护；`serving` 用原子标记供命令门禁无锁读取。
 * 探测周期会遍历节点表中的全部其它节点（含已判失效节点），失效只影响角色判定，
 * 不会把节点从探测集合中移除。
 */
protected class ClusterCoordinator <: Resource {
    private static let log = LoggerFactory.getLogger("fountain::fmq.cluster.ClusterCoordinator")
    private let transport: MQNodeTransport
    private let nodeCount: Int64
    private let selfIndex: Int64
    private let probeInterval: Duration
    private let failureThreshold: Int64
    private let syncTask: (Int64) -> Bool
    private let lock = Mutex()
    private let serving = AtomicBool(false)
    private let closed = AtomicBool(false)
    private let started = AtomicBool(false)
    private let probing = AtomicBool(false)
    private var roleValue: ClusterRole = ClusterRole.Standby
    private var termValue: Int64 = 0
    private var primaryIndex: Int64 = -1
    private var synced: Bool = false
    private var health: Array<NodeHealth>
    private var failures: Array<Int64>
    private var timer: ?Timer = None

    protected init(transport: MQNodeTransport, probeInterval!: Duration = Duration.second * 5,
        failureThreshold!: Int64 = 3, syncTask!: (Int64) -> Bool) {
        if (failureThreshold < 1) {
            throw IllegalArgumentException("failureThreshold must be at least 1, got ${failureThreshold}")
        }
        if (probeInterval <= Duration.Zero) {
            throw IllegalArgumentException("probeInterval must be positive, got ${probeInterval}")
        }
        let count = transport.nodeCount
        if (count < 1) {
            throw IllegalArgumentException("cluster node count must be at least 1, got ${count}")
        }
        let self = transport.selfIndex
        if (self < 0 || self >= count) {
            throw IllegalArgumentException("selfIndex ${self} out of range [0, ${count})")
        }
        this.transport = transport
        this.nodeCount = count
        this.selfIndex = self
        this.probeInterval = probeInterval
        this.failureThreshold = failureThreshold
        this.syncTask = syncTask
        this.health = Array<NodeHealth>(count) {_ => NodeHealth.Unknown}
        this.failures = Array<Int64>(count, repeat: 0)
    }

    /** 启动：同步执行首轮探测/同步，再启动周期定时器；重复调用无副作用。 */
    protected func start(): Unit {
        if (closed.load() || !started.compareAndSwap(false, true)) {
            return
        }
        probeOnce()
        if (closed.load()) {
            return
        }
        synchronized(lock) {
            if (timer.isNone()) {
                timer = Some(Timer.repeat(probeInterval, probeInterval, {=> tick()}))
            }
        }
    }

    private func tick(): Unit {
        if (closed.load()) {
            return
        }
        try {
            probeOnce()
        } catch (e: Exception) {
            log.warn("cluster probe tick failed: ${e.message}")
        }
    }

    public func isClosed(): Bool {
        closed.load()
    }

    public func close(): Unit {
        if (!closed.compareAndSwap(false, true)) {
            return
        }
        synchronized(lock) {
            match (timer) {
                case Some(value) =>
                    try {
                        value.cancel()
                    } catch (_: Exception) {}
                    timer = None
                case None => ()
            }
        }
        serving.store(false)
    }

    /**
     * 一轮探测：探活全部 peer（含已判失效者）→ 采纳更高任期状态 → 自举/故障转移判定 → 未同步则同步。
     *
     * `probing` 保证定时器与首轮启动不会重入；整个流程串行，首轮同步在 `start()` 内同步完成。
     */
    protected func probeOnce(): Unit {
        if (closed.load()) {
            return
        }
        if (!probing.compareAndSwap(false, true)) {
            return
        }
        try {
            let probeState = state()
            let peerStates = ArrayList<?MQClusterState>()
            for (peer in 0..nodeCount) {
                if (peer == selfIndex) {
                    continue
                }
                var response: ?Message = None
                try {
                    response = transport.send(peer, clusterStateMessage(probeState))
                } catch (e: Exception) {
                    log.debug("cluster probe to node ${peer} threw: ${e.message}")
                    response = None<Message>
                }
                var peerState: ?MQClusterState = None
                var reachable = false
                match (response) {
                    case Some(reply) =>
                        reachable = true
                        if (reply.command != Command.ERROR) {
                            peerState = MQProtocol.asPayload<MQClusterState>(reply)
                        }
                    case None => ()
                }
                if (reachable) {
                    markAlive(peer)
                } else {
                    markFailed(peer)
                }
                peerStates.add(peerState)
            }
            synchronized(lock) {
                for (maybeState in peerStates) {
                    match (maybeState) {
                        case Some(remote) => applyRemoteLocked(remote)
                        case None => ()
                    }
                }
            }
            evaluate()
        } finally {
            probing.store(false)
        }
    }

    /** 处理对端发来的集群控制消息（探活请求 / 状态广播），返回本机状态应答。 */
    protected func onClusterRequest(request: Message): ?Message {
        let envelope = match (MQProtocol.asInternal(request)) {
            case Some(value) => value
            case None =>
                return Some(MQProtocol.fail(request, MQErrorCode.INTERNAL, "cannot decode MQInternalMessage"))
        }
        if (envelope.kind != CLUSTER_INTERNAL_KIND) {
            return Some(MQProtocol.fail(request, MQErrorCode.INTERNAL,
                "unsupported internal kind '${envelope.kind}' for cluster handler"))
        }
        let remote = match (MQProtocol.decodePayload<MQClusterState>(envelope.payload)) {
            case Some(value) => value
            case None =>
                return Some(MQProtocol.fail(request, MQErrorCode.INTERNAL, "cannot decode MQClusterState"))
        }
        synchronized(lock) {
            if (remote.senderIndex >= 0 && remote.senderIndex < nodeCount &&
                remote.senderIndex != selfIndex) {
                let previous = health[remote.senderIndex]
                health[remote.senderIndex] = NodeHealth.Alive
                failures[remote.senderIndex] = 0
                if (previous == NodeHealth.Dead) {
                    log.info("cluster node ${remote.senderIndex} recovered")
                }
            }
            applyRemoteLocked(remote)
        }
        Some(MQProtocol.respond<MQClusterState>(request, state()))
    }

    private func markAlive(index: Int64): Unit {
        synchronized(lock) {
            let previous = health[index]
            health[index] = NodeHealth.Alive
            failures[index] = 0
            if (previous == NodeHealth.Dead) {
                log.info("cluster node ${index} recovered")
            }
        }
    }

    private func markFailed(index: Int64): Unit {
        synchronized(lock) {
            failures[index] = failures[index] + 1
            if (failures[index] >= failureThreshold) {
                let previous = health[index]
                health[index] = NodeHealth.Dead
                if (previous != NodeHealth.Dead) {
                    log.warn("cluster node ${index} marked dead after ${failures[index]} failed probes")
                }
            }
        }
    }

    /** 比较候选状态是否比本地更新：任期大者胜；同任期主下标小者胜；未知主（-1）垫底。 */
    private static func isNewerState(remoteTerm: Int64, remotePrimary: Int64, localTerm: Int64,
        localPrimary: Int64): Bool {
        if (remoteTerm != localTerm) {
            return remoteTerm > localTerm
        }
        let remoteRank = if (remotePrimary >= 0) {
            -remotePrimary
        } else {
            Int64.Max
        }
        let localRank = if (localPrimary >= 0) {
            -localPrimary
        } else {
            Int64.Max
        }
        remoteRank > localRank
    }

    /** 采纳对端状态（调用方必须持有 `lock`）。 */
    private func applyRemoteLocked(remote: MQClusterState): Unit {
        if (!isNewerState(remote.epoch, remote.primaryIndex, termValue, primaryIndex)) {
            return
        }
        let oldPrimary = primaryIndex
        let oldTerm = termValue
        let oldRole = roleValue
        termValue = remote.epoch
        primaryIndex = remote.primaryIndex
        roleValue = if (primaryIndex == selfIndex) {
            ClusterRole.Primary
        } else {
            ClusterRole.Standby
        }
        if (oldRole == ClusterRole.Primary && roleValue == ClusterRole.Standby) {
            log.warn("cluster node ${selfIndex} steps down at term ${termValue}, " +
                "new primary is node ${primaryIndex}")
            synced = false
            serving.store(false)
        } else if (roleValue == ClusterRole.Standby && primaryIndex != oldPrimary) {
            // 主下标变化：旧同步结果作废，需向新主重新同步
            synced = false
            serving.store(false)
        } else if (oldTerm != termValue && roleValue == ClusterRole.Standby) {
            synced = false
            serving.store(false)
        }
    }

    /** 无主信息时：0 号节点直接自举；其余节点在下标更小者均判失效后才自举。 */
    private func canSelfBootstrapLocked(): Bool {
        if (primaryIndex >= 0) {
            return false
        }
        if (selfIndex == 0) {
            return true
        }
        for (index in 0..selfIndex) {
            if (health[index] != NodeHealth.Dead) {
                return false
            }
        }
        true
    }

    /** 主已判失效且本节点是下标最小的存活从节点。 */
    private func isLowestAliveStandbyLocked(): Bool {
        if (primaryIndex < 0 || primaryIndex == selfIndex) {
            return false
        }
        if (health[primaryIndex] != NodeHealth.Dead) {
            return false
        }
        for (index in 0..selfIndex) {
            if (index == primaryIndex) {
                continue
            }
            if (health[index] == NodeHealth.Alive) {
                return false
            }
        }
        true
    }

    /** 升主（调用方必须持有 `lock`）：任期加一；返回升主前是否处于「已同步且可服务」。 */
    private func promoteLocked(): Bool {
        let wasServing = synced && serving.load()
        termValue = termValue + 1
        primaryIndex = selfIndex
        roleValue = ClusterRole.Primary
        synced = false
        if (!wasServing) {
            serving.store(false)
        }
        log.info("cluster node ${selfIndex} becomes primary at term ${termValue}")
        wasServing
    }

    /** 判定当前轮次是否需要升主、广播或同步，并在锁外执行同步回调。 */
    private func evaluate(): Unit {
        var promoted = false
        var keepServing = false
        var syncTarget: Int64 = -1
        var shouldSync = false
        var announce: ?MQClusterState = None
        synchronized(lock) {
            health[selfIndex] = NodeHealth.Alive
            failures[selfIndex] = 0
            if (roleValue == ClusterRole.Standby) {
                if ((primaryIndex < 0 && canSelfBootstrapLocked()) ||
                    isLowestAliveStandbyLocked()) {
                    keepServing = promoteLocked()
                    promoted = true
                }
            }
            if (promoted) {
                announce = Some(MQClusterState(selfIndex, termValue, primaryIndex, roleValue.toString()))
                shouldSync = true
                syncTarget = selfIndex
            } else if (roleValue == ClusterRole.Primary) {
                if (!synced) {
                    shouldSync = true
                    syncTarget = selfIndex
                }
            } else if (primaryIndex >= 0 && primaryIndex != selfIndex && !synced &&
                health[primaryIndex] != NodeHealth.Dead) {
                shouldSync = true
                syncTarget = primaryIndex
            }
            if (!synced && !shouldSync) {
                serving.store(false)
            }
        }
        match (announce) {
            case Some(value) => broadcastStateToPeers(value)
            case None => ()
        }
        if (shouldSync) {
            runSync(syncTarget, keepServing)
        }
    }

    private func broadcastStateToPeers(state: MQClusterState): Unit {
        for (peer in 0..nodeCount) {
            if (peer == selfIndex) {
                continue
            }
            try {
                if (transport.send(peer, clusterStateMessage(state)).isNone()) {
                    log.debug("cluster state broadcast to node ${peer} failed")
                }
            } catch (e: Exception) {
                log.debug("cluster state broadcast to node ${peer} threw: ${e.message}")
            }
        }
    }

    /** 执行数据同步回调；若期间任期/主下标变化则丢弃本次结果，不得放出服务门禁。 */
    private func runSync(target: Int64, keepServing: Bool): Unit {
        let expectedTerm = synchronized(lock) {
            termValue
        }
        let expectedPrimary = synchronized(lock) {
            primaryIndex
        }
        let ok = try {
            syncTask(target)
        } catch (e: Exception) {
            log.warn("cluster sync task for primary ${target} failed: ${e.message}")
            false
        }
        synchronized(lock) {
            if (termValue != expectedTerm || primaryIndex != expectedPrimary) {
                log.warn("cluster sync for primary ${target} discarded: state changed during sync")
                return
            }
            if (ok) {
                synced = true
                serving.store(true)
            } else {
                synced = false
                if (!keepServing) {
                    serving.store(false)
                }
            }
        }
    }

    protected prop role: ClusterRole {
        get() {
            synchronized(lock) {
                roleValue
            }
        }
    }

    protected prop currentTerm: Int64 {
        get() {
            synchronized(lock) {
                termValue
            }
        }
    }

    protected prop primary: Int64 {
        get() {
            synchronized(lock) {
                primaryIndex
            }
        }
    }

    protected prop isSynced: Bool {
        get() {
            synchronized(lock) {
                synced
            }
        }
    }

    protected prop isServing: Bool {
        get() {
            serving.load() && !closed.load()
        }
    }

    protected func healthOf(index: Int64): NodeHealth {
        if (index < 0 || index >= nodeCount) {
            return NodeHealth.Unknown
        }
        synchronized(lock) {
            health[index]
        }
    }

    protected func state(): MQClusterState {
        synchronized(lock) {
            MQClusterState(transport.selfIndex, termValue, primaryIndex, roleValue.toString())
        }
    }
}
