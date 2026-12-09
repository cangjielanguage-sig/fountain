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


public interface ConnectionCommand {
    func auth(password: String, username!: ?String): Bool
    func client(args: Array<String>): PendingReply
    func clientCaching(yes!: Bool, no!: Bool): Bool
    func clientGetname(): ?String
    func clientGetredir(): Int64
    func clientHelp(): ArrayList<String>
    func clientId(): String
    func clientInfo(): String
    func clientKill(oldFormat!: ?String, idClientId!: ?Int64, normal!: Bool, master!: Bool, slave!: Bool, replica!: Bool, pubsub!: Bool, username!: ?String, addr!: ?String, laddr!: ?String, yes!: Bool, no!: Bool, maxage!: ?Int64): Int64
    func clientList(normal!: Bool, master!: Bool, replica!: Bool, pubsub!: Bool, idClientIds!: Array<Int64>): String
    func clientNoEvict(on!: Bool, off!: Bool): Bool
    func clientNoTouch(on!: Bool, off!: Bool): Bool
    func clientPause(timeout: Duration, write!: Bool, all!: Bool): Bool
    func clientReply(on!: Bool, off!: Bool, skip!: Bool): Bool
    func clientSetinfo(libname!: ?String, libver!: ?String): Bool
    func clientSetname(connectionName: String): Bool
    func clientTracking(on!: Bool, off!: Bool, redirectClientId!: ?Int64, prefixs!: Array<String>, bcast!: Bool, optin!: Bool, optout!: Bool, noloop!: Bool): Bool
    func clientTrackinginfo(): HashMap<String, String>
    func clientUnblock(clientId: Int64, timeout!: ?Duration, error!: Bool): Int64
    func clientUnpause(): Bool
    func echo(message: String): String
    func hello(protover!: ?Int64, authUsername!: ?String, authPassword!: ?String, setnameClientname!: ?String): HashMap<String, String>
    func ping(message!: ?String): String
    func quit(): Bool
    func reset(): Bool
    func select(index: Int64): Bool
}
