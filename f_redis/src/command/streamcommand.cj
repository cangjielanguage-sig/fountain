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


public interface StreamCommand {
    func xack(key: String, group: String, ids: Array<String>): Int64
    func xackdel(key: String, group: String, idsIds: Array<String>, keepref!: Bool, delref!: Bool, acked!: Bool): ArrayList<Int64>
    func xadd(key: String, fields: Array<(String, String)>, nomkstream!: Bool, keepref!: Bool, delref!: Bool, acked!: Bool, idmpautoPid!: ?String, idmpPid!: ?String, idmpIid!: ?String, maxlen!: Bool, minid!: Bool, equal!: Bool, approximately!: Bool, threshold!: ?String, limitCount!: ?Int64, autoId!: Bool, id!: ?String): ?String
    func xautoclaim(key: String, group: String, consumer: String, minIdleTime: Int64, start: String, count!: ?Int64, justid!: Bool): PendingReply
    func xcfgset(key: String, idmpDuration!: ?Int64, idmpMaxsize!: ?Int64): Bool
    func xclaim(key: String, group: String, consumer: String, minIdleTime: Int64, ids: Array<String>, idleMs!: ?Int64, timeUnixTimeMilliseconds!: ?Int64, retrycountCount!: ?Int64, force!: Bool, justid!: Bool, lastid!: ?String): PendingReply
    func xdel(key: String, ids: Array<String>): Int64
    func xdelex(key: String, idsIds: Array<String>, keepref!: Bool, delref!: Bool, acked!: Bool): ArrayList<Int64>
    func xgroup(args: Array<String>): PendingReply
    func xgroupCreate(key: String, group: String, id!: ?String, newId!: Bool, mkstream!: Bool, entriesread!: ?Int64): Bool
    func xgroupCreateconsumer(key: String, group: String, consumer: String): Int64
    func xgroupDelconsumer(key: String, group: String, consumer: String): Int64
    func xgroupDestroy(key: String, group: String): Bool
    func xgroupHelp(): ArrayList<String>
    func xgroupSetid(key: String, group: String, id!: ?String, newId!: Bool, entriesread!: ?Int64): Bool
    func xidmprecord(key: String, pid: String, iid: String, streamId: String): Bool
    func xinfo(args: Array<String>): PendingReply
    func xinfoConsumers(key: String, group: String): ArrayList<HashMap<String, String>>
    func xinfoGroups(key: String): ArrayList<HashMap<String, String>>
    func xinfoHelp(): ArrayList<String>
    func xinfoStream(key: String, full!: Bool, count!: ?Int64): StreamInfo
    func xlen(key: String): Int64
    func xnack(key: String, group: String, idsIds: Array<String>, silent!: Bool, fail!: Bool, fatal!: Bool, retrycountCount!: ?Int64, force!: Bool): ArrayList<Int64>
    func xpending(key: String, group: String, idleMinIdleTime!: ?Int64, start!: ?String, end!: ?String, count!: ?Int64, consumer!: ?String): HashMap<String, String>
    func xrange(key: String, start: String, end: String, count!: ?Int64): ArrayList<StreamEntry>
    func xread(streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64, maxcount!: ?Int64, maxsize!: ?Int64, blockMilliseconds!: ?Int64): ArrayList<StreamRead>
    func xreadgroup(group: String, groupConsumer: String, streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64, maxcount!: ?Int64, maxsize!: ?Int64, blockMilliseconds!: ?Int64, claimMinIdleTime!: ?Int64, noack!: Bool): ArrayList<StreamRead>
    func xrevrange(key: String, end: String, start: String, count!: ?Int64): ArrayList<StreamEntry>
    func xsetid(key: String, lastId: String, entriesAdded!: ?Int64, maxDeletedId!: ?String): Bool
    func xtrim(key: String, threshold: String, maxlen!: Bool, minid!: Bool, equal!: Bool, approximately!: Bool, limitCount!: ?Int64, keepref!: Bool, delref!: Bool, acked!: Bool): Int64
}
