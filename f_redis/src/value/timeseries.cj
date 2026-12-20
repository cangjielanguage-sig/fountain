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

/** 时序采样点：`TS.GET`/`TS.RANGE`/`TS.MRANGE` 的元素（时间戳毫秒 + 值）。 */
public class TsSample {
    public let timestamp: Int64
    public let value: Float64
    private let rawReply: Reply

    protected init(timestamp: Int64, value: Float64, rawReply: Reply) {
        this.timestamp = timestamp
        this.value = value
        this.rawReply = rawReply
    }

    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}
