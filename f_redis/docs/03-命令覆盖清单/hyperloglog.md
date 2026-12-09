# HyperLogLog · `HyperLogLogCommand`

基数估算命令（`PF*`），`PFDEBUG`/`PFSELFTEST` 为调试与自检入口，生产环境通常禁用。

- Redis 命令组：`hyperloglog`
- 命令数：**5**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `PFADD` | `pfadd` | `PFADD key [element ...]` | O(1) to add every element | `W · 1` | 2.8.9 |
| `PFCOUNT` | `pfcount` | `PFCOUNT key ...` | O(1) with a very small average constant time… | `R · 1..N` | 2.8.9 |
| `PFDEBUG` | `pfdebug` | `PFDEBUG subcommand key` | N/A | `WA · 2` | 2.8.9 |
| `PFMERGE` | `pfmerge` | `PFMERGE destkey [sourcekey ...]` | O(N) to merge N HyperLogLogs, but with high… | `W · 1,2..N` | 2.8.9 |
| `PFSELFTEST` | `pfselftest` | `PFSELFTEST <见官方文档>` | N/A | `A · —` | 2.8.9 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface HyperLogLogCommand {
    func pfadd(args: Array<String>): RedisValue
    func pfcount(args: Array<String>): RedisValue
    func pfdebug(args: Array<String>): RedisValue
    func pfmerge(args: Array<String>): RedisValue
    func pfselftest(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
