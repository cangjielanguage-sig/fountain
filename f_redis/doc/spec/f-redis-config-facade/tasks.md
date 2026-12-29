# Tasks

> 执行顺序即依赖顺序；每个任务按 TDD 走（先写失败用例 → 最小实现 → 重构），**跑绿才勾选**。文档与测试随所属任务组同步落地，不集中拖到最后。

## 1. 配置模型与 `RedisConfig`

- [x] 1.1 在 `f_redis/cjpm.toml` 的 `[dependencies]` 增加 `"fountain::f_config" = { path = "../f_config" }`，验证模块可正常解析依赖并编译
- [x] 1.2 新增 `f_redis/src/config/pool_options.cj` 的 `BlockingPoolOptions`（8 字段，默认 `0/0/4/100ms/None/false/true/true`，`commandTimeout = None` 表示继承所属池命令超时），并新增单元测试覆盖默认值与显式值；验证测试通过
- [x] 1.3 新增 `f_redis/src/config/redis_config.cj` 的 `RedisConfig`：公开 27 个 `redis*` 键常量与静态属性，未配置/非法标量回落默认值，非法 `redisMode` 与 `redisHost` 项抛 `RedisErrorException` 并带键名；新增 `RedisConfig_test.cj` 覆盖全部默认值、自定义 8+8 池项、时长/布尔解析、`[IPv6]:port` 多地址、非法模式/地址、空串可选文本，以及 `Config.set/remove` 保存还原（`try/finally`）；验证测试通过
- [x] 1.4 更新 `f_redis/README.md`、`f_redis/README_en.md` 的配置键与默认值表，以及 `f_redis/doc/01-总体设计.md` 的配置包/依赖说明；核对文档键名、默认值与 `RedisConfig` 实现及测试一致

## 2. 池链独立阻塞池配置

- [x] 2.1 `ClientPool` 公开构造入口新增可选 `BlockingPoolOptions`，懒建阻塞池使用其 `initSize/minSize/maxSize/borrowTimeout/commandTimeout/检查开关`，`borrowBlocking` 等待时长与耗尽异常消息使用配置值；扩展 `ClientPoolBlocking_test.cj` 验证默认行为不变、自定义容量/借出超时/命令超时/检查开关生效；测试通过
- [x] 2.2 `MasterSlavePool` 构造器接受阻塞池选项并在主动节点池、懒建从节点池、`switchActive` 重建池时下传；新增/扩展测试验证从节点懒建与切主后的阻塞池配置一致；测试通过
- [x] 2.3 `MultiPool` 与 `MultiMasterSlavePool` 构造器接受阻塞池选项并在 `addNode`/`buildNodePool`/`addShard`/`buildShardPool` 及不可用恢复重建路径下传；新增/扩展测试验证增删/恢复后的池配置一致；测试通过
- [x] 2.4 `ClusterClient` 与 `SentinelClient` 构造器接受阻塞池选项并在 `poolForNode`、槽表刷新新分片、`buildSingleShard`/`buildMultiShard`、拓扑重建与多主池创建路径下传；新增/扩展测试用假 Redis 服务端验证自定义阻塞池配置在刷新/重建后仍生效；测试通过
- [x] 2.5 更新 `f_redis/doc/04-连接池设计.md` 与 `f_redis/README.md`/`README_en.md` 的连接预算/阻塞池说明：改为独立可配置且默认值不变，移除“固定 maxSize=4/100ms”等过时表述；核对文档与实现一致

## 3. 门面扩展与 `Redis.command`

- [x] 3.1 `facade.Redis` 全部池工厂（`single`/`masterSlave`/`multi`/`multiMasterSlave`/动态与静态 `sentinel`/`cluster` 重载）新增阻塞池选项并下传；动态哨兵工厂透传 `debounceWindow`（默认 `1s`）；集群工厂透传 `periodicRefreshInterval`（默认沿用现有周期）；新增/扩展 `Facade*_test.cj` 验证默认不变、自定义参数在各拓扑生效；测试通过
- [x] 3.2 `facade.Redis` 新增 `public static prop command: Command`：每次访问实时读 `RedisConfig`、构造带认证/DB/客户端名/连接超时的 `EndpointConfig`、组装普通池与阻塞池参数，按 `single|multi|sentinel|cluster` 分派，`sentinel` 缺少 `redisMasterName` 抛带键名异常，多主机 `single` 取首个；不缓存客户端/配置；新增 `RedisCommand_test.cj` 用假服务端覆盖四种模式、默认单节点、配置变更后再次访问生效、实例互不共享、认证与超时下发、阻塞池配置下发，清理统一 `try/finally`；测试通过
- [x] 3.3 更新 `f_redis/README.md`、`f_redis/README_en.md`（`Redis.command` 与新配置入口示例）和 `f_redis/doc/09-门面API设计.md`（新增工厂参数、`Redis.command` 签名与配置表）；确保新增示例可编译且与测试口径一致

## 4. 全量验证与规格同步

- [x] 4.1 在 `f_redis` 运行全量 `cjpm test`（含新增与既有单元测试）全部通过，零失败
- [x] 4.2 运行 `python3 f_redis/scripts/gen_commands.py --check` 与 `--check-cj`（或仓库既定生成器校验命令），确认命令签名快照无漂移；验证通过
- [x] 4.3 把本变更的 `proposal.md`、`specs/**`、`design.md`、`tasks.md` 同步到 `f_redis/doc/spec/f-redis-config-facade/`，与 `openspec/changes/f-redis-config-facade/` 内容一致；验证 `diff` 无差异
- [x] 4.4 运行 `openspec validate f-redis-config-facade --strict`（或可用 OpenSpec CLI 的等价校验）确认规格变更文件与场景格式通过校验
