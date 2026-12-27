# Spec Delta

## ADDED Requirements

### Requirement: Command 提供六个对象 JSON 读取入口

`Command` SHALL 提供六个带默认实现的泛型方法：`getObjectFromJson<T>(key: String): ?T`、`getObjectFromJson<T>(key: String, expire: Int64): ?T`、`getObjectFromJson<T>(key: String, expireAt: DateTime): ?T`、`getObjectFromJson<T>(key: String, supplier: () -> T): T`、`getObjectFromJson<T>(key: String, expire: Int64, supplier: () -> T): T` 与 `getObjectFromJson<T>(key: String, expireAt: DateTime, supplier: () -> T): T`，均约束 `T <: DataFields<T>`。六个方法不计入 22 个分类接口的 614 个命令方法与签名基线。

#### Scenario: 单参读取命中并还原对象
- **WHEN** 键中存有由 `T` 序列化得到的 JSON，调用 `command.getObjectFromJson<T>(key)`
- **THEN** 返回 `Some` 且对象字段值与写入前一致

#### Scenario: 无 supplier 且键不存在
- **WHEN** 键不存在，调用不带 `supplier` 的任一重载
- **THEN** 返回 `None`，不写入键也不设置过期

#### Scenario: 带 supplier 且键不存在
- **WHEN** 键不存在，调用 `command.getObjectFromJson<T>(key, supplier)`
- **THEN** 调用一次 `supplier`，把返回值按 JSON 写入 Redis，并返回该对象

#### Scenario: 带 supplier 且键已存在
- **WHEN** 键已存在且能还原为 `T`，调用带 `supplier` 的任一重载
- **THEN** 返回已存储对象且不调用 `supplier`

### Requirement: 优先使用 RedisJSON 命令并在插件缺失时回退字符串命令

读取与写入 MUST 先使用 `JSON.GET` / `JSON.SET`；仅当服务端以 `RedisErrorException` 报告对应命令为 unknown command 时，MUST 回退到 `GET`/`GETEX` 与 `SET`。其它服务端错误（如 `WRONGTYPE`）MUST 原样抛出，不得触发回退。

#### Scenario: JSON 插件可用
- **WHEN** 服务端成功处理 `JSON.GET` 与 `JSON.SET`
- **THEN** 读取与写入只使用 `JSON.*` 命令及过期命令，不发送 `GET`/`SET`

#### Scenario: 未安装 JSON 插件
- **WHEN** `JSON.GET` 或 `JSON.SET` 返回 `ERR unknown command 'JSON.GET'` 或同类 unknown command 错误
- **THEN** 回退到字符串命令完成读取或写入并返回正确结果

#### Scenario: 非 unknown command 错误不回退
- **WHEN** `JSON.GET` 因键类型不匹配返回 `WRONGTYPE` 类错误
- **THEN** 原样抛出该 `RedisErrorException`，不调用 `GET`/`SET`

### Requirement: expire 与 expireAt 控制键的过期时间

`expire` 表示相对秒数，`expireAt` 表示绝对 `DateTime` 并 MUST 转换为 Unix 秒。成功读取已存在的键时 MUST 把其过期时间刷新为指定值；带 `supplier` 的未命中写入 MUST 在写入时应用该过期时间；未携带过期参数的重载 MUST 不修改键的过期时间。

#### Scenario: 命中时按 expire 刷新 TTL
- **WHEN** 键存在，调用 `getObjectFromJson<T>(key, 60)`
- **THEN** 返回对象且键的过期时间被刷新为 60 秒

#### Scenario: 命中时按 expireAt 刷新 TTL
- **WHEN** 键存在，调用 `getObjectFromJson<T>(key, expireAt)`
- **THEN** 返回对象且键的过期时间被设置为 `expireAt` 对应的 Unix 秒

#### Scenario: supplier 未命中写入并设置 TTL
- **WHEN** 键不存在，调用带 `supplier` 与 `expire` 或 `expireAt` 的重载
- **THEN** 写入对象后键的过期时间为指定值

#### Scenario: 无过期参数不修改 TTL
- **WHEN** 键存在且调用不带 `expire`/`expireAt` 的重载
- **THEN** 不发送过期设置命令，键原有 TTL 保持不变

### Requirement: 解析或类型转换失败不静默降级

已存储的值无法解析为合法 JSON 或无法转换为 `T` 时，调用 MUST 抛出异常；不带 `supplier` 时 MUST NOT 返回 `None`；带 `supplier` 时 MUST NOT 调用 `supplier` 覆盖原值。

#### Scenario: 键内容不是合法 JSON
- **WHEN** 键中的文本无法解析为 JSON
- **THEN** 抛出解析/转换异常，不返回 `None` 且不调用 `supplier`

#### Scenario: JSON 结构与 T 不匹配
- **WHEN** 键中的 JSON 无法按 `T` 的字段约束还原
- **THEN** 抛出转换异常，不静默返回 `None` 或覆盖原值

### Requirement: 默认实现适用于所有 Command 实现与占位命令

六个方法 MUST 对全部 `Command` 实现可用，包括直接实现、扩展实现与委派包装；`UnavailableNodeCommand` 的六个重载 MUST 抛出消息为 `host:port` 的 `UnavailableNodeException` 且不得调用 `supplier`。

#### Scenario: 占位命令六个重载均抛节点不可用
- **WHEN** 在 `UnavailableNodeCommand` 上调用任一 `getObjectFromJson` 重载（含带 `supplier` 的重载）
- **THEN** 抛出消息为占位节点 `host:port` 的 `UnavailableNodeException`，`supplier` 未被调用

#### Scenario: 委派拓扑复用同一语义
- **WHEN** 通过 `ClientPool`、`StaticSentinelClient` 或哨兵/集群等 `Command` 实现调用六个方法
- **THEN** 与 `SingleClient` 遵循相同的 JSON 插件优先、字符串回退与 TTL 语义
