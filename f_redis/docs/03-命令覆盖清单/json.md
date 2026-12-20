# JSON（RedisJSON） · `JsonCommand`

RedisJSON 模块的 `JSON.*` 命令：路径语法、多文档读取（`JSON.MGET`/`JSON.MSET`）、数组/数值原地修改、`JSON.DEBUG` 子命令。

- Redis 命令组：`json`
- 返回类型：已定 **25** 条 / 待核定 **0** 条（`T`）
- 命令数：**25**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `JSON.ARRAPPEND` | `jsonArrappend` | `JSON.ARRAPPEND key path json ...` | O(1) when path is evaluated to a single valu… | `W · 1` | `?JsonValue` | 1.0.0 |
| `JSON.ARRINDEX` | `jsonArrindex` | `JSON.ARRINDEX key path json-value [start [stop]]` | O(N) when path is evaluated to a single valu… | `R · 1` | `?JsonValue` | 1.0.0 |
| `JSON.ARRINSERT` | `jsonArrinsert` | `JSON.ARRINSERT key path index json ...` | O(N) when path is evaluated to a single valu… | `W · 1` | `?JsonValue` | 1.0.0 |
| `JSON.ARRLEN` | `jsonArrlen` | `JSON.ARRLEN key [path]` | O(1) where path is evaluated to a single val… | `R · 1` | `?JsonValue` | 1.0.0 |
| `JSON.ARRPOP` | `jsonArrpop` | `JSON.ARRPOP key [FORMAT STRINGS \| EXPAND1 \| EXPAND] [path [index]]` | O(N) when path is evaluated to a single valu… | `W · 1` | `?JsonValue` | 1.0.0 |
| `JSON.ARRTRIM` | `jsonArrtrim` | `JSON.ARRTRIM key path start stop` | O(N) when path is evaluated to a single valu… | `W · 1` | `?JsonValue` | 1.0.0 |
| `JSON.CLEAR` | `jsonClear` | `JSON.CLEAR key [path]` | O(N) when path is evaluated to a single valu… | `W · 1` | `?JsonValue` | 2.0.0 |
| `JSON.DEBUG` | `jsonDebug` | `JSON.DEBUG MEMORY \| HELP [key] [path]` | N/A | `R · kw:MEMORY` | `?JsonValue` | 1.0.0 |
| `JSON.DEL` | `jsonDel` | `JSON.DEL key [path]` | O(N) when path is evaluated to a single valu… | `W · 1` | `?JsonValue` | 1.0.0 |
| `JSON.FORGET` | `jsonForget` | `JSON.FORGET key [path]` | O(N) when path is evaluated to a single valu… | `W · 1` | `?JsonValue` | 1.0.0 |
| `JSON.GET` | `jsonGet` | `JSON.GET key [INDENT indent] [NEWLINE newline] [SPACE space] [FORMAT STRING \| EXPAND1 \| EXPAND] [path ...]` | O(N) where N is the size of the JSON | `R · 1` | `?JsonValue` | 1.0.0 |
| `JSON.MERGE` | `jsonMerge` | `JSON.MERGE key path json [FORMAT STRING \| JSON \| BSON]` | O(M+N) when path is evaluated to a single va… | `W · 1` | `?JsonValue` | 2.6.0 |
| `JSON.MGET` | `jsonMget` | `JSON.MGET key ... path` | O(M*N) when path is evaluated to a single va… | `R · ` | `?JsonValue` | 1.0.0 |
| `JSON.MSET` | `jsonMset` | `JSON.MSET key path json ...` | O(K*(M+N) ) where k is the number of keys in… | `W · 1,4,…` | `?JsonValue` | 2.6.0 |
| `JSON.NUMINCRBY` | `jsonNumincrby` | `JSON.NUMINCRBY key path number` | O(1) when path is evaluated to a single valu… | `W · 1` | `?JsonValue` | 1.0.0 |
| `JSON.NUMMULTBY` | `jsonNummultby` | `JSON.NUMMULTBY key path number` | O(1) when path is evaluated to a single valu… | `W · 1` | `?JsonValue` | 1.0.0 |
| `JSON.NUMPOWBY` | `jsonNumpowby` | `JSON.NUMPOWBY key path number` | O(1) when path is evaluated to a single valu… | `W · 1` | `?JsonValue` | 1.0.0 |
| `JSON.OBJKEYS` | `jsonObjkeys` | `JSON.OBJKEYS key [path]` | O(1) when path is evaluated to a single valu… | `R · 1` | `?JsonValue` | 1.0.0 |
| `JSON.OBJLEN` | `jsonObjlen` | `JSON.OBJLEN key [path]` | O(1) when path is evaluated to a single valu… | `R · 1` | `?JsonValue` | 1.0.0 |
| `JSON.RESP` | `jsonResp` | `JSON.RESP key [path]` | O(N) when path is evaluated to a single valu… | `R · 1` | `?JsonValue` | 1.0.0 |
| `JSON.SET` | `jsonSet` | `JSON.SET key path json [NX \| XX] [FPHA BF16 \| FP16 \| FP32 \| FP64] [FORMAT STRING \| JSON \| BSON]` | O(M+N) where M is the size of the original v… | `W · 1` | `?JsonValue` | 1.0.0 |
| `JSON.STRAPPEND` | `jsonStrappend` | `JSON.STRAPPEND key [path] json-string` | O(1) when path is evaluated to a single valu… | `W · 1` | `?JsonValue` | 1.0.0 |
| `JSON.STRLEN` | `jsonStrlen` | `JSON.STRLEN key [path]` | O(1) when path is evaluated to a single valu… | `R · 1` | `?JsonValue` | 1.0.0 |
| `JSON.TOGGLE` | `jsonToggle` | `JSON.TOGGLE key path` | O(1) when path is evaluated to a single valu… | `W · 1` | `?JsonValue` | 2.0.0 |
| `JSON.TYPE` | `jsonType` | `JSON.TYPE key [path]` | O(1) when path is evaluated to a single valu… | `R · 1` | `?JsonValue` | 1.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface JsonCommand {
    func jsonArrappend(key: String, path: String, jsons: Array<String>): ?JsonValue
    func jsonArrindex(
        key: String,
        path: String,
        jsonValue: String,
        start!: ?Int64 = None,
        stop!: ?Int64 = None
    ): ?JsonValue
    func jsonArrinsert(
        key: String,
        path: String,
        index: Int64,
        jsons: Array<String>
    ): ?JsonValue
    func jsonArrlen(key: String, path!: ?String = None): ?JsonValue
    func jsonArrpop(
        key: String,
        formatSTRINGS!: Bool = false,
        formatEXPAND1!: Bool = false,
        formatEXPAND!: Bool = false,
        path!: ?String = None,
        index!: ?Int64 = None
    ): ?JsonValue
    func jsonArrtrim(
        key: String,
        path: String,
        start: Int64,
        stop: Int64
    ): ?JsonValue
    func jsonClear(key: String, path!: ?String = None): ?JsonValue
    func jsonDebug(
        memory!: Bool = false,
        help!: Bool = false,
        key!: ?String = None,
        path!: ?String = None
    ): ?JsonValue
    func jsonDel(key: String, path!: ?String = None): ?JsonValue
    func jsonForget(key: String, path!: ?String = None): ?JsonValue
    func jsonGet(
        key: String,
        indent!: ?String = None,
        newline!: ?String = None,
        space!: ?String = None,
        formatSTRING!: Bool = false,
        formatEXPAND1!: Bool = false,
        formatEXPAND!: Bool = false,
        paths!: Array<String> = []
    ): ?JsonValue
    func jsonMerge(
        key: String,
        path: String,
        json: String,
        formatSTRING!: Bool = false,
        formatJSON!: Bool = false,
        formatBSON!: Bool = false
    ): ?JsonValue
    func jsonMget(keys: Array<String>, path: String): ?JsonValue
    func jsonMset(triplets: Array<(String, String, String)>): ?JsonValue
    func jsonNumincrby(key: String, path: String, number: Float64): ?JsonValue
    func jsonNummultby(key: String, path: String, number: Float64): ?JsonValue
    func jsonNumpowby(key: String, path: String, number: Float64): ?JsonValue
    func jsonObjkeys(key: String, path!: ?String = None): ?JsonValue
    func jsonObjlen(key: String, path!: ?String = None): ?JsonValue
    func jsonResp(key: String, path!: ?String = None): ?JsonValue
    func jsonSet(
        key: String,
        path: String,
        json: String,
        nx!: Bool = false,
        xx!: Bool = false,
        fphaBF16!: Bool = false,
        fphaFP16!: Bool = false,
        fphaFP32!: Bool = false,
        fphaFP64!: Bool = false,
        formatSTRING!: Bool = false,
        formatJSON!: Bool = false,
        formatBSON!: Bool = false
    ): ?JsonValue
    func jsonStrappend(key: String, path!: ?String = None, jsonString: String): ?JsonValue
    func jsonStrlen(key: String, path!: ?String = None): ?JsonValue
    func jsonToggle(key: String, path: String): ?JsonValue
    func jsonType(key: String, path!: ?String = None): ?JsonValue
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
