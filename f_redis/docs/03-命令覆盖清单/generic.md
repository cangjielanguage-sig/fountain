# 通用（Generic） · `GenericCommand`

与类型无关的键命令：`DEL`/`EXISTS`/`EXPIRE` 家族、`TYPE`、`OBJECT`、`SCAN`/`RANDOMKEY`、`COPY`/`MOVE`/`RENAME`/`MIGRATE`、`DUMP`/`RESTORE`/`TOUCH`/`UNLINK`、8.x 的 `BLESS` 系列。

- Redis 命令组：`generic`
- 返回类型：已定 **35** 条 / 待核定 **4** 条（`T`）
- 命令数：**39**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `BLESS` ★ | `bless` | `BLESS <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 8.12.0 |
| `BLESS CLEAR` ★ | `blessClear` | `BLESS CLEAR key NO-EVICT` | O(1) | `W · 2` | `Bool` | 8.12.0 |
| `BLESS GET` ★ | `blessGet` | `BLESS GET key` | O(1) | `— · 2` | `String` | 8.12.0 |
| `BLESS SCAN` ★ | `blessScan` | `BLESS SCAN cursor NO-EVICT [COUNT count]` | O(1) for every call | `— · —` | `(Int64, ArrayList<String>)` | 8.12.0 |
| `BLESS SET` ★ | `blessSet` | `BLESS SET key NO-EVICT` | O(1) | `W · 2` | `Bool` | 8.12.0 |
| `COPY` | `copy` | `COPY source destination [DB destination-db] REPLACE` | O(N) worst case for collections, where N is… | `W · 1,2` | `Bool` | 6.2.0 |
| `DEL` | `del` | `DEL key ...` | O(N) where N is the number of keys that will… | `W · 1..N` | `Int64` | 1.0.0 |
| `DUMP` | `dump` | `DUMP key` | O(1) to access the key and additional O(N*M)… | `R · 1` | `String` | 2.6.0 |
| `EXISTS` | `exists` | `EXISTS key ...` | O(N) where N is the number of keys to check | `R · 1..N` | `Int64` | 1.0.0 |
| `EXPIRE` | `expire` | `EXPIRE key seconds [NX \| XX \| GT \| LT]` | O(1) | `W · 1` | `Bool` | 1.0.0 |
| `EXPIREAT` | `expireat` | `EXPIREAT key unix-time-seconds [NX \| XX \| GT \| LT]` | O(1) | `W · 1` | `Bool` | 1.2.0 |
| `EXPIRETIME` | `expiretime` | `EXPIRETIME key` | O(1) | `R · 1` | `Int64` | 7.0.0 |
| `KEYS` | `keys` | `KEYS pattern` | O(N) with N being the number of keys in the… | `R · —` | `ArrayList<String>` | 1.0.0 |
| `MIGRATE` | `migrate` | `MIGRATE host port key \| empty-string destination-db timeout COPY REPLACE [AUTH password \| AUTH2 username password] [KEYS key ...]` | This command actually executes a DUMP+DEL in… | `W · 3,kw:KEYS,(incomplete)` | `Bool` | 2.6.0 |
| `MOVE` | `move` | `MOVE key db` | O(1) | `W · 1` | `Bool` | 1.0.0 |
| `OBJECT` | `object` | `OBJECT <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 2.2.3 |
| `OBJECT ENCODING` | `objectEncoding` | `OBJECT ENCODING key` | O(1) | `R · 2` | `?String` | 2.2.3 |
| `OBJECT FREQ` | `objectFreq` | `OBJECT FREQ key` | O(1) | `R · 2` | `Int64` | 4.0.0 |
| `OBJECT HELP` | `objectHelp` | `OBJECT HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 6.2.0 |
| `OBJECT IDLETIME` | `objectIdletime` | `OBJECT IDLETIME key` | O(1) | `R · 2` | `Int64` | 2.2.3 |
| `OBJECT REFCOUNT` | `objectRefcount` | `OBJECT REFCOUNT key` | O(1) | `R · 2` | `Int64` | 2.2.3 |
| `PERSIST` | `persist` | `PERSIST key` | O(1) | `W · 1` | `Bool` | 2.2.0 |
| `PEXPIRE` | `pexpire` | `PEXPIRE key milliseconds [NX \| XX \| GT \| LT]` | O(1) | `W · 1` | `Bool` | 2.6.0 |
| `PEXPIREAT` | `pexpireat` | `PEXPIREAT key unix-time-milliseconds [NX \| XX \| GT \| LT]` | O(1) | `W · 1` | `Bool` | 2.6.0 |
| `PEXPIRETIME` | `pexpiretime` | `PEXPIRETIME key` | O(1) | `R · 1` | `Int64` | 7.0.0 |
| `PTTL` | `pttl` | `PTTL key` | O(1) | `R · 1` | `Int64` | 2.6.0 |
| `RANDOMKEY` | `randomkey` | `RANDOMKEY <见官方文档>` | O(1) | `R · —` | `?String` | 1.0.0 |
| `RENAME` | `rename` | `RENAME key newkey` | O(1) | `W · 1,2` | `Bool` | 1.0.0 |
| `RENAMENX` | `renamenx` | `RENAMENX key newkey` | O(1) | `W · 1,2` | `Bool` | 1.0.0 |
| `RESTORE` | `restore` | `RESTORE key ttl serialized-value REPLACE ABSTTL [IDLETIME seconds] [FREQ frequency]` | O(1) to create the new key and additional O(… | `W · 1` | `Bool` | 2.6.0 |
| `SCAN` | `scan` | `SCAN cursor [MATCH pattern] [COUNT count] [TYPE type]` | O(1) for every call | `R · —` | `(Int64, ArrayList<String>)` | 2.8.0 |
| `SORT` | `sort` | `SORT key [BY pattern] [LIMIT offset count] [GET pattern ...] [ASC \| DESC] ALPHA [STORE destination]` | O(N+M*log(M) ) where N is the number of elem… | `W · 1,?` | `ArrayList<String>`（待核定） | 1.0.0 |
| `SORT_RO` | `sortRo` | `SORT_RO key [BY pattern] [LIMIT offset count] [GET pattern ...] [ASC \| DESC] ALPHA` | O(N+M*log(M) ) where N is the number of elem… | `R · 1,?` | `ArrayList<String>`（待核定） | 7.0.0 |
| `TOUCH` | `touch` | `TOUCH key ...` | O(N) where N is the number of keys that will… | `R · 1..N` | `Int64` | 3.2.1 |
| `TTL` | `ttl` | `TTL key` | O(1) | `R · 1` | `Int64` | 1.0.0 |
| `TYPE` | `typeCmd` | `TYPE key` | O(1) | `R · 1` | `String` | 1.0.0 |
| `UNLINK` | `unlink` | `UNLINK key ...` | O(1) for each key removed regardless of its… | `W · 1..N` | `Int64` | 4.0.0 |
| `WAIT` | `wait` | `WAIT numreplicas timeout` | O(1) | `B · —` | `Int64` | 3.0.0 |
| `WAITAOF` | `waitaof` | `WAITAOF numlocal numreplicas timeout` | O(1) | `B · —` | `ArrayList<Int64>` | 7.2.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface GenericCommand {
    // 容器命令兜底：子命令均已具名方法
    func bless(args: Array<String>): T  // 返回类型待核定
    func blessClear(key: String, noEvict!: Bool = false): Bool
    func blessGet(key: String): String
    func blessScan(cursor: Int64, noEvict!: Bool = false, count!: ?Int64 = None): (Int64, ArrayList<String>)
    func blessSet(key: String, noEvict!: Bool = false): Bool
    func copy(
        source: String,
        destination: String,
        dbDestinationDb!: ?Int64 = None,
        replace!: Bool = false
    ): Bool
    func del(keys: Array<String>): Int64
    func dump(key: String): String
    func exists(keys: Array<String>): Int64
    func expire(
        key: String,
        seconds: Int64,
        nx!: Bool = false,
        xx!: Bool = false,
        gt!: Bool = false,
        lt!: Bool = false
    ): Bool
    func expireat(
        key: String,
        unixTimeSeconds: Int64,
        nx!: Bool = false,
        xx!: Bool = false,
        gt!: Bool = false,
        lt!: Bool = false
    ): Bool
    func expiretime(key: String): Int64
    func keys(pattern: String): ArrayList<String>
    func migrate(
        host: String,
        port: Int64,
        key!: ?String = None,
        emptyString!: Bool = false,
        destinationDb: Int64,
        timeout: Duration,
        copy!: Bool = false,
        replace!: Bool = false,
        auth!: ?String = None,
        auth2Username!: ?String = None,
        auth2Password!: ?String = None,
        keys!: Array<String> = []
    ): Bool
    func move(key: String, db: Int64): Bool
    // 容器命令兜底：子命令均已具名方法
    func object(args: Array<String>): T  // 返回类型待核定
    func objectEncoding(key: String): ?String
    func objectFreq(key: String): Int64
    func objectHelp(): ArrayList<String>
    func objectIdletime(key: String): Int64
    func objectRefcount(key: String): Int64
    func persist(key: String): Bool
    func pexpire(
        key: String,
        milliseconds: Int64,
        nx!: Bool = false,
        xx!: Bool = false,
        gt!: Bool = false,
        lt!: Bool = false
    ): Bool
    func pexpireat(
        key: String,
        unixTimeMilliseconds: Int64,
        nx!: Bool = false,
        xx!: Bool = false,
        gt!: Bool = false,
        lt!: Bool = false
    ): Bool
    func pexpiretime(key: String): Int64
    func pttl(key: String): Int64
    func randomkey(): ?String
    func rename(key: String, newkey: String): Bool
    func renamenx(key: String, newkey: String): Bool
    func restore(
        key: String,
        ttl: Int64,
        serializedValue: String,
        replace!: Bool = false,
        absttl!: Bool = false,
        idletimeSeconds!: ?Int64 = None,
        frequency!: ?Int64 = None
    ): Bool
    func scan(
        cursor: Int64,
        matchCmdPattern!: ?String = None,
        count!: ?Int64 = None,
        typeCmd!: ?String = None
    ): (Int64, ArrayList<String>)
    func sort(
        key: String,
        byPattern!: ?String = None,
        limitOffset!: ?Int64 = None,
        limitCount!: ?Int64 = None,
        getPatterns!: Array<String> = [],
        asc!: Bool = false,
        desc!: Bool = false,
        alphaSorting!: Bool = false,
        storeDestination!: ?String = None
    ): ArrayList<String>  // 返回类型待核定
    func sortRo(
        key: String,
        byPattern!: ?String = None,
        limitOffset!: ?Int64 = None,
        limitCount!: ?Int64 = None,
        getPatterns!: Array<String> = [],
        asc!: Bool = false,
        desc!: Bool = false,
        alphaSorting!: Bool = false
    ): ArrayList<String>  // 返回类型待核定
    func touch(keys: Array<String>): Int64
    func ttl(key: String): Int64
    func typeCmd(key: String): String
    func unlink(keys: Array<String>): Int64
    func wait(numreplicas: Int64, timeout: Duration): Int64
    func waitaof(numlocal: Int64, numreplicas: Int64, timeout: Duration): ArrayList<Int64>
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
