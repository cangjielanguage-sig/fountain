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


public interface BitmapCommand {
    func bitconvert(key: String): PendingReply
    func bitcount(key: String, start!: ?Int64, end!: ?Int64, byte!: Bool, bit!: Bool): Int64
    func bitfield(key: String, getEncoding!: ?String, getOffset!: ?Int64, wrap!: Bool, sat!: Bool, fail!: Bool, setEncoding!: ?String, setOffset!: ?Int64, setValue!: ?Int64, incrbyEncoding!: ?String, incrbyOffset!: ?Int64, incrbyIncrement!: ?Int64): ArrayList<?Int64>
    func bitfieldRo(key: String, encodings!: Array<(String, Int64)>): ArrayList<?Int64>
    func bitop(destkey: String, keys: Array<String>, and!: Bool, or!: Bool, xor!: Bool, not!: Bool, diff!: Bool, diff1!: Bool, andor!: Bool, one!: Bool): Int64
    func bitpos(key: String, bit: Int64, start!: ?Int64, end!: ?Int64, byte!: Bool, bit2!: Bool): Int64
    func bitrangeintarray(key: String, start: Int64, end: Int64, byte!: Bool, bit!: Bool, limitCount!: ?Int64, zeros!: Bool): PendingReply
    func bitroarop(op: String, destkey: String, keys: Array<String>): PendingReply
    func getbit(key: String, offset: Int64): Int64
    func setbit(key: String, offset: Int64, value: Int64): Int64
    func bitfieldOps(key: String, ops: Array<BitfieldOp>): ArrayList<?Int64>
}
