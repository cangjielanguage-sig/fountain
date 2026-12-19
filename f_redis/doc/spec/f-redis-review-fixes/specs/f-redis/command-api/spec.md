## ADDED Requirements

### Requirement: 命令参数拼装必须符合 Redis 语法
所有命令包装 MUST 按 `f_redis/docs/03-命令覆盖清单/*.md` 的语法输出选项组引导关键字、成组参数与互斥选项校验；不得生成服务端必拒的 token 组合。互斥/成组选项冲突时 MUST 在客户端抛 `RedisErrorException`。

#### Scenario: 选项组关键字
- **WHEN** 调用启用 `ZINTER` 聚合选项、`FT.CREATE` 的 `ON`/`INDEXALL`、`CLIENT LIST/KILL`、`COMMAND LIST`、`MODULE LOADEX`、JSON `FORMAT`/`FPHA`、`TS.MRANGE BUCKETTIMESTAMP` 等选项的命令
- **THEN** 发送参数包含对应引导关键字且顺序符合 Redis 语法

#### Scenario: 互斥选项
- **WHEN** 同时指定 `SET NX` 与 `XX`、`ZINTER` 多个聚合策略、`BLMOVE` 同时 `LEFT` 与 `RIGHT`、`BITOP` 多个操作符等
- **THEN** 客户端在发送前抛出 `RedisErrorException`

#### Scenario: 毫秒超时与特殊令牌
- **WHEN** 调用 `CLIENT PAUSE`、`WAIT`、`WAITAOF`、`MIGRATE`、`FT.*` `TIMEOUT`、`TS.*` `BLOCK` 等毫秒字段
- **THEN** 编码为毫秒数值而非秒；`CLIENT UNBLOCK` 只发送 `TIMEOUT`/`ERROR` 令牌；`TS.* DUPLICATE_POLICY BLOCK` 按枚举令牌发送

### Requirement: 命令回复转换与公开返回类型匹配真实回复
每条命令的 `SingleClient` 转换器与 `Command` 接口返回类型 MUST 与 Redis 真实回复形状一致：JSON 系列按 integer/array/OK/nil/多路径区分；`CLIENT ID`、`CLUSTER KEYSLOT`、`CLUSTER BUMPEPOCH`、`LCS`、`PUBSUB NUMSUB`、`ZRANGE* WITHSCORES`、`ZSCAN`、`XPENDING` 等不得在成功回复上抛类型转换异常或静默返回错乱结构。

#### Scenario: JSON 命令真实回复
- **WHEN** `JSON.SET` 返回 Simple `OK`、`JSON.ARRLEN` 返回 Integer、`JSON.GET` 返回 Bulk/多路径数组
- **THEN** 对应方法返回成功值，不抛 `expected json` 异常

#### Scenario: ZRANGE WITHSCORES
- **WHEN** `zrange(..., withscores: true)` 返回非空成员/分值
- **THEN** 返回成对成员分值结构，而非抛 `expected string element`

#### Scenario: XPENDING 默认形态
- **WHEN** `XPENDING` 返回 `[count, min, max, [consumer, count]...]`
- **THEN** 转换结果准确表达摘要与消费者信息，不误解析为顶层扁平 Map

### Requirement: 转换器与 LuaValue 遵循错误契约
`convert` 与 `value.convert` MUST 在形状/空值/奇数长度不符时抛 `RedisErrorException`，不得以 `?? ""` 静默降级或丢尾；`LuaValue.isArray()` 与 `str()` MUST 对错形状返回 `false`/`None`，不得抛异常，且 map/array 判定与 `items()` 一致。

#### Scenario: 错形状 LuaValue
- **WHEN** `EVAL "return 1"` 的返回值调用 `isArray()` 或 `str()`
- **THEN** `isArray()` 返回 `false`、`str()` 返回 `None`

#### Scenario: 畸形扁平回复
- **WHEN** 转换器收到奇数长度的扁平键值数组或 null 成员
- **THEN** 抛出 `RedisErrorException`，不静默丢弃最后元素或将 null 变为空串

### Requirement: 接口签名与可重复参数保持完整能力
`Command` 与分类接口 MUST 保留文档规定的可选参数默认值（或在语言不支持时与文档统一说明）；三元素可重复 block（`GEOADD`、`JSON.MSET`、`TS.MADD`）与文档列出的选项 MUST 有可达入口；`UnavailableNodeCommand` 的构造可见性与异常消息 MUST 符合契约。

#### Scenario: 省略可选参数
- **WHEN** 调用方使用文档/README 示例省略可选参数调用 `set` 等命令
- **THEN** 代码可编译且使用与实现一致的默认值

#### Scenario: 多组重复参数
- **WHEN** 调用 `geoadd`、`jsonMset`、`tsMadd` 传入多组元素
- **THEN** 命令以单次请求携带全部组，而非被压平为单组
