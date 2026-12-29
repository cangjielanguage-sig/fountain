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
package fountain::f_redis.facade

import std.collection.ArrayList
import std.sync.AtomicBool
import std.time.*
import fountain::f_log.*
import fountain::f_redis.cluster.ClusterClient
import fountain::f_redis.command.Command
import fountain::f_redis.config.{BlockingPoolOptions, EndpointConfig, RedisConfig}
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.resp.{Subscription, MultiSubscription}
import fountain::f_redis.pool.{BroadcastResult, ClientPool, MasterSlavePool, MultiMasterSlavePool, MultiPool}
import fountain::f_redis.sentinel.{SentinelClient, StaticSentinelClient}

/**
 * 一组主从拓扑：一个主节点 + 若干从节点。
 *
 * 值对象（只读字段），用于静态拓扑入口：
 * - `Redis.cluster(shards: Array<MasterSlaves>)`：只取各分片的**主节点**作种子，槽表仍由 `CLUSTER SLOTS` 获取；
 * - `Redis.multiMasterSlave(shards: Array<MasterSlaves>)`：每个分片建一个 `MasterSlavePool`。
 */
public class MasterSlaves {
    public let master: EndpointConfig
    private let replicaList: ArrayList<EndpointConfig>

    /** 从节点列表的防御性副本：外部对返回值增删改不会影响本对象（值语义）。 */
    public prop replicas: ArrayList<EndpointConfig> {
        get() {
            let out = ArrayList<EndpointConfig>()
            for (r in replicaList) {
                out.add(r)
            }
            return out
        }
    }

    public init(master: EndpointConfig, replicas!: Array<EndpointConfig> = []) {
        this.master = master
        this.replicaList = ArrayList<EndpointConfig>()
        for (r in replicas) {
            this.replicaList.add(r)
        }
    }
}

/** 单主拓扑忽略 `kickUnavailable` 时全局只提示一次，避免每次构造刷屏。 */
private let kickIgnoredNotified = AtomicBool(false)
private let facadeLog = LoggerFactory.getLogger('fountain::f_redis.facade')

private func notifyKickIgnoredOnce(): Unit {
    if (kickIgnoredNotified.compareAndSwap(false, true)) {
        facadeLog.warn{"[f_redis] kickUnavailable 仅在多主拓扑生效，单主/集群拓扑忽略"}
    }
}

/**
 * 统一入口：所有拓扑返回同一个 `Command` 接口，调用方按 599 条命令直接使用，
 * 不需要知道底层是 `ClientPool` / `MasterSlavePool` / `MultiPool` / `MultiMasterSlavePool` /
 * `ClusterClient` / `SentinelClient` 中的哪一种。
 *
 * 所有工厂统一承载池参数（容量/借出超时/检查开关/命令超时）并原样下传；
 * 不缓存、不复用实例：每次调用都创建新对象（连接池随对象生命周期）。
 * 调用方负责 `close()`。
 */
public class Redis {
    /** 单节点：一个 `ClientPool`。 */
    public static func single(config: EndpointConfig, initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                              borrowTimeout!: Duration = Duration.Max,
                              commandTimeout!: ?Duration = Some(30 * Duration.second),
                              checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                              checkOnReturning!: Bool = false,
                              kickUnavailable!: Bool = false,
                              blocking!: ?BlockingPoolOptions = None): Command {
        if (kickUnavailable) {
            notifyKickIgnoredOnce()
        }
        return ClientPool.regular(config, initSize: initSize, minSize: minSize, maxSize: maxSize,
                                  borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                                  checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                  checkOnReturning: checkOnReturning, blocking: blocking)
    }

    /** 一主多从（或一主无从）：一个 `MasterSlavePool`；只为主节点建池。 */
    public static func masterSlave(master: EndpointConfig, replicas!: Array<EndpointConfig> = [],
                                   initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                                   borrowTimeout!: Duration = Duration.Max,
                                   commandTimeout!: ?Duration = Some(30 * Duration.second),
                                   checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                                   checkOnReturning!: Bool = false,
                                   kickUnavailable!: Bool = false,
                                   blocking!: ?BlockingPoolOptions = None): Command {
        if (kickUnavailable) {
            notifyKickIgnoredOnce()
        }
        return MasterSlavePool(master, replicas, initSize: initSize, minSize: minSize, maxSize: maxSize,
                               borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                               checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                               checkOnReturning: checkOnReturning, blocking: blocking)
    }

