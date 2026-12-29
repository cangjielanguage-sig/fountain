# Design: f_redis JSON 对象读写能力探测缓存

## Context

- `f_redis/src/command/command.cj` 由 `f_redis/scripts/gen_commands.py` 的 `command_root` 与 `OBJECT_JSON_HELPERS` 生成；`--check-cj` 会在临时目录重新生成并逐字节比对 `src/command`（`Command_test.cj` 除外），因此实现必须改生成器模板并同步生成物。
- 现有 `readObjectFromJson` / `writeObjectFromJson` 每次调用都尝试 `JSON.GET` / `JSON.SET`，仅在 `RedisErrorException` 消息同时含 `unknown command` 与对应 `JSON.*` 命令名时回退到字符串命令。`Command.getObjectFromJson` 六个默认方法被 `SingleClient`、各池、`ClusterClient`、`SentinelClient`、`StaticSentinelClient` 与 `UnavailableNodeCommand` 共用。
- 目标状态为文件级 `private let hasJsonCmd = AtomicInt8(0)`（`0 = 未判定`、`1 = 支持 JSON 命令`、`2 = 不支持`），位于 `fountain::f_redis.command` 包内；所有 `Command` 实现共享同一进程级探测结果。
- Cangjie 可见性：`private` 仅当前文件；`internal` 仅当前包及子包；`protected` 为模块内可见；`public` 为模块内外可见。`f_redis` 的测试分布在 `fountain::f_redis.client`、`.pool`、`.cluster`、`.integration` 等兄弟包，若要跨包调用复位入口且不进入公开 API，必须使用 `protected`（不是 `public`）。
- 既有对象 JSON 测试依赖「每次调用都重新探测」：`SingleClient_objectjson_test.cj`、`ClientPool_objectjson_test.cj`、`ClusterClient_objectjson_test.cj`、`Command_test.cj`、`RealRedisSmoke_test.cj`（后两者用于占位命令/真实 Redis 回退）。引入进程级状态后这些用例共享状态，必须逐用例复位并更新探测次数断言，才能兼容既有 411 条基线及当前全部测试。

## Goals / Non-Goals

**Goals:**

- 用 `AtomicInt8` 实现三态探测缓存，首次探测成功后缓存 JSON 可用，unknown command 后缓存不可用，后续调用直达对应路径。
- 首次探测仅通过 `compareAndSwap(0, 1)` / `compareAndSwap(0, 2)` 转换，保证并发首次探测结果收敛为单一状态。
- 保持六个 `getObjectFromJson` 公开签名、TTL/supplier/解析失败/占位命令语义、命令覆盖计数（614）与签名基线不变。
- 提供非公开的测试复位入口，使既有测试与新测试可确定性隔离。
- 生成器三项校验与全部单元测试/真实冒烟保持通过；相关文档与 `f_redis/doc/spec/f-redis-json-probe-cache/` 副本同步。

**Non-Goals:**

- 不新增公开 API、不新增依赖/配置项、不改版本号。
- 不处理集群中不同节点 RedisJSON 能力不一致的情况（全局状态按进程唯一结果生效，见 Risks）。
- 不改变 `JSON.GET` / `JSON.SET` / `GET` / `GETEX` / `SET` / `EXPIRE` / `EXPIREAT` 的参数与回复转换。
- 不做运行时周期性重新探测或 TTL 失效（状态为终态）。

## Decisions

### D1. 状态与转换：仅从 `0` 原子转换一次，终态为 `1` 或 `2`

```cangjie
private let hasJsonCmd = AtomicInt8(0)

protected func resetHasJsonCmdForTest(): Unit {
    hasJsonCmd.store(0)
}
```

