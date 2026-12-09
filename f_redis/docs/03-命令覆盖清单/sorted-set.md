# 有序集合（Sorted set） · `SortedSetCommand`

有序集合命令，含按排名/分数/字典序三套区间接口、`ZADD` 的全部条件选项，以及 8.12 的跨集合移动（`ZMOVE`/`BZMOVE`/`ZMOVEMEMBER`）。

- Redis 命令组：`sorted-set`
- 命令数：**38**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `BZMOVE` ★ | `bzmove` | `BZMOVE source destination MIN \| MAX timeout [COUNT count]` | O(K*(log(N) +log(M))) where K is the number… | `WB · 1,2` | 8.12.0 |
| `BZMPOP` | `bzmpop` | `BZMPOP timeout numkeys key ... MIN \| MAX [COUNT count]` | O(K) + O(M*log(N)) where K is the number of… | `WB · num@2,key@3,+1` | 7.0.0 |
| `BZPOPMAX` | `bzpopmax` | `BZPOPMAX key ... timeout` | O(log(N) ) with N being the number of elemen… | `WB · ` | 5.0.0 |
| `BZPOPMIN` | `bzpopmin` | `BZPOPMIN key ... timeout` | O(log(N) ) with N being the number of elemen… | `WB · ` | 5.0.0 |
| `ZADD` | `zadd` | `ZADD key [NX \| XX] [GT \| LT] CH INCR score member ...` | O(log(N) ) for each item added, where N is t… | `W · 1` | 1.2.0 |
| `ZCARD` | `zcard` | `ZCARD key` | O(1) | `R · 1` | 1.2.0 |
| `ZCOUNT` | `zcount` | `ZCOUNT key min max` | O(log(N) ) with N being the number of elemen… | `R · 1` | 2.0.0 |
| `ZDIFF` | `zdiff` | `ZDIFF numkeys key ... WITHSCORES` | O(L + (N-K) log(N)) worst case where L is th… | `R · num@1,key@2,+1` | 6.2.0 |
| `ZDIFFSTORE` | `zdiffstore` | `ZDIFFSTORE destination numkeys key ...` | O(L + (N-K) log(N)) worst case where L is th… | `W · 1,num@2,key@3,+1` | 6.2.0 |
| `ZINCRBY` | `zincrby` | `ZINCRBY key increment member` | O(log(N) ) where N is the number of elements… | `W · 1` | 1.2.0 |
| `ZINTER` | `zinter` | `ZINTER numkeys key ... [WEIGHTS weight ...] [AGGREGATE SUM \| MIN \| MAX \| COUNT] WITHSCORES` | O(N*K) +O(M*log(M)) worst case with N being… | `R · num@1,key@2,+1` | 6.2.0 |
| `ZINTERCARD` | `zintercard` | `ZINTERCARD numkeys key ... [LIMIT limit]` | O(N*K) worst case with N being the smallest… | `R · num@1,key@2,+1` | 7.0.0 |
| `ZINTERSTORE` | `zinterstore` | `ZINTERSTORE destination numkeys key ... [WEIGHTS weight ...] [AGGREGATE SUM \| MIN \| MAX \| COUNT]` | O(N*K) +O(M*log(M)) worst case with N being… | `W · 1,num@2,key@3,+1` | 2.0.0 |
| `ZLEXCOUNT` | `zlexcount` | `ZLEXCOUNT key min max` | O(log(N) ) with N being the number of elemen… | `R · 1` | 2.8.9 |
| `ZMOVE` ★ | `zmove` | `ZMOVE source destination MIN \| MAX \| BYSCORE score-min score-max [COUNT count]` | O(log(N) + K*(log(N)+log(M))) where N and M… | `W · 1,2` | 8.12.0 |
| `ZMOVEMEMBER` ★ | `zmovemember` | `ZMOVEMEMBER source destination [NX \| XX] MEMBERS num-members member ...` | O(K*(log(N) +log(M))) where K is the number… | `W · 1,2` | 8.12.0 |
| `ZMPOP` | `zmpop` | `ZMPOP numkeys key ... MIN \| MAX [COUNT count]` | O(K) + O(M*log(N)) where K is the number of… | `W · num@1,key@2,+1` | 7.0.0 |
| `ZMSCORE` | `zmscore` | `ZMSCORE key member ...` | O(N) where N is the number of members being… | `R · 1` | 6.2.0 |
| `ZPOPMAX` | `zpopmax` | `ZPOPMAX key [count]` | O(log(N) *M) with N being the number of elem… | `W · 1` | 5.0.0 |
| `ZPOPMIN` | `zpopmin` | `ZPOPMIN key [count]` | O(log(N) *M) with N being the number of elem… | `W · 1` | 5.0.0 |
| `ZRANDMEMBER` | `zrandmember` | `ZRANDMEMBER key [count WITHSCORES]` | O(N) where N is the number of members returned | `R · 1` | 6.2.0 |
| `ZRANGE` | `zrange` | `ZRANGE key start stop [BYSCORE \| BYLEX] REV [LIMIT offset count] WITHSCORES` | O(log(N) +M) with N being the number of elem… | `R · 1` | 1.2.0 |
| `ZRANGEBYLEX` | `zrangebylex` | `ZRANGEBYLEX key min max [LIMIT offset count]` | O(log(N) +M) with N being the number of elem… | `R · 1` | 2.8.9 |
| `ZRANGEBYSCORE` | `zrangebyscore` | `ZRANGEBYSCORE key min max WITHSCORES [LIMIT offset count]` | O(log(N) +M) with N being the number of elem… | `R · 1` | 1.0.5 |
| `ZRANGESTORE` | `zrangestore` | `ZRANGESTORE dst src min max [BYSCORE \| BYLEX] REV [LIMIT offset count]` | O(log(N) +M) with N being the number of elem… | `W · 1,2` | 6.2.0 |
| `ZRANK` | `zrank` | `ZRANK key member WITHSCORE` | O(log(N) ) | `R · 1` | 2.0.0 |
| `ZREM` | `zrem` | `ZREM key member ...` | O(M*log(N) ) with N being the number of elem… | `W · 1` | 1.2.0 |
| `ZREMRANGEBYLEX` | `zremrangebylex` | `ZREMRANGEBYLEX key min max` | O(log(N) +M) with N being the number of elem… | `W · 1` | 2.8.9 |
| `ZREMRANGEBYRANK` | `zremrangebyrank` | `ZREMRANGEBYRANK key start stop` | O(log(N) +M) with N being the number of elem… | `W · 1` | 2.0.0 |
| `ZREMRANGEBYSCORE` | `zremrangebyscore` | `ZREMRANGEBYSCORE key min max` | O(log(N) +M) with N being the number of elem… | `W · 1` | 1.2.0 |
| `ZREVRANGE` | `zrevrange` | `ZREVRANGE key start stop WITHSCORES` | O(log(N) +M) with N being the number of elem… | `R · 1` | 1.2.0 |
| `ZREVRANGEBYLEX` | `zrevrangebylex` | `ZREVRANGEBYLEX key max min [LIMIT offset count]` | O(log(N) +M) with N being the number of elem… | `R · 1` | 2.8.9 |
| `ZREVRANGEBYSCORE` | `zrevrangebyscore` | `ZREVRANGEBYSCORE key max min WITHSCORES [LIMIT offset count]` | O(log(N) +M) with N being the number of elem… | `R · 1` | 2.2.0 |
| `ZREVRANK` | `zrevrank` | `ZREVRANK key member WITHSCORE` | O(log(N) ) | `R · 1` | 2.0.0 |
| `ZSCAN` | `zscan` | `ZSCAN key cursor [MATCH pattern] [COUNT count]` | O(1) for every call | `R · 1` | 2.8.0 |
| `ZSCORE` | `zscore` | `ZSCORE key member` | O(1) | `R · 1` | 1.2.0 |
| `ZUNION` | `zunion` | `ZUNION numkeys key ... [WEIGHTS weight ...] [AGGREGATE SUM \| MIN \| MAX \| COUNT] WITHSCORES` | O(N) +O(M*log(M)) with N being the sum of th… | `R · num@1,key@2,+1` | 6.2.0 |
| `ZUNIONSTORE` | `zunionstore` | `ZUNIONSTORE destination numkeys key ... [WEIGHTS weight ...] [AGGREGATE SUM \| MIN \| MAX \| COUNT]` | O(N) +O(M log(M)) with N being the sum of th… | `W · 1,num@2,key@3,+1` | 2.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface SortedSetCommand {
    func bzmove(args: Array<String>): RedisValue
    func bzmpop(args: Array<String>): RedisValue
    func bzpopmax(args: Array<String>): RedisValue
    func bzpopmin(args: Array<String>): RedisValue
    func zadd(args: Array<String>): RedisValue
    func zcard(args: Array<String>): RedisValue
    func zcount(args: Array<String>): RedisValue
    func zdiff(args: Array<String>): RedisValue
    func zdiffstore(args: Array<String>): RedisValue
    func zincrby(args: Array<String>): RedisValue
    func zinter(args: Array<String>): RedisValue
    func zintercard(args: Array<String>): RedisValue
    func zinterstore(args: Array<String>): RedisValue
    func zlexcount(args: Array<String>): RedisValue
    func zmove(args: Array<String>): RedisValue
    func zmovemember(args: Array<String>): RedisValue
    func zmpop(args: Array<String>): RedisValue
    func zmscore(args: Array<String>): RedisValue
    func zpopmax(args: Array<String>): RedisValue
    func zpopmin(args: Array<String>): RedisValue
    func zrandmember(args: Array<String>): RedisValue
    func zrange(args: Array<String>): RedisValue
    func zrangebylex(args: Array<String>): RedisValue
    func zrangebyscore(args: Array<String>): RedisValue
    func zrangestore(args: Array<String>): RedisValue
    func zrank(args: Array<String>): RedisValue
    func zrem(args: Array<String>): RedisValue
    func zremrangebylex(args: Array<String>): RedisValue
    func zremrangebyrank(args: Array<String>): RedisValue
    func zremrangebyscore(args: Array<String>): RedisValue
    func zrevrange(args: Array<String>): RedisValue
    func zrevrangebylex(args: Array<String>): RedisValue
    func zrevrangebyscore(args: Array<String>): RedisValue
    func zrevrank(args: Array<String>): RedisValue
    func zscan(args: Array<String>): RedisValue
    func zscore(args: Array<String>): RedisValue
    func zunion(args: Array<String>): RedisValue
    func zunionstore(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
