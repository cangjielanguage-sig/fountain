# Spec Delta

## Purpose

定义 `RedisConfig` 如何从 `fountain::f_config` 读取 Redis 连接与池配置、应用默认值并拒绝非法配置，以及 `BlockingPoolOptions` 的默认语义。

## ADDED Requirements

### Requirement: 配置实时读取与键命名

`RedisConfig` SHALL 每次访问都通过 `fountain::f_config` 读取当前配置值，不得缓存；配置键 MUST 使用以 `redis` 为前缀的 camelCase 名称（如 `redisMode`、`redisHost`、`redisRegularInitSize`）。未配置的键 MUST 返回规定的默认值。

#### Scenario: 未配置时返回默认值

- **WHEN** 所有 `redis*` 配置键均未设置并访问 `RedisConfig` 各项
- **THEN** 返回各配置项规定的默认值，不抛异常

#### Scenario: 运行期变更即时生效

- **WHEN** 通过 `f_config.Config.set`/`remove` 修改或删除某项配置后再次访问 `RedisConfig`
- **THEN** 下次访问返回最新配置值，不使用旧缓存

### Requirement: 拓扑模式与节点地址解析

`redisMode` SHALL 接受 `single`、`multi`、`sentinel`、`cluster`（忽略首尾空白与大小写），未配置时默认 `single`；其他取值 MUST 抛出 `RedisErrorException` 并在消息中指明键名与非法值。`redisHost` MUST 为逗号分隔的 `ip:port` 或 `[IPv6]:port` 列表，默认 `127.0.0.1:6379`；空串或无有效项按未配置处理，任一非法地址 MUST 抛出 `RedisErrorException` 并指明键名与非法项。列表顺序 MUST 保留。

#### Scenario: 默认模式与地址

- **WHEN** `redisMode` 与 `redisHost` 均未配置
- **THEN** 模式为 `single`，主机列表为 `127.0.0.1:6379`

#### Scenario: 多个地址与 IPv6

- **WHEN** `redisHost` 为 `127.0.0.1:6379, [::1]:6380, [2001:db8::1]:6381`
- **THEN** 解析为按原顺序排列的三个 `(host, port)` 项，IPv6 主机不含方括号

#### Scenario: 非法模式

- **WHEN** `redisMode` 配置为未知取值（如 `standalone`）
- **THEN** 访问 `RedisConfig` 抛出 `RedisErrorException`，消息包含 `redisMode` 与该非法值

#### Scenario: 非法节点地址

- **WHEN** `redisHost` 包含无法解析的地址（如 `127.0.0.1:99999`）
- **THEN** 访问 `RedisConfig` 抛出 `RedisErrorException`，消息包含 `redisHost` 与非法项

### Requirement: 连接与辅助项默认值

`RedisConfig` SHALL 提供 `redisAuth`、`redisUser`、`redisMasterName`、`redisDb`、`redisClientName`、`redisConnectTimeout`、`redisKickUnavailable`、`redisPeriodicRefreshInterval`、`redisDebounceWindow` 的读取。未配置时默认值依次为：无密码（`None`）、无用户名（`None`）、无主名（`None`）、`0`、无客户端名（`None`）、`3s`、`false`、`30s`、`1s`。可选文本项为空串时 MUST 视为未配置；时长项 SHALL 按 `Duration` 文本（如 `30s`、`100ms`）解析，非法或负值回落默认值；布尔项接受 `true`/`false`/`1`/`0`（忽略大小写与首尾空白），非法回落默认值。

#### Scenario: 辅助项默认值

- **WHEN** 上述辅助配置项均未配置
- **THEN** 分别得到 `None`、`None`、`None`、`0`、`None`、`3s`、`false`、`30s`、`1s`

#### Scenario: 空字符串视为未设置

- **WHEN** `redisAuth`、`redisUser`、`redisMasterName`、`redisClientName` 配置为空字符串
- **THEN** 对应项返回 `None`

#### Scenario: 时长与布尔解析

- **WHEN** `redisConnectTimeout=250ms`、`redisPeriodicRefreshInterval=1m`、`redisDebounceWindow=0s`、`redisKickUnavailable=TRUE`
- **THEN** 分别解析为 `250ms`、`1m`、`0s`、`true`；非法时长或非布尔文本回落默认值

### Requirement: 普通池与阻塞池配置项

`RedisConfig` SHALL 暴露 `redisRegular{InitSize,MinSize,MaxSize,BorrowTimeout,CommandTimeout,CheckOnCreation,CheckOnBorrowing,CheckOnReturning}` 与 `redisBlocking{InitSize,MinSize,MaxSize,BorrowTimeout,CommandTimeout,CheckOnCreation,CheckOnBorrowing,CheckOnReturning}`。未配置时默认值分别为：普通池 `5/5/64/无限等待(borrowTimeout)/30s/false/true/false`，阻塞池 `0/0/4/100ms/30s/false/true/true`。计数、超时或开关解析失败或越界（负尺寸、非法时长、非法布尔）MUST 回落默认值；命令超时解析结果为 `Some(Duration)`。

#### Scenario: 普通池默认值

- **WHEN** 所有 `redisRegular*` 未配置
- **THEN** 得到 `initSize=5`、`minSize=5`、`maxSize=64`、`borrowTimeout=Duration.Max`、`commandTimeout=Some(30s)`、`checkOnCreation=false`、`checkOnBorrowing=true`、`checkOnReturning=false`

#### Scenario: 阻塞池默认值

- **WHEN** 所有 `redisBlocking*` 未配置
- **THEN** 得到 `initSize=0`、`minSize=0`、`maxSize=4`、`borrowTimeout=100ms`、`commandTimeout=Some(30s)`、`checkOnCreation=false`、`checkOnBorrowing=true`、`checkOnReturning=true`

#### Scenario: 自定义池参数

- **WHEN** 配置 `redisRegularMaxSize=32`、`redisRegularBorrowTimeout=5s`、`redisBlockingMaxSize=8`、`redisBlockingBorrowTimeout=250ms`
- **THEN** 对应池参数读取为配置值，其余项保持默认值

#### Scenario: 非法池参数回落

- **WHEN** 配置 `redisRegularMaxSize=-1`、`redisBlockingBorrowTimeout=not-a-duration` 或 `redisRegularCheckOnBorrowing=maybe`
- **THEN** 对应项回落各自的默认值，不抛异常

### Requirement: 阻塞池选项默认语义

`BlockingPoolOptions` SHALL 集中承载阻塞池 8 项参数，默认值为 `initSize = minSize = 0`、`maxSize = 4`、`borrowTimeout = 100ms`、`checkOnCreation = false`、`checkOnBorrowing = true`、`checkOnReturning = true`；`commandTimeout` 默认 `None`，表示继承所属池的命令超时，以保持直接构造池时的现有行为。

#### Scenario: 默认构造阻塞池选项

- **WHEN** 以默认参数构造 `BlockingPoolOptions`
- **THEN** 其字段与阻塞池现有硬编码行为一致，`commandTimeout` 为 `None`

#### Scenario: 显式指定命令超时

- **WHEN** 构造 `BlockingPoolOptions(commandTimeout: Some(5s))`
- **THEN** 阻塞池连接使用 `5s` 命令超时，不影响普通池