- 成功调用 `jsonGet` 或 `jsonSet` 后：`hasJsonCmd.compareAndSwap(0, 1)`（忽略返回值；若已被并发置为 `2` 则保持先判定结果）。
- 捕获 `RedisErrorException` 且 `isUnknownJsonCommand(e, "JSON.GET"/"JSON.SET")` 后：`hasJsonCmd.compareAndSwap(0, 2)`，随后执行字符串回退。
- 捕获到其它 `RedisErrorException`（如 `WRONGTYPE`）或 `ConnectionException`/`UnavailableNodeException`：原样抛出，不调用 CAS、不改变状态。
- `1` 与 `2` 为终态：已判定后不重新探测；仅测试复位入口把状态写回 `0`。终态设计使状态读取只需一次 `load()`，并避免并发场景下状态抖动。

### D2. 读取路径分派：状态直走，未判定保持既有探测

抽取不涉及探测的 JSON 读取收尾逻辑（原 `match (jsonValue)` + `refreshExpire` + `decodeObject`），按状态分派：

```cangjie
private func readObjectFromJson<T>(cmd: Command, key: String, expireSeconds: ?Int64,
                                   expireAtUnixSeconds: ?Int64): ?T where T <: DataFields<T> {
    let state = hasJsonCmd.load()
    if (state == 2) {
        return readStringObject<T>(cmd, key, expireSeconds, expireAtUnixSeconds)
    }
    if (state == 1) {
        return readJsonObject<T>(cmd, key, expireSeconds, expireAtUnixSeconds)
    }
    var jsonValue: ?JsonValue
    try {
        jsonValue = cmd.jsonGet(key, indent: None, newline: None, space: None,
                                formatSTRING: false, formatEXPAND1: false, formatEXPAND: false, paths: [])
    } catch (e: RedisErrorException) {
        if (!isUnknownJsonCommand(e, "JSON.GET")) {
            throw e
        }
        let _ = hasJsonCmd.compareAndSwap(0, 2)
        return readStringObject<T>(cmd, key, expireSeconds, expireAtUnixSeconds)
    }
    let _ = hasJsonCmd.compareAndSwap(0, 1)
    return finishJsonRead<T>(cmd, key, jsonValue, expireSeconds, expireAtUnixSeconds)
}
```

- 置 `1` 的时机在 `jsonGet` 返回后、`decodeObject`/`refreshExpire` 之前：`JSON.GET` 返回 `None`（键缺失）仍视为成功调用，置 `1`；后续 JSON 文本非法、字段转换失败或 TTL 命令异常不会把状态退回 `0`。
- 置 `2` 的时机仅在确认 `unknown command` 后；回退读取复用现有 `readStringObject`（`GET` 或带 TTL 的 `GETEX`）。
- 状态 `2` 不进入任何 `jsonGet` 与 `try/catch` 探测；状态 `1` 直接执行 `readJsonObject`，不再考虑回退探测。

### D3. 写入路径分派：与读取对称

```cangjie
private func writeObjectFromJson<T>(cmd: Command, key: String, value: T, expireSeconds: ?Int64,
                                    expireAtUnixSeconds: ?Int64): Unit where T <: DataFields<T> {
    let text = toJson<T>(value)
    if (hasJsonCmd.load() == 2) {
        writeStringObject(cmd, key, text, expireSeconds, expireAtUnixSeconds)
        return
    }
    if (hasJsonCmd.load() == 1) {
        writeJsonObject(cmd, key, text, expireSeconds, expireAtUnixSeconds)
        return
    }
    try {
        jsonSetValue(cmd, key, text)
    } catch (e: RedisErrorException) {
        if (!isUnknownJsonCommand(e, "JSON.SET")) {
            throw e
        }
        let _ = hasJsonCmd.compareAndSwap(0, 2)
        writeStringObject(cmd, key, text, expireSeconds, expireAtUnixSeconds)
        return
    }
    let _ = hasJsonCmd.compareAndSwap(0, 1)
    refreshExpire(cmd, key, expireSeconds, expireAtUnixSeconds)
}
```

