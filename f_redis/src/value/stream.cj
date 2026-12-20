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
 * 流条目：`XRANGE`/`XREVRANGE`/`XREAD`/`XAUTOCLAIM` 的元素。
 *
 * 字段用**有序对**而不是 `HashMap`：流的字段是有序的，且同一字段名可以重复出现，
 * 用映射会丢序、丢重名（design §13.10 决策 3）。
 */
public class StreamEntry {
    public let id: String
    public let fields: ArrayList<(String, String)>
    private let rawReply: Reply

    protected init(id: String, fields: ArrayList<(String, String)>, rawReply: Reply) {
        this.id = id
        this.fields = fields
        this.rawReply = rawReply
    }

    /** 按字段名取第一个值；不存在返回 `None`。 */
    public func field(name: String): ?String {
        for ((k, v) in fields) {
            if (k == name) {
                return Some(v)
            }
        }
        return None
    }

    /** 逃生口：原始回复，应对版本差异（design §13.10 决策 5）。 */
    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}

/**
 * `XREAD`/`XREADGROUP` 的单条流结果：流名 + 本批条目。
 * RESP3 回复为 `{stream: [entries]}`（map），RESP2 为 `[[stream, [entries]], ...]`。
 */
public class StreamRead {
    public let stream: String
    public let entries: ArrayList<StreamEntry>
    private let rawReply: Reply

    protected init(stream: String, entries: ArrayList<StreamEntry>, rawReply: Reply) {
        this.stream = stream
        this.entries = entries
        this.rawReply = rawReply
    }

    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}

/**
 * `XINFO STREAM`：顶层标量字段 + 首尾条目（`first-entry`/`last-entry`）。
 * 其余嵌套细节（groups/FULL 等）走 `raw()`。
 */
public class StreamInfo {
    public let length: Int64
    public let groups: Int64
    public let firstEntry: ?StreamEntry
    public let lastEntry: ?StreamEntry
    private let rawReply: Reply

    protected init(length: Int64, groups: Int64, firstEntry: ?StreamEntry,
                   lastEntry: ?StreamEntry, rawReply: Reply) {
        this.length = length
        this.groups = groups
        this.firstEntry = firstEntry
        this.lastEntry = lastEntry
        this.rawReply = rawReply
    }

    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}

/**
 * `XAUTOCLAIM`：`[next-id, entries, deleted-ids]` 三元组。
 * `JUSTID` 选项已从参数表排除（否则 entries 位置返回的是 id 字符串而非条目，形状不同）。
 */
public class AutoClaimResult {
    public let nextId: String
    public let entries: ArrayList<StreamEntry>
    public let deletedIds: ArrayList<String>
    private let rawReply: Reply

    protected init(nextId: String, entries: ArrayList<StreamEntry>,
                   deletedIds: ArrayList<String>, rawReply: Reply) {
        this.nextId = nextId
        this.entries = entries
        this.deletedIds = deletedIds
        this.rawReply = rawReply
    }

    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}


/** `XPENDING` 扩展形态的单条待处理记录。 */
public class XPendingEntry {
    public let id: String
    public let consumer: String
    public let idleMs: Int64
    public let deliveries: Int64
    private let rawReply: Reply

    protected init(id: String, consumer: String, idleMs: Int64, deliveries: Int64, rawReply: Reply) {
        this.id = id
        this.consumer = consumer
        this.idleMs = idleMs
        this.deliveries = deliveries
        this.rawReply = rawReply
    }

    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}

/**
 * `XPENDING` 的统一结果：默认汇总形态填充 `count`/`minId`/`maxId`/`consumers`，
 * 扩展形态（带 start/end/count）把逐条记录放进 `entries`。
 */
public class XPendingResult {
    public let count: Int64
    public let minId: ?String
    public let maxId: ?String
    public let consumers: ArrayList<(String, Int64)>
    public let entries: ArrayList<XPendingEntry>
    private let rawReply: Reply

    protected init(count: Int64, minId: ?String, maxId: ?String,
                   consumers: ArrayList<(String, Int64)>, entries: ArrayList<XPendingEntry>,
                   rawReply: Reply) {
        this.count = count
        this.minId = minId
        this.maxId = maxId
        this.consumers = consumers
        this.entries = entries
        this.rawReply = rawReply
    }

    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}
