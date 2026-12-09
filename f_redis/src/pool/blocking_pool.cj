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
 * 阻塞命令专用池（04 文档 4.1、07 文档 C20）。
 *
 * 与普通池的三处差异，全部来自"阻塞命令会长期占用连接"这一事实：
 * 1. `initSize = minSize = 0`：空闲不留连接，否则就是一堆谁也用不上的连接；
 * 2. `borrowTimeout = Duration.Zero`：借不到立即失败，避免请求在池口堆积；
 * 3. `checkOnBorrowing` / `checkOnReturning` 默认 **true**：阻塞连接最容易被服务端 `timeout`
 *    掐掉，而一次 PING 相对几秒到几十秒的阻塞时长可以忽略。
 */
internal class BlockingPool {
    private let pool: Pool<SingleClient>
    private let borrowTimeout: Duration
    private let endpoint: String

    init(config: EndpointConfig, maxSize!: Int64 = 64,
         borrowTimeout!: Duration = Duration.Zero, commandTimeout!: ?Duration = None,
         checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
         checkOnReturning!: Bool = false) {
        this.endpoint = config.peer()
        this.borrowTimeout = borrowTimeout
        let cfg = config
        this.pool = Pool<SingleClient>.builder()
            .setInitSize(0)
            .setMinSize(0)
            .setMaxSize(maxSize)
            .setCheckOnCreation(checkOnCreation)
            .setCheckOnBorrowing(checkOnBorrowing)
            .setCheckOnReturning(checkOnReturning)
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
            .setCreator({ =>
                SingleClient(Resp(cfg), timeout: commandTimeout)
            })
            .setDestroier({ c: SingleClient =>
                c.close()
            })
            .setCheckInterval(100 * Duration.millisecond)
            .build()
    }

    func borrow(): SingleClient {
        if (pool.isClosed()) {
            throw PoolExhaustedException(endpoint + " blocking pool is closed")
        }
        match (pool.get(timeout: borrowTimeout)) {
            case Some(c) => return c
            case None => throw PoolExhaustedException(endpoint + " blocking pool exhausted")
        }
    }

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