- 抽取 `readJsonObject` / `finishJsonRead` / `jsonSetValue` / `writeJsonObject` / `writeStringObject` 等私有辅助，避免状态分支复制参数拼装与 TTL 逻辑；`writeStringObject` 保持现有 `SET ... EX/EXAT` 参数不变，`writeJsonObject` 保持 `JSON.SET key $ <json>` 后 `EXPIRE`/`EXPIREAT`。
- `jsonSet` 成功返回（无论其 `?JsonValue` 值）即视为成功调用并置 `1`，再刷新 TTL；TTL 失败不回退状态。
- `getOrCreateObjectFromJson` 无需改动：它继续调用 `readObjectFromJson` 与 `writeObjectFromJson`，自动继承状态缓存。

### D4. 并发语义：CAS 首次写入者生效，结果收敛一致

- 多线程同时处于 `0` 时可能都执行一次探测（首个请求前无法避免）；每个成功/unknown 结果只通过 `compareAndSwap(0, 1/2)` 尝试转换，CAS 失败不覆盖已有判定。
- 所有线程最终看到的状态为 `1` 或 `2` 中的一个；后续所有 `Command` 实现统一按该状态直走对应路径，不会回到 `0`，也不会在 `1`/`2` 之间反复切换。
- 当前正在执行的请求按其实际收到的服务端回复完成（成功走 JSON 结果、unknown 走字符串回退）；不同时点并发请求的返回结果仍与现有逐次探测行为等价。
- 测试用 `SyncCounter`/`AtomicInt64` 等线程安全原语等待全部工作线程结束，避免固定 `sleep` 假设；并发场景使用原子计数而非共享字符串日志断言。

### D5. 生成器与测试复位入口

- 修改 `f_redis/scripts/gen_commands.py` 的 `command_root` 导入列表加入 `import std.sync.AtomicInt8`，并修改 `OBJECT_JSON_HELPERS` 输出 `hasJsonCmd`、`resetHasJsonCmdForTest` 与上述分派代码。
- `resetHasJsonCmdForTest` 使用 `protected`（模块内可见、非 `public`）：`f_redis.client`/`.pool`/`.cluster`/`.integration` 的测试通过 `import fountain::f_redis.command.resetHasJsonCmdForTest` 调用；`fountain::f_redis.command` 包内测试直接调用。该符号不出现在 README 的公开 API 列表，不改变 `Command` 接口与 614 命令方法基线。
- 生成物通过 `python3 scripts/gen_commands.py --emit-cj` 刷新并确认仅 `command.cj` 变化（不运行会重写全部生成物的 `--emit-all`）；随后三项校验 `--check`、`--check-cj`、`--check-snapshot` 全部通过。

### D6. 测试隔离与 411 基线兼容

- 在每个涉及对象 JSON 的既有测试用例开头调用复位入口，并在 `try/finally` 尾部再次复位，避免测试执行顺序或前一用例的状态污染后续用例。
- 既有回退供应商用例（`SingleClient_objectjson_test.cj`、`ClientPool_objectjson_test.cj`、`ClusterClient_objectjson_test.cj`）中，首次读取 `JSON.GET` 遇到 unknown 后状态已置 `2`，随后的 `supplier` 写入不再发送 `JSON.SET`，直接发送 `SET`；相应日志断言需更新为不包含第二次 `JSON.SET`。
- 新增 `f_redis/src/client/SingleClient_jsonprobe_test.cj`（含 Apache 2.0 头，`package fountain::f_redis.client`，复用同包 `MiniFakeRedis`）覆盖：
  - `0 → 1`：首次读取 `JSON.GET` 成功；后续服务端即使返回 unknown 也按状态 `1` 直走 JSON 路径（错误原样传播、不触发 `GET` 回退），证明已判定。
  - `0 → 2`：首次读取 `JSON.GET` unknown 回退 `GET`；复位日志/计数后第二次读取只发送 `GET`/`GETEX`，不发送 `JSON.GET`；带 `supplier` 写入只发送 `SET`，不发送 `JSON.SET`。
  - 普通错误不改变状态：未判定时 `WRONGTYPE` 原样抛出；下一次调用仍会探测 `JSON.GET` 后再按结果转换，证明状态仍为 `0`。
  - 状态 `1` 普通错误不改变状态：已判定支持后 `WRONGTYPE` 原样抛出，后续仍走 JSON 路径。
  - 并发首次探测：使用 `SyncCounter` 等待多个工作线程（各自独立 `SingleClient` + 连接）完成；分别断言全成功场景最终走 JSON、全 unknown 场景后续调用不出现任何 `JSON.*` 命令，并检查所有线程返回值正确。
  - 复位入口：复位后重新触发一次首次探测并成功转换状态。
