# 哈希（Hash） · `HashCommand`

哈希表命令，含 8.0 起的字段级 TTL（`HEXPIRE`/`HPEXPIRE`/`HPERSIST`）与 `HGETEX`/`HGETDEL`，以及 8.12 的 `HIMPORT` 家族（跨实例导入）。

- Redis 命令组：`hash`
- 返回类型：已定 **27** 条 / 待核定 **6** 条（`T`）
- 命令数：**33**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `HDEL` | `hdel` | `HDEL key field ...` | O(N) where N is the number of fields to be r… | `W · 1` | `Int64` | 2.0.0 |
| `HEXISTS` | `hexists` | `HEXISTS key field` | O(1) | `R · 1` | `Bool` | 2.0.0 |
| `HEXPIRE` | `hexpire` | `HEXPIRE key seconds [NX \| XX \| GT \| LT] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | `ArrayList<Int64>` | 7.4.0 |
| `HEXPIREAT` | `hexpireat` | `HEXPIREAT key unix-time-seconds [NX \| XX \| GT \| LT] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | `ArrayList<Int64>` | 7.4.0 |
| `HEXPIRETIME` | `hexpiretime` | `HEXPIRETIME key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `R · 1` | `ArrayList<Int64>` | 7.4.0 |
| `HGET` | `hget` | `HGET key field` | O(1) | `R · 1` | `?String` | 2.0.0 |
| `HGETALL` | `hgetall` | `HGETALL key` | O(N) where N is the size of the hash | `R · 1` | `HashMap<String, String>` | 2.0.0 |
| `HGETDEL` | `hgetdel` | `HGETDEL key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | `ArrayList<?String>` | 8.0.0 |
| `HGETEX` | `hgetex` | `HGETEX key [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| PERSIST] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | `ArrayList<?String>` | 8.0.0 |
| `HIMPORT` | `himport` | `HIMPORT <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 8.10.0 |
| `HIMPORT DISCARD` | `himportDiscard` | `HIMPORT DISCARD fieldset-name` | O(N) where N is the number of session-local… | `— · —` | `T`（待核定） | 8.10.0 |
| `HIMPORT DISCARDALL` | `himportDiscardall` | `HIMPORT DISCARDALL <见官方文档>` | O(N) where N is the number of session-local… | `— · —` | `T`（待核定） | 8.10.0 |
| `HIMPORT PREPARE` | `himportPrepare` | `HIMPORT PREPARE fieldset-name field ...` | O(N*log(N) ) where N is the number of fields | `— · —` | `T`（待核定） | 8.10.0 |
| `HIMPORT SET` | `himportSet` | `HIMPORT SET key fieldset-name value ...` | O(N) where N is the number of fields in the… | `W · 2` | `T`（待核定） | 8.10.0 |
| `HINCRBY` | `hincrby` | `HINCRBY key field increment` | O(1) | `W · 1` | `Int64` | 2.0.0 |
| `HINCRBYFLOAT` | `hincrbyfloat` | `HINCRBYFLOAT key field increment` | O(1) | `W · 1` | `Float64` | 2.6.0 |
| `HKEYS` | `hkeys` | `HKEYS key` | O(N) where N is the size of the hash | `R · 1` | `ArrayList<String>` | 2.0.0 |
| `HLEN` | `hlen` | `HLEN key` | O(1) | `R · 1` | `Int64` | 2.0.0 |
| `HMGET` | `hmget` | `HMGET key field ...` | O(N) where N is the number of fields being r… | `R · 1` | `ArrayList<?String>` | 2.0.0 |
| `HMSET` | `hmset` | `HMSET key field value ...` | O(N) where N is the number of fields being set | `W · 1` | `Bool` | 2.0.0 |
| `HPERSIST` | `hpersist` | `HPERSIST key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | `ArrayList<Int64>` | 7.4.0 |
| `HPEXPIRE` | `hpexpire` | `HPEXPIRE key milliseconds [NX \| XX \| GT \| LT] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | `ArrayList<Int64>` | 7.4.0 |
| `HPEXPIREAT` | `hpexpireat` | `HPEXPIREAT key unix-time-milliseconds [NX \| XX \| GT \| LT] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | `ArrayList<Int64>` | 7.4.0 |
| `HPEXPIRETIME` | `hpexpiretime` | `HPEXPIRETIME key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `R · 1` | `ArrayList<Int64>` | 7.4.0 |
| `HPTTL` | `hpttl` | `HPTTL key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `R · 1` | `ArrayList<Int64>` | 7.4.0 |
| `HRANDFIELD` | `hrandfield` | `HRANDFIELD key [count WITHVALUES]` | O(N) where N is the number of fields returned | `R · 1` | `?String`（待核定） | 6.2.0 |
| `HSCAN` | `hscan` | `HSCAN key cursor [MATCH pattern] [COUNT count] NOVALUES` | O(1) for every call | `R · 1` | `(Int64, ArrayList<(String, String)>)` | 2.8.0 |
| `HSET` | `hset` | `HSET key field value ...` | O(1) for each field/value pair added, so O(N… | `W · 1` | `Int64` | 2.0.0 |
| `HSETEX` | `hsetex` | `HSETEX key [FNX \| FXX] [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| KEEPTTL] FIELDS numfields field value ...` | O(N) where N is the number of fields being set | `W · 1` | `Int64` | 8.0.0 |
| `HSETNX` | `hsetnx` | `HSETNX key field value` | O(1) | `W · 1` | `Bool` | 2.0.0 |
| `HSTRLEN` | `hstrlen` | `HSTRLEN key field` | O(1) | `R · 1` | `Int64` | 3.2.0 |
| `HTTL` | `httl` | `HTTL key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `R · 1` | `ArrayList<Int64>` | 7.4.0 |
| `HVALS` | `hvals` | `HVALS key` | O(N) where N is the size of the hash | `R · 1` | `ArrayList<String>` | 2.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface HashCommand {
    func hdel(key: String, fields: Array<String>): Int64
    func hexists(key: String, field: String): Bool
    func hexpire(
        key: String,
        seconds: Int64,
        nx!: Bool = false,
        xx!: Bool = false,
        gt!: Bool = false,
        lt!: Bool = false,
        fieldsFields: Array<String>
    ): ArrayList<Int64>
    func hexpireat(
        key: String,
        unixTimeSeconds: Int64,
        nx!: Bool = false,
        xx!: Bool = false,
        gt!: Bool = false,
        lt!: Bool = false,
        fieldsFields: Array<String>
    ): ArrayList<Int64>
    func hexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64>
    func hget(key: String, field: String): ?String
    func hgetall(key: String): HashMap<String, String>
    func hgetdel(key: String, fieldsFields: Array<String>): ArrayList<?String>
    func hgetex(
        key: String,
        exSeconds!: ?Int64 = None,
        pxMilliseconds!: ?Int64 = None,
        exatUnixTimeSeconds!: ?Int64 = None,
        pxatUnixTimeMilliseconds!: ?Int64 = None,
        persist!: Bool = false,
        fieldsFields: Array<String>
    ): ArrayList<?String>
    // 容器命令兜底：子命令均已具名方法
    func himport(args: Array<String>): T  // 返回类型待核定
    func himportDiscard(fieldsetName: String): T  // 返回类型待核定
    func himportDiscardall(): T  // 返回类型待核定
    func himportPrepare(fieldsetName: String, fields: Array<String>): T  // 返回类型待核定
    func himportSet(key: String, fieldsetName: String, values: Array<String>): T  // 返回类型待核定
    func hincrby(key: String, field: String, increment: Int64): Int64
    func hincrbyfloat(key: String, field: String, increment: Float64): Float64
    func hkeys(key: String): ArrayList<String>
    func hlen(key: String): Int64
    func hmget(key: String, fields: Array<String>): ArrayList<?String>
    func hmset(key: String, fields: Array<(String, String)>): Bool
    func hpersist(key: String, fieldsFields: Array<String>): ArrayList<Int64>
    func hpexpire(
        key: String,
        milliseconds: Int64,
        nx!: Bool = false,
        xx!: Bool = false,
        gt!: Bool = false,
        lt!: Bool = false,
        fieldsFields: Array<String>
    ): ArrayList<Int64>
    func hpexpireat(
        key: String,
        unixTimeMilliseconds: Int64,
        nx!: Bool = false,
        xx!: Bool = false,
        gt!: Bool = false,
        lt!: Bool = false,
        fieldsFields: Array<String>
    ): ArrayList<Int64>
    func hpexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64>
    func hpttl(key: String, fieldsFields: Array<String>): ArrayList<Int64>
    func hrandfield(key: String, count!: ?Int64 = None, withvalues!: Bool = false): ?String  // 返回类型待核定
    func hscan(
        key: String,
        cursor: Int64,
        matchCmdPattern!: ?String = None,
        count!: ?Int64 = None,
        novalues!: Bool = false
    ): (Int64, ArrayList<(String, String)>)
    func hset(key: String, fields: Array<(String, String)>): Int64
    func hsetex(
        key: String,
        fnx!: Bool = false,
        fxx!: Bool = false,
        exSeconds!: ?Int64 = None,
        pxMilliseconds!: ?Int64 = None,
        exatUnixTimeSeconds!: ?Int64 = None,
        pxatUnixTimeMilliseconds!: ?Int64 = None,
        keepttl!: Bool = false,
        fields: Array<(String, String)>
    ): Int64
    func hsetnx(key: String, field: String, value: String): Bool
    func hstrlen(key: String, field: String): Int64
    func httl(key: String, fieldsFields: Array<String>): ArrayList<Int64>
    func hvals(key: String): ArrayList<String>
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
