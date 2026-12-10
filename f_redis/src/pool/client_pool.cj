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

import std.time.*
import fountain::f_pool.Pool
import fountain::f_redis.client.SingleClient
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.PoolExhaustedException
import fountain::f_redis.resp.Resp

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
 * 三个检查开关两池一致：`checkOnCreation = false`（新建即已握手）、
 * `checkOnBorrowing = true`（借出时 `PING`）、`checkOnReturning = false`（归还不再多付一次 RTT）。
 */
public class ClientPool <: ClientSource {
    private let pool: Pool<SingleClient>
    private let borrowTimeout: Duration
    private let endpoint: String

    private init(config: EndpointConfig, initSize: Int64, minSize: Int64, maxSize: Int64,
                 borrowTimeout: Duration, commandTimeout: ?Duration,
                 checkOnCreation: Bool, checkOnBorrowing: Bool, checkOnReturning: Bool) {
        this.endpoint = config.peer()
        this.borrowTimeout = borrowTimeout
        let cfg = config
        this.pool = Pool<SingleClient>.builder()
            .setInitSize(initSize)
            .setMinSize(minSize)
            .setMaxSize(maxSize)
            .setCheckOnCreation(checkOnCreation)
            .setCheckOnBorrowing(checkOnBorrowing)
            .setCheckOnReturning(checkOnReturning)
            .setChecker({ c: SingleClient => c.isAlive() })
            .setCreator({ =>
                SingleClient(Resp(cfg), timeout: commandTimeout)
            })
            .setDestroier({ c: SingleClient =>
                c.close()
            })
            .setCheckInterval(100 * Duration.millisecond)
            .build()
    }

    /** 普通池：预热 5 条、允许排队等待。 */
    public static func regular(config: EndpointConfig, initSize!: Int64 = 5, minSize!: Int64 = 5,
                       maxSize!: Int64 = 64, borrowTimeout!: Duration = Duration.Max,
                       commandTimeout!: ?Duration = None, checkOnCreation!: Bool = false,
                       checkOnBorrowing!: Bool = true, checkOnReturning!: Bool = false): ClientPool {
        return ClientPool(config, initSize, minSize, maxSize, borrowTimeout, commandTimeout,
                          checkOnCreation, checkOnBorrowing, checkOnReturning)
    }

    /** 阻塞池：不预热、空闲不留连接、借不到立即失败。 */
    public static func blocking(config: EndpointConfig, maxSize!: Int64 = 4,
                         borrowTimeout!: Duration = 100 * Duration.millisecond,
                         commandTimeout!: ?Duration = None,
                         checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                         checkOnReturning!: Bool = false): ClientPool {
        return ClientPool(config, 0, 0, maxSize, borrowTimeout, commandTimeout,
                          checkOnCreation, checkOnBorrowing, checkOnReturning)
    }

    public func borrowRaw(): SingleClient {
        if (pool.isClosed()) {
            throw PoolExhaustedException(endpoint + " pool is closed")
        }
        match (pool.get(timeout: borrowTimeout)) {
            case Some(c) => return c
            case None => throw PoolExhaustedException(endpoint + " pool exhausted")
        }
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
            client.close()
        }
        pool.giveBack(client)
    }

    public func isClosed(): Bool {
        return pool.isClosed()
    }

    public func close(): Unit {
        pool.close()
        pool.awaitTermination(timeout: 2 * Duration.second)
    }
}
