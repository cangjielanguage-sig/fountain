# 发布订阅（Pub/Sub） · `PubSubCommand`

发布订阅命令。订阅类命令会独占连接并切换为推送模式，与连接池「借出—归还」模型冲突，约束见 04 文档。

- Redis 命令组：`pubsub`
- 命令数：**15**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `PSUBSCRIBE` | `psubscribe` | `PSUBSCRIBE pattern ...` | O(N) where N is the number of patterns to su… | `PSS · —` | 2.0.0 |
| `PUBLISH` | `publish` | `PUBLISH channel message` | O(N+M) where N is the number of clients subs… | `PS · —` | 2.0.0 |
| `PUBSUB` | `pubsub` | `PUBSUB <见官方文档>` | Depends on subcommand. | `— · —` | 2.8.0 |
| `PUBSUB CHANNELS` | `pubsubChannels` | `PUBSUB CHANNELS [pattern]` | O(N) where N is the number of active channel… | `PS · —` | 2.8.0 |
| `PUBSUB HELP` | `pubsubHelp` | `PUBSUB HELP <见官方文档>` | O(1) | `— · —` | 6.2.0 |
| `PUBSUB NUMPAT` | `pubsubNumpat` | `PUBSUB NUMPAT <见官方文档>` | O(1) | `PS · —` | 2.8.0 |
| `PUBSUB NUMSUB` | `pubsubNumsub` | `PUBSUB NUMSUB [channel ...]` | O(N) for the NUMSUB subcommand, where N is t… | `PS · —` | 2.8.0 |
| `PUBSUB SHARDCHANNELS` | `pubsubShardchannels` | `PUBSUB SHARDCHANNELS [pattern]` | O(N) where N is the number of active shard c… | `PS · —` | 7.0.0 |
| `PUBSUB SHARDNUMSUB` | `pubsubShardnumsub` | `PUBSUB SHARDNUMSUB [shardchannel ...]` | O(N) for the SHARDNUMSUB subcommand, where N… | `PS · —` | 7.0.0 |
| `PUNSUBSCRIBE` | `punsubscribe` | `PUNSUBSCRIBE [pattern ...]` | O(N) where N is the number of patterns to un… | `PSS · —` | 2.0.0 |
| `SPUBLISH` | `spublish` | `SPUBLISH shardchannel message` | O(N) where N is the number of clients subscr… | `PS · 1` | 7.0.0 |
| `SSUBSCRIBE` | `ssubscribe` | `SSUBSCRIBE shardchannel ...` | O(N) where N is the number of shard channels… | `PSS · 1..N` | 7.0.0 |
| `SUBSCRIBE` | `subscribe` | `SUBSCRIBE channel ...` | O(N) where N is the number of channels to su… | `PSS · —` | 2.0.0 |
| `SUNSUBSCRIBE` | `sunsubscribe` | `SUNSUBSCRIBE [shardchannel ...]` | O(N) where N is the number of shard channels… | `PSS · 1..N` | 7.0.0 |
| `UNSUBSCRIBE` | `unsubscribe` | `UNSUBSCRIBE [channel ...]` | O(N) where N is the number of channels to un… | `PSS · —` | 2.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface PubSubCommand {
    func psubscribe(args: Array<String>): RedisValue
    func publish(args: Array<String>): RedisValue
    func pubsub(args: Array<String>): RedisValue
    func pubsubChannels(args: Array<String>): RedisValue
    func pubsubHelp(args: Array<String>): RedisValue
    func pubsubNumpat(args: Array<String>): RedisValue
    func pubsubNumsub(args: Array<String>): RedisValue
    func pubsubShardchannels(args: Array<String>): RedisValue
    func pubsubShardnumsub(args: Array<String>): RedisValue
    func punsubscribe(args: Array<String>): RedisValue
    func spublish(args: Array<String>): RedisValue
    func ssubscribe(args: Array<String>): RedisValue
    func subscribe(args: Array<String>): RedisValue
    func sunsubscribe(args: Array<String>): RedisValue
    func unsubscribe(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
