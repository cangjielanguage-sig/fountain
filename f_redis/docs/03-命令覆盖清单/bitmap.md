# 位图（Bitmap） · `BitmapCommand`

位图命令，含 `BITFIELD`/`BITFIELD_RO` 的位域读写与 8.12 的 Roaring 压缩位图内部命令（`BITCONVERT`/`BITROAROP`，仅复制/AOF 回放可用）。

- Redis 命令组：`bitmap`
- 返回类型：已定 **7** 条 / 待核定 **3** 条（`T`）
- 命令数：**10**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `BITCONVERT` ★ | `bitconvert` | `key` | O(N) ，N 为字符串长度 | `W · 1` | `T`（待核定） | 8.12.0 |
| `BITCOUNT` | `bitcount` | `BITCOUNT key [start end [BYTE \| BIT]]` | O(N) | `R · 1` | `Int64` | 2.6.0 |
| `BITFIELD` | `bitfield` | `BITFIELD key [GET encoding offset \| [OVERFLOW WRAP \| SAT \| FAIL] SET encoding offset value \| INCRBY encoding offset increment ...]` | O(1) for each subcommand specified | `W · 1` | `ArrayList<?Int64>` | 3.2.0 |
| `BITFIELD_RO` | `bitfieldRo` | `BITFIELD_RO key [GET encoding offset ...]` | O(1) for each subcommand specified | `R · 1` | `ArrayList<?Int64>` | 6.0.0 |
| `BITOP` | `bitop` | `BITOP AND \| OR \| XOR \| NOT \| DIFF \| DIFF1 \| ANDOR \| ONE destkey key ...` | O(N) | `W · 2,3..N` | `Int64` | 2.6.0 |
| `BITPOS` | `bitpos` | `BITPOS key bit [start [end [BYTE \| BIT]]]` | O(N) | `R · 1` | `Int64` | 2.8.7 |
| `BITRANGEINTARRAY` ★ | `bitrangeintarray` | `BITRANGEINTARRAY key start end [BYTE \| BIT] [LIMIT count] ZEROS` | O(N + M) where N is the number of bytes in t… | `R · 1` | `T`（待核定） | 8.12.0 |
| `BITROAROP` ★ | `bitroarop` | `AND \| OR \| XOR \| NOT \| DIFF \| DIFF1 \| ANDOR \| ONE destkey key [key ...]` | O(N) | `W · 1,2..N` | `T`（待核定） | 8.12.0 |
| `GETBIT` | `getbit` | `GETBIT key offset` | O(1) | `R · 1` | `Int64` | 2.2.0 |
| `SETBIT` | `setbit` | `SETBIT key offset value` | O(1) | `W · 1` | `Int64` | 2.2.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface BitmapCommand {
    func bitconvert(key: String): T  // 返回类型待核定
    func bitcount(
        key: String,
        start!: ?Int64 = None,
        end!: ?Int64 = None,
        byte!: Bool = false,
        bit!: Bool = false
    ): Int64
    func bitfield(
        key: String,
        getEncoding!: ?String = None,
        getOffset!: ?Int64 = None,
        wrap!: Bool = false,
        sat!: Bool = false,
        fail!: Bool = false,
        setEncoding!: ?String = None,
        setOffset!: ?Int64 = None,
        setValue!: ?Int64 = None,
        incrbyEncoding!: ?String = None,
        incrbyOffset!: ?Int64 = None,
        incrbyIncrement!: ?Int64 = None
    ): ArrayList<?Int64>
    func bitfieldRo(key: String, encodings!: Array<(String, Int64)> = []): ArrayList<?Int64>
    func bitop(
        and!: Bool = false,
        or!: Bool = false,
        xor!: Bool = false,
        not!: Bool = false,
        diff!: Bool = false,
        diff1!: Bool = false,
        andor!: Bool = false,
        one!: Bool = false,
        destkey: String,
        keys: Array<String>
    ): Int64
    func bitpos(
        key: String,
        bit: Int64,
        start!: ?Int64 = None,
        end!: ?Int64 = None,
        byte!: Bool = false,
        bit2!: Bool = false
    ): Int64
    func bitrangeintarray(
        key: String,
        start: Int64,
        end: Int64,
        byte!: Bool = false,
        bit!: Bool = false,
        limitCount!: ?Int64 = None,
        zeros!: Bool = false
    ): T  // 返回类型待核定
    func bitroarop(op: String, destkey: String, keys: Array<String>): T  // 返回类型待核定
    func getbit(key: String, offset: Int64): Int64
    func setbit(key: String, offset: Int64, value: Int64): Int64
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
