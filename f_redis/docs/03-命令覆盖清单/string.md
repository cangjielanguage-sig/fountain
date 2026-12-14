# 字符串（String） · `StringCommand`

键值均为字符串的命令，含 `SET` 家族的全部条件/过期选项、`GETEX`/`GETDEL`、`LCS`、位无关的原子增减。

- Redis 命令组：`string`
- 返回类型：已定 **20** 条 / 待核定 **6** 条（`T`）
- 命令数：**26**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `APPEND` | `append` | `APPEND key value` | O(1) | `W · 1` | `Int64` | 2.0.0 |
| `DECR` | `decr` | `DECR key` | O(1) | `W · 1` | `Int64` | 1.0.0 |
| `DECRBY` | `decrby` | `DECRBY key decrement` | O(1) | `W · 1` | `Int64` | 1.0.0 |
| `DELEX` | `delex` | `DELEX key [IFEQ ifeq-value \| IFNE ifne-value \| IFDEQ ifdeq-digest \| IFDNE ifdne-digest]` | O(1) for IFEQ/IFNE, O(N) for IFDEQ/IFDNE whe… | `W · 1` | `T`（待核定） | 8.4.0 |
| `DIGEST` | `digest` | `DIGEST key` | O(N) where N is the length of the string value | `R · 1` | `T`（待核定） | 8.4.0 |
| `GET` | `get` | `GET key` | O(1) | `R · 1` | `?String` | 1.0.0 |
| `GETDEL` | `getdel` | `GETDEL key` | O(1) | `W · 1` | `?String` | 6.2.0 |
| `GETEX` | `getex` | `GETEX key [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| PERSIST]` | O(1) | `W · 1` | `T`（待核定） | 6.2.0 |
| `GETRANGE` | `getrange` | `GETRANGE key start end` | O(N) where N is the length of the returned s… | `R · 1` | `?String` | 2.4.0 |
| `GETSET` | `getset` | `GETSET key value` | O(1) | `W · 1` | `?String` | 1.0.0 |
| `INCR` | `incr` | `INCR key` | O(1) | `W · 1` | `Int64` | 1.0.0 |
| `INCRBY` | `incrby` | `INCRBY key increment` | O(1) | `W · 1` | `Int64` | 1.0.0 |
| `INCRBYFLOAT` | `incrbyfloat` | `INCRBYFLOAT key increment` | O(1) | `W · 1` | `Float64` | 2.6.0 |
| `INCREX` | `increx` | `INCREX key [BYFLOAT float \| BYINT integer] SATURATE [LBOUND lowerbound] [UBOUND upperbound] [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| PERSIST] ENX` | O(1) | `W · 1` | `T`（待核定） | 8.8.0 |
| `LCS` | `lcs` | `LCS key1 key2 LEN IDX [MINMATCHLEN min-match-len] WITHMATCHLEN` | O(N*M) where N and M are the lengths of s1 a… | `R · 1,2` | `?String` | 7.0.0 |
| `MGET` | `mget` | `MGET key ...` | O(N) where N is the number of keys to retrieve | `R · 1..N` | `ArrayList<String>` | 1.0.0 |
| `MSET` | `mset` | `MSET key value ...` | O(N) where N is the number of keys to set | `W · 1,3,…` | `Bool` | 1.0.1 |
| `MSETEX` | `msetex` | `MSETEX numkeys key value ... [NX \| XX] [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| KEEPTTL]` | O(N) where N is the number of keys to set | `W · num@1,key@2,+2` | `T`（待核定） | 8.4.0 |
| `MSETNX` | `msetnx` | `MSETNX key value ...` | O(N) where N is the number of keys to set | `W · 1,3,…` | `Bool` | 1.0.1 |
| `PSETEX` | `psetex` | `PSETEX key milliseconds value` | O(1) | `W · 1` | `Bool` | 2.6.0 |
| `SET` | `set` | `SET key value [NX \| XX \| IFEQ ifeq-value \| IFNE ifne-value \| IFDEQ ifdeq-digest \| IFDNE ifdne-digest] GET [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| KEEPTTL]` | O(1) | `W · 1` | `Bool` | 1.0.0 |
| `SETEX` | `setex` | `SETEX key seconds value` | O(1) | `W · 1` | `Bool` | 2.0.0 |
| `SETNX` | `setnx` | `SETNX key value` | O(1) | `W · 1` | `Bool` | 1.0.0 |
| `SETRANGE` | `setrange` | `SETRANGE key offset value` | O(1) , not counting the time taken to copy t… | `W · 1` | `Int64` | 2.2.0 |
| `STRLEN` | `strlen` | `STRLEN key` | O(1) | `R · 1` | `Int64` | 2.2.0 |
| `SUBSTR` | `substr` | `SUBSTR key start end` | O(N) where N is the length of the returned s… | `R · 1` | `T`（待核定） | 1.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface StringCommand {
    func append(key: String, value: String): Int64
    func decr(key: String): Int64
    func decrby(key: String, decrement: Int64): Int64
    func delex(
        key: String,
        ifeqValue!: ?String = None,
        ifneValue!: ?String = None,
        ifdeqDigest!: ?String = None,
        ifdneDigest!: ?String = None
    ): T  // 返回类型待核定
    func digest(key: String): T  // 返回类型待核定
    func get(key: String): ?String
    func getdel(key: String): ?String
    func getex(
        key: String,
        exSeconds!: ?Int64 = None,
        pxMilliseconds!: ?Int64 = None,
        exatUnixTimeSeconds!: ?Int64 = None,
        pxatUnixTimeMilliseconds!: ?Int64 = None,
        persist!: Bool = false
    ): T  // 返回类型待核定
    func getrange(key: String, start: Int64, end: Int64): ?String
    func getset(key: String, value: String): ?String
    func incr(key: String): Int64
    func incrby(key: String, increment: Int64): Int64
    func incrbyfloat(key: String, increment: Float64): Float64
    func increx(
        key: String,
        byfloatFloat!: ?Float64 = None,
        byintInteger!: ?Int64 = None,
        saturate!: Bool = false,
        lboundLowerbound!: ?String = None,
        uboundUpperbound!: ?String = None,
        exSeconds!: ?Int64 = None,
        pxMilliseconds!: ?Int64 = None,
        exatUnixTimeSeconds!: ?Int64 = None,
        pxatUnixTimeMilliseconds!: ?Int64 = None,
        persist!: Bool = false,
        enx!: Bool = false
    ): T  // 返回类型待核定
    func lcs(
        key1: String,
        key2: String,
        len!: Bool = false,
        idx!: Bool = false,
        minMatchLen!: ?Int64 = None,
        withmatchlen!: Bool = false
    ): ?String
    func mget(keys: Array<String>): ArrayList<String>
    func mset(keys: Array<(String, String)>): Bool
    func msetex(
        numkeys: Int64,
        keys: Array<(String, String)>,
        nx!: Bool = false,
        xx!: Bool = false,
        exSeconds!: ?Int64 = None,
        pxMilliseconds!: ?Int64 = None,
        exatUnixTimeSeconds!: ?Int64 = None,
        pxatUnixTimeMilliseconds!: ?Int64 = None,
        keepttl!: Bool = false
    ): T  // 返回类型待核定
    func msetnx(keys: Array<(String, String)>): Bool
    func psetex(key: String, milliseconds: Int64, value: String): Bool
    func set(
        key: String,
        value: String,
        nx!: Bool = false,
        xx!: Bool = false,
        ifeqValue!: ?String = None,
        ifneValue!: ?String = None,
        ifdeqDigest!: ?String = None,
        ifdneDigest!: ?String = None,
        get!: Bool = false,
        exSeconds!: ?Int64 = None,
        pxMilliseconds!: ?Int64 = None,
        exatUnixTimeSeconds!: ?Int64 = None,
        pxatUnixTimeMilliseconds!: ?Int64 = None,
        keepttl!: Bool = false
    ): Bool
    func setex(key: String, seconds: Int64, value: String): Bool
    func setnx(key: String, value: String): Bool
    func setrange(key: String, offset: Int64, value: String): Int64
    func strlen(key: String): Int64
    func substr(key: String, start: Int64, end: Int64): T  // 返回类型待核定
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
