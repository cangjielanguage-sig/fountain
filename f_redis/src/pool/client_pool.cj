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

import std.collection.ArrayList
import std.sync.*
import fountain::f_base.UnsafeData
import fountain::f_log.*
import fountain::f_pool.Pool
import fountain::f_redis.client.SingleClient
import fountain::f_redis.resp.Reply
import fountain::f_redis.config.{BlockingPoolOptions, EndpointConfig}
import fountain::f_redis.exception.{ConnectionException, PoolExhaustedException, RedisErrorException, UnavailableNodeException}
import fountain::f_redis.value.PendingReply
import fountain::f_redis.resp.{PushFrame, Resp}

/**
 * 单节点连接池：池项是 `SingleClient`（一个客户端 = 一条连接）。
 *
 * 普通池与阻塞池**必须是两个独立实例**（各自持有一份 `Pool`）——一条连接同一时刻只能跑一条命令，
 * 几次 `BLPOP` 就能把池抽干，普通命令会被堵在 `borrow()` 上。两者的差异只有两个参数，
 * 因此用两个预设工厂表达，而不是复制两个类：
 *
 * | 预设 | initSize/minSize | borrowTimeout | 用途 |
 * | --- | --- | --- | --- |
 * | [regular] | 5 / 5 | `Duration.Max` | 常规命令，允许在池口排队 |
 * | [blocking] | 0 / 0 | `100 ms` | `BLPOP` 等阻塞命令，借不到快速失败（留出建连+握手余量） |
 *
 * 检查开关按连接池职责区分（connection-pooling 规格）：`checkOnCreation = false`（新建即已握手）、
 * `checkOnBorrowing = true`（借出时 `PING`）；归还检查普通池默认 `false`（省一次 RTT）、
 * 阻塞池默认 `true`（阻塞连接最易被服务端 timeout 掐断，归还前 `PING` 判活）。
 */
protected class PushState {
    let mutex = Mutex()
    var handler: ?(PushFrame) -> Unit = None
    private let dropped = AtomicInt64(0)

    init() {}

    func setHandler(handler: (PushFrame) -> Unit): Unit {
        synchronized(mutex) {
            this.handler = Some(handler)
        }
    }

    /** 所有池化连接共用的推送出口：有回调则转发，无回调则丢弃并累计。 */
    func emit(frame: PushFrame): Unit {
        var h: ?(PushFrame) -> Unit = None
        synchronized(mutex) {
            h = handler
        }
        match (h) {
            case Some(fn) => fn(frame)
            case None => dropped.fetchAdd(1)
        }
    }

    func droppedCount(): Int64 {
        return dropped.load()
    }
}

public class ClientPool <: UnavailableSwitch {
    private static let log = LoggerFactory.getLogger('fountain::f_redis.pool')
    private static let DEL_KEYS_BATCH_SIZE: Int64 = 1000
    private let pool: Pool<SingleClient>
    private let borrowTimeout: Duration
    private let endpoint: String
    private let config: EndpointConfig
    private let commandTimeout: ?Duration
    private let blockingOptions: BlockingPoolOptions
    /** 阻塞池**懒创建**：只有真的调用阻塞命令时才建，避免每个节点常驻一个空池。 */
    private var blocking: ?Pool<SingleClient> = None
    private let blockingMutex = Mutex()
    private let blockingReady = AtomicBool(false)
    private let closed = AtomicBool(false)
    private let closeMutex = Mutex()
    private let pushState: PushState
    /** 手动节点不可用标记（静态哨兵单主拓扑的手动主开关）：置位后借出/阻塞借出均抛 UnavailableNodeException。 */
    private let primaryDown = AtomicBool(false)

