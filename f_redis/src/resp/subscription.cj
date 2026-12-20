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
import fountain::f_redis.exception.ConnectionException
import fountain::f_redis.exception.RedisErrorException

internal const SUBSCRIPTION_QUEUE_LIMIT: Int64 = 10000

/** 一条 pub/sub 消息（或订阅/退订确认）；payload 保留原始字节以支持非 UTF-8 消息。 */
public class PubSubMessage {
    public let kind: String          // message / pmessage / subscribe / unsubscribe / ...
    public let channel: String
    public let payload: Array<Byte>
    public let pattern: ?String      // 仅 pmessage

    init(kind: String, channel: String, payload: Array<Byte>, pattern: ?String) {
        this.kind = kind
        this.channel = channel
        this.payload = payload
        this.pattern = pattern
    }

    /** UTF-8 文本视图；payload 不是合法 UTF-8 时返回 None。 */
    public func payloadText(): ?String {
        try {
            return Some(String.fromUtf8(payload))
        } catch (e: Exception) {
            return None
        }
    }
}

/**
 * 订阅连接：**独立连接**，与命令池完全隔离（订阅模式连接不能再发普通命令）。
 *
 * 工作方式：后台读线程持续 `readRawFrame()`，把推送帧转成 `PubSubMessage` 入队；
 * `next(timeout)` 从队列取消息（有界队列，满时丢弃最旧消息；超时或连接已关返回 `None`，**不关闭连接**）。
 */
public class Subscription <: Resource {
    private let resp: Resp
    private let mutex = Mutex()
    private let writeMutex = Mutex()
    private let queue = ArrayList<PubSubMessage>()
    private var closed = false
    private var readerStopped = false
    private var dropped: Int64 = 0
    private let subChannels = ArrayList<String>()
    private let subPatterns = ArrayList<String>()

    public init(config: EndpointConfig) {
        this.resp = Resp(config)
        spawn {
            this.readLoop()
        }
    }

    /** 订阅频道（确认帧以 `kind == "subscribe"` 进队列）。 */
    public func subscribe(channels: Array<String>): Unit {
        synchronized(mutex) {
            if (closed) {
                throw ConnectionException("subscription is closed")
            }
            for (c in channels) {
                if (!subChannels.contains(c)) {
                    subChannels.add(c)
                }
            }
        }
        synchronized(writeMutex) {
            resp.submit("SUBSCRIBE", channels)
        }
    }

    public func psubscribe(patterns: Array<String>): Unit {
        synchronized(mutex) {
            if (closed) {
                throw ConnectionException("subscription is closed")
            }
            for (p in patterns) {
                if (!subPatterns.contains(p)) {
                    subPatterns.add(p)
                }
            }
        }
        synchronized(writeMutex) {
            resp.submit("PSUBSCRIBE", patterns)
        }
    }

    /** 退订指定频道；传空数组等价于退订全部频道（与 Redis 语义一致）。 */
    public func unsubscribe(channels: Array<String>): Unit {
        synchronized(mutex) {
            if (channels.size == 0) {
                subChannels.clear()
            } else {
                for (c in channels) {
                    var i = 0
                    while (i < subChannels.size) {
                        if (subChannels[i] == c) {
                            subChannels.remove(at: i)
                        } else {
                            i += 1
                        }
                    }
                }
            }
        }
        synchronized(writeMutex) {
            resp.submit("UNSUBSCRIBE", channels)
        }
    }

    public func punsubscribe(patterns: Array<String>): Unit {
        synchronized(mutex) {
            if (patterns.size == 0) {
                subPatterns.clear()
            } else {
                for (p in patterns) {
                    var i = 0
                    while (i < subPatterns.size) {
                        if (subPatterns[i] == p) {
                            subPatterns.remove(at: i)
                        } else {
                            i += 1
                        }
                    }
                }
            }
        }
        synchronized(writeMutex) {
            resp.submit("PUNSUBSCRIBE", patterns)
        }
    }

