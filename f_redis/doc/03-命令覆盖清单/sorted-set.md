# 有序集合（Sorted set） · `SortedSetCommand`

有序集合命令，含按排名/分数/字典序三套区间接口、`ZADD` 的全部条件选项，以及 8.12 的跨集合移动（`ZMOVE`/`BZMOVE`/`ZMOVEMEMBER`）。

- Redis 命令组：`sorted-set`
- 返回类型：已定 **38** 条 / 待核定 **0** 条（`T`）
- 命令数：**38**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `BZMOVE` ★ | `bzmove` | `BZMOVE source destination MIN \| MAX timeout [COUNT count]` | O(K*(log(N) +log(M))) where K is the number… | `WB · 1,2` | `?String` | 8.12.0 |
| `BZMPOP` | `bzmpop` | `BZMPOP timeout numkeys key ... MIN \| MAX [COUNT count]` | O(K) + O(M*log(N)) where K is the number of… | `WB · num@2,key@3,+1` | `?(String, ArrayList<(String, Float64)>)` | 7.0.0 |
| `BZPOPMAX` | `bzpopmax` | `BZPOPMAX key ... timeout` | O(log(N) ) with N being the number of elemen… | `WB · ` | `?(String, Float64)` | 5.0.0 |
| `BZPOPMIN` | `bzpopmin` | `BZPOPMIN key ... timeout` | O(log(N) ) with N being the number of elemen… | `WB · ` | `?(String, Float64)` | 5.0.0 |
| `ZADD` | `zadd` | `ZADD key [NX \| XX] [GT \| LT] CH INCR score member ...` | O(log(N) ) for each item added, where N is t… | `W · 1` | `Int64` | 1.2.0 |
| `ZCARD` | `zcard` | `ZCARD key` | O(1) | `R · 1` | `Int64` | 1.2.0 |
| `ZCOUNT` | `zcount` | `ZCOUNT key min max` | O(log(N) ) with N being the number of elemen… | `R · 1` | `Int64` | 2.0.0 |
| `ZDIFF` | `zdiff` | `ZDIFF numkeys key ... WITHSCORES` | O(L + (N-K) log(N)) worst case where L is th… | `R · num@1,key@2,+1` | `ArrayList<String>` | 6.2.0 |
| `ZDIFFSTORE` | `zdiffstore` | `ZDIFFSTORE destination numkeys key ...` | O(L + (N-K) log(N)) worst case where L is th… | `W · 1,num@2,key@3,+1` | `Int64` | 6.2.0 |
| `ZINCRBY` | `zincrby` | `ZINCRBY key increment member` | O(log(N) ) where N is the number of elements… | `W · 1` | `Float64` | 1.2.0 |
| `ZINTER` | `zinter` | `ZINTER numkeys key ... [WEIGHTS weight ...] [AGGREGATE SUM \| MIN \| MAX \| COUNT] WITHSCORES` | O(N*K) +O(M*log(M)) worst case with N being… | `R · num@1,key@2,+1` | `ArrayList<String>` | 6.2.0 |
| `ZINTERCARD` | `zintercard` | `ZINTERCARD numkeys key ... [LIMIT limit]` | O(N*K) worst case with N being the smallest… | `R · num@1,key@2,+1` | `Int64` | 7.0.0 |
| `ZINTERSTORE` | `zinterstore` | `ZINTERSTORE destination numkeys key ... [WEIGHTS weight ...] [AGGREGATE SUM \| MIN \| MAX \| COUNT]` | O(N*K) +O(M*log(M)) worst case with N being… | `W · 1,num@2,key@3,+1` | `Int64` | 2.0.0 |
| `ZLEXCOUNT` | `zlexcount` | `ZLEXCOUNT key min max` | O(log(N) ) with N being the number of elemen… | `R · 1` | `Int64` | 2.8.9 |
| `ZMOVE` ★ | `zmove` | `ZMOVE source destination MIN \| MAX \| BYSCORE score-min score-max [COUNT count]` | O(log(N) + K*(log(N)+log(M))) where N and M… | `W · 1,2` | `?String` | 8.12.0 |
| `ZMOVEMEMBER` ★ | `zmovemember` | `ZMOVEMEMBER source destination [NX \| XX] MEMBERS num-members member ...` | O(K*(log(N) +log(M))) where K is the number… | `W · 1,2` | `ArrayList<?String>` | 8.12.0 |
| `ZMPOP` | `zmpop` | `ZMPOP numkeys key ... MIN \| MAX [COUNT count]` | O(K) + O(M*log(N)) where K is the number of… | `W · num@1,key@2,+1` | `?(String, ArrayList<(String, Float64)>)` | 7.0.0 |
| `ZMSCORE` | `zmscore` | `ZMSCORE key member ...` | O(N) where N is the number of members being… | `R · 1` | `ArrayList<?Float64>` | 6.2.0 |
| `ZPOPMAX` | `zpopmax` | `ZPOPMAX key [count]` | O(log(N) *M) with N being the number of elem… | `W · 1` | `ArrayList<(String, Float64)>` | 5.0.0 |
| `ZPOPMIN` | `zpopmin` | `ZPOPMIN key [count]` | O(log(N) *M) with N being the number of elem… | `W · 1` | `ArrayList<(String, Float64)>` | 5.0.0 |
| `ZRANDMEMBER` | `zrandmember` | `ZRANDMEMBER key [count WITHSCORES]` | O(N) where N is the number of members returned | `R · 1` | `?String` | 6.2.0 |
| `ZRANGE` | `zrange` | `ZRANGE key start stop [BYSCORE \| BYLEX] REV [LIMIT offset count] WITHSCORES` | O(log(N) +M) with N being the number of elem… | `R · 1` | `ArrayList<(String, Float64)>` | 1.2.0 |
| `ZRANGEBYLEX` | `zrangebylex` | `ZRANGEBYLEX key min max [LIMIT offset count]` | O(log(N) +M) with N being the number of elem… | `R · 1` | `ArrayList<String>` | 2.8.9 |
| `ZRANGEBYSCORE` | `zrangebyscore` | `ZRANGEBYSCORE key min max WITHSCORES [LIMIT offset count]` | O(log(N) +M) with N being the number of elem… | `R · 1` | `ArrayList<(String, Float64)>` | 1.0.5 |
| `ZRANGESTORE` | `zrangestore` | `ZRANGESTORE dst src min max [BYSCORE \| BYLEX] REV [LIMIT offset count]` | O(log(N) +M) with N being the number of elem… | `W · 1,2` | `Int64` | 6.2.0 |
| `ZRANK` | `zrank` | `ZRANK key member WITHSCORE` | O(log(N) ) | `R · 1` | `?Int64` | 2.0.0 |
| `ZREM` | `zrem` | `ZREM key member ...` | O(M*log(N) ) with N being the number of elem… | `W · 1` | `Int64` | 1.2.0 |
| `ZREMRANGEBYLEX` | `zremrangebylex` | `ZREMRANGEBYLEX key min max` | O(log(N) +M) with N being the number of elem… | `W · 1` | `Int64` | 2.8.9 |
| `ZREMRANGEBYRANK` | `zremrangebyrank` | `ZREMRANGEBYRANK key start stop` | O(log(N) +M) with N being the number of elem… | `W · 1` | `Int64` | 2.0.0 |
| `ZREMRANGEBYSCORE` | `zremrangebyscore` | `ZREMRANGEBYSCORE key min max` | O(log(N) +M) with N being the number of elem… | `W · 1` | `Int64` | 1.2.0 |
| `ZREVRANGE` | `zrevrange` | `ZREVRANGE key start stop WITHSCORES` | O(log(N) +M) with N being the number of elem… | `R · 1` | `ArrayList<(String, Float64)>` | 1.2.0 |
| `ZREVRANGEBYLEX` | `zrevrangebylex` | `ZREVRANGEBYLEX key max min [LIMIT offset count]` | O(log(N) +M) with N being the number of elem… | `R · 1` | `ArrayList<String>` | 2.8.9 |
| `ZREVRANGEBYSCORE` | `zrevrangebyscore` | `ZREVRANGEBYSCORE key max min WITHSCORES [LIMIT offset count]` | O(log(N) +M) with N being the number of elem… | `R · 1` | `ArrayList<(String, Float64)>` | 2.2.0 |
| `ZREVRANK` | `zrevrank` | `ZREVRANK key member WITHSCORE` | O(log(N) ) | `R · 1` | `?Int64` | 2.0.0 |
| `ZSCAN` | `zscan` | `ZSCAN key cursor [MATCH pattern] [COUNT count]` | O(1) for every call | `R · 1` | `(Int64, ArrayList<(String, Float64)>)` | 2.8.0 |
| `ZSCORE` | `zscore` | `ZSCORE key member` | O(1) | `R · 1` | `?Float64` | 1.2.0 |
| `ZUNION` | `zunion` | `ZUNION numkeys key ... [WEIGHTS weight ...] [AGGREGATE SUM \| MIN \| MAX \| COUNT] WITHSCORES` | O(N) +O(M*log(M)) with N being the sum of th… | `R · num@1,key@2,+1` | `ArrayList<String>` | 6.2.0 |
| `ZUNIONSTORE` | `zunionstore` | `ZUNIONSTORE destination numkeys key ... [WEIGHTS weight ...] [AGGREGATE SUM \| MIN \| MAX \| COUNT]` | O(N) +O(M log(M)) with N being the sum of th… | `W · 1,num@2,key@3,+1` | `Int64` | 2.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface SortedSetCommand {
    func bzmove(
        source: String,
        destination: String,
        min!: Bool = false,
        max!: Bool = false,
        timeout: Duration,
        count!: ?Int64 = None
    ): ?String
    func bzmpop(
        timeout: Duration,
        keys: Array<String>,
        min!: Bool = false,
        max!: Bool = false,
        count!: ?Int64 = None
    ): ?(String, ArrayList<(String, Float64)>)
    func bzpopmax(keys: Array<String>, timeout: Duration): ?(String, Float64)
    func bzpopmin(keys: Array<String>, timeout: Duration): ?(String, Float64)
    func zadd(
        key: String,
        nx!: Bool = false,
        xx!: Bool = false,
        gt!: Bool = false,
        lt!: Bool = false,
        change!: Bool = false,
        increment!: Bool = false,
        scores: Array<(Float64, String)>
    ): Int64
    func zcard(key: String): Int64
    func zcount(key: String, min: Float64, max: Float64): Int64
    func zdiff(keys: Array<String>, withscores!: Bool = false): ArrayList<String>
    func zdiffstore(destination: String, keys: Array<String>): Int64
    func zincrby(key: String, increment: Float64, member: String): Float64
    func zinter(
        keys: Array<String>,
        weightsWeights!: Array<Int64> = [],
        sum!: Bool = false,
        min!: Bool = false,
        max!: Bool = false,
        count!: Bool = false,
        withscores!: Bool = false
    ): ArrayList<String>
    func zintercard(keys: Array<String>, limit!: ?Int64 = None): Int64
    func zinterstore(
        destination: String,
        keys: Array<String>,
        weightsWeights!: Array<Int64> = [],
        sum!: Bool = false,
        min!: Bool = false,
        max!: Bool = false,
        count!: Bool = false
    ): Int64
    func zlexcount(key: String, min: String, max: String): Int64
    func zmove(
        source: String,
        destination: String,
        min!: Bool = false,
        max!: Bool = false,
        byscoreScoreMin!: ?Float64 = None,
        byscoreScoreMax!: ?Float64 = None,
        count!: ?Int64 = None
    ): ?String
    func zmovemember(
        source: String,
        destination: String,
        nx!: Bool = false,
        xx!: Bool = false,
        membersMembers: Array<String>
    ): ArrayList<?String>
    func zmpop(
        keys: Array<String>,
        min!: Bool = false,
        max!: Bool = false,
        count!: ?Int64 = None
    ): ?(String, ArrayList<(String, Float64)>)
    func zmscore(key: String, members: Array<String>): ArrayList<?Float64>
    func zpopmax(key: String, count!: ?Int64 = None): ArrayList<(String, Float64)>
    func zpopmin(key: String, count!: ?Int64 = None): ArrayList<(String, Float64)>
    func zrandmember(key: String, count!: ?Int64 = None, withscores!: Bool = false): ?String
    func zrange(
        key: String,
        start: String,
        stop: String,
        byscore!: Bool = false,
        bylex!: Bool = false,
        rev!: Bool = false,
        limitOffset!: ?Int64 = None,
        limitCount!: ?Int64 = None,
        withscores!: Bool = false
    ): ArrayList<(String, Float64)>
    func zrangebylex(
        key: String,
        min: String,
        max: String,
        limitOffset!: ?Int64 = None,
        limitCount!: ?Int64 = None
    ): ArrayList<String>
    func zrangebyscore(
        key: String,
        min: Float64,
        max: Float64,
        withscores!: Bool = false,
        limitOffset!: ?Int64 = None,
        limitCount!: ?Int64 = None
    ): ArrayList<(String, Float64)>
    func zrangestore(
        dst: String,
        src: String,
        min: String,
        max: String,
        byscore!: Bool = false,
        bylex!: Bool = false,
        rev!: Bool = false,
        limitOffset!: ?Int64 = None,
        limitCount!: ?Int64 = None
    ): Int64
    func zrank(key: String, member: String, withscore!: Bool = false): ?Int64
    func zrem(key: String, members: Array<String>): Int64
    func zremrangebylex(key: String, min: String, max: String): Int64
    func zremrangebyrank(key: String, start: Int64, stop: Int64): Int64
    func zremrangebyscore(key: String, min: Float64, max: Float64): Int64
    func zrevrange(
        key: String,
        start: Int64,
        stop: Int64,
        withscores!: Bool = false
    ): ArrayList<(String, Float64)>
    func zrevrangebylex(
        key: String,
        max: String,
        min: String,
        limitOffset!: ?Int64 = None,
        limitCount!: ?Int64 = None
    ): ArrayList<String>
    func zrevrangebyscore(
        key: String,
        max: Float64,
        min: Float64,
        withscores!: Bool = false,
        limitOffset!: ?Int64 = None,
        limitCount!: ?Int64 = None
    ): ArrayList<(String, Float64)>
    func zrevrank(key: String, member: String, withscore!: Bool = false): ?Int64
    func zscan(
        key: String,
        cursor: Int64,
        matchCmdPattern!: ?String = None,
        count!: ?Int64 = None
    ): (Int64, ArrayList<(String, Float64)>)
    func zscore(key: String, member: String): ?Float64
    func zunion(
        keys: Array<String>,
        weightsWeights!: Array<Int64> = [],
        sum!: Bool = false,
        min!: Bool = false,
        max!: Bool = false,
        count!: Bool = false,
        withscores!: Bool = false
    ): ArrayList<String>
    func zunionstore(
        destination: String,
        keys: Array<String>,
        weightsWeights!: Array<Int64> = [],
        sum!: Bool = false,
        min!: Bool = false,
        max!: Bool = false,
        count!: Bool = false
    ): Int64
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