    /** 多主（无主从）：按键哈希分片到 `ClientPool`。 */
    public static func multi(nodes: Array<EndpointConfig>, initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                             borrowTimeout!: Duration = Duration.Max,
                             commandTimeout!: ?Duration = Some(30 * Duration.second),
                             checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                             checkOnReturning!: Bool = false,
                             kickUnavailable!: Bool = false,
                             blocking!: ?BlockingPoolOptions = None): Command {
        let cfgs = ArrayList<EndpointConfig>()
        for (n in nodes) {
            cfgs.add(n)
        }
        return MultiPool(cfgs, initSize: initSize, minSize: minSize, maxSize: maxSize,
                         borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                         checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                         checkOnReturning: checkOnReturning, kickUnavailable: kickUnavailable,
                         blocking: blocking)
    }

    /** 多主多从：按键哈希分片到 `MasterSlavePool`。 */
    public static func multiMasterSlave(shards: Array<MasterSlaves>, initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                                        borrowTimeout!: Duration = Duration.Max,
                                        commandTimeout!: ?Duration = Some(30 * Duration.second),
                                        checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                                        checkOnReturning!: Bool = false,
                                        kickUnavailable!: Bool = false,
                                        blocking!: ?BlockingPoolOptions = None): Command {
        let tuples = ArrayList<(EndpointConfig, Array<EndpointConfig>)>()
        for (s in shards) {
            tuples.add((s.master, s.replicas.toArray()))
        }
        return MultiMasterSlavePool(tuples.toArray(), initSize: initSize, minSize: minSize, maxSize: maxSize,
                                    borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                                    checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                    checkOnReturning: checkOnReturning, kickUnavailable: kickUnavailable,
                                    blocking: blocking)
    }

    /** 单节点订阅句柄：独立连接、不入池（订阅命令不进 `Command` 接口）。 */
    public static func subscription(config: EndpointConfig): Subscription {
        return Subscription(config)
    }

    /** 多节点订阅句柄：每个节点一条独立订阅连接，合并为单一消息流；任一断开整体关闭。 */
    public static func multiSubscription(nodes: Array<EndpointConfig>): MultiSubscription {
        return MultiSubscription(nodes)
    }

    public static func sentinel(sentinel: EndpointConfig, masterName: String,
                                commandTimeout!: ?Duration = Some(30 * Duration.second),
                                kickUnavailable!: Bool = false,
                                periodicRefreshInterval!: Duration = 30 * Duration.second,
                                debounceWindow!: Duration = 1 * Duration.second,
                                initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                                borrowTimeout!: Duration = Duration.Max,
                                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                                checkOnReturning!: Bool = false,
                                blocking!: ?BlockingPoolOptions = None): SentinelClient {
        if (kickUnavailable) {
            notifyKickIgnoredOnce()
        }
        return SentinelClient(sentinel, masterName, timeout: commandTimeout, kickUnavailable: kickUnavailable,
                              debounceWindow: debounceWindow,
                              periodicRefreshInterval: periodicRefreshInterval,
                              initSize: initSize, minSize: minSize, maxSize: maxSize,
                              borrowTimeout: borrowTimeout, checkOnCreation: checkOnCreation,
                              checkOnBorrowing: checkOnBorrowing, checkOnReturning: checkOnReturning,
                              blocking: blocking)
    }

    /** 多 Sentinel 地址的哨兵入口：内部构造时探活并支持控制连接自动轮转。 */
    public static func sentinel(sentinels: Array<EndpointConfig>, masterName: String,
                                commandTimeout!: ?Duration = Some(30 * Duration.second),
                                kickUnavailable!: Bool = false,
                                periodicRefreshInterval!: Duration = 30 * Duration.second,
                                debounceWindow!: Duration = 1 * Duration.second,
                                initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                                borrowTimeout!: Duration = Duration.Max,
                                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                                checkOnReturning!: Bool = false,
                                blocking!: ?BlockingPoolOptions = None): SentinelClient {
        if (kickUnavailable) {
            notifyKickIgnoredOnce()
        }
        return SentinelClient(sentinels, masterName, timeout: commandTimeout, kickUnavailable: kickUnavailable,
                              debounceWindow: debounceWindow,
                              periodicRefreshInterval: periodicRefreshInterval,
                              initSize: initSize, minSize: minSize, maxSize: maxSize,
                              borrowTimeout: borrowTimeout, checkOnCreation: checkOnCreation,
                              checkOnBorrowing: checkOnBorrowing, checkOnReturning: checkOnReturning,
                              blocking: blocking)
    }

