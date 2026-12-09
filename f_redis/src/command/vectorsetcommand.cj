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
package fountain::f_redis.command

import std.collection.{ArrayList, HashMap, HashSet}
import fountain::f_data.json.JsonValue
import fountain::f_redis.exception.UnavailableNodeException
import fountain::f_redis.value.*


public interface VectorSetCommand {
    func vadd(key: String, vector: String, element: String, reduceDim!: ?Int64, fp32!: Bool, values!: Bool, cas!: Bool, noquant!: Bool, bin!: Bool, q8!: Bool, efBuildExplorationFactor!: ?Int64, setattrAttributes!: ?String, numlinks!: ?Int64): Bool
    func vcard(key: String): Int64
    func vdim(key: String): Int64
    func vemb(key: String, element: String, raw!: Bool): PendingReply
    func vgetattr(key: String, element: String): ?String
    func vinfo(key: String): HashMap<String, String>
    func vismember(key: String, element: String): Bool
    func vlinks(key: String, element: String, withscores!: Bool): PendingReply
    func vrandmember(key: String, count!: ?Int64): PendingReply
    func vrange(key: String, start: String, end: String, count!: ?Int64): ArrayList<String>
    func vrem(key: String, element: String): Bool
    func vsetattr(key: String, element: String, json: String): Bool
    func vsim(key: String, vectorOrElement: String, ele!: Bool, fp32!: Bool, values!: Bool, withscores!: Bool, withattribs!: Bool, count!: ?Int64, epsilonMaxDistance!: ?Float64, efSearchExplorationFactor!: ?Int64, filterExpression!: ?String, maxFilteringEffort!: ?Int64, truth!: Bool, nothread!: Bool): PendingReply
}
