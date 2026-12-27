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
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_mq.base.{MQInternalKind, MQProtocol}
import fountain::f_protocol.default.Message

/** 可后填的协调器槽：用于测试集群的应答路由（建连期存在环）。 */
class CoordinatorSlot {
    var value: ?ClusterCoordinator = None
}

private func makeCoordinator(index: Int64, transport: FakeTransport, threshold: Int64,
    syncOk: Array<Bool>, syncCalls: Array<ArrayList<Int64>>): ClusterCoordinator {
    let calls = syncCalls[index]
    let ok = syncOk
    let self = index
    ClusterCoordinator(transport, probeInterval: Duration.millisecond * 50, failureThreshold: threshold,
        syncTask: {primary =>
            calls.add(primary)
            ok[self]
        })
}

/** 多节点测试集群：内存路由 + 每节点独立 FakeTransport，可单独启停与重启节点。 */
class TestCluster {
    let size: Int64
    let threshold: Int64
    let transportArray: Array<FakeTransport>
    let up: Array<Bool>
    let syncOk: Array<Bool>
    let syncCalls: Array<ArrayList<Int64>>
    private let slots: Array<CoordinatorSlot>
    private let router: (Int64, Message) -> ?Message

    init(size: Int64, threshold!: Int64 = 3) {
        let count = size
        let slotArray = Array<CoordinatorSlot>(count) {_ => CoordinatorSlot()}
        let upArray = Array<Bool>(count, repeat: true)
        let okArray = Array<Bool>(count, repeat: true)
        let callsArray = Array<ArrayList<Int64>>(count) {_ => ArrayList<Int64>()}
        let route: (Int64, Message) -> ?Message = {target, message =>
            if (target < 0 || target >= count || !upArray[target]) {
                None<Message>
            } else {
                match (slotArray[target].value) {
                    case Some(coordinator) => coordinator.onClusterRequest(message)
                    case None => None<Message>
                }
            }
        }
        let builtTransports = Array<FakeTransport>(count) {index =>
            let transport = FakeTransport(count, index)
            transport.responder = route
            transport
        }
        this.size = count
        this.threshold = threshold
        this.transportArray = builtTransports
        this.up = upArray
        this.syncOk = okArray
        this.syncCalls = callsArray
        this.slots = slotArray
        this.router = route
        for (i in 0..count) {
            let idx = i
            slotArray[idx].value = Some(makeCoordinator(idx, builtTransports[idx], threshold, okArray, callsArray))
        }
    }

    func coordinator(index: Int64): ClusterCoordinator {
        match (slots[index].value) {
            case Some(value) => value
            case None => throw IllegalStateException("no coordinator at ${index}")
        }
    }

    func probeOnce(index: Int64): Unit {
        coordinator(index).probeOnce()
    }

    func probeAll(): Unit {
        for (i in 0..size) {
            coordinator(i).probeOnce()
        }
    }

    /** 模拟节点进程重启：保留节点地址与 up 状态，新建空内存状态的协调器。 */
    func restartNode(index: Int64): Unit {
        let transport = FakeTransport(size, index)
        transport.responder = router
        transportArray[index] = transport
        slots[index].value = Some(makeCoordinator(index, transport, threshold, syncOk, syncCalls))
    }
}

@Test
class ClusterCoordinatorTest {
    /** 探针复用 REGISTER + 内部信封，载荷是 ClusterState。 */
    @TestCase
    public func probeCarriesClusterStatePayload(): Unit {
        let cluster = TestCluster(2)
        cluster.up[1] = false
        cluster.probeOnce(0)
        let sent = cluster.transportArray[0].messagesSentTo(1)
        @Assert(sent.size >= 2)
        let probe = MQProtocol.asInternal(sent[0]).getOrThrow()
        @Assert(probe.kind == CLUSTER_INTERNAL_KIND)
        let probeState = MQProtocol.decodePayload<MQClusterState>(probe.payload).getOrThrow()
        @Assert(probeState.senderIndex == 0)
        // 首轮自举升主后广播的状态是任期 1、主下标 0
        let announcement = MQProtocol.asInternal(sent[sent.size - 1]).getOrThrow()
        @Assert(announcement.kind == CLUSTER_INTERNAL_KIND)
        let state = MQProtocol.decodePayload<MQClusterState>(announcement.payload).getOrThrow()
        @Assert(state.senderIndex == 0)
        @Assert(state.primaryIndex == 0)
        @Assert(state.epoch == 1)
        @Assert(state.role == "primary")
        // 状态载荷经正常协议往返
        let rebuilt = MQProtocol.decodePayload<MQClusterState>(
            MQProtocol.encodePayload<MQClusterState>(MQClusterState(2, 7, 1, "primary"))).getOrThrow()
        @Assert(rebuilt.senderIndex == 2 && rebuilt.epoch == 7 && rebuilt.primaryIndex == 1)
    }

