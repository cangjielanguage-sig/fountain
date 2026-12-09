# 概率数据结构（RedisBloom） · `BloomCommand`

RedisBloom 模块的五个子族合并在一个接口：布隆过滤器（`BF.*`）、布谷鸟过滤器（`CF.*`）、Count-Min Sketch（`CMS.*`）、Top-K（`TOPK.*`）、T-Digest（`TDIGEST.*`）。命令按前缀可辨族别；服务端未加载 RedisBloom 时会返回 `unknown command`。

- Redis 命令组：`bloom`, `bf`, `cf`, `cms`, `topk`, `tdigest`
- 返回类型：已定 **26** 条 / 待核定 **26** 条（`T`）
- 命令数：**52**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `BF.ADD` | `bfAdd` | `BF.ADD key item` | O(k) , where k is the number of hash functio… | `W · 1` | `Bool` | 1.0.0 |
| `BF.CARD` | `bfCard` | `BF.CARD key` | O(1) | `R · 1` | `Int64` | 2.4.4 |
| `BF.DEBUG` | `bfDebug` | `BF.DEBUG key` | O(n) , where n is the number of sub-filters | `R · 1` | `T`（待核定） | 1.0.0 |
| `BF.EXISTS` | `bfExists` | `BF.EXISTS key item` | O(k) , where k is the number of hash functio… | `R · 1` | `Bool` | 1.0.0 |
| `BF.INFO` | `bfInfo` | `BF.INFO key [CAPACITY \| SIZE \| FILTERS \| ITEMS \| EXPANSION]` | O(1) | `R · 1` | `T`（待核定） | 1.0.0 |
| `BF.INSERT` | `bfInsert` | `BF.INSERT key [CAPACITY capacity] [ERROR error] [EXPANSION expansion] NOCREATE NONSCALING ITEMS item ...` | O(k * n) , where k is the number of hash fun… | `W · 1` | `T`（待核定） | 1.0.0 |
| `BF.LOADCHUNK` | `bfLoadchunk` | `BF.LOADCHUNK key iterator data` | O(n) , where n is the capacity | `W · 1` | `T`（待核定） | 1.0.0 |
| `BF.MADD` | `bfMadd` | `BF.MADD key item ...` | O(k * n) , where k is the number of hash fun… | `W · 1` | `T`（待核定） | 1.0.0 |
| `BF.MEXISTS` | `bfMexists` | `BF.MEXISTS key item ...` | O(k * n) , where k is the number of hash fun… | `R · 1` | `T`（待核定） | 1.0.0 |
| `BF.RESERVE` | `bfReserve` | `BF.RESERVE key error_rate capacity [EXPANSION expansion] NONSCALING` | O(1) | `W · 1` | `Bool` | 1.0.0 |
| `BF.SCANDUMP` | `bfScandump` | `BF.SCANDUMP key iterator` | O(n) , where n is the capacity | `R · 1` | `T`（待核定） | 1.0.0 |
| `CF.ADD` | `cfAdd` | `CF.ADD key item` | O(k + i) , where k is the number of sub-filt… | `W · 1` | `Bool` | 1.0.0 |
| `CF.ADDNX` | `cfAddnx` | `CF.ADDNX key item` | O(k + i) , where k is the number of sub-filt… | `W · 1` | `Bool` | 1.0.0 |
| `CF.COMPACT` | `cfCompact` | `CF.COMPACT key` | O(n * k) , where n is the total number of sl… | `R · 1` | `T`（待核定） | 2.2.0 |
| `CF.COUNT` | `cfCount` | `CF.COUNT key item` | O(k) , where k is the number of sub-filters | `R · 1` | `Int64` | 1.0.0 |
| `CF.DEBUG` | `cfDebug` | `CF.DEBUG key` | O(1) | `R · 1` | `T`（待核定） | 1.0.0 |
| `CF.DEL` | `cfDel` | `CF.DEL key item` | O(k) , where k is the number of sub-filters | `W · 1` | `Bool` | 1.0.0 |
| `CF.EXISTS` | `cfExists` | `CF.EXISTS key item` | O(k) , where k is the number of sub-filters | `R · 1` | `Bool` | 1.0.0 |
| `CF.INFO` | `cfInfo` | `CF.INFO key` | O(1) | `R · 1` | `T`（待核定） | 1.0.0 |
| `CF.INSERT` | `cfInsert` | `CF.INSERT key [CAPACITY capacity] NOCREATE ITEMS item ...` | O(n * (k + i) ), where n is the number of it… | `W · 1` | `T`（待核定） | 1.0.0 |
| `CF.INSERTNX` | `cfInsertnx` | `CF.INSERTNX key [CAPACITY capacity] NOCREATE ITEMS item ...` | O(n * (k + i) ), where n is the number of it… | `W · 1` | `T`（待核定） | 1.0.0 |
| `CF.LOADCHUNK` | `cfLoadchunk` | `CF.LOADCHUNK key iterator data` | O(n) , where n is the capacity | `W · 1` | `T`（待核定） | 1.0.0 |
| `CF.MEXISTS` | `cfMexists` | `CF.MEXISTS key item ...` | O(k * n) , where k is the number of sub-filt… | `R · 1` | `T`（待核定） | 1.0.0 |
| `CF.RESERVE` | `cfReserve` | `CF.RESERVE key capacity [BUCKETSIZE bucketsize] [MAXITERATIONS maxiterations] [EXPANSION expansion]` | O(1) | `W · 1` | `Bool` | 1.0.0 |
| `CF.SCANDUMP` | `cfScandump` | `CF.SCANDUMP key iterator` | O(n) , where n is the capacity | `R · 1` | `T`（待核定） | 1.0.0 |
| `CMS.INCRBY` | `cmsIncrby` | `CMS.INCRBY key item increment ...` | O(n) where n is the number of items | `W · 1` | `Int64` | 2.0.0 |
| `CMS.INFO` | `cmsInfo` | `CMS.INFO key` | O(1) | `R · 1` | `T`（待核定） | 2.0.0 |
| `CMS.INITBYDIM` | `cmsInitbydim` | `CMS.INITBYDIM key width depth [CELL_SIZE size]` | O(1) | `W · 1` | `Bool` | 2.0.0 |
| `CMS.INITBYPROB` | `cmsInitbyprob` | `CMS.INITBYPROB key error probability [CELL_SIZE size]` | O(1) | `W · 1` | `Bool` | 2.0.0 |
| `CMS.MERGE` | `cmsMerge` | `CMS.MERGE key numKeys source ... [WEIGHTS weight ...]` | O(n) where n is the number of sketches | `W · 1,num@2,key@3,+1` | `T`（待核定） | 2.0.0 |
| `CMS.QUERY` | `cmsQuery` | `CMS.QUERY key item ...` | O(n) where n is the number of items | `R · 1` | `Int64` | 2.0.0 |
| `TDIGEST.ADD` | `tdigestAdd` | `TDIGEST.ADD key value ...` | O(N) , where N is the number of samples to add | `W · 1` | `Int64` | 2.4.0 |
| `TDIGEST.BYRANK` | `tdigestByrank` | `TDIGEST.BYRANK key rank ...` | O(N) where N is the number of ranks specified | `R · 1` | `Int64` | 2.4.0 |
| `TDIGEST.BYREVRANK` | `tdigestByrevrank` | `TDIGEST.BYREVRANK key reverse_rank ...` | O(N) where N is the number of reverse ranks… | `R · 1` | `Int64` | 2.4.0 |
| `TDIGEST.CDF` | `tdigestCdf` | `TDIGEST.CDF key value ...` | O(N) where N is the number of values specified | `R · 1` | `Float64` | 2.4.0 |
| `TDIGEST.CREATE` | `tdigestCreate` | `TDIGEST.CREATE key [COMPRESSION compression]` | O(1) | `W · 1` | `Bool` | 2.4.0 |
| `TDIGEST.INFO` | `tdigestInfo` | `TDIGEST.INFO key` | O(1) | `R · 1` | `T`（待核定） | 2.4.0 |
| `TDIGEST.MAX` | `tdigestMax` | `TDIGEST.MAX key` | O(1) | `R · 1` | `Int64` | 2.4.0 |
| `TDIGEST.MERGE` | `tdigestMerge` | `TDIGEST.MERGE destination-key numkeys source-key ... [COMPRESSION compression] OVERRIDE` | O(N*K) , where N is the number of centroids… | `W · 1,num@2,key@3,+1` | `T`（待核定） | 2.4.0 |
| `TDIGEST.MIN` | `tdigestMin` | `TDIGEST.MIN key` | O(1) | `R · 1` | `Int64` | 2.4.0 |
| `TDIGEST.QUANTILE` | `tdigestQuantile` | `TDIGEST.QUANTILE key quantile ...` | O(N) where N is the number of quantiles spec… | `R · 1` | `T`（待核定） | 2.4.0 |
| `TDIGEST.RANK` | `tdigestRank` | `TDIGEST.RANK key value ...` | O(N) where N is the number of values specified | `R · 1` | `Int64` | 2.4.0 |
| `TDIGEST.RESET` | `tdigestReset` | `TDIGEST.RESET key` | O(1) | `W · 1` | `Bool` | 2.4.0 |
| `TDIGEST.REVRANK` | `tdigestRevrank` | `TDIGEST.REVRANK key value ...` | O(N) where N is the number of values specified | `R · 1` | `Int64` | 2.4.0 |
| `TDIGEST.TRIMMED_MEAN` | `tdigestTrimmedMean` | `TDIGEST.TRIMMED_MEAN key low_cut_quantile high_cut_quantile` | O(N) where N is the number of centroids | `R · 1` | `Float64` | 2.4.0 |
| `TOPK.ADD` | `topkAdd` | `TOPK.ADD key item ...` | O(n * k) where n is the number of items and… | `W · 1` | `T`（待核定） | 2.0.0 |
| `TOPK.COUNT` | `topkCount` | `TOPK.COUNT key item ...` | O(n) where n is the number of items | `R · 1` | `T`（待核定） | 2.0.0 |
| `TOPK.INCRBY` | `topkIncrby` | `TOPK.INCRBY key item increment ...` | O(n * k * incr) where n is the number of ite… | `W · 1` | `T`（待核定） | 2.0.0 |
| `TOPK.INFO` | `topkInfo` | `TOPK.INFO key` | O(1) | `R · 1` | `T`（待核定） | 2.0.0 |
| `TOPK.LIST` | `topkList` | `TOPK.LIST key WITHCOUNT` | O(k*log(k) ) where k is the value of top-k | `R · 1` | `T`（待核定） | 2.0.0 |
| `TOPK.QUERY` | `topkQuery` | `TOPK.QUERY key item ...` | O(n) where n is the number of items | `R · 1` | `T`（待核定） | 2.0.0 |
| `TOPK.RESERVE` | `topkReserve` | `TOPK.RESERVE key topk [width depth decay]` | O(1) | `W · 1` | `Bool` | 2.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface BloomCommand {
    func bfAdd(args: Array<String>): Bool
    func bfCard(args: Array<String>): Int64
    func bfDebug(args: Array<String>): T  // 返回类型待核定
    func bfExists(args: Array<String>): Bool
    func bfInfo(args: Array<String>): T  // 返回类型待核定
    func bfInsert(args: Array<String>): T  // 返回类型待核定
    func bfLoadchunk(args: Array<String>): T  // 返回类型待核定
    func bfMadd(args: Array<String>): T  // 返回类型待核定
    func bfMexists(args: Array<String>): T  // 返回类型待核定
    func bfReserve(args: Array<String>): Bool
    func bfScandump(args: Array<String>): T  // 返回类型待核定
    func cfAdd(args: Array<String>): Bool
    func cfAddnx(args: Array<String>): Bool
    func cfCompact(args: Array<String>): T  // 返回类型待核定
    func cfCount(args: Array<String>): Int64
    func cfDebug(args: Array<String>): T  // 返回类型待核定
    func cfDel(args: Array<String>): Bool
    func cfExists(args: Array<String>): Bool
    func cfInfo(args: Array<String>): T  // 返回类型待核定
    func cfInsert(args: Array<String>): T  // 返回类型待核定
    func cfInsertnx(args: Array<String>): T  // 返回类型待核定
    func cfLoadchunk(args: Array<String>): T  // 返回类型待核定
    func cfMexists(args: Array<String>): T  // 返回类型待核定
    func cfReserve(args: Array<String>): Bool
    func cfScandump(args: Array<String>): T  // 返回类型待核定
    func cmsIncrby(args: Array<String>): Int64
    func cmsInfo(args: Array<String>): T  // 返回类型待核定
    func cmsInitbydim(args: Array<String>): Bool
    func cmsInitbyprob(args: Array<String>): Bool
    func cmsMerge(args: Array<String>): T  // 返回类型待核定
    func cmsQuery(args: Array<String>): Int64
    func tdigestAdd(args: Array<String>): Int64
    func tdigestByrank(args: Array<String>): Int64
    func tdigestByrevrank(args: Array<String>): Int64
    func tdigestCdf(args: Array<String>): Float64
    func tdigestCreate(args: Array<String>): Bool
    func tdigestInfo(args: Array<String>): T  // 返回类型待核定
    func tdigestMax(args: Array<String>): Int64
    func tdigestMerge(args: Array<String>): T  // 返回类型待核定
    func tdigestMin(args: Array<String>): Int64
    func tdigestQuantile(args: Array<String>): T  // 返回类型待核定
    func tdigestRank(args: Array<String>): Int64
    func tdigestReset(args: Array<String>): Bool
    func tdigestRevrank(args: Array<String>): Int64
    func tdigestTrimmedMean(args: Array<String>): Float64
    func topkAdd(args: Array<String>): T  // 返回类型待核定
    func topkCount(args: Array<String>): T  // 返回类型待核定
    func topkIncrby(args: Array<String>): T  // 返回类型待核定
    func topkInfo(args: Array<String>): T  // 返回类型待核定
    func topkList(args: Array<String>): T  // 返回类型待核定
    func topkQuery(args: Array<String>): T  // 返回类型待核定
    func topkReserve(args: Array<String>): Bool
}
```

> 骨架统一用 `args: Array<String>` 形态保证全量覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
