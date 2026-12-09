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


public interface PubSubCommand {
    func psubscribe(patterns: Array<String>): Unit
    func publish(channel: String, message: String): Int64
    func pubsub(args: Array<String>): PendingReply
    func pubsubChannels(pattern!: ?String): ArrayList<String>
    func pubsubHelp(): ArrayList<String>
    func pubsubNumpat(): Int64
    func pubsubNumsub(channels!: Array<String>): ArrayList<(String, Int64)>
    func pubsubShardchannels(pattern!: ?String): ArrayList<String>
    func pubsubShardnumsub(shardchannels!: Array<String>): ArrayList<(String, Int64)>
    func punsubscribe(patterns!: Array<String>): Unit
    func spublish(shardchannel: String, message: String): Int64
    func ssubscribe(shardchannels: Array<String>): Unit
    func subscribe(channels: Array<String>): Unit
    func sunsubscribe(shardchannels!: Array<String>): Unit
    func unsubscribe(channels!: Array<String>): Unit
}
