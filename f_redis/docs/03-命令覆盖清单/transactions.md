# 事务（Transactions） · `TransactionCommand`

`MULTI`/`EXEC`/`DISCARD`/`WATCH`/`UNWATCH`。事务绑定单条连接，跨节点事务在哈希环/集群下不成立，约束见 04、06 文档。

- Redis 命令组：`transactions`
- 返回类型：已定 **0** 条 / 待核定 **5** 条（`T`）
- 命令数：**5**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `DISCARD` | `discard` | `DISCARD <见官方文档>` | O(N) , when N is the number of queued commands | `S · —` | `T`（待核定） | 2.0.0 |
| `EXEC` | `exec` | `EXEC <见官方文档>` | Depends on commands in the transaction | `S · —` | `T`（待核定） | 1.2.0 |
| `MULTI` | `multi` | `MULTI <见官方文档>` | O(1) | `S · —` | `T`（待核定） | 1.2.0 |
| `UNWATCH` | `unwatch` | `UNWATCH <见官方文档>` | O(1) | `S · —` | `T`（待核定） | 2.2.0 |
| `WATCH` | `watch` | `WATCH key ...` | O(1) for every key | `S · 1..N` | `T`（待核定） | 2.2.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface TransactionCommand {
    func discard(): T  // 返回类型待核定
    func exec(): T  // 返回类型待核定
    func multi(): T  // 返回类型待核定
    func unwatch(): T  // 返回类型待核定
    func watch(keys: Array<String>): T  // 返回类型待核定
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