    /** 失效节点判死后仍每轮探测，恢复后重新标为存活。 */
    @TestCase
    public func deadNodeKeepsBeingProbedAndRecovers(): Unit {
        let cluster = TestCluster(2, threshold: 3)
        cluster.up[1] = false
        // 首轮：0 号节点自举为主；对 1 号首次失败未达阈值
        cluster.probeOnce(0)
        @Assert(cluster.coordinator(0).healthOf(0) == NodeHealth.Alive)
        @Assert(cluster.coordinator(0).healthOf(1) == NodeHealth.Unknown)
        cluster.probeOnce(0)
        @Assert(cluster.coordinator(0).healthOf(1) == NodeHealth.Unknown)
        cluster.probeOnce(0)
        @Assert(cluster.coordinator(0).healthOf(1) == NodeHealth.Dead)
        // 第 4 轮仍探测已判失效的节点
        let before = cluster.transportArray[0].messagesSentTo(1).size
        cluster.probeOnce(0)
        let after = cluster.transportArray[0].messagesSentTo(1).size
        @Assert(after > before)
        @Assert(cluster.coordinator(0).healthOf(1) == NodeHealth.Dead)
        // 对端恢复后一次成功即存活
        cluster.up[1] = true
        cluster.probeOnce(0)
        @Assert(cluster.coordinator(0).healthOf(1) == NodeHealth.Alive)
    }

    /** 阈值前抖动不判失效、不切换角色；从节点失效不影响主节点继续服务。 */
    @TestCase
    public func jitterBeforeThresholdAndStandbyFailureKeepPrimary(): Unit {
        let cluster = TestCluster(2, threshold: 3)
        cluster.probeAll()
        let primary = cluster.coordinator(0)
        let standby = cluster.coordinator(1)
        @Assert(primary.role == ClusterRole.Primary && primary.currentTerm == 1)
        @Assert(standby.role == ClusterRole.Standby && standby.primary == 0)
        // 主节点 0 第一次探测失败：1 号节点不接管
        cluster.up[0] = false
        cluster.probeOnce(1)
        @Assert(standby.role == ClusterRole.Standby && standby.primary == 0)
        @Assert(standby.currentTerm == 1)
        // 阈值未到前 0 号恢复：仍为从
        cluster.up[0] = true
        cluster.probeOnce(1)
        @Assert(standby.role == ClusterRole.Standby && standby.currentTerm == 1)
        @Assert(standby.healthOf(0) == NodeHealth.Alive)
        // 从节点失效：主节点角色与任期不变且继续服务
        cluster.up[1] = false
        for (_ in 0..4) {
            cluster.probeOnce(0)
        }
        @Assert(primary.role == ClusterRole.Primary && primary.currentTerm == 1)
        @Assert(primary.primary == 0 && primary.isServing)
        @Assert(primary.healthOf(1) == NodeHealth.Dead)
    }

    /** 单节点/双节点初始主与从采纳、从同步后才可服务。 */
    @TestCase
    public func bootstrapPromotesNodeZeroAndStandbyAdopts(): Unit {
        let single = TestCluster(1)
        single.probeOnce(0)
        let only = single.coordinator(0)
        @Assert(only.role == ClusterRole.Primary)
        @Assert(only.currentTerm == 1)
        @Assert(only.primary == 0)
        @Assert(only.isSynced && only.isServing)
        @Assert(single.syncCalls[0].toArray() == [0])

        let cluster = TestCluster(2)
        cluster.probeAll()
        let primary = cluster.coordinator(0)
        let standby = cluster.coordinator(1)
        @Assert(primary.role == ClusterRole.Primary && primary.currentTerm == 1 && primary.primary == 0)
        @Assert(primary.isServing)
        @Assert(standby.role == ClusterRole.Standby && standby.currentTerm == 1 && standby.primary == 0)
        @Assert(standby.isSynced && standby.isServing)
        // 从节点同步来源是当前主
        @Assert(cluster.syncCalls[1].toArray() == [0])
    }

