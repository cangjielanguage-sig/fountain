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
package fountain::f_redis.resp

import std.collection.ArrayList
import std.sync.*
import std.time.*
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.RedisErrorException

/**
 * 多节点订阅聚合（T6.2）：**每个节点一条独立 `Subscription`**，消息汇入同一个队列。
 *
 * 语义：所有连接共享同一条"整体"生命周期——**任一订阅断开（读到 EOF 或出错）即关闭全部**，
 * 此后 `next` 返回 `None`、`isClosed()` 为 `true`。不做单节点降级（部分节点活着也返回
 * 全局关闭），因为调用方拿不到"少一个节点的消息流"却以为完整。
 */
public class MultiSubscription <: Resource {
    private let subs = ArrayList<Subscription>()
    private let mutex = Mutex()
    private let queue = ArrayList<PubSubMessage>()
    private var closed = false
    private var dropped: Int64 = 0

    public init(nodes: Array<EndpointConfig>) {
        if (nodes.size == 0) {
            throw RedisErrorException("multi subscription requires at least one node")
        }
        try {
            for (n in nodes) {
                subs.add(Subscription(n))
            }
        } catch (e: Exception) {
            for (s in subs) {
                s.close()
            }
            subs.clear()
            throw e
        }
        for (s in subs) {
            spawn {
                this.pump(s)
            }
        }
    }

    /** 向每个节点发送 `SUBSCRIBE`。 */
    public func subscribe(channels: Array<String>): Unit {
        for (s in subs) {
            try {
                s.subscribe(channels)
            } catch (e: Exception) {
                close()
                return
            }
        }
    }

    public func psubscribe(patterns: Array<String>): Unit {
        for (s in subs) {
            try {
                s.psubscribe(patterns)
            } catch (e: Exception) {
                close()
                return
            }
        }
    }

    /** 取下一条消息（多节点混合）；超时或整体关闭返回 `None`。 */
    public func next(timeout!: ?Duration = None): ?PubSubMessage {
        let deadline: ?MonoTime = match (timeout) {
            case Some(d) =>
                if (d <= Duration.Zero) { Some(MonoTime.now()) } else { Some(MonoTime.now() + d) }
            case None => None
        }
        while (true) {
            synchronized(mutex) {
                if (queue.size > 0) {
                    let m = queue[0]
                    queue.remove(at: 0)
                    return m
                }
                if (closed) {
                    return None
                }
            }
            if (let Some(dl) <- deadline) {
                if (MonoTime.now() >= dl) {
                    return None
                }
            }
            sleep(1 * Duration.millisecond)
        }
        return None
    }

    public func isClosed(): Bool {
        synchronized(mutex) {
            return closed
        }
    }

    /** 聚合队列满时丢弃的最旧消息计数。 */
    public func droppedCount(): Int64 {
        synchronized(mutex) {
            return dropped
        }
    }

    public func close(): Unit {
        var alreadyClosed = false
        synchronized(mutex) {
            if (closed) {
                alreadyClosed = true
            } else {
                closed = true
            }
        }
        if (alreadyClosed) {
            return
        }
        for (s in subs) {
            s.close()
        }
    }

    private func pump(sub: Subscription): Unit {
        while (true) {
            match (sub.next(timeout: None)) {
                case Some(msg) =>
                    var isClosed = false
                    synchronized(mutex) {
                        if (closed) {
                            isClosed = true
                        } else {
                            if (queue.size >= SUBSCRIPTION_QUEUE_LIMIT) {
                                queue.remove(at: 0)
                                dropped += 1
                            }
                            queue.add(msg)
                        }
                    }
                    if (isClosed) {
                        return
                    }
                case None =>
                    // 任一订阅结束 → 整体关闭（幂等；其它 pump 会被 close 唤醒）
                    close()
                    return
            }
        }
    }
}
