# 脚本（Scripting） · `ScriptingCommand`

Lua 脚本与函数（`EVAL` 家族、`SCRIPT`、`FUNCTION`、`FCALL`）。集群下脚本的所有键必须同槽/同环节点。

- Redis 命令组：`scripting`
- 命令数：**23**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `EVAL` | `eval` | `EVAL script numkeys [key ...] [arg ...]` | Depends on the script that is executed. | `S · num@2,key@3,+1` | 2.6.0 |
| `EVALSHA` | `evalsha` | `EVALSHA sha1 numkeys [key ...] [arg ...]` | Depends on the script that is executed. | `S · num@2,key@3,+1` | 2.6.0 |
| `EVALSHA_RO` | `evalshaRo` | `EVALSHA_RO sha1 numkeys [key ...] [arg ...]` | Depends on the script that is executed. | `RS · num@2,key@3,+1` | 7.0.0 |
| `EVAL_RO` | `evalRo` | `EVAL_RO script numkeys [key ...] [arg ...]` | Depends on the script that is executed. | `RS · num@2,key@3,+1` | 7.0.0 |
| `FCALL` | `fcall` | `FCALL function numkeys [key ...] [arg ...]` | Depends on the function that is executed. | `S · num@2,key@3,+1` | 7.0.0 |
| `FCALL_RO` | `fcallRo` | `FCALL_RO function numkeys [key ...] [arg ...]` | Depends on the function that is executed. | `RS · num@2,key@3,+1` | 7.0.0 |
| `FUNCTION` | `function` | `FUNCTION <见官方文档>` | Depends on subcommand. | `— · —` | 7.0.0 |
| `FUNCTION DELETE` | `functionDelete` | `FUNCTION DELETE library-name` | O(1) | `WS · —` | 7.0.0 |
| `FUNCTION DUMP` | `functionDump` | `FUNCTION DUMP <见官方文档>` | O(N) where N is the number of functions | `S · —` | 7.0.0 |
| `FUNCTION FLUSH` | `functionFlush` | `FUNCTION FLUSH [ASYNC \| SYNC]` | O(N) where N is the number of functions dele… | `WS · —` | 7.0.0 |
| `FUNCTION HELP` | `functionHelp` | `FUNCTION HELP <见官方文档>` | O(1) | `— · —` | 7.0.0 |
| `FUNCTION KILL` | `functionKill` | `FUNCTION KILL <见官方文档>` | O(1) | `S · —` | 7.0.0 |
| `FUNCTION LIST` | `functionList` | `FUNCTION LIST [LIBRARYNAME library-name-pattern] WITHCODE` | O(N) where N is the number of functions | `S · —` | 7.0.0 |
| `FUNCTION LOAD` | `functionLoad` | `FUNCTION LOAD REPLACE function-code` | O(1) (considering compilation time is redund… | `WS · —` | 7.0.0 |
| `FUNCTION RESTORE` | `functionRestore` | `FUNCTION RESTORE serialized-value [FLUSH \| APPEND \| REPLACE]` | O(N) where N is the number of functions on t… | `WS · —` | 7.0.0 |
| `FUNCTION STATS` | `functionStats` | `FUNCTION STATS <见官方文档>` | O(1) | `S · —` | 7.0.0 |
| `SCRIPT` | `script` | `SCRIPT <见官方文档>` | Depends on subcommand. | `— · —` | 2.6.0 |
| `SCRIPT DEBUG` | `scriptDebug` | `SCRIPT DEBUG YES \| SYNC \| NO` | O(1) | `S · —` | 3.2.0 |
| `SCRIPT EXISTS` | `scriptExists` | `SCRIPT EXISTS sha1 ...` | O(N) with N being the number of scripts to c… | `S · —` | 2.6.0 |
| `SCRIPT FLUSH` | `scriptFlush` | `SCRIPT FLUSH [ASYNC \| SYNC]` | O(N) with N being the number of scripts in c… | `S · —` | 2.6.0 |
| `SCRIPT HELP` | `scriptHelp` | `SCRIPT HELP <见官方文档>` | O(1) | `— · —` | 5.0.0 |
| `SCRIPT KILL` | `scriptKill` | `SCRIPT KILL <见官方文档>` | O(1) | `S · —` | 2.6.0 |
| `SCRIPT LOAD` | `scriptLoad` | `SCRIPT LOAD script` | O(N) with N being the length in bytes of the… | `S · —` | 2.6.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ScriptingCommand {
    func eval(args: Array<String>): RedisValue
    func evalsha(args: Array<String>): RedisValue
    func evalshaRo(args: Array<String>): RedisValue
    func evalRo(args: Array<String>): RedisValue
    func fcall(args: Array<String>): RedisValue
    func fcallRo(args: Array<String>): RedisValue
    func function(args: Array<String>): RedisValue
    func functionDelete(args: Array<String>): RedisValue
    func functionDump(args: Array<String>): RedisValue
    func functionFlush(args: Array<String>): RedisValue
    func functionHelp(args: Array<String>): RedisValue
    func functionKill(args: Array<String>): RedisValue
    func functionList(args: Array<String>): RedisValue
    func functionLoad(args: Array<String>): RedisValue
    func functionRestore(args: Array<String>): RedisValue
    func functionStats(args: Array<String>): RedisValue
    func script(args: Array<String>): RedisValue
    func scriptDebug(args: Array<String>): RedisValue
    func scriptExists(args: Array<String>): RedisValue
    func scriptFlush(args: Array<String>): RedisValue
    func scriptHelp(args: Array<String>): RedisValue
    func scriptKill(args: Array<String>): RedisValue
    func scriptLoad(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
