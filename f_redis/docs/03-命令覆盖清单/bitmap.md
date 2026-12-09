# 位图（Bitmap） · `BitmapCommand`

位图命令，含 `BITFIELD`/`BITFIELD_RO` 的位域读写与 8.12 的 Roaring 压缩位图内部命令（`BITCONVERT`/`BITROAROP`，仅复制/AOF 回放可用）。

- Redis 命令组：`bitmap`
- 命令数：**10**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `BITCONVERT` ★ | `bitconvert` | `key` | O(N) ，N 为字符串长度 | `W · 1` | 8.12.0 |
| `BITCOUNT` | `bitcount` | `BITCOUNT key [start end [BYTE \| BIT]]` | O(N) | `R · 1` | 2.6.0 |
| `BITFIELD` | `bitfield` | `BITFIELD key [GET encoding offset \| [OVERFLOW WRAP \| SAT \| FAIL] SET encoding offset value \| INCRBY encoding offset increment ...]` | O(1) for each subcommand specified | `W · 1` | 3.2.0 |
| `BITFIELD_RO` | `bitfieldRo` | `BITFIELD_RO key [GET encoding offset ...]` | O(1) for each subcommand specified | `R · 1` | 6.0.0 |
| `BITOP` | `bitop` | `BITOP AND \| OR \| XOR \| NOT \| DIFF \| DIFF1 \| ANDOR \| ONE destkey key ...` | O(N) | `W · 2,3..N` | 2.6.0 |
| `BITPOS` | `bitpos` | `BITPOS key bit [start [end [BYTE \| BIT]]]` | O(N) | `R · 1` | 2.8.7 |
| `BITRANGEINTARRAY` ★ | `bitrangeintarray` | `BITRANGEINTARRAY key start end [BYTE \| BIT] [LIMIT count] ZEROS` | O(N + M) where N is the number of bytes in t… | `R · 1` | 8.12.0 |
| `BITROAROP` ★ | `bitroarop` | `AND \| OR \| XOR \| NOT \| DIFF \| DIFF1 \| ANDOR \| ONE destkey key [key ...]` | O(N) | `W · 1,2..N` | 8.12.0 |
| `GETBIT` | `getbit` | `GETBIT key offset` | O(1) | `R · 1` | 2.2.0 |
| `SETBIT` | `setbit` | `SETBIT key offset value` | O(1) | `W · 1` | 2.2.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface BitmapCommand {
    func bitconvert(args: Array<String>): RedisValue
    func bitcount(args: Array<String>): RedisValue
    func bitfield(args: Array<String>): RedisValue
    func bitfieldRo(args: Array<String>): RedisValue
    func bitop(args: Array<String>): RedisValue
    func bitpos(args: Array<String>): RedisValue
    func bitrangeintarray(args: Array<String>): RedisValue
    func bitroarop(args: Array<String>): RedisValue
    func getbit(args: Array<String>): RedisValue
    func setbit(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