    /** 多 masterName 哨兵入口：按 Sentinel 上报的多个 master 建多主/多主多从拓扑。 */
    public static func sentinel(sentinels: Array<EndpointConfig>, masterNames: Array<String>,
                                commandTimeout!: ?Duration = Some(30 * Duration.second),
                                kickUnavailable!: Bool = false,
                                periodicRefreshInterval!: Duration = 30 * Duration.second,
                                debounceWindow!: Duration = 1 * Duration.second,
                                initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                                borrowTimeout!: Duration = Duration.Max,
                                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                                checkOnReturning!: Bool = false,
                                blocking!: ?BlockingPoolOptions = None): SentinelClient {
        if (kickUnavailable && masterNames.size <= 1) {
            notifyKickIgnoredOnce()
        }
        return SentinelClient(sentinels, masterNames, timeout: commandTimeout, kickUnavailable: kickUnavailable,
                              debounceWindow: debounceWindow,
                              periodicRefreshInterval: periodicRefreshInterval,
                              initSize: initSize, minSize: minSize, maxSize: maxSize,
                              borrowTimeout: borrowTimeout, checkOnCreation: checkOnCreation,
                              checkOnBorrowing: checkOnBorrowing, checkOnReturning: checkOnReturning,
                              blocking: blocking)
    }

    /**
     * 静态拓扑哨兵：按调用方给出的 MasterSlaves 直接建池，**不建 Sentinel 控制连接**、不做拓扑发现。
     * 1 主无从 → ClientPool；1 主多从 → MasterSlavePool；多主无从 → MultiPool；多主多从 → MultiMasterSlavePool。
     */
    public static func sentinel(shards: Array<MasterSlaves>,
                                commandTimeout!: ?Duration = Some(30 * Duration.second),
                                kickUnavailable!: Bool = false,
                                initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                                borrowTimeout!: Duration = Duration.Max,
                                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                                checkOnReturning!: Bool = false,
                                blocking!: ?BlockingPoolOptions = None): StaticSentinelClient {
        if (shards.size == 0) {
            throw RedisErrorException("static sentinel topology requires at least one shard")
        }
        if (shards.size == 1) {
            if (kickUnavailable) {
                notifyKickIgnoredOnce()
            }
            let s = shards[0]
            if (s.replicas.size == 0) {
                return StaticSentinelClient(ClientPool.regular(s.master, initSize: initSize, minSize: minSize,
                                                               maxSize: maxSize, borrowTimeout: borrowTimeout,
                                                               commandTimeout: commandTimeout,
                                                               checkOnCreation: checkOnCreation,
                                                               checkOnBorrowing: checkOnBorrowing,
                                                               checkOnReturning: checkOnReturning,
                                                               blocking: blocking))
            }
            return StaticSentinelClient(MasterSlavePool(s.master, s.replicas.toArray(),
                                                        initSize: initSize, minSize: minSize,
                                                        maxSize: maxSize, borrowTimeout: borrowTimeout,
                                                        commandTimeout: commandTimeout,
                                                        checkOnCreation: checkOnCreation,
                                                        checkOnBorrowing: checkOnBorrowing,
                                                        checkOnReturning: checkOnReturning,
                                                        blocking: blocking))
        }
        var hasReplica = false
        for (s in shards) {
            if (s.replicas.size > 0) {
                hasReplica = true
                break
            }
        }
        if (!hasReplica) {
            let cfgs = ArrayList<EndpointConfig>()
            for (s in shards) {
                cfgs.add(s.master)
            }
            return StaticSentinelClient(MultiPool(cfgs, initSize: initSize, minSize: minSize, maxSize: maxSize,
                                                  borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                                                  checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                                  checkOnReturning: checkOnReturning,
                                                  kickUnavailable: kickUnavailable, blocking: blocking))
        }
        let tuples = ArrayList<(EndpointConfig, Array<EndpointConfig>)>()
        for (s in shards) {
            tuples.add((s.master, s.replicas.toArray()))
        }
        return StaticSentinelClient(MultiMasterSlavePool(tuples.toArray(), initSize: initSize,
                                                         minSize: minSize, maxSize: maxSize,
                                                         borrowTimeout: borrowTimeout,
                                                         commandTimeout: commandTimeout,
                                                         checkOnCreation: checkOnCreation,
                                                         checkOnBorrowing: checkOnBorrowing,
                                                         checkOnReturning: checkOnReturning,
                                                         kickUnavailable: kickUnavailable,
                                                         blocking: blocking))
    }

