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
import std.sync.*
import std.time.*
import fountain::f_redis.client.SingleClient
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.{PoolExhaustedException, RedisErrorException}

/** 主从组里的一个节点。`isActive` 是**派生观测值**，真源是 `MasterSlavePool.active`。 */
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

/**
 * 主从池：**只为当前 active 节点建池**，其余节点只记配置不建连接。
 *
 * 理由：业务只访问主节点，替每个从节点预先建池等于常驻一批永远用不上的连接。
 * 切换时为目标节点按配置**新建**一个池，替换引用后关闭旧池。
 * 读写路径：现阶段 active 是唯一可用节点（读分流见 design §14.4，尚未实现）。
 */
public class MasterSlavePool {
    private let pool: AtomicReference<ClientPool>
    private let active: AtomicReference<Box<String>>
    private let hosts: HashMap<String, MasterSlave>
    private let configs: HashMap<String, EndpointConfig>
    private let mutex = Mutex()
    private var closed = false
    private let initSize: Int64
    private let minSize: Int64
    private let maxSize: Int64
    private let borrowTimeout: Duration
    private let commandTimeout: ?Duration
    private let checkOnCreation: Bool
    private let checkOnBorrowing: Bool
    private let checkOnReturning: Bool

    /** 第一个配置是主，其余为从；构造时只为主动节点建池。 */
    public init(master: EndpointConfig, slaves: Array<EndpointConfig>,
                initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                borrowTimeout!: Duration = Duration.Max, commandTimeout!: ?Duration = None,
                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                checkOnReturning!: Bool = false) {
        this.initSize = initSize
        this.minSize = minSize
        this.maxSize = maxSize
        this.borrowTimeout = borrowTimeout
        this.commandTimeout = commandTimeout
        this.checkOnCreation = checkOnCreation
        this.checkOnBorrowing = checkOnBorrowing
        this.checkOnReturning = checkOnReturning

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
        this.pool = AtomicReference<ClientPool>(
            ClientPool.regular(master, initSize: initSize, minSize: minSize, maxSize: maxSize,
                               borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                               checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                               checkOnReturning: checkOnReturning))
        this.active = AtomicReference<Box<String>>(Box<String>(firstKey))
    }

    private func buildPool(cfg: EndpointConfig): ClientPool {
        return ClientPool.regular(cfg, initSize: initSize, minSize: minSize, maxSize: maxSize,
                                  borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                                  checkOnCreation: checkOnCreation,
                                  checkOnBorrowing: checkOnBorrowing,
                                  checkOnReturning: checkOnReturning)
    }

    /** 当前 active 节点（"host:port"）。 */
    public func activeNode(): String {
        return active.load().value
    }

    /**
     * 切换 active。目标必须已存在；重复切到当前 active 幂等。
     *
     * `active` 与 `pool` 在同一把锁内一起改，避免"标记指向 A、实际写 B"。
     */
    public func switchActive(host: String, port: UInt16): Unit {
        let key = host + ":" + port.toString()
        synchronized(mutex) {
            if (closed) {
                throw PoolExhaustedException("master-slave pool is closed")
            }
            if (activeNode() == key) {
                return
            }
            let cfg = match (configs.get(key)) {
                case Some(c) => c
                case None => throw RedisErrorException("unknown node in master-slave group: " + key)
            }
            match (hosts.get(activeNode())) {
                case Some(old) => old.isActive = false
                case None => ()
            }
            let target = hosts.get(key).getOrThrow()
            let next = buildPool(cfg)
            let previous = pool.load()
            target.isActive = true
            pool.store(next)
            active.store(Box<String>(key))
            // 旧池已无用（业务只访问 active），关闭以释放连接；放在锁外避免阻塞后续切换
            previous.close()
        }
    }

    /** 借一个 active 节点的客户端，返回 `(节点, 客户端)`：切换期间借出的连接凭节点归还。 */
    public func borrow(): (String, SingleClient) {
        if (closed) {
            throw PoolExhaustedException("master-slave pool is closed")
        }
        let key = activeNode()
        return (key, pool.load().borrowRaw())
    }

    /** 命令抛错后的归还：节点不符直接关闭；否则按判活决定复用或关闭。 */
    public func releaseAfterFailure(node: String, client: SingleClient): Unit {
        if (node != activeNode() || !client.isAlive()) {
            client.close()
            return
        }
        pool.load().releaseClient(client)
    }

    /** 归还到当前池；若期间发生切换（节点不符），直接关闭该连接，避免把旧主连接塞进新主的池。 */
    public func release(node: String, client: SingleClient): Unit {
        if (node == activeNode()) {
            pool.load().releaseClient(client)
        } else {
            client.close()
        }
    }

    /** 借 active 分片的阻塞专用连接（独立阻塞池，不占普通连接）。 */
    public func borrowBlocking(): (String, SingleClient) {
        if (closed) {
            throw PoolExhaustedException("master-slave pool is closed")
        }
        return pool.load().borrowBlocking()
    }

    /** 归还阻塞连接：节点不符（期间切换 active）或分片换了池则关闭。 */
    public func releaseBlocking(node: String, client: SingleClient): Unit {
        if (node == activeNode()) {
            pool.load().releaseBlocking(node, client)
        } else {
            client.close()
        }
    }

    public func releaseBlockingAfterFailure(node: String, client: SingleClient): Unit {
        if (node == activeNode()) {
            pool.load().releaseBlockingAfterFailure(node, client)
        } else {
            client.close()
        }
    }

    public func isClosed(): Bool {
        return closed
    }

    public func close(): Unit {
        synchronized(mutex) {
            if (closed) {
                return
            }
            closed = true
        }
        pool.load().close()
    }
}
