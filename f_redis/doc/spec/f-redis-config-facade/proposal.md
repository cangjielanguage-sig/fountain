# Proposal

## Why

`f_redis` 的门面工厂已经能构造六种拓扑，但业务接入方必须自己从 `f_config` 读取配置、拼接 `EndpointConfig` 并逐个传入池参数；同时阻塞命令的独立池参数在 `ClientPool` 内部写死（`0/0/4/100ms/false/true/true`），无法按部署环境调整。需要提供配置驱动的统一入口，并把阻塞池配置贯通整条池链，保证默认值下行为与现状完全一致。

## What Changes

- 新增 `fountain::f_redis.config.RedisConfig`：实时读取 `fountain::f_config` 中以 `redis` 开头的 camelCase 配置项；未配置项返回默认值；覆盖模式、节点列表（支持 `[IPv6]:port`）、认证与辅助项、普通池与阻塞池各 8 项参数；非法模式/地址明确报错。
- 新增 `BlockingPoolOptions` 值对象：集中承载阻塞池 8 项参数，默认值保持现有行为（`initSize = minSize = 0`、`maxSize = 4`、`borrowTimeout = 100ms`、`checkOnCreation = false`、`checkOnBorrowing = true`、`checkOnReturning = true`，未显式设置命令超时时继承所属池的命令超时）。
- 扩展池链（`ClientPool` / `MasterSlavePool` / `MultiPool` / `MultiMasterSlavePool` / `ClusterClient` / `SentinelClient`）：接受并逐层下传独立阻塞池配置，覆盖懒建池、从节点池、分片增删/恢复、槽表刷新与哨兵重建路径。
- 扩展门面 `fountain::f_redis.facade.Redis`：所有门面工厂支持独立阻塞池配置；哨兵入口透传 `debounceWindow`，集群入口透传周期刷新间隔；新增 `public static prop command: Command`，每次访问读取 `RedisConfig` 并按 `redisMode` 构造 `single` / `multi` / `sentinel` / `cluster` 拓扑，不缓存实例。
- `f_redis/cjpm.toml` 增加 `fountain::f_config` 依赖；同步 README（中英）、`doc/01`、`doc/04`、`doc/09` 与测试。

## Capabilities

### New Capabilities

- `f-redis/config-driven`: `RedisConfig` 对 `f_config` 配置项的读取、默认值、解析与错误语义，以及阻塞池选项值对象的默认约定

### Modified Capabilities

- `f-redis/facade`: 新增配置驱动入口 `Redis.command`；门面工厂接受独立阻塞池配置并透传哨兵/集群刷新与去抖参数
- `f-redis/connection-pooling`: 池链支持独立阻塞池配置，默认值保持现有行为，并在所有拓扑/重建路径上一致下传

## Impact

- **新增代码**：`f_redis/src/config/redis_config.cj`、`f_redis/src/config/pool_options.cj`；`facade/facade.cj` 扩展工厂与新增 `command` 属性。
- **修改代码**：`f_redis/cjpm.toml`（依赖 `f_config`）、`f_redis/src/pool/client_pool.cj`、`master_slave_pool.cj`、`multi_pool.cj`、`multi_master_slave_pool.cj`、`f_redis/src/cluster/cluster_client.cj`、`f_redis/src/sentinel/sentinel_client.cj`。
- **公开 API**：新增 `RedisConfig`、`BlockingPoolOptions`、`Redis.command`；池与门面构造器新增带默认值的命名参数，既有调用零破坏。
- **文档**：`f_redis/README.md`、`f_redis/README_en.md`、`f_redis/doc/01-总体设计.md`、`doc/04-连接池设计.md`、`doc/09-门面API设计.md`，并同步本变更四件套到 `f_redis/doc/spec/f-redis-config-facade/`。
- **测试**：新增 `RedisConfig_test.cj`、`RedisCommand_test.cj`、阻塞池配置与透传用例；沿用假 Redis 服务端，清理使用 `try/finally`。