    /** 多节点无键命令广播（跨拓扑统一入口）：支持 MultiPool / MultiMasterSlavePool / SentinelClient / ClusterClient。 */
    public static func broadcast(client: Command, command: String, args: Array<String>,
                                 allowPartial!: Bool = false): BroadcastResult {
        if (let w: StaticSentinelClient <- client) {
            return Redis.broadcast(w.innerCommand(), command, args, allowPartial: allowPartial)
        }
        if (let mp: MultiPool <- client) {
            return mp.broadcast(command, args, allowPartial: allowPartial)
        }
        if (let mms: MultiMasterSlavePool <- client) {
            return mms.broadcast(command, args, allowPartial: allowPartial)
        }
        if (let sc: SentinelClient <- client) {
            return sc.broadcast(command, args, allowPartial: allowPartial)
        }
        if (let cc: ClusterClient <- client) {
            return cc.broadcast(command, args, allowPartial: allowPartial)
        }
        throw RedisErrorException("broadcast requires a multi-node pool, sentinel or cluster client")
    }

    /** 静态种子集群：槽表仍由 `CLUSTER SLOTS` 获取。 */
    public static func cluster(seeds: Array<EndpointConfig>,
                               commandTimeout!: ?Duration = Some(30 * Duration.second),
                               kickUnavailable!: Bool = false,
                               periodicRefreshInterval!: ?Duration = Some(60 * Duration.second),
                               initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                               borrowTimeout!: Duration = Duration.Max,
                               checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                               checkOnReturning!: Bool = false,
                               blocking!: ?BlockingPoolOptions = None): Command {
        if (kickUnavailable) {
            notifyKickIgnoredOnce()
        }
        return ClusterClient(seeds, commandTimeout: commandTimeout,
                             refreshInterval: periodicRefreshInterval,
                             initSize: initSize, minSize: minSize, maxSize: maxSize,
                             borrowTimeout: borrowTimeout, checkOnCreation: checkOnCreation,
                             checkOnBorrowing: checkOnBorrowing, checkOnReturning: checkOnReturning,
                             blocking: blocking)
    }

    /** 静态拓扑集群：取 `MasterSlaves` 的主节点作种子（理由同上，槽表以 `CLUSTER SLOTS` 为准）。 */
    public static func cluster(shards: Array<MasterSlaves>,
                               commandTimeout!: ?Duration = Some(30 * Duration.second),
                               kickUnavailable!: Bool = false,
                               periodicRefreshInterval!: ?Duration = Some(60 * Duration.second),
                               initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                               borrowTimeout!: Duration = Duration.Max,
                               checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                               checkOnReturning!: Bool = false,
                               blocking!: ?BlockingPoolOptions = None): Command {
        if (kickUnavailable) {
            notifyKickIgnoredOnce()
        }
        let seeds = ArrayList<EndpointConfig>()
        for (s in shards) {
            seeds.add(s.master)
        }
        return ClusterClient(seeds.toArray(), commandTimeout: commandTimeout,
                             refreshInterval: periodicRefreshInterval,
                             initSize: initSize, minSize: minSize, maxSize: maxSize,
                             borrowTimeout: borrowTimeout, checkOnCreation: checkOnCreation,
                             checkOnBorrowing: checkOnBorrowing, checkOnReturning: checkOnReturning,
                             blocking: blocking)
    }