    /** 更高任期优先，同任期取更小主下标（含自身升主再被更高规则压低）。 */
    @TestCase
    public func higherTermAdoptedAndTieBreakByLowerPrimary(): Unit {
        let cluster = TestCluster(2)
        cluster.probeAll()
        let node1 = cluster.coordinator(1)
        // 收到对端宣告 term=2, primary=1（自身）：1 号节点升主
        let newer = clusterStateMessage(MQClusterState(0, 2, 1, "primary"))
        match (node1.onClusterRequest(newer)) {
            case Some(reply) =>
                let state = MQProtocol.asPayload<MQClusterState>(reply).getOrThrow()
                @Assert(state.epoch == 2 && state.primaryIndex == 1)
            case None => throw IllegalStateException("expected cluster state reply")
        }
        @Assert(node1.role == ClusterRole.Primary && node1.currentTerm == 2 && node1.primary == 1)
        // 同任期 term=2 下收到 primary=0：更小主下标胜出，1 号降级为从
        let tie = clusterStateMessage(MQClusterState(0, 2, 0, "primary"))
        node1.onClusterRequest(tie)
        @Assert(node1.role == ClusterRole.Standby && node1.currentTerm == 2 && node1.primary == 0)
    }

    /** 主节点失效后，存活从节点自动升主并广播；原从节点继续提供服务。 */
    @TestCase
    public func primaryFailurePromotesStandby(): Unit {
        let cluster = TestCluster(2)
        cluster.probeAll()
        let node1 = cluster.coordinator(1)
        @Assert(node1.isServing && node1.role == ClusterRole.Standby)
        cluster.up[0] = false
        cluster.probeOnce(1)
        cluster.probeOnce(1)
        @Assert(node1.role == ClusterRole.Standby && node1.currentTerm == 1)
        cluster.probeOnce(1)
        @Assert(node1.role == ClusterRole.Primary)
        @Assert(node1.currentTerm == 2)
        @Assert(node1.primary == 1)
        @Assert(node1.isServing)
        // 升主后对本地队列做一次补齐/刷盘
        let calls = cluster.syncCalls[1].toArray()
        @Assert(calls.size >= 2 && calls[calls.size - 1] == 1)
    }

    /** 三节点：主失效后只有下标最小的存活从节点升主，另一从节点采纳新主并重新同步。 */
    @TestCase
    public func multiStandbyElectionPicksLowestAlive(): Unit {
        let cluster = TestCluster(3)
        cluster.probeAll()
        @Assert(cluster.coordinator(0).role == ClusterRole.Primary)
        @Assert(cluster.coordinator(1).role == ClusterRole.Standby)
        @Assert(cluster.coordinator(2).role == ClusterRole.Standby)
        cluster.up[0] = false
        for (_ in 0..3) {
            cluster.probeOnce(1)
        }
        let newPrimary = cluster.coordinator(1)
        let follower = cluster.coordinator(2)
        @Assert(newPrimary.role == ClusterRole.Primary && newPrimary.currentTerm == 2 && newPrimary.primary == 1)
        @Assert(follower.role == ClusterRole.Standby && follower.currentTerm == 2 && follower.primary == 1)
        // 换主后旧从节点需要向新主重新同步，同步完成前不服务
        @Assert(!follower.isSynced && !follower.isServing)
        cluster.probeOnce(2)
        @Assert(follower.isServing && follower.isSynced)
        @Assert(cluster.syncCalls[2].toArray().contains(1))
    }

    /** 原主恢复（仍自认主）后降级为从；主从互换且不回切；同步成功前不服务。 */
    @TestCase
    public func recoveredOldPrimaryBecomesStandbyAfterSync(): Unit {
        let cluster = TestCluster(2)
        cluster.probeAll()
        let node0 = cluster.coordinator(0)
        let node1 = cluster.coordinator(1)
        cluster.up[0] = false
        for (_ in 0..3) {
            cluster.probeOnce(1)
        }
        @Assert(node1.role == ClusterRole.Primary && node1.currentTerm == 2 && node1.primary == 1)
        // 旧主恢复：先令其同步失败，验证未同步前不对外服务
        cluster.syncOk[0] = false
        cluster.up[0] = true
        cluster.probeOnce(0)
        @Assert(node0.role == ClusterRole.Standby)
        @Assert(node0.currentTerm == 2 && node0.primary == 1)
        @Assert(!node0.isSynced && !node0.isServing)
        @Assert(cluster.syncCalls[0].toArray().contains(1))
        // 下一轮重试同步成功后才恢复服务；当前主保持主位（不回切）
        cluster.syncOk[0] = true
        cluster.probeOnce(0)
        @Assert(node0.role == ClusterRole.Standby && node0.currentTerm == 2 && node0.primary == 1)
        @Assert(node0.isSynced && node0.isServing)
        @Assert(node1.role == ClusterRole.Primary && node1.currentTerm == 2 && node1.primary == 1)
    }

