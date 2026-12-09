# 数组（Array） · `ArrayCommand`

数组类型（Redis 8.8 引入的 `AR*` 命令族）：按索引读写、区间读取、批量操作与游标扫描。

- Redis 命令组：`array`
- 命令数：**18**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `ARCOUNT` | `arcount` | `ARCOUNT key` | O(1) | `R · 1` | 8.8.0 |
| `ARDEL` | `ardel` | `ARDEL key index ...` | O(N) where N is the number of indices to del… | `W · 1` | 8.8.0 |
| `ARDELRANGE` | `ardelrange` | `ARDELRANGE key start end ...` | Proportional to the number of existing eleme… | `W · 1` | 8.8.0 |
| `ARGET` | `arget` | `ARGET key index` | O(1) | `R · 1` | 8.8.0 |
| `ARGETRANGE` | `argetrange` | `ARGETRANGE key start end` | O(N) where N is the range length | `R · 1` | 8.8.0 |
| `ARGREP` | `argrep` | `ARGREP key start end EXACT string \| MATCH string \| GLOB pattern \| RE pattern ... [AND \| OR \| LIMIT limit \| WITHVALUES \| NOCASE ...]` | O(P * C) where P is the number of visited po… | `R · 1` | 8.8.0 |
| `ARINFO` | `arinfo` | `ARINFO key FULL` | O(1) , or O(N) with FULL option where N is t… | `R · 1` | 8.8.0 |
| `ARINSERT` | `arinsert` | `ARINSERT key value ...` | O(N) where N is the number of values | `W · 1` | 8.8.0 |
| `ARLASTITEMS` | `arlastitems` | `ARLASTITEMS key count REV` | O(N) where N is the count | `R · 1` | 8.8.0 |
| `ARLEN` | `arlen` | `ARLEN key` | O(1) | `R · 1` | 8.8.0 |
| `ARMGET` | `armget` | `ARMGET key index ...` | O(N) where N is the number of indices | `R · 1` | 8.8.0 |
| `ARMSET` | `armset` | `ARMSET key index value ...` | O(N) where N is the number of pairs | `W · 1` | 8.8.0 |
| `ARNEXT` | `arnext` | `ARNEXT key` | O(1) | `R · 1` | 8.8.0 |
| `AROP` | `arop` | `AROP key start end SUM \| MIN \| MAX \| AND \| OR \| XOR \| MATCH value \| USED` | O(P) where P is visited positions in touched… | `R · 1` | 8.8.0 |
| `ARRING` | `arring` | `ARRING key size value ...` | O(M) normally, O(N+M) on ring resize, where… | `W · 1` | 8.8.0 |
| `ARSCAN` | `arscan` | `ARSCAN key start end [LIMIT limit]` | O(P) where P is visited positions in touched… | `R · 1` | 8.8.0 |
| `ARSEEK` | `arseek` | `ARSEEK key index` | O(1) | `W · 1` | 8.8.0 |
| `ARSET` | `arset` | `ARSET key index value ...` | O(N) where N is the number of values | `W · 1` | 8.8.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ArrayCommand {
    func arcount(args: Array<String>): RedisValue
    func ardel(args: Array<String>): RedisValue
    func ardelrange(args: Array<String>): RedisValue
    func arget(args: Array<String>): RedisValue
    func argetrange(args: Array<String>): RedisValue
    func argrep(args: Array<String>): RedisValue
    func arinfo(args: Array<String>): RedisValue
    func arinsert(args: Array<String>): RedisValue
    func arlastitems(args: Array<String>): RedisValue
    func arlen(args: Array<String>): RedisValue
    func armget(args: Array<String>): RedisValue
    func armset(args: Array<String>): RedisValue
    func arnext(args: Array<String>): RedisValue
    func arop(args: Array<String>): RedisValue
    func arring(args: Array<String>): RedisValue
    func arscan(args: Array<String>): RedisValue
    func arseek(args: Array<String>): RedisValue
    func arset(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
