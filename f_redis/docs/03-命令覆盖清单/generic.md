# 通用（Generic） · `GenericCommand`

与类型无关的键命令：`DEL`/`EXISTS`/`EXPIRE` 家族、`TYPE`、`OBJECT`、`SCAN`/`RANDOMKEY`、`COPY`/`MOVE`/`RENAME`/`MIGRATE`、`DUMP`/`RESTORE`/`TOUCH`/`UNLINK`、8.x 的 `BLESS` 系列。

- Redis 命令组：`generic`
- 命令数：**39**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `BLESS` ★ | `bless` | `BLESS <见官方文档>` | Depends on subcommand. | `— · —` | 8.12.0 |
| `BLESS CLEAR` ★ | `blessClear` | `BLESS CLEAR key NO-EVICT` | O(1) | `W · 2` | 8.12.0 |
| `BLESS GET` ★ | `blessGet` | `BLESS GET key` | O(1) | `— · 2` | 8.12.0 |
| `BLESS SCAN` ★ | `blessScan` | `BLESS SCAN cursor NO-EVICT [COUNT count]` | O(1) for every call | `— · —` | 8.12.0 |
| `BLESS SET` ★ | `blessSet` | `BLESS SET key NO-EVICT` | O(1) | `W · 2` | 8.12.0 |
| `COPY` | `copy` | `COPY source destination [DB destination-db] REPLACE` | O(N) worst case for collections, where N is… | `W · 1,2` | 6.2.0 |
| `DEL` | `del` | `DEL key ...` | O(N) where N is the number of keys that will… | `W · 1..N` | 1.0.0 |
| `DUMP` | `dump` | `DUMP key` | O(1) to access the key and additional O(N*M)… | `R · 1` | 2.6.0 |
| `EXISTS` | `exists` | `EXISTS key ...` | O(N) where N is the number of keys to check | `R · 1..N` | 1.0.0 |
| `EXPIRE` | `expire` | `EXPIRE key seconds [NX \| XX \| GT \| LT]` | O(1) | `W · 1` | 1.0.0 |
| `EXPIREAT` | `expireat` | `EXPIREAT key unix-time-seconds [NX \| XX \| GT \| LT]` | O(1) | `W · 1` | 1.2.0 |
| `EXPIRETIME` | `expiretime` | `EXPIRETIME key` | O(1) | `R · 1` | 7.0.0 |
| `KEYS` | `keys` | `KEYS pattern` | O(N) with N being the number of keys in the… | `R · —` | 1.0.0 |
| `MIGRATE` | `migrate` | `MIGRATE host port key \| empty-string destination-db timeout COPY REPLACE [AUTH password \| AUTH2 username password] [KEYS key ...]` | This command actually executes a DUMP+DEL in… | `W · 3,kw:KEYS,(incomplete)` | 2.6.0 |
| `MOVE` | `move` | `MOVE key db` | O(1) | `W · 1` | 1.0.0 |
| `OBJECT` | `object` | `OBJECT <见官方文档>` | Depends on subcommand. | `— · —` | 2.2.3 |
| `OBJECT ENCODING` | `objectEncoding` | `OBJECT ENCODING key` | O(1) | `R · 2` | 2.2.3 |
| `OBJECT FREQ` | `objectFreq` | `OBJECT FREQ key` | O(1) | `R · 2` | 4.0.0 |
| `OBJECT HELP` | `objectHelp` | `OBJECT HELP <见官方文档>` | O(1) | `— · —` | 6.2.0 |
| `OBJECT IDLETIME` | `objectIdletime` | `OBJECT IDLETIME key` | O(1) | `R · 2` | 2.2.3 |
| `OBJECT REFCOUNT` | `objectRefcount` | `OBJECT REFCOUNT key` | O(1) | `R · 2` | 2.2.3 |
| `PERSIST` | `persist` | `PERSIST key` | O(1) | `W · 1` | 2.2.0 |
| `PEXPIRE` | `pexpire` | `PEXPIRE key milliseconds [NX \| XX \| GT \| LT]` | O(1) | `W · 1` | 2.6.0 |
| `PEXPIREAT` | `pexpireat` | `PEXPIREAT key unix-time-milliseconds [NX \| XX \| GT \| LT]` | O(1) | `W · 1` | 2.6.0 |
| `PEXPIRETIME` | `pexpiretime` | `PEXPIRETIME key` | O(1) | `R · 1` | 7.0.0 |
| `PTTL` | `pttl` | `PTTL key` | O(1) | `R · 1` | 2.6.0 |
| `RANDOMKEY` | `randomkey` | `RANDOMKEY <见官方文档>` | O(1) | `R · —` | 1.0.0 |
| `RENAME` | `rename` | `RENAME key newkey` | O(1) | `W · 1,2` | 1.0.0 |
| `RENAMENX` | `renamenx` | `RENAMENX key newkey` | O(1) | `W · 1,2` | 1.0.0 |
| `RESTORE` | `restore` | `RESTORE key ttl serialized-value REPLACE ABSTTL [IDLETIME seconds] [FREQ frequency]` | O(1) to create the new key and additional O(… | `W · 1` | 2.6.0 |
| `SCAN` | `scan` | `SCAN cursor [MATCH pattern] [COUNT count] [TYPE type]` | O(1) for every call | `R · —` | 2.8.0 |
| `SORT` | `sort` | `SORT key [BY pattern] [LIMIT offset count] [GET pattern ...] [ASC \| DESC] ALPHA [STORE destination]` | O(N+M*log(M) ) where N is the number of elem… | `W · 1,?` | 1.0.0 |
| `SORT_RO` | `sortRo` | `SORT_RO key [BY pattern] [LIMIT offset count] [GET pattern ...] [ASC \| DESC] ALPHA` | O(N+M*log(M) ) where N is the number of elem… | `R · 1,?` | 7.0.0 |
| `TOUCH` | `touch` | `TOUCH key ...` | O(N) where N is the number of keys that will… | `R · 1..N` | 3.2.1 |
| `TTL` | `ttl` | `TTL key` | O(1) | `R · 1` | 1.0.0 |
| `TYPE` | `typeCmd` | `TYPE key` | O(1) | `R · 1` | 1.0.0 |
| `UNLINK` | `unlink` | `UNLINK key ...` | O(1) for each key removed regardless of its… | `W · 1..N` | 4.0.0 |
| `WAIT` | `wait` | `WAIT numreplicas timeout` | O(1) | `B · —` | 3.0.0 |
| `WAITAOF` | `waitaof` | `WAITAOF numlocal numreplicas timeout` | O(1) | `B · —` | 7.2.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface GenericCommand {
    func bless(args: Array<String>): RedisValue
    func blessClear(args: Array<String>): RedisValue
    func blessGet(args: Array<String>): RedisValue
    func blessScan(args: Array<String>): RedisValue
    func blessSet(args: Array<String>): RedisValue
    func copy(args: Array<String>): RedisValue
    func del(args: Array<String>): RedisValue
    func dump(args: Array<String>): RedisValue
    func exists(args: Array<String>): RedisValue
    func expire(args: Array<String>): RedisValue
    func expireat(args: Array<String>): RedisValue
    func expiretime(args: Array<String>): RedisValue
    func keys(args: Array<String>): RedisValue
    func migrate(args: Array<String>): RedisValue
    func move(args: Array<String>): RedisValue
    func object(args: Array<String>): RedisValue
    func objectEncoding(args: Array<String>): RedisValue
    func objectFreq(args: Array<String>): RedisValue
    func objectHelp(args: Array<String>): RedisValue
    func objectIdletime(args: Array<String>): RedisValue
    func objectRefcount(args: Array<String>): RedisValue
    func persist(args: Array<String>): RedisValue
    func pexpire(args: Array<String>): RedisValue
    func pexpireat(args: Array<String>): RedisValue
    func pexpiretime(args: Array<String>): RedisValue
    func pttl(args: Array<String>): RedisValue
    func randomkey(args: Array<String>): RedisValue
    func rename(args: Array<String>): RedisValue
    func renamenx(args: Array<String>): RedisValue
    func restore(args: Array<String>): RedisValue
    func scan(args: Array<String>): RedisValue
    func sort(args: Array<String>): RedisValue
    func sortRo(args: Array<String>): RedisValue
    func touch(args: Array<String>): RedisValue
    func ttl(args: Array<String>): RedisValue
    func typeCmd(args: Array<String>): RedisValue
    func unlink(args: Array<String>): RedisValue
    func wait(args: Array<String>): RedisValue
    func waitaof(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
