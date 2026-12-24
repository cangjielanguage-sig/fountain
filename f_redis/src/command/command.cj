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


public interface Command <: Resource & StringCommand & HashCommand & ListCommand & SetCommand & SortedSetCommand & StreamCommand & BitmapCommand & ArrayCommand & HyperLogLogCommand & GeospatialCommand & JsonCommand & SearchCommand & TimeSeriesCommand & VectorSetCommand & PubSubCommand & TransactionCommand & ScriptingCommand & ConnectionCommand & ServerCommand & ClusterCommand & GenericCommand & BloomCommand {
    /** 按 pattern 扫描并分批删除匹配键，返回实际删除键数。 */
    func delKeys(scanSize: Int64, pattern: String): Int64

    /** 等价于 delKeys(100000, pattern)。 */
    func delKeys(pattern: String): Int64 {
        delKeys(100000, pattern)
    }
}