    private init(config: EndpointConfig, initSize: Int64, minSize: Int64, maxSize: Int64,
                 borrowTimeout: Duration, commandTimeout: ?Duration,
                 checkOnCreation: Bool, checkOnBorrowing: Bool, checkOnReturning: Bool,
                 pushState: PushState, blocking: BlockingPoolOptions) {
        this.endpoint = config.peer()
        this.borrowTimeout = borrowTimeout
        this.config = config
        this.commandTimeout = commandTimeout
        this.blockingOptions = blocking
        this.pushState = pushState
        let cfg = config
        let st = pushState
        let maxWait = if (borrowTimeout == Duration.Max) { 30 * Duration.second } else { borrowTimeout }
        this.pool = Pool<SingleClient>.builder()
            .setInitSize(initSize)
            .setMinSize(minSize)
            .setMaxSize(maxSize)
            .setCheckOnCreation(checkOnCreation)
            .setCheckOnBorrowing(checkOnBorrowing)
            .setCheckOnReturning(checkOnReturning)
            .setChecker({ c: SingleClient => c.isAlive() })
            .setCreator({ =>
                let c = SingleClient(Resp(cfg), timeout: commandTimeout)
                c.onPush({ f: PushFrame => st.emit(f) })
                c
            })
            .setDestroier({ c: SingleClient =>
                c.close()
            })
            .setCheckInterval(100 * Duration.millisecond)
            .setMaxWaiting(maxWait)
            .build()
        log.debug{"client pool created for ${this.endpoint} (init=${initSize}, min=${minSize}, max=${maxSize})"}
    }

    /** 普通池：预热 5 条、允许排队等待。 */
    public static func regular(config: EndpointConfig, initSize!: Int64 = 5, minSize!: Int64 = 5,
                       maxSize!: Int64 = 64, borrowTimeout!: Duration = Duration.Max,
                       commandTimeout!: ?Duration = None, checkOnCreation!: Bool = false,
                       checkOnBorrowing!: Bool = true, checkOnReturning!: Bool = false,
                       blocking!: ?BlockingPoolOptions = None): ClientPool {
        let blockingOptions = match (blocking) {
            case Some(options) => options
            case None => BlockingPoolOptions()
        }
        return ClientPool(config, initSize, minSize, maxSize, borrowTimeout, commandTimeout,
                          checkOnCreation, checkOnBorrowing, checkOnReturning, PushState(),
                          blockingOptions)
    }

    /**
     * 取阻塞池（双重检查锁）：先原子读标志快路径，未就绪时进锁再建一次。
     *
     * 为什么懒创建：阻塞命令是少数派（`BLPOP`/`BRPOP`/`BZPOPMIN`…），
     * 给每个节点常驻一个空池只是管理成本；首次真正用到时才建。
     */
    private func blockingPool(): Pool<SingleClient> {
        if (blockingReady.load()) {
            synchronized(blockingMutex) {
                if (blockingReady.load()) {
                    return blocking.getOrThrow()
                }
            }
        }
        synchronized(blockingMutex) {
            if (closed.load()) {
                throw ConnectionException(endpoint + " pool is closed")
            }
            if (blocking.isNone()) {
                let cfg = config
                let st = pushState
                let options = blockingOptions
                let effectiveCommandTimeout: ?Duration = match (options.commandTimeout) {
                    case Some(v) => Some(v)
                    case None => commandTimeout
                }
                let maxWait = if (options.borrowTimeout == Duration.Max) {
                    30 * Duration.second
                } else {
                    options.borrowTimeout
                }
                let bp = Pool<SingleClient>.builder()
                    .setInitSize(options.initSize)
                    .setMinSize(options.minSize)
                    .setMaxSize(options.maxSize)
                    .setCheckOnCreation(options.checkOnCreation)
                    .setCheckOnBorrowing(options.checkOnBorrowing)
                    .setCheckOnReturning(options.checkOnReturning)
                    .setChecker({ c: SingleClient => c.isAlive() })
                    .setCreator({ =>
                        let c = SingleClient(Resp(cfg), timeout: effectiveCommandTimeout)
                        c.onPush({ f: PushFrame => st.emit(f) })
                        c
                    })
                    .setDestroier({ c: SingleClient =>
                        c.close()
                    })
                    .setCheckInterval(100 * Duration.millisecond)
                    .setMaxWaiting(maxWait)
                    .build()
                if (closed.load()) {
                    bp.close()
                    throw ConnectionException(endpoint + " pool is closed")
                }
                blocking = Some(bp)
                blockingReady.store(true)
                log.debug{"blocking pool created for ${endpoint} (max=${options.maxSize}, borrowTimeout=${options.borrowTimeout})"}
            }
        }
        return blocking.getOrThrow()
    }

