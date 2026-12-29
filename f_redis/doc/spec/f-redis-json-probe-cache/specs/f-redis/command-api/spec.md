# Spec Delta

## ADDED Requirements

### Requirement: 对象 JSON 读写缓存 JSON 命令能力探测结果

`Command` 的 `getObjectFromJson<T>` 默认实现（经 `readObjectFromJson` / `writeObjectFromJson`）SHALL 以进程级状态记录 RedisJSON 命令可用性：未判定（0）、支持（1）、不支持（2）。未判定时沿用既有探测与回退逻辑；成功调用 `JSON.GET` 或 `JSON.SET` 后 MUST 将状态置为支持；探测到对应 `JSON.GET` / `JSON.SET` 的 `unknown command` 时 MUST 将状态置为不支持并回退字符串命令；其它服务端错误 MUST 原样抛出且不改变状态。已判定为支持后后续调用 MUST 直接走 `JSON.GET` / `JSON.SET` 路径；已判定为不支持后后续调用 MUST 直接走 `GET` / `GETEX` 与 `SET` 路径并跳过 `JSON.*` 探测。除减少探测往返外，TTL、supplier、解析失败与占位命令的行为 MUST 与既有实现等价。

#### Scenario: 首次探测成功置为支持

- **WHEN** 初始状态为未判定，调用任一 `getObjectFromJson<T>` 重载且服务端成功回复 `JSON.GET`
- **THEN** 该次调用按 JSON 路径完成，并将进程级状态置为支持（1）

#### Scenario: 首次探测 unknown command 置为不支持

- **WHEN** 初始状态为未判定，调用任一 `getObjectFromJson<T>` 重载且服务端对 `JSON.GET` 回复 `unknown command`
- **THEN** 该次调用回退到 `GET` / `GETEX` 完成并返回正确结果，并将状态置为不支持（2）

#### Scenario: 已判定支持直接走 JSON 路径

- **WHEN** 状态已为支持（1），后续调用对象 JSON 读取或写入
- **THEN** 直接调用 `JSON.GET` / `JSON.SET` 及既有 TTL 命令完成，不尝试字符串命令探测与回退

#### Scenario: 已判定不支持不再调用 JSON 命令

- **WHEN** 状态已为不支持（2），后续调用对象 JSON 读取或带 `supplier` 的写入
- **THEN** 直接走 `GET` / `GETEX` / `SET` 路径，服务端日志中不出现任何 `JSON.*` 命令

#### Scenario: 普通服务端错误不改变状态

- **WHEN** 未判定状态下 `JSON.GET` / `JSON.SET` 返回 `WRONGTYPE` 等非 `unknown command` 的 `RedisErrorException`
- **THEN** 异常原样抛出，不触发回退，进程级状态仍为未判定（0），后续调用仍会执行首次探测

#### Scenario: 成功调用 JSON 命令后后续失败不回退状态

- **WHEN** 未判定状态下 `JSON.GET` / `JSON.SET` 成功，随后的 `fromJson` 转换或 TTL 命令抛错
- **THEN** 能力状态已置为支持（1），错误按既有语义传播，后续对象 JSON 调用继续走 JSON 路径

### Requirement: 能力状态并发首次探测收敛一致

进程级能力状态 MUST 通过 `AtomicInt8` 的原子读与比较交换更新；并发首次探测只允许一次 `0 → 1` 或 `0 → 2` 转换生效。无论并发请求的完成顺序如何，状态最终 MUST 收敛为单一值（1 或 2），之后所有调用 MUST 一致地走对应路径，不得出现状态丢失更新或回退到未判定。

#### Scenario: 并发首次探测均成功

- **WHEN** 初始状态为未判定，多个并发调用同时探测且服务端均成功处理 `JSON.GET` / `JSON.SET`
- **THEN** 所有调用均成功返回，最终状态为支持（1），后续调用稳定走 JSON 路径

#### Scenario: 并发首次探测均为 unknown command

- **WHEN** 初始状态为未判定，多个并发调用同时探测且服务端均回复 `unknown command`
- **THEN** 所有调用均通过字符串命令成功返回，最终状态为不支持（2），后续调用不再发送 `JSON.*` 命令

### Requirement: 测试复位入口不改变公开 API

MUST 提供非 `public` 的测试复位入口将进程级能力状态重置为未判定（0），供单元测试隔离用例；该入口 MUST NOT 改变 `Command` 公开方法签名、公开类型或 614 命令方法与签名基线。

#### Scenario: 测试复位后重新探测

- **WHEN** 测试调用复位入口将状态重置为未判定（0），随后首次调用对象 JSON 读写
- **THEN** 调用重新执行一次首次探测并根据服务端结果转换状态，公开 API 与命令签名基线保持不变
