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


public interface BloomCommand {
    func bfAdd(key: String, item: String): Bool
    func bfCard(key: String): Int64
    func bfDebug(key: String): HashMap<String, String>
    func bfExists(key: String, item: String): Bool
    func bfInfo(key: String, capacityCapcaity!: Bool, sIZE!: Bool, fILTERS!: Bool, iTEMS!: Bool, eXPANSION!: Bool): HashMap<String, String>
    func bfInsert(key: String, items2: Array<String>, capacity!: ?Int64, error!: ?Float64, expansion!: ?Int64, nocreate!: Bool, nonscaling!: Bool, items!: Bool): ArrayList<Bool>
    func bfLoadchunk(key: String, iterator: Int64, data: String): Bool
    func bfMadd(key: String, items: Array<String>): ArrayList<Bool>
    func bfMexists(key: String, items: Array<String>): ArrayList<Bool>
    func bfReserve(key: String, errorRate: Float64, capacity: Int64, expansion!: ?Int64, nonscaling!: Bool): Bool
    func bfScandump(key: String, iterator: Int64): (Int64, Array<Byte>)
    func cfAdd(key: String, item: String): Bool
    func cfAddnx(key: String, item: String): Bool
    func cfCompact(key: String): Bool
    func cfCount(key: String, item: String): Int64
    func cfDebug(key: String): HashMap<String, String>
    func cfDel(key: String, item: String): Bool
    func cfExists(key: String, item: String): Bool
    func cfInfo(key: String): HashMap<String, String>
    func cfInsert(key: String, items2: Array<String>, capacity!: Bool, capacity2!: ?Int64, nocreate!: Bool, items!: Bool): ArrayList<Bool>
    func cfInsertnx(key: String, items2: Array<String>, capacity!: Bool, capacity2!: ?Int64, nocreate!: Bool, items!: Bool): ArrayList<Bool>
    func cfLoadchunk(key: String, iterator: Int64, data: String): Bool
    func cfMexists(key: String, items: Array<String>): ArrayList<Bool>
    func cfReserve(key: String, capacity: Int64, bucketsize!: ?Int64, maxiterations!: ?Int64, expansion!: ?Int64): Bool
    func cfScandump(key: String, iterator: Int64): (Int64, Array<Byte>)
    func cmsIncrby(key: String, items: Array<(String, Int64)>): Int64
    func cmsInfo(key: String): HashMap<String, String>
    func cmsInitbydim(key: String, width: Int64, depth: Int64, cellSize!: Bool, size!: ?Int64): Bool
    func cmsInitbyprob(key: String, error: Float64, probability: Float64, cellSize!: Bool, size!: ?Int64): Bool
    func cmsMerge(key: String, sources: Array<String>, weights!: Bool, weights2!: Array<Float64>): Bool
    func cmsQuery(key: String, items: Array<String>): Int64
    func tdigestAdd(key: String, values: Array<Float64>): Int64
    func tdigestByrank(key: String, ranks: Array<Float64>): Int64
    func tdigestByrevrank(key: String, reverseRanks: Array<Float64>): Int64
    func tdigestCdf(key: String, values: Array<Float64>): Float64
    func tdigestCreate(key: String, compressionToken!: Bool, compression!: ?Int64): Bool
    func tdigestInfo(key: String): HashMap<String, String>
    func tdigestMax(key: String): Int64
    func tdigestMerge(destinationKey: String, sourceKeys: Array<String>, compressionToken!: Bool, compression!: ?Int64, overrideCmd!: Bool): Bool
    func tdigestMin(key: String): Int64
    func tdigestQuantile(key: String, quantiles: Array<Float64>): ArrayList<Float64>
    func tdigestRank(key: String, values: Array<Float64>): Int64
    func tdigestReset(key: String): Bool
    func tdigestRevrank(key: String, values: Array<Float64>): Int64
    func tdigestTrimmedMean(key: String, lowCutQuantile: Float64, highCutQuantile: Float64): Float64
    func topkAdd(key: String, items: Array<String>): ArrayList<?String>
    func topkCount(key: String, items: Array<String>): ArrayList<Int64>
    func topkIncrby(key: String, items: Array<(String, Int64)>): ArrayList<?String>
    func topkInfo(key: String): HashMap<String, String>
    func topkList(key: String, withcount!: Bool): ArrayList<String>
    func topkQuery(key: String, items: Array<String>): ArrayList<Bool>
    func topkReserve(key: String, topk: Int64, width!: ?Int64, depth!: ?Int64, decay!: ?Float64): Bool
}
