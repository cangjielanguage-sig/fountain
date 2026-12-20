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
    func tsAdd(key: String, timestamp: String, value: Float64, retentionPeriod!: ?Int64, encodingCOMPRESSED!: Bool, encodingUNCOMPRESSED!: Bool, chunkSizeSize!: ?Int64, duplicatePolicyBLOCK!: Bool, duplicatePolicyFIRST!: Bool, duplicatePolicyLAST!: Bool, duplicatePolicyMIN!: Bool, duplicatePolicyMAX!: Bool, duplicatePolicySUM!: Bool, onDuplicateBLOCK!: Bool, onDuplicateFIRST!: Bool, onDuplicateLAST!: Bool, onDuplicateMIN!: Bool, onDuplicateMAX!: Bool, onDuplicateSUM!: Bool, ignoreMaxTimediff!: ?Int64, ignoreMaxValDiff!: ?Float64, labelsLabels!: Array<(String, String)>): Int64
    func tsAlter(key: String, retentionPeriod!: ?Int64, chunkSizeSize!: ?Int64, duplicatePolicyBLOCK!: Bool, duplicatePolicyFIRST!: Bool, duplicatePolicyLAST!: Bool, duplicatePolicyMIN!: Bool, duplicatePolicyMAX!: Bool, duplicatePolicySUM!: Bool, ignoreMaxTimediff!: ?Int64, ignoreMaxValDiff!: ?Float64, labelsLabels!: Array<(String, String)>): Bool
    func tsCreate(key: String, retentionPeriod!: ?Int64, encodingCOMPRESSED!: Bool, encodingUNCOMPRESSED!: Bool, chunkSizeSize!: ?Int64, duplicatePolicyBLOCK!: Bool, duplicatePolicyFIRST!: Bool, duplicatePolicyLAST!: Bool, duplicatePolicyMIN!: Bool, duplicatePolicyMAX!: Bool, duplicatePolicySUM!: Bool, ignoreMaxTimediff!: ?Int64, ignoreMaxValDiff!: ?Float64, labelsLabels!: Array<(String, String)>): Bool
    func tsCreaterule(sourceKey: String, destKey: String, aggregationBucketDuration: Int64, aggregationAvg!: Bool, aggregationSum!: Bool, aggregationMin!: Bool, aggregationMax!: Bool, aggregationRange!: Bool, aggregationCount!: Bool, aggregationFirst!: Bool, aggregationLast!: Bool, aggregationStdP!: Bool, aggregationStdS!: Bool, aggregationVarP!: Bool, aggregationVarS!: Bool, aggregationTwa!: Bool, aggregationCountnan!: Bool, aggregationCountall!: Bool, alignTimestamp!: ?Int64): Bool
    func tsDecrby(key: String, subtrahend: Float64, timestamp!: ?String, retentionPeriod!: ?Int64, encodingCompressed!: Bool, encodingUncompressed!: Bool, chunkSizeSize!: ?Int64, duplicatePolicyBLOCK!: Bool, duplicatePolicyFIRST!: Bool, duplicatePolicyLAST!: Bool, duplicatePolicyMIN!: Bool, duplicatePolicyMAX!: Bool, duplicatePolicySUM!: Bool, ignoreMaxTimeDiff!: ?Int64, ignoreMaxValDiff!: ?Float64, labelsLabels!: Array<(String, String)>): Int64
    func tsDel(key: String, fromTimestamp: Int64, toTimestamp: Int64): Int64
    func tsDeleterule(sourceKey: String, destKey: String): Bool
    func tsGet(key: String, latest!: Bool): ?TsSample
    func tsIncrby(key: String, addend: Float64, timestamp!: ?String, retentionPeriod!: ?Int64, encodingCOMPRESSED!: Bool, encodingUNCOMPRESSED!: Bool, chunkSizeSize!: ?Int64, duplicatePolicyBLOCK!: Bool, duplicatePolicyFIRST!: Bool, duplicatePolicyLAST!: Bool, duplicatePolicyMIN!: Bool, duplicatePolicyMAX!: Bool, duplicatePolicySUM!: Bool, ignoreMaxTimeDiff!: ?Int64, ignoreMaxValDiff!: ?Float64, labelsLabels!: Array<(String, String)>): Int64
    func tsInfo(key: String, debug!: Bool): PendingReply
    func tsMadd(ktvs: Array<(String, String, Float64)>): ArrayList<Int64>
    func tsMget(filterExprs: Array<String>, latest!: Bool, withlabels!: Bool, selectedLabelsLabels!: Array<String>, filterToken!: Bool): PendingReply
    func tsMrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, latest!: Bool, filterByTsTimestamps!: Array<String>, filterByValueMin!: ?Float64, filterByValueMax!: ?Float64, withlabels!: Bool, selectedLabelsLabels!: Array<String>, count!: ?Int64, alignment!: ?String, aggregationAggregators!: ?String, aggregationBucketDuration!: ?Int64, aggregationMid!: Bool, aggregationStart!: Bool, aggregationEnd!: Bool, aggregation!: Bool, aggregation2!: Bool, aggregation3!: Bool, aggregationEMPTY!: Bool, groupbyLabel!: ?String, groupbyREDUCE!: Bool, groupbyAvg!: Bool, groupbySum!: Bool, groupbyMin!: Bool, groupbyMax!: Bool, groupbyRange!: Bool, groupbyCount!: Bool, groupbyFirst!: Bool, groupbyLast!: Bool, groupbyStdP!: Bool, groupbyStdS!: Bool, groupbyVarP!: Bool, groupbyVarS!: Bool, groupbyTwa!: Bool, groupbyCountnan!: Bool, groupbyCountall!: Bool, excludeempty!: Bool): ArrayList<TsSample>
    func tsMrevrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, latest!: Bool, filterByTsTimestamps!: Array<String>, filterByValueMin!: ?Float64, filterByValueMax!: ?Float64, withlabels!: Bool, selectedLabelsLabels!: Array<String>, count!: ?Int64, alignment!: ?String, aggregationAggregators!: ?String, aggregationBucketDuration!: ?Int64, aggregationMid!: Bool, aggregationStart!: Bool, aggregationEnd!: Bool, aggregation!: Bool, aggregation2!: Bool, aggregation3!: Bool, aggregationEMPTY!: Bool, groupbyLabel!: ?String, groupbyREDUCE!: Bool, groupbyAvg!: Bool, groupbySum!: Bool, groupbyMin!: Bool, groupbyMax!: Bool, groupbyRange!: Bool, groupbyCount!: Bool, groupbyFirst!: Bool, groupbyLast!: Bool, groupbyStdP!: Bool, groupbyStdS!: Bool, groupbyVarP!: Bool, groupbyVarS!: Bool, groupbyTwa!: Bool, groupbyCountnan!: Bool, groupbyCountall!: Bool, excludeempty!: Bool): ArrayList<TsSample>
    func tsNrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool, filterByTsTs!: Array<Int64>, filterByValueMin!: ?Float64, filterByValueMax!: ?Float64, count!: ?Int64, align!: ?String, aggregation!: Bool, aggregators!: ?String, bucketDuration!: ?Int64, buckettimestampStart!: Bool, buckettimestampStart2!: Bool, buckettimestampEnd!: Bool, buckettimestampEnd2!: Bool, buckettimestampMid!: Bool, buckettimestampMid2!: Bool, emptyToken!: Bool): PendingReply
    func tsNrevrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool, filterByTsTs!: Array<Int64>, filterByValueMin!: ?Float64, filterByValueMax!: ?Float64, count!: ?Int64, align!: ?String, aggregation!: Bool, aggregators!: ?String, bucketDuration!: ?Int64, buckettimestampStart!: Bool, buckettimestampStart2!: Bool, buckettimestampEnd!: Bool, buckettimestampEnd2!: Bool, buckettimestampMid!: Bool, buckettimestampMid2!: Bool, emptyToken!: Bool): PendingReply
    func tsQueryindex(filterExprs: Array<String>): ArrayList<String>
    func tsQuerylabels(labels!: Bool, valuesLabel!: ?String, filterExprs!: Array<String>): ArrayList<String>
    func tsRange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool, filterByTsTs!: Array<Int64>, filterByValueMin!: ?Float64, filterByValueMax!: ?Float64, count!: ?Int64, align!: ?String, aggregation!: Bool, aggregators!: ?String, bucketDuration!: ?Int64, buckettimestampStart!: Bool, buckettimestampStart2!: Bool, buckettimestampEnd!: Bool, buckettimestampEnd2!: Bool, buckettimestampMid!: Bool, buckettimestampMid2!: Bool, emptyToken!: Bool): ArrayList<TsSample>
    func tsRead(key: String, timestamp: String, blockMilliseconds!: ?Int64, minCount!: ?Int64, maxCount!: ?Int64): PendingReply
    func tsRevrange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool, filterByTsTs!: Array<Int64>, filterByValueMin!: ?Float64, filterByValueMax!: ?Float64, count!: ?Int64, align!: ?String, aggregation!: Bool, aggregators!: ?String, bucketDuration!: ?Int64, buckettimestampStart!: Bool, buckettimestampStart2!: Bool, buckettimestampEnd!: Bool, buckettimestampEnd2!: Bool, buckettimestampMid!: Bool, buckettimestampMid2!: Bool, emptyToken!: Bool): ArrayList<TsSample>
}
