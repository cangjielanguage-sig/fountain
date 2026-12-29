# Design: f_redis `Command` 对象 JSON 读取方法

## Context

- `Command`（`f_redis/src/command/command.cj`）由 `scripts/gen_commands.py` 的 `command_root` 生成，当前已承载 `delKeys` 两个重载（1 参默认实现）；`--check-cj` 逐字节校验 `src/command/*.cj`，因此 `Command` 与私有辅助函数必须由生成器输出，不能手改生成物。
- 现有 JSON 命令：`JsonCommand.jsonGet(key, indent, newline, space, formatSTRING, formatEXPAND1, formatEXPAND, paths): ?JsonValue` 与 `jsonSet(key, path, json, nx, xx, fphaBF16, fphaFP16, fphaFP32, fphaFP64, formatSTRING, formatJSON, formatBSON): ?JsonValue`；字符串命令：`get`、`getex`、`set`；过期命令：`expire`、`expireat`。通过接口调用时命名参数无默认值，调用方必须显式传全部命名参数。
- 对象 JSON 互转已有现成能力：`fountain::f_data.json.toJson<T>(d): String where T <: ToData` 与 `fromJson<T>(s): ?T where T <: FromData`；`DataFields<T>` 继承 `FromToData`（`<: FromData & ToData`），故约束 `T <: DataFields<T>` 可直接使用两者。`fdemo/boot/src/boot.cj` 的用法即 `toJson(obj)` / `fromJson<T>(str)`。
- 已验证（`cjc 1.3.0-alpha` 探针）：仓颉接口可声明泛型默认方法（含同名重载与 `where` 约束），接口默认方法可调用同包顶层私有泛型函数；`extend X <: Command` 实现类型自动继承默认方法。
- 服务端错误统一由 `Resp.ensureNotError` 转成 `RedisErrorException(message)`，未安装 JSON 插件时消息形如 `ERR unknown command 'JSON.GET', with args beginning with: ...`；连接错误为 `ConnectionException`，占位命令抛 `UnavailableNodeException`。

## Goals / Non-Goals

**Goals：**

- 在 `Command` 上提供需求指定的六个 `getObjectFromJson<T>` 默认实现，签名与约束逐字一致。
- 读/写优先走 RedisJSON；仅在 unknown command 时回退字符串命令；TTL、supplier、缺失与解析失败行为按规格落实。
- 所有实现类型（`SingleClient`、各池、`ClusterClient`、`SentinelClient`、`StaticSentinelClient`、`UnavailableNodeCommand`）自动复用；不加抽象方法、不改 614 命令方法与签名基线。

**Non-Goals：**

- 不新增公开的写入/删除对象 API、不做类型元数据存储、不改变 `JsonCommand` 既有方法签名。
- 不缓存「JSON 插件是否存在」到客户端实例或全局表（避免引入生命周期、多节点与并发一致性问题）。
- 不处理跨槽多键、不新增依赖、不改版本号、不重跑会覆盖既有手改的 `--emit-all`。

## Decisions

### D1. 六个默认方法置于 `Command`，生成器输出

`command_root` 输出：

```cangjie
public interface Command <: Resource & ... & BloomCommand {
    func delKeys(scanSize: Int64, pattern: String): Int64
    func delKeys(pattern: String): Int64 { delKeys(100000, pattern) }

    func getObjectFromJson<T>(key: String): ?T where T <: DataFields<T> {
        readObjectFromJson<T>(this, key, None, None)
    }
    func getObjectFromJson<T>(key: String, expire: Int64): ?T where T <: DataFields<T> {
        readObjectFromJson<T>(this, key, Some(expire), None)
    }
    func getObjectFromJson<T>(key: String, expireAt: DateTime): ?T where T <: DataFields<T> {
        readObjectFromJson<T>(this, key, None, Some(unixSeconds(expireAt)))
    }
    func getObjectFromJson<T>(key: String, supplier: () -> T): T where T <: DataFields<T> {
        getOrCreateObjectFromJson<T>(this, key, None, None, supplier)
    }
    func getObjectFromJson<T>(key: String, expire: Int64, supplier: () -> T): T where T <: DataFields<T> {
        getOrCreateObjectFromJson<T>(this, key, Some(expire), None, supplier)
    }
    func getObjectFromJson<T>(key: String, expireAt: DateTime, supplier: () -> T): T where T <: DataFields<T> {
        getOrCreateObjectFromJson<T>(this, key, None, Some(unixSeconds(expireAt)), supplier)
    }
}
```

