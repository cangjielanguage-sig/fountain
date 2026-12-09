# 服务器（Server） · `ServerCommand`

实例管理命令：持久化（`BGSAVE`/`SAVE`/`BGREWRITEAOF`）、复制（`REPLICAOF`/`FAILOVER`）、配置（`CONFIG`）、ACL、`INFO`/`MONITOR`/`SLOWLOG` 等。多数命令无键、需管理员权限。

- Redis 命令组：`server`
- 返回类型：已定 **10** 条 / 待核定 **81** 条（`T`）
- 命令数：**91**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `ACL` | `acl` | `ACL <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 6.0.0 |
| `ACL CAT` | `aclCat` | `ACL CAT [category]` | O(1) since the categories and commands are a… | `S · —` | `T`（待核定） | 6.0.0 |
| `ACL DELUSER` | `aclDeluser` | `ACL DELUSER username ...` | O(1) amortized time considering the typical… | `AS · —` | `T`（待核定） | 6.0.0 |
| `ACL DRYRUN` | `aclDryrun` | `ACL DRYRUN username command [arg ...]` | O(1) | `AS · —` | `T`（待核定） | 7.0.0 |
| `ACL GENPASS` | `aclGenpass` | `ACL GENPASS [bits]` | O(1) | `S · —` | `T`（待核定） | 6.0.0 |
| `ACL GETUSER` | `aclGetuser` | `ACL GETUSER username` | O(N) | `AS · —` | `T`（待核定） | 6.0.0 |
| `ACL HELP` | `aclHelp` | `ACL HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 6.0.0 |
| `ACL LIST` | `aclList` | `ACL LIST <见官方文档>` | O(N) | `AS · —` | `T`（待核定） | 6.0.0 |
| `ACL LOAD` | `aclLoad` | `ACL LOAD <见官方文档>` | O(N) | `AS · —` | `T`（待核定） | 6.0.0 |
| `ACL LOG` | `aclLog` | `ACL LOG [count \| RESET]` | O(N) with N being the number of entries shown | `AS · —` | `T`（待核定） | 6.0.0 |
| `ACL SAVE` | `aclSave` | `ACL SAVE <见官方文档>` | O(N) | `AS · —` | `T`（待核定） | 6.0.0 |
| `ACL SETUSER` | `aclSetuser` | `ACL SETUSER username [rule ...]` | O(N) | `AS · —` | `T`（待核定） | 6.0.0 |
| `ACL USERS` | `aclUsers` | `ACL USERS <见官方文档>` | O(N) | `AS · —` | `T`（待核定） | 6.0.0 |
| `ACL WHOAMI` | `aclWhoami` | `ACL WHOAMI <见官方文档>` | O(1) | `S · —` | `String` | 6.0.0 |
| `BACKUP` | `backup` | `BACKUP <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 8.10.0 |
| `BACKUP ABORT` | `backupAbort` | `BACKUP ABORT <见官方文档>` | O(1) | `AS · —` | `T`（待核定） | 8.10.0 |
| `BACKUP CLEANUP` | `backupCleanup` | `BACKUP CLEANUP <见官方文档>` | O(1) | `AS · —` | `T`（待核定） | 8.10.0 |
| `BACKUP HELP` | `backupHelp` | `BACKUP HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 8.10.0 |
| `BACKUP LIST` | `backupList` | `BACKUP LIST <见官方文档>` | O(1) | `A · —` | `T`（待核定） | 8.10.0 |
| `BACKUP SEAL` | `backupSeal` | `BACKUP SEAL <见官方文档>` | O(1) | `AS · —` | `T`（待核定） | 8.10.0 |
| `BACKUP START` | `backupStart` | `BACKUP START <见官方文档>` | O(1) | `AS · —` | `T`（待核定） | 8.10.0 |
| `BACKUP STATUS` | `backupStatus` | `BACKUP STATUS <见官方文档>` | O(1) | `A · —` | `T`（待核定） | 8.10.0 |
| `BGREWRITEAOF` | `bgrewriteaof` | `BGREWRITEAOF <见官方文档>` | O(1) | `AS · —` | `T`（待核定） | 1.0.0 |
| `BGSAVE` | `bgsave` | `BGSAVE SCHEDULE` | O(1) | `AS · —` | `T`（待核定） | 1.0.0 |
| `COMMAND` | `command` | `COMMAND <见官方文档>` | O(N) where N is the total number of Redis co… | `— · —` | `T`（待核定） | 2.8.13 |
| `COMMAND COUNT` | `commandCount` | `COMMAND COUNT <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 2.8.13 |
| `COMMAND DOCS` | `commandDocs` | `COMMAND DOCS [command-name ...]` | O(N) where N is the number of commands to lo… | `— · —` | `T`（待核定） | 7.0.0 |
| `COMMAND GETKEYS` | `commandGetkeys` | `COMMAND GETKEYS command [arg ...]` | O(N) where N is the number of arguments to t… | `— · —` | `T`（待核定） | 2.8.13 |
| `COMMAND GETKEYSANDFLAGS` | `commandGetkeysandflags` | `COMMAND GETKEYSANDFLAGS command [arg ...]` | O(N) where N is the number of arguments to t… | `— · —` | `T`（待核定） | 7.0.0 |
| `COMMAND HELP` | `commandHelp` | `COMMAND HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 5.0.0 |
| `COMMAND INFO` | `commandInfo` | `COMMAND INFO [command-name ...]` | O(N) where N is the number of commands to lo… | `— · —` | `T`（待核定） | 2.8.13 |
| `COMMAND LIST` | `commandList` | `COMMAND LIST [FILTERBY MODULE module-name \| ACLCAT category \| PATTERN pattern]` | O(N) where N is the total number of Redis co… | `— · —` | `T`（待核定） | 7.0.0 |
| `CONFIG` | `config` | `CONFIG <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 2.0.0 |
| `CONFIG GET` | `configGet` | `CONFIG GET parameter ...` | O(N) when N is the number of configuration p… | `AS · —` | `HashMap<String, String>` | 2.0.0 |
| `CONFIG HELP` | `configHelp` | `CONFIG HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 5.0.0 |
| `CONFIG RESETSTAT` | `configResetstat` | `CONFIG RESETSTAT <见官方文档>` | O(1) | `AS · —` | `T`（待核定） | 2.0.0 |
| `CONFIG REWRITE` | `configRewrite` | `CONFIG REWRITE <见官方文档>` | O(1) | `AS · —` | `T`（待核定） | 2.8.0 |
| `CONFIG SET` | `configSet` | `CONFIG SET parameter value ...` | O(N) when N is the number of configuration p… | `AS · —` | `T`（待核定） | 2.0.0 |
| `DBSIZE` | `dbsize` | `DBSIZE <见官方文档>` | O(1) | `R · —` | `Int64` | 1.0.0 |
| `DEBUG` | `debug` | `DEBUG <见官方文档>` | Depends on subcommand. | `AS · —` | `T`（待核定） | 1.0.0 |
| `FAILOVER` | `failover` | `FAILOVER [TO host port FORCE] ABORT [TIMEOUT milliseconds]` | O(1) | `AS · —` | `T`（待核定） | 6.2.0 |
| `FLUSHALL` | `flushall` | `FLUSHALL [ASYNC \| SYNC]` | O(N) where N is the total number of keys in… | `W · —` | `Bool` | 1.0.0 |
| `FLUSHDB` | `flushdb` | `FLUSHDB [ASYNC \| SYNC]` | O(N) where N is the number of keys in the se… | `W · —` | `Bool` | 1.0.0 |
| `HOTKEYS` | `hotkeys` | `HOTKEYS <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 8.6.0 |
| `HOTKEYS GET` | `hotkeysGet` | `HOTKEYS GET <见官方文档>` | O(K) where K is the number of hotkeys returned | `AS · —` | `T`（待核定） | 8.6.0 |
| `HOTKEYS HELP` | `hotkeysHelp` | `HOTKEYS HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 8.6.1 |
| `HOTKEYS RESET` | `hotkeysReset` | `HOTKEYS RESET <见官方文档>` | O(1) | `AS · —` | `T`（待核定） | 8.6.0 |
| `HOTKEYS START` | `hotkeysStart` | `HOTKEYS START METRICS count CPU NET [COUNT k] [DURATION seconds] [SAMPLE ratio] [SLOTS count slot ...]` | O(1) | `AS · —` | `T`（待核定） | 8.6.0 |
| `HOTKEYS STOP` | `hotkeysStop` | `HOTKEYS STOP <见官方文档>` | O(1) | `AS · —` | `T`（待核定） | 8.6.0 |
| `INFO` | `info` | `INFO [section ...]` | O(1) | `— · —` | `String` | 1.0.0 |
| `LASTSAVE` | `lastsave` | `LASTSAVE <见官方文档>` | O(1) | `— · —` | `Int64` | 1.0.0 |
| `LATENCY` | `latency` | `LATENCY <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 2.8.13 |
| `LATENCY DOCTOR` | `latencyDoctor` | `LATENCY DOCTOR <见官方文档>` | O(1) | `AS · —` | `T`（待核定） | 2.8.13 |
| `LATENCY GRAPH` | `latencyGraph` | `LATENCY GRAPH event` | O(1) | `AS · —` | `T`（待核定） | 2.8.13 |
| `LATENCY HELP` | `latencyHelp` | `LATENCY HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 2.8.13 |
| `LATENCY HISTOGRAM` | `latencyHistogram` | `LATENCY HISTOGRAM [command ...]` | O(N) where N is the number of commands with… | `AS · —` | `T`（待核定） | 7.0.0 |
| `LATENCY HISTORY` | `latencyHistory` | `LATENCY HISTORY event` | O(1) | `AS · —` | `T`（待核定） | 2.8.13 |
| `LATENCY LATEST` | `latencyLatest` | `LATENCY LATEST <见官方文档>` | O(1) | `AS · —` | `T`（待核定） | 2.8.13 |
| `LATENCY RESET` | `latencyReset` | `LATENCY RESET [event ...]` | O(1) | `AS · —` | `T`（待核定） | 2.8.13 |
| `LOLWUT` | `lolwut` | `LOLWUT [VERSION version]` | — | `R · —` | `String` | 5.0.0 |
| `MEMORY` | `memory` | `MEMORY <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 4.0.0 |
| `MEMORY DOCTOR` | `memoryDoctor` | `MEMORY DOCTOR <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 4.0.0 |
| `MEMORY HELP` | `memoryHelp` | `MEMORY HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 4.0.0 |
| `MEMORY MALLOC-STATS` | `memoryMallocStats` | `MEMORY MALLOC-STATS <见官方文档>` | Depends on how much memory is allocated, cou… | `— · —` | `T`（待核定） | 4.0.0 |
| `MEMORY PURGE` | `memoryPurge` | `MEMORY PURGE <见官方文档>` | Depends on how much memory is allocated, cou… | `— · —` | `T`（待核定） | 4.0.0 |
| `MEMORY STATS` | `memoryStats` | `MEMORY STATS <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 4.0.0 |
| `MEMORY USAGE` | `memoryUsage` | `MEMORY USAGE key [SAMPLES count]` | O(N) where N is the number of samples | `R · 2` | `Int64` | 4.0.0 |
| `MODULE` | `module` | `MODULE <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 4.0.0 |
| `MODULE HELP` | `moduleHelp` | `MODULE HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 5.0.0 |
| `MODULE LIST` | `moduleList` | `MODULE LIST <见官方文档>` | O(N) where N is the number of loaded modules | `AS · —` | `T`（待核定） | 4.0.0 |
| `MODULE LOAD` | `moduleLoad` | `MODULE LOAD path [arg ...]` | O(1) | `AS · —` | `T`（待核定） | 4.0.0 |
| `MODULE LOADEX` | `moduleLoadex` | `MODULE LOADEX path [CONFIG name value ...] [ARGS args ...]` | O(1) | `AS · —` | `T`（待核定） | 7.0.0 |
| `MODULE UNLOAD` | `moduleUnload` | `MODULE UNLOAD name` | O(1) | `AS · —` | `Bool` | 4.0.0 |
| `MONITOR` | `monitor` | `MONITOR <见官方文档>` | — | `AS · —` | `T`（待核定） | 1.0.0 |
| `PSYNC` | `psync` | `PSYNC replicationid offset` | — | `AS · —` | `T`（待核定） | 2.8.0 |
| `REPLCONF` | `replconf` | `REPLCONF <见官方文档>` | O(1) | `AS · —` | `T`（待核定） | 3.0.0 |
| `REPLICAOF` | `replicaof` | `REPLICAOF host port \| NO ONE` | O(1) | `AS · —` | `T`（待核定） | 5.0.0 |
| `RESTORE-ASKING` | `restoreAsking` | `RESTORE-ASKING key ttl serialized-value REPLACE ABSTTL [IDLETIME seconds] [FREQ frequency]` | O(1) to create the new key and additional O(… | `W · 1` | `T`（待核定） | 3.0.0 |
| `ROLE` | `role` | `ROLE <见官方文档>` | O(1) | `S · —` | `T`（待核定） | 2.8.12 |
| `SAVE` | `save` | `SAVE <见官方文档>` | O(N) where N is the total number of keys in… | `AS · —` | `T`（待核定） | 1.0.0 |
| `SHUTDOWN` | `shutdown` | `SHUTDOWN [NOSAVE \| SAVE] NOW FORCE ABORT` | O(N) when saving, where N is the total numbe… | `AS · —` | `T`（待核定） | 1.0.0 |
| `SLAVEOF` | `slaveof` | `SLAVEOF host port \| NO ONE` | O(1) | `AS · —` | `T`（待核定） | 1.0.0 |
| `SLOWLOG` | `slowlog` | `SLOWLOG <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 2.2.12 |
| `SLOWLOG GET` | `slowlogGet` | `SLOWLOG GET [count]` | O(N) where N is the number of entries returned | `A · —` | `T`（待核定） | 2.2.12 |
| `SLOWLOG HELP` | `slowlogHelp` | `SLOWLOG HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 6.2.0 |
| `SLOWLOG LEN` | `slowlogLen` | `SLOWLOG LEN <见官方文档>` | O(1) | `A · —` | `T`（待核定） | 2.2.12 |
| `SLOWLOG RESET` | `slowlogReset` | `SLOWLOG RESET <见官方文档>` | O(N) where N is the number of entries in the… | `A · —` | `T`（待核定） | 2.2.12 |
| `SWAPDB` | `swapdb` | `SWAPDB index1 index2` | O(N) where N is the count of clients watchin… | `W · —` | `T`（待核定） | 4.0.0 |
| `SYNC` | `sync` | `SYNC <见官方文档>` | — | `AS · —` | `T`（待核定） | 1.0.0 |
| `TIME` | `time` | `TIME <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 2.6.0 |
| `TRIMSLOTS` | `trimslots` | `TRIMSLOTS RANGES numranges startslot endslot ...` | O(N) where N is the total number of keys in… | `W · —` | `T`（待核定） | 8.4.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ServerCommand {
    func acl(args: Array<String>): T  // 返回类型待核定
    func aclCat(args: Array<String>): T  // 返回类型待核定
    func aclDeluser(args: Array<String>): T  // 返回类型待核定
    func aclDryrun(args: Array<String>): T  // 返回类型待核定
    func aclGenpass(args: Array<String>): T  // 返回类型待核定
    func aclGetuser(args: Array<String>): T  // 返回类型待核定
    func aclHelp(args: Array<String>): T  // 返回类型待核定
    func aclList(args: Array<String>): T  // 返回类型待核定
    func aclLoad(args: Array<String>): T  // 返回类型待核定
    func aclLog(args: Array<String>): T  // 返回类型待核定
    func aclSave(args: Array<String>): T  // 返回类型待核定
    func aclSetuser(args: Array<String>): T  // 返回类型待核定
    func aclUsers(args: Array<String>): T  // 返回类型待核定
    func aclWhoami(args: Array<String>): String
    func backup(args: Array<String>): T  // 返回类型待核定
    func backupAbort(args: Array<String>): T  // 返回类型待核定
    func backupCleanup(args: Array<String>): T  // 返回类型待核定
    func backupHelp(args: Array<String>): T  // 返回类型待核定
    func backupList(args: Array<String>): T  // 返回类型待核定
    func backupSeal(args: Array<String>): T  // 返回类型待核定
    func backupStart(args: Array<String>): T  // 返回类型待核定
    func backupStatus(args: Array<String>): T  // 返回类型待核定
    func bgrewriteaof(args: Array<String>): T  // 返回类型待核定
    func bgsave(args: Array<String>): T  // 返回类型待核定
    func command(args: Array<String>): T  // 返回类型待核定
    func commandCount(args: Array<String>): T  // 返回类型待核定
    func commandDocs(args: Array<String>): T  // 返回类型待核定
    func commandGetkeys(args: Array<String>): T  // 返回类型待核定
    func commandGetkeysandflags(args: Array<String>): T  // 返回类型待核定
    func commandHelp(args: Array<String>): T  // 返回类型待核定
    func commandInfo(args: Array<String>): T  // 返回类型待核定
    func commandList(args: Array<String>): T  // 返回类型待核定
    func config(args: Array<String>): T  // 返回类型待核定
    func configGet(args: Array<String>): HashMap<String, String>
    func configHelp(args: Array<String>): T  // 返回类型待核定
    func configResetstat(args: Array<String>): T  // 返回类型待核定
    func configRewrite(args: Array<String>): T  // 返回类型待核定
    func configSet(args: Array<String>): T  // 返回类型待核定
    func dbsize(args: Array<String>): Int64
    func debug(args: Array<String>): T  // 返回类型待核定
    func failover(args: Array<String>): T  // 返回类型待核定
    func flushall(args: Array<String>): Bool
    func flushdb(args: Array<String>): Bool
    func hotkeys(args: Array<String>): T  // 返回类型待核定
    func hotkeysGet(args: Array<String>): T  // 返回类型待核定
    func hotkeysHelp(args: Array<String>): T  // 返回类型待核定
    func hotkeysReset(args: Array<String>): T  // 返回类型待核定
    func hotkeysStart(args: Array<String>): T  // 返回类型待核定
    func hotkeysStop(args: Array<String>): T  // 返回类型待核定
    func info(args: Array<String>): String
    func lastsave(args: Array<String>): Int64
    func latency(args: Array<String>): T  // 返回类型待核定
    func latencyDoctor(args: Array<String>): T  // 返回类型待核定
    func latencyGraph(args: Array<String>): T  // 返回类型待核定
    func latencyHelp(args: Array<String>): T  // 返回类型待核定
    func latencyHistogram(args: Array<String>): T  // 返回类型待核定
    func latencyHistory(args: Array<String>): T  // 返回类型待核定
    func latencyLatest(args: Array<String>): T  // 返回类型待核定
    func latencyReset(args: Array<String>): T  // 返回类型待核定
    func lolwut(args: Array<String>): String
    func memory(args: Array<String>): T  // 返回类型待核定
    func memoryDoctor(args: Array<String>): T  // 返回类型待核定
    func memoryHelp(args: Array<String>): T  // 返回类型待核定
    func memoryMallocStats(args: Array<String>): T  // 返回类型待核定
    func memoryPurge(args: Array<String>): T  // 返回类型待核定
    func memoryStats(args: Array<String>): T  // 返回类型待核定
    func memoryUsage(args: Array<String>): Int64
    func module(args: Array<String>): T  // 返回类型待核定
    func moduleHelp(args: Array<String>): T  // 返回类型待核定
    func moduleList(args: Array<String>): T  // 返回类型待核定
    func moduleLoad(args: Array<String>): T  // 返回类型待核定
    func moduleLoadex(args: Array<String>): T  // 返回类型待核定
    func moduleUnload(args: Array<String>): Bool
    func monitor(args: Array<String>): T  // 返回类型待核定
    func psync(args: Array<String>): T  // 返回类型待核定
    func replconf(args: Array<String>): T  // 返回类型待核定
    func replicaof(args: Array<String>): T  // 返回类型待核定
    func restoreAsking(args: Array<String>): T  // 返回类型待核定
    func role(args: Array<String>): T  // 返回类型待核定
    func save(args: Array<String>): T  // 返回类型待核定
    func shutdown(args: Array<String>): T  // 返回类型待核定
    func slaveof(args: Array<String>): T  // 返回类型待核定
    func slowlog(args: Array<String>): T  // 返回类型待核定
    func slowlogGet(args: Array<String>): T  // 返回类型待核定
    func slowlogHelp(args: Array<String>): T  // 返回类型待核定
    func slowlogLen(args: Array<String>): T  // 返回类型待核定
    func slowlogReset(args: Array<String>): T  // 返回类型待核定
    func swapdb(args: Array<String>): T  // 返回类型待核定
    func sync(args: Array<String>): T  // 返回类型待核定
    func time(args: Array<String>): T  // 返回类型待核定
    func trimslots(args: Array<String>): T  // 返回类型待核定
}
```

> 骨架统一用 `args: Array<String>` 形态保证 555 条覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