    /**
     * 配置驱动的一步式入口：每次访问实时读取 `RedisConfig`、构造 `EndpointConfig` 与池选项，
     * 按 `redisMode` 返回 `single` / `multi` / `sentinel` / `cluster` 对应拓扑的新客户端，不缓存实例或配置。
     */
    public static prop command: Command {
        get() {
            let hosts = RedisConfig.hosts
            let user = RedisConfig.user
            let auth = RedisConfig.auth
            let db = RedisConfig.db
            let clientName = RedisConfig.clientName
            let connectTimeout = RedisConfig.connectTimeout
            let endpoints = ArrayList<EndpointConfig>()
            for ((host, port) in hosts) {
                endpoints.add(EndpointConfig(host, port, user: user, password: auth, db: db,
                                             clientName: clientName, connectTimeout: connectTimeout))
            }
            let regularInitSize = RedisConfig.regularInitSize
            let regularMinSize = RedisConfig.regularMinSize
            let regularMaxSize = RedisConfig.regularMaxSize
            let regularBorrowTimeout = RedisConfig.regularBorrowTimeout
            let regularCommandTimeout = RedisConfig.regularCommandTimeout
            let regularCheckOnCreation = RedisConfig.regularCheckOnCreation
            let regularCheckOnBorrowing = RedisConfig.regularCheckOnBorrowing
            let regularCheckOnReturning = RedisConfig.regularCheckOnReturning
            let blockingOptions = BlockingPoolOptions(
                initSize: RedisConfig.blockingInitSize,
                minSize: RedisConfig.blockingMinSize,
                maxSize: RedisConfig.blockingMaxSize,
                borrowTimeout: RedisConfig.blockingBorrowTimeout,
                commandTimeout: RedisConfig.blockingCommandTimeout,
                checkOnCreation: RedisConfig.blockingCheckOnCreation,
                checkOnBorrowing: RedisConfig.blockingCheckOnBorrowing,
                checkOnReturning: RedisConfig.blockingCheckOnReturning)
            let kickUnavailable = RedisConfig.kickUnavailable
            let mode = RedisConfig.mode
            let configuredMasterName = RedisConfig.masterName
            return match (mode) {
                case "single" => single(endpoints[0], initSize: regularInitSize, minSize: regularMinSize,
                                        maxSize: regularMaxSize, borrowTimeout: regularBorrowTimeout,
                                        commandTimeout: regularCommandTimeout,
                                        checkOnCreation: regularCheckOnCreation,
                                        checkOnBorrowing: regularCheckOnBorrowing,
                                        checkOnReturning: regularCheckOnReturning,
                                        kickUnavailable: kickUnavailable, blocking: blockingOptions)
                case "multi" => multi(endpoints.toArray(), initSize: regularInitSize, minSize: regularMinSize,
                                      maxSize: regularMaxSize, borrowTimeout: regularBorrowTimeout,
                                      commandTimeout: regularCommandTimeout,
                                      checkOnCreation: regularCheckOnCreation,
                                      checkOnBorrowing: regularCheckOnBorrowing,
                                      checkOnReturning: regularCheckOnReturning,
                                      kickUnavailable: kickUnavailable, blocking: blockingOptions)
                case "sentinel" => match (configuredMasterName) {
                    case Some(masterName) =>
                        sentinel(endpoints.toArray(), masterName,
                                 commandTimeout: regularCommandTimeout,
                                 kickUnavailable: kickUnavailable,
                                 periodicRefreshInterval: RedisConfig.periodicRefreshInterval,
                                 debounceWindow: RedisConfig.debounceWindow,
                                 initSize: regularInitSize, minSize: regularMinSize, maxSize: regularMaxSize,
                                 borrowTimeout: regularBorrowTimeout,
                                 checkOnCreation: regularCheckOnCreation,
                                 checkOnBorrowing: regularCheckOnBorrowing,
                                 checkOnReturning: regularCheckOnReturning,
                                 blocking: blockingOptions)
                    case None => throw RedisErrorException("redisMasterName is required when redisMode=sentinel")
                }
                case "cluster" => cluster(endpoints.toArray(), commandTimeout: regularCommandTimeout,
                                          kickUnavailable: kickUnavailable,
                                          periodicRefreshInterval: Some(RedisConfig.periodicRefreshInterval),
                                          initSize: regularInitSize, minSize: regularMinSize,
                                          maxSize: regularMaxSize, borrowTimeout: regularBorrowTimeout,
                                          checkOnCreation: regularCheckOnCreation,
                                          checkOnBorrowing: regularCheckOnBorrowing,
                                          checkOnReturning: regularCheckOnReturning,
                                          blocking: blockingOptions)
                case _ => throw RedisErrorException("unsupported redisMode: ${mode}")
            }
        }
    }
}
