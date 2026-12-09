# 数组（Array） · `ArrayCommand`

数组类型（Redis 8.8 引入的 `AR*` 命令族）：按索引读写、区间读取、批量操作与游标扫描。

- Redis 命令组：`array`
- 返回类型：已定 **0** 条 / 待核定 **18** 条（`T`）
- 命令数：**18**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `ARCOUNT` | `arcount` | `ARCOUNT key` | O(1) | `R · 1` | `T`（待核定） | 8.8.0 |
| `ARDEL` | `ardel` | `ARDEL key index ...` | O(N) where N is the number of indices to del… | `W · 1` | `T`（待核定） | 8.8.0 |
| `ARDELRANGE` | `ardelrange` | `ARDELRANGE key start end ...` | Proportional to the number of existing eleme… | `W · 1` | `T`（待核定） | 8.8.0 |
| `ARGET` | `arget` | `ARGET key index` | O(1) | `R · 1` | `T`（待核定） | 8.8.0 |
| `ARGETRANGE` | `argetrange` | `ARGETRANGE key start end` | O(N) where N is the range length | `R · 1` | `T`（待核定） | 8.8.0 |
| `ARGREP` | `argrep` | `ARGREP key start end EXACT string \| MATCH string \| GLOB pattern \| RE pattern ... [AND \| OR \| LIMIT limit \| WITHVALUES \| NOCASE ...]` | O(P * C) where P is the number of visited po… | `R · 1` | `T`（待核定） | 8.8.0 |
| `ARINFO` | `arinfo` | `ARINFO key FULL` | O(1) , or O(N) with FULL option where N is t… | `R · 1` | `T`（待核定） | 8.8.0 |
| `ARINSERT` | `arinsert` | `ARINSERT key value ...` | O(N) where N is the number of values | `W · 1` | `T`（待核定） | 8.8.0 |
| `ARLASTITEMS` | `arlastitems` | `ARLASTITEMS key count REV` | O(N) where N is the count | `R · 1` | `T`（待核定） | 8.8.0 |
| `ARLEN` | `arlen` | `ARLEN key` | O(1) | `R · 1` | `T`（待核定） | 8.8.0 |
| `ARMGET` | `armget` | `ARMGET key index ...` | O(N) where N is the number of indices | `R · 1` | `T`（待核定） | 8.8.0 |
| `ARMSET` | `armset` | `ARMSET key index value ...` | O(N) where N is the number of pairs | `W · 1` | `T`（待核定） | 8.8.0 |
| `ARNEXT` | `arnext` | `ARNEXT key` | O(1) | `R · 1` | `T`（待核定） | 8.8.0 |
| `AROP` | `arop` | `AROP key start end SUM \| MIN \| MAX \| AND \| OR \| XOR \| MATCH value \| USED` | O(P) where P is visited positions in touched… | `R · 1` | `T`（待核定） | 8.8.0 |
| `ARRING` | `arring` | `ARRING key size value ...` | O(M) normally, O(N+M) on ring resize, where… | `W · 1` | `T`（待核定） | 8.8.0 |
| `ARSCAN` | `arscan` | `ARSCAN key start end [LIMIT limit]` | O(P) where P is visited positions in touched… | `R · 1` | `T`（待核定） | 8.8.0 |
| `ARSEEK` | `arseek` | `ARSEEK key index` | O(1) | `W · 1` | `T`（待核定） | 8.8.0 |
| `ARSET` | `arset` | `ARSET key index value ...` | O(N) where N is the number of values | `W · 1` | `T`（待核定） | 8.8.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ArrayCommand {
    func arcount(args: Array<String>): T  // 返回类型待核定
    func ardel(args: Array<String>): T  // 返回类型待核定
    func ardelrange(args: Array<String>): T  // 返回类型待核定
    func arget(args: Array<String>): T  // 返回类型待核定
    func argetrange(args: Array<String>): T  // 返回类型待核定
    func argrep(args: Array<String>): T  // 返回类型待核定
    func arinfo(args: Array<String>): T  // 返回类型待核定
    func arinsert(args: Array<String>): T  // 返回类型待核定
    func arlastitems(args: Array<String>): T  // 返回类型待核定
    func arlen(args: Array<String>): T  // 返回类型待核定
    func armget(args: Array<String>): T  // 返回类型待核定
    func armset(args: Array<String>): T  // 返回类型待核定
    func arnext(args: Array<String>): T  // 返回类型待核定
    func arop(args: Array<String>): T  // 返回类型待核定
    func arring(args: Array<String>): T  // 返回类型待核定
    func arscan(args: Array<String>): T  // 返回类型待核定
    func arseek(args: Array<String>): T  // 返回类型待核定
    func arset(args: Array<String>): T  // 返回类型待核定
}
```

> 骨架统一用 `args: Array<String>` 形态保证 555 条覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
