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
    func discard(args: Array<String>): T  // 返回类型待核定
    func exec(args: Array<String>): T  // 返回类型待核定
    func multi(args: Array<String>): T  // 返回类型待核定
    func unwatch(args: Array<String>): T  // 返回类型待核定
    func watch(args: Array<String>): T  // 返回类型待核定
}
```

> 骨架统一用 `args: Array<String>` 形态保证 555 条覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