- **理由**：需求明确写在 `Command`；放根接口让所有拓扑直接获得，默认实现只调用其它 `Command` 方法（`jsonGet/jsonSet/get/getex/set/expire/expireat`），与 `delKeys` 默认重载同模式。`UnavailableNodeCommand` 不覆写，调用默认实现时首个底层命令即抛 `UnavailableNodeException(peer)`（不被 `RedisErrorException` 捕获），`supplier` 不会执行。
- **备选**：在各实现类或扩展里手写 6 个方法（9 处重复且易漂移）；在分类接口 `JsonCommand` 放这些方法（`Command` 继承但需求指定 `Command`，且会被生成器命令覆盖检查当成命令）——不采纳。
- **生成器**：`command_root` 额外在 `CJ_HEADER` 之后为 `command.cj` 注入 `import std.time.DateTime`、`import fountain::f_data.base.{DataFields, THROWING_ON_INT_OVERFLOW}`、`import fountain::f_data.json.{fromJson, toJson}`、`import fountain::f_redis.exception.RedisErrorException`（不修改共享 `CJ_HEADER`，以免改动 22 个分类接口文件），并在接口后输出私有辅助函数；`--check-cj` 校验一致。`--check-snapshot` 基于 `commands.json`，六个方法不入基线。

### D2. 统一读取/写入辅助流程

私有辅助（同 `command.cj`，包内可见）：

```cangjie
private func unixSeconds(t: DateTime): Int64 { t.toUnixTimeStamp().toSeconds() }

private func isUnknownJsonCommand(e: RedisErrorException, command: String): Bool {
    let msg = e.message.toAsciiLower()
    return msg.contains("unknown command") && msg.contains(command.toAsciiLower())
}

private func readObjectFromJson<T>(cmd: Command, key: String, expireSeconds: ?Int64,
                                   expireAtUnixSeconds: ?Int64): ?T where T <: DataFields<T> {
    var jsonValue: ?JsonValue = None<JsonValue>
    var useStringPath = false
    try {
        jsonValue = cmd.jsonGet(key, indent: None, newline: None, space: None,
                                 formatSTRING: false, formatEXPAND1: false, formatEXPAND: false, paths: [])
    } catch (e: RedisErrorException) {
        if (!isUnknownJsonCommand(e, "JSON.GET")) { throw e }
        useStringPath = true
    }
    if (useStringPath) {
        return readStringObject<T>(cmd, key, expireSeconds, expireAtUnixSeconds)
    }
    match (jsonValue) {
        case Some(jv) =>
            refreshExpire(cmd, key, expireSeconds, expireAtUnixSeconds)
            return decodeObject<T>(jv.toJsonString(false), key)
        case None => return None<T>
    }
}

private func decodeObject<T>(text: String, key: String): ?T where T <: DataFields<T> {
    let value: ?T = fromJson<T>(text, flag: THROWING_ON_INT_OVERFLOW)
    match (value) {
        case Some(obj) => return Some<T>(obj)
        case None => throw RedisErrorException("stored JSON for key '" + key + "' cannot be converted")
    }
}

private func readStringObject<T>(cmd: Command, key: String, expireSeconds: ?Int64,
                                 expireAtUnixSeconds: ?Int64): ?T where T <: DataFields<T> {
    let text: ?String = if (expireSeconds.isSome() || expireAtUnixSeconds.isSome()) {
        cmd.getex(key, exSeconds: expireSeconds, pxMilliseconds: None,
                  exatUnixTimeSeconds: expireAtUnixSeconds, pxatUnixTimeMilliseconds: None, persist: false)
    } else {
        cmd.get(key)
    }
    match (text) {
        case Some(s) => return decodeObject<T>(s, key)
        case None => return None<T>
    }
}

private func refreshExpire(cmd: Command, key: String, expireSeconds: ?Int64, expireAtUnixSeconds: ?Int64): Unit {
    if (let Some(seconds) <- expireSeconds) {
        cmd.expire(key, seconds, nx: false, xx: false, gt: false, lt: false)
    } else if (let Some(unix) <- expireAtUnixSeconds) {
        cmd.expireat(key, unix, nx: false, xx: false, gt: false, lt: false)
    }
}

private func getOrCreateObjectFromJson<T>(cmd: Command, key: String, expireSeconds: ?Int64,
                                          expireAtUnixSeconds: ?Int64, supplier: () -> T): T where T <: DataFields<T> {
    match (readObjectFromJson<T>(cmd, key, expireSeconds, expireAtUnixSeconds)) {
        case Some(v) => return v
        case None =>
            let v = supplier()
            writeObjectFromJson<T>(cmd, key, v, expireSeconds, expireAtUnixSeconds)
            return v
    }
}
```

