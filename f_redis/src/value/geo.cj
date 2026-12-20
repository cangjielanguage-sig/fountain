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

import fountain::f_redis.resp.Reply

/**
 * 地理检索命中（决策 A 的统一结构）：`WITH*` 开关决定哪些字段有值。
 *
 * 不按 2³ 种开关组合拆 8 个方法——`dist`/`coords` 用 `Option` 表达"这次是否请求了"。
 */
public class GeoResult {
    public let member: String
    public let dist: ?Float64
    public let coords: ?(Float64, Float64)
    private let rawReply: Reply

    protected init(member: String, dist: ?Float64, coords: ?(Float64, Float64), rawReply: Reply) {
        this.member = member
        this.dist = dist
        this.coords = coords
        this.rawReply = rawReply
    }

    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}
