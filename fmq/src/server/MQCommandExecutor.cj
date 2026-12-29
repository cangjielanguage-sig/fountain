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
package fountain::fmq.server

import std.collection.ArrayList
import fountain::f_base.unsafeZeroValue
import fountain::f_io.LogPosition
import fountain::f_log.*
import fountain::f_mq.base.*
import fountain::f_mq.base.model.*
import fountain::f_mq.base.payload.*
import fountain::f_mq.exception.MQServiceException
import fountain::f_net.SocketBuffer
import fountain::f_protocol.default.*
import fountain::fmq.cluster.{BackupReplicator, CLUSTER_INTERNAL_KIND, ClusterCoordinator, MetaSyncer}
import fountain::fmq.meta.{MetaApplyResult, MetaStore}
import fountain::fmq.queue.{CursorCatalog, MQMatcher, QueueManager}

/** 无连接的哨兵值：只允许 `refEq` 比较，禁止解引用。 */
internal let EMPTY_SOCKET_BUFFER = unsafeZeroValue<SocketBuffer>()

/** 集群数据同步未完成时对外部业务命令的固定错误文案。 */
protected const CLUSTER_NOT_READY_MESSAGE: String = "node not ready: data sync in progress"

/**
 * 统计查询的组名来源桥：`ConsumeService.stats` 的 `groupsOf` 是 local 函数值；
 * local 模式下成员函数值间接调用存在运行时问题，这里用顶层 exclave 函数 +
 * 线程局部 `MetaStore`（同一线程内同步设置、调用、清理）。
 */
internal let statsGroupStore = ThreadLocal<MetaStore>()

internal func statsGroupsEnter(store: MetaStore): Unit {
    statsGroupStore.set(store)
}

internal func statsGroupsLeave(): Unit {
    statsGroupStore.set(None<MetaStore>)
}

internal exclave func statsGroupNames(topic: String @ local!): Array<String> @ local! {
    match (statsGroupStore.get()) {
        case Some(store) =>
            let names: ArrayList<String> @ local! = ArrayList<String>() @ local!
            for (meta in store.groupsOf(topic)) {
                let group: String @ local! = String(meta.subscribeGroup) @ local!
                names.add(group)
            }
            names.toArray()
        case None => Array<String>() @ local!
    }
}
/**
 * 命令分发：解析 → 校验 → 调服务 → 组装响应。
 *
 * 任何异常都转成 `ERROR(MQResult)`，不向 `f_net` 抛；未知命令/不可解析载荷回 `INTERNAL` 并记 WARN。
 */
protected class MQCommandExecutor {
    private static let log = LoggerFactory.getLogger("fountain::fmq.server.MQCommandExecutor")

    private let store: MetaStore
    private let syncer: MetaSyncer
    private let queues: QueueManager
    private let cursors: CursorCatalog
    private let subscribers: SubscriberRegistry
    private let consume: ConsumeService
    private let backup: BackupReplicator
    private let backupStore: BackupStore
    private let selfIndex: Int64
    private let cluster: ?ClusterCoordinator

    protected init(store: MetaStore, syncer: MetaSyncer, queues: QueueManager, cursors: CursorCatalog,
        subscribers: SubscriberRegistry, consume: ConsumeService, backup: BackupReplicator,
        backupStore: BackupStore, selfIndex: Int64, cluster!: ?ClusterCoordinator = None) {
        this.store = store
        this.syncer = syncer
        this.queues = queues
        this.cursors = cursors
        this.subscribers = subscribers
        this.consume = consume
        this.backup = backup
        this.backupStore = backupStore
        this.selfIndex = selfIndex
        this.cluster = cluster
    }

    /** 生产入口：`f_net.Server.start` 直接传方法引用，连接恒非空。 */
    protected func execute(buffer: SocketBuffer, request: Message): ?Message {
        dispatch(buffer, request)
    }

    /** 无连接入口：仅供单测与内部调用，订阅不绑定连接。 */
    protected func execute(request: Message): ?Message {
        dispatch(EMPTY_SOCKET_BUFFER, request)
    }