    /** 取下一条消息；超时/已关闭返回 `None`。 */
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
                if (closed || readerStopped) {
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

    /** 后台读线程是否已停止（对端断开/读异常）；队列中已收消息仍可取完。 */
    public func isStopped(): Bool {
        synchronized(mutex) {
            return readerStopped
        }
    }

    /** 队列满时丢弃的最旧消息计数。 */
    public func droppedCount(): Int64 {
        synchronized(mutex) {
            return dropped
        }
    }

    /**
     * 关闭订阅：**先退订（UNSUBSCRIBE/PUNSUBSCRIBE）再关连接**（尽力而为——连接已断时忽略写失败）。
     * 这样服务端能及时回收订阅状态，而不是等连接断开才发现。
     */
    public func close(): Unit {
        var channels: Array<String> = []
        var patterns: Array<String> = []
        var alreadyClosed = false
        synchronized(mutex) {
            if (closed) {
                alreadyClosed = true
            } else {
                closed = true
                channels = subChannels.toArray()
                patterns = subPatterns.toArray()
                subChannels.clear()
                subPatterns.clear()
            }
        }
        if (alreadyClosed) {
            return
        }
        synchronized(writeMutex) {
            if (channels.size > 0) {
                try {
                    resp.submit("UNSUBSCRIBE", channels)
                } catch (e: Exception) {
                }
            }
            if (patterns.size > 0) {
                try {
                    resp.submit("PUNSUBSCRIBE", patterns)
                } catch (e: Exception) {
                }
            }
            resp.close()
        }
    }

    private func readLoop(): Unit {
        while (true) {
            var frame: ?Reply = None
            try {
                frame = Some(resp.readRawFrame())
            } catch (e: Exception) {
                synchronized(mutex) {
                    readerStopped = true
                    closed = true
                }
                resp.close()
                return
            }
            let f = frame.getOrThrow()
            try {
                match (f) {
                    case push: ReplyPush => translate(push.items)
                    case arr: ReplyArray => translate(arr.items)
                    case _ => ()
                }
            } catch (e: Exception) {
                // 单条畸形帧不应杀死读线程；跳过继续处理后续消息
            }
        }
    }

    private func translate(parts: ArrayList<Reply>): Unit {
        if (parts.size == 0) {
            return
        }
        let kind = replyText(parts[0])
        var channel = ""
        var payload: Array<Byte> = []
        var pattern: ?String = None
        if (kind == "message" && parts.size >= 3) {
            channel = replyText(parts[1])
            payload = replyBytes(parts[2])
        } else if (kind == "pmessage" && parts.size >= 4) {
            pattern = Some(replyText(parts[1]))
            channel = replyText(parts[2])
            payload = replyBytes(parts[3])
        } else if (parts.size >= 2) {
            // subscribe/unsubscribe 确认：第三项是整数计数，不做字符串转换
            channel = replyText(parts[1])
        }
        synchronized(mutex) {
            if (closed) {
                return
            }
            if (queue.size >= SUBSCRIPTION_QUEUE_LIMIT) {
                queue.remove(at: 0)
                dropped += 1
            }
            queue.add(PubSubMessage(kind, channel, payload, pattern))
        }
    }

    private func replyText(reply: Reply): String {
        match (reply.textValue()) {
            case Some(s) => return s
            case None => throw RedisErrorException("subscription frame text expected")
        }
    }

    private func replyBytes(reply: Reply): Array<Byte> {
        if (let b: ReplyBulk <- reply) {
            return b.bytes
        }
        if (let s: ReplySimple <- reply) {
            return s.text.toArray()
        }
        if (let v: ReplyVerbatim <- reply) {
            return v.text.toArray()
        }
        if (let n: ReplyBigNumber <- reply) {
            return n.text.toArray()
        }
        return []
    }
}
