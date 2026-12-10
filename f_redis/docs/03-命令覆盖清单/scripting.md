# 脚本（Scripting） · `ScriptingCommand`

Lua 脚本与函数（`EVAL` 家族、`SCRIPT`、`FUNCTION`、`FCALL`）。集群下脚本的所有键必须同槽/同环节点。

- Redis 命令组：`scripting`
- 返回类型：已定 **13** 条 / 待核定 **10** 条（`T`）
- 命令数：**23**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `EVAL` | `eval` | `EVAL script numkeys [key ...] [arg ...]` | Depends on the script that is executed. | `S · num@2,key@3,+1` | `LuaValue`（待核定） | 2.6.0 |
| `EVALSHA` | `evalsha` | `EVALSHA sha1 numkeys [key ...] [arg ...]` | Depends on the script that is executed. | `S · num@2,key@3,+1` | `LuaValue`（待核定） | 2.6.0 |
| `EVALSHA_RO` | `evalshaRo` | `EVALSHA_RO sha1 numkeys [key ...] [arg ...]` | Depends on the script that is executed. | `RS · num@2,key@3,+1` | `LuaValue`（待核定） | 7.0.0 |
| `EVAL_RO` | `evalRo` | `EVAL_RO script numkeys [key ...] [arg ...]` | Depends on the script that is executed. | `RS · num@2,key@3,+1` | `LuaValue`（待核定） | 7.0.0 |
| `FCALL` | `fcall` | `FCALL function numkeys [key ...] [arg ...]` | Depends on the function that is executed. | `S · num@2,key@3,+1` | `LuaValue`（待核定） | 7.0.0 |
| `FCALL_RO` | `fcallRo` | `FCALL_RO function numkeys [key ...] [arg ...]` | Depends on the function that is executed. | `RS · num@2,key@3,+1` | `LuaValue`（待核定） | 7.0.0 |
| `FUNCTION` | `function` | `FUNCTION <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 7.0.0 |
| `FUNCTION DELETE` | `functionDelete` | `FUNCTION DELETE library-name` | O(1) | `WS · —` | `Bool` | 7.0.0 |
| `FUNCTION DUMP` | `functionDump` | `FUNCTION DUMP <见官方文档>` | O(N) where N is the number of functions | `S · —` | `Array<Byte>` | 7.0.0 |
| `FUNCTION FLUSH` | `functionFlush` | `FUNCTION FLUSH [ASYNC \| SYNC]` | O(N) where N is the number of functions dele… | `WS · —` | `Bool` | 7.0.0 |
| `FUNCTION HELP` | `functionHelp` | `FUNCTION HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 7.0.0 |
| `FUNCTION KILL` | `functionKill` | `FUNCTION KILL <见官方文档>` | O(1) | `S · —` | `Bool` | 7.0.0 |
| `FUNCTION LIST` | `functionList` | `FUNCTION LIST [LIBRARYNAME library-name-pattern] WITHCODE` | O(N) where N is the number of functions | `S · —` | `ArrayList<HashMap<String, String>>`（待核定） | 7.0.0 |
| `FUNCTION LOAD` | `functionLoad` | `FUNCTION LOAD REPLACE function-code` | O(1) (considering compilation time is redund… | `WS · —` | `String` | 7.0.0 |
| `FUNCTION RESTORE` | `functionRestore` | `FUNCTION RESTORE serialized-value [FLUSH \| APPEND \| REPLACE]` | O(N) where N is the number of functions on t… | `WS · —` | `Bool` | 7.0.0 |
| `FUNCTION STATS` | `functionStats` | `FUNCTION STATS <见官方文档>` | O(1) | `S · —` | `HashMap<String, String>`（待核定） | 7.0.0 |
| `SCRIPT` | `script` | `SCRIPT <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 2.6.0 |
| `SCRIPT DEBUG` | `scriptDebug` | `SCRIPT DEBUG YES \| SYNC \| NO` | O(1) | `S · —` | `Bool` | 3.2.0 |
| `SCRIPT EXISTS` | `scriptExists` | `SCRIPT EXISTS sha1 ...` | O(N) with N being the number of scripts to c… | `S · —` | `ArrayList<Bool>` | 2.6.0 |
| `SCRIPT FLUSH` | `scriptFlush` | `SCRIPT FLUSH [ASYNC \| SYNC]` | O(N) with N being the number of scripts in c… | `S · —` | `Bool` | 2.6.0 |
| `SCRIPT HELP` | `scriptHelp` | `SCRIPT HELP <见官方文档>` | O(1) | `— · —` | `ArrayList<String>` | 5.0.0 |
| `SCRIPT KILL` | `scriptKill` | `SCRIPT KILL <见官方文档>` | O(1) | `S · —` | `Bool` | 2.6.0 |
| `SCRIPT LOAD` | `scriptLoad` | `SCRIPT LOAD script` | O(N) with N being the length in bytes of the… | `S · —` | `String` | 2.6.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ScriptingCommand {
    func eval(script: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue  // 返回类型待核定
    func evalsha(sha1: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue  // 返回类型待核定
    func evalshaRo(sha1: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue  // 返回类型待核定
    func evalRo(script: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue  // 返回类型待核定
    func fcall(function: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue  // 返回类型待核定
    func fcallRo(
        function: String,
        keys!: Array<String> = [],
        args!: Array<String> = []
    ): LuaValue  // 返回类型待核定
    // 容器命令兜底：子命令均已具名方法
    func function(args: Array<String>): T  // 返回类型待核定
    func functionDelete(libraryName: String): Bool
    func functionDump(): Array<Byte>
    func functionFlush(async!: Bool = false, sync!: Bool = false): Bool
    func functionHelp(): ArrayList<String>
    func functionKill(): Bool
    func functionList(
        libraryNamePattern!: ?String = None,
        withcode!: Bool = false
    ): ArrayList<HashMap<String, String>>  // 返回类型待核定
    func functionLoad(replace!: Bool = false, functionCode: String): String
    func functionRestore(
        serializedValue: String,
        flush!: Bool = false,
        append!: Bool = false,
        replace!: Bool = false
    ): Bool
    func functionStats(): HashMap<String, String>  // 返回类型待核定
    // 容器命令兜底：子命令均已具名方法
    func script(args: Array<String>): T  // 返回类型待核定
    func scriptDebug(yes!: Bool = false, sync!: Bool = false, no!: Bool = false): Bool
    func scriptExists(sha1s: Array<String>): ArrayList<Bool>
    func scriptFlush(async!: Bool = false, sync!: Bool = false): Bool
    func scriptHelp(): ArrayList<String>
    func scriptKill(): Bool
    func scriptLoad(script: String): String
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