    /** 借一条**阻塞专用**连接：池不预热、借不到 100ms 内快速失败。 */
    public func borrowBlocking(): (String, SingleClient) {
        if (closed.load()) {
            throw ConnectionException(endpoint + " pool is closed")
        }
        if (primaryDown.load()) {
            throw UnavailableNodeException(endpoint)
        }
        let options = blockingOptions
        match (blockingPool().get(timeout: options.borrowTimeout)) {
            case Some(c) => return (endpoint, c)
            case None => throw PoolExhaustedException(
                endpoint + " blocking pool exhausted (max ${options.maxSize}, waited ${options.borrowTimeout})")
        }
    }

    public func releaseBlocking(node: String, client: SingleClient): Unit {
        if (node != endpoint) {
            client.close()
            return
        }
        blockingPool().giveBack(client)
    }

    /** 阻塞命令抛错后的归还：节点不符或连接已死则关闭；否则交还阻塞池复用。 */
    public func releaseBlockingAfterFailure(node: String, client: SingleClient): Unit {
        if (node != endpoint) {
            client.close()
            return
        }
        if (!client.isAlive()) {
            client.close()
        }
        blockingPool().giveBack(client)
    }

    /**
     * 节点可达性探测（建池前使用）：新建一条临时连接完成 TCP 建连 + 握手 + `PING` 判活后关闭。
     * 不创建任何池、不留后台创建任务；连接失败/超时/握手失败均返回 `false`。
     */
    public static func probe(config: EndpointConfig, timeout!: ?Duration = None): Bool {
        try {
            let client = SingleClient(Resp(config), timeout: timeout)
            let ok = client.isAlive()
            client.close()
            return ok
        } catch (e: Exception) {
            return false
        }
    }

    public func borrowRaw(): SingleClient {
        if (closed.load()) {
            throw ConnectionException(endpoint + " pool is closed")
        }
        if (primaryDown.load()) {
            throw UnavailableNodeException(endpoint)
        }
        match (pool.get(timeout: borrowTimeout)) {
            case Some(c) => return c
            case None => throw PoolExhaustedException(endpoint + " pool exhausted")
        }
    }

    /**
     * 逃生口：绕过 `Command` 类型化方法，直接发一条原始命令（借还/判活规则与类型化命令一致）。
     * 供尚未定型的命令或测试造数使用。
     */
    protected func rawExecuteReply(command: String, args: Array<String>): Reply {
        let client = borrowRaw()
        try {
            let r = client.rawExecuteReply(command, args)
            releaseClient(client)
            return r
        } catch (e: Exception) {
            releaseClientAfterFailure(client)
            throw e
        }
    }

    public func rawExecute(command: String, args: Array<String>): PendingReply {
        return PendingReply(rawExecuteReply(command, args))
    }

    protected func rawExecuteBytesReply(command: String, args: Array<Array<Byte>>): Reply {
        let client = borrowRaw()
        try {
            let r = client.rawExecuteBytesReply(command, args)
            releaseClient(client)
            return r
        } catch (e: Exception) {
            releaseClientAfterFailure(client)
            throw e
        }
    }

    /** 二进制安全逃生口：参数按原始字节编码发送（含 0x00/0xFF 等非 UTF-8 字节时保持原样）。 */
    public func rawExecuteBytes(command: String, args: Array<Array<Byte>>): PendingReply {
        return PendingReply(rawExecuteBytesReply(command, args))
    }

    public func borrow(): (String, SingleClient) {
        return (endpoint, borrowRaw())
    }

    public func release(node: String, client: SingleClient): Unit {
        if (node != endpoint) {
            // 节点不符：不能把别的节点的连接塞进本池
            client.close()
            return
        }
        releaseClient(client)
    }