    private func dispatch(buffer: SocketBuffer, request: Message): ?Message {
        try {
            if (!gatePasses(request)) {
                log.debug("rejected ${request.command} while cluster data sync is in progress")
                return Some(MQProtocol.fail(request, MQErrorCode.INTERNAL, CLUSTER_NOT_READY_MESSAGE))
            }
            match (request.command) {
                case REGISTER => Some(onRegister(request))
                case DEREGISTER => Some(onDeregister(request))
                case PUBLISH(_) => Some(onPublish(request))
                case SUBSCRIBE => Some(onSubscribe(buffer, request))
                case UNSUBSCRIBE => Some(onUnsubscribe(request))
                case CONSUME(_) => Some(onConsume(request))
                case ACK => Some(onAck(request))
                case _ =>
                    log.warn("unsupported command ${request.command}")
                    Some(MQProtocol.fail(request, MQErrorCode.INTERNAL, "unsupported command"))
            }
        } catch (e: MQServiceException) {
            // 服务端自身故障（INTERNAL）必须留日志；NOT_OWNER/ACK_UNKNOWN 等正常应答只记 DEBUG
            if (e.code == MQErrorCode.INTERNAL) {
                log.warn("execute ${request.command} failed with code ${e.code}: ${e.message}")
            } else {
                log.debug("execute ${request.command} rejected with code ${e.code}: ${e.message}")
            }
            Some(MQProtocol.fail(request, e.code, e.message))
        } catch (e: Exception) {
            log.warn("execute ${request.command} failed: ${e.message}")
            Some(MQProtocol.fail(request, MQErrorCode.INTERNAL, e.message))
        }
    }

    /** 服务门禁：未接入集群或已就绪时一律放行；未就绪时只放行集群控制/元数据/备份内部消息。 */
    private func gatePasses(request: Message): Bool {
        match (cluster) {
            case None => true
            case Some(coordinator) =>
                if (coordinator.isServing) {
                    true
                } else {
                    isClusterControlTraffic(request)
                }
        }
    }

    private func isClusterControlTraffic(request: Message): Bool {
        match (request.command) {
            case REGISTER => isAllowedInternalEnvelope(request)
            case DEREGISTER => isAllowedInternalEnvelope(request)
            case PUBLISH(_) => isAllowedInternalEnvelope(request)
            case _ => false
        }
    }

    private func isAllowedInternalEnvelope(request: Message): Bool {
        match (MQProtocol.asInternal(request)) {
            case Some(envelope) =>
                envelope.kind == CLUSTER_INTERNAL_KIND ||
                    envelope.kind == MQInternalKind.META_SYNC ||
                    envelope.kind == MQInternalKind.BACKUP
            case None => false
        }
    }

    private func onRegister(request: Message): Message {
        match (MQProtocol.kindOf(request)) {
            case MQPayloadKind.TopicMeta =>
                let meta = MQProtocol.asPayload<MQTopicMeta>(request).getOrThrow {
                    MQServiceException(MQErrorCode.INTERNAL, "cannot decode MQTopicMeta")
                }
                if (!MQTopic.isValid(meta.topic)) {
                    return MQProtocol.fail(request, MQErrorCode.INVALID_TOPIC,
                        "invalid topic '${meta.topic}'")
                }
                let assignment = syncer.registerTopic(meta)
                queues.openTopic(assignment, selfIndex)
                MQProtocol.respond<MQTopicAssignment>(request, assignment)
            case MQPayloadKind.GroupMeta =>
                let meta = MQProtocol.asPayload<MQSubscribeGroupMeta>(request).getOrThrow {
                    MQServiceException(MQErrorCode.INTERNAL, "cannot decode MQSubscribeGroupMeta")
                }
                if (!MQTopic.isValid(meta.topic)) {
                    return MQProtocol.fail(request, MQErrorCode.INVALID_TOPIC,
                        "invalid topic '${meta.topic}'")
                }
                if (!MQGroup.isValid(meta.subscribeGroup)) {
                    return MQProtocol.fail(request, MQErrorCode.INVALID_GROUP,
                        "invalid subscribe group '${meta.subscribeGroup}'")
                }
                syncer.registerGroup(meta)
                MQProtocol.respond<MQResult>(request, MQResult(0, "ok"))
            case MQPayloadKind.Internal => onInternal(request)
            case _ =>
                log.warn("REGISTER with unexpected payload")
                MQProtocol.fail(request, MQErrorCode.INTERNAL, "unexpected REGISTER payload")
        }
    }