写入辅助 `writeObjectFromJson`：

```cangjie
let text = toJson<T>(value)
var storedByJson = false
try {
    cmd.jsonSet(key, "$", text, nx: false, xx: false,
                fphaBF16: false, fphaFP16: false, fphaFP32: false, fphaFP64: false,
                formatSTRING: false, formatJSON: false, formatBSON: false)
    storedByJson = true
} catch (e: RedisErrorException) {
    if (!isUnknownJsonCommand(e, "JSON.SET")) { throw e }
}
if (storedByJson) {
    refreshExpire(cmd, key, expireSeconds, expireAtUnixSeconds)
} else {
    cmd.set(key, text, nx: false, xx: false, ifeqValue: None, ifneValue: None,
            ifdeqDigest: None, ifdneDigest: None, get: false,
            exSeconds: expireSeconds, pxMilliseconds: None,
            exatUnixTimeSeconds: expireAtUnixSeconds, pxatUnixTimeMilliseconds: None,
            keepttl: false)
}
```

- **JSON 插件检测**：按次尝试 `JSON.GET`/`JSON.SET`，仅捕获 `RedisErrorException` 且消息同时含 `unknown command` 与对应命令名时判定为插件缺失；因为 `MultiPool`/`ClusterClient`/`SentinelClient` 上无键命令 `MODULE LIST`/`COMMAND INFO` 不可用或不适合，且默认方法无状态，按次捕获是唯一拓扑无关方案。`ConnectionException`、`UnavailableNodeException`、`WRONGTYPE` 等不会落入回退。
- **读法选择**：JSON 插件路径用 `JSON.GET` 返回整个文档；`jsonGet` 已把回复解析为 `JsonValue`，用 `toJsonString(false)` 还原紧凑 JSON 文本再 `fromJson<T>`，与 `toJson`/`fromJson` 路径一致。字符串回退且带 TTL 用 `GETEX EX/EXAT` 一条命令原子完成「读取 + 刷新 TTL」；不带 TTL 用 `GET`。JSON 插件路径没有 `JSON.GETEX`，故命中后先 `JSON.GET` 再 `EXPIRE`/`EXPIREAT`（非原子，读到的值仍返回；键在间隙消失时过期命令返回 `false` 被忽略）。
- **写法选择**：JSON 插件路径 `JSON.SET key $ <json>` 后 `EXPIRE`/`EXPIREAT`；字符串回退路径 `SET` 直接携带 `EX`/`EXAT`（原子写入 + 过期），不额外发 `EXPIRE`。根路径使用 `$`（RedisJSON 2.x，项目既有 `jsonSet(key, "$", "{}")` 同口径）。
- **TTL 设计**：`expire`/`expireAt` 在命中时刷新（含带 `supplier` 的命中），未命中且带 `supplier` 时在写入时应用；无过期参数时完全不发过期命令。`expireAt` 通过 `DateTime.toUnixTimeStamp().toSeconds()` 转 Unix 秒（支持已过期时间，交服务端处理；不做 `expire <= 0` 的客户端校验，保持直接映射 Redis 语义）。
- **`fromJson<T>` 的返回**：`DEFAULT_DATA_FLAG = SILENCE` 会忽略字段类型不匹配/不可转换并返回默认对象，不能用于本需求；因此 `decodeObject<T>(text, key)` 显式传 `flag: THROWING_ON_INT_OVERFLOW`（不含任何 `IGNORE_*` 位，数值溢出时抛异常）调用 `fromJson<T>`，字段类型不匹配、未知字段或非对象输入由 `f_data` 抛 `DataException`；若 `fromJson` 仍返回 `None`，辅助再抛 `RedisErrorException("stored JSON for key ... cannot be converted")`，确保不静默当作未命中、也不让 supplier 覆盖。JSON 文本非法时 `jsonGet` 抛 `RedisErrorException("invalid json reply: ...")`（非 unknown command，不回退）；其余 f_data 异常同样不捕获。
- **备选**：用 `MODULE LIST` 探测并缓存在 `Static`/`ConcurrentHashMap<Command,...>`——引入对象生命周期与多节点差异，且 `Command` 无身份接口，不采纳；统一用 `SET`+`GET` 而不用 JSON 插件——不满足需求「可以使用 JSON 插件命令就使用」。

