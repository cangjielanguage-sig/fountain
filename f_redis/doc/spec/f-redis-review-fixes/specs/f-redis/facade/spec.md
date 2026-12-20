## ADDED Requirements

### Requirement: 门面参数必须真实透传或明确提示
`Redis` 门面工厂 MUST 将公开参数（含池尺寸/超时/检查开关、`kickUnavailable`、认证与 DB 配置）真实传递给底层构造；无法生效的参数 MUST 通过一次性提示或错误告知，不得静默忽略。`notifyKickIgnoredOnce` MUST 使用原子操作保证全局只提示一次。

#### Scenario: Cluster kickUnavailable
- **WHEN** 以 `kickUnavailable: true` 构造集群客户端
- **THEN** 参数生效，或与单主路径一致触发忽略提示，不静默丢弃

### Requirement: 门面广播能力覆盖多节点拓扑或文档如实说明
`Redis.broadcast` MUST 对其声明支持的拓扑（含 `SentinelClient`/`ClusterClient` 或多节点池）提供可用实现，或在文档/注释中明确列出支持范围并给出错误消息；不得承诺“跨拓扑统一入口”却对哨兵/集群直接抛错而无替代入口。

#### Scenario: 广播到多节点拓扑
- **WHEN** 对哨兵或集群客户端调用 `Redis.broadcast`
- **THEN** 全局广播命令按拓扑送达所有数据节点，或返回与文档一致的明确不支持错误

### Requirement: 门面与模块文档必须与公开 API 一致
`f_redis/README.md`/`README_en.md`、`docs/01~09`、`doc/spec/f-redis-client/**`、`docs/03-命令覆盖清单/**`、`scripts/README.md` 与生成器 MUST 反映真实公开 API、默认值、能力范围与命令统计；文档示例可编译；`gen_commands.py` 的 `--check`/`--check-cj` 校验范围与 README 描述一致并覆盖双路径产物。

#### Scenario: 文档示例编译
- **WHEN** 使用 `docs/09` 与 README 中的示例代码接入 `f_redis`
- **THEN** 示例中的类型、构造器与参数名均可编译通过；经 `Command` 接口调用命令时显式传入命名参数（接口不声明默认值），或示例按文档口径使用具体客户端变量

#### Scenario: 生成器一致性
- **WHEN** 运行 `gen_commands.py --check` 与 `--check-cj`
- **THEN** 03 清单骨架、接口签名、SingleClient 与池委派保持同一来源且无漂移

### Requirement: 开源合规与测试有效性
所有新增/修改的 `f_redis` 源文件与测试文件 MUST 包含完整 Apache 2.0 许可证头（含存量 `f_redis.cj` 与 6 个截断短版文件）；测试 MUST 覆盖其声称的失败/并发/配置分支，不得存在恒真断言、虚假覆盖、跨线程无同步共享状态或断言失败即泄漏假服务端/连接：关键路径用例清理 MUST 使用 `try/finally`。

#### Scenario: 测试失败清理
- **WHEN** 用例中任一断言失败
- **THEN** 假服务端、监听 socket、池与后台线程仍通过 `finally` 释放
