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
package fountain::f_redis.value

import std.collection.ArrayList
import fountain::f_redis.resp.Reply

/**
 * `SLOWLOG GET` 的一条记录。
 *
 * 字段语义按 Redis 7 的 6 元组：id / timestamp / duration(微秒) / commands / clientAddr / clientName。
 * 老版本只有前 4 项，后两项以 `None` 表示（不硬凑空串，避免与"真的没有客户端信息"混淆）。
 */
public class SlowlogEntry {
    public let id: Int64
    public let timestamp: Int64
    public let durationMicros: Int64
    public let commands: ArrayList<String>
    public let clientAddr: ?String
    public let clientName: ?String
    private let rawReply: Reply

    protected init(id: Int64, timestamp: Int64, durationMicros: Int64,
                   commands: ArrayList<String>, clientAddr: ?String, clientName: ?String,
                   rawReply: Reply) {
        this.id = id
        this.timestamp = timestamp
        this.durationMicros = durationMicros
        this.commands = commands
        this.clientAddr = clientAddr
        this.clientName = clientName
        this.rawReply = rawReply
    }

    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}

/**
 * `ACL GETUSER`：用户规则汇总。`flags` 来自 RESP3 set（保持服务端顺序为列表）；
 * `selectors` 等其余嵌套细节走 `raw()`。
 */
public class AclUser {
    public let flags: ArrayList<String>
    public let passwords: ArrayList<String>
    public let commands: String
    public let keys: String
    public let channels: String
    private let rawReply: Reply

    protected init(flags: ArrayList<String>, passwords: ArrayList<String>,
                   commands: String, keys: String, channels: String, rawReply: Reply) {
        this.flags = flags
        this.passwords = passwords
        this.commands = commands
        this.keys = keys
        this.channels = channels
        this.rawReply = rawReply
    }

    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}

/** `LATENCY LATEST` 事件：`[name, timestamp, latest(ms), max(ms)]`。 */
public class LatencyEvent {
    public let name: String
    public let timestamp: Int64
    public let latestMs: Int64
    public let maxMs: Int64
    private let rawReply: Reply

    protected init(name: String, timestamp: Int64, latestMs: Int64, maxMs: Int64, rawReply: Reply) {
        this.name = name
        this.timestamp = timestamp
        this.latestMs = latestMs
        this.maxMs = maxMs
        this.rawReply = rawReply
    }

    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}
