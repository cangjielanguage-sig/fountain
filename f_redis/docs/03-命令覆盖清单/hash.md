# 哈希（Hash） · `HashCommand`

哈希表命令，含 8.0 起的字段级 TTL（`HEXPIRE`/`HPEXPIRE`/`HPERSIST`）与 `HGETEX`/`HGETDEL`，以及 8.12 的 `HIMPORT` 家族（跨实例导入）。

- Redis 命令组：`hash`
- 返回类型：已定 **9** 条 / 待核定 **24** 条（`T`）
- 命令数：**33**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `HDEL` | `hdel` | `HDEL key field ...` | O(N) where N is the number of fields to be r… | `W · 1` | `Int64` | 2.0.0 |
| `HEXISTS` | `hexists` | `HEXISTS key field` | O(1) | `R · 1` | `T`（待核定） | 2.0.0 |
| `HEXPIRE` | `hexpire` | `HEXPIRE key seconds [NX \| XX \| GT \| LT] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | `T`（待核定） | 7.4.0 |
| `HEXPIREAT` | `hexpireat` | `HEXPIREAT key unix-time-seconds [NX \| XX \| GT \| LT] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | `T`（待核定） | 7.4.0 |
| `HEXPIRETIME` | `hexpiretime` | `HEXPIRETIME key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `R · 1` | `T`（待核定） | 7.4.0 |
| `HGET` | `hget` | `HGET key field` | O(1) | `R · 1` | `?String` | 2.0.0 |
| `HGETALL` | `hgetall` | `HGETALL key` | O(N) where N is the size of the hash | `R · 1` | `HashMap<String, String>` | 2.0.0 |
| `HGETDEL` | `hgetdel` | `HGETDEL key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | `T`（待核定） | 8.0.0 |
| `HGETEX` | `hgetex` | `HGETEX key [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| PERSIST] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | `T`（待核定） | 8.0.0 |
| `HIMPORT` | `himport` | `HIMPORT <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 8.10.0 |
| `HIMPORT DISCARD` | `himportDiscard` | `HIMPORT DISCARD fieldset-name` | O(N) where N is the number of session-local… | `— · —` | `T`（待核定） | 8.10.0 |
| `HIMPORT DISCARDALL` | `himportDiscardall` | `HIMPORT DISCARDALL <见官方文档>` | O(N) where N is the number of session-local… | `— · —` | `T`（待核定） | 8.10.0 |
| `HIMPORT PREPARE` | `himportPrepare` | `HIMPORT PREPARE fieldset-name field ...` | O(N*log(N) ) where N is the number of fields | `— · —` | `T`（待核定） | 8.10.0 |
| `HIMPORT SET` | `himportSet` | `HIMPORT SET key fieldset-name value ...` | O(N) where N is the number of fields in the… | `W · 2` | `T`（待核定） | 8.10.0 |
| `HINCRBY` | `hincrby` | `HINCRBY key field increment` | O(1) | `W · 1` | `Int64` | 2.0.0 |
| `HINCRBYFLOAT` | `hincrbyfloat` | `HINCRBYFLOAT key field increment` | O(1) | `W · 1` | `T`（待核定） | 2.6.0 |
| `HKEYS` | `hkeys` | `HKEYS key` | O(N) where N is the size of the hash | `R · 1` | `ArrayList<String>` | 2.0.0 |
| `HLEN` | `hlen` | `HLEN key` | O(1) | `R · 1` | `Int64` | 2.0.0 |
| `HMGET` | `hmget` | `HMGET key field ...` | O(N) where N is the number of fields being r… | `R · 1` | `T`（待核定） | 2.0.0 |
| `HMSET` | `hmset` | `HMSET key field value ...` | O(N) where N is the number of fields being set | `W · 1` | `T`（待核定） | 2.0.0 |
| `HPERSIST` | `hpersist` | `HPERSIST key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | `T`（待核定） | 7.4.0 |
| `HPEXPIRE` | `hpexpire` | `HPEXPIRE key milliseconds [NX \| XX \| GT \| LT] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | `T`（待核定） | 7.4.0 |
| `HPEXPIREAT` | `hpexpireat` | `HPEXPIREAT key unix-time-milliseconds [NX \| XX \| GT \| LT] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | `T`（待核定） | 7.4.0 |
| `HPEXPIRETIME` | `hpexpiretime` | `HPEXPIRETIME key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `R · 1` | `T`（待核定） | 7.4.0 |
| `HPTTL` | `hpttl` | `HPTTL key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `R · 1` | `T`（待核定） | 7.4.0 |
| `HRANDFIELD` | `hrandfield` | `HRANDFIELD key [count WITHVALUES]` | O(N) where N is the number of fields returned | `R · 1` | `T`（待核定） | 6.2.0 |
| `HSCAN` | `hscan` | `HSCAN key cursor [MATCH pattern] [COUNT count] NOVALUES` | O(1) for every call | `R · 1` | `T`（待核定） | 2.8.0 |
| `HSET` | `hset` | `HSET key field value ...` | O(1) for each field/value pair added, so O(N… | `W · 1` | `T`（待核定） | 2.0.0 |
| `HSETEX` | `hsetex` | `HSETEX key [FNX \| FXX] [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| KEEPTTL] FIELDS numfields field value ...` | O(N) where N is the number of fields being set | `W · 1` | `T`（待核定） | 8.0.0 |
| `HSETNX` | `hsetnx` | `HSETNX key field value` | O(1) | `W · 1` | `Bool` | 2.0.0 |
| `HSTRLEN` | `hstrlen` | `HSTRLEN key field` | O(1) | `R · 1` | `Int64` | 3.2.0 |
| `HTTL` | `httl` | `HTTL key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `R · 1` | `T`（待核定） | 7.4.0 |
| `HVALS` | `hvals` | `HVALS key` | O(N) where N is the size of the hash | `R · 1` | `ArrayList<String>` | 2.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface HashCommand {
    func hdel(args: Array<String>): Int64
    func hexists(args: Array<String>): T  // 返回类型待核定
    func hexpire(args: Array<String>): T  // 返回类型待核定
    func hexpireat(args: Array<String>): T  // 返回类型待核定
    func hexpiretime(args: Array<String>): T  // 返回类型待核定
    func hget(args: Array<String>): ?String
    func hgetall(args: Array<String>): HashMap<String, String>
    func hgetdel(args: Array<String>): T  // 返回类型待核定
    func hgetex(args: Array<String>): T  // 返回类型待核定
    func himport(args: Array<String>): T  // 返回类型待核定
    func himportDiscard(args: Array<String>): T  // 返回类型待核定
    func himportDiscardall(args: Array<String>): T  // 返回类型待核定
    func himportPrepare(args: Array<String>): T  // 返回类型待核定
    func himportSet(args: Array<String>): T  // 返回类型待核定
    func hincrby(args: Array<String>): Int64
    func hincrbyfloat(args: Array<String>): T  // 返回类型待核定
    func hkeys(args: Array<String>): ArrayList<String>
    func hlen(args: Array<String>): Int64
    func hmget(args: Array<String>): T  // 返回类型待核定
    func hmset(args: Array<String>): T  // 返回类型待核定
    func hpersist(args: Array<String>): T  // 返回类型待核定
    func hpexpire(args: Array<String>): T  // 返回类型待核定
    func hpexpireat(args: Array<String>): T  // 返回类型待核定
    func hpexpiretime(args: Array<String>): T  // 返回类型待核定
    func hpttl(args: Array<String>): T  // 返回类型待核定
    func hrandfield(args: Array<String>): T  // 返回类型待核定
    func hscan(args: Array<String>): T  // 返回类型待核定
    func hset(args: Array<String>): T  // 返回类型待核定
    func hsetex(args: Array<String>): T  // 返回类型待核定
    func hsetnx(args: Array<String>): Bool
    func hstrlen(args: Array<String>): Int64
    func httl(args: Array<String>): T  // 返回类型待核定
    func hvals(args: Array<String>): ArrayList<String>
}
```

> 骨架统一用 `args: Array<String>` 形态保证 555 条覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