### D3. 测试策略（TDD）

- **`f_redis/src/command/Command_test.cj`**：`UnavailableNodeCommand` 上六个重载均抛消息为 `host:port` 的 `UnavailableNodeException`，带 `supplier` 的用例用闭包计数断言 `supplier` 调用次数为 0。
- **`f_redis/src/client/SingleClient_objectjson_test.cj`**（新，`package fountain::f_redis.client`，复用 `MiniFakeRedis` 或独立可编程假服务端；`@DataAssist` 测试对象）：
  - JSON 插件可用路径：读 `JSON.GET` 返回 `{"a":1,...}` 还原对象；写 `JSON.SET key $ <json>`；TTL 走 `EXPIRE`/`EXPIREAT`；断言不出现 `GET`/`SET`。
  - 回退路径：`JSON.GET`/`JSON.SET` 返回 `-ERR unknown command 'JSON.GET'\r\n` 时改走 `GET`/`GETEX`/`SET`；断言无插件时与插件路径结果一致；`SET` 携带 `EX`/`EXAT`。
  - TTL：命中带 `expire` 刷新（JSON 路径 `EXPIRE`，回退路径 `GETEX EX`）；命中带 `expireAt` 刷新（`EXPIREAT` 的 Unix 秒值精确断言）；未命中不带 `supplier` 时不发任何写入/过期；无过期参数时不发过期命令。
  - supplier：未命中调用一次并写入且返回对象；命中不调用；`supplier` 抛异常时原样抛出且不写入。
  - 解析失败：非法 JSON / 字段类型不匹配时抛异常；带 `supplier` 时不调用 `supplier`、不覆盖。
  - 非 unknown command 错误（如 `WRONGTYPE`）：原样抛出且不发 `GET` 回退。
- **`f_redis/src/pool/ClientPool_objectjson_test.cj`**（新，`package fountain::f_redis.pool`，用 `TestFakeRedis`）：验证 `ClientPool` 通过 `extend <: Command` 继承默认实现，走回退路径读取与 `supplier` 写入正常；`StaticSentinelClient` / `ClusterClient` 由已有实现继承，至少补一个 `ClusterClient`（或 `StaticSentinelClient`）用例证明默认方法经委派可用（`JSON.GET` 路由到键所属节点）。
- **`f_redis/src/integration/RealRedisSmoke_test.cj`**：`singleNodeReal` 增加对象 JSON 往返（真实 `redis-server` 8.12 无 RedisJSON 时走 `unknown command` 回退），断言 `getObjectFromJson<T>` 还原、`supplier` 写入与带过期读取的 `PTTL > 0`。RedisJSON 插件路径由假服务端覆盖（本机真实 Redis 默认无插件）。
- **生成器校验**：`python scripts/gen_commands.py --check-cj`、`--check`、`--check-snapshot` 全绿；`cjpm test` 全量在 WSL Ubuntu-24.04 通过。

## Risks / Trade-offs

- [未安装 JSON 插件时每次读取都会先收到一条 unknown command 错误] → 语义仍正确；由测试断言行为，若未来需要探测缓存可另行设计（本次明确非目标）。
- [JSON 插件路径的「读 + 刷 TTL」和「写 + 设 TTL」是两条命令，非原子] → 返回值以读/写结果为准，TTL 设置失败时异常照常抛出（不会被误判为 unknown command）；字符串回退路径用 `GETEX`/`SET EX` 原子完成。
- [JSON.GET 返回的 JsonValue 再转文本再 fromJson 比直接 Data 转换多一次序列化] → 与 `toJson`/`fromJson` 统一路径，避免两套转换语义分叉；对象通常不大。
- [测试需覆盖 `DateTime` 时区/秒截断] → 使用 `DateTime.ofUTC` 固定实例断言 Unix 秒值，避免本地时区波动。
- [生成器修改可能影响既有生成物校验] → 只改 `command_root` 并在 WSL 跑三项校验；不运行 `--emit-all`。

## Migration Plan

无数据迁移。发布按常规模块升版流程处理（本次不主动改版本号）。
