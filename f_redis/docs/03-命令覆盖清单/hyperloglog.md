# HyperLogLog · `HyperLogLogCommand`

基数估算命令（`PF*`），`PFDEBUG`/`PFSELFTEST` 为调试与自检入口，生产环境通常禁用。

- Redis 命令组：`hyperloglog`
- 返回类型：已定 **2** 条 / 待核定 **3** 条（`T`）
- 命令数：**5**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `PFADD` | `pfadd` | `PFADD key [element ...]` | O(1) to add every element | `W · 1` | `Int64` | 2.8.9 |
| `PFCOUNT` | `pfcount` | `PFCOUNT key ...` | O(1) with a very small average constant time… | `R · 1..N` | `Int64` | 2.8.9 |
| `PFDEBUG` | `pfdebug` | `PFDEBUG subcommand key` | N/A | `WA · 2` | `T`（待核定） | 2.8.9 |
| `PFMERGE` | `pfmerge` | `PFMERGE destkey [sourcekey ...]` | O(N) to merge N HyperLogLogs, but with high… | `W · 1,2..N` | `T`（待核定） | 2.8.9 |
| `PFSELFTEST` | `pfselftest` | `PFSELFTEST <见官方文档>` | N/A | `A · —` | `T`（待核定） | 2.8.9 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface HyperLogLogCommand {
    func pfadd(args: Array<String>): Int64
    func pfcount(args: Array<String>): Int64
    func pfdebug(args: Array<String>): T  // 返回类型待核定
    func pfmerge(args: Array<String>): T  // 返回类型待核定
    func pfselftest(args: Array<String>): T  // 返回类型待核定
}
```

> 骨架统一用 `args: Array<String>` 形态保证 555 条覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
