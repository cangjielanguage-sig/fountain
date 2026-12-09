# 流（Stream） · `StreamCommand`

流命令，含消费者组管理（`XGROUP`）、组内读取（`XREADGROUP`）、认领（`XCLAIM`/`XAUTOCLAIM`）、8.2 起的删除确认（`XACKDEL`/`XDELEX`）。

- Redis 命令组：`stream`
- 返回类型：已定 **5** 条 / 待核定 **25** 条（`T`）
- 命令数：**30**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `XACK` | `xack` | `XACK key group id ...` | O(1) for each message ID processed | `W · 1` | `Int64` | 5.0.0 |
| `XACKDEL` | `xackdel` | `XACKDEL key group [KEEPREF \| DELREF \| ACKED] IDS numids id ...` | O(1) for each message ID processed | `W · 1` | `T`（待核定） | 8.2.0 |
| `XADD` | `xadd` | `XADD key NOMKSTREAM [KEEPREF \| DELREF \| ACKED] [IDMPAUTO pid \| IDMP pid iid] [MAXLEN \| MINID [= \| ~] threshold [LIMIT count]] * \| id field value ...` | O(1) when adding a new entry, O(N) when trim… | `W · 1` | `T`（待核定） | 5.0.0 |
| `XAUTOCLAIM` | `xautoclaim` | `XAUTOCLAIM key group consumer min-idle-time start [COUNT count] JUSTID` | O(1) if COUNT is small | `W · 1` | `T`（待核定） | 6.2.0 |
| `XCFGSET` | `xcfgset` | `XCFGSET key [IDMP-DURATION idmp-duration] [IDMP-MAXSIZE idmp-maxsize]` | O(1) | `W · 1` | `T`（待核定） | 8.6.0 |
| `XCLAIM` | `xclaim` | `XCLAIM key group consumer min-idle-time id ... [IDLE ms] [TIME unix-time-milliseconds] [RETRYCOUNT count] FORCE JUSTID [LASTID lastid]` | O(log N) with N being the number of messages… | `W · 1` | `T`（待核定） | 5.0.0 |
| `XDEL` | `xdel` | `XDEL key id ...` | O(1) for each single item to delete in the s… | `W · 1` | `Int64` | 5.0.0 |
| `XDELEX` | `xdelex` | `XDELEX key [KEEPREF \| DELREF \| ACKED] IDS numids id ...` | O(1) for each single item to delete in the s… | `W · 1` | `T`（待核定） | 8.2.0 |
| `XGROUP` | `xgroup` | `XGROUP <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 5.0.0 |
| `XGROUP CREATE` | `xgroupCreate` | `XGROUP CREATE key group id \| $ MKSTREAM [ENTRIESREAD entries-read]` | O(1) | `W · 2` | `T`（待核定） | 5.0.0 |
| `XGROUP CREATECONSUMER` | `xgroupCreateconsumer` | `XGROUP CREATECONSUMER key group consumer` | O(1) | `W · 2` | `T`（待核定） | 6.2.0 |
| `XGROUP DELCONSUMER` | `xgroupDelconsumer` | `XGROUP DELCONSUMER key group consumer` | O(1) | `W · 2` | `T`（待核定） | 5.0.0 |
| `XGROUP DESTROY` | `xgroupDestroy` | `XGROUP DESTROY key group` | O(N) where N is the number of entries in the… | `W · 2` | `T`（待核定） | 5.0.0 |
| `XGROUP HELP` | `xgroupHelp` | `XGROUP HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 5.0.0 |
| `XGROUP SETID` | `xgroupSetid` | `XGROUP SETID key group id \| $ [ENTRIESREAD entries-read]` | O(1) | `W · 2` | `T`（待核定） | 5.0.0 |
| `XIDMPRECORD` | `xidmprecord` | `XIDMPRECORD key pid iid stream-id` | O(1) | `W · 1` | `T`（待核定） | 8.6.2 |
| `XINFO` | `xinfo` | `XINFO <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 5.0.0 |
| `XINFO CONSUMERS` | `xinfoConsumers` | `XINFO CONSUMERS key group` | O(1) | `R · 2` | `T`（待核定） | 5.0.0 |
| `XINFO GROUPS` | `xinfoGroups` | `XINFO GROUPS key` | O(1) | `R · 2` | `T`（待核定） | 5.0.0 |
| `XINFO HELP` | `xinfoHelp` | `XINFO HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 5.0.0 |
| `XINFO STREAM` | `xinfoStream` | `XINFO STREAM key [FULL [COUNT count]]` | O(1) | `R · 2` | `T`（待核定） | 5.0.0 |
| `XLEN` | `xlen` | `XLEN key` | O(1) | `R · 1` | `Int64` | 5.0.0 |
| `XNACK` | `xnack` | `XNACK key group SILENT \| FAIL \| FATAL IDS numids id ... [RETRYCOUNT count] FORCE` | O(1) for each message ID processed | `W · 1` | `T`（待核定） | 8.8.0 |
| `XPENDING` | `xpending` | `XPENDING key group [[IDLE min-idle-time] start end count [consumer]]` | O(N) with N being the number of elements ret… | `R · 1` | `HashMap<String, String>` | 5.0.0 |
| `XRANGE` | `xrange` | `XRANGE key start end [COUNT count]` | O(N) with N being the number of elements bei… | `R · 1` | `T`（待核定） | 5.0.0 |
| `XREAD` | `xread` | `XREAD [COUNT count] [MAXCOUNT maxcount] [MAXSIZE maxsize] [BLOCK milliseconds] STREAMS key ... id ...` | — | `RB · kw:STREAMS,(incomplete)` | `T`（待核定） | 5.0.0 |
| `XREADGROUP` | `xreadgroup` | `XREADGROUP GROUP group consumer [COUNT count] [MAXCOUNT maxcount] [MAXSIZE maxsize] [BLOCK milliseconds] [CLAIM min-idle-time] NOACK STREAMS key ... id ...` | For each stream mentioned: O(M) with M being… | `WB · kw:STREAMS,(incomplete)` | `T`（待核定） | 5.0.0 |
| `XREVRANGE` | `xrevrange` | `XREVRANGE key end start [COUNT count]` | O(N) with N being the number of elements ret… | `R · 1` | `T`（待核定） | 5.0.0 |
| `XSETID` | `xsetid` | `XSETID key last-id [ENTRIESADDED entries-added] [MAXDELETEDID max-deleted-id]` | O(1) | `W · 1` | `T`（待核定） | 5.0.0 |
| `XTRIM` | `xtrim` | `XTRIM key MAXLEN \| MINID [= \| ~] threshold [LIMIT count] [KEEPREF \| DELREF \| ACKED]` | O(N) , with N being the number of evicted en… | `W · 1` | `Int64` | 5.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface StreamCommand {
    func xack(args: Array<String>): Int64
    func xackdel(args: Array<String>): T  // 返回类型待核定
    func xadd(args: Array<String>): T  // 返回类型待核定
    func xautoclaim(args: Array<String>): T  // 返回类型待核定
    func xcfgset(args: Array<String>): T  // 返回类型待核定
    func xclaim(args: Array<String>): T  // 返回类型待核定
    func xdel(args: Array<String>): Int64
    func xdelex(args: Array<String>): T  // 返回类型待核定
    func xgroup(args: Array<String>): T  // 返回类型待核定
    func xgroupCreate(args: Array<String>): T  // 返回类型待核定
    func xgroupCreateconsumer(args: Array<String>): T  // 返回类型待核定
    func xgroupDelconsumer(args: Array<String>): T  // 返回类型待核定
    func xgroupDestroy(args: Array<String>): T  // 返回类型待核定
    func xgroupHelp(args: Array<String>): T  // 返回类型待核定
    func xgroupSetid(args: Array<String>): T  // 返回类型待核定
    func xidmprecord(args: Array<String>): T  // 返回类型待核定
    func xinfo(args: Array<String>): T  // 返回类型待核定
    func xinfoConsumers(args: Array<String>): T  // 返回类型待核定
    func xinfoGroups(args: Array<String>): T  // 返回类型待核定
    func xinfoHelp(args: Array<String>): T  // 返回类型待核定
    func xinfoStream(args: Array<String>): T  // 返回类型待核定
    func xlen(args: Array<String>): Int64
    func xnack(args: Array<String>): T  // 返回类型待核定
    func xpending(args: Array<String>): HashMap<String, String>
    func xrange(args: Array<String>): T  // 返回类型待核定
    func xread(args: Array<String>): T  // 返回类型待核定
    func xreadgroup(args: Array<String>): T  // 返回类型待核定
    func xrevrange(args: Array<String>): T  // 返回类型待核定
    func xsetid(args: Array<String>): T  // 返回类型待核定
    func xtrim(args: Array<String>): Int64
}
```

> 骨架统一用 `args: Array<String>` 形态保证 555 条覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
