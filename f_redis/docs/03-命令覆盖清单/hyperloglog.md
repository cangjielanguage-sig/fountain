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
    func pfadd(key: String, elements!: Array<String> = []): Int64
    func pfcount(keys: Array<String>): Int64
    func pfdebug(subcommand: String, key: String): T  // 返回类型待核定
    func pfmerge(destkey: String, sourcekeys!: Array<String> = []): T  // 返回类型待核定
    func pfselftest(): T  // 返回类型待核定
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
