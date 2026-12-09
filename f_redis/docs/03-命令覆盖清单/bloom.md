# 概率数据结构（RedisBloom） · `BloomCommand`

RedisBloom 模块的五个子族合并在一个接口：布隆过滤器（`BF.*`）、布谷鸟过滤器（`CF.*`）、Count-Min Sketch（`CMS.*`）、Top-K（`TOPK.*`）、T-Digest（`TDIGEST.*`）。命令按前缀可辨族别；服务端未加载 RedisBloom 时会返回 `unknown command`。

- Redis 命令组：`bloom`, `bf`, `cf`, `cms`, `topk`, `tdigest`
- 返回类型：已定 **52** 条 / 待核定 **0** 条（`T`）
- 命令数：**52**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `BF.ADD` | `bfAdd` | `BF.ADD key item` | O(k) , where k is the number of hash functio… | `W · 1` | `Bool` | 1.0.0 |
| `BF.CARD` | `bfCard` | `BF.CARD key` | O(1) | `R · 1` | `Int64` | 2.4.4 |
| `BF.DEBUG` | `bfDebug` | `BF.DEBUG key` | O(n) , where n is the number of sub-filters | `R · 1` | `HashMap<String, String>` | 1.0.0 |
| `BF.EXISTS` | `bfExists` | `BF.EXISTS key item` | O(k) , where k is the number of hash functio… | `R · 1` | `Bool` | 1.0.0 |
| `BF.INFO` | `bfInfo` | `BF.INFO key [CAPACITY \| SIZE \| FILTERS \| ITEMS \| EXPANSION]` | O(1) | `R · 1` | `HashMap<String, String>` | 1.0.0 |
| `BF.INSERT` | `bfInsert` | `BF.INSERT key [CAPACITY capacity] [ERROR error] [EXPANSION expansion] NOCREATE NONSCALING ITEMS item ...` | O(k * n) , where k is the number of hash fun… | `W · 1` | `ArrayList<Bool>` | 1.0.0 |
| `BF.LOADCHUNK` | `bfLoadchunk` | `BF.LOADCHUNK key iterator data` | O(n) , where n is the capacity | `W · 1` | `Bool` | 1.0.0 |
| `BF.MADD` | `bfMadd` | `BF.MADD key item ...` | O(k * n) , where k is the number of hash fun… | `W · 1` | `ArrayList<Bool>` | 1.0.0 |
| `BF.MEXISTS` | `bfMexists` | `BF.MEXISTS key item ...` | O(k * n) , where k is the number of hash fun… | `R · 1` | `ArrayList<Bool>` | 1.0.0 |
| `BF.RESERVE` | `bfReserve` | `BF.RESERVE key error_rate capacity [EXPANSION expansion] NONSCALING` | O(1) | `W · 1` | `Bool` | 1.0.0 |
| `BF.SCANDUMP` | `bfScandump` | `BF.SCANDUMP key iterator` | O(n) , where n is the capacity | `R · 1` | `(Int64, Array<Byte>)` | 1.0.0 |
| `CF.ADD` | `cfAdd` | `CF.ADD key item` | O(k + i) , where k is the number of sub-filt… | `W · 1` | `Bool` | 1.0.0 |
| `CF.ADDNX` | `cfAddnx` | `CF.ADDNX key item` | O(k + i) , where k is the number of sub-filt… | `W · 1` | `Bool` | 1.0.0 |
| `CF.COMPACT` | `cfCompact` | `CF.COMPACT key` | O(n * k) , where n is the total number of sl… | `R · 1` | `Bool` | 2.2.0 |
| `CF.COUNT` | `cfCount` | `CF.COUNT key item` | O(k) , where k is the number of sub-filters | `R · 1` | `Int64` | 1.0.0 |
| `CF.DEBUG` | `cfDebug` | `CF.DEBUG key` | O(1) | `R · 1` | `HashMap<String, String>` | 1.0.0 |
| `CF.DEL` | `cfDel` | `CF.DEL key item` | O(k) , where k is the number of sub-filters | `W · 1` | `Bool` | 1.0.0 |
| `CF.EXISTS` | `cfExists` | `CF.EXISTS key item` | O(k) , where k is the number of sub-filters | `R · 1` | `Bool` | 1.0.0 |
| `CF.INFO` | `cfInfo` | `CF.INFO key` | O(1) | `R · 1` | `HashMap<String, String>` | 1.0.0 |
| `CF.INSERT` | `cfInsert` | `CF.INSERT key [CAPACITY capacity] NOCREATE ITEMS item ...` | O(n * (k + i) ), where n is the number of it… | `W · 1` | `ArrayList<Bool>` | 1.0.0 |
| `CF.INSERTNX` | `cfInsertnx` | `CF.INSERTNX key [CAPACITY capacity] NOCREATE ITEMS item ...` | O(n * (k + i) ), where n is the number of it… | `W · 1` | `ArrayList<Bool>` | 1.0.0 |
| `CF.LOADCHUNK` | `cfLoadchunk` | `CF.LOADCHUNK key iterator data` | O(n) , where n is the capacity | `W · 1` | `Bool` | 1.0.0 |
| `CF.MEXISTS` | `cfMexists` | `CF.MEXISTS key item ...` | O(k * n) , where k is the number of sub-filt… | `R · 1` | `ArrayList<Bool>` | 1.0.0 |
| `CF.RESERVE` | `cfReserve` | `CF.RESERVE key capacity [BUCKETSIZE bucketsize] [MAXITERATIONS maxiterations] [EXPANSION expansion]` | O(1) | `W · 1` | `Bool` | 1.0.0 |
| `CF.SCANDUMP` | `cfScandump` | `CF.SCANDUMP key iterator` | O(n) , where n is the capacity | `R · 1` | `(Int64, Array<Byte>)` | 1.0.0 |
| `CMS.INCRBY` | `cmsIncrby` | `CMS.INCRBY key item increment ...` | O(n) where n is the number of items | `W · 1` | `Int64` | 2.0.0 |
| `CMS.INFO` | `cmsInfo` | `CMS.INFO key` | O(1) | `R · 1` | `HashMap<String, String>` | 2.0.0 |
| `CMS.INITBYDIM` | `cmsInitbydim` | `CMS.INITBYDIM key width depth [CELL_SIZE size]` | O(1) | `W · 1` | `Bool` | 2.0.0 |
| `CMS.INITBYPROB` | `cmsInitbyprob` | `CMS.INITBYPROB key error probability [CELL_SIZE size]` | O(1) | `W · 1` | `Bool` | 2.0.0 |
| `CMS.MERGE` | `cmsMerge` | `CMS.MERGE key numKeys source ... [WEIGHTS weight ...]` | O(n) where n is the number of sketches | `W · 1,num@2,key@3,+1` | `Bool` | 2.0.0 |
| `CMS.QUERY` | `cmsQuery` | `CMS.QUERY key item ...` | O(n) where n is the number of items | `R · 1` | `Int64` | 2.0.0 |
| `TDIGEST.ADD` | `tdigestAdd` | `TDIGEST.ADD key value ...` | O(N) , where N is the number of samples to add | `W · 1` | `Int64` | 2.4.0 |
| `TDIGEST.BYRANK` | `tdigestByrank` | `TDIGEST.BYRANK key rank ...` | O(N) where N is the number of ranks specified | `R · 1` | `Int64` | 2.4.0 |
| `TDIGEST.BYREVRANK` | `tdigestByrevrank` | `TDIGEST.BYREVRANK key reverse_rank ...` | O(N) where N is the number of reverse ranks… | `R · 1` | `Int64` | 2.4.0 |
| `TDIGEST.CDF` | `tdigestCdf` | `TDIGEST.CDF key value ...` | O(N) where N is the number of values specified | `R · 1` | `Float64` | 2.4.0 |
| `TDIGEST.CREATE` | `tdigestCreate` | `TDIGEST.CREATE key [COMPRESSION compression]` | O(1) | `W · 1` | `Bool` | 2.4.0 |
| `TDIGEST.INFO` | `tdigestInfo` | `TDIGEST.INFO key` | O(1) | `R · 1` | `HashMap<String, String>` | 2.4.0 |
| `TDIGEST.MAX` | `tdigestMax` | `TDIGEST.MAX key` | O(1) | `R · 1` | `Int64` | 2.4.0 |
| `TDIGEST.MERGE` | `tdigestMerge` | `TDIGEST.MERGE destination-key numkeys source-key ... [COMPRESSION compression] OVERRIDE` | O(N*K) , where N is the number of centroids… | `W · 1,num@2,key@3,+1` | `Bool` | 2.4.0 |
| `TDIGEST.MIN` | `tdigestMin` | `TDIGEST.MIN key` | O(1) | `R · 1` | `Int64` | 2.4.0 |
| `TDIGEST.QUANTILE` | `tdigestQuantile` | `TDIGEST.QUANTILE key quantile ...` | O(N) where N is the number of quantiles spec… | `R · 1` | `ArrayList<Float64>` | 2.4.0 |
| `TDIGEST.RANK` | `tdigestRank` | `TDIGEST.RANK key value ...` | O(N) where N is the number of values specified | `R · 1` | `Int64` | 2.4.0 |
| `TDIGEST.RESET` | `tdigestReset` | `TDIGEST.RESET key` | O(1) | `W · 1` | `Bool` | 2.4.0 |
| `TDIGEST.REVRANK` | `tdigestRevrank` | `TDIGEST.REVRANK key value ...` | O(N) where N is the number of values specified | `R · 1` | `Int64` | 2.4.0 |
| `TDIGEST.TRIMMED_MEAN` | `tdigestTrimmedMean` | `TDIGEST.TRIMMED_MEAN key low_cut_quantile high_cut_quantile` | O(N) where N is the number of centroids | `R · 1` | `Float64` | 2.4.0 |
| `TOPK.ADD` | `topkAdd` | `TOPK.ADD key item ...` | O(n * k) where n is the number of items and… | `W · 1` | `ArrayList<?String>` | 2.0.0 |
| `TOPK.COUNT` | `topkCount` | `TOPK.COUNT key item ...` | O(n) where n is the number of items | `R · 1` | `ArrayList<Int64>` | 2.0.0 |
| `TOPK.INCRBY` | `topkIncrby` | `TOPK.INCRBY key item increment ...` | O(n * k * incr) where n is the number of ite… | `W · 1` | `ArrayList<?String>` | 2.0.0 |
| `TOPK.INFO` | `topkInfo` | `TOPK.INFO key` | O(1) | `R · 1` | `HashMap<String, String>` | 2.0.0 |
| `TOPK.LIST` | `topkList` | `TOPK.LIST key WITHCOUNT` | O(k*log(k) ) where k is the value of top-k | `R · 1` | `ArrayList<String>` | 2.0.0 |
| `TOPK.QUERY` | `topkQuery` | `TOPK.QUERY key item ...` | O(n) where n is the number of items | `R · 1` | `ArrayList<Bool>` | 2.0.0 |
| `TOPK.RESERVE` | `topkReserve` | `TOPK.RESERVE key topk [width depth decay]` | O(1) | `W · 1` | `Bool` | 2.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface BloomCommand {
    func bfAdd(key: String, item: String): Bool
    func bfCard(key: String): Int64
    func bfDebug(key: String): HashMap<String, String>
    func bfExists(key: String, item: String): Bool
    func bfInfo(
        key: String,
        capacityCapcaity!: Bool = false,
        sIZE!: Bool = false,
        fILTERS!: Bool = false,
        iTEMS!: Bool = false,
        eXPANSION!: Bool = false
    ): HashMap<String, String>
    func bfInsert(
        key: String,
        capacity!: ?Int64 = None,
        error!: ?Float64 = None,
        expansion!: ?Int64 = None,
        nocreate!: Bool = false,
        nonscaling!: Bool = false,
        items!: Bool = false,
        items2: Array<String>
    ): ArrayList<Bool>
    func bfLoadchunk(key: String, iterator: Int64, data: String): Bool
    func bfMadd(key: String, items: Array<String>): ArrayList<Bool>
    func bfMexists(key: String, items: Array<String>): ArrayList<Bool>
    func bfReserve(
        key: String,
        errorRate: Float64,
        capacity: Int64,
        expansion!: ?Int64 = None,
        nonscaling!: Bool = false
    ): Bool
    func bfScandump(key: String, iterator: Int64): (Int64, Array<Byte>)
    func cfAdd(key: String, item: String): Bool
    func cfAddnx(key: String, item: String): Bool
    func cfCompact(key: String): Bool
    func cfCount(key: String, item: String): Int64
    func cfDebug(key: String): HashMap<String, String>
    func cfDel(key: String, item: String): Bool
    func cfExists(key: String, item: String): Bool
    func cfInfo(key: String): HashMap<String, String>
    func cfInsert(
        key: String,
        capacity!: Bool = false,
        capacity2!: ?Int64 = None,
        nocreate!: Bool = false,
        items!: Bool = false,
        items2: Array<String>
    ): ArrayList<Bool>
    func cfInsertnx(
        key: String,
        capacity!: Bool = false,
        capacity2!: ?Int64 = None,
        nocreate!: Bool = false,
        items!: Bool = false,
        items2: Array<String>
    ): ArrayList<Bool>
    func cfLoadchunk(key: String, iterator: Int64, data: String): Bool
    func cfMexists(key: String, items: Array<String>): ArrayList<Bool>
    func cfReserve(
        key: String,
        capacity: Int64,
        bucketsize!: ?Int64 = None,
        maxiterations!: ?Int64 = None,
        expansion!: ?Int64 = None
    ): Bool
    func cfScandump(key: String, iterator: Int64): (Int64, Array<Byte>)
    func cmsIncrby(key: String, items: Array<(String, Int64)>): Int64
    func cmsInfo(key: String): HashMap<String, String>
    func cmsInitbydim(
        key: String,
        width: Int64,
        depth: Int64,
        cellSize!: Bool = false,
        size!: ?Int64 = None
    ): Bool
    func cmsInitbyprob(
        key: String,
        error: Float64,
        probability: Float64,
        cellSize!: Bool = false,
        size!: ?Int64 = None
    ): Bool
    func cmsMerge(
        key: String,
        sources: Array<String>,
        weights!: Bool = false,
        weights2!: Array<Float64> = []
    ): Bool
    func cmsQuery(key: String, items: Array<String>): Int64
    func tdigestAdd(key: String, values: Array<Float64>): Int64
    func tdigestByrank(key: String, ranks: Array<Float64>): Int64
    func tdigestByrevrank(key: String, reverseRanks: Array<Float64>): Int64
    func tdigestCdf(key: String, values: Array<Float64>): Float64
    func tdigestCreate(key: String, compressionToken!: Bool = false, compression!: ?Int64 = None): Bool
    func tdigestInfo(key: String): HashMap<String, String>
    func tdigestMax(key: String): Int64
    func tdigestMerge(
        destinationKey: String,
        sourceKeys: Array<String>,
        compressionToken!: Bool = false,
        compression!: ?Int64 = None,
        overrideCmd!: Bool = false
    ): Bool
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
    func topkList(key: String, withcount!: Bool = false): ArrayList<String>
    func topkQuery(key: String, items: Array<String>): ArrayList<Bool>
    func topkReserve(
        key: String,
        topk: Int64,
        width!: ?Int64 = None,
        depth!: ?Int64 = None,
        decay!: ?Float64 = None
    ): Bool
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
