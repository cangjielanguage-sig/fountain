# 时间序列（RedisTimeSeries） · `TimeSeriesCommand`

RedisTimeSeries 模块的 `TS.*` 命令：建规则（`TS.CREATERULE`）、`TS.MADD`/`TS.RANGE`/`TS.MRANGE` 读写、压缩与保留策略。

- Redis 命令组：`timeseries`
- 返回类型：已定 **16** 条 / 待核定 **5** 条（`T`）
- 命令数：**21**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `TS.ADD` | `tsAdd` | `TS.ADD key timestamp value [RETENTION retentionPeriod] [ENCODING COMPRESSED \| UNCOMPRESSED] [CHUNK_SIZE size] [DUPLICATE_POLICY BLOCK \| FIRST \| LAST \| MIN \| MAX \| SUM] [ON_DUPLICATE BLOCK \| FIRST \| LAST \| MIN \| MAX \| SUM] [IGNORE ignoreMaxTimediff ignoreMaxValDiff] [LABELS label value ...]` | O(M) where M is the number of compaction rul… | `W · 1` | `Int64` | 1.0.0 |
| `TS.ALTER` | `tsAlter` | `TS.ALTER key [RETENTION retentionPeriod] [CHUNK_SIZE size] [DUPLICATE_POLICY BLOCK \| FIRST \| LAST \| MIN \| MAX \| SUM] [IGNORE ignoreMaxTimediff ignoreMaxValDiff] [LABELS [label value ...]]` | O(N) where N is the number of labels request… | `W · 1` | `Bool` | 1.0.0 |
| `TS.CREATE` | `tsCreate` | `TS.CREATE key [RETENTION retentionPeriod] [ENCODING COMPRESSED \| UNCOMPRESSED] [CHUNK_SIZE size] [DUPLICATE_POLICY BLOCK \| FIRST \| LAST \| MIN \| MAX \| SUM] [IGNORE ignoreMaxTimediff ignoreMaxValDiff] [LABELS [label value ...]]` | O(1) | `W · 1` | `Bool` | 1.0.0 |
| `TS.CREATERULE` | `tsCreaterule` | `TS.CREATERULE sourceKey destKey AGGREGATION avg \| sum \| min \| max \| range \| count \| first \| last \| std.p \| std.s \| var.p \| var.s \| twa \| countnan \| countall bucketDuration [alignTimestamp]` | O(1) | `W · 1,2` | `Bool` | 1.0.0 |
| `TS.DECRBY` | `tsDecrby` | `TS.DECRBY key subtrahend [TIMESTAMP timestamp] [RETENTION retentionPeriod] [ENCODING COMPRESSED \| UNCOMPRESSED] [CHUNK_SIZE size] [DUPLICATE_POLICY BLOCK \| FIRST \| LAST \| MIN \| MAX \| SUM] [IGNORE ignoreMaxTimeDiff ignoreMaxValDiff] [LABELS label value ...]` | O(M) when M is the amount of compaction rule… | `W · 1` | `Int64` | 1.0.0 |
| `TS.DEL` | `tsDel` | `TS.DEL key fromTimestamp toTimestamp` | O(N) where N is the number of data points th… | `W · 1` | `Int64` | 1.6.0 |
| `TS.DELETERULE` | `tsDeleterule` | `TS.DELETERULE sourceKey destKey` | O(1) | `W · 1,2` | `Bool` | 1.0.0 |
| `TS.GET` | `tsGet` | `TS.GET key LATEST` | O(1) | `R · 1` | `?TsSample` | 1.0.0 |
| `TS.INCRBY` | `tsIncrby` | `TS.INCRBY key addend [TIMESTAMP timestamp] [RETENTION retentionPeriod] [ENCODING COMPRESSED \| UNCOMPRESSED] [CHUNK_SIZE size] [DUPLICATE_POLICY BLOCK \| FIRST \| LAST \| MIN \| MAX \| SUM] [IGNORE ignoreMaxTimeDiff ignoreMaxValDiff] [LABELS label value ...]` | O(M) when M is the amount of compaction rule… | `W · 1` | `Int64` | 1.0.0 |
| `TS.INFO` | `tsInfo` | `TS.INFO key DEBUG` | O(1) | `R · 1` | `T`（待核定） | 1.0.0 |
| `TS.MADD` | `tsMadd` | `TS.MADD key timestamp value ...` | O(N*M) when N is the amount of series update… | `W · 1,4,…` | `ArrayList<Int64>` | 1.0.0 |
| `TS.MGET` | `tsMget` | `TS.MGET LATEST [WITHLABELS \| SELECTED_LABELS label ...] FILTER filterExpr ...` | O(n) where n is the number of time-series th… | `R · —` | `T`（待核定） | 1.0.0 |
| `TS.MRANGE` | `tsMrange` | `TS.MRANGE fromTimestamp toTimestamp LATEST [FILTER_BY_TS timestamp ... ...] [FILTER_BY_VALUE min max] [WITHLABELS \| SELECTED_LABELS label ...] [COUNT count] [[ALIGN alignment] AGGREGATION aggregators bucketDuration [BUCKETTIMESTAMP mid \| start \| end \| + \| - \| ~] EMPTY] FILTER filterExpr ... [GROUPBY label REDUCE avg \| sum \| min \| max \| range \| count \| first \| last \| std.p \| std.s \| var.p \| var.s \| twa \| countnan \| countall] EXCLUDEEMPTY` | O(n/m+k) where n = Number of data points, m… | `R · —` | `ArrayList<TsSample>` | 1.0.0 |
| `TS.MREVRANGE` | `tsMrevrange` | `TS.MREVRANGE fromTimestamp toTimestamp LATEST [FILTER_BY_TS timestamp ... ...] [FILTER_BY_VALUE min max] [WITHLABELS \| SELECTED_LABELS label ...] [COUNT count] [[ALIGN alignment] AGGREGATION aggregators bucketDuration [BUCKETTIMESTAMP mid \| start \| end \| + \| - \| ~] EMPTY] FILTER filterExpr ... [GROUPBY label REDUCE avg \| sum \| min \| max \| range \| count \| first \| last \| std.p \| std.s \| var.p \| var.s \| twa \| countnan \| countall] EXCLUDEEMPTY` | O(n/m+k) where n = Number of data points, m… | `R · —` | `ArrayList<TsSample>` | 1.4.0 |
| `TS.NRANGE` | `tsNrange` | `TS.NRANGE numkeys key ... fromTimestamp toTimestamp LATEST [FILTER_BY_TS ts ...] [FILTER_BY_VALUE min max] [COUNT count] [[ALIGN align] AGGREGATION aggregators bucketDuration [BUCKETTIMESTAMP start \| - \| end \| + \| mid \| ~] EMPTY]` | O(numkeys*(n/m+k) ) where n = Number of samp… | `R · num@1,key@2,+1` | `T`（待核定） | 8.10.0 |
| `TS.NREVRANGE` | `tsNrevrange` | `TS.NREVRANGE numkeys key ... fromTimestamp toTimestamp LATEST [FILTER_BY_TS ts ...] [FILTER_BY_VALUE min max] [COUNT count] [[ALIGN align] AGGREGATION aggregators bucketDuration [BUCKETTIMESTAMP start \| - \| end \| + \| mid \| ~] EMPTY]` | O(numkeys*(n/m+k) ) where n = Number of samp… | `R · num@1,key@2,+1` | `T`（待核定） | 8.10.0 |
| `TS.QUERYINDEX` | `tsQueryindex` | `TS.QUERYINDEX filterExpr ...` | O(n) where n is the number of time-series th… | `R · —` | `ArrayList<String>` | 1.0.0 |
| `TS.QUERYLABELS` | `tsQuerylabels` | `TS.QUERYLABELS LABELS \| VALUES label [FILTER filterExpr ...]` | O(n) where n is the number of time-series th… | `R · —` | `ArrayList<String>` | 8.10.0 |
| `TS.RANGE` | `tsRange` | `TS.RANGE key fromTimestamp toTimestamp LATEST [FILTER_BY_TS ts ...] [FILTER_BY_VALUE min max] [COUNT count] [[ALIGN align] AGGREGATION aggregators bucketDuration [BUCKETTIMESTAMP start \| - \| end \| + \| mid \| ~] EMPTY]` | O(n/m+k) where n = Number of data points, m… | `R · 1` | `ArrayList<TsSample>` | 1.0.0 |
| `TS.READ` | `tsRead` | `TS.READ key timestamp [BLOCK milliseconds min_count] [MAX_COUNT max_count]` | O(log(n) +k) where n is the number of sample… | `R · 1` | `T`（待核定） | 8.10.0 |
| `TS.REVRANGE` | `tsRevrange` | `TS.REVRANGE key fromTimestamp toTimestamp LATEST [FILTER_BY_TS ts ...] [FILTER_BY_VALUE min max] [COUNT count] [[ALIGN align] AGGREGATION aggregators bucketDuration [BUCKETTIMESTAMP start \| - \| end \| + \| mid \| ~] EMPTY]` | O(n/m+k) where n = Number of data points, m… | `R · 1` | `ArrayList<TsSample>` | 1.4.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface TimeSeriesCommand {
    func tsAdd(
        key: String,
        timestamp: String,
        value: Float64,
        retentionPeriod!: ?Int64 = None,
        encodingCOMPRESSED!: Bool = false,
        encodingUNCOMPRESSED!: Bool = false,
        chunkSizeSize!: ?Int64 = None,
        duplicatePolicyBLOCK!: Bool = false,
        duplicatePolicyFIRST!: Bool = false,
        duplicatePolicyLAST!: Bool = false,
        duplicatePolicyMIN!: Bool = false,
        duplicatePolicyMAX!: Bool = false,
        duplicatePolicySUM!: Bool = false,
        onDuplicateBLOCK!: Bool = false,
        onDuplicateFIRST!: Bool = false,
        onDuplicateLAST!: Bool = false,
        onDuplicateMIN!: Bool = false,
        onDuplicateMAX!: Bool = false,
        onDuplicateSUM!: Bool = false,
        ignoreMaxTimediff!: ?Int64 = None,
        ignoreMaxValDiff!: ?Float64 = None,
        labelsLabels!: Array<(String, String)> = []
    ): Int64
    func tsAlter(
        key: String,
        retentionPeriod!: ?Int64 = None,
        chunkSizeSize!: ?Int64 = None,
        duplicatePolicyBLOCK!: Bool = false,
        duplicatePolicyFIRST!: Bool = false,
        duplicatePolicyLAST!: Bool = false,
        duplicatePolicyMIN!: Bool = false,
        duplicatePolicyMAX!: Bool = false,
        duplicatePolicySUM!: Bool = false,
        ignoreMaxTimediff!: ?Int64 = None,
        ignoreMaxValDiff!: ?Float64 = None,
        labelsLabels!: Array<(String, String)> = []
    ): Bool
    func tsCreate(
        key: String,
        retentionPeriod!: ?Int64 = None,
        encodingCOMPRESSED!: Bool = false,
        encodingUNCOMPRESSED!: Bool = false,
        chunkSizeSize!: ?Int64 = None,
        duplicatePolicyBLOCK!: Bool = false,
        duplicatePolicyFIRST!: Bool = false,
        duplicatePolicyLAST!: Bool = false,
        duplicatePolicyMIN!: Bool = false,
        duplicatePolicyMAX!: Bool = false,
        duplicatePolicySUM!: Bool = false,
        ignoreMaxTimediff!: ?Int64 = None,
        ignoreMaxValDiff!: ?Float64 = None,
        labelsLabels!: Array<(String, String)> = []
    ): Bool
    func tsCreaterule(
        sourceKey: String,
        destKey: String,
        aggregationAvg!: Bool = false,
        aggregationSum!: Bool = false,
        aggregationMin!: Bool = false,
        aggregationMax!: Bool = false,
        aggregationRange!: Bool = false,
        aggregationCount!: Bool = false,
        aggregationFirst!: Bool = false,
        aggregationLast!: Bool = false,
        aggregationStdP!: Bool = false,
        aggregationStdS!: Bool = false,
        aggregationVarP!: Bool = false,
        aggregationVarS!: Bool = false,
        aggregationTwa!: Bool = false,
        aggregationCountnan!: Bool = false,
        aggregationCountall!: Bool = false,
        aggregationBucketDuration: Int64,
        alignTimestamp!: ?Int64 = None
    ): Bool
    func tsDecrby(
        key: String,
        subtrahend: Float64,
        timestamp!: ?String = None,
        retentionPeriod!: ?Int64 = None,
        encodingCompressed!: Bool = false,
        encodingUncompressed!: Bool = false,
        chunkSizeSize!: ?Int64 = None,
        duplicatePolicyBLOCK!: Bool = false,
        duplicatePolicyFIRST!: Bool = false,
        duplicatePolicyLAST!: Bool = false,
        duplicatePolicyMIN!: Bool = false,
        duplicatePolicyMAX!: Bool = false,
        duplicatePolicySUM!: Bool = false,
        ignoreMaxTimeDiff!: ?Int64 = None,
        ignoreMaxValDiff!: ?Float64 = None,
        labelsLabels!: Array<(String, String)> = []
    ): Int64
    func tsDel(key: String, fromTimestamp: Int64, toTimestamp: Int64): Int64
    func tsDeleterule(sourceKey: String, destKey: String): Bool
    func tsGet(key: String, latest!: Bool = false): ?TsSample
    func tsIncrby(
        key: String,
        addend: Float64,
        timestamp!: ?String = None,
        retentionPeriod!: ?Int64 = None,
        encodingCOMPRESSED!: Bool = false,
        encodingUNCOMPRESSED!: Bool = false,
        chunkSizeSize!: ?Int64 = None,
        duplicatePolicyBLOCK!: Bool = false,
        duplicatePolicyFIRST!: Bool = false,
        duplicatePolicyLAST!: Bool = false,
        duplicatePolicyMIN!: Bool = false,
        duplicatePolicyMAX!: Bool = false,
        duplicatePolicySUM!: Bool = false,
        ignoreMaxTimeDiff!: ?Int64 = None,
        ignoreMaxValDiff!: ?Float64 = None,
        labelsLabels!: Array<(String, String)> = []
    ): Int64
    func tsInfo(key: String, debug!: Bool = false): T  // 返回类型待核定
    func tsMadd(ktvs: Array<(String, String, Float64)>): ArrayList<Int64>
    func tsMget(
        latest!: Bool = false,
        withlabels!: Bool = false,
        selectedLabelsLabels!: Array<String> = [],
        filterToken!: Bool = false,
        filterExprs: Array<String>
    ): T  // 返回类型待核定
    func tsMrange(
        fromTimestamp: String,
        toTimestamp: String,
        latest!: Bool = false,
        filterByTsTimestamps!: Array<String> = [],
        filterByValueMin!: ?Float64 = None,
        filterByValueMax!: ?Float64 = None,
        withlabels!: Bool = false,
        selectedLabelsLabels!: Array<String> = [],
        count!: ?Int64 = None,
        alignment!: ?String = None,
        aggregationAggregators!: ?String = None,
        aggregationBucketDuration!: ?Int64 = None,
        aggregationMid!: Bool = false,
        aggregationStart!: Bool = false,
        aggregationEnd!: Bool = false,
        aggregation!: Bool = false,
        aggregation2!: Bool = false,
        aggregation3!: Bool = false,
        aggregationEMPTY!: Bool = false,
        filterExprs: Array<String>,
        groupbyLabel!: ?String = None,
        groupbyREDUCE!: Bool = false,
        groupbyAvg!: Bool = false,
        groupbySum!: Bool = false,
        groupbyMin!: Bool = false,
        groupbyMax!: Bool = false,
        groupbyRange!: Bool = false,
        groupbyCount!: Bool = false,
        groupbyFirst!: Bool = false,
        groupbyLast!: Bool = false,
        groupbyStdP!: Bool = false,
        groupbyStdS!: Bool = false,
        groupbyVarP!: Bool = false,
        groupbyVarS!: Bool = false,
        groupbyTwa!: Bool = false,
        groupbyCountnan!: Bool = false,
        groupbyCountall!: Bool = false,
        excludeempty!: Bool = false
    ): ArrayList<TsSample>
    func tsMrevrange(
        fromTimestamp: String,
        toTimestamp: String,
        latest!: Bool = false,
        filterByTsTimestamps!: Array<String> = [],
        filterByValueMin!: ?Float64 = None,
        filterByValueMax!: ?Float64 = None,
        withlabels!: Bool = false,
        selectedLabelsLabels!: Array<String> = [],
        count!: ?Int64 = None,
        alignment!: ?String = None,
        aggregationAggregators!: ?String = None,
        aggregationBucketDuration!: ?Int64 = None,
        aggregationMid!: Bool = false,
        aggregationStart!: Bool = false,
        aggregationEnd!: Bool = false,
        aggregation!: Bool = false,
        aggregation2!: Bool = false,
        aggregation3!: Bool = false,
        aggregationEMPTY!: Bool = false,
        filterExprs: Array<String>,
        groupbyLabel!: ?String = None,
        groupbyREDUCE!: Bool = false,
        groupbyAvg!: Bool = false,
        groupbySum!: Bool = false,
        groupbyMin!: Bool = false,
        groupbyMax!: Bool = false,
        groupbyRange!: Bool = false,
        groupbyCount!: Bool = false,
        groupbyFirst!: Bool = false,
        groupbyLast!: Bool = false,
        groupbyStdP!: Bool = false,
        groupbyStdS!: Bool = false,
        groupbyVarP!: Bool = false,
        groupbyVarS!: Bool = false,
        groupbyTwa!: Bool = false,
        groupbyCountnan!: Bool = false,
        groupbyCountall!: Bool = false,
        excludeempty!: Bool = false
    ): ArrayList<TsSample>
    func tsNrange(
        keys: Array<String>,
        fromTimestamp: String,
        toTimestamp: String,
        latest!: Bool = false,
        filterByTsTs!: Array<Int64> = [],
        filterByValueMin!: ?Float64 = None,
        filterByValueMax!: ?Float64 = None,
        count!: ?Int64 = None,
        align!: ?String = None,
        aggregation!: Bool = false,
        aggregators!: ?String = None,
        bucketDuration!: ?Int64 = None,
        buckettimestampStart!: Bool = false,
        buckettimestampStart2!: Bool = false,
        buckettimestampEnd!: Bool = false,
        buckettimestampEnd2!: Bool = false,
        buckettimestampMid!: Bool = false,
        buckettimestampMid2!: Bool = false,
        emptyToken!: Bool = false
    ): T  // 返回类型待核定
    func tsNrevrange(
        keys: Array<String>,
        fromTimestamp: String,
        toTimestamp: String,
        latest!: Bool = false,
        filterByTsTs!: Array<Int64> = [],
        filterByValueMin!: ?Float64 = None,
        filterByValueMax!: ?Float64 = None,
        count!: ?Int64 = None,
        align!: ?String = None,
        aggregation!: Bool = false,
        aggregators!: ?String = None,
        bucketDuration!: ?Int64 = None,
        buckettimestampStart!: Bool = false,
        buckettimestampStart2!: Bool = false,
        buckettimestampEnd!: Bool = false,
        buckettimestampEnd2!: Bool = false,
        buckettimestampMid!: Bool = false,
        buckettimestampMid2!: Bool = false,
        emptyToken!: Bool = false
    ): T  // 返回类型待核定
    func tsQueryindex(filterExprs: Array<String>): ArrayList<String>
    func tsQuerylabels(
        labels!: Bool = false,
        valuesLabel!: ?String = None,
        filterExprs!: Array<String> = []
    ): ArrayList<String>
    func tsRange(
        key: String,
        fromTimestamp: String,
        toTimestamp: String,
        latest!: Bool = false,
        filterByTsTs!: Array<Int64> = [],
        filterByValueMin!: ?Float64 = None,
        filterByValueMax!: ?Float64 = None,
        count!: ?Int64 = None,
        align!: ?String = None,
        aggregation!: Bool = false,
        aggregators!: ?String = None,
        bucketDuration!: ?Int64 = None,
        buckettimestampStart!: Bool = false,
        buckettimestampStart2!: Bool = false,
        buckettimestampEnd!: Bool = false,
        buckettimestampEnd2!: Bool = false,
        buckettimestampMid!: Bool = false,
        buckettimestampMid2!: Bool = false,
        emptyToken!: Bool = false
    ): ArrayList<TsSample>
    func tsRead(
        key: String,
        timestamp: String,
        blockMilliseconds!: ?Int64 = None,
        minCount!: ?Int64 = None,
        maxCount!: ?Int64 = None
    ): T  // 返回类型待核定
    func tsRevrange(
        key: String,
        fromTimestamp: String,
        toTimestamp: String,
        latest!: Bool = false,
        filterByTsTs!: Array<Int64> = [],
        filterByValueMin!: ?Float64 = None,
        filterByValueMax!: ?Float64 = None,
        count!: ?Int64 = None,
        align!: ?String = None,
        aggregation!: Bool = false,
        aggregators!: ?String = None,
        bucketDuration!: ?Int64 = None,
        buckettimestampStart!: Bool = false,
        buckettimestampStart2!: Bool = false,
        buckettimestampEnd!: Bool = false,
        buckettimestampEnd2!: Bool = false,
        buckettimestampMid!: Bool = false,
        buckettimestampMid2!: Bool = false,
        emptyToken!: Bool = false
    ): ArrayList<TsSample>
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
