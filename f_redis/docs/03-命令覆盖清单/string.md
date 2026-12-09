# 字符串（String） · `StringCommand`

键值均为字符串的命令，含 `SET` 家族的全部条件/过期选项、`GETEX`/`GETDEL`、`LCS`、位无关的原子增减。

- Redis 命令组：`string`
- 命令数：**26**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `APPEND` | `append` | `APPEND key value` | O(1) | `W · 1` | 2.0.0 |
| `DECR` | `decr` | `DECR key` | O(1) | `W · 1` | 1.0.0 |
| `DECRBY` | `decrby` | `DECRBY key decrement` | O(1) | `W · 1` | 1.0.0 |
| `DELEX` | `delex` | `DELEX key [IFEQ ifeq-value \| IFNE ifne-value \| IFDEQ ifdeq-digest \| IFDNE ifdne-digest]` | O(1) for IFEQ/IFNE, O(N) for IFDEQ/IFDNE whe… | `W · 1` | 8.4.0 |
| `DIGEST` | `digest` | `DIGEST key` | O(N) where N is the length of the string value | `R · 1` | 8.4.0 |
| `GET` | `get` | `GET key` | O(1) | `R · 1` | 1.0.0 |
| `GETDEL` | `getdel` | `GETDEL key` | O(1) | `W · 1` | 6.2.0 |
| `GETEX` | `getex` | `GETEX key [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| PERSIST]` | O(1) | `W · 1` | 6.2.0 |
| `GETRANGE` | `getrange` | `GETRANGE key start end` | O(N) where N is the length of the returned s… | `R · 1` | 2.4.0 |
| `GETSET` | `getset` | `GETSET key value` | O(1) | `W · 1` | 1.0.0 |
| `INCR` | `incr` | `INCR key` | O(1) | `W · 1` | 1.0.0 |
| `INCRBY` | `incrby` | `INCRBY key increment` | O(1) | `W · 1` | 1.0.0 |
| `INCRBYFLOAT` | `incrbyfloat` | `INCRBYFLOAT key increment` | O(1) | `W · 1` | 2.6.0 |
| `INCREX` | `increx` | `INCREX key [BYFLOAT float \| BYINT integer] SATURATE [LBOUND lowerbound] [UBOUND upperbound] [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| PERSIST] ENX` | O(1) | `W · 1` | 8.8.0 |
| `LCS` | `lcs` | `LCS key1 key2 LEN IDX [MINMATCHLEN min-match-len] WITHMATCHLEN` | O(N*M) where N and M are the lengths of s1 a… | `R · 1,2` | 7.0.0 |
| `MGET` | `mget` | `MGET key ...` | O(N) where N is the number of keys to retrieve | `R · 1..N` | 1.0.0 |
| `MSET` | `mset` | `MSET key value ...` | O(N) where N is the number of keys to set | `W · 1,3,…` | 1.0.1 |
| `MSETEX` | `msetex` | `MSETEX numkeys key value ... [NX \| XX] [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| KEEPTTL]` | O(N) where N is the number of keys to set | `W · num@1,key@2,+2` | 8.4.0 |
| `MSETNX` | `msetnx` | `MSETNX key value ...` | O(N) where N is the number of keys to set | `W · 1,3,…` | 1.0.1 |
| `PSETEX` | `psetex` | `PSETEX key milliseconds value` | O(1) | `W · 1` | 2.6.0 |
| `SET` | `set` | `SET key value [NX \| XX \| IFEQ ifeq-value \| IFNE ifne-value \| IFDEQ ifdeq-digest \| IFDNE ifdne-digest] GET [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| KEEPTTL]` | O(1) | `W · 1` | 1.0.0 |
| `SETEX` | `setex` | `SETEX key seconds value` | O(1) | `W · 1` | 2.0.0 |
| `SETNX` | `setnx` | `SETNX key value` | O(1) | `W · 1` | 1.0.0 |
| `SETRANGE` | `setrange` | `SETRANGE key offset value` | O(1) , not counting the time taken to copy t… | `W · 1` | 2.2.0 |
| `STRLEN` | `strlen` | `STRLEN key` | O(1) | `R · 1` | 2.2.0 |
| `SUBSTR` | `substr` | `SUBSTR key start end` | O(N) where N is the length of the returned s… | `R · 1` | 1.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface StringCommand {
    func append(args: Array<String>): RedisValue
    func decr(args: Array<String>): RedisValue
    func decrby(args: Array<String>): RedisValue
    func delex(args: Array<String>): RedisValue
    func digest(args: Array<String>): RedisValue
    func get(args: Array<String>): RedisValue
    func getdel(args: Array<String>): RedisValue
    func getex(args: Array<String>): RedisValue
    func getrange(args: Array<String>): RedisValue
    func getset(args: Array<String>): RedisValue
    func incr(args: Array<String>): RedisValue
    func incrby(args: Array<String>): RedisValue
    func incrbyfloat(args: Array<String>): RedisValue
    func increx(args: Array<String>): RedisValue
    func lcs(args: Array<String>): RedisValue
    func mget(args: Array<String>): RedisValue
    func mset(args: Array<String>): RedisValue
    func msetex(args: Array<String>): RedisValue
    func msetnx(args: Array<String>): RedisValue
    func psetex(args: Array<String>): RedisValue
    func set(args: Array<String>): RedisValue
    func setex(args: Array<String>): RedisValue
    func setnx(args: Array<String>): RedisValue
    func setrange(args: Array<String>): RedisValue
    func strlen(args: Array<String>): RedisValue
    func substr(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
