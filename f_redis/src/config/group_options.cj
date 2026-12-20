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
package fountain::f_redis.config

/**
 * 多节点客户端（`MultiPool` / `SentinelClient` / `ClusterClient` 等）**共用**的组级选项。
 *
 * 存在的理由：`broadcastConcurrent` 这类"整组行为"的开关，如果每个客户端各加一个
 * 同名参数，语义会随着实现漂移（默认值、生效范围都可能不一致）。集中成一个值对象后，
 * 新客户端只声明"接受 `GroupOptions`"，不需要再复制一份参数定义。
 */
public class GroupOptions {
    /** 无键命令（`FLUSHALL`/`SCRIPT LOAD`）是否并发下发到全部节点。 */
    public let broadcastConcurrent: Bool

    public init(broadcastConcurrent!: Bool = false) {
        this.broadcastConcurrent = broadcastConcurrent
    }
}
