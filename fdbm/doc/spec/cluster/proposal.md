# Proposal

## Why

f_dbd 的多节点驱动（`multidbm://` / `multidbd://`）目前只在 `MultiDatasource` 初始化时按 URL 为每个 fdbm 节点各建一个 `DatabasePool` 并组装一次负载均衡选择表；没有任何节点健康监听。任一 fdbm 节点宕机后，它仍留在选择表里，后续 `connect()` 按权重继续命中失效节点并直接向应用抛 `TIMEOUT` / `CONFIG`，而健康节点并未被利用；节点恢复后也没有状态回切，客户端只能重启重建数据源。

需求要求：fdbm 集群的连接池持续监听节点状态，失效节点自动从集群连接池排除并继续监听，恢复后重新加入；整个排除与恢复过程不得重建整个连接池。

## What Changes

- `MultiDatasource` 增加**节点健康监听**：按周期对每个节点执行有超时上限的探活（复用 `f_dbd` 驱动建链时的 `PING` 握手），维护每节点在线状态。
- 探活失败 → 将节点标记为离线并从负载均衡选择表排除；后续 `connect()` 只从在线节点按原有权重与算法选择。探活成功后继续监听离线节点，恢复时重新加入选择表并保留原权重。
- 排除与恢复只**替换负载均衡选择表**，`DatabasePool` / `DbdDatasource` 实例与既有连接保持不变，不重建整个连接池。
- 新增两个 `multidbm_*` 配置项：`multidbm_nodeCheckInterval`（ms，默认 `5000`）与 `multidbm_nodeCheckTimeout`（ms，默认 `1000`）；非法或非正数回落默认值。
- `close()` 取消监听定时器并关闭原有资源；关闭后 `connect()` 仍抛 `DbdException(CONFIG)`。
- 同步更新 `f_dbd/README.md`、`f_dbd/README_en.md` 与 `f_dbd/doc/详细设计.md`；规格产物落盘 `fdbm/doc/spec/cluster/`。

## Capabilities

### New Capabilities

- `f-dbd/cluster-node-health`: 多节点 fdbm 客户端数据源的节点健康监听、失效排除、恢复重入与不重建连接池的约束。

### Modified Capabilities

无。

## Impact

- 代码：`f_dbd/src/multid/Config.cj`（新增两项配置解析）、`f_dbd/src/multid/Datasource.cj`（监听、探活、选择表切换、关闭清理）。
- 测试：`f_dbd/src/multid/MultiD_test.cj`、`f_dbd/src/multid/MultiDatasource_test.cj`，`f_dbd/src/multid/stub_test.cj` 仅补充固定端口重启能力。
- API / 兼容性：公开入口与签名不变（`MultiD` / `MultiDatasource` / `MultiDUrl` / `multiDDriver()` 均保持）；新增配置项均有默认值，旧部署无需修改；不新增公开类型。
- 依赖：不引入新模块（探活复用 `f_dbd.driver.DbdDatasource` 与既有 `connection_timeout` 选项）。
- 行为：在线节点权重与算法语义、池参数、错误码映射保持不变；全部节点离线时 `connect()` 抛 `DbdException(TIMEOUT)`。
