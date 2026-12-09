# 集合（Set） · `SetCommand`

集合命令，含 8.12 新增的成员级 TTL（`SADDEX`/`SEXPIRE`/`SPTTL`/`SPERSIST` 等）与集合运算的基数/存储两种形态。

- Redis 命令组：`set`
- 返回类型：已定 **29** 条 / 待核定 **0** 条（`T`）
- 命令数：**29**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `SADD` | `sadd` | `SADD key member ...` | O(1) for each element added, so O(N) to add… | `W · 1` | `Int64` | 1.0.0 |
| `SADDEX` ★ | `saddex` | `SADDEX key [MNX \| MXX] [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| KEEPTTL] MEMBERS nummembers member ...` | O(N) where N is the number of members being… | `W · 1` | `Int64` | 8.12.0 |
| `SCARD` | `scard` | `SCARD key` | O(1) | `R · 1` | `Int64` | 1.0.0 |
| `SDIFF` | `sdiff` | `SDIFF key ...` | O(N) where N is the total number of elements… | `R · 1..N` | `ArrayList<String>` | 1.0.0 |
| `SDIFFCARD` | `sdiffcard` | `SDIFFCARD numkeys key ... [LIMIT limit]` | O(N) where N is the total number of elements… | `R · num@1,key@2,+1` | `Int64` | 8.10.0 |
| `SDIFFSTORE` | `sdiffstore` | `SDIFFSTORE destination key ...` | O(N) where N is the total number of elements… | `W · 1,2..N` | `Int64` | 1.0.0 |
| `SEXPIRE` ★ | `sexpire` | `SEXPIRE key seconds [NX \| XX \| GT \| LT] MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | `ArrayList<Int64>` | 8.12.0 |
| `SEXPIREAT` ★ | `sexpireat` | `SEXPIREAT key unix-time-seconds [NX \| XX \| GT \| LT] MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | `ArrayList<Int64>` | 8.12.0 |
| `SEXPIRETIME` ★ | `sexpiretime` | `SEXPIRETIME key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `R · 1` | `ArrayList<Int64>` | 8.12.0 |
| `SINTER` | `sinter` | `SINTER key ...` | O(N*M) worst case where N is the cardinality… | `R · 1..N` | `ArrayList<String>` | 1.0.0 |
| `SINTERCARD` | `sintercard` | `SINTERCARD numkeys key ... [LIMIT limit]` | O(N*M) worst case where N is the cardinality… | `R · num@1,key@2,+1` | `Int64` | 7.0.0 |
| `SINTERSTORE` | `sinterstore` | `SINTERSTORE destination key ...` | O(N*M) worst case where N is the cardinality… | `W · 1,2..N` | `Int64` | 1.0.0 |
| `SISMEMBER` | `sismember` | `SISMEMBER key member` | O(1) | `R · 1` | `Bool` | 1.0.0 |
| `SMEMBERS` | `smembers` | `SMEMBERS key` | O(N) where N is the set cardinality | `R · 1` | `HashSet<String>` | 1.0.0 |
| `SMISMEMBER` | `smismember` | `SMISMEMBER key member ...` | O(N) where N is the number of elements being… | `R · 1` | `ArrayList<Bool>` | 6.2.0 |
| `SMOVE` | `smove` | `SMOVE source destination member` | O(1) | `W · 1,2` | `Bool` | 1.0.0 |
| `SPERSIST` ★ | `spersist` | `SPERSIST key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | `ArrayList<Int64>` | 8.12.0 |
| `SPEXPIRE` ★ | `spexpire` | `SPEXPIRE key milliseconds [NX \| XX \| GT \| LT] MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | `ArrayList<Int64>` | 8.12.0 |
| `SPEXPIREAT` ★ | `spexpireat` | `SPEXPIREAT key unix-time-milliseconds [NX \| XX \| GT \| LT] MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | `ArrayList<Int64>` | 8.12.0 |
| `SPEXPIRETIME` ★ | `spexpiretime` | `SPEXPIRETIME key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `R · 1` | `ArrayList<Int64>` | 8.12.0 |
| `SPOP` | `spop` | `SPOP key [count]` | Without the count argument O(1), otherwise O… | `W · 1` | `?String` | 1.0.0 |
| `SPTTL` ★ | `spttl` | `SPTTL key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `R · 1` | `ArrayList<Int64>` | 8.12.0 |
| `SRANDMEMBER` | `srandmember` | `SRANDMEMBER key [count]` | Without the count argument O(1), otherwise O… | `R · 1` | `?String` | 1.0.0 |
| `SREM` | `srem` | `SREM key member ...` | O(N) where N is the number of members to be… | `W · 1` | `Int64` | 1.0.0 |
| `SSCAN` | `sscan` | `SSCAN key cursor [MATCH pattern] [COUNT count]` | O(1) for every call | `R · 1` | `(Int64, ArrayList<String>)` | 2.8.0 |
| `STTL` ★ | `sttl` | `STTL key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `R · 1` | `ArrayList<Int64>` | 8.12.0 |
| `SUNION` | `sunion` | `SUNION key ...` | O(N) where N is the total number of elements… | `R · 1..N` | `ArrayList<String>` | 1.0.0 |
| `SUNIONCARD` | `sunioncard` | `SUNIONCARD numkeys key ... APPROX [LIMIT limit]` | O(N) where N is the total number of elements… | `R · num@1,key@2,+1` | `Int64` | 8.10.0 |
| `SUNIONSTORE` | `sunionstore` | `SUNIONSTORE destination key ...` | O(N) where N is the total number of elements… | `W · 1,2..N` | `Int64` | 1.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface SetCommand {
    func sadd(key: String, members: Array<String>): Int64
    func saddex(
        key: String,
        mnx!: Bool = false,
        mxx!: Bool = false,
        exSeconds!: ?Int64 = None,
        pxMilliseconds!: ?Int64 = None,
        exatUnixTimeSeconds!: ?Int64 = None,
        pxatUnixTimeMilliseconds!: ?Int64 = None,
        keepttl!: Bool = false,
        membersMembers: Array<String>
    ): Int64
    func scard(key: String): Int64
    func sdiff(keys: Array<String>): ArrayList<String>
    func sdiffcard(keys: Array<String>, limit!: ?Int64 = None): Int64
    func sdiffstore(destination: String, keys: Array<String>): Int64
    func sexpire(
        key: String,
        seconds: Int64,
        nx!: Bool = false,
        xx!: Bool = false,
        gt!: Bool = false,
        lt!: Bool = false,
        membersMembers: Array<String>
    ): ArrayList<Int64>
    func sexpireat(
        key: String,
        unixTimeSeconds: Int64,
        nx!: Bool = false,
        xx!: Bool = false,
        gt!: Bool = false,
        lt!: Bool = false,
        membersMembers: Array<String>
    ): ArrayList<Int64>
    func sexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64>
    func sinter(keys: Array<String>): ArrayList<String>
    func sintercard(keys: Array<String>, limit!: ?Int64 = None): Int64
    func sinterstore(destination: String, keys: Array<String>): Int64
    func sismember(key: String, member: String): Bool
    func smembers(key: String): HashSet<String>
    func smismember(key: String, members: Array<String>): ArrayList<Bool>
    func smove(source: String, destination: String, member: String): Bool
    func spersist(key: String, membersMembers: Array<String>): ArrayList<Int64>
    func spexpire(
        key: String,
        milliseconds: Int64,
        nx!: Bool = false,
        xx!: Bool = false,
        gt!: Bool = false,
        lt!: Bool = false,
        membersMembers: Array<String>
    ): ArrayList<Int64>
    func spexpireat(
        key: String,
        unixTimeMilliseconds: Int64,
        nx!: Bool = false,
        xx!: Bool = false,
        gt!: Bool = false,
        lt!: Bool = false,
        membersMembers: Array<String>
    ): ArrayList<Int64>
    func spexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64>
    func spop(key: String, count!: ?Int64 = None): ?String
    func spttl(key: String, membersMembers: Array<String>): ArrayList<Int64>
    func srandmember(key: String, count!: ?Int64 = None): ?String
    func srem(key: String, members: Array<String>): Int64
    func sscan(
        key: String,
        cursor: Int64,
        matchCmdPattern!: ?String = None,
        count!: ?Int64 = None
    ): (Int64, ArrayList<String>)
    func sttl(key: String, membersMembers: Array<String>): ArrayList<Int64>
    func sunion(keys: Array<String>): ArrayList<String>
    func sunioncard(keys: Array<String>, approx!: Bool = false, limit!: ?Int64 = None): Int64
    func sunionstore(destination: String, keys: Array<String>): Int64
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
