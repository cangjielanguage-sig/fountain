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

/** 集群节点：`CLUSTER SLOTS`/`CLUSTER REPLICAS` 回复里的节点描述。 */
public class ClusterNode {
    public let id: String
    public let host: String
    public let port: Int64
    private let rawReply: Reply

    protected init(id: String, host: String, port: Int64, rawReply: Reply) {
        this.id = id
        this.host = host
        this.port = port
        this.rawReply = rawReply
    }

    public func endpoint(): String {
        return host + ":" + port.toString()
    }

    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}

/** 槽区间：`[start, end, 主节点, 从节点...]`。 */
public class ClusterSlot {
    public let start: Int64
    public let end: Int64
    public let master: ClusterNode
    public let replicas: ArrayList<ClusterNode>
    private let rawReply: Reply

    protected init(start: Int64, end: Int64, master: ClusterNode,
                   replicas: ArrayList<ClusterNode>, rawReply: Reply) {
        this.start = start
        this.end = end
        this.master = master
        this.replicas = replicas
        this.rawReply = rawReply
    }

    public func contains(slot: Int64): Bool {
        return slot >= start && slot <= end
    }

    public func raw(): PendingReply {
        return PendingReply(rawReply)
    }
}
