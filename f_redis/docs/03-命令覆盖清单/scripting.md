# 脚本（Scripting） · `ScriptingCommand`

Lua 脚本与函数（`EVAL` 家族、`SCRIPT`、`FUNCTION`、`FCALL`）。集群下脚本的所有键必须同槽/同环节点。

- Redis 命令组：`scripting`
- 返回类型：已定 **4** 条 / 待核定 **19** 条（`T`）
- 命令数：**23**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `EVAL` | `eval` | `EVAL script numkeys [key ...] [arg ...]` | Depends on the script that is executed. | `S · num@2,key@3,+1` | `T`（待核定） | 2.6.0 |
| `EVALSHA` | `evalsha` | `EVALSHA sha1 numkeys [key ...] [arg ...]` | Depends on the script that is executed. | `S · num@2,key@3,+1` | `T`（待核定） | 2.6.0 |
| `EVALSHA_RO` | `evalshaRo` | `EVALSHA_RO sha1 numkeys [key ...] [arg ...]` | Depends on the script that is executed. | `RS · num@2,key@3,+1` | `T`（待核定） | 7.0.0 |
| `EVAL_RO` | `evalRo` | `EVAL_RO script numkeys [key ...] [arg ...]` | Depends on the script that is executed. | `RS · num@2,key@3,+1` | `T`（待核定） | 7.0.0 |
| `FCALL` | `fcall` | `FCALL function numkeys [key ...] [arg ...]` | Depends on the function that is executed. | `S · num@2,key@3,+1` | `T`（待核定） | 7.0.0 |
| `FCALL_RO` | `fcallRo` | `FCALL_RO function numkeys [key ...] [arg ...]` | Depends on the function that is executed. | `RS · num@2,key@3,+1` | `T`（待核定） | 7.0.0 |
| `FUNCTION` | `function` | `FUNCTION <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 7.0.0 |
| `FUNCTION DELETE` | `functionDelete` | `FUNCTION DELETE library-name` | O(1) | `WS · —` | `T`（待核定） | 7.0.0 |
| `FUNCTION DUMP` | `functionDump` | `FUNCTION DUMP <见官方文档>` | O(N) where N is the number of functions | `S · —` | `T`（待核定） | 7.0.0 |
| `FUNCTION FLUSH` | `functionFlush` | `FUNCTION FLUSH [ASYNC \| SYNC]` | O(N) where N is the number of functions dele… | `WS · —` | `Bool` | 7.0.0 |
| `FUNCTION HELP` | `functionHelp` | `FUNCTION HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 7.0.0 |
| `FUNCTION KILL` | `functionKill` | `FUNCTION KILL <见官方文档>` | O(1) | `S · —` | `T`（待核定） | 7.0.0 |
| `FUNCTION LIST` | `functionList` | `FUNCTION LIST [LIBRARYNAME library-name-pattern] WITHCODE` | O(N) where N is the number of functions | `S · —` | `T`（待核定） | 7.0.0 |
| `FUNCTION LOAD` | `functionLoad` | `FUNCTION LOAD REPLACE function-code` | O(1) (considering compilation time is redund… | `WS · —` | `String` | 7.0.0 |
| `FUNCTION RESTORE` | `functionRestore` | `FUNCTION RESTORE serialized-value [FLUSH \| APPEND \| REPLACE]` | O(N) where N is the number of functions on t… | `WS · —` | `T`（待核定） | 7.0.0 |
| `FUNCTION STATS` | `functionStats` | `FUNCTION STATS <见官方文档>` | O(1) | `S · —` | `T`（待核定） | 7.0.0 |
| `SCRIPT` | `script` | `SCRIPT <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 2.6.0 |
| `SCRIPT DEBUG` | `scriptDebug` | `SCRIPT DEBUG YES \| SYNC \| NO` | O(1) | `S · —` | `T`（待核定） | 3.2.0 |
| `SCRIPT EXISTS` | `scriptExists` | `SCRIPT EXISTS sha1 ...` | O(N) with N being the number of scripts to c… | `S · —` | `T`（待核定） | 2.6.0 |
| `SCRIPT FLUSH` | `scriptFlush` | `SCRIPT FLUSH [ASYNC \| SYNC]` | O(N) with N being the number of scripts in c… | `S · —` | `Bool` | 2.6.0 |
| `SCRIPT HELP` | `scriptHelp` | `SCRIPT HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 5.0.0 |
| `SCRIPT KILL` | `scriptKill` | `SCRIPT KILL <见官方文档>` | O(1) | `S · —` | `T`（待核定） | 2.6.0 |
| `SCRIPT LOAD` | `scriptLoad` | `SCRIPT LOAD script` | O(N) with N being the length in bytes of the… | `S · —` | `String` | 2.6.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ScriptingCommand {
    func eval(args: Array<String>): T  // 返回类型待核定
    func evalsha(args: Array<String>): T  // 返回类型待核定
    func evalshaRo(args: Array<String>): T  // 返回类型待核定
    func evalRo(args: Array<String>): T  // 返回类型待核定
    func fcall(args: Array<String>): T  // 返回类型待核定
    func fcallRo(args: Array<String>): T  // 返回类型待核定
    func function(args: Array<String>): T  // 返回类型待核定
    func functionDelete(args: Array<String>): T  // 返回类型待核定
    func functionDump(args: Array<String>): T  // 返回类型待核定
    func functionFlush(args: Array<String>): Bool
    func functionHelp(args: Array<String>): T  // 返回类型待核定
    func functionKill(args: Array<String>): T  // 返回类型待核定
    func functionList(args: Array<String>): T  // 返回类型待核定
    func functionLoad(args: Array<String>): String
    func functionRestore(args: Array<String>): T  // 返回类型待核定
    func functionStats(args: Array<String>): T  // 返回类型待核定
    func script(args: Array<String>): T  // 返回类型待核定
    func scriptDebug(args: Array<String>): T  // 返回类型待核定
    func scriptExists(args: Array<String>): T  // 返回类型待核定
    func scriptFlush(args: Array<String>): Bool
    func scriptHelp(args: Array<String>): T  // 返回类型待核定
    func scriptKill(args: Array<String>): T  // 返回类型待核定
    func scriptLoad(args: Array<String>): String
}
```

> 骨架统一用 `args: Array<String>` 形态保证 555 条覆盖；返回类型只用仓颉侧类型（`String`/`Int64`/`Float64`/`Bool`/
> `ArrayList<T>`/`HashMap<K,V>`/`HashSet<T>`/`JsonValue`），`RedisValue` 只作内部类型，不出现在公开签名。
> 标 `T` 的条目返回类型待逐条核定；具名参数版本按 02 文档 4.3 写入独立的 `*_typed.cj`。
