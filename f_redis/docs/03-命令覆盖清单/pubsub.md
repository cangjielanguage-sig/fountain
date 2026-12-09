# 发布订阅（Pub/Sub） · `PubSubCommand`

发布订阅命令。订阅类命令会独占连接并切换为推送模式，与连接池「借出—归还」模型冲突，约束见 04 文档。

- Redis 命令组：`pubsub`
- 返回类型：已定 **0** 条 / 待核定 **15** 条（`T`）
- 命令数：**15**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `PSUBSCRIBE` | `psubscribe` | `PSUBSCRIBE pattern ...` | O(N) where N is the number of patterns to su… | `PSS · —` | `T`（待核定） | 2.0.0 |
| `PUBLISH` | `publish` | `PUBLISH channel message` | O(N+M) where N is the number of clients subs… | `PS · —` | `T`（待核定） | 2.0.0 |
| `PUBSUB` | `pubsub` | `PUBSUB <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 2.8.0 |
| `PUBSUB CHANNELS` | `pubsubChannels` | `PUBSUB CHANNELS [pattern]` | O(N) where N is the number of active channel… | `PS · —` | `T`（待核定） | 2.8.0 |
| `PUBSUB HELP` | `pubsubHelp` | `PUBSUB HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 6.2.0 |
| `PUBSUB NUMPAT` | `pubsubNumpat` | `PUBSUB NUMPAT <见官方文档>` | O(1) | `PS · —` | `T`（待核定） | 2.8.0 |
| `PUBSUB NUMSUB` | `pubsubNumsub` | `PUBSUB NUMSUB [channel ...]` | O(N) for the NUMSUB subcommand, where N is t… | `PS · —` | `T`（待核定） | 2.8.0 |
| `PUBSUB SHARDCHANNELS` | `pubsubShardchannels` | `PUBSUB SHARDCHANNELS [pattern]` | O(N) where N is the number of active shard c… | `PS · —` | `T`（待核定） | 7.0.0 |
| `PUBSUB SHARDNUMSUB` | `pubsubShardnumsub` | `PUBSUB SHARDNUMSUB [shardchannel ...]` | O(N) for the SHARDNUMSUB subcommand, where N… | `PS · —` | `T`（待核定） | 7.0.0 |
| `PUNSUBSCRIBE` | `punsubscribe` | `PUNSUBSCRIBE [pattern ...]` | O(N) where N is the number of patterns to un… | `PSS · —` | `T`（待核定） | 2.0.0 |
| `SPUBLISH` | `spublish` | `SPUBLISH shardchannel message` | O(N) where N is the number of clients subscr… | `PS · 1` | `T`（待核定） | 7.0.0 |
| `SSUBSCRIBE` | `ssubscribe` | `SSUBSCRIBE shardchannel ...` | O(N) where N is the number of shard channels… | `PSS · 1..N` | `T`（待核定） | 7.0.0 |
| `SUBSCRIBE` | `subscribe` | `SUBSCRIBE channel ...` | O(N) where N is the number of channels to su… | `PSS · —` | `T`（待核定） | 2.0.0 |
| `SUNSUBSCRIBE` | `sunsubscribe` | `SUNSUBSCRIBE [shardchannel ...]` | O(N) where N is the number of shard channels… | `PSS · 1..N` | `T`（待核定） | 7.0.0 |
| `UNSUBSCRIBE` | `unsubscribe` | `UNSUBSCRIBE [channel ...]` | O(N) where N is the number of channels to un… | `PSS · —` | `T`（待核定） | 2.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface PubSubCommand {
    func psubscribe(args: Array<String>): T  // 返回类型待核定
    func publish(args: Array<String>): T  // 返回类型待核定
    func pubsub(args: Array<String>): T  // 返回类型待核定
    func pubsubChannels(args: Array<String>): T  // 返回类型待核定
    func pubsubHelp(args: Array<String>): T  // 返回类型待核定
    func pubsubNumpat(args: Array<String>): T  // 返回类型待核定
    func pubsubNumsub(args: Array<String>): T  // 返回类型待核定
    func pubsubShardchannels(args: Array<String>): T  // 返回类型待核定
    func pubsubShardnumsub(args: Array<String>): T  // 返回类型待核定
    func punsubscribe(args: Array<String>): T  // 返回类型待核定
    func spublish(args: Array<String>): T  // 返回类型待核定
    func ssubscribe(args: Array<String>): T  // 返回类型待核定
    func subscribe(args: Array<String>): T  // 返回类型待核定
    func sunsubscribe(args: Array<String>): T  // 返回类型待核定
    func unsubscribe(args: Array<String>): T  // 返回类型待核定
}
```

> 骨架统一用 `args: Array<String>` 形态保证 555 条覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
