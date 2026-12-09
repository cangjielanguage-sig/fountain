# 集合（Set） · `SetCommand`

集合命令，含 8.12 新增的成员级 TTL（`SADDEX`/`SEXPIRE`/`SPTTL`/`SPERSIST` 等）与集合运算的基数/存储两种形态。

- Redis 命令组：`set`
- 返回类型：已定 **10** 条 / 待核定 **19** 条（`T`）
- 命令数：**29**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `SADD` | `sadd` | `SADD key member ...` | O(1) for each element added, so O(N) to add… | `W · 1` | `Int64` | 1.0.0 |
| `SADDEX` ★ | `saddex` | `SADDEX key [MNX \| MXX] [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| KEEPTTL] MEMBERS nummembers member ...` | O(N) where N is the number of members being… | `W · 1` | `T`（待核定） | 8.12.0 |
| `SCARD` | `scard` | `SCARD key` | O(1) | `R · 1` | `Int64` | 1.0.0 |
| `SDIFF` | `sdiff` | `SDIFF key ...` | O(N) where N is the total number of elements… | `R · 1..N` | `ArrayList<String>` | 1.0.0 |
| `SDIFFCARD` | `sdiffcard` | `SDIFFCARD numkeys key ... [LIMIT limit]` | O(N) where N is the total number of elements… | `R · num@1,key@2,+1` | `T`（待核定） | 8.10.0 |
| `SDIFFSTORE` | `sdiffstore` | `SDIFFSTORE destination key ...` | O(N) where N is the total number of elements… | `W · 1,2..N` | `T`（待核定） | 1.0.0 |
| `SEXPIRE` ★ | `sexpire` | `SEXPIRE key seconds [NX \| XX \| GT \| LT] MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | `T`（待核定） | 8.12.0 |
| `SEXPIREAT` ★ | `sexpireat` | `SEXPIREAT key unix-time-seconds [NX \| XX \| GT \| LT] MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | `T`（待核定） | 8.12.0 |
| `SEXPIRETIME` ★ | `sexpiretime` | `SEXPIRETIME key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `R · 1` | `T`（待核定） | 8.12.0 |
| `SINTER` | `sinter` | `SINTER key ...` | O(N*M) worst case where N is the cardinality… | `R · 1..N` | `ArrayList<String>` | 1.0.0 |
| `SINTERCARD` | `sintercard` | `SINTERCARD numkeys key ... [LIMIT limit]` | O(N*M) worst case where N is the cardinality… | `R · num@1,key@2,+1` | `T`（待核定） | 7.0.0 |
| `SINTERSTORE` | `sinterstore` | `SINTERSTORE destination key ...` | O(N*M) worst case where N is the cardinality… | `W · 1,2..N` | `T`（待核定） | 1.0.0 |
| `SISMEMBER` | `sismember` | `SISMEMBER key member` | O(1) | `R · 1` | `T`（待核定） | 1.0.0 |
| `SMEMBERS` | `smembers` | `SMEMBERS key` | O(N) where N is the set cardinality | `R · 1` | `HashSet<String>` | 1.0.0 |
| `SMISMEMBER` | `smismember` | `SMISMEMBER key member ...` | O(N) where N is the number of elements being… | `R · 1` | `T`（待核定） | 6.2.0 |
| `SMOVE` | `smove` | `SMOVE source destination member` | O(1) | `W · 1,2` | `Bool` | 1.0.0 |
| `SPERSIST` ★ | `spersist` | `SPERSIST key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | `T`（待核定） | 8.12.0 |
| `SPEXPIRE` ★ | `spexpire` | `SPEXPIRE key milliseconds [NX \| XX \| GT \| LT] MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | `T`（待核定） | 8.12.0 |
| `SPEXPIREAT` ★ | `spexpireat` | `SPEXPIREAT key unix-time-milliseconds [NX \| XX \| GT \| LT] MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `W · 1` | `T`（待核定） | 8.12.0 |
| `SPEXPIRETIME` ★ | `spexpiretime` | `SPEXPIRETIME key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `R · 1` | `T`（待核定） | 8.12.0 |
| `SPOP` | `spop` | `SPOP key [count]` | Without the count argument O(1), otherwise O… | `W · 1` | `?String` | 1.0.0 |
| `SPTTL` ★ | `spttl` | `SPTTL key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `R · 1` | `T`（待核定） | 8.12.0 |
| `SRANDMEMBER` | `srandmember` | `SRANDMEMBER key [count]` | Without the count argument O(1), otherwise O… | `R · 1` | `?String` | 1.0.0 |
| `SREM` | `srem` | `SREM key member ...` | O(N) where N is the number of members to be… | `W · 1` | `Int64` | 1.0.0 |
| `SSCAN` | `sscan` | `SSCAN key cursor [MATCH pattern] [COUNT count]` | O(1) for every call | `R · 1` | `T`（待核定） | 2.8.0 |
| `STTL` ★ | `sttl` | `STTL key MEMBERS nummembers member ...` | O(N) where N is the number of specified memb… | `R · 1` | `T`（待核定） | 8.12.0 |
| `SUNION` | `sunion` | `SUNION key ...` | O(N) where N is the total number of elements… | `R · 1..N` | `ArrayList<String>` | 1.0.0 |
| `SUNIONCARD` | `sunioncard` | `SUNIONCARD numkeys key ... APPROX [LIMIT limit]` | O(N) where N is the total number of elements… | `R · num@1,key@2,+1` | `T`（待核定） | 8.10.0 |
| `SUNIONSTORE` | `sunionstore` | `SUNIONSTORE destination key ...` | O(N) where N is the total number of elements… | `W · 1,2..N` | `T`（待核定） | 1.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface SetCommand {
    func sadd(args: Array<String>): Int64
    func saddex(args: Array<String>): T  // 返回类型待核定
    func scard(args: Array<String>): Int64
    func sdiff(args: Array<String>): ArrayList<String>
    func sdiffcard(args: Array<String>): T  // 返回类型待核定
    func sdiffstore(args: Array<String>): T  // 返回类型待核定
    func sexpire(args: Array<String>): T  // 返回类型待核定
    func sexpireat(args: Array<String>): T  // 返回类型待核定
    func sexpiretime(args: Array<String>): T  // 返回类型待核定
    func sinter(args: Array<String>): ArrayList<String>
    func sintercard(args: Array<String>): T  // 返回类型待核定
    func sinterstore(args: Array<String>): T  // 返回类型待核定
    func sismember(args: Array<String>): T  // 返回类型待核定
    func smembers(args: Array<String>): HashSet<String>
    func smismember(args: Array<String>): T  // 返回类型待核定
    func smove(args: Array<String>): Bool
    func spersist(args: Array<String>): T  // 返回类型待核定
    func spexpire(args: Array<String>): T  // 返回类型待核定
    func spexpireat(args: Array<String>): T  // 返回类型待核定
    func spexpiretime(args: Array<String>): T  // 返回类型待核定
    func spop(args: Array<String>): ?String
    func spttl(args: Array<String>): T  // 返回类型待核定
    func srandmember(args: Array<String>): ?String
    func srem(args: Array<String>): Int64
    func sscan(args: Array<String>): T  // 返回类型待核定
    func sttl(args: Array<String>): T  // 返回类型待核定
    func sunion(args: Array<String>): ArrayList<String>
    func sunioncard(args: Array<String>): T  // 返回类型待核定
    func sunionstore(args: Array<String>): T  // 返回类型待核定
}
```

> 骨架统一用 `args: Array<String>` 形态保证 555 条覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