    /** 内部消息：请求快照 / 主题变更 / 组变更 / 删除 / 指标查询。 */
    private func onInternal(request: Message): Message {
        let envelope = MQProtocol.asInternal(request).getOrThrow {
            MQServiceException(MQErrorCode.INTERNAL, "cannot decode MQInternalMessage")
        }
        if (envelope.kind == MQInternalKind.STATS) {
            let topic = MQProtocol.decodePayload<String>(envelope.payload).getOrThrow {
                MQServiceException(MQErrorCode.INTERNAL, "cannot decode stats topic")
            }
            let localTopic: String @ local! = String(topic) @ local!
            statsGroupsEnter(store)
            let text: String @ local! = try {
                consume.stats(localTopic, selfIndex, statsGroupNames)
            } finally {
                statsGroupsLeave()
            }
            return MQProtocol.respond<String>(request, String(text))
        }
        if (envelope.kind == CLUSTER_INTERNAL_KIND) {
            match (cluster) {
                case Some(coordinator) =>
                    match (coordinator.onClusterRequest(request)) {
                        case Some(reply) => return reply
                        case None =>
                            return MQProtocol.fail(request, MQErrorCode.INTERNAL,
                                "cluster handler returned no response")
                    }
                case None =>
                    return MQProtocol.fail(request, MQErrorCode.INTERNAL, "cluster coordinator is not configured")
            }
        }
        if (envelope.kind != MQInternalKind.META_SYNC) {
            return MQProtocol.fail(request, MQErrorCode.INTERNAL, "unsupported internal kind '${envelope.kind}'")
        }
        // 子载荷类型由编码时的类型 murmur 决定，逐个尝试即可精确分派
        if (MQProtocol.decodePayload<MQMetaSyncRequest>(envelope.payload).isSome()) {
            return MQProtocol.respond<MQMetaSnapshot>(request, syncer.snapshotFor())
        }
        if (let Some(assignment) <- MQProtocol.decodePayload<MQTopicAssignment>(envelope.payload)) {
            let result = syncer.applyRemote(assignment)
            if (result == MetaApplyResult.Applied) {
                queues.openTopic(assignment, selfIndex)
            }
            return MQProtocol.respond<MQResult>(request, MQResult(0, "ok"))
        }
        if (let Some(meta) <- MQProtocol.decodePayload<MQSubscribeGroupMeta>(envelope.payload)) {
            syncer.applyRemoteGroup(meta)
            return MQProtocol.respond<MQResult>(request, MQResult(0, "ok"))
        }
        if (let Some(tombstone) <- MQProtocol.decodePayload<MQMetaTombstone>(envelope.payload)) {
            syncer.applyRemoteTombstone(tombstone)
            return MQProtocol.respond<MQResult>(request, MQResult(0, "ok"))
        }
        if (let Some(payload) <- MQProtocol.decodePayload<MQDeregisterPayload>(envelope.payload)) {
            if (payload.kindOf() == DeregisterKind.Unknown) {
                return MQProtocol.fail(request, MQErrorCode.INTERNAL, "invalid deregister kind")
            }
            syncer.applyRemoteDelete(payload)
            cleanupAfterDelete(payload)
            return MQProtocol.respond<MQResult>(request, MQResult(0, "ok"))
        }
        MQProtocol.fail(request, MQErrorCode.INTERNAL, "unrecognized metaSync payload")
    }

    private func onDeregister(request: Message): Message {
        // 墓碑/旧版删除广播走 `DEREGISTER` + 内部信封（MQProtocol.metaSync 重载），
        // 必须先按内部消息分派，否则会被当成普通注销载荷解码失败（A25）。
        if (MQProtocol.kindOf(request) == MQPayloadKind.Internal) {
            return onInternal(request)
        }
        let payload = MQProtocol.asPayload<MQDeregisterPayload>(request).getOrThrow {
            MQServiceException(MQErrorCode.INTERNAL, "cannot decode MQDeregisterPayload")
        }
        // kind 是封闭枚举：拼错/大小写变体/空串一律拒绝，绝不落到「删除订阅组」分支（A10）
        match (payload.kindOf()) {
            case DeregisterKind.Topic =>
                if (!MQTopic.isValid(payload.topic)) {
                    return MQProtocol.fail(request, MQErrorCode.INVALID_TOPIC, "invalid topic '${payload.topic}'")
                }
            case DeregisterKind.Group =>
                if (!MQGroup.isValid(payload.subscribeGroup)) {
                    return MQProtocol.fail(request, MQErrorCode.INVALID_GROUP,
                        "invalid subscribe group '${payload.subscribeGroup}'")
                }
            case DeregisterKind.Unknown =>
                return MQProtocol.fail(request, MQErrorCode.INTERNAL, "invalid deregister kind")
        }
        syncer.deregister(payload)
        cleanupAfterDelete(payload)
        MQProtocol.respond<MQResult>(request, MQResult(0, "ok"))
    }