- `RealRedisSmoke_test.cj` 在对象 JSON 用例前/后复位，防止真实无 RedisJSON 环境与其它用例共享状态；`Command_test.cj` 占位命令用例保持复位隔离，确认六个重载仍抛 `UnavailableNodeException` 且不调用 `supplier`。
- 全量 `cjpm test` 需覆盖既有 411 条基线（含当前配置变更后全部既有用例）与新增用例，全部通过后记录实际测试数量更新 README。

### D7. 文档同步

- `f_redis/README.md`、`README_en.md`：能力表「对象 JSON」行与命令层语义 `getObjectFromJson` 条目补充进程级探测缓存（0/1/2 三态、首次探测原子收敛、状态 2 后不再尝试 `JSON.*`、普通错误不改变状态、已判定后行为等价）；若测试用例数变化同步更新「测试」段。
- `f_redis/doc/02-命令接口规范.md` §4.4：说明 JSON 能力探测缓存的对外行为与非公开复位入口不进入公开 API/签名基线。
- `f_redis/doc/04-连接池设计.md` §5.6.2：新增「JSON 命令能力探测缓存」要点，说明状态定义、CAS 转换、读写路径、并发收敛与测试复位入口。
- `f_redis/doc/05-Sentinel设计.md`、`f_redis/doc/06-Cluster设计.md` 的 `getObjectFromJson` 补充说明：探测状态为模块级进程共享，哨兵委派/集群路由的默认方法同样使用缓存结果。
- `f_redis/scripts/README.md`：更新 `command_root` 输出说明，加入能力探测状态/复位入口与生成校验口径。

## Risks / Trade-offs

- [进程级全局状态使不同客户端/拓扑共享同一探测结论，混部集群中部分节点有 RedisJSON、部分无插件时，首次判定会被全局沿用] → 需求明确要求全局 `hasJsonCmd`；现有与新增测试均使用能力一致的假/真服务端。文档记录该边界，不额外引入按节点/连接表（避免生命周期与一致性复杂度）。
- [状态 `1`/`2` 为终态，运行期动态加载/卸载 RedisJSON 模块不会自动重新探测] → 文档说明部署期能力视为稳定；测试通过复位入口切换场景。
- [状态 `1` 后若服务端反常返回 unknown，不回退而是按 JSON 错误传播] → 与「已判定后立即直走 JSON 路径」一致；真实模块同时提供 `JSON.GET`/`JSON.SET`，不构成正常运维场景。
- [测试共享全局状态导致顺序依赖/并发干扰] → 所有受影响用例在 setup/finally 调用 `resetHasJsonCmdForTest`；并发测试等待全部线程结束并断言最终路径；不把复位入口暴露为 `public`。
- [生成器与 `command.cj` 漂移] → 只改 `command_root`/`OBJECT_JSON_HELPERS`，通过 `--emit-cj` 同步并跑 `--check-cj`/`--check`/`--check-snapshot`；不运行 `--emit-all`。
- [Cangjie 顶层 `internal` 无法跨兄弟包测试可见] → 使用 `protected` 模块内可见实现非公开复位入口，经测试编译验证；README 公开 API 列表不新增该项。

## Migration Plan

无数据、配置或协议迁移。部署后首次对象 JSON 读/写自动完成一次探测并缓存；回滚仅需还原代码与生成物，无持久化状态。

## Open Questions

无。已将「包内可见复位入口」落为 Cangjie 模块内 `protected`（非 `public`）以覆盖跨包测试，并将 411 基线兼容落实为既有对象 JSON 测试逐用例复位与断言更新。
