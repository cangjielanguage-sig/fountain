# 事务（Transactions） · `TransactionCommand`

`MULTI`/`EXEC`/`DISCARD`/`WATCH`/`UNWATCH`。事务绑定单条连接，跨节点事务在哈希环/集群下不成立，约束见 04、06 文档。

- Redis 命令组：`transactions`
- 命令数：**5**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `DISCARD` | `discard` | `DISCARD <见官方文档>` | O(N) , when N is the number of queued commands | `S · —` | 2.0.0 |
| `EXEC` | `exec` | `EXEC <见官方文档>` | Depends on commands in the transaction | `S · —` | 1.2.0 |
| `MULTI` | `multi` | `MULTI <见官方文档>` | O(1) | `S · —` | 1.2.0 |
| `UNWATCH` | `unwatch` | `UNWATCH <见官方文档>` | O(1) | `S · —` | 2.2.0 |
| `WATCH` | `watch` | `WATCH key ...` | O(1) for every key | `S · 1..N` | 2.2.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface TransactionCommand {
    func discard(args: Array<String>): RedisValue
    func exec(args: Array<String>): RedisValue
    func multi(args: Array<String>): RedisValue
    func unwatch(args: Array<String>): RedisValue
    func watch(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
