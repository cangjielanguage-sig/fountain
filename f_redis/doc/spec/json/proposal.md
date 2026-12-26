# Proposal: f_redis 在 Command 增加对象 JSON 读取入口

## Why

业务侧把仓颉对象缓存到 Redis 时，需要自行完成对象与 JSON 文本互转、选择 `JSON.SET`/`JSON.GET` 或 `SET`/`GET`、处理 `EXPIRE`/`EXPIREAT` 以及缓存未命中时调用加载函数。这些逻辑重复且容易漏掉 JSON 插件未安装时的回退。需求是在统一入口 `Command` 上提供六个 `getObjectFromJson<T>` 默认实现，直接复用现成命令函数完成对象缓存读取。

## What Changes

- `Command` 新增六个泛型方法（均带默认实现，约束 `T <: DataFields<T>`）：
  - `getObjectFromJson<T>(key: String): ?T`
  - `getObjectFromJson<T>(key: String, expire: Int64): ?T`
  - `getObjectFromJson<T>(key: String, expireAt: DateTime): ?T`
  - `getObjectFromJson<T>(key: String, supplier: () -> T): T`
  - `getObjectFromJson<T>(key: String, expire: Int64, supplier: () -> T): T`
  - `getObjectFromJson<T>(key: String, expireAt: DateTime, supplier: () -> T): T`
- 序列化/反序列化使用 `fountain::f_data.json` 的 `toJson` / `fromJson`（与 `fdemo/boot/src/boot.cj` 同路径）。
- 读取与写入优先使用 RedisJSON 插件命令：读 `JSON.GET key`，写 `JSON.SET key $ <json>`；当服务端返回「unknown command」类错误（说明未安装 JSON 插件）时回退到字符串命令：读 `GET`/`GETEX`，写 `SET`（带过期参数时用 `EX`/`EXAT`）。
- TTL 语义：`expire` 为相对秒数、`expireAt` 转为 Unix 秒；成功命中时刷新键的过期时间；带 `supplier` 且未命中时调用一次 `supplier` 并把结果写入 Redis（同时应用过期时间）；不带 `supplier` 且未命中时返回 `None` 且不写入、不设置过期。
- 解析/类型转换失败按 `f_data` 异常抛出，不伪装成未命中，也不在带 `supplier` 时静默覆盖已存在的脏数据。
- 生成器同步：`scripts/gen_commands.py` 的 `command_root` 输出六个默认方法及私有辅助函数；`--check-cj`、`--check`、`--check-snapshot` 保持通过，22 个分类接口的 614 个命令方法与签名基线不变（六个方法不计入命令覆盖计数）。
- 文档同步：`f_redis/README.md`、`README_en.md`、`f_redis/doc/02-命令接口规范.md`、`f_redis/scripts/README.md`、`f_redis/doc/spec/json/`。

## Capabilities

### New Capabilities

无。

### Modified Capabilities

- `f-redis/command-api`: `Command` 新增六个带默认实现的对象 JSON 读取方法，规定 JSON 插件优先/字符串回退、TTL 语义、缺失与 supplier 行为、解析失败与占位命令异常契约。

## Impact

- **代码**：`f_redis/src/command/command.cj`（由 `command_root` 生成，含六个默认方法与私有辅助函数）、`f_redis/scripts/gen_commands.py`。
- **测试**：`f_redis/src/command/Command_test.cj`（占位命令六个重载）、`f_redis/src/client/` 与 `f_redis/src/pool/` 新增对象 JSON 用例（JSON 插件路径、字符串回退路径、TTL 刷新/写入、supplier 命中与未命中、解析失败不静默）、真实 Redis 冒烟补字符串回退路径。
- **文档**：上述 README 中英、`doc/02-命令接口规范.md`、`scripts/README.md` 与 `f_redis/doc/spec/json/`。
- **兼容性**：`Command` 新增带默认实现的方法，既有实现类型自动获得，无需修改；不新增抽象方法，不修改既有命令签名，不改变 Redis 命令覆盖计数与签名基线。

## Assumptions

- 原需求只列出读取侧六个方法，不额外引入公开的写入 API；写入仅发生在带 `supplier` 的未命中路径。
- `expire`/`expireAt` 在无 `supplier` 重载中的唯一有意义语义是「成功读取后刷新 TTL」，本变更按此实现并在规格中固化。
- JSON 插件检测按次进行：仅当 `JSON.*` 命令返回可判定为「unknown command」的 `RedisErrorException` 时回退；其它服务端错误（如 `WRONGTYPE`）原样抛出。
