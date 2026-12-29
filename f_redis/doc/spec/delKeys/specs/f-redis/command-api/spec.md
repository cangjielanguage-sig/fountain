# Spec Delta

## ADDED Requirements

### Requirement: Command 提供按模式批量删除入口

`Command` SHALL 提供 `delKeys(scanSize: Int64, pattern: String): Int64` 与 `delKeys(pattern: String): Int64` 两个重载；单参重载 MUST 以默认实现调用 `delKeys(100000, pattern)`。两者返回按内部上限分批 `DEL` 后各批实际删除键的总数。

#### Scenario: 单参调用使用默认扫描规模
- **WHEN** 调用 `command.delKeys(pattern)`
- **THEN** 等价于调用 `command.delKeys(100000, pattern)`

#### Scenario: 扫描规模非法
- **WHEN** 调用 `delKeys(scanSize, pattern)` 且 `scanSize <= 0`
- **THEN** 在发出任何 Redis 命令前抛出 `RedisErrorException`

#### Scenario: 返回值按实际删除数汇总
- **WHEN** 匹配键分多批删除且其中部分键在删除前已过期
- **THEN** 返回各批 `DEL` 回复之和，该值可能小于扫描返回的键个数

### Requirement: 占位命令的 delKeys 抛节点不可用异常

`UnavailableNodeCommand` 的 `delKeys(scanSize, pattern)` 与 `delKeys(pattern)` MUST 抛出消息为 `host:port` 的 `UnavailableNodeException`，不得返回 0 或伪装成功。

#### Scenario: 两个重载均失败
- **WHEN** 在占位命令上调用 `delKeys(10, "k:*")` 或 `delKeys("k:*")`
- **THEN** 均抛出 `UnavailableNodeException`，异常消息为占位节点的 `host:port`