    public func releaseAfterFailure(node: String, client: SingleClient): Unit {
        if (node != endpoint) {
            client.close()
            return
        }
        releaseClientAfterFailure(client)
    }

    public func releaseClient(client: SingleClient): Unit {
        pool.giveBack(client)
    }

    /**
     * 命令抛错后的归还：先判活再决定去留。
     *
     * 服务端错误（`WRONGTYPE` 等）不影响连接可用性，直接归还即可复用；
     * 只有 `PING` 失败或抛异常（超时/断连/残留响应）才关闭——关闭后的连接在下次借出时
     * 会被 `checkOnBorrowing` 的 `PING` 判死并重建，不会把坏连接交给业务。
     */
    public func releaseClientAfterFailure(client: SingleClient): Unit {
        if (!client.isAlive()) {
            log.debug{"connection to ${endpoint} failed liveness check after error, closing"}
            client.close()
        }
        pool.giveBack(client)
    }

    /** 手动主/节点开关：仅接受本池地址；置位后所有借出（含 rawExecute）立即失败并指明节点，恢复后正常。 */
    public func markUnavailable(peer: String, unavailable!: Bool = true): Unit {
        if (peer != endpoint) {
            throw RedisErrorException("unknown node in single-node pool: " + peer)
        }
        if (primaryDown.load() != unavailable) {
            primaryDown.store(unavailable)
            if (unavailable) {
                log.warn{"node ${peer} marked unavailable in single-node pool"}
            } else {
                log.debug{"node ${peer} restored in single-node pool"}
            }
        }
    }

    public func isUnavailable(peer: String): Bool {
        return peer == endpoint && primaryDown.load()
    }

    /** 注册推送回调：对所有连接生效（含已存在的主池/阻塞池连接）。 */
    public func onPush(handler: (PushFrame) -> Unit): Unit {
        pushState.setHandler(handler)
    }

    /** 未注册回调时池内所有连接丢弃的推送帧累计数。 */
    public func droppedPushCount(): Int64 {
        return pushState.droppedCount()
    }

    /**
     * 按 pattern 扫描并分批删除：借一条连接从游标 0 起循环 SCAN（更新至游标 0 结束），
     * 每页键按 1000 键上限再分批 DEL；返回实际删除键数。
     */
    public func delKeys(scanSize: Int64, pattern: String): Int64 {
        if (scanSize <= 0) {
            throw RedisErrorException("scanSize must be positive")
        }
        let client = borrowRaw()
        try {
            var deleted: Int64 = 0
            var cursor: Int64 = 0
            while (true) {
                let (next, keys) = client.scan(cursor, matchCmdPattern: Some(pattern), count: Some(scanSize))
                let rawKeys = keys.unsafeData()
                var offset: Int64 = 0
                while (offset < rawKeys.size) {
                    let end = if (offset + DEL_KEYS_BATCH_SIZE < rawKeys.size) { offset + DEL_KEYS_BATCH_SIZE } else { rawKeys.size }
                    deleted += client.del(rawKeys[offset..end])
                    offset = end
                }
                cursor = next
                if (cursor == 0) {
                    break
                }
            }
            releaseClient(client)
            return deleted
        } catch (e: Exception) {
            releaseClientAfterFailure(client)
            throw e
        }
    }

    public func isClosed(): Bool {
        return closed.load() || pool.isClosed()
    }

    public func close(): Unit {
        synchronized(closeMutex) {
            if (closed.load()) {
                return
            }
            closed.store(true)
        }
        pool.close()
        pool.awaitTermination(timeout: 2 * Duration.second)
        var bp: ?Pool<SingleClient> = None
        synchronized(blockingMutex) {
            bp = blocking
            blocking = None
            blockingReady.store(false)
        }
        match (bp) {
            case Some(b) =>
                b.close()
                b.awaitTermination(timeout: 2 * Duration.second)
            case None => ()
        }
        log.debug{"client pool closed for ${endpoint}"}
    }
}
