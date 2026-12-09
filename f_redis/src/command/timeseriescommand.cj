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


public interface TimeSeriesCommand {
    func tsAdd(key: String, timestamp: String, value: Float64, retentionPeriod!: ?Int64, eNCODING!: Bool, cOMPRESSED!: Bool, uNCOMPRESSED!: Bool, chunkSizeSize!: ?Int64, dUPLICATEPOLICY!: Bool, bLOCK!: ?Duration, fIRST!: Bool, lAST!: Bool, mIN!: Bool, mAX!: Bool, sUM!: Bool, oNDUPLICATE!: Bool, bLOCK2!: ?Duration, fIRST2!: Bool, lAST2!: Bool, mIN2!: Bool, mAX2!: Bool, sUM2!: Bool, iGNORE!: Bool, ignoreMaxTimediff!: ?Int64, ignoreMaxValDiff!: ?Float64, lABELS!: Bool, labels!: Array<(String, String)>): Int64
    func tsAlter(key: String, retentionPeriod!: ?Int64, chunkSizeSize!: ?Int64, dUPLICATEPOLICY!: Bool, bLOCK!: ?Duration, fIRST!: Bool, lAST!: Bool, mIN!: Bool, mAX!: Bool, sUM!: Bool, iGNORE!: Bool, ignoreMaxTimediff!: ?Int64, ignoreMaxValDiff!: ?Float64, lABELS!: Bool, labels!: Array<(String, String)>): Bool
    func tsCreate(key: String, retentionPeriod!: ?Int64, eNCODING!: Bool, cOMPRESSED!: Bool, uNCOMPRESSED!: Bool, chunkSizeSize!: ?Int64, dUPLICATEPOLICY!: Bool, bLOCK!: ?Duration, fIRST!: Bool, lAST!: Bool, mIN!: Bool, mAX!: Bool, sUM!: Bool, iGNORE!: Bool, ignoreMaxTimediff!: ?Int64, ignoreMaxValDiff!: ?Float64, lABELS!: Bool, labels!: Array<(String, String)>): Bool
    func tsCreaterule(sourceKey: String, destKey: String, bucketDuration: Int64, aGGREGATION!: Bool, avg!: Bool, sum!: Bool, min!: Bool, max!: Bool, range!: Bool, count!: Bool, first!: Bool, last!: Bool, stdP!: Bool, stdS!: Bool, varP!: Bool, varS!: Bool, twa!: Bool, countnan!: Bool, countall!: Bool, alignTimestamp!: ?Int64): Bool
    func tsDecrby(key: String, subtrahend: Float64, timestampToken!: Bool, timestamp!: ?String, retentionToken!: Bool, retentionPeriod!: ?Int64, encodingToken!: Bool, compressed!: Bool, uncompressed!: Bool, chunkSizeToken!: Bool, size!: ?Int64, duplicatePolicyToken!: Bool, bLOCK!: ?Duration, fIRST!: Bool, lAST!: Bool, mIN!: Bool, mAX!: Bool, sUM!: Bool, ignoreToken!: Bool, ignoreMaxTimeDiff!: ?Int64, ignoreMaxValDiff!: ?Float64, labelsToken!: Bool, labels!: Array<(String, String)>): Int64
    func tsDel(key: String, fromTimestamp: Int64, toTimestamp: Int64): Int64
    func tsDeleterule(sourceKey: String, destKey: String): Bool
    func tsGet(key: String, latest!: Bool): ?TsSample
    func tsIncrby(key: String, addend: Float64, timestampToken!: Bool, timestamp!: ?String, retentionToken!: Bool, retentionPeriod!: ?Int64, encodingToken!: Bool, cOMPRESSED!: Bool, uNCOMPRESSED!: Bool, chunkSizeToken!: Bool, size!: ?Int64, duplicatePolicyToken!: Bool, bLOCK!: ?Duration, fIRST!: Bool, lAST!: Bool, mIN!: Bool, mAX!: Bool, sUM!: Bool, ignoreToken!: Bool, ignoreMaxTimeDiff!: ?Int64, ignoreMaxValDiff!: ?Float64, labelsToken!: Bool, labels!: Array<(String, String)>): Int64
    func tsInfo(key: String, dEBUG!: Bool): PendingReply
    func tsMadd(key: String, timestamp: String, value: Float64): ArrayList<Int64>
    func tsMget(filterExprs: Array<String>, latest!: Bool, withlabels!: Bool, selectedLabelsToken!: Bool, labels!: Array<String>, filterToken!: Bool): PendingReply
    func tsMrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, lATEST!: Bool, fILTERBYTS!: Bool, timestamps!: Array<String>, fILTERBYVALUE!: Bool, min!: ?Float64, max!: ?Float64, wITHLABELS!: Bool, sELECTEDLABELS!: Bool, labels!: Array<String>, count!: ?Int64, alignment!: ?String, aGGREGATION!: Bool, aggregators!: ?String, bucketDuration!: ?Int64, mid!: Bool, start!: Bool, end!: Bool, arg!: Bool, arg2!: Bool, arg3!: Bool, eMPTY!: Bool, fILTER!: Bool, gROUPBY!: Bool, label!: ?String, rEDUCE!: Bool, avg!: Bool, sum!: Bool, min2!: Bool, max2!: Bool, range!: Bool, count2!: Bool, first!: Bool, last!: Bool, stdP!: Bool, stdS!: Bool, varP!: Bool, varS!: Bool, twa!: Bool, countnan!: Bool, countall!: Bool, eXCLUDEEMPTY!: Bool): ArrayList<TsSample>
    func tsMrevrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, lATEST!: Bool, fILTERBYTS!: Bool, timestamps!: Array<String>, fILTERBYVALUE!: Bool, min!: ?Float64, max!: ?Float64, wITHLABELS!: Bool, sELECTEDLABELS!: Bool, labels!: Array<String>, count!: ?Int64, alignment!: ?String, aGGREGATION!: Bool, aggregators!: ?String, bucketDuration!: ?Int64, mid!: Bool, start!: Bool, end!: Bool, arg!: Bool, arg2!: Bool, arg3!: Bool, eMPTY!: Bool, fILTER!: Bool, gROUPBY!: Bool, label!: ?String, rEDUCE!: Bool, avg!: Bool, sum!: Bool, min2!: Bool, max2!: Bool, range!: Bool, count2!: Bool, first!: Bool, last!: Bool, stdP!: Bool, stdS!: Bool, varP!: Bool, varS!: Bool, twa!: Bool, countnan!: Bool, countall!: Bool, eXCLUDEEMPTY!: Bool): ArrayList<TsSample>
    func tsNrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool, filterByTsToken!: Bool, ts!: Array<Int64>, filterByValueToken!: Bool, min!: ?Float64, max!: ?Float64, countToken!: Bool, count!: ?Int64, alignToken!: Bool, align!: ?String, aggregation!: Bool, aggregators!: ?String, bucketDuration!: ?Int64, buckettimestampToken!: Bool, start!: Bool, start2!: Bool, end!: Bool, end2!: Bool, mid!: Bool, mid2!: Bool, emptyToken!: Bool): PendingReply
    func tsNrevrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool, filterByTsToken!: Bool, ts!: Array<Int64>, filterByValueToken!: Bool, min!: ?Float64, max!: ?Float64, countToken!: Bool, count!: ?Int64, alignToken!: Bool, align!: ?String, aggregation!: Bool, aggregators!: ?String, bucketDuration!: ?Int64, buckettimestampToken!: Bool, start!: Bool, start2!: Bool, end!: Bool, end2!: Bool, mid!: Bool, mid2!: Bool, emptyToken!: Bool): PendingReply
    func tsQueryindex(filterExprs: Array<String>): ArrayList<String>
    func tsQuerylabels(lABELS!: Bool, vALUES!: Bool, label!: ?String, fILTER!: Bool, filterExprs!: Array<String>): ArrayList<String>
    func tsRange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool, filterByTsToken!: Bool, ts!: Array<Int64>, filterByValueToken!: Bool, min!: ?Float64, max!: ?Float64, countToken!: Bool, count!: ?Int64, alignToken!: Bool, align!: ?String, aggregation!: Bool, aggregators!: ?String, bucketDuration!: ?Int64, buckettimestampToken!: Bool, start!: Bool, start2!: Bool, end!: Bool, end2!: Bool, mid!: Bool, mid2!: Bool, emptyToken!: Bool): ArrayList<TsSample>
    func tsRead(key: String, timestamp: String, blockMilliseconds!: ?Int64, minCount!: ?Int64, maxCount!: ?Int64): PendingReply
    func tsRevrange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool, filterByTsToken!: Bool, ts!: Array<Int64>, filterByValueToken!: Bool, min!: ?Float64, max!: ?Float64, countToken!: Bool, count!: ?Int64, alignToken!: Bool, align!: ?String, aggregation!: Bool, aggregators!: ?String, bucketDuration!: ?Int64, buckettimestampToken!: Bool, start!: Bool, start2!: Bool, end!: Bool, end2!: Bool, mid!: Bool, mid2!: Bool, emptyToken!: Bool): ArrayList<TsSample>
}
