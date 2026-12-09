# 数组（Array） · `ArrayCommand`

数组类型（Redis 8.8 引入的 `AR*` 命令族）：按索引读写、区间读取、批量操作与游标扫描。

- Redis 命令组：`array`
- 返回类型：已定 **17** 条 / 待核定 **1** 条（`T`）
- 命令数：**18**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `ARCOUNT` | `arcount` | `ARCOUNT key` | O(1) | `R · 1` | `Int64` | 8.8.0 |
| `ARDEL` | `ardel` | `ARDEL key index ...` | O(N) where N is the number of indices to del… | `W · 1` | `Int64` | 8.8.0 |
| `ARDELRANGE` | `ardelrange` | `ARDELRANGE key start end ...` | Proportional to the number of existing eleme… | `W · 1` | `Int64` | 8.8.0 |
| `ARGET` | `arget` | `ARGET key index` | O(1) | `R · 1` | `?String` | 8.8.0 |
| `ARGETRANGE` | `argetrange` | `ARGETRANGE key start end` | O(N) where N is the range length | `R · 1` | `ArrayList<String>` | 8.8.0 |
| `ARGREP` | `argrep` | `ARGREP key start end EXACT string \| MATCH string \| GLOB pattern \| RE pattern ... [AND \| OR \| LIMIT limit \| WITHVALUES \| NOCASE ...]` | O(P * C) where P is the number of visited po… | `R · 1` | `Int64` | 8.8.0 |
| `ARINFO` | `arinfo` | `ARINFO key FULL` | O(1) , or O(N) with FULL option where N is t… | `R · 1` | `HashMap<String, String>` | 8.8.0 |
| `ARINSERT` | `arinsert` | `ARINSERT key value ...` | O(N) where N is the number of values | `W · 1` | `Int64` | 8.8.0 |
| `ARLASTITEMS` | `arlastitems` | `ARLASTITEMS key count REV` | O(N) where N is the count | `R · 1` | `ArrayList<String>` | 8.8.0 |
| `ARLEN` | `arlen` | `ARLEN key` | O(1) | `R · 1` | `Int64` | 8.8.0 |
| `ARMGET` | `armget` | `ARMGET key index ...` | O(N) where N is the number of indices | `R · 1` | `ArrayList<?String>` | 8.8.0 |
| `ARMSET` | `armset` | `ARMSET key index value ...` | O(N) where N is the number of pairs | `W · 1` | `Int64` | 8.8.0 |
| `ARNEXT` | `arnext` | `ARNEXT key` | O(1) | `R · 1` | `Int64` | 8.8.0 |
| `AROP` | `arop` | `AROP key start end SUM \| MIN \| MAX \| AND \| OR \| XOR \| MATCH value \| USED` | O(P) where P is visited positions in touched… | `R · 1` | `T`（待核定） | 8.8.0 |
| `ARRING` | `arring` | `ARRING key size value ...` | O(M) normally, O(N+M) on ring resize, where… | `W · 1` | `Int64` | 8.8.0 |
| `ARSCAN` | `arscan` | `ARSCAN key start end [LIMIT limit]` | O(P) where P is visited positions in touched… | `R · 1` | `(Int64, ArrayList<String>)` | 8.8.0 |
| `ARSEEK` | `arseek` | `ARSEEK key index` | O(1) | `W · 1` | `Int64` | 8.8.0 |
| `ARSET` | `arset` | `ARSET key index value ...` | O(N) where N is the number of values | `W · 1` | `Int64` | 8.8.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ArrayCommand {
    func arcount(key: String): Int64
    func ardel(key: String, indexs: Array<Int64>): Int64
    func ardelrange(key: String, starts: Array<(Int64, Int64)>): Int64
    func arget(key: String, index: Int64): ?String
    func argetrange(key: String, start: Int64, end: Int64): ArrayList<String>
    func argrep(
        key: String,
        start: String,
        end: String,
        exact!: Bool = false,
        string!: ?String = None,
        matchCmd!: Bool = false,
        string2!: ?String = None,
        glob!: Bool = false,
        pattern!: ?String = None,
        re!: Bool = false,
        pattern2!: ?String = None,
        and!: Bool = false,
        or!: Bool = false,
        limit!: ?Int64 = None,
        withvalues!: Bool = false,
        nocase!: Bool = false
    ): Int64
    func arinfo(key: String, full!: Bool = false): HashMap<String, String>
    func arinsert(key: String, values: Array<String>): Int64
    func arlastitems(key: String, count: Int64, rev!: Bool = false): ArrayList<String>
    func arlen(key: String): Int64
    func armget(key: String, indexs: Array<Int64>): ArrayList<?String>
    func armset(key: String, indexs: Array<(Int64, String)>): Int64
    func arnext(key: String): Int64
    func arop(
        key: String,
        start: Int64,
        end: Int64,
        sum!: Bool = false,
        min!: Bool = false,
        max!: Bool = false,
        and!: Bool = false,
        or!: Bool = false,
        xor!: Bool = false,
        matchCmd!: Bool = false,
        value!: ?String = None,
        used!: Bool = false
    ): T  // 返回类型待核定
    func arring(key: String, size: Int64, values: Array<String>): Int64
    func arscan(
        key: String,
        start: Int64,
        end: Int64,
        limit!: ?Int64 = None
    ): (Int64, ArrayList<String>)
    func arseek(key: String, index: Int64): Int64
    func arset(key: String, index: Int64, values: Array<String>): Int64
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
