# 发布订阅（Pub/Sub） · `PubSubCommand`

发布订阅命令。订阅类命令会独占连接并切换为推送模式，与连接池「借出—归还」模型冲突，约束见 04 文档。

- Redis 命令组：`pubsub`
- 返回类型：已定 **14** 条 / 待核定 **1** 条（`T`）
- 命令数：**15**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `PSUBSCRIBE` | `psubscribe` | `PSUBSCRIBE pattern ...` | O(N) where N is the number of patterns to su… | `PSS · —` | `Unit` | 2.0.0 |
| `PUBLISH` | `publish` | `PUBLISH channel message` | O(N+M) where N is the number of clients subs… | `PS · —` | `Int64` | 2.0.0 |
| `PUBSUB` | `pubsub` | `PUBSUB <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 2.8.0 |
| `PUBSUB CHANNELS` | `pubsubChannels` | `PUBSUB CHANNELS [pattern]` | O(N) where N is the number of active channel… | `PS · —` | `ArrayList<String>` | 2.8.0 |
| `PUBSUB HELP` | `pubsubHelp` | `PUBSUB HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 6.2.0 |
| `PUBSUB NUMPAT` | `pubsubNumpat` | `PUBSUB NUMPAT <见官方文档>` | O(1) | `PS · —` | `Int64` | 2.8.0 |
| `PUBSUB NUMSUB` | `pubsubNumsub` | `PUBSUB NUMSUB [channel ...]` | O(N) for the NUMSUB subcommand, where N is t… | `PS · —` | `ArrayList<(String, Int64)>` | 2.8.0 |
| `PUBSUB SHARDCHANNELS` | `pubsubShardchannels` | `PUBSUB SHARDCHANNELS [pattern]` | O(N) where N is the number of active shard c… | `PS · —` | `ArrayList<String>` | 7.0.0 |
| `PUBSUB SHARDNUMSUB` | `pubsubShardnumsub` | `PUBSUB SHARDNUMSUB [shardchannel ...]` | O(N) for the SHARDNUMSUB subcommand, where N… | `PS · —` | `ArrayList<(String, Int64)>` | 7.0.0 |
| `PUNSUBSCRIBE` | `punsubscribe` | `PUNSUBSCRIBE [pattern ...]` | O(N) where N is the number of patterns to un… | `PSS · —` | `Unit` | 2.0.0 |
| `SPUBLISH` | `spublish` | `SPUBLISH shardchannel message` | O(N) where N is the number of clients subscr… | `PS · 1` | `Int64` | 7.0.0 |
| `SSUBSCRIBE` | `ssubscribe` | `SSUBSCRIBE shardchannel ...` | O(N) where N is the number of shard channels… | `PSS · 1..N` | `Unit` | 7.0.0 |
| `SUBSCRIBE` | `subscribe` | `SUBSCRIBE channel ...` | O(N) where N is the number of channels to su… | `PSS · —` | `Unit` | 2.0.0 |
| `SUNSUBSCRIBE` | `sunsubscribe` | `SUNSUBSCRIBE [shardchannel ...]` | O(N) where N is the number of shard channels… | `PSS · 1..N` | `Unit` | 7.0.0 |
| `UNSUBSCRIBE` | `unsubscribe` | `UNSUBSCRIBE [channel ...]` | O(N) where N is the number of channels to un… | `PSS · —` | `Unit` | 2.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface PubSubCommand {
    func psubscribe(patterns: Array<String>): Unit
    func publish(channel: String, message: String): Int64
    // 容器命令兜底：子命令均已具名方法
    func pubsub(args: Array<String>): T  // 返回类型待核定
    func pubsubChannels(pattern!: ?String = None): ArrayList<String>
    func pubsubHelp(): ArrayList<String>
    func pubsubNumpat(): Int64
    func pubsubNumsub(channels!: Array<String> = []): ArrayList<(String, Int64)>
    func pubsubShardchannels(pattern!: ?String = None): ArrayList<String>
    func pubsubShardnumsub(shardchannels!: Array<String> = []): ArrayList<(String, Int64)>
    func punsubscribe(patterns!: Array<String> = []): Unit
    func spublish(shardchannel: String, message: String): Int64
    func ssubscribe(shardchannels: Array<String>): Unit
    func subscribe(channels: Array<String>): Unit
    func sunsubscribe(shardchannels!: Array<String> = []): Unit
    func unsubscribe(channels!: Array<String> = []): Unit
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
