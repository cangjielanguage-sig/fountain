# 位图（Bitmap） · `BitmapCommand`

位图命令，含 `BITFIELD`/`BITFIELD_RO` 的位域读写与 8.12 的 Roaring 压缩位图内部命令（`BITCONVERT`/`BITROAROP`，仅复制/AOF 回放可用）。

- Redis 命令组：`bitmap`
- 返回类型：已定 **4** 条 / 待核定 **6** 条（`T`）
- 命令数：**10**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `BITCONVERT` ★ | `bitconvert` | `key` | O(N) ，N 为字符串长度 | `W · 1` | `T`（待核定） | 8.12.0 |
| `BITCOUNT` | `bitcount` | `BITCOUNT key [start end [BYTE \| BIT]]` | O(N) | `R · 1` | `Int64` | 2.6.0 |
| `BITFIELD` | `bitfield` | `BITFIELD key [GET encoding offset \| [OVERFLOW WRAP \| SAT \| FAIL] SET encoding offset value \| INCRBY encoding offset increment ...]` | O(1) for each subcommand specified | `W · 1` | `T`（待核定） | 3.2.0 |
| `BITFIELD_RO` | `bitfieldRo` | `BITFIELD_RO key [GET encoding offset ...]` | O(1) for each subcommand specified | `R · 1` | `T`（待核定） | 6.0.0 |
| `BITOP` | `bitop` | `BITOP AND \| OR \| XOR \| NOT \| DIFF \| DIFF1 \| ANDOR \| ONE destkey key ...` | O(N) | `W · 2,3..N` | `T`（待核定） | 2.6.0 |
| `BITPOS` | `bitpos` | `BITPOS key bit [start [end [BYTE \| BIT]]]` | O(N) | `R · 1` | `Int64` | 2.8.7 |
| `BITRANGEINTARRAY` ★ | `bitrangeintarray` | `BITRANGEINTARRAY key start end [BYTE \| BIT] [LIMIT count] ZEROS` | O(N + M) where N is the number of bytes in t… | `R · 1` | `T`（待核定） | 8.12.0 |
| `BITROAROP` ★ | `bitroarop` | `AND \| OR \| XOR \| NOT \| DIFF \| DIFF1 \| ANDOR \| ONE destkey key [key ...]` | O(N) | `W · 1,2..N` | `T`（待核定） | 8.12.0 |
| `GETBIT` | `getbit` | `GETBIT key offset` | O(1) | `R · 1` | `Int64` | 2.2.0 |
| `SETBIT` | `setbit` | `SETBIT key offset value` | O(1) | `W · 1` | `Int64` | 2.2.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface BitmapCommand {
    func bitconvert(args: Array<String>): T  // 返回类型待核定
    func bitcount(args: Array<String>): Int64
    func bitfield(args: Array<String>): T  // 返回类型待核定
    func bitfieldRo(args: Array<String>): T  // 返回类型待核定
    func bitop(args: Array<String>): T  // 返回类型待核定
    func bitpos(args: Array<String>): Int64
    func bitrangeintarray(args: Array<String>): T  // 返回类型待核定
    func bitroarop(args: Array<String>): T  // 返回类型待核定
    func getbit(args: Array<String>): Int64
    func setbit(args: Array<String>): Int64
}
```

> 骨架统一用 `args: Array<String>` 形态保证 555 条覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