    /**
     * 删除生效后的本机清理：队列目录、组游标、订阅、指标计数器。
     *
     * 直连注销路径由本类调用；peer 收到的墓碑由 `MetaSyncer.onDeleted` 回调到这里（A25）。
     */
    protected func cleanupAfterDelete(payload: MQDeregisterPayload): Unit {
        if (payload.kindOf() == DeregisterKind.Topic) {
            queues.closeTopic(payload.topic, deleteFiles: true)
            consume.removeTopic(payload.topic)
            subscribers.removeByTopic(payload.topic)
            cursors.removeAllOf(payload.topic)
        } else if (payload.kindOf() == DeregisterKind.Group) {
            consume.removeGroup(payload.topic, payload.subscribeGroup)
            subscribers.removeByGroup(payload.topic, payload.subscribeGroup)
            cursors.removeGroup(payload.topic, payload.subscribeGroup)
        }
    }

    private func onPublish(request: Message): Message {
        // 备份推送只落副本，不进入本队列
        if (let Some(internal) <- MQProtocol.asInternal(request)) {
            if (internal.kind == MQInternalKind.BACKUP) {
                let payload = MQProtocol.decodePayload<MQBackupPayload>(internal.payload).getOrThrow {
                    MQServiceException(MQErrorCode.INTERNAL, "cannot decode MQBackupPayload")
                }
                // 先落记录，再落位点：位点只进不退，重复批次不会回退恢复点（A26）
                for (i in 0..payload.records.size) {
                    backupStore.append(payload.ownerIndex, payload.topic, payload.queueIndex,
                        payload.records[i].copyBytes())
                }
                if (payload.records.size != payload.states.size) {
                    log.warn("backup batch of ${payload.topic}/${payload.queueIndex} has " +
                        "${payload.records.size} records but ${payload.states.size} states, cursors are skipped")
                } else {
                    for (cursor in payload.cursors) {
                        backupStore.saveCursor(payload.ownerIndex, payload.topic, payload.queueIndex,
                            cursor.group, LogPosition(cursor.segmentedIndex, cursor.segmentedOffset))
                    }
                }
                return MQProtocol.respond<MQResult>(request, MQResult(0, "ok"))
            }
            return MQProtocol.fail(request, MQErrorCode.INTERNAL, "unsupported internal kind '${internal.kind}'")
        }
        let record = MQProtocol.asRecord(request).getOrThrow {
            MQServiceException(MQErrorCode.INTERNAL, "publish payload is not a record")
        }
        let topic = MQMessageRecord.topic(record).getOrThrow {
            MQServiceException(MQErrorCode.INTERNAL, "cannot decode record topic")
        }
        if (store.topicOf(topic).isNone()) {
            return MQProtocol.fail(request, MQErrorCode.TOPIC_NOT_EXIST, "topic '${topic}' does not exist")
        }
        // 有非空 filter 的活跃订阅时，BODY 必须可评估；否则发布即会静默丢消息，直接拒绝且不落盘
        if (!bodyIsEvaluable(topic, record)) {
            return MQProtocol.fail(request, MQErrorCode.FILTER_UNSUPPORTED_BODY,
                MQErrorCode.messageOf(MQErrorCode.FILTER_UNSUPPORTED_BODY))
        }
        match (queues.pickQueue(topic)) {
            case None => MQProtocol.fail(request, MQErrorCode.NOT_OWNER, "this node owns no queue of '${topic}'")
            case Some((queueIndex, log)) =>
                let position = log.append(record)
                backup.record(topic, queueIndex, position, record)
                MQProtocol.respond<MQResult>(request, MQResult(0, "ok"))
        }
    }

