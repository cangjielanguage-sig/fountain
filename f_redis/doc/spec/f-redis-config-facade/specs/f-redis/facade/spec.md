# Spec Delta

## ADDED Requirements

### Requirement: 配置驱动的统一入口

`Redis` SHALL 提供 `public static prop command: Command`，每次访问都重新读取 `RedisConfig`、构造 `EndpointConfig` 与池选项，并按 `redisMode` 返回 `single`、`multi`、`sentinel`、`cluster` 对应拓扑的客户端；不得缓存客户端、连接或配置快照。所有构造出的 `EndpointConfig` MUST 继承 `redisUser`/`redisAuth`/`redisDb`/`redisClientName`/`redisConnectTimeout`；普通池、阻塞池、`kickUnavailable`、`periodicRefreshInterval`、`debounceWindow` MUST 下发到对应拓扑。`single` 使用主机列表首个地址，其余模式使用完整列表；`sentinel` 缺少 `redisMasterName` 时 MUST 抛出 `RedisErrorException` 并指明键名。

#### Scenario: 默认配置使用单节点

- **WHEN** 未配置任何 `redis*` 项并访问 `Redis.command`
- **THEN** 按 `single` 拓扑连接 `127.0.0.1:6379`，使用默认普通池与阻塞池参数

#### Scenario: 按模式选择拓扑

- **WHEN** `redisMode` 分别为 `multi`、`sentinel`、`cluster` 并配置相应主机列表
- **THEN** 分别构造多主池、哨兵客户端、集群客户端；哨兵使用 `redisMasterName` 作为主名，集群以全部主机作为种子

#### Scenario: 哨兵缺少主名

- **WHEN** `redisMode=sentinel` 且未配置 `redisMasterName`
- **THEN** 访问 `Redis.command` 抛出 `RedisErrorException`，消息包含 `redisMasterName`

#### Scenario: 认证与超时下发

- **WHEN** 配置 `redisUser`、`redisAuth`、`redisDb`、`redisClientName`、`redisConnectTimeout`
- **THEN** 每个初始与拓扑发现得到的 `EndpointConfig` 都携带这些值，握手与建连按此执行

#### Scenario: 每次访问新建实例

- **WHEN** 连续两次访问 `Redis.command`
- **THEN** 得到两个互不共享连接/池的客户端；两次之间修改 `redisHost` 或池配置，第二次访问使用新配置

#### Scenario: 阻塞池配置由配置驱动

- **WHEN** 配置 `redisBlocking*` 并通过 `Redis.command` 构造任意拓扑
- **THEN** 底层所有普通池的阻塞池使用该配置（未配置项取阻塞池默认值），普通池参数不受影响

### Requirement: 门面工厂透传独立阻塞池配置

`Redis` 中所有构造池客户端的静态工厂 MUST 接受可选阻塞池选项参数（`BlockingPoolOptions`）并原样下传到其内部创建的全部池；未提供时 MUST 使用默认阻塞池选项并保持现有行为。门面哨兵工厂 SHALL 透传 `debounceWindow`（默认 `1s`）与 `periodicRefreshInterval`；门面集群工厂 SHALL 透传 `periodicRefreshInterval`（未指定时保持现有默认周期）。

#### Scenario: 默认阻塞池行为不变

- **WHEN** 不提供阻塞池选项调用任一原有门面工厂
- **THEN** 阻塞池仍为 `0/0/4/100ms/false/true/true`，命令超时继承门面普通池的命令超时

#### Scenario: 自定义阻塞池参数透传

- **WHEN** 通过 `single`/`masterSlave`/`multi`/`multiMasterSlave`/`sentinel`/`cluster` 工厂传入自定义 `BlockingPoolOptions`（如 `maxSize=8`、`borrowTimeout=500ms`、自定义检查开关）
- **THEN** 对应拓扑中每个节点/分片创建的阻塞池都使用该配置，普通池参数保持原值

#### Scenario: 哨兵去抖与周期刷新透传

- **WHEN** 通过门面哨兵工厂传入 `debounceWindow` 与 `periodicRefreshInterval`
- **THEN** 构造出的 `SentinelClient` 使用传入值进行拓扑重建去抖与定期刷新

#### Scenario: 集群周期刷新透传

- **WHEN** 通过门面集群工厂传入 `periodicRefreshInterval`
- **THEN** 构造出的 `ClusterClient` 使用该周期执行槽表刷新
