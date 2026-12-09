# JSON（RedisJSON） · `JsonCommand`

RedisJSON 模块的 `JSON.*` 命令：路径语法、多文档读取（`JSON.MGET`/`JSON.MSET`）、数组/数值原地修改、`JSON.DEBUG` 子命令。

- Redis 命令组：`json`
- 命令数：**25**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `JSON.ARRAPPEND` | `jsonArrappend` | `JSON.ARRAPPEND key path json ...` | O(1) when path is evaluated to a single valu… | `W · 1` | 1.0.0 |
| `JSON.ARRINDEX` | `jsonArrindex` | `JSON.ARRINDEX key path json-value [start [stop]]` | O(N) when path is evaluated to a single valu… | `R · 1` | 1.0.0 |
| `JSON.ARRINSERT` | `jsonArrinsert` | `JSON.ARRINSERT key path index json ...` | O(N) when path is evaluated to a single valu… | `W · 1` | 1.0.0 |
| `JSON.ARRLEN` | `jsonArrlen` | `JSON.ARRLEN key [path]` | O(1) where path is evaluated to a single val… | `R · 1` | 1.0.0 |
| `JSON.ARRPOP` | `jsonArrpop` | `JSON.ARRPOP key [FORMAT STRINGS \| EXPAND1 \| EXPAND] [path [index]]` | O(N) when path is evaluated to a single valu… | `W · 1` | 1.0.0 |
| `JSON.ARRTRIM` | `jsonArrtrim` | `JSON.ARRTRIM key path start stop` | O(N) when path is evaluated to a single valu… | `W · 1` | 1.0.0 |
| `JSON.CLEAR` | `jsonClear` | `JSON.CLEAR key [path]` | O(N) when path is evaluated to a single valu… | `W · 1` | 2.0.0 |
| `JSON.DEBUG` | `jsonDebug` | `JSON.DEBUG MEMORY \| HELP [key] [path]` | N/A | `R · kw:MEMORY` | 1.0.0 |
| `JSON.DEL` | `jsonDel` | `JSON.DEL key [path]` | O(N) when path is evaluated to a single valu… | `W · 1` | 1.0.0 |
| `JSON.FORGET` | `jsonForget` | `JSON.FORGET key [path]` | O(N) when path is evaluated to a single valu… | `W · 1` | 1.0.0 |
| `JSON.GET` | `jsonGet` | `JSON.GET key [INDENT indent] [NEWLINE newline] [SPACE space] [FORMAT STRING \| EXPAND1 \| EXPAND] [path ...]` | O(N) where N is the size of the JSON | `R · 1` | 1.0.0 |
| `JSON.MERGE` | `jsonMerge` | `JSON.MERGE key path json [FORMAT STRING \| JSON \| BSON]` | O(M+N) when path is evaluated to a single va… | `W · 1` | 2.6.0 |
| `JSON.MGET` | `jsonMget` | `JSON.MGET key ... path` | O(M*N) when path is evaluated to a single va… | `R · ` | 1.0.0 |
| `JSON.MSET` | `jsonMset` | `JSON.MSET key path json ...` | O(K*(M+N) ) where k is the number of keys in… | `W · 1,4,…` | 2.6.0 |
| `JSON.NUMINCRBY` | `jsonNumincrby` | `JSON.NUMINCRBY key path number` | O(1) when path is evaluated to a single valu… | `W · 1` | 1.0.0 |
| `JSON.NUMMULTBY` | `jsonNummultby` | `JSON.NUMMULTBY key path number` | O(1) when path is evaluated to a single valu… | `W · 1` | 1.0.0 |
| `JSON.NUMPOWBY` | `jsonNumpowby` | `JSON.NUMPOWBY key path number` | O(1) when path is evaluated to a single valu… | `W · 1` | 1.0.0 |
| `JSON.OBJKEYS` | `jsonObjkeys` | `JSON.OBJKEYS key [path]` | O(1) when path is evaluated to a single valu… | `R · 1` | 1.0.0 |
| `JSON.OBJLEN` | `jsonObjlen` | `JSON.OBJLEN key [path]` | O(1) when path is evaluated to a single valu… | `R · 1` | 1.0.0 |
| `JSON.RESP` | `jsonResp` | `JSON.RESP key [path]` | O(N) when path is evaluated to a single valu… | `R · 1` | 1.0.0 |
| `JSON.SET` | `jsonSet` | `JSON.SET key path json [NX \| XX] [FPHA BF16 \| FP16 \| FP32 \| FP64] [FORMAT STRING \| JSON \| BSON]` | O(M+N) where M is the size of the original v… | `W · 1` | 1.0.0 |
| `JSON.STRAPPEND` | `jsonStrappend` | `JSON.STRAPPEND key [path] json-string` | O(1) when path is evaluated to a single valu… | `W · 1` | 1.0.0 |
| `JSON.STRLEN` | `jsonStrlen` | `JSON.STRLEN key [path]` | O(1) when path is evaluated to a single valu… | `R · 1` | 1.0.0 |
| `JSON.TOGGLE` | `jsonToggle` | `JSON.TOGGLE key path` | O(1) when path is evaluated to a single valu… | `W · 1` | 2.0.0 |
| `JSON.TYPE` | `jsonType` | `JSON.TYPE key [path]` | O(1) when path is evaluated to a single valu… | `R · 1` | 1.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface JsonCommand {
    func jsonArrappend(args: Array<String>): RedisValue
    func jsonArrindex(args: Array<String>): RedisValue
    func jsonArrinsert(args: Array<String>): RedisValue
    func jsonArrlen(args: Array<String>): RedisValue
    func jsonArrpop(args: Array<String>): RedisValue
    func jsonArrtrim(args: Array<String>): RedisValue
    func jsonClear(args: Array<String>): RedisValue
    func jsonDebug(args: Array<String>): RedisValue
    func jsonDel(args: Array<String>): RedisValue
    func jsonForget(args: Array<String>): RedisValue
    func jsonGet(args: Array<String>): RedisValue
    func jsonMerge(args: Array<String>): RedisValue
    func jsonMget(args: Array<String>): RedisValue
    func jsonMset(args: Array<String>): RedisValue
    func jsonNumincrby(args: Array<String>): RedisValue
    func jsonNummultby(args: Array<String>): RedisValue
    func jsonNumpowby(args: Array<String>): RedisValue
    func jsonObjkeys(args: Array<String>): RedisValue
    func jsonObjlen(args: Array<String>): RedisValue
    func jsonResp(args: Array<String>): RedisValue
    func jsonSet(args: Array<String>): RedisValue
    func jsonStrappend(args: Array<String>): RedisValue
    func jsonStrlen(args: Array<String>): RedisValue
    func jsonToggle(args: Array<String>): RedisValue
    func jsonType(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
