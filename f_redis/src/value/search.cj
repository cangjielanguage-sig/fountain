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
 * 一条检索命中（design §13.10 决策 A：统一结构 + 可选字段）。
 *
 * `NOCONTENT` 时 `fields` 为空；`WITHSCORES`/`WITHPAYLOADS` 时对应值从字段里提取为 `Option`，
 * 原始键值对仍保留在 `fields` 中（调用方能同时看到"结构化"和"原始"两视图）。
 */
public class SearchDoc {
    public let id: String
    public let fields: ArrayList<(String, String)>
    public let score: ?Float64
    public let payload: ?String
    private let rawReply: Reply

    protected init(id: String, fields: ArrayList<(String, String)>,
                   score: ?Float64, payload: ?String, rawReply: Reply) {
        this.id = id
        this.fields = fields
        this.score = score
        this.payload = payload
        this.rawReply = rawReply
    }

    public func field(name: String): ?String {
        for ((k, v) in fields) {
            if (k == name) {
                return Some(v)
            }
        }
        return None
    }

    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}

/** 一次检索的结果：总数 + 命中列表。 */
public class SearchResult {
    public let total: Int64
    public let docs: ArrayList<SearchDoc>
    private let rawReply: Reply

    protected init(total: Int64, docs: ArrayList<SearchDoc>, rawReply: Reply) {
        this.total = total
        this.docs = docs
        this.rawReply = rawReply
    }

    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}
