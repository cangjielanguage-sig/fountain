# 集合（Set） · `SetCommand`

集合命令，含 8.12 新增的成员级 TTL（`SADDEX`/`SEXPIRE`/`SPTTL`/`SPERSIST` 等）与集合运算的基数/存储两种形态。

- Redis 命令组：`set`
- 命令数：**29**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `SADD` | `sadd` | `SADD key member ...` | O(1) for each element added, so O(N) to add… | `W · 1` | 1.0.0 |
| `SADDEX` ★ | `saddex` | `SADDEX key [MNX \| MXX] [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| KEEPTTL] MEMBERS nummembers member ...` | O(N) where N is the number of members being… | `W · 1` | 8.12.0 |
| `SCARD` | `scard` | `SCARD key` | O(1) | `R · 1` | 1.0.0 |
| `SDIFF` | `sdiff` | `SDIFF key ...` | O(N) where N is the total number of elements… | `R · 1..N` | 1.0.0 |
| `SDIFFCARD` | `sdiffcard` | `SDIFFCARD numkeys key ... [LIMIT limit]` | O(N) where N is the total number of elements… | `R · num@1,key@2,+1` | 8.10.0 |
| `SDIFFSTORE` | `sdiffstore` | `SDIFFSTORE destination key ...` | O(N) where N is the total number of elements… | `W · 1,2..N` | 1.0.0 |
| `SEXPIRE` ★ | `sexpire` | `SEXPIRE key seconds [NX \| XX \| GT \| LT] MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | 8.12.0 |
| `SEXPIREAT` ★ | `sexpireat` | `SEXPIREAT key unix-time-seconds [NX \| XX \| GT \| LT] MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | 8.12.0 |
| `SEXPIRETIME` ★ | `sexpiretime` | `SEXPIRETIME key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `R · 1` | 8.12.0 |
| `SINTER` | `sinter` | `SINTER key ...` | O(N*M) worst case where N is the cardinality… | `R · 1..N` | 1.0.0 |
| `SINTERCARD` | `sintercard` | `SINTERCARD numkeys key ... [LIMIT limit]` | O(N*M) worst case where N is the cardinality… | `R · num@1,key@2,+1` | 7.0.0 |
| `SINTERSTORE` | `sinterstore` | `SINTERSTORE destination key ...` | O(N*M) worst case where N is the cardinality… | `W · 1,2..N` | 1.0.0 |
| `SISMEMBER` | `sismember` | `SISMEMBER key member` | O(1) | `R · 1` | 1.0.0 |
| `SMEMBERS` | `smembers` | `SMEMBERS key` | O(N) where N is the set cardinality | `R · 1` | 1.0.0 |
| `SMISMEMBER` | `smismember` | `SMISMEMBER key member ...` | O(N) where N is the number of elements being… | `R · 1` | 6.2.0 |
| `SMOVE` | `smove` | `SMOVE source destination member` | O(1) | `W · 1,2` | 1.0.0 |
| `SPERSIST` ★ | `spersist` | `SPERSIST key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | 8.12.0 |
| `SPEXPIRE` ★ | `spexpire` | `SPEXPIRE key milliseconds [NX \| XX \| GT \| LT] MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | 8.12.0 |
| `SPEXPIREAT` ★ | `spexpireat` | `SPEXPIREAT key unix-time-milliseconds [NX \| XX \| GT \| LT] MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | 8.12.0 |
| `SPEXPIRETIME` ★ | `spexpiretime` | `SPEXPIRETIME key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `R · 1` | 8.12.0 |
| `SPOP` | `spop` | `SPOP key [count]` | Without the count argument O(1), otherwise O… | `W · 1` | 1.0.0 |
| `SPTTL` ★ | `spttl` | `SPTTL key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `R · 1` | 8.12.0 |
| `SRANDMEMBER` | `srandmember` | `SRANDMEMBER key [count]` | Without the count argument O(1), otherwise O… | `R · 1` | 1.0.0 |
| `SREM` | `srem` | `SREM key member ...` | O(N) where N is the number of members to be… | `W · 1` | 1.0.0 |
| `SSCAN` | `sscan` | `SSCAN key cursor [MATCH pattern] [COUNT count]` | O(1) for every call | `R · 1` | 2.8.0 |
| `STTL` ★ | `sttl` | `STTL key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `R · 1` | 8.12.0 |
| `SUNION` | `sunion` | `SUNION key ...` | O(N) where N is the total number of elements… | `R · 1..N` | 1.0.0 |
| `SUNIONCARD` | `sunioncard` | `SUNIONCARD numkeys key ... APPROX [LIMIT limit]` | O(N) where N is the total number of elements… | `R · num@1,key@2,+1` | 8.10.0 |
| `SUNIONSTORE` | `sunionstore` | `SUNIONSTORE destination key ...` | O(N) where N is the total number of elements… | `W · 1,2..N` | 1.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface SetCommand {
    func sadd(args: Array<String>): RedisValue
    func saddex(args: Array<String>): RedisValue
    func scard(args: Array<String>): RedisValue
    func sdiff(args: Array<String>): RedisValue
    func sdiffcard(args: Array<String>): RedisValue
    func sdiffstore(args: Array<String>): RedisValue
    func sexpire(args: Array<String>): RedisValue
    func sexpireat(args: Array<String>): RedisValue
    func sexpiretime(args: Array<String>): RedisValue
    func sinter(args: Array<String>): RedisValue
    func sintercard(args: Array<String>): RedisValue
    func sinterstore(args: Array<String>): RedisValue
    func sismember(args: Array<String>): RedisValue
    func smembers(args: Array<String>): RedisValue
    func smismember(args: Array<String>): RedisValue
    func smove(args: Array<String>): RedisValue
    func spersist(args: Array<String>): RedisValue
    func spexpire(args: Array<String>): RedisValue
    func spexpireat(args: Array<String>): RedisValue
    func spexpiretime(args: Array<String>): RedisValue
    func spop(args: Array<String>): RedisValue
    func spttl(args: Array<String>): RedisValue
    func srandmember(args: Array<String>): RedisValue
    func srem(args: Array<String>): RedisValue
    func sscan(args: Array<String>): RedisValue
    func sttl(args: Array<String>): RedisValue
    func sunion(args: Array<String>): RedisValue
    func sunioncard(args: Array<String>): RedisValue
    func sunionstore(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
