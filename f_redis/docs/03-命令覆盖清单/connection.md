# 连接（Connection） · `ConnectionCommand`

连接级命令：认证（`AUTH`/`HELLO`）、选择库（`SELECT`）、客户端管理（`CLIENT` 子命令）、复位（`RESET`）、协议协商。

- Redis 命令组：`connection`
- 返回类型：已定 **7** 条 / 待核定 **19** 条（`T`）
- 命令数：**26**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `AUTH` | `auth` | `AUTH [username] password` | O(N) where N is the number of passwords defi… | `S · —` | `Bool` | 1.0.0 |
| `CLIENT` | `client` | `CLIENT <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 2.4.0 |
| `CLIENT CACHING` | `clientCaching` | `CLIENT CACHING YES \| NO` | O(1) | `S · —` | `T`（待核定） | 6.0.0 |
| `CLIENT GETNAME` | `clientGetname` | `CLIENT GETNAME <见官方文档>` | O(1) | `S · —` | `?String` | 2.6.9 |
| `CLIENT GETREDIR` | `clientGetredir` | `CLIENT GETREDIR <见官方文档>` | O(1) | `S · —` | `T`（待核定） | 6.0.0 |
| `CLIENT HELP` | `clientHelp` | `CLIENT HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 5.0.0 |
| `CLIENT ID` | `clientId` | `CLIENT ID <见官方文档>` | O(1) | `S · —` | `String` | 5.0.0 |
| `CLIENT INFO` | `clientInfo` | `CLIENT INFO <见官方文档>` | O(1) | `S · —` | `T`（待核定） | 6.2.0 |
| `CLIENT KILL` | `clientKill` | `CLIENT KILL ip:port \| [ID client-id] \| [TYPE NORMAL \| MASTER \| SLAVE \| REPLICA \| PUBSUB] \| [USER username] \| [ADDR ip:port] \| [LADDR ip:port] \| [SKIPME YES \| NO] \| [MAXAGE maxage] ...` | O(N) where N is the number of client connect… | `AS · —` | `T`（待核定） | 2.4.0 |
| `CLIENT LIST` | `clientList` | `CLIENT LIST [TYPE NORMAL \| MASTER \| REPLICA \| PUBSUB] [ID client-id ...]` | O(N) where N is the number of client connect… | `AS · —` | `T`（待核定） | 2.4.0 |
| `CLIENT NO-EVICT` | `clientNoEvict` | `CLIENT NO-EVICT ON \| OFF` | O(1) | `AS · —` | `T`（待核定） | 7.0.0 |
| `CLIENT NO-TOUCH` | `clientNoTouch` | `CLIENT NO-TOUCH ON \| OFF` | O(1) | `S · —` | `T`（待核定） | 7.2.0 |
| `CLIENT PAUSE` | `clientPause` | `CLIENT PAUSE timeout [WRITE \| ALL]` | O(1) | `AS · —` | `T`（待核定） | 3.0.0 |
| `CLIENT REPLY` | `clientReply` | `CLIENT REPLY ON \| OFF \| SKIP` | O(1) | `S · —` | `T`（待核定） | 3.2.0 |
| `CLIENT SETINFO` | `clientSetinfo` | `CLIENT SETINFO LIB-NAME libname \| LIB-VER libver` | O(1) | `S · —` | `T`（待核定） | 7.2.0 |
| `CLIENT SETNAME` | `clientSetname` | `CLIENT SETNAME connection-name` | O(1) | `S · —` | `T`（待核定） | 2.6.9 |
| `CLIENT TRACKING` | `clientTracking` | `CLIENT TRACKING ON \| OFF [REDIRECT client-id] [PREFIX prefix ...] BCAST OPTIN OPTOUT NOLOOP` | O(1) | `S · —` | `T`（待核定） | 6.0.0 |
| `CLIENT TRACKINGINFO` | `clientTrackinginfo` | `CLIENT TRACKINGINFO <见官方文档>` | O(1) | `S · —` | `T`（待核定） | 6.2.0 |
| `CLIENT UNBLOCK` | `clientUnblock` | `CLIENT UNBLOCK client-id [TIMEOUT \| ERROR]` | O(log N) where N is the number of client con… | `AS · —` | `T`（待核定） | 5.0.0 |
| `CLIENT UNPAUSE` | `clientUnpause` | `CLIENT UNPAUSE <见官方文档>` | O(N) Where N is the number of paused clients | `AS · —` | `T`（待核定） | 6.2.0 |
| `ECHO` | `echo` | `ECHO message` | O(1) | `— · —` | `String` | 1.0.0 |
| `HELLO` | `hello` | `HELLO [protover [AUTH username password] [SETNAME clientname]]` | O(1) | `S · —` | `T`（待核定） | 6.0.0 |
| `PING` | `ping` | `PING [message]` | O(1) | `— · —` | `String` | 1.0.0 |
| `QUIT` | `quit` | `QUIT <见官方文档>` | O(1) | `S · —` | `T`（待核定） | 1.0.0 |
| `RESET` | `reset` | `RESET <见官方文档>` | O(1) | `S · —` | `Bool` | 6.2.0 |
| `SELECT` | `select` | `SELECT index` | O(1) | `— · —` | `Bool` | 1.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ConnectionCommand {
    func auth(args: Array<String>): Bool
    func client(args: Array<String>): T  // 返回类型待核定
    func clientCaching(args: Array<String>): T  // 返回类型待核定
    func clientGetname(args: Array<String>): ?String
    func clientGetredir(args: Array<String>): T  // 返回类型待核定
    func clientHelp(args: Array<String>): T  // 返回类型待核定
    func clientId(args: Array<String>): String
    func clientInfo(args: Array<String>): T  // 返回类型待核定
    func clientKill(args: Array<String>): T  // 返回类型待核定
    func clientList(args: Array<String>): T  // 返回类型待核定
    func clientNoEvict(args: Array<String>): T  // 返回类型待核定
    func clientNoTouch(args: Array<String>): T  // 返回类型待核定
    func clientPause(args: Array<String>): T  // 返回类型待核定
    func clientReply(args: Array<String>): T  // 返回类型待核定
    func clientSetinfo(args: Array<String>): T  // 返回类型待核定
    func clientSetname(args: Array<String>): T  // 返回类型待核定
    func clientTracking(args: Array<String>): T  // 返回类型待核定
    func clientTrackinginfo(args: Array<String>): T  // 返回类型待核定
    func clientUnblock(args: Array<String>): T  // 返回类型待核定
    func clientUnpause(args: Array<String>): T  // 返回类型待核定
    func echo(args: Array<String>): String
    func hello(args: Array<String>): T  // 返回类型待核定
    func ping(args: Array<String>): String
    func quit(args: Array<String>): T  // 返回类型待核定
    func reset(args: Array<String>): Bool
    func select(args: Array<String>): Bool
}
```

> 骨架统一用 `args: Array<String>` 形态保证 555 条覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
