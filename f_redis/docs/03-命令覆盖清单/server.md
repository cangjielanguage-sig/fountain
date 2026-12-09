# 服务器（Server） · `ServerCommand`

实例管理命令：持久化（`BGSAVE`/`SAVE`/`BGREWRITEAOF`）、复制（`REPLICAOF`/`FAILOVER`）、配置（`CONFIG`）、ACL、`INFO`/`MONITOR`/`SLOWLOG` 等。多数命令无键、需管理员权限。

- Redis 命令组：`server`
- 命令数：**91**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `ACL` | `acl` | `ACL <见官方文档>` | Depends on subcommand. | `— · —` | 6.0.0 |
| `ACL CAT` | `aclCat` | `ACL CAT [category]` | O(1) since the categories and commands are a… | `S · —` | 6.0.0 |
| `ACL DELUSER` | `aclDeluser` | `ACL DELUSER username ...` | O(1) amortized time considering the typical… | `AS · —` | 6.0.0 |
| `ACL DRYRUN` | `aclDryrun` | `ACL DRYRUN username command [arg ...]` | O(1) | `AS · —` | 7.0.0 |
| `ACL GENPASS` | `aclGenpass` | `ACL GENPASS [bits]` | O(1) | `S · —` | 6.0.0 |
| `ACL GETUSER` | `aclGetuser` | `ACL GETUSER username` | O(N) | `AS · —` | 6.0.0 |
| `ACL HELP` | `aclHelp` | `ACL HELP <见官方文档>` | O(1) | `— · —` | 6.0.0 |
| `ACL LIST` | `aclList` | `ACL LIST <见官方文档>` | O(N) | `AS · —` | 6.0.0 |
| `ACL LOAD` | `aclLoad` | `ACL LOAD <见官方文档>` | O(N) | `AS · —` | 6.0.0 |
| `ACL LOG` | `aclLog` | `ACL LOG [count \| RESET]` | O(N) with N being the number of entries shown | `AS · —` | 6.0.0 |
| `ACL SAVE` | `aclSave` | `ACL SAVE <见官方文档>` | O(N) | `AS · —` | 6.0.0 |
| `ACL SETUSER` | `aclSetuser` | `ACL SETUSER username [rule ...]` | O(N) | `AS · —` | 6.0.0 |
| `ACL USERS` | `aclUsers` | `ACL USERS <见官方文档>` | O(N) | `AS · —` | 6.0.0 |
| `ACL WHOAMI` | `aclWhoami` | `ACL WHOAMI <见官方文档>` | O(1) | `S · —` | 6.0.0 |
| `BACKUP` | `backup` | `BACKUP <见官方文档>` | Depends on subcommand. | `— · —` | 8.10.0 |
| `BACKUP ABORT` | `backupAbort` | `BACKUP ABORT <见官方文档>` | O(1) | `AS · —` | 8.10.0 |
| `BACKUP CLEANUP` | `backupCleanup` | `BACKUP CLEANUP <见官方文档>` | O(1) | `AS · —` | 8.10.0 |
| `BACKUP HELP` | `backupHelp` | `BACKUP HELP <见官方文档>` | O(1) | `— · —` | 8.10.0 |
| `BACKUP LIST` | `backupList` | `BACKUP LIST <见官方文档>` | O(1) | `A · —` | 8.10.0 |
| `BACKUP SEAL` | `backupSeal` | `BACKUP SEAL <见官方文档>` | O(1) | `AS · —` | 8.10.0 |
| `BACKUP START` | `backupStart` | `BACKUP START <见官方文档>` | O(1) | `AS · —` | 8.10.0 |
| `BACKUP STATUS` | `backupStatus` | `BACKUP STATUS <见官方文档>` | O(1) | `A · —` | 8.10.0 |
| `BGREWRITEAOF` | `bgrewriteaof` | `BGREWRITEAOF <见官方文档>` | O(1) | `AS · —` | 1.0.0 |
| `BGSAVE` | `bgsave` | `BGSAVE SCHEDULE` | O(1) | `AS · —` | 1.0.0 |
| `COMMAND` | `command` | `COMMAND <见官方文档>` | O(N) where N is the total number of Redis co… | `— · —` | 2.8.13 |
| `COMMAND COUNT` | `commandCount` | `COMMAND COUNT <见官方文档>` | O(1) | `— · —` | 2.8.13 |
| `COMMAND DOCS` | `commandDocs` | `COMMAND DOCS [command-name ...]` | O(N) where N is the number of commands to lo… | `— · —` | 7.0.0 |
| `COMMAND GETKEYS` | `commandGetkeys` | `COMMAND GETKEYS command [arg ...]` | O(N) where N is the number of arguments to t… | `— · —` | 2.8.13 |
| `COMMAND GETKEYSANDFLAGS` | `commandGetkeysandflags` | `COMMAND GETKEYSANDFLAGS command [arg ...]` | O(N) where N is the number of arguments to t… | `— · —` | 7.0.0 |
| `COMMAND HELP` | `commandHelp` | `COMMAND HELP <见官方文档>` | O(1) | `— · —` | 5.0.0 |
| `COMMAND INFO` | `commandInfo` | `COMMAND INFO [command-name ...]` | O(N) where N is the number of commands to lo… | `— · —` | 2.8.13 |
| `COMMAND LIST` | `commandList` | `COMMAND LIST [FILTERBY MODULE module-name \| ACLCAT category \| PATTERN pattern]` | O(N) where N is the total number of Redis co… | `— · —` | 7.0.0 |
| `CONFIG` | `config` | `CONFIG <见官方文档>` | Depends on subcommand. | `— · —` | 2.0.0 |
| `CONFIG GET` | `configGet` | `CONFIG GET parameter ...` | O(N) when N is the number of configuration p… | `AS · —` | 2.0.0 |
| `CONFIG HELP` | `configHelp` | `CONFIG HELP <见官方文档>` | O(1) | `— · —` | 5.0.0 |
| `CONFIG RESETSTAT` | `configResetstat` | `CONFIG RESETSTAT <见官方文档>` | O(1) | `AS · —` | 2.0.0 |
| `CONFIG REWRITE` | `configRewrite` | `CONFIG REWRITE <见官方文档>` | O(1) | `AS · —` | 2.8.0 |
| `CONFIG SET` | `configSet` | `CONFIG SET parameter value ...` | O(N) when N is the number of configuration p… | `AS · —` | 2.0.0 |
| `DBSIZE` | `dbsize` | `DBSIZE <见官方文档>` | O(1) | `R · —` | 1.0.0 |
| `DEBUG` | `debug` | `DEBUG <见官方文档>` | Depends on subcommand. | `AS · —` | 1.0.0 |
| `FAILOVER` | `failover` | `FAILOVER [TO host port FORCE] ABORT [TIMEOUT milliseconds]` | O(1) | `AS · —` | 6.2.0 |
| `FLUSHALL` | `flushall` | `FLUSHALL [ASYNC \| SYNC]` | O(N) where N is the total number of keys in… | `W · —` | 1.0.0 |
| `FLUSHDB` | `flushdb` | `FLUSHDB [ASYNC \| SYNC]` | O(N) where N is the number of keys in the se… | `W · —` | 1.0.0 |
| `HOTKEYS` | `hotkeys` | `HOTKEYS <见官方文档>` | Depends on subcommand. | `— · —` | 8.6.0 |
| `HOTKEYS GET` | `hotkeysGet` | `HOTKEYS GET <见官方文档>` | O(K) where K is the number of hotkeys returned | `AS · —` | 8.6.0 |
| `HOTKEYS HELP` | `hotkeysHelp` | `HOTKEYS HELP <见官方文档>` | O(1) | `— · —` | 8.6.1 |
| `HOTKEYS RESET` | `hotkeysReset` | `HOTKEYS RESET <见官方文档>` | O(1) | `AS · —` | 8.6.0 |
| `HOTKEYS START` | `hotkeysStart` | `HOTKEYS START METRICS count CPU NET [COUNT k] [DURATION seconds] [SAMPLE ratio] [SLOTS count slot ...]` | O(1) | `AS · —` | 8.6.0 |
| `HOTKEYS STOP` | `hotkeysStop` | `HOTKEYS STOP <见官方文档>` | O(1) | `AS · —` | 8.6.0 |
| `INFO` | `info` | `INFO [section ...]` | O(1) | `— · —` | 1.0.0 |
| `LASTSAVE` | `lastsave` | `LASTSAVE <见官方文档>` | O(1) | `— · —` | 1.0.0 |
| `LATENCY` | `latency` | `LATENCY <见官方文档>` | Depends on subcommand. | `— · —` | 2.8.13 |
| `LATENCY DOCTOR` | `latencyDoctor` | `LATENCY DOCTOR <见官方文档>` | O(1) | `AS · —` | 2.8.13 |
| `LATENCY GRAPH` | `latencyGraph` | `LATENCY GRAPH event` | O(1) | `AS · —` | 2.8.13 |
| `LATENCY HELP` | `latencyHelp` | `LATENCY HELP <见官方文档>` | O(1) | `— · —` | 2.8.13 |
| `LATENCY HISTOGRAM` | `latencyHistogram` | `LATENCY HISTOGRAM [command ...]` | O(N) where N is the number of commands with… | `AS · —` | 7.0.0 |
| `LATENCY HISTORY` | `latencyHistory` | `LATENCY HISTORY event` | O(1) | `AS · —` | 2.8.13 |
| `LATENCY LATEST` | `latencyLatest` | `LATENCY LATEST <见官方文档>` | O(1) | `AS · —` | 2.8.13 |
| `LATENCY RESET` | `latencyReset` | `LATENCY RESET [event ...]` | O(1) | `AS · —` | 2.8.13 |
| `LOLWUT` | `lolwut` | `LOLWUT [VERSION version]` | — | `R · —` | 5.0.0 |
| `MEMORY` | `memory` | `MEMORY <见官方文档>` | Depends on subcommand. | `— · —` | 4.0.0 |
| `MEMORY DOCTOR` | `memoryDoctor` | `MEMORY DOCTOR <见官方文档>` | O(1) | `— · —` | 4.0.0 |
| `MEMORY HELP` | `memoryHelp` | `MEMORY HELP <见官方文档>` | O(1) | `— · —` | 4.0.0 |
| `MEMORY MALLOC-STATS` | `memoryMallocStats` | `MEMORY MALLOC-STATS <见官方文档>` | Depends on how much memory is allocated, cou… | `— · —` | 4.0.0 |
| `MEMORY PURGE` | `memoryPurge` | `MEMORY PURGE <见官方文档>` | Depends on how much memory is allocated, cou… | `— · —` | 4.0.0 |
| `MEMORY STATS` | `memoryStats` | `MEMORY STATS <见官方文档>` | O(1) | `— · —` | 4.0.0 |
| `MEMORY USAGE` | `memoryUsage` | `MEMORY USAGE key [SAMPLES count]` | O(N) where N is the number of samples | `R · 2` | 4.0.0 |
| `MODULE` | `module` | `MODULE <见官方文档>` | Depends on subcommand. | `— · —` | 4.0.0 |
| `MODULE HELP` | `moduleHelp` | `MODULE HELP <见官方文档>` | O(1) | `— · —` | 5.0.0 |
| `MODULE LIST` | `moduleList` | `MODULE LIST <见官方文档>` | O(N) where N is the number of loaded modules | `AS · —` | 4.0.0 |
| `MODULE LOAD` | `moduleLoad` | `MODULE LOAD path [arg ...]` | O(1) | `AS · —` | 4.0.0 |
| `MODULE LOADEX` | `moduleLoadex` | `MODULE LOADEX path [CONFIG name value ...] [ARGS args ...]` | O(1) | `AS · —` | 7.0.0 |
| `MODULE UNLOAD` | `moduleUnload` | `MODULE UNLOAD name` | O(1) | `AS · —` | 4.0.0 |
| `MONITOR` | `monitor` | `MONITOR <见官方文档>` | — | `AS · —` | 1.0.0 |
| `PSYNC` | `psync` | `PSYNC replicationid offset` | — | `AS · —` | 2.8.0 |
| `REPLCONF` | `replconf` | `REPLCONF <见官方文档>` | O(1) | `AS · —` | 3.0.0 |
| `REPLICAOF` | `replicaof` | `REPLICAOF host port \| NO ONE` | O(1) | `AS · —` | 5.0.0 |
| `RESTORE-ASKING` | `restoreAsking` | `RESTORE-ASKING key ttl serialized-value REPLACE ABSTTL [IDLETIME seconds] [FREQ frequency]` | O(1) to create the new key and additional O(… | `W · 1` | 3.0.0 |
| `ROLE` | `role` | `ROLE <见官方文档>` | O(1) | `S · —` | 2.8.12 |
| `SAVE` | `save` | `SAVE <见官方文档>` | O(N) where N is the total number of keys in… | `AS · —` | 1.0.0 |
| `SHUTDOWN` | `shutdown` | `SHUTDOWN [NOSAVE \| SAVE] NOW FORCE ABORT` | O(N) when saving, where N is the total numbe… | `AS · —` | 1.0.0 |
| `SLAVEOF` | `slaveof` | `SLAVEOF host port \| NO ONE` | O(1) | `AS · —` | 1.0.0 |
| `SLOWLOG` | `slowlog` | `SLOWLOG <见官方文档>` | Depends on subcommand. | `— · —` | 2.2.12 |
| `SLOWLOG GET` | `slowlogGet` | `SLOWLOG GET [count]` | O(N) where N is the number of entries returned | `A · —` | 2.2.12 |
| `SLOWLOG HELP` | `slowlogHelp` | `SLOWLOG HELP <见官方文档>` | O(1) | `— · —` | 6.2.0 |
| `SLOWLOG LEN` | `slowlogLen` | `SLOWLOG LEN <见官方文档>` | O(1) | `A · —` | 2.2.12 |
| `SLOWLOG RESET` | `slowlogReset` | `SLOWLOG RESET <见官方文档>` | O(N) where N is the number of entries in the… | `A · —` | 2.2.12 |
| `SWAPDB` | `swapdb` | `SWAPDB index1 index2` | O(N) where N is the count of clients watchin… | `W · —` | 4.0.0 |
| `SYNC` | `sync` | `SYNC <见官方文档>` | — | `AS · —` | 1.0.0 |
| `TIME` | `time` | `TIME <见官方文档>` | O(1) | `— · —` | 2.6.0 |
| `TRIMSLOTS` | `trimslots` | `TRIMSLOTS RANGES numranges startslot endslot ...` | O(N) where N is the total number of keys in… | `W · —` | 8.4.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ServerCommand {
    func acl(args: Array<String>): RedisValue
    func aclCat(args: Array<String>): RedisValue
    func aclDeluser(args: Array<String>): RedisValue
    func aclDryrun(args: Array<String>): RedisValue
    func aclGenpass(args: Array<String>): RedisValue
    func aclGetuser(args: Array<String>): RedisValue
    func aclHelp(args: Array<String>): RedisValue
    func aclList(args: Array<String>): RedisValue
    func aclLoad(args: Array<String>): RedisValue
    func aclLog(args: Array<String>): RedisValue
    func aclSave(args: Array<String>): RedisValue
    func aclSetuser(args: Array<String>): RedisValue
    func aclUsers(args: Array<String>): RedisValue
    func aclWhoami(args: Array<String>): RedisValue
    func backup(args: Array<String>): RedisValue
    func backupAbort(args: Array<String>): RedisValue
    func backupCleanup(args: Array<String>): RedisValue
    func backupHelp(args: Array<String>): RedisValue
    func backupList(args: Array<String>): RedisValue
    func backupSeal(args: Array<String>): RedisValue
    func backupStart(args: Array<String>): RedisValue
    func backupStatus(args: Array<String>): RedisValue
    func bgrewriteaof(args: Array<String>): RedisValue
    func bgsave(args: Array<String>): RedisValue
    func command(args: Array<String>): RedisValue
    func commandCount(args: Array<String>): RedisValue
    func commandDocs(args: Array<String>): RedisValue
    func commandGetkeys(args: Array<String>): RedisValue
    func commandGetkeysandflags(args: Array<String>): RedisValue
    func commandHelp(args: Array<String>): RedisValue
    func commandInfo(args: Array<String>): RedisValue
    func commandList(args: Array<String>): RedisValue
    func config(args: Array<String>): RedisValue
    func configGet(args: Array<String>): RedisValue
    func configHelp(args: Array<String>): RedisValue
    func configResetstat(args: Array<String>): RedisValue
    func configRewrite(args: Array<String>): RedisValue
    func configSet(args: Array<String>): RedisValue
    func dbsize(args: Array<String>): RedisValue
    func debug(args: Array<String>): RedisValue
    func failover(args: Array<String>): RedisValue
    func flushall(args: Array<String>): RedisValue
    func flushdb(args: Array<String>): RedisValue
    func hotkeys(args: Array<String>): RedisValue
    func hotkeysGet(args: Array<String>): RedisValue
    func hotkeysHelp(args: Array<String>): RedisValue
    func hotkeysReset(args: Array<String>): RedisValue
    func hotkeysStart(args: Array<String>): RedisValue
    func hotkeysStop(args: Array<String>): RedisValue
    func info(args: Array<String>): RedisValue
    func lastsave(args: Array<String>): RedisValue
    func latency(args: Array<String>): RedisValue
    func latencyDoctor(args: Array<String>): RedisValue
    func latencyGraph(args: Array<String>): RedisValue
    func latencyHelp(args: Array<String>): RedisValue
    func latencyHistogram(args: Array<String>): RedisValue
    func latencyHistory(args: Array<String>): RedisValue
    func latencyLatest(args: Array<String>): RedisValue
    func latencyReset(args: Array<String>): RedisValue
    func lolwut(args: Array<String>): RedisValue
    func memory(args: Array<String>): RedisValue
    func memoryDoctor(args: Array<String>): RedisValue
    func memoryHelp(args: Array<String>): RedisValue
    func memoryMallocStats(args: Array<String>): RedisValue
    func memoryPurge(args: Array<String>): RedisValue
    func memoryStats(args: Array<String>): RedisValue
    func memoryUsage(args: Array<String>): RedisValue
    func module(args: Array<String>): RedisValue
    func moduleHelp(args: Array<String>): RedisValue
    func moduleList(args: Array<String>): RedisValue
    func moduleLoad(args: Array<String>): RedisValue
    func moduleLoadex(args: Array<String>): RedisValue
    func moduleUnload(args: Array<String>): RedisValue
    func monitor(args: Array<String>): RedisValue
    func psync(args: Array<String>): RedisValue
    func replconf(args: Array<String>): RedisValue
    func replicaof(args: Array<String>): RedisValue
    func restoreAsking(args: Array<String>): RedisValue
    func role(args: Array<String>): RedisValue
    func save(args: Array<String>): RedisValue
    func shutdown(args: Array<String>): RedisValue
    func slaveof(args: Array<String>): RedisValue
    func slowlog(args: Array<String>): RedisValue
    func slowlogGet(args: Array<String>): RedisValue
    func slowlogHelp(args: Array<String>): RedisValue
    func slowlogLen(args: Array<String>): RedisValue
    func slowlogReset(args: Array<String>): RedisValue
    func swapdb(args: Array<String>): RedisValue
    func sync(args: Array<String>): RedisValue
    func time(args: Array<String>): RedisValue
    func trimslots(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
