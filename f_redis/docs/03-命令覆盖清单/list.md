# 列表（List） · `ListCommand`

列表命令，含阻塞版 `BLPOP`/`BRPOP`/`BLMOVE`/`BLMPOP`/`BLMOVEM`。阻塞命令依赖连接级超时，连接池借还语义见 04 文档。

- Redis 命令组：`list`
- 返回类型：已定 **23** 条 / 待核定 **1** 条（`T`）
- 命令数：**24**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `BLMOVE` | `blmove` | `BLMOVE source destination LEFT \| RIGHT LEFT \| RIGHT timeout` | O(1) | `WB · 1,2` | `?String` | 6.2.0 |
| `BLMOVEM` | `blmovem` | `BLMOVEM source destination LEFT \| RIGHT LEFT \| RIGHT timeout [COUNT count \| EXACTLY exactly OBO \| BULK]` | O(N) where N is the number of elements moved | `WB · 1,2` | `ArrayList<?String>` | 8.10.0 |
| `BLMPOP` | `blmpop` | `BLMPOP timeout numkeys key ... LEFT \| RIGHT [COUNT count]` | O(N+M) where N is the number of provided key… | `WB · num@2,key@3,+1` | `?(String, ArrayList<String>)` | 7.0.0 |
| `BLPOP` | `blpop` | `BLPOP key ... timeout` | O(N) where N is the number of provided keys | `WB · ` | `?(String, String)` | 2.0.0 |
| `BRPOP` | `brpop` | `BRPOP key ... timeout` | O(N) where N is the number of provided keys | `WB · ` | `?(String, String)` | 2.0.0 |
| `BRPOPLPUSH` | `brpoplpush` | `BRPOPLPUSH source destination timeout` | O(1) | `WB · 1,2` | `?String` | 2.2.0 |
| `LINDEX` | `lindex` | `LINDEX key index` | O(N) where N is the number of elements to tr… | `R · 1` | `?String` | 1.0.0 |
| `LINSERT` | `linsert` | `LINSERT key BEFORE \| AFTER pivot element` | O(N) where N is the number of elements to tr… | `W · 1` | `Int64` | 2.2.0 |
| `LLEN` | `llen` | `LLEN key` | O(1) | `R · 1` | `Int64` | 1.0.0 |
| `LMOVE` | `lmove` | `LMOVE source destination LEFT \| RIGHT LEFT \| RIGHT` | O(1) | `W · 1,2` | `?String` | 6.2.0 |
| `LMOVEM` | `lmovem` | `LMOVEM source destination LEFT \| RIGHT LEFT \| RIGHT [COUNT count \| EXACTLY exactly OBO \| BULK]` | O(N) where N is the number of elements moved | `W · 1,2` | `ArrayList<?String>` | 8.10.0 |
| `LMPOP` | `lmpop` | `LMPOP numkeys key ... LEFT \| RIGHT [COUNT count]` | O(N+M) where N is the number of provided key… | `W · num@1,key@2,+1` | `?(String, ArrayList<String>)` | 7.0.0 |
| `LPOP` | `lpop` | `LPOP key [count]` | O(N) where N is the number of elements retur… | `W · 1` | `?String` | 1.0.0 |
| `LPOS` | `lpos` | `LPOS key element [RANK rank] [COUNT num-matches] [MAXLEN len]` | O(N) where N is the number of elements in th… | `R · 1` | `?Int64`（待核定） | 6.0.6 |
| `LPUSH` | `lpush` | `LPUSH key element ...` | O(1) for each element added, so O(N) to add… | `W · 1` | `Int64` | 1.0.0 |
| `LPUSHX` | `lpushx` | `LPUSHX key element ...` | O(1) for each element added, so O(N) to add… | `W · 1` | `Int64` | 2.2.0 |
| `LRANGE` | `lrange` | `LRANGE key start stop` | O(S+N) where S is the distance of start offs… | `R · 1` | `ArrayList<String>` | 1.0.0 |
| `LREM` | `lrem` | `LREM key count element` | O(N+M) where N is the length of the list and… | `W · 1` | `Int64` | 1.0.0 |
| `LSET` | `lset` | `LSET key index element` | O(N) where N is the length of the list | `W · 1` | `Bool` | 1.0.0 |
| `LTRIM` | `ltrim` | `LTRIM key start stop` | O(N) where N is the number of elements to be… | `W · 1` | `Bool` | 1.0.0 |
| `RPOP` | `rpop` | `RPOP key [count]` | O(N) where N is the number of elements retur… | `W · 1` | `?String` | 1.0.0 |
| `RPOPLPUSH` | `rpoplpush` | `RPOPLPUSH source destination` | O(1) | `W · 1,2` | `?String` | 1.2.0 |
| `RPUSH` | `rpush` | `RPUSH key element ...` | O(1) for each element added, so O(N) to add… | `W · 1` | `Int64` | 1.0.0 |
| `RPUSHX` | `rpushx` | `RPUSHX key element ...` | O(1) for each element added, so O(N) to add… | `W · 1` | `Int64` | 2.2.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ListCommand {
    func blmove(
        source: String,
        destination: String,
        left!: Bool = false,
        right!: Bool = false,
        left2!: Bool = false,
        right2!: Bool = false,
        timeout: Duration
    ): ?String
    func blmovem(
        source: String,
        destination: String,
        left!: Bool = false,
        right!: Bool = false,
        left2!: Bool = false,
        right2!: Bool = false,
        timeout: Duration,
        count!: ?Int64 = None,
        exactly!: ?Int64 = None,
        obo!: Bool = false,
        bulk!: Bool = false
    ): ArrayList<?String>
    func blmpop(
        timeout: Duration,
        keys: Array<String>,
        left!: Bool = false,
        right!: Bool = false,
        count!: ?Int64 = None
    ): ?(String, ArrayList<String>)
    func blpop(keys: Array<String>, timeout: Duration): ?(String, String)
    func brpop(keys: Array<String>, timeout: Duration): ?(String, String)
    func brpoplpush(source: String, destination: String, timeout: Duration): ?String
    func lindex(key: String, index: Int64): ?String
    func linsert(
        key: String,
        before!: Bool = false,
        after!: Bool = false,
        pivot: String,
        element: String
    ): Int64
    func llen(key: String): Int64
    func lmove(
        source: String,
        destination: String,
        left!: Bool = false,
        right!: Bool = false,
        left2!: Bool = false,
        right2!: Bool = false
    ): ?String
    func lmovem(
        source: String,
        destination: String,
        left!: Bool = false,
        right!: Bool = false,
        left2!: Bool = false,
        right2!: Bool = false,
        count!: ?Int64 = None,
        exactly!: ?Int64 = None,
        obo!: Bool = false,
        bulk!: Bool = false
    ): ArrayList<?String>
    func lmpop(
        keys: Array<String>,
        left!: Bool = false,
        right!: Bool = false,
        count!: ?Int64 = None
    ): ?(String, ArrayList<String>)
    func lpop(key: String, count!: ?Int64 = None): ?String
    func lpos(
        key: String,
        element: String,
        rank!: ?Int64 = None,
        countNumMatches!: ?Int64 = None,
        maxlenLen!: ?Int64 = None
    ): ?Int64  // 返回类型待核定
    func lpush(key: String, elements: Array<String>): Int64
    func lpushx(key: String, elements: Array<String>): Int64
    func lrange(key: String, start: Int64, stop: Int64): ArrayList<String>
    func lrem(key: String, count: Int64, element: String): Int64
    func lset(key: String, index: Int64, element: String): Bool
    func ltrim(key: String, start: Int64, stop: Int64): Bool
    func rpop(key: String, count!: ?Int64 = None): ?String
    func rpoplpush(source: String, destination: String): ?String
    func rpush(key: String, elements: Array<String>): Int64
    func rpushx(key: String, elements: Array<String>): Int64
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
