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

/** 一条 pub/sub 消息（或订阅/退订确认）。 */
public class PubSubMessage {
    public let kind: String          // message / pmessage / subscribe / unsubscribe / ...
    public let channel: String
    public let payload: String
    public let pattern: ?String      // 仅 pmessage

    init(kind: String, channel: String, payload: String, pattern: ?String) {
        this.kind = kind
        this.channel = channel
        this.payload = payload
        this.pattern = pattern
    }
}

/**
 * 订阅连接：**独立连接**，与命令池完全隔离（订阅模式连接不能再发普通命令）。
 *
 * 工作方式：后台读线程持续 `readRawFrame()`，把推送帧转成 `PubSubMessage` 入队；
 * `next(timeout)` 从队列取消息（1ms 轮询；超时或连接已关返回 `None`，**不关闭连接**）。
 *
 * 注意：本类在自己包内直接读 `Resp` 内部帧——订阅的"确认"是推送帧而非回复，
 * 走普通 `execute` 会永远等不到非推送回复。
 */
public class Subscription <: Resource {
    private let resp: Resp
    private let mutex = Mutex()
    private let queue = ArrayList<PubSubMessage>()
    private var closed = false
    private var readerStopped = false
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
            for (c in channels) {
                if (!subChannels.contains(c)) {
                    subChannels.add(c)
                }
            }
        }
        resp.submit("SUBSCRIBE", channels)
    }

    public func psubscribe(patterns: Array<String>): Unit {
        synchronized(mutex) {
            for (p in patterns) {
                if (!subPatterns.contains(p)) {
                    subPatterns.add(p)
                }
            }
        }
        resp.submit("PSUBSCRIBE", patterns)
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
        resp.submit("UNSUBSCRIBE", channels)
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
        resp.submit("PUNSUBSCRIBE", patterns)
    }

    /** 取下一条消息；超时/已关闭返回 `None`。 */
    public func next(timeout!: ?Duration = None): ?PubSubMessage {
        let start = DateTime.now()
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

    /** 后台读线程是否已停止（对端断开/读异常）；队列中已收消息仍可取完。 */
    public func isStopped(): Bool {
        synchronized(mutex) {
            return readerStopped
        }
    }

    /**
     * 关闭订阅：**先退订（UNSUBSCRIBE/PUNSUBSCRIBE）再关连接**（尽力而为——连接已断时忽略写失败）。
     * 这样服务端能及时回收订阅状态，而不是等连接断开才发现。
     */
    public func close(): Unit {
        var channels: Array<String> = []
        var patterns: Array<String> = []
        synchronized(mutex) {
            if (closed) {
                return
            }
            closed = true
            channels = subChannels.toArray()
            patterns = subPatterns.toArray()
            subChannels.clear()
            subPatterns.clear()
        }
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
            match (f) {
                case push: ReplyPush =>
                    translate(push)
                case _ => ()   // 非推送帧忽略（不应出现）
            }
        }
    }

    private func translate(push: ReplyPush): Unit {
        let parts = push.items.toArray()
        if (parts.size == 0) {
            return
        }
        let kind = parts[0].textValue() ?? ""
        var channel = ""
        var payload = ""
        var pattern: ?String = None
        if (kind == "message" && parts.size >= 3) {
            channel = parts[1].textValue() ?? ""
            payload = parts[2].textValue() ?? ""
        } else if (kind == "pmessage" && parts.size >= 4) {
            pattern = parts[1].textValue()
            channel = parts[2].textValue() ?? ""
            payload = parts[3].textValue() ?? ""
        } else if (parts.size >= 2) {
            // subscribe/unsubscribe 确认：第三项是整数计数，不做字符串转换
            channel = parts[1].textValue() ?? ""
        }
        synchronized(mutex) {
            queue.add(PubSubMessage(kind, channel, payload, pattern))
        }
    }
}
