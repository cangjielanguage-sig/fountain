# 时间序列（RedisTimeSeries） · `TimeSeriesCommand`

RedisTimeSeries 模块的 `TS.*` 命令：建规则（`TS.CREATERULE`）、`TS.MADD`/`TS.RANGE`/`TS.MRANGE` 读写、压缩与保留策略。

- Redis 命令组：`timeseries`
- 返回类型：已定 **14** 条 / 待核定 **7** 条（`T`）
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
| `TS.MRANGE` | `tsMrange` | `TS.MRANGE fromTimestamp toTimestamp LATEST [FILTER_BY_TS timestamp ... ...] [FILTER_BY_VALUE min max] [WITHLABELS \| SELECTED_LABELS label ...] [COUNT count] [[ALIGN alignment] AGGREGATION aggregators bucketDuration [BUCKETTIMESTAMP mid \| start \| end \| + \| - \| ~] EMPTY] FILTER filterExpr ... [GROUPBY label REDUCE avg \| sum \| min \| max \| range \| count \| first \| last \| std.p \| std.s \| var.p \| var.s \| twa \| countnan \| countall] EXCLUDEEMPTY` | O(n/m+k) where n = Number of data points, m… | `R · —` | `ArrayList<TsSample>`（待核定） | 1.0.0 |
| `TS.MREVRANGE` | `tsMrevrange` | `TS.MREVRANGE fromTimestamp toTimestamp LATEST [FILTER_BY_TS timestamp ... ...] [FILTER_BY_VALUE min max] [WITHLABELS \| SELECTED_LABELS label ...] [COUNT count] [[ALIGN alignment] AGGREGATION aggregators bucketDuration [BUCKETTIMESTAMP mid \| start \| end \| + \| - \| ~] EMPTY] FILTER filterExpr ... [GROUPBY label REDUCE avg \| sum \| min \| max \| range \| count \| first \| last \| std.p \| std.s \| var.p \| var.s \| twa \| countnan \| countall] EXCLUDEEMPTY` | O(n/m+k) where n = Number of data points, m… | `R · —` | `ArrayList<TsSample>`（待核定） | 1.4.0 |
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
        eNCODING!: Bool = false,
        cOMPRESSED!: Bool = false,
        uNCOMPRESSED!: Bool = false,
        chunkSizeSize!: ?Int64 = None,
        dUPLICATEPOLICY!: Bool = false,
        bLOCK!: ?Duration = None,
        fIRST!: Bool = false,
        lAST!: Bool = false,
        mIN!: Bool = false,
        mAX!: Bool = false,
        sUM!: Bool = false,
        oNDUPLICATE!: Bool = false,
        bLOCK2!: ?Duration = None,
        fIRST2!: Bool = false,
        lAST2!: Bool = false,
        mIN2!: Bool = false,
        mAX2!: Bool = false,
        sUM2!: Bool = false,
        iGNORE!: Bool = false,
        ignoreMaxTimediff!: ?Int64 = None,
        ignoreMaxValDiff!: ?Float64 = None,
        lABELS!: Bool = false,
        labels!: Array<(String, String)> = []
    ): Int64
    func tsAlter(
        key: String,
        retentionPeriod!: ?Int64 = None,
        chunkSizeSize!: ?Int64 = None,
        dUPLICATEPOLICY!: Bool = false,
        bLOCK!: ?Duration = None,
        fIRST!: Bool = false,
        lAST!: Bool = false,
        mIN!: Bool = false,
        mAX!: Bool = false,
        sUM!: Bool = false,
        iGNORE!: Bool = false,
        ignoreMaxTimediff!: ?Int64 = None,
        ignoreMaxValDiff!: ?Float64 = None,
        lABELS!: Bool = false,
        labels!: Array<(String, String)> = []
    ): Bool
    func tsCreate(
        key: String,
        retentionPeriod!: ?Int64 = None,
        eNCODING!: Bool = false,
        cOMPRESSED!: Bool = false,
        uNCOMPRESSED!: Bool = false,
        chunkSizeSize!: ?Int64 = None,
        dUPLICATEPOLICY!: Bool = false,
        bLOCK!: ?Duration = None,
        fIRST!: Bool = false,
        lAST!: Bool = false,
        mIN!: Bool = false,
        mAX!: Bool = false,
        sUM!: Bool = false,
        iGNORE!: Bool = false,
        ignoreMaxTimediff!: ?Int64 = None,
        ignoreMaxValDiff!: ?Float64 = None,
        lABELS!: Bool = false,
        labels!: Array<(String, String)> = []
    ): Bool
    func tsCreaterule(
        sourceKey: String,
        destKey: String,
        aGGREGATION!: Bool = false,
        avg!: Bool = false,
        sum!: Bool = false,
        min!: Bool = false,
        max!: Bool = false,
        range!: Bool = false,
        count!: Bool = false,
        first!: Bool = false,
        last!: Bool = false,
        stdP!: Bool = false,
        stdS!: Bool = false,
        varP!: Bool = false,
        varS!: Bool = false,
        twa!: Bool = false,
        countnan!: Bool = false,
        countall!: Bool = false,
        bucketDuration: Int64,
        alignTimestamp!: ?Int64 = None
    ): Bool
    func tsDecrby(
        key: String,
        subtrahend: Float64,
        timestampToken!: Bool = false,
        timestamp!: ?String = None,
        retentionToken!: Bool = false,
        retentionPeriod!: ?Int64 = None,
        encodingToken!: Bool = false,
        compressed!: Bool = false,
        uncompressed!: Bool = false,
        chunkSizeToken!: Bool = false,
        size!: ?Int64 = None,
        duplicatePolicyToken!: Bool = false,
        bLOCK!: ?Duration = None,
        fIRST!: Bool = false,
        lAST!: Bool = false,
        mIN!: Bool = false,
        mAX!: Bool = false,
        sUM!: Bool = false,
        ignoreToken!: Bool = false,
        ignoreMaxTimeDiff!: ?Int64 = None,
        ignoreMaxValDiff!: ?Float64 = None,
        labelsToken!: Bool = false,
        labels!: Array<(String, String)> = []
    ): Int64
    func tsDel(key: String, fromTimestamp: Int64, toTimestamp: Int64): Int64
    func tsDeleterule(sourceKey: String, destKey: String): Bool
    func tsGet(key: String, latest!: Bool = false): ?TsSample
    func tsIncrby(
        key: String,
        addend: Float64,
        timestampToken!: Bool = false,
        timestamp!: ?String = None,
        retentionToken!: Bool = false,
        retentionPeriod!: ?Int64 = None,
        encodingToken!: Bool = false,
        cOMPRESSED!: Bool = false,
        uNCOMPRESSED!: Bool = false,
        chunkSizeToken!: Bool = false,
        size!: ?Int64 = None,
        duplicatePolicyToken!: Bool = false,
        bLOCK!: ?Duration = None,
        fIRST!: Bool = false,
        lAST!: Bool = false,
        mIN!: Bool = false,
        mAX!: Bool = false,
        sUM!: Bool = false,
        ignoreToken!: Bool = false,
        ignoreMaxTimeDiff!: ?Int64 = None,
        ignoreMaxValDiff!: ?Float64 = None,
        labelsToken!: Bool = false,
        labels!: Array<(String, String)> = []
    ): Int64
    func tsInfo(key: String, dEBUG!: Bool = false): T  // 返回类型待核定
    func tsMadd(key: String, timestamp: String, value: Float64): ArrayList<Int64>
    func tsMget(
        latest!: Bool = false,
        withlabels!: Bool = false,
        selectedLabelsToken!: Bool = false,
        labels!: Array<String> = [],
        filterToken!: Bool = false,
        filterExprs: Array<String>
    ): T  // 返回类型待核定
    func tsMrange(
        fromTimestamp: String,
        toTimestamp: String,
        lATEST!: Bool = false,
        fILTERBYTS!: Bool = false,
        timestamps!: Array<String> = [],
        fILTERBYVALUE!: Bool = false,
        min!: ?Float64 = None,
        max!: ?Float64 = None,
        wITHLABELS!: Bool = false,
        sELECTEDLABELS!: Bool = false,
        labels!: Array<String> = [],
        count!: ?Int64 = None,
        alignment!: ?String = None,
        aGGREGATION!: Bool = false,
        aggregators!: ?String = None,
        bucketDuration!: ?Int64 = None,
        mid!: Bool = false,
        start!: Bool = false,
        end!: Bool = false,
        arg!: Bool = false,
        arg2!: Bool = false,
        arg3!: Bool = false,
        eMPTY!: Bool = false,
        fILTER!: Bool = false,
        filterExprs: Array<String>,
        gROUPBY!: Bool = false,
        label!: ?String = None,
        rEDUCE!: Bool = false,
        avg!: Bool = false,
        sum!: Bool = false,
        min2!: Bool = false,
        max2!: Bool = false,
        range!: Bool = false,
        count2!: Bool = false,
        first!: Bool = false,
        last!: Bool = false,
        stdP!: Bool = false,
        stdS!: Bool = false,
        varP!: Bool = false,
        varS!: Bool = false,
        twa!: Bool = false,
        countnan!: Bool = false,
        countall!: Bool = false,
        eXCLUDEEMPTY!: Bool = false
    ): ArrayList<TsSample>  // 返回类型待核定
    func tsMrevrange(
        fromTimestamp: String,
        toTimestamp: String,
        lATEST!: Bool = false,
        fILTERBYTS!: Bool = false,
        timestamps!: Array<String> = [],
        fILTERBYVALUE!: Bool = false,
        min!: ?Float64 = None,
        max!: ?Float64 = None,
        wITHLABELS!: Bool = false,
        sELECTEDLABELS!: Bool = false,
        labels!: Array<String> = [],
        count!: ?Int64 = None,
        alignment!: ?String = None,
        aGGREGATION!: Bool = false,
        aggregators!: ?String = None,
        bucketDuration!: ?Int64 = None,
        mid!: Bool = false,
        start!: Bool = false,
        end!: Bool = false,
        arg!: Bool = false,
        arg2!: Bool = false,
        arg3!: Bool = false,
        eMPTY!: Bool = false,
        fILTER!: Bool = false,
        filterExprs: Array<String>,
        gROUPBY!: Bool = false,
        label!: ?String = None,
        rEDUCE!: Bool = false,
        avg!: Bool = false,
        sum!: Bool = false,
        min2!: Bool = false,
        max2!: Bool = false,
        range!: Bool = false,
        count2!: Bool = false,
        first!: Bool = false,
        last!: Bool = false,
        stdP!: Bool = false,
        stdS!: Bool = false,
        varP!: Bool = false,
        varS!: Bool = false,
        twa!: Bool = false,
        countnan!: Bool = false,
        countall!: Bool = false,
        eXCLUDEEMPTY!: Bool = false
    ): ArrayList<TsSample>  // 返回类型待核定
    func tsNrange(
        keys: Array<String>,
        fromTimestamp: String,
        toTimestamp: String,
        latest!: Bool = false,
        filterByTsToken!: Bool = false,
        ts!: Array<Int64> = [],
        filterByValueToken!: Bool = false,
        min!: ?Float64 = None,
        max!: ?Float64 = None,
        countToken!: Bool = false,
        count!: ?Int64 = None,
        alignToken!: Bool = false,
        align!: ?String = None,
        aggregation!: Bool = false,
        aggregators!: ?String = None,
        bucketDuration!: ?Int64 = None,
        buckettimestampToken!: Bool = false,
        start!: Bool = false,
        start2!: Bool = false,
        end!: Bool = false,
        end2!: Bool = false,
        mid!: Bool = false,
        mid2!: Bool = false,
        emptyToken!: Bool = false
    ): T  // 返回类型待核定
    func tsNrevrange(
        keys: Array<String>,
        fromTimestamp: String,
        toTimestamp: String,
        latest!: Bool = false,
        filterByTsToken!: Bool = false,
        ts!: Array<Int64> = [],
        filterByValueToken!: Bool = false,
        min!: ?Float64 = None,
        max!: ?Float64 = None,
        countToken!: Bool = false,
        count!: ?Int64 = None,
        alignToken!: Bool = false,
        align!: ?String = None,
        aggregation!: Bool = false,
        aggregators!: ?String = None,
        bucketDuration!: ?Int64 = None,
        buckettimestampToken!: Bool = false,
        start!: Bool = false,
        start2!: Bool = false,
        end!: Bool = false,
        end2!: Bool = false,
        mid!: Bool = false,
        mid2!: Bool = false,
        emptyToken!: Bool = false
    ): T  // 返回类型待核定
    func tsQueryindex(filterExprs: Array<String>): ArrayList<String>
    func tsQuerylabels(
        lABELS!: Bool = false,
        vALUES!: Bool = false,
        label!: ?String = None,
        fILTER!: Bool = false,
        filterExprs!: Array<String> = []
    ): ArrayList<String>
    func tsRange(
        key: String,
        fromTimestamp: String,
        toTimestamp: String,
        latest!: Bool = false,
        filterByTsToken!: Bool = false,
        ts!: Array<Int64> = [],
        filterByValueToken!: Bool = false,
        min!: ?Float64 = None,
        max!: ?Float64 = None,
        countToken!: Bool = false,
        count!: ?Int64 = None,
        alignToken!: Bool = false,
        align!: ?String = None,
        aggregation!: Bool = false,
        aggregators!: ?String = None,
        bucketDuration!: ?Int64 = None,
        buckettimestampToken!: Bool = false,
        start!: Bool = false,
        start2!: Bool = false,
        end!: Bool = false,
        end2!: Bool = false,
        mid!: Bool = false,
        mid2!: Bool = false,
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
        filterByTsToken!: Bool = false,
        ts!: Array<Int64> = [],
        filterByValueToken!: Bool = false,
        min!: ?Float64 = None,
        max!: ?Float64 = None,
        countToken!: Bool = false,
        count!: ?Int64 = None,
        alignToken!: Bool = false,
        align!: ?String = None,
        aggregation!: Bool = false,
        aggregators!: ?String = None,
        bucketDuration!: ?Int64 = None,
        buckettimestampToken!: Bool = false,
        start!: Bool = false,
        start2!: Bool = false,
        end!: Bool = false,
        end2!: Bool = false,
        mid!: Bool = false,
        mid2!: Bool = false,
        emptyToken!: Bool = false
    ): ArrayList<TsSample>
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
