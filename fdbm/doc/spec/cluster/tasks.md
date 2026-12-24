# Tasks

> DoD（每个任务）：先写失败用例（Red，确认为需求缺失导致失败）→ 最小实现（Green）→ 重构；
> `f_dbd` 全量 `cjpm test` 全绿，`cjpm build` 通过；行为与 `doc/详细设计.md` / README 一致；不新增公开 API。

## 1. 配置解析（`MultiDConfig`）

- [x] 1.1 红：`MultiDatasourceHealthTest` 以 `multidbm_nodeCheckInterval=30` / `multidbm_nodeCheckTimeout=80` 驱动行为用例，
      未实现监听时 `excludesDeadNodeAndRejoinsAfterRecovery`、`exclusionAndRecoveryDoNotRebuildPools` 失败
      （`/tmp/fdbd_red.log`：2 FAILED / 3 PASSED edge）；绿灯后补充 `MultiDConfig` 显式值、默认值、非法/非正数回落单测
- [x] 1.2 绿：`Config.cj` 新增 `NODE_CHECK_INTERVAL` / `NODE_CHECK_TIMEOUT` 与 `getNodeCheckInterval()` /
      `getNodeCheckTimeout()`（`positiveMillisOf`，默认 5000ms / 1000ms）
- [x] 1.3 重构并确认 `MultiDConfigTest` 全绿（`*MultiD*` 过滤 22/22 PASSED）

## 2. 节点探活与失效排除

- [x] 2.1 红：`MultiDatasourceHealthTest` 增加「一节点端口关闭 → 后台探活排除 → 连续 6 次更新成功且 20 次更新只命中在线节点」用例（先确认失败）
- [x] 2.2 红：增加「全部节点离线 → `connect()` 抛 `DbdException(TIMEOUT)`」用例
- [x] 2.3 绿：`Datasource.cj` 引入 `NodeSelection`、`online`、`probeDatasources`、`selection` 与 `refreshNodes()` /
      `probeNode()` / `buildSelection()`；`connect()` 改读选择表；每节点用带 `connection_timeout` 的独立 `DbdDatasource` 做 `PING` 探活
- [x] 2.4 绿：探活异常只记 DEBUG 并返回离线，不影响其余节点与定时器

## 3. 持续监听与恢复重入

- [x] 3.1 红：`MultiStub` 支持固定端口重建（可选端口构造 + 幂等 `close()`），增加「节点恢复监听 → 后台探活重入 → 等权轮询重新命中两节点」用例
- [x] 3.2 红：离线节点持续探活失败仍保持离线、在线节点正常（由恢复用例「仅在线节点承接 20 次完整更新」断言）
- [x] 3.3 红：增加零权重节点恢复后仍不被选择的回归断言（`roundrobin,1,0`，恢复后 10 次更新全部命中正权重节点）
- [x] 3.4 绿：`refreshNodes()` 每轮逐节点探活；`online` 恢复后以原权重重建选择表并记上线日志

## 4. 不重建连接池

- [x] 4.1 红：新增用例：`maxSize=1`、关闭池检查，先借还首条连接得到 `firstLease`；另一节点离线排除后再次借到同一连接实例（`sameConnection`，即 `refEq`），恢复后再从该节点借到同一实例
- [x] 4.2 绿：确认实现仅替换选择表，未关闭或重建 `pools` / `probeDatasources`；恢复节点继续使用原 `DatabasePool`

## 5. 定时器与关闭

- [x] 5.1 红：全部监听用例仅经短周期（`multidbm_nodeCheckInterval=30`）后台定时探活驱动，不手动调用 `refreshNodes()`；
      停节点后轮询等待，业务请求最终只命在线节点
- [x] 5.2 红：新增 `close()` 取消定时器与 `connect()` → `CONFIG` 用例（重复 `close()` 幂等）
- [x] 5.3 绿：构造末尾创建 `Timer.repeat(interval, interval, { => monitorTick() }, style: Delay)` 并整体捕获异常；
      `close()` 取消定时器、关闭探活数据源并保持原池关闭顺序

## 6. 回归与文档

- [x] 6.1 `f_dbd` 全量 `cjpm test` 与 `cjpm build` 通过（WSL Ubuntu-24.04）
      → 全量 `TOTAL 222 / PASSED 222 / ERROR 0 / FAILED 0`（`/tmp/fdbd_full.log`）；
      构建 `/tmp/fdbd_build.log`（`EXIT=0`）
- [x] 6.2 相邻模块 `fdbm` 回归 `cjpm test` 全绿
      → `TOTAL 255 / PASSED 255 / ERROR 0 / FAILED 0`（`/tmp/fdbm_full.log`）
- [x] 6.3 更新 `f_dbd/README.md` 与 `f_dbd/README_en.md`（新增两项配置、多节点监听语义与全离线错误码）
- [x] 6.4 更新 `f_dbd/doc/详细设计.md` §6.1 / §6.4
- [x] 6.5 `openspec validate fdbm-cluster-node-health --strict` 通过；四件套同步落盘 `fdbm/doc/spec/cluster/`
- [x] 6.6 `openspec archive fdbm-cluster-node-health` 归档并用最终版覆盖更新 `fdbm/doc/spec/cluster/`
