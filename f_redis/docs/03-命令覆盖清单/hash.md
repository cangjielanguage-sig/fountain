# 哈希（Hash） · `HashCommand`

哈希表命令，含 8.0 起的字段级 TTL（`HEXPIRE`/`HPEXPIRE`/`HPERSIST`）与 `HGETEX`/`HGETDEL`，以及 8.12 的 `HIMPORT` 家族（跨实例导入）。

- Redis 命令组：`hash`
- 命令数：**33**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `HDEL` | `hdel` | `HDEL key field ...` | O(N) where N is the number of fields to be r… | `W · 1` | 2.0.0 |
| `HEXISTS` | `hexists` | `HEXISTS key field` | O(1) | `R · 1` | 2.0.0 |
| `HEXPIRE` | `hexpire` | `HEXPIRE key seconds [NX \| XX \| GT \| LT] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | 7.4.0 |
| `HEXPIREAT` | `hexpireat` | `HEXPIREAT key unix-time-seconds [NX \| XX \| GT \| LT] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | 7.4.0 |
| `HEXPIRETIME` | `hexpiretime` | `HEXPIRETIME key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `R · 1` | 7.4.0 |
| `HGET` | `hget` | `HGET key field` | O(1) | `R · 1` | 2.0.0 |
| `HGETALL` | `hgetall` | `HGETALL key` | O(N) where N is the size of the hash | `R · 1` | 2.0.0 |
| `HGETDEL` | `hgetdel` | `HGETDEL key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | 8.0.0 |
| `HGETEX` | `hgetex` | `HGETEX key [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| PERSIST] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | 8.0.0 |
| `HIMPORT` | `himport` | `HIMPORT <见官方文档>` | Depends on subcommand. | `— · —` | 8.10.0 |
| `HIMPORT DISCARD` | `himportDiscard` | `HIMPORT DISCARD fieldset-name` | O(N) where N is the number of session-local… | `— · —` | 8.10.0 |
| `HIMPORT DISCARDALL` | `himportDiscardall` | `HIMPORT DISCARDALL <见官方文档>` | O(N) where N is the number of session-local… | `— · —` | 8.10.0 |
| `HIMPORT PREPARE` | `himportPrepare` | `HIMPORT PREPARE fieldset-name field ...` | O(N*log(N) ) where N is the number of fields | `— · —` | 8.10.0 |
| `HIMPORT SET` | `himportSet` | `HIMPORT SET key fieldset-name value ...` | O(N) where N is the number of fields in the… | `W · 2` | 8.10.0 |
| `HINCRBY` | `hincrby` | `HINCRBY key field increment` | O(1) | `W · 1` | 2.0.0 |
| `HINCRBYFLOAT` | `hincrbyfloat` | `HINCRBYFLOAT key field increment` | O(1) | `W · 1` | 2.6.0 |
| `HKEYS` | `hkeys` | `HKEYS key` | O(N) where N is the size of the hash | `R · 1` | 2.0.0 |
| `HLEN` | `hlen` | `HLEN key` | O(1) | `R · 1` | 2.0.0 |
| `HMGET` | `hmget` | `HMGET key field ...` | O(N) where N is the number of fields being r… | `R · 1` | 2.0.0 |
| `HMSET` | `hmset` | `HMSET key field value ...` | O(N) where N is the number of fields being set | `W · 1` | 2.0.0 |
| `HPERSIST` | `hpersist` | `HPERSIST key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | 7.4.0 |
| `HPEXPIRE` | `hpexpire` | `HPEXPIRE key milliseconds [NX \| XX \| GT \| LT] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | 7.4.0 |
| `HPEXPIREAT` | `hpexpireat` | `HPEXPIREAT key unix-time-milliseconds [NX \| XX \| GT \| LT] FIELDS numfields field ...` | O(N) where N is the number of specified fields | `W · 1` | 7.4.0 |
| `HPEXPIRETIME` | `hpexpiretime` | `HPEXPIRETIME key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `R · 1` | 7.4.0 |
| `HPTTL` | `hpttl` | `HPTTL key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `R · 1` | 7.4.0 |
| `HRANDFIELD` | `hrandfield` | `HRANDFIELD key [count WITHVALUES]` | O(N) where N is the number of fields returned | `R · 1` | 6.2.0 |
| `HSCAN` | `hscan` | `HSCAN key cursor [MATCH pattern] [COUNT count] NOVALUES` | O(1) for every call | `R · 1` | 2.8.0 |
| `HSET` | `hset` | `HSET key field value ...` | O(1) for each field/value pair added, so O(N… | `W · 1` | 2.0.0 |
| `HSETEX` | `hsetex` | `HSETEX key [FNX \| FXX] [EX seconds \| PX milliseconds \| EXAT unix-time-seconds \| PXAT unix-time-milliseconds \| KEEPTTL] FIELDS numfields field value ...` | O(N) where N is the number of fields being set | `W · 1` | 8.0.0 |
| `HSETNX` | `hsetnx` | `HSETNX key field value` | O(1) | `W · 1` | 2.0.0 |
| `HSTRLEN` | `hstrlen` | `HSTRLEN key field` | O(1) | `R · 1` | 3.2.0 |
| `HTTL` | `httl` | `HTTL key FIELDS numfields field ...` | O(N) where N is the number of specified fields | `R · 1` | 7.4.0 |
| `HVALS` | `hvals` | `HVALS key` | O(N) where N is the size of the hash | `R · 1` | 2.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface HashCommand {
    func hdel(args: Array<String>): RedisValue
    func hexists(args: Array<String>): RedisValue
    func hexpire(args: Array<String>): RedisValue
    func hexpireat(args: Array<String>): RedisValue
    func hexpiretime(args: Array<String>): RedisValue
    func hget(args: Array<String>): RedisValue
    func hgetall(args: Array<String>): RedisValue
    func hgetdel(args: Array<String>): RedisValue
    func hgetex(args: Array<String>): RedisValue
    func himport(args: Array<String>): RedisValue
    func himportDiscard(args: Array<String>): RedisValue
    func himportDiscardall(args: Array<String>): RedisValue
    func himportPrepare(args: Array<String>): RedisValue
    func himportSet(args: Array<String>): RedisValue
    func hincrby(args: Array<String>): RedisValue
    func hincrbyfloat(args: Array<String>): RedisValue
    func hkeys(args: Array<String>): RedisValue
    func hlen(args: Array<String>): RedisValue
    func hmget(args: Array<String>): RedisValue
    func hmset(args: Array<String>): RedisValue
    func hpersist(args: Array<String>): RedisValue
    func hpexpire(args: Array<String>): RedisValue
    func hpexpireat(args: Array<String>): RedisValue
    func hpexpiretime(args: Array<String>): RedisValue
    func hpttl(args: Array<String>): RedisValue
    func hrandfield(args: Array<String>): RedisValue
    func hscan(args: Array<String>): RedisValue
    func hset(args: Array<String>): RedisValue
    func hsetex(args: Array<String>): RedisValue
    func hsetnx(args: Array<String>): RedisValue
    func hstrlen(args: Array<String>): RedisValue
    func httl(args: Array<String>): RedisValue
    func hvals(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
