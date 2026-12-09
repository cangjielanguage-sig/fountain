# 列表（List） · `ListCommand`

列表命令，含阻塞版 `BLPOP`/`BRPOP`/`BLMOVE`/`BLMPOP`/`BLMOVEM`。阻塞命令依赖连接级超时，连接池借还语义见 04 文档。

- Redis 命令组：`list`
- 返回类型：已定 **13** 条 / 待核定 **11** 条（`T`）
- 命令数：**24**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `BLMOVE` | `blmove` | `BLMOVE source destination LEFT \| RIGHT LEFT \| RIGHT timeout` | O(1) | `WB · 1,2` | `T`（待核定） | 6.2.0 |
| `BLMOVEM` | `blmovem` | `BLMOVEM source destination LEFT \| RIGHT LEFT \| RIGHT timeout [COUNT count \| EXACTLY exactly OBO \| BULK]` | O(N) where N is the number of elements moved | `WB · 1,2` | `T`（待核定） | 8.10.0 |
| `BLMPOP` | `blmpop` | `BLMPOP timeout numkeys key ... LEFT \| RIGHT [COUNT count]` | O(N+M) where N is the number of provided key… | `WB · num@2,key@3,+1` | `T`（待核定） | 7.0.0 |
| `BLPOP` | `blpop` | `BLPOP key ... timeout` | O(N) where N is the number of provided keys | `WB · ` | `T`（待核定） | 2.0.0 |
| `BRPOP` | `brpop` | `BRPOP key ... timeout` | O(N) where N is the number of provided keys | `WB · ` | `T`（待核定） | 2.0.0 |
| `BRPOPLPUSH` | `brpoplpush` | `BRPOPLPUSH source destination timeout` | O(1) | `WB · 1,2` | `T`（待核定） | 2.2.0 |
| `LINDEX` | `lindex` | `LINDEX key index` | O(N) where N is the number of elements to tr… | `R · 1` | `?String` | 1.0.0 |
| `LINSERT` | `linsert` | `LINSERT key BEFORE \| AFTER pivot element` | O(N) where N is the number of elements to tr… | `W · 1` | `Int64` | 2.2.0 |
| `LLEN` | `llen` | `LLEN key` | O(1) | `R · 1` | `Int64` | 1.0.0 |
| `LMOVE` | `lmove` | `LMOVE source destination LEFT \| RIGHT LEFT \| RIGHT` | O(1) | `W · 1,2` | `T`（待核定） | 6.2.0 |
| `LMOVEM` | `lmovem` | `LMOVEM source destination LEFT \| RIGHT LEFT \| RIGHT [COUNT count \| EXACTLY exactly OBO \| BULK]` | O(N) where N is the number of elements moved | `W · 1,2` | `T`（待核定） | 8.10.0 |
| `LMPOP` | `lmpop` | `LMPOP numkeys key ... LEFT \| RIGHT [COUNT count]` | O(N+M) where N is the number of provided key… | `W · num@1,key@2,+1` | `T`（待核定） | 7.0.0 |
| `LPOP` | `lpop` | `LPOP key [count]` | O(N) where N is the number of elements retur… | `W · 1` | `?String` | 1.0.0 |
| `LPOS` | `lpos` | `LPOS key element [RANK rank] [COUNT num-matches] [MAXLEN len]` | O(N) where N is the number of elements in th… | `R · 1` | `T`（待核定） | 6.0.6 |
| `LPUSH` | `lpush` | `LPUSH key element ...` | O(1) for each element added, so O(N) to add… | `W · 1` | `Int64` | 1.0.0 |
| `LPUSHX` | `lpushx` | `LPUSHX key element ...` | O(1) for each element added, so O(N) to add… | `W · 1` | `Int64` | 2.2.0 |
| `LRANGE` | `lrange` | `LRANGE key start stop` | O(S+N) where S is the distance of start offs… | `R · 1` | `ArrayList<String>` | 1.0.0 |
| `LREM` | `lrem` | `LREM key count element` | O(N+M) where N is the length of the list and… | `W · 1` | `Int64` | 1.0.0 |
| `LSET` | `lset` | `LSET key index element` | O(N) where N is the length of the list | `W · 1` | `Bool` | 1.0.0 |
| `LTRIM` | `ltrim` | `LTRIM key start stop` | O(N) where N is the number of elements to be… | `W · 1` | `Bool` | 1.0.0 |
| `RPOP` | `rpop` | `RPOP key [count]` | O(N) where N is the number of elements retur… | `W · 1` | `?String` | 1.0.0 |
| `RPOPLPUSH` | `rpoplpush` | `RPOPLPUSH source destination` | O(1) | `W · 1,2` | `T`（待核定） | 1.2.0 |
| `RPUSH` | `rpush` | `RPUSH key element ...` | O(1) for each element added, so O(N) to add… | `W · 1` | `Int64` | 1.0.0 |
| `RPUSHX` | `rpushx` | `RPUSHX key element ...` | O(1) for each element added, so O(N) to add… | `W · 1` | `Int64` | 2.2.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ListCommand {
    func blmove(args: Array<String>): T  // 返回类型待核定
    func blmovem(args: Array<String>): T  // 返回类型待核定
    func blmpop(args: Array<String>): T  // 返回类型待核定
    func blpop(args: Array<String>): T  // 返回类型待核定
    func brpop(args: Array<String>): T  // 返回类型待核定
    func brpoplpush(args: Array<String>): T  // 返回类型待核定
    func lindex(args: Array<String>): ?String
    func linsert(args: Array<String>): Int64
    func llen(args: Array<String>): Int64
    func lmove(args: Array<String>): T  // 返回类型待核定
    func lmovem(args: Array<String>): T  // 返回类型待核定
    func lmpop(args: Array<String>): T  // 返回类型待核定
    func lpop(args: Array<String>): ?String
    func lpos(args: Array<String>): T  // 返回类型待核定
    func lpush(args: Array<String>): Int64
    func lpushx(args: Array<String>): Int64
    func lrange(args: Array<String>): ArrayList<String>
    func lrem(args: Array<String>): Int64
    func lset(args: Array<String>): Bool
    func ltrim(args: Array<String>): Bool
    func rpop(args: Array<String>): ?String
    func rpoplpush(args: Array<String>): T  // 返回类型待核定
    func rpush(args: Array<String>): Int64
    func rpushx(args: Array<String>): Int64
}
```

> 骨架统一用 `args: Array<String>` 形态保证 555 条覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
