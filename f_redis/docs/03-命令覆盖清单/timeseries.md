# 时间序列（RedisTimeSeries） · `TimeSeriesCommand`

RedisTimeSeries 模块的 `TS.*` 命令：建规则（`TS.CREATERULE`）、`TS.MADD`/`TS.RANGE`/`TS.MRANGE` 读写、压缩与保留策略。

- Redis 命令组：`timeseries`
- 命令数：**21**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `TS.ADD` | `tsAdd` | `TS.ADD key timestamp value [RETENTION retentionPeriod] [ENCODING COMPRESSED \| UNCOMPRESSED] [CHUNK_SIZE size] [DUPLICATE_POLICY BLOCK \| FIRST \| LAST \| MIN \| MAX \| SUM] [ON_DUPLICATE BLOCK \| FIRST \| LAST \| MIN \| MAX \| SUM] [IGNORE ignoreMaxTimediff ignoreMaxValDiff] [LABELS label value ...]` | O(M) where M is the number of compaction rul… | `W · 1` | 1.0.0 |
| `TS.ALTER` | `tsAlter` | `TS.ALTER key [RETENTION retentionPeriod] [CHUNK_SIZE size] [DUPLICATE_POLICY BLOCK \| FIRST \| LAST \| MIN \| MAX \| SUM] [IGNORE ignoreMaxTimediff ignoreMaxValDiff] [LABELS [label value ...]]` | O(N) where N is the number of labels request… | `W · 1` | 1.0.0 |
| `TS.CREATE` | `tsCreate` | `TS.CREATE key [RETENTION retentionPeriod] [ENCODING COMPRESSED \| UNCOMPRESSED] [CHUNK_SIZE size] [DUPLICATE_POLICY BLOCK \| FIRST \| LAST \| MIN \| MAX \| SUM] [IGNORE ignoreMaxTimediff ignoreMaxValDiff] [LABELS [label value ...]]` | O(1) | `W · 1` | 1.0.0 |
| `TS.CREATERULE` | `tsCreaterule` | `TS.CREATERULE sourceKey destKey AGGREGATION avg \| sum \| min \| max \| range \| count \| first \| last \| std.p \| std.s \| var.p \| var.s \| twa \| countnan \| countall bucketDuration [alignTimestamp]` | O(1) | `W · 1,2` | 1.0.0 |
| `TS.DECRBY` | `tsDecrby` | `TS.DECRBY key subtrahend [TIMESTAMP timestamp] [RETENTION retentionPeriod] [ENCODING COMPRESSED \| UNCOMPRESSED] [CHUNK_SIZE size] [DUPLICATE_POLICY BLOCK \| FIRST \| LAST \| MIN \| MAX \| SUM] [IGNORE ignoreMaxTimeDiff ignoreMaxValDiff] [LABELS label value ...]` | O(M) when M is the amount of compaction rule… | `W · 1` | 1.0.0 |
| `TS.DEL` | `tsDel` | `TS.DEL key fromTimestamp toTimestamp` | O(N) where N is the number of data points th… | `W · 1` | 1.6.0 |
| `TS.DELETERULE` | `tsDeleterule` | `TS.DELETERULE sourceKey destKey` | O(1) | `W · 1,2` | 1.0.0 |
| `TS.GET` | `tsGet` | `TS.GET key LATEST` | O(1) | `R · 1` | 1.0.0 |
| `TS.INCRBY` | `tsIncrby` | `TS.INCRBY key addend [TIMESTAMP timestamp] [RETENTION retentionPeriod] [ENCODING COMPRESSED \| UNCOMPRESSED] [CHUNK_SIZE size] [DUPLICATE_POLICY BLOCK \| FIRST \| LAST \| MIN \| MAX \| SUM] [IGNORE ignoreMaxTimeDiff ignoreMaxValDiff] [LABELS label value ...]` | O(M) when M is the amount of compaction rule… | `W · 1` | 1.0.0 |
| `TS.INFO` | `tsInfo` | `TS.INFO key DEBUG` | O(1) | `R · 1` | 1.0.0 |
| `TS.MADD` | `tsMadd` | `TS.MADD key timestamp value ...` | O(N*M) when N is the amount of series update… | `W · 1,4,…` | 1.0.0 |
| `TS.MGET` | `tsMget` | `TS.MGET LATEST [WITHLABELS \| SELECTED_LABELS label ...] FILTER filterExpr ...` | O(n) where n is the number of time-series th… | `R · —` | 1.0.0 |
| `TS.MRANGE` | `tsMrange` | `TS.MRANGE fromTimestamp toTimestamp LATEST [FILTER_BY_TS timestamp ... ...] [FILTER_BY_VALUE min max] [WITHLABELS \| SELECTED_LABELS label ...] [COUNT count] [[ALIGN alignment] AGGREGATION aggregators bucketDuration [BUCKETTIMESTAMP mid \| start \| end \| + \| - \| ~] EMPTY] FILTER filterExpr ... [GROUPBY label REDUCE avg \| sum \| min \| max \| range \| count \| first \| last \| std.p \| std.s \| var.p \| var.s \| twa \| countnan \| countall] EXCLUDEEMPTY` | O(n/m+k) where n = Number of data points, m… | `R · —` | 1.0.0 |
| `TS.MREVRANGE` | `tsMrevrange` | `TS.MREVRANGE fromTimestamp toTimestamp LATEST [FILTER_BY_TS timestamp ... ...] [FILTER_BY_VALUE min max] [WITHLABELS \| SELECTED_LABELS label ...] [COUNT count] [[ALIGN alignment] AGGREGATION aggregators bucketDuration [BUCKETTIMESTAMP mid \| start \| end \| + \| - \| ~] EMPTY] FILTER filterExpr ... [GROUPBY label REDUCE avg \| sum \| min \| max \| range \| count \| first \| last \| std.p \| std.s \| var.p \| var.s \| twa \| countnan \| countall] EXCLUDEEMPTY` | O(n/m+k) where n = Number of data points, m… | `R · —` | 1.4.0 |
| `TS.NRANGE` | `tsNrange` | `TS.NRANGE numkeys key ... fromTimestamp toTimestamp LATEST [FILTER_BY_TS ts ...] [FILTER_BY_VALUE min max] [COUNT count] [[ALIGN align] AGGREGATION aggregators bucketDuration [BUCKETTIMESTAMP start \| - \| end \| + \| mid \| ~] EMPTY]` | O(numkeys*(n/m+k) ) where n = Number of samp… | `R · num@1,key@2,+1` | 8.10.0 |
| `TS.NREVRANGE` | `tsNrevrange` | `TS.NREVRANGE numkeys key ... fromTimestamp toTimestamp LATEST [FILTER_BY_TS ts ...] [FILTER_BY_VALUE min max] [COUNT count] [[ALIGN align] AGGREGATION aggregators bucketDuration [BUCKETTIMESTAMP start \| - \| end \| + \| mid \| ~] EMPTY]` | O(numkeys*(n/m+k) ) where n = Number of samp… | `R · num@1,key@2,+1` | 8.10.0 |
| `TS.QUERYINDEX` | `tsQueryindex` | `TS.QUERYINDEX filterExpr ...` | O(n) where n is the number of time-series th… | `R · —` | 1.0.0 |
| `TS.QUERYLABELS` | `tsQuerylabels` | `TS.QUERYLABELS LABELS \| VALUES label [FILTER filterExpr ...]` | O(n) where n is the number of time-series th… | `R · —` | 8.10.0 |
| `TS.RANGE` | `tsRange` | `TS.RANGE key fromTimestamp toTimestamp LATEST [FILTER_BY_TS ts ...] [FILTER_BY_VALUE min max] [COUNT count] [[ALIGN align] AGGREGATION aggregators bucketDuration [BUCKETTIMESTAMP start \| - \| end \| + \| mid \| ~] EMPTY]` | O(n/m+k) where n = Number of data points, m… | `R · 1` | 1.0.0 |
| `TS.READ` | `tsRead` | `TS.READ key timestamp [BLOCK milliseconds min_count] [MAX_COUNT max_count]` | O(log(n) +k) where n is the number of sample… | `R · 1` | 8.10.0 |
| `TS.REVRANGE` | `tsRevrange` | `TS.REVRANGE key fromTimestamp toTimestamp LATEST [FILTER_BY_TS ts ...] [FILTER_BY_VALUE min max] [COUNT count] [[ALIGN align] AGGREGATION aggregators bucketDuration [BUCKETTIMESTAMP start \| - \| end \| + \| mid \| ~] EMPTY]` | O(n/m+k) where n = Number of data points, m… | `R · 1` | 1.4.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface TimeSeriesCommand {
    func tsAdd(args: Array<String>): RedisValue
    func tsAlter(args: Array<String>): RedisValue
    func tsCreate(args: Array<String>): RedisValue
    func tsCreaterule(args: Array<String>): RedisValue
    func tsDecrby(args: Array<String>): RedisValue
    func tsDel(args: Array<String>): RedisValue
    func tsDeleterule(args: Array<String>): RedisValue
    func tsGet(args: Array<String>): RedisValue
    func tsIncrby(args: Array<String>): RedisValue
    func tsInfo(args: Array<String>): RedisValue
    func tsMadd(args: Array<String>): RedisValue
    func tsMget(args: Array<String>): RedisValue
    func tsMrange(args: Array<String>): RedisValue
    func tsMrevrange(args: Array<String>): RedisValue
    func tsNrange(args: Array<String>): RedisValue
    func tsNrevrange(args: Array<String>): RedisValue
    func tsQueryindex(args: Array<String>): RedisValue
    func tsQuerylabels(args: Array<String>): RedisValue
    func tsRange(args: Array<String>): RedisValue
    func tsRead(args: Array<String>): RedisValue
    func tsRevrange(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
