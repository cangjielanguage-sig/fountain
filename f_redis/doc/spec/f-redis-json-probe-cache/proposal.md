# Proposal: f_redis JSON 对象读写命令能力探测缓存

## Why

`f_redis/src/command/command.cj` 中 `readObjectFromJson` / `writeObjectFromJson` 每次调用都会先尝试 `JSON.GET` / `JSON.SET`，并在服务端返回 `unknown command` 时回退 `GET` / `GETEX` / `SET`。在未加载 RedisJSON 的部署里，每次对象读写都要额外经历一次服务端错误往返；需要把「JSON 命令是否可用」的探测结果进程级缓存下来，同时保持首次探测与回退语义、并发安全以及既有全部测试兼容。

## What Changes

- 在 `command.cj` 增加文件级状态 `private let hasJsonCmd = AtomicInt8(0)`：`0` 表示尚未判定，`1` 表示支持 JSON 命令，`2` 表示不支持。
- `readObjectFromJson` / `writeObjectFromJson` 按状态分派：
  - `0`：沿用现有探测逻辑；`jsonGet` / `jsonSet` 成功后通过原子 CAS 置 `1`；捕获到对应 `JSON.GET` / `JSON.SET` 的 `unknown command` 后通过原子 CAS 置 `2` 并回退；其它服务端错误原样抛出且不改变状态。
  - `1`：立即直接走 `jsonGet` / `jsonSet` 路径，不再执行异常探测。
  - `2`：立即直接走 `get` / `getex` 与 `set` 路径，不再尝试任何 `JSON.*` 命令。
- 并发首次探测使用 `AtomicInt8` 的 `load` / `compareAndSwap`，只允许 `0 → 1` 或 `0 → 2` 一次生效，并发请求的结果收敛到同一状态；对外可见行为与现有实现等价，仅减少已判定后的探测往返。
- 提供模块内可见（非 `public`）的测试复位入口，供包内及同模块跨包测试把状态复位为 `0`，不新增公开 API、不改变 `cangjie` 命令签名与覆盖计数。
- 生成器 `f_redis/scripts/gen_commands.py` 的 `command_root` 同步输出状态、探测分派与复位入口，保持 `--check-cj` / `--check` / `--check-snapshot` 通过。
- 补充单元测试覆盖 `0 → 1`、`0 → 2`、已判定后不再调用 `JSON.*`、普通服务端错误不改变状态、并发首次探测收敛、状态复位与既有 411 条基线测试（含 `SingleClient` / `ClientPool` / `ClusterClient` / 真实冒烟相关用例）兼容；同步更新既有用例中断言探测次数的部分。
- 同步文档：`f_redis/README.md`、`README_en.md`、`doc/02-命令接口规范.md`、`doc/04-连接池设计.md`、`doc/05-Sentinel设计.md`、`doc/06-Cluster设计.md`、`scripts/README.md`。

## Capabilities

### New Capabilities

无。

### Modified Capabilities

- `f-redis/command-api`: 对象 JSON 读写的 JSON 命令能力探测由按次探测改为进程级三态缓存，规定状态转换、并发原子性、错误不改变状态与已判定后路径直走的行为契约。

## Impact

- **代码**：`f_redis/scripts/gen_commands.py`（`command_root` 模板）与生成物 `f_redis/src/command/command.cj`。
- **测试**：`f_redis/src/client/SingleClient_objectjson_test.cj`、新增探测缓存与并发测试文件；`f_redis/src/pool/ClientPool_objectjson_test.cj`、`f_redis/src/cluster/ClusterClient_objectjson_test.cj`、`f_redis/src/command/Command_test.cj`、`f_redis/src/integration/RealRedisSmoke_test.cj` 增加状态复位与兼容调整。
- **文档**：上述 README 中英与设计/接口文档、`scripts/README.md`；变更规划产物同步副本到 `f_redis/doc/spec/f-redis-json-probe-cache/`。
- **公开 API**：不变；不新增/修改 `Command` 方法签名，不改变 614 命令方法与签名基线。
- **兼容性**：既有全部测试（411 条基线，及其后新增用例）保持通过；单进程内 RedisJSON 可用性视为稳定，状态一旦判定不再回退重新探测。
- **依赖/配置/版本**：不新增依赖、不新增配置项、不修改模块版本号。
