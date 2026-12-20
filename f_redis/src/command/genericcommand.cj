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


public interface GenericCommand {
    func bless(args: Array<String>): PendingReply
    func blessClear(key: String, noEvict!: Bool): Bool
    func blessGet(key: String): String
    func blessScan(cursor: Int64, noEvict!: Bool, count!: ?Int64): (Int64, ArrayList<String>)
    func blessSet(key: String, noEvict!: Bool): Bool
    func copy(source: String, destination: String, dbDestinationDb!: ?Int64, replace!: Bool): Bool
    func del(keys: Array<String>): Int64
    func dump(key: String): String
    func exists(keys: Array<String>): Int64
    func expire(key: String, seconds: Int64, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): Bool
    func expireat(key: String, unixTimeSeconds: Int64, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): Bool
    func expiretime(key: String): Int64
    func keys(pattern: String): ArrayList<String>
    func migrate(host: String, port: Int64, destinationDb: Int64, timeout: Duration, key!: ?String, emptyString!: Bool, copy!: Bool, replace!: Bool, auth!: ?String, auth2Username!: ?String, auth2Password!: ?String, keys!: Array<String>): Bool
    func move(key: String, db: Int64): Bool
    func object(args: Array<String>): PendingReply
    func objectEncoding(key: String): ?String
    func objectFreq(key: String): Int64
    func objectHelp(): ArrayList<String>
    func objectIdletime(key: String): Int64
    func objectRefcount(key: String): Int64
    func persist(key: String): Bool
    func pexpire(key: String, milliseconds: Int64, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): Bool
    func pexpireat(key: String, unixTimeMilliseconds: Int64, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): Bool
    func pexpiretime(key: String): Int64
    func pttl(key: String): Int64
    func randomkey(): ?String
    func rename(key: String, newkey: String): Bool
    func renamenx(key: String, newkey: String): Bool
    func restore(key: String, ttl: Int64, serializedValue: String, replace!: Bool, absttl!: Bool, idletimeSeconds!: ?Int64, frequency!: ?Int64): Bool
    func scan(cursor: Int64, matchCmdPattern!: ?String, count!: ?Int64, typeCmd!: ?String): (Int64, ArrayList<String>)
    func sort(key: String, byPattern!: ?String, limitOffset!: ?Int64, limitCount!: ?Int64, getPatterns!: Array<String>, asc!: Bool, desc!: Bool, alphaSorting!: Bool): ArrayList<String>
    func sortRo(key: String, byPattern!: ?String, limitOffset!: ?Int64, limitCount!: ?Int64, getPatterns!: Array<String>, asc!: Bool, desc!: Bool, alphaSorting!: Bool): ArrayList<String>
    func touch(keys: Array<String>): Int64
    func ttl(key: String): Int64
    func typeCmd(key: String): String
    func unlink(keys: Array<String>): Int64
    func wait(numreplicas: Int64, timeout: Duration): Int64
    func waitaof(numlocal: Int64, numreplicas: Int64, timeout: Duration): ArrayList<Int64>
    func sortStore(key: String, destination: String, byPattern!: ?String, limitOffset!: ?Int64, limitCount!: ?Int64, getPatterns!: Array<String>, asc!: Bool, desc!: Bool, alphaSorting!: Bool): Int64
}
