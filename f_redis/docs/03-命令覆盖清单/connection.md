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
    func auth(username!: ?String = None, password: String): Bool
    // 容器命令兜底：子命令均已具名方法
    func client(args: Array<String>): T  // 返回类型待核定
    func clientCaching(yes!: Bool = false, no!: Bool = false): T  // 返回类型待核定
    func clientGetname(): ?String
    func clientGetredir(): T  // 返回类型待核定
    func clientHelp(): T  // 返回类型待核定
    func clientId(): String
    func clientInfo(): T  // 返回类型待核定
    func clientKill(
        oldFormat!: ?String = None,
        idClientId!: ?Int64 = None,
        normal!: Bool = false,
        master!: Bool = false,
        slave!: Bool = false,
        replica!: Bool = false,
        pubsub!: Bool = false,
        username!: ?String = None,
        addr!: ?String = None,
        laddr!: ?String = None,
        yes!: Bool = false,
        no!: Bool = false,
        maxage!: ?Int64 = None
    ): T  // 返回类型待核定
    func clientList(
        normal!: Bool = false,
        master!: Bool = false,
        replica!: Bool = false,
        pubsub!: Bool = false,
        idClientIds!: Array<Int64> = []
    ): T  // 返回类型待核定
    func clientNoEvict(on!: Bool = false, off!: Bool = false): T  // 返回类型待核定
    func clientNoTouch(on!: Bool = false, off!: Bool = false): T  // 返回类型待核定
    func clientPause(timeout: Duration, write!: Bool = false, all!: Bool = false): T  // 返回类型待核定
    func clientReply(on!: Bool = false, off!: Bool = false, skip!: Bool = false): T  // 返回类型待核定
    func clientSetinfo(libname!: ?String = None, libver!: ?String = None): T  // 返回类型待核定
    func clientSetname(connectionName: String): T  // 返回类型待核定
    func clientTracking(
        on!: Bool = false,
        off!: Bool = false,
        redirectClientId!: ?Int64 = None,
        prefixs!: Array<String> = [],
        bcast!: Bool = false,
        optin!: Bool = false,
        optout!: Bool = false,
        noloop!: Bool = false
    ): T  // 返回类型待核定
    func clientTrackinginfo(): T  // 返回类型待核定
    func clientUnblock(clientId: Int64, timeout!: ?Duration = None, error!: Bool = false): T  // 返回类型待核定
    func clientUnpause(): T  // 返回类型待核定
    func echo(message: String): String
    func hello(
        protover!: ?Int64 = None,
        authUsername!: ?String = None,
        authPassword!: ?String = None,
        setnameClientname!: ?String = None
    ): T  // 返回类型待核定
    func ping(message!: ?String = None): String
    func quit(): T  // 返回类型待核定
    func reset(): Bool
    func select(index: Int64): Bool
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
