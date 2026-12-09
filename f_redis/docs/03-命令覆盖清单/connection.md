# 连接（Connection） · `ConnectionCommand`

连接级命令：认证（`AUTH`/`HELLO`）、选择库（`SELECT`）、客户端管理（`CLIENT` 子命令）、复位（`RESET`）、协议协商。

- Redis 命令组：`connection`
- 命令数：**26**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `AUTH` | `auth` | `AUTH [username] password` | O(N) where N is the number of passwords defi… | `S · —` | 1.0.0 |
| `CLIENT` | `client` | `CLIENT <见官方文档>` | Depends on subcommand. | `— · —` | 2.4.0 |
| `CLIENT CACHING` | `clientCaching` | `CLIENT CACHING YES \| NO` | O(1) | `S · —` | 6.0.0 |
| `CLIENT GETNAME` | `clientGetname` | `CLIENT GETNAME <见官方文档>` | O(1) | `S · —` | 2.6.9 |
| `CLIENT GETREDIR` | `clientGetredir` | `CLIENT GETREDIR <见官方文档>` | O(1) | `S · —` | 6.0.0 |
| `CLIENT HELP` | `clientHelp` | `CLIENT HELP <见官方文档>` | O(1) | `— · —` | 5.0.0 |
| `CLIENT ID` | `clientId` | `CLIENT ID <见官方文档>` | O(1) | `S · —` | 5.0.0 |
| `CLIENT INFO` | `clientInfo` | `CLIENT INFO <见官方文档>` | O(1) | `S · —` | 6.2.0 |
| `CLIENT KILL` | `clientKill` | `CLIENT KILL ip:port \| [ID client-id] \| [TYPE NORMAL \| MASTER \| SLAVE \| REPLICA \| PUBSUB] \| [USER username] \| [ADDR ip:port] \| [LADDR ip:port] \| [SKIPME YES \| NO] \| [MAXAGE maxage] ...` | O(N) where N is the number of client connect… | `AS · —` | 2.4.0 |
| `CLIENT LIST` | `clientList` | `CLIENT LIST [TYPE NORMAL \| MASTER \| REPLICA \| PUBSUB] [ID client-id ...]` | O(N) where N is the number of client connect… | `AS · —` | 2.4.0 |
| `CLIENT NO-EVICT` | `clientNoEvict` | `CLIENT NO-EVICT ON \| OFF` | O(1) | `AS · —` | 7.0.0 |
| `CLIENT NO-TOUCH` | `clientNoTouch` | `CLIENT NO-TOUCH ON \| OFF` | O(1) | `S · —` | 7.2.0 |
| `CLIENT PAUSE` | `clientPause` | `CLIENT PAUSE timeout [WRITE \| ALL]` | O(1) | `AS · —` | 3.0.0 |
| `CLIENT REPLY` | `clientReply` | `CLIENT REPLY ON \| OFF \| SKIP` | O(1) | `S · —` | 3.2.0 |
| `CLIENT SETINFO` | `clientSetinfo` | `CLIENT SETINFO LIB-NAME libname \| LIB-VER libver` | O(1) | `S · —` | 7.2.0 |
| `CLIENT SETNAME` | `clientSetname` | `CLIENT SETNAME connection-name` | O(1) | `S · —` | 2.6.9 |
| `CLIENT TRACKING` | `clientTracking` | `CLIENT TRACKING ON \| OFF [REDIRECT client-id] [PREFIX prefix ...] BCAST OPTIN OPTOUT NOLOOP` | O(1) | `S · —` | 6.0.0 |
| `CLIENT TRACKINGINFO` | `clientTrackinginfo` | `CLIENT TRACKINGINFO <见官方文档>` | O(1) | `S · —` | 6.2.0 |
| `CLIENT UNBLOCK` | `clientUnblock` | `CLIENT UNBLOCK client-id [TIMEOUT \| ERROR]` | O(log N) where N is the number of client con… | `AS · —` | 5.0.0 |
| `CLIENT UNPAUSE` | `clientUnpause` | `CLIENT UNPAUSE <见官方文档>` | O(N) Where N is the number of paused clients | `AS · —` | 6.2.0 |
| `ECHO` | `echo` | `ECHO message` | O(1) | `— · —` | 1.0.0 |
| `HELLO` | `hello` | `HELLO [protover [AUTH username password] [SETNAME clientname]]` | O(1) | `S · —` | 6.0.0 |
| `PING` | `ping` | `PING [message]` | O(1) | `— · —` | 1.0.0 |
| `QUIT` | `quit` | `QUIT <见官方文档>` | O(1) | `S · —` | 1.0.0 |
| `RESET` | `reset` | `RESET <见官方文档>` | O(1) | `S · —` | 6.2.0 |
| `SELECT` | `select` | `SELECT index` | O(1) | `— · —` | 1.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ConnectionCommand {
    func auth(args: Array<String>): RedisValue
    func client(args: Array<String>): RedisValue
    func clientCaching(args: Array<String>): RedisValue
    func clientGetname(args: Array<String>): RedisValue
    func clientGetredir(args: Array<String>): RedisValue
    func clientHelp(args: Array<String>): RedisValue
    func clientId(args: Array<String>): RedisValue
    func clientInfo(args: Array<String>): RedisValue
    func clientKill(args: Array<String>): RedisValue
    func clientList(args: Array<String>): RedisValue
    func clientNoEvict(args: Array<String>): RedisValue
    func clientNoTouch(args: Array<String>): RedisValue
    func clientPause(args: Array<String>): RedisValue
    func clientReply(args: Array<String>): RedisValue
    func clientSetinfo(args: Array<String>): RedisValue
    func clientSetname(args: Array<String>): RedisValue
    func clientTracking(args: Array<String>): RedisValue
    func clientTrackinginfo(args: Array<String>): RedisValue
    func clientUnblock(args: Array<String>): RedisValue
    func clientUnpause(args: Array<String>): RedisValue
    func echo(args: Array<String>): RedisValue
    func hello(args: Array<String>): RedisValue
    func ping(args: Array<String>): RedisValue
    func quit(args: Array<String>): RedisValue
    func reset(args: Array<String>): RedisValue
    func select(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
