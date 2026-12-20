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


public interface ScriptingCommand {
    func eval(script: String, keys!: Array<String>, args!: Array<String>): LuaValue
    func evalsha(sha1: String, keys!: Array<String>, args!: Array<String>): LuaValue
    func evalshaRo(sha1: String, keys!: Array<String>, args!: Array<String>): LuaValue
    func evalRo(script: String, keys!: Array<String>, args!: Array<String>): LuaValue
    func fcall(function: String, keys!: Array<String>, args!: Array<String>): LuaValue
    func fcallRo(function: String, keys!: Array<String>, args!: Array<String>): LuaValue
    func function(args: Array<String>): PendingReply
    func functionDelete(libraryName: String): Bool
    func functionDump(): Array<Byte>
    func functionFlush(async!: Bool, sync!: Bool): Bool
    func functionHelp(): ArrayList<String>
    func functionKill(): Bool
    func functionList(libraryNamePattern!: ?String, withcode!: Bool): ArrayList<HashMap<String, String>>
    func functionLoad(functionCode: String, replace!: Bool): String
    func functionRestore(serializedValue: String, flush!: Bool, append!: Bool, replace!: Bool): Bool
    func functionStats(): HashMap<String, String>
    func script(args: Array<String>): PendingReply
    func scriptDebug(yes!: Bool, sync!: Bool, no!: Bool): Bool
    func scriptExists(sha1s: Array<String>): ArrayList<Bool>
    func scriptFlush(async!: Bool, sync!: Bool): Bool
    func scriptHelp(): ArrayList<String>
    func scriptKill(): Bool
    func scriptLoad(script: String): String
}
