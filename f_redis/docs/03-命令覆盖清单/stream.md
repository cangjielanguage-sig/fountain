# 流（Stream） · `StreamCommand`

流命令，含消费者组管理（`XGROUP`）、组内读取（`XREADGROUP`）、认领（`XCLAIM`/`XAUTOCLAIM`）、8.2 起的删除确认（`XACKDEL`/`XDELEX`）。

- Redis 命令组：`stream`
- 返回类型：已定 **19** 条 / 待核定 **11** 条（`T`）
- 命令数：**30**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `XACK` | `xack` | `XACK key group id ...` | O(1) for each message ID processed | `W · 1` | `Int64` | 5.0.0 |
| `XACKDEL` | `xackdel` | `XACKDEL key group [KEEPREF \| DELREF \| ACKED] IDS numids id ...` | O(1) for each message ID processed | `W · 1` | `ArrayList<Int64>` | 8.2.0 |
| `XADD` | `xadd` | `XADD key NOMKSTREAM [KEEPREF \| DELREF \| ACKED] [IDMPAUTO pid \| IDMP pid iid] [MAXLEN \| MINID [= \| ~] threshold [LIMIT count]] * \| id field value ...` | O(1) when adding a new entry, O(N) when trim… | `W · 1` | `?String` | 5.0.0 |
| `XAUTOCLAIM` | `xautoclaim` | `XAUTOCLAIM key group consumer min-idle-time start [COUNT count] JUSTID` | O(1) if COUNT is small | `W · 1` | `AutoClaimResult`（待核定） | 6.2.0 |
| `XCFGSET` | `xcfgset` | `XCFGSET key [IDMP-DURATION idmp-duration] [IDMP-MAXSIZE idmp-maxsize]` | O(1) | `W · 1` | `Bool` | 8.6.0 |
| `XCLAIM` | `xclaim` | `XCLAIM key group consumer min-idle-time id ... [IDLE ms] [TIME unix-time-milliseconds] [RETRYCOUNT count] FORCE JUSTID [LASTID lastid]` | O(log N) with N being the number of messages… | `W · 1` | `ArrayList<StreamEntry>`（待核定） | 5.0.0 |
| `XDEL` | `xdel` | `XDEL key id ...` | O(1) for each single item to delete in the s… | `W · 1` | `Int64` | 5.0.0 |
| `XDELEX` | `xdelex` | `XDELEX key [KEEPREF \| DELREF \| ACKED] IDS numids id ...` | O(1) for each single item to delete in the s… | `W · 1` | `ArrayList<Int64>` | 8.2.0 |
| `XGROUP` | `xgroup` | `XGROUP <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 5.0.0 |
| `XGROUP CREATE` | `xgroupCreate` | `XGROUP CREATE key group id \| $ MKSTREAM [ENTRIESREAD entries-read]` | O(1) | `W · 2` | `Bool` | 5.0.0 |
| `XGROUP CREATECONSUMER` | `xgroupCreateconsumer` | `XGROUP CREATECONSUMER key group consumer` | O(1) | `W · 2` | `Int64` | 6.2.0 |
| `XGROUP DELCONSUMER` | `xgroupDelconsumer` | `XGROUP DELCONSUMER key group consumer` | O(1) | `W · 2` | `Int64` | 5.0.0 |
| `XGROUP DESTROY` | `xgroupDestroy` | `XGROUP DESTROY key group` | O(N) where N is the number of entries in the… | `W · 2` | `Bool` | 5.0.0 |
| `XGROUP HELP` | `xgroupHelp` | `XGROUP HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 5.0.0 |
| `XGROUP SETID` | `xgroupSetid` | `XGROUP SETID key group id \| $ [ENTRIESREAD entries-read]` | O(1) | `W · 2` | `Bool` | 5.0.0 |
| `XIDMPRECORD` | `xidmprecord` | `XIDMPRECORD key pid iid stream-id` | O(1) | `W · 1` | `Bool` | 8.6.2 |
| `XINFO` | `xinfo` | `XINFO <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 5.0.0 |
| `XINFO CONSUMERS` | `xinfoConsumers` | `XINFO CONSUMERS key group` | O(1) | `R · 2` | `ArrayList<HashMap<String, String>>`（待核定） | 5.0.0 |
| `XINFO GROUPS` | `xinfoGroups` | `XINFO GROUPS key` | O(1) | `R · 2` | `ArrayList<HashMap<String, String>>`（待核定） | 5.0.0 |
| `XINFO HELP` | `xinfoHelp` | `XINFO HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 5.0.0 |
| `XINFO STREAM` | `xinfoStream` | `XINFO STREAM key [FULL [COUNT count]]` | O(1) | `R · 2` | `StreamInfo`（待核定） | 5.0.0 |
| `XLEN` | `xlen` | `XLEN key` | O(1) | `R · 1` | `Int64` | 5.0.0 |
| `XNACK` | `xnack` | `XNACK key group SILENT \| FAIL \| FATAL IDS numids id ... [RETRYCOUNT count] FORCE` | O(1) for each message ID processed | `W · 1` | `ArrayList<Int64>` | 8.8.0 |
| `XPENDING` | `xpending` | `XPENDING key group [[IDLE min-idle-time] start end count [consumer]]` | O(N) with N being the number of elements ret… | `R · 1` | `HashMap<String, String>` | 5.0.0 |
| `XRANGE` | `xrange` | `XRANGE key start end [COUNT count]` | O(N) with N being the number of elements bei… | `R · 1` | `ArrayList<StreamEntry>`（待核定） | 5.0.0 |
| `XREAD` | `xread` | `XREAD [COUNT count] [MAXCOUNT maxcount] [MAXSIZE maxsize] [BLOCK milliseconds] STREAMS key ... id ...` | — | `RB · kw:STREAMS,(incomplete)` | `ArrayList<StreamRead>`（待核定） | 5.0.0 |
| `XREADGROUP` | `xreadgroup` | `XREADGROUP GROUP group consumer [COUNT count] [MAXCOUNT maxcount] [MAXSIZE maxsize] [BLOCK milliseconds] [CLAIM min-idle-time] NOACK STREAMS key ... id ...` | For each stream mentioned: O(M) with M being… | `WB · kw:STREAMS,(incomplete)` | `ArrayList<StreamRead>`（待核定） | 5.0.0 |
| `XREVRANGE` | `xrevrange` | `XREVRANGE key end start [COUNT count]` | O(N) with N being the number of elements ret… | `R · 1` | `ArrayList<StreamEntry>`（待核定） | 5.0.0 |
| `XSETID` | `xsetid` | `XSETID key last-id [ENTRIESADDED entries-added] [MAXDELETEDID max-deleted-id]` | O(1) | `W · 1` | `Bool` | 5.0.0 |
| `XTRIM` | `xtrim` | `XTRIM key MAXLEN \| MINID [= \| ~] threshold [LIMIT count] [KEEPREF \| DELREF \| ACKED]` | O(N) , with N being the number of evicted en… | `W · 1` | `Int64` | 5.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface StreamCommand {
    func xack(key: String, group: String, ids: Array<String>): Int64
    func xackdel(
        key: String,
        group: String,
        keepref!: Bool = false,
        delref!: Bool = false,
        acked!: Bool = false,
        idsIds: Array<String>
    ): ArrayList<Int64>
    func xadd(
        key: String,
        nomkstream!: Bool = false,
        keepref!: Bool = false,
        delref!: Bool = false,
        acked!: Bool = false,
        idmpautoPid!: ?String = None,
        idmpPid!: ?String = None,
        idmpIid!: ?String = None,
        maxlen!: Bool = false,
        minid!: Bool = false,
        equal!: Bool = false,
        approximately!: Bool = false,
        threshold!: ?String = None,
        limitCount!: ?Int64 = None,
        autoId!: Bool = false,
        id!: ?String = None,
        fields: Array<(String, String)>
    ): ?String
    func xautoclaim(
        key: String,
        group: String,
        consumer: String,
        minIdleTime: Int64,
        start: String,
        count!: ?Int64 = None,
        justid!: Bool = false
    ): AutoClaimResult  // 返回类型待核定
    func xcfgset(key: String, idmpDuration!: ?Int64 = None, idmpMaxsize!: ?Int64 = None): Bool
    func xclaim(
        key: String,
        group: String,
        consumer: String,
        minIdleTime: Int64,
        ids: Array<String>,
        idleMs!: ?Int64 = None,
        timeUnixTimeMilliseconds!: ?Int64 = None,
        retrycountCount!: ?Int64 = None,
        force!: Bool = false,
        justid!: Bool = false,
        lastid!: ?String = None
    ): ArrayList<StreamEntry>  // 返回类型待核定
    func xdel(key: String, ids: Array<String>): Int64
    func xdelex(
        key: String,
        keepref!: Bool = false,
        delref!: Bool = false,
        acked!: Bool = false,
        idsIds: Array<String>
    ): ArrayList<Int64>
    // 容器命令兜底：子命令均已具名方法
    func xgroup(args: Array<String>): T  // 返回类型待核定
    func xgroupCreate(
        key: String,
        group: String,
        id!: ?String = None,
        newId!: Bool = false,
        mkstream!: Bool = false,
        entriesread!: ?Int64 = None
    ): Bool
    func xgroupCreateconsumer(key: String, group: String, consumer: String): Int64
    func xgroupDelconsumer(key: String, group: String, consumer: String): Int64
    func xgroupDestroy(key: String, group: String): Bool
    func xgroupHelp(): ArrayList<String>
    func xgroupSetid(
        key: String,
        group: String,
        id!: ?String = None,
        newId!: Bool = false,
        entriesread!: ?Int64 = None
    ): Bool
    func xidmprecord(
        key: String,
        pid: String,
        iid: String,
        streamId: String
    ): Bool
    // 容器命令兜底：子命令均已具名方法
    func xinfo(args: Array<String>): T  // 返回类型待核定
    func xinfoConsumers(key: String, group: String): ArrayList<HashMap<String, String>>  // 返回类型待核定
    func xinfoGroups(key: String): ArrayList<HashMap<String, String>>  // 返回类型待核定
    func xinfoHelp(): ArrayList<String>
    func xinfoStream(key: String, full!: Bool = false, count!: ?Int64 = None): StreamInfo  // 返回类型待核定
    func xlen(key: String): Int64
    func xnack(
        key: String,
        group: String,
        silent!: Bool = false,
        fail!: Bool = false,
        fatal!: Bool = false,
        idsIds: Array<String>,
        retrycountCount!: ?Int64 = None,
        force!: Bool = false
    ): ArrayList<Int64>
    func xpending(
        key: String,
        group: String,
        idleMinIdleTime!: ?Int64 = None,
        start!: ?String = None,
        end!: ?String = None,
        count!: ?Int64 = None,
        consumer!: ?String = None
    ): HashMap<String, String>
    func xrange(
        key: String,
        start: String,
        end: String,
        count!: ?Int64 = None
    ): ArrayList<StreamEntry>  // 返回类型待核定
    func xread(
        count!: ?Int64 = None,
        maxcount!: ?Int64 = None,
        maxsize!: ?Int64 = None,
        blockMilliseconds!: ?Int64 = None,
        streamsKeys: Array<String>,
        streamsIds: Array<String>
    ): ArrayList<StreamRead>  // 返回类型待核定
    func xreadgroup(
        group: String,
        groupConsumer: String,
        count!: ?Int64 = None,
        maxcount!: ?Int64 = None,
        maxsize!: ?Int64 = None,
        blockMilliseconds!: ?Int64 = None,
        claimMinIdleTime!: ?Int64 = None,
        noack!: Bool = false,
        streamsKeys: Array<String>,
        streamsIds: Array<String>
    ): ArrayList<StreamRead>  // 返回类型待核定
    func xrevrange(
        key: String,
        end: String,
        start: String,
        count!: ?Int64 = None
    ): ArrayList<StreamEntry>  // 返回类型待核定
    func xsetid(
        key: String,
        lastId: String,
        entriesAdded!: ?Int64 = None,
        maxDeletedId!: ?String = None
    ): Bool
    func xtrim(
        key: String,
        maxlen!: Bool = false,
        minid!: Bool = false,
        equal!: Bool = false,
        approximately!: Bool = false,
        threshold: String,
        limitCount!: ?Int64 = None,
        keepref!: Bool = false,
        delref!: Bool = false,
        acked!: Bool = false
    ): Int64
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