    /** 旧主以全新进程重启：从对端获知更高任期/主下标，同步完成后作为从恢复服务。 */
    @TestCase
    public func restartedOldPrimaryJoinsAsStandby(): Unit {
        let cluster = TestCluster(2)
        cluster.probeAll()
        cluster.up[0] = false
        for (_ in 0..3) {
            cluster.probeOnce(1)
        }
        // 重启节点 0：空状态，up 恢复
        cluster.restartNode(0)
        cluster.up[0] = true
        let node0 = cluster.coordinator(0)
        @Assert(node0.role == ClusterRole.Standby && !node0.isServing)
        cluster.probeOnce(0)
        @Assert(node0.role == ClusterRole.Standby)
        @Assert(node0.currentTerm == 2 && node0.primary == 1)
        @Assert(node0.isSynced && node0.isServing)
        @Assert(node0.healthOf(1) == NodeHealth.Alive)
    }

    /** 入站更高任期消息立即降级并关闭服务门禁（同步留给下一探测轮）。 */
    @TestCase
    public func inboundHigherTermImmediatelyStopsServing(): Unit {
        let cluster = TestCluster(2)
        cluster.probeAll()
        let node0 = cluster.coordinator(0)
        let node1 = cluster.coordinator(1)
        cluster.up[0] = false
        for (_ in 0..3) {
            cluster.probeOnce(1)
        }
        cluster.up[0] = true
        // 1 号主的状态经入站消息到达 0 号
        let announcement = clusterStateMessage(node1.state())
        match (node0.onClusterRequest(announcement)) {
            case Some(reply) =>
                let state = MQProtocol.asPayload<MQClusterState>(reply).getOrThrow()
                @Assert(state.epoch == 2 && state.primaryIndex == 1)
            case None => throw IllegalStateException("expected cluster state reply")
        }
        @Assert(node0.role == ClusterRole.Standby && node0.currentTerm == 2 && node0.primary == 1)
        @Assert(!node0.isSynced && !node0.isServing)
        // 下一探测轮完成同步后恢复服务
        cluster.probeOnce(0)
        @Assert(node0.isSynced && node0.isServing)
    }

    /** 同步重试：首轮失败保持门禁，下轮成功才放行。 */
    @TestCase
    public func syncFailureKeepsGateAndRetries(): Unit {
        let cluster = TestCluster(2)
        // 0 号先成为主；1 号首次同步失败
        cluster.syncOk[1] = false
        cluster.probeAll()
        let node1 = cluster.coordinator(1)
        @Assert(node1.role == ClusterRole.Standby && node1.primary == 0)
        @Assert(!node1.isSynced && !node1.isServing)
        // 第二轮重试仍失败
        cluster.probeOnce(1)
        @Assert(!node1.isServing)
        // 第三轮同步成功
        cluster.syncOk[1] = true
        cluster.probeOnce(1)
        @Assert(node1.isSynced && node1.isServing)
        let calls = cluster.syncCalls[1].toArray()
        @Assert(calls.size == 3 && calls[0] == 0 && calls[1] == 0 && calls[2] == 0)
    }

    /** 同步回调执行期间任期/主下标变化：旧主的同步成功不得把节点标为可服务。 */
    @TestCase
    public func syncCompletingAfterTermChangeIsDiscarded(): Unit {
        let transport = FakeTransport(2, 1)
        transport.responder = {target, request =>
            if (target == 0) {
                Some(MQProtocol.respond<MQClusterState>(request, MQClusterState(0, 1, 0, "primary")))
            } else {
                None<Message>
            }
        }
        let slot = CoordinatorSlot()
        let coordinator = ClusterCoordinator(transport, probeInterval: Duration.millisecond * 50,
            failureThreshold: 3, syncTask: {_ =>
                // 同步进行中收到更高任期状态：本地变为 term=2/primary=0/Standby 且未同步
                slot.value.getOrThrow().onClusterRequest(
                    clusterStateMessage(MQClusterState(0, 2, 0, "primary")))
                true
            })
        slot.value = Some(coordinator)
        coordinator.probeOnce()
        @Assert(coordinator.currentTerm == 2)
        @Assert(coordinator.primary == 0)
        @Assert(!coordinator.isSynced)
        @Assert(!coordinator.isServing)
    }

    /** 非法参数在构造期拒绝。 */
    @TestCase
    public func invalidConfigurationRejected(): Unit {
        var threwZeroThreshold = false
        try {
            ClusterCoordinator(FakeTransport(2, 0), failureThreshold: 0, syncTask: {_ => true})
        } catch (_: IllegalArgumentException) {
            threwZeroThreshold = true
        }
        @Assert(threwZeroThreshold)
        var threwZeroInterval = false
        try {
            ClusterCoordinator(FakeTransport(2, 0), probeInterval: Duration.Zero, syncTask: {_ => true})
        } catch (_: IllegalArgumentException) {
            threwZeroInterval = true
        }
        @Assert(threwZeroInterval)
    }
}
