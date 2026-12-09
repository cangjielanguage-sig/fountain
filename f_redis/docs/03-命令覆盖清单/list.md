# 列表（List） · `ListCommand`

列表命令，含阻塞版 `BLPOP`/`BRPOP`/`BLMOVE`/`BLMPOP`/`BLMOVEM`。阻塞命令依赖连接级超时，连接池借还语义见 04 文档。

- Redis 命令组：`list`
- 命令数：**24**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `BLMOVE` | `blmove` | `BLMOVE source destination LEFT \| RIGHT LEFT \| RIGHT timeout` | O(1) | `WB · 1,2` | 6.2.0 |
| `BLMOVEM` | `blmovem` | `BLMOVEM source destination LEFT \| RIGHT LEFT \| RIGHT timeout [COUNT count \| EXACTLY exactly OBO \| BULK]` | O(N) where N is the number of elements moved | `WB · 1,2` | 8.10.0 |
| `BLMPOP` | `blmpop` | `BLMPOP timeout numkeys key ... LEFT \| RIGHT [COUNT count]` | O(N+M) where N is the number of provided key… | `WB · num@2,key@3,+1` | 7.0.0 |
| `BLPOP` | `blpop` | `BLPOP key ... timeout` | O(N) where N is the number of provided keys | `WB · ` | 2.0.0 |
| `BRPOP` | `brpop` | `BRPOP key ... timeout` | O(N) where N is the number of provided keys | `WB · ` | 2.0.0 |
| `BRPOPLPUSH` | `brpoplpush` | `BRPOPLPUSH source destination timeout` | O(1) | `WB · 1,2` | 2.2.0 |
| `LINDEX` | `lindex` | `LINDEX key index` | O(N) where N is the number of elements to tr… | `R · 1` | 1.0.0 |
| `LINSERT` | `linsert` | `LINSERT key BEFORE \| AFTER pivot element` | O(N) where N is the number of elements to tr… | `W · 1` | 2.2.0 |
| `LLEN` | `llen` | `LLEN key` | O(1) | `R · 1` | 1.0.0 |
| `LMOVE` | `lmove` | `LMOVE source destination LEFT \| RIGHT LEFT \| RIGHT` | O(1) | `W · 1,2` | 6.2.0 |
| `LMOVEM` | `lmovem` | `LMOVEM source destination LEFT \| RIGHT LEFT \| RIGHT [COUNT count \| EXACTLY exactly OBO \| BULK]` | O(N) where N is the number of elements moved | `W · 1,2` | 8.10.0 |
| `LMPOP` | `lmpop` | `LMPOP numkeys key ... LEFT \| RIGHT [COUNT count]` | O(N+M) where N is the number of provided key… | `W · num@1,key@2,+1` | 7.0.0 |
| `LPOP` | `lpop` | `LPOP key [count]` | O(N) where N is the number of elements retur… | `W · 1` | 1.0.0 |
| `LPOS` | `lpos` | `LPOS key element [RANK rank] [COUNT num-matches] [MAXLEN len]` | O(N) where N is the number of elements in th… | `R · 1` | 6.0.6 |
| `LPUSH` | `lpush` | `LPUSH key element ...` | O(1) for each element added, so O(N) to add… | `W · 1` | 1.0.0 |
| `LPUSHX` | `lpushx` | `LPUSHX key element ...` | O(1) for each element added, so O(N) to add… | `W · 1` | 2.2.0 |
| `LRANGE` | `lrange` | `LRANGE key start stop` | O(S+N) where S is the distance of start offs… | `R · 1` | 1.0.0 |
| `LREM` | `lrem` | `LREM key count element` | O(N+M) where N is the length of the list and… | `W · 1` | 1.0.0 |
| `LSET` | `lset` | `LSET key index element` | O(N) where N is the length of the list | `W · 1` | 1.0.0 |
| `LTRIM` | `ltrim` | `LTRIM key start stop` | O(N) where N is the number of elements to be… | `W · 1` | 1.0.0 |
| `RPOP` | `rpop` | `RPOP key [count]` | O(N) where N is the number of elements retur… | `W · 1` | 1.0.0 |
| `RPOPLPUSH` | `rpoplpush` | `RPOPLPUSH source destination` | O(1) | `W · 1,2` | 1.2.0 |
| `RPUSH` | `rpush` | `RPUSH key element ...` | O(1) for each element added, so O(N) to add… | `W · 1` | 1.0.0 |
| `RPUSHX` | `rpushx` | `RPUSHX key element ...` | O(1) for each element added, so O(N) to add… | `W · 1` | 2.2.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ListCommand {
    func blmove(args: Array<String>): RedisValue
    func blmovem(args: Array<String>): RedisValue
    func blmpop(args: Array<String>): RedisValue
    func blpop(args: Array<String>): RedisValue
    func brpop(args: Array<String>): RedisValue
    func brpoplpush(args: Array<String>): RedisValue
    func lindex(args: Array<String>): RedisValue
    func linsert(args: Array<String>): RedisValue
    func llen(args: Array<String>): RedisValue
    func lmove(args: Array<String>): RedisValue
    func lmovem(args: Array<String>): RedisValue
    func lmpop(args: Array<String>): RedisValue
    func lpop(args: Array<String>): RedisValue
    func lpos(args: Array<String>): RedisValue
    func lpush(args: Array<String>): RedisValue
    func lpushx(args: Array<String>): RedisValue
    func lrange(args: Array<String>): RedisValue
    func lrem(args: Array<String>): RedisValue
    func lset(args: Array<String>): RedisValue
    func ltrim(args: Array<String>): RedisValue
    func rpop(args: Array<String>): RedisValue
    func rpoplpush(args: Array<String>): RedisValue
    func rpush(args: Array<String>): RedisValue
    func rpushx(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
