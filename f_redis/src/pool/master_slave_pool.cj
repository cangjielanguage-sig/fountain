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

    public mut prop isActive: Bool {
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
 * 主从池：每个节点一个 `ClientPool`，`pool` 只是"指向当前 active 那一个"的原子引用。
 *
 * 切换是**换引用**，不是迁移连接；从节点池不销毁（切回时无需重连）。
 * 读写路径：现阶段 active 是唯一可用节点（读分流见 design §14.4，尚未实现）。
 */
public class MasterSlavePool {
    private let pool: AtomicReference<ClientPool>
    private let active: AtomicReference<Box<String>>
    private let hosts: HashMap<String, MasterSlave>
    private let pools: HashMap<String, ClientPool>
    private let mutex = Mutex()
    private var closed = false

    /** 第一个配置是主，其余为从。 */
    public init(master: EndpointConfig, slaves: Array<EndpointConfig>,
                initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                borrowTimeout!: Duration = Duration.Max, commandTimeout!: ?Duration = None,
                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                checkOnReturning!: Bool = false) {
        let hosts = HashMap<String, MasterSlave>()
        let pools = HashMap<String, ClientPool>()
        let all = ArrayList<EndpointConfig>()
        all.add(master)
        for (s in slaves) {
            all.add(s)
        }
        var index: Int64 = 0
        for (cfg in all) {
            let node = MasterSlave(index == 0, cfg.host, cfg.port)
            hosts[node.key()] = node
            pools[node.key()] = ClientPool.regular(cfg, initSize: initSize, minSize: minSize,
                                                  maxSize: maxSize, borrowTimeout: borrowTimeout,
                                                  commandTimeout: commandTimeout,
                                                  checkOnCreation: checkOnCreation,
                                                  checkOnBorrowing: checkOnBorrowing,
                                                  checkOnReturning: checkOnReturning)
            index += 1
        }
        // 构造期校验：有且只有一个 active（配置错误应尽早暴露）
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
        this.pools = pools
        this.pool = AtomicReference<ClientPool>(pools[firstKey])
        this.active = AtomicReference<Box<String>>(Box<String>(firstKey))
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
            match (hosts.get(key)) {
                case None => throw RedisErrorException("unknown node in master-slave group: " + key)
                case Some(target) =>
                    match (hosts.get(activeNode())) {
                        case Some(old) => old.isActive = false
                        case None => ()
                    }
                    target.isActive = true
                    pool.store(pools[key])
                    active.store(Box<String>(key))
            }
        }
    }

    /** 借一个客户端，返回 `(节点, 客户端)`：节点用于正确归还（切换期间借出的连接必须还回原池）。 */
    public func borrow(): (String, SingleClient) {
        if (closed) {
            throw PoolExhaustedException("master-slave pool is closed")
        }
        let key = activeNode()
        return (key, pools[key].borrow())
    }

    public func release(node: String, client: SingleClient): Unit {
        match (pools.get(node)) {
            case Some(p) => p.release(client)
            case None => client.close()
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
        for ((_, p) in pools) {
            p.close()
        }
    }
}
