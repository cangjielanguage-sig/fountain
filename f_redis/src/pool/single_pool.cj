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
 * 单节点连接池：池里放的是 `SingleClient`（一个客户端 = 一条连接）。
 *
 * 归还前是否探活由 `checkOnReturning` 决定（对应配置 `checkOnReturning`）；
 * 探活失败只销毁该连接，不影响本次已执行命令的返回值（08 文档 7 节）。
 */
internal class SinglePool {
    private let pool: Pool<SingleClient>
    private let borrowTimeout: Duration
    private let endpoint: String

    init(config: EndpointConfig, initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
         borrowTimeout!: Duration = Duration.Max,
         commandTimeout!: ?Duration = None, checkOnCreation!: Bool = false,
         checkOnBorrowing!: Bool = false, checkOnReturning!: Bool = false) {
        this.endpoint = config.peer()
        this.borrowTimeout = borrowTimeout
        let cfg = config
        this.pool = Pool<SingleClient>.builder()
            .setCreator({ =>
                SingleClient(Resp(cfg), timeout: commandTimeout)
            })
            .setChecker({ c: SingleClient =>
                if (c.isClosed()) {
                    return false
                }
                try {
                    c.ping() == "PONG"
                } catch (e: Exception) {
                    false
                }
            })
            .setDestroier({ c: SingleClient =>
                c.close()
            })
            .setInitSize(initSize)
            .setMinSize(minSize)
            .setCheckOnCreation(checkOnCreation)
            .setCheckOnBorrowing(checkOnBorrowing)
            .setCheckOnReturning(checkOnReturning)
            .setMaxSize(maxSize)
            .setCheckInterval(100 * Duration.millisecond)
            .build()
    }

    /** 借一个客户端；池耗尽或已关闭时抛 `PoolExhaustedException`。 */
    func borrow(): SingleClient {
        if (pool.isClosed()) {
            throw PoolExhaustedException(endpoint + " pool is closed")
        }
        match (pool.get(timeout: borrowTimeout)) {
            case Some(c) => return c
            case None => throw PoolExhaustedException(endpoint + " pool exhausted")
        }
    }

    /** 归还：健康检查交给池的 `checkOnReturning`，调用方无需自己判断。 */
    func release(client: SingleClient): Unit {
        pool.giveBack(client)
    }

    func isClosed(): Bool {
        return pool.isClosed()
    }

    func close(): Unit {
        pool.close()
        pool.awaitTermination(timeout: 2 * Duration.second)
    }
}
