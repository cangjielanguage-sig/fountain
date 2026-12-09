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


public interface JsonCommand {
    func jsonArrappend(key: String, path: String, jsons: Array<String>): PendingReply
    func jsonArrindex(key: String, path: String, jsonValue: String, start!: ?Int64, stop!: ?Int64): PendingReply
    func jsonArrinsert(key: String, path: String, index: Int64, jsons: Array<String>): PendingReply
    func jsonArrlen(key: String, path!: ?String): PendingReply
    func jsonArrpop(key: String, formatSTRINGS!: Bool, formatEXPAND1!: Bool, formatEXPAND!: Bool, path!: ?String, index!: ?Int64): PendingReply
    func jsonArrtrim(key: String, path: String, start: Int64, stop: Int64): PendingReply
    func jsonClear(key: String, path!: ?String): PendingReply
    func jsonDebug(memory!: Bool, help!: Bool, key!: ?String, path!: ?String): PendingReply
    func jsonDel(key: String, path!: ?String): PendingReply
    func jsonForget(key: String, path!: ?String): PendingReply
    func jsonGet(key: String, indent!: ?String, newline!: ?String, space!: ?String, formatSTRING!: Bool, formatEXPAND1!: Bool, formatEXPAND!: Bool, paths!: Array<String>): PendingReply
    func jsonMerge(key: String, path: String, json: String, formatSTRING!: Bool, formatJSON!: Bool, formatBSON!: Bool): PendingReply
    func jsonMget(keys: Array<String>, path: String): PendingReply
    func jsonMset(key: String, path: String, json: String): PendingReply
    func jsonNumincrby(key: String, path: String, number: Float64): PendingReply
    func jsonNummultby(key: String, path: String, number: Float64): PendingReply
    func jsonNumpowby(key: String, path: String, number: Float64): PendingReply
    func jsonObjkeys(key: String, path!: ?String): PendingReply
    func jsonObjlen(key: String, path!: ?String): PendingReply
    func jsonResp(key: String, path!: ?String): PendingReply
    func jsonSet(key: String, path: String, json: String, nx!: Bool, xx!: Bool, fphaBF16!: Bool, fphaFP16!: Bool, fphaFP32!: Bool, fphaFP64!: Bool, formatSTRING!: Bool, formatJSON!: Bool, formatBSON!: Bool): PendingReply
    func jsonStrappend(key: String, jsonString: String, path!: ?String): PendingReply
    func jsonStrlen(key: String, path!: ?String): PendingReply
    func jsonToggle(key: String, path: String): PendingReply
    func jsonType(key: String, path!: ?String): PendingReply
}
