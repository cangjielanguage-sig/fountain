/*
Copyright (c) 2026 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0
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

    public init(nodes: Array<EndpointConfig>) {
        if (nodes.size == 0) {
            throw RedisErrorException("multi subscription requires at least one node")
        }
        for (n in nodes) {
            subs.add(Subscription(n))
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
                // 任一节点写失败：整体关闭（语义同任一订阅断开）
                close()
                return
            }
        }
    }

    public func psubscribe(patterns: Array<String>): Unit {
        for (s in subs) {
            s.psubscribe(patterns)
        }
    }

    /** 取下一条消息（多节点混合）；超时或整体关闭返回 `None`。 */
    public func next(timeout!: ?Duration = None): ?PubSubMessage {
        let start = DateTime.now()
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
            match (timeout) {
                case Some(d) =>
                    if ((DateTime.now() - start).toMilliseconds() >= d.toMilliseconds()) {
                        return None
                    }
                case None => ()
            }
            sleep(1 * Duration.millisecond)
        }
        return None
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
        for (s in subs) {
            s.close()
        }
    }

    private func pump(sub: Subscription): Unit {
        while (true) {
            match (sub.next(timeout: None)) {
                case Some(msg) =>
                    synchronized(mutex) {
                        if (closed) {
                            return
                        }
                        queue.add(msg)
                    }
                case None =>
                    // 任一订阅结束 → 整体关闭（幂等；其它 pump 会被 close 唤醒）
                    close()
                    return
            }
        }
    }
}
