# 服务器（Server） · `ServerCommand`

实例管理命令：持久化（`BGSAVE`/`SAVE`/`BGREWRITEAOF`）、复制（`REPLICAOF`/`FAILOVER`）、配置（`CONFIG`）、ACL、`INFO`/`MONITOR`/`SLOWLOG` 等。多数命令无键、需管理员权限。

- Redis 命令组：`server`
- 返回类型：已定 **66** 条 / 待核定 **25** 条（`T`）
- 命令数：**91**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `ACL` | `acl` | `ACL <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 6.0.0 |
| `ACL CAT` | `aclCat` | `ACL CAT [category]` | O(1) since the categories and commands are a… | `S · —` | `ArrayList<String>` | 6.0.0 |
| `ACL DELUSER` | `aclDeluser` | `ACL DELUSER username ...` | O(1) amortized time considering the typical… | `AS · —` | `Int64` | 6.0.0 |
| `ACL DRYRUN` | `aclDryrun` | `ACL DRYRUN username command [arg ...]` | O(1) | `AS · —` | `String` | 7.0.0 |
| `ACL GENPASS` | `aclGenpass` | `ACL GENPASS [bits]` | O(1) | `S · —` | `String` | 6.0.0 |
| `ACL GETUSER` | `aclGetuser` | `ACL GETUSER username` | O(N) | `AS · —` | `?AclUser`（待核定） | 6.0.0 |
| `ACL HELP` | `aclHelp` | `ACL HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 6.0.0 |
| `ACL LIST` | `aclList` | `ACL LIST <见官方文档>` | O(N) | `AS · —` | `ArrayList<String>` | 6.0.0 |
| `ACL LOAD` | `aclLoad` | `ACL LOAD <见官方文档>` | O(N) | `AS · —` | `Bool` | 6.0.0 |
| `ACL LOG` | `aclLog` | `ACL LOG [count \| RESET]` | O(N) with N being the number of entries shown | `AS · —` | `ArrayList<HashMap<String, String>>`（待核定） | 6.0.0 |
| `ACL SAVE` | `aclSave` | `ACL SAVE <见官方文档>` | O(N) | `AS · —` | `Bool` | 6.0.0 |
| `ACL SETUSER` | `aclSetuser` | `ACL SETUSER username [rule ...]` | O(N) | `AS · —` | `Bool` | 6.0.0 |
| `ACL USERS` | `aclUsers` | `ACL USERS <见官方文档>` | O(N) | `AS · —` | `ArrayList<String>` | 6.0.0 |
| `ACL WHOAMI` | `aclWhoami` | `ACL WHOAMI <见官方文档>` | O(1) | `S · —` | `String` | 6.0.0 |
| `BACKUP` | `backup` | `BACKUP <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 8.10.0 |
| `BACKUP ABORT` | `backupAbort` | `BACKUP ABORT <见官方文档>` | O(1) | `AS · —` | `Bool` | 8.10.0 |
| `BACKUP CLEANUP` | `backupCleanup` | `BACKUP CLEANUP <见官方文档>` | O(1) | `AS · —` | `Bool` | 8.10.0 |
| `BACKUP HELP` | `backupHelp` | `BACKUP HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 8.10.0 |
| `BACKUP LIST` | `backupList` | `BACKUP LIST <见官方文档>` | O(1) | `A · —` | `T`（待核定） | 8.10.0 |
| `BACKUP SEAL` | `backupSeal` | `BACKUP SEAL <见官方文档>` | O(1) | `AS · —` | `Bool` | 8.10.0 |
| `BACKUP START` | `backupStart` | `BACKUP START <见官方文档>` | O(1) | `AS · —` | `Bool` | 8.10.0 |
| `BACKUP STATUS` | `backupStatus` | `BACKUP STATUS <见官方文档>` | O(1) | `A · —` | `T`（待核定） | 8.10.0 |
| `BGREWRITEAOF` | `bgrewriteaof` | `BGREWRITEAOF <见官方文档>` | O(1) | `AS · —` | `Bool` | 1.0.0 |
| `BGSAVE` | `bgsave` | `BGSAVE SCHEDULE` | O(1) | `AS · —` | `Bool` | 1.0.0 |
| `COMMAND` | `command` | `COMMAND <见官方文档>` | O(N) where N is the total number of Redis co… | `— · —` | `T`（待核定） | 2.8.13 |
| `COMMAND COUNT` | `commandCount` | `COMMAND COUNT <见官方文档>` | O(1) | `— · —` | `Int64` | 2.8.13 |
| `COMMAND DOCS` | `commandDocs` | `COMMAND DOCS [command-name ...]` | O(N) where N is the number of commands to lo… | `— · —` | `T`（待核定） | 7.0.0 |
| `COMMAND GETKEYS` | `commandGetkeys` | `COMMAND GETKEYS command [arg ...]` | O(N) where N is the number of arguments to t… | `— · —` | `ArrayList<String>` | 2.8.13 |
| `COMMAND GETKEYSANDFLAGS` | `commandGetkeysandflags` | `COMMAND GETKEYSANDFLAGS command [arg ...]` | O(N) where N is the number of arguments to t… | `— · —` | `T`（待核定） | 7.0.0 |
| `COMMAND HELP` | `commandHelp` | `COMMAND HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 5.0.0 |
| `COMMAND INFO` | `commandInfo` | `COMMAND INFO [command-name ...]` | O(N) where N is the number of commands to lo… | `— · —` | `T`（待核定） | 2.8.13 |
| `COMMAND LIST` | `commandList` | `COMMAND LIST [FILTERBY MODULE module-name \| ACLCAT category \| PATTERN pattern]` | O(N) where N is the total number of Redis co… | `— · —` | `ArrayList<String>` | 7.0.0 |
| `CONFIG` | `config` | `CONFIG <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 2.0.0 |
| `CONFIG GET` | `configGet` | `CONFIG GET parameter ...` | O(N) when N is the number of configuration p… | `AS · —` | `HashMap<String, String>` | 2.0.0 |
| `CONFIG HELP` | `configHelp` | `CONFIG HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 5.0.0 |
| `CONFIG RESETSTAT` | `configResetstat` | `CONFIG RESETSTAT <见官方文档>` | O(1) | `AS · —` | `Bool` | 2.0.0 |
| `CONFIG REWRITE` | `configRewrite` | `CONFIG REWRITE <见官方文档>` | O(1) | `AS · —` | `Bool` | 2.8.0 |
| `CONFIG SET` | `configSet` | `CONFIG SET parameter value ...` | O(N) when N is the number of configuration p… | `AS · —` | `Bool` | 2.0.0 |
| `DBSIZE` | `dbsize` | `DBSIZE <见官方文档>` | O(1) | `R · —` | `Int64` | 1.0.0 |
| `DEBUG` | `debug` | `DEBUG <见官方文档>` | Depends on subcommand. | `AS · —` | `T`（待核定） | 1.0.0 |
| `FAILOVER` | `failover` | `FAILOVER [TO host port FORCE] ABORT [TIMEOUT milliseconds]` | O(1) | `AS · —` | `Bool` | 6.2.0 |
| `FLUSHALL` | `flushall` | `FLUSHALL [ASYNC \| SYNC]` | O(N) where N is the total number of keys in… | `W · —` | `Bool` | 1.0.0 |
| `FLUSHDB` | `flushdb` | `FLUSHDB [ASYNC \| SYNC]` | O(N) where N is the number of keys in the se… | `W · —` | `Bool` | 1.0.0 |
| `HOTKEYS` | `hotkeys` | `HOTKEYS <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 8.6.0 |
| `HOTKEYS GET` | `hotkeysGet` | `HOTKEYS GET <见官方文档>` | O(K) where K is the number of hotkeys returned | `AS · —` | `ArrayList<(String, Int64)>` | 8.6.0 |
| `HOTKEYS HELP` | `hotkeysHelp` | `HOTKEYS HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 8.6.1 |
| `HOTKEYS RESET` | `hotkeysReset` | `HOTKEYS RESET <见官方文档>` | O(1) | `AS · —` | `Bool` | 8.6.0 |
| `HOTKEYS START` | `hotkeysStart` | `HOTKEYS START METRICS count CPU NET [COUNT k] [DURATION seconds] [SAMPLE ratio] [SLOTS count slot ...]` | O(1) | `AS · —` | `Bool` | 8.6.0 |
| `HOTKEYS STOP` | `hotkeysStop` | `HOTKEYS STOP <见官方文档>` | O(1) | `AS · —` | `Bool` | 8.6.0 |
| `INFO` | `info` | `INFO [section ...]` | O(1) | `— · —` | `String` | 1.0.0 |
| `LASTSAVE` | `lastsave` | `LASTSAVE <见官方文档>` | O(1) | `— · —` | `Int64` | 1.0.0 |
| `LATENCY` | `latency` | `LATENCY <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 2.8.13 |
| `LATENCY DOCTOR` | `latencyDoctor` | `LATENCY DOCTOR <见官方文档>` | O(1) | `AS · —` | `String` | 2.8.13 |
| `LATENCY GRAPH` | `latencyGraph` | `LATENCY GRAPH event` | O(1) | `AS · —` | `String` | 2.8.13 |
| `LATENCY HELP` | `latencyHelp` | `LATENCY HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 2.8.13 |
| `LATENCY HISTOGRAM` | `latencyHistogram` | `LATENCY HISTOGRAM [command ...]` | O(N) where N is the number of commands with… | `AS · —` | `T`（待核定） | 7.0.0 |
| `LATENCY HISTORY` | `latencyHistory` | `LATENCY HISTORY event` | O(1) | `AS · —` | `ArrayList<(Int64, Int64)>` | 2.8.13 |
| `LATENCY LATEST` | `latencyLatest` | `LATENCY LATEST <见官方文档>` | O(1) | `AS · —` | `ArrayList<LatencyEvent>`（待核定） | 2.8.13 |
| `LATENCY RESET` | `latencyReset` | `LATENCY RESET [event ...]` | O(1) | `AS · —` | `Int64` | 2.8.13 |
| `LOLWUT` | `lolwut` | `LOLWUT [VERSION version]` | — | `R · —` | `String` | 5.0.0 |
| `MEMORY` | `memory` | `MEMORY <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 4.0.0 |
| `MEMORY DOCTOR` | `memoryDoctor` | `MEMORY DOCTOR <见官方文档>` | O(1) | `— · —` | `String` | 4.0.0 |
| `MEMORY HELP` | `memoryHelp` | `MEMORY HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 4.0.0 |
| `MEMORY MALLOC-STATS` | `memoryMallocStats` | `MEMORY MALLOC-STATS <见官方文档>` | Depends on how much memory is allocated, cou… | `— · —` | `String` | 4.0.0 |
| `MEMORY PURGE` | `memoryPurge` | `MEMORY PURGE <见官方文档>` | Depends on how much memory is allocated, cou… | `— · —` | `Bool` | 4.0.0 |
| `MEMORY STATS` | `memoryStats` | `MEMORY STATS <见官方文档>` | O(1) | `— · —` | `HashMap<String, String>`（待核定） | 4.0.0 |
| `MEMORY USAGE` | `memoryUsage` | `MEMORY USAGE key [SAMPLES count]` | O(N) where N is the number of samples | `R · 2` | `Int64` | 4.0.0 |
| `MODULE` | `module` | `MODULE <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 4.0.0 |
| `MODULE HELP` | `moduleHelp` | `MODULE HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 5.0.0 |
| `MODULE LIST` | `moduleList` | `MODULE LIST <见官方文档>` | O(N) where N is the number of loaded modules | `AS · —` | `ArrayList<HashMap<String, String>>`（待核定） | 4.0.0 |
| `MODULE LOAD` | `moduleLoad` | `MODULE LOAD path [arg ...]` | O(1) | `AS · —` | `Bool` | 4.0.0 |
| `MODULE LOADEX` | `moduleLoadex` | `MODULE LOADEX path [CONFIG name value ...] [ARGS args ...]` | O(1) | `AS · —` | `Bool` | 7.0.0 |
| `MODULE UNLOAD` | `moduleUnload` | `MODULE UNLOAD name` | O(1) | `AS · —` | `Bool` | 4.0.0 |
| `MONITOR` | `monitor` | `MONITOR <见官方文档>` | — | `AS · —` | `Bool` | 1.0.0 |
| `PSYNC` | `psync` | `PSYNC replicationid offset` | — | `AS · —` | `String` | 2.8.0 |
| `REPLCONF` | `replconf` | `REPLCONF <见官方文档>` | O(1) | `AS · —` | `String`（待核定） | 3.0.0 |
| `REPLICAOF` | `replicaof` | `REPLICAOF host port \| NO ONE` | O(1) | `AS · —` | `Bool` | 5.0.0 |
| `RESTORE-ASKING` | `restoreAsking` | `RESTORE-ASKING key ttl serialized-value REPLACE ABSTTL [IDLETIME seconds] [FREQ frequency]` | O(1) to create the new key and additional O(… | `W · 1` | `Bool` | 3.0.0 |
| `ROLE` | `role` | `ROLE <见官方文档>` | O(1) | `S · —` | `T`（待核定） | 2.8.12 |
| `SAVE` | `save` | `SAVE <见官方文档>` | O(N) where N is the total number of keys in… | `AS · —` | `Bool` | 1.0.0 |
| `SHUTDOWN` | `shutdown` | `SHUTDOWN [NOSAVE \| SAVE] NOW FORCE ABORT` | O(N) when saving, where N is the total numbe… | `AS · —` | `Bool` | 1.0.0 |
| `SLAVEOF` | `slaveof` | `SLAVEOF host port \| NO ONE` | O(1) | `AS · —` | `Bool` | 1.0.0 |
| `SLOWLOG` | `slowlog` | `SLOWLOG <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 2.2.12 |
| `SLOWLOG GET` | `slowlogGet` | `SLOWLOG GET [count]` | O(N) where N is the number of entries returned | `A · —` | `ArrayList<SlowlogEntry>`（待核定） | 2.2.12 |
| `SLOWLOG HELP` | `slowlogHelp` | `SLOWLOG HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 6.2.0 |
| `SLOWLOG LEN` | `slowlogLen` | `SLOWLOG LEN <见官方文档>` | O(1) | `A · —` | `Int64` | 2.2.12 |
| `SLOWLOG RESET` | `slowlogReset` | `SLOWLOG RESET <见官方文档>` | O(N) where N is the number of entries in the… | `A · —` | `Bool` | 2.2.12 |
| `SWAPDB` | `swapdb` | `SWAPDB index1 index2` | O(N) where N is the count of clients watchin… | `W · —` | `Bool` | 4.0.0 |
| `SYNC` | `sync` | `SYNC <见官方文档>` | — | `AS · —` | `T`（待核定） | 1.0.0 |
| `TIME` | `time` | `TIME <见官方文档>` | O(1) | `— · —` | `(Int64, Int64)` | 2.6.0 |
| `TRIMSLOTS` | `trimslots` | `TRIMSLOTS RANGES numranges startslot endslot ...` | O(N) where N is the total number of keys in… | `W · —` | `Bool` | 8.4.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ServerCommand {
    // 容器命令兜底：子命令均已具名方法
    func acl(args: Array<String>): T  // 返回类型待核定
    func aclCat(category!: ?String = None): ArrayList<String>
    func aclDeluser(usernames: Array<String>): Int64
    func aclDryrun(username: String, command: String, args!: Array<String> = []): String
    func aclGenpass(bits!: ?Int64 = None): String
    func aclGetuser(username: String): ?AclUser  // 返回类型待核定
    func aclHelp(): ArrayList<String>
    func aclList(): ArrayList<String>
    func aclLoad(): Bool
    func aclLog(count!: ?Int64 = None, reset!: Bool = false): ArrayList<HashMap<String, String>>  // 返回类型待核定
    func aclSave(): Bool
    func aclSetuser(username: String, rules!: Array<String> = []): Bool
    func aclUsers(): ArrayList<String>
    func aclWhoami(): String
    // 容器命令兜底：子命令均已具名方法
    func backup(args: Array<String>): T  // 返回类型待核定
    func backupAbort(): Bool
    func backupCleanup(): Bool
    func backupHelp(): ArrayList<String>
    func backupList(): T  // 返回类型待核定
    func backupSeal(): Bool
    func backupStart(): Bool
    func backupStatus(): T  // 返回类型待核定
    func bgrewriteaof(): Bool
    func bgsave(schedule!: Bool = false): Bool
    // 容器命令兜底：子命令均已具名方法
    func command(args: Array<String>): T  // 返回类型待核定
    func commandCount(): Int64
    func commandDocs(commandNames!: Array<String> = []): T  // 返回类型待核定
    func commandGetkeys(command: String, args!: Array<String> = []): ArrayList<String>
    func commandGetkeysandflags(command: String, args!: Array<String> = []): T  // 返回类型待核定
    func commandHelp(): ArrayList<String>
    func commandInfo(commandNames!: Array<String> = []): T  // 返回类型待核定
    func commandList(
        moduleName!: ?String = None,
        aclcatCategory!: ?String = None,
        pattern!: ?String = None
    ): ArrayList<String>
    // 容器命令兜底：子命令均已具名方法
    func config(args: Array<String>): T  // 返回类型待核定
    func configGet(parameters: Array<String>): HashMap<String, String>
    func configHelp(): ArrayList<String>
    func configResetstat(): Bool
    func configRewrite(): Bool
    func configSet(parameters: Array<(String, String)>): Bool
    func dbsize(): Int64
    // 容器命令兜底：子命令均已具名方法
    func debug(args: Array<String>): T  // 返回类型待核定
    func failover(
        toHost!: ?String = None,
        toPort!: ?Int64 = None,
        toForce!: Bool = false,
        abort!: Bool = false,
        timeoutMilliseconds!: ?Int64 = None
    ): Bool
    func flushall(async!: Bool = false, sync!: Bool = false): Bool
    func flushdb(async!: Bool = false, sync!: Bool = false): Bool
    // 容器命令兜底：子命令均已具名方法
    func hotkeys(args: Array<String>): T  // 返回类型待核定
    func hotkeysGet(): ArrayList<(String, Int64)>
    func hotkeysHelp(): ArrayList<String>
    func hotkeysReset(): Bool
    func hotkeysStart(
        metricsCount: Int64,
        metricsCpu!: Bool = false,
        metricsNet!: Bool = false,
        countK!: ?Int64 = None,
        durationSeconds!: ?Int64 = None,
        sampleRatio!: ?Int64 = None,
        slotsSlots!: Array<Int64> = []
    ): Bool
    func hotkeysStop(): Bool
    func info(sections!: Array<String> = []): String
    func lastsave(): Int64
    // 容器命令兜底：子命令均已具名方法
    func latency(args: Array<String>): T  // 返回类型待核定
    func latencyDoctor(): String
    func latencyGraph(event: String): String
    func latencyHelp(): ArrayList<String>
    func latencyHistogram(commands!: Array<String> = []): T  // 返回类型待核定
    func latencyHistory(event: String): ArrayList<(Int64, Int64)>
    func latencyLatest(): ArrayList<LatencyEvent>  // 返回类型待核定
    func latencyReset(events!: Array<String> = []): Int64
    func lolwut(version!: ?Int64 = None): String
    // 容器命令兜底：子命令均已具名方法
    func memory(args: Array<String>): T  // 返回类型待核定
    func memoryDoctor(): String
    func memoryHelp(): ArrayList<String>
    func memoryMallocStats(): String
    func memoryPurge(): Bool
    func memoryStats(): HashMap<String, String>  // 返回类型待核定
    func memoryUsage(key: String, samplesCount!: ?Int64 = None): Int64
    // 容器命令兜底：子命令均已具名方法
    func module(args: Array<String>): T  // 返回类型待核定
    func moduleHelp(): ArrayList<String>
    func moduleList(): ArrayList<HashMap<String, String>>  // 返回类型待核定
    func moduleLoad(path: String, args!: Array<String> = []): Bool
    func moduleLoadex(path: String, names!: Array<(String, String)> = [], args!: Array<String> = []): Bool
    func moduleUnload(name: String): Bool
    func monitor(): Bool
    func psync(replicationid: String, offset: Int64): String
    func replconf(): String  // 返回类型待核定
    func replicaof(
        host!: ?String = None,
        port!: ?Int64 = None,
        no!: Bool = false,
        one!: Bool = false
    ): Bool
    func restoreAsking(
        key: String,
        ttl: Int64,
        serializedValue: String,
        replace!: Bool = false,
        absttl!: Bool = false,
        idletimeSeconds!: ?Int64 = None,
        frequency!: ?Int64 = None
    ): Bool
    func role(): T  // 返回类型待核定
    func save(): Bool
    func shutdown(
        nosave!: Bool = false,
        save!: Bool = false,
        now!: Bool = false,
        force!: Bool = false,
        abort!: Bool = false
    ): Bool
    func slaveof(
        host!: ?String = None,
        port!: ?Int64 = None,
        no!: Bool = false,
        one!: Bool = false
    ): Bool
    // 容器命令兜底：子命令均已具名方法
    func slowlog(args: Array<String>): T  // 返回类型待核定
    func slowlogGet(count!: ?Int64 = None): ArrayList<SlowlogEntry>  // 返回类型待核定
    func slowlogHelp(): ArrayList<String>
    func slowlogLen(): Int64
    func slowlogReset(): Bool
    func swapdb(index1: Int64, index2: Int64): Bool
    func sync(): T  // 返回类型待核定
    func time(): (Int64, Int64)
    func trimslots(ranges: Array<(Int64, Int64)>): Bool
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