    /**
     * 该主题下是否有活跃订阅的非空 filter 无法评估这条记录的 BODY。
     *
     * 空 filter 不需要服务端解码 BODY；只有「filter 非空 + BODY 解不出」才是无法评估。
     * 返回 `false` 时发布必须失败且不落盘。
     */
    private func bodyIsEvaluable(topic: String, record: Array<Byte>): Bool {
        for (info in subscribers.byTopicOf(topic)) {
            if (info.filter.path.isEmpty()) {
                continue
            }
            match (MQMatcher.matches(info.view(), record)) {
                case Unsupported => return false
                case _ => ()
            }
        }
        true
    }

    private func onSubscribe(buffer: SocketBuffer, request: Message): Message {
        let payload = MQProtocol.asPayload<MQSubscribePayload>(request).getOrThrow {
            MQServiceException(MQErrorCode.INTERNAL, "cannot decode MQSubscribePayload")
        }
        if (!MQTopic.isValid(payload.topic)) {
            return MQProtocol.fail(request, MQErrorCode.INVALID_TOPIC, "invalid topic '${payload.topic}'")
        }
        if (!MQGroup.isValid(payload.subscribeGroup)) {
            return MQProtocol.fail(request, MQErrorCode.INVALID_GROUP,
                "invalid subscribe group '${payload.subscribeGroup}'")
        }
        if (!MQTags.isValid(payload.tags)) {
            log.warn("SUBSCRIBE with invalid tags for topic '${payload.topic}'")
            return MQProtocol.fail(request, MQErrorCode.INVALID_TAGS, "invalid tags")
        }
        if (store.topicOf(payload.topic).isNone()) {
            return MQProtocol.fail(request, MQErrorCode.TOPIC_NOT_EXIST,
                "topic '${payload.topic}' does not exist")
        }
        if (!store.groupExists(payload.topic, payload.subscribeGroup)) {
            return MQProtocol.fail(request, MQErrorCode.GROUP_NOT_EXIST,
                "subscribe group '${payload.subscribeGroup}' does not exist")
        }
        if (queues.localQueues(payload.topic).size == 0) {
            return MQProtocol.fail(request, MQErrorCode.NOT_OWNER,
                "this node owns no queue of '${payload.topic}'")
        }
        let info = MQSubscriptionInfo(payload.subscribedId, payload.topic, payload.subscribeGroup, payload.tags,
            MQFilter.compile(payload.filter), payload.autoAck, buffer)
        subscribers.register(info)
        MQProtocol.respond<MQResult>(request, MQResult(0, "ok"))
    }

    private func onUnsubscribe(request: Message): Message {
        let payload = MQProtocol.asPayload<MQUnsubscribePayload>(request).getOrThrow {
            MQServiceException(MQErrorCode.INTERNAL, "cannot decode MQUnsubscribePayload")
        }
        match (subscribers.of(payload.subscribedId)) {
            case None =>
                MQProtocol.fail(request, MQErrorCode.SUBSCRIBE_NOT_EXIST,
                    "subscription '${payload.subscribedId}' does not exist")
            case Some(info) =>
                consume.releaseSubscription(info)
                subscribers.unregister(payload.subscribedId)
                MQProtocol.respond<MQResult>(request, MQResult(0, "ok"))
        }
    }

    private func onConsume(request: Message): Message {
        let payload = MQProtocol.asPayload<MQConsumePayload>(request).getOrThrow {
            MQServiceException(MQErrorCode.INTERNAL, "cannot decode MQConsumePayload")
        }
        let info = match (subscribers.of(payload.subscribedId)) {
            case Some(value) => value
            case None => return MQProtocol.fail(request, MQErrorCode.SUBSCRIBE_NOT_EXIST,
                "subscription '${payload.subscribedId}' does not exist")
        }
        match (consume.consume(info)) {
            case Some(result) => MQProtocol.respond<MQConsumeResult>(request, result)
            case None => MQProtocol.respond<MQConsumeResult>(request, MQConsumeResult())
        }
    }

    private func onAck(request: Message): Message {
        let payload = MQProtocol.asPayload<MQAckPayload>(request).getOrThrow {
            MQServiceException(MQErrorCode.INTERNAL, "cannot decode MQAckPayload")
        }
        let info = match (subscribers.of(payload.subscribedId)) {
            case Some(value) => value
            case None => return MQProtocol.fail(request, MQErrorCode.SUBSCRIBE_NOT_EXIST,
                "subscription '${payload.subscribedId}' does not exist")
        }
        let result = consume.ack(info, payload)
        MQProtocol.respond<MQResult>(request, result)
    }
}
