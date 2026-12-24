# Design

## 1. 目标与约束

- 在 `fountain::f_dbd.multid.MultiDatasource` 内部实现节点健康监听，**不新增公开类型、不改公开签名**（`MultiD` / `MultiDatasource` / `MultiDUrl` / `multiDDriver()` 保持原样）。
- 只允许改变「选哪个节点」的选择表；`DatabasePool`、`DbdDatasource` 与已借出/池内连接一律不重建、不整体关闭。
- 保持既有行为：权重与算法语义、池参数、错误码映射（池耗尽 → `TIMEOUT`，池已关闭 → `CONFIG`）、`preferredPooling = false`。
- 探活必须有界、可取消、异常不杀死定时器；关闭后不再探活、不再选择节点。
- 不新增模块依赖：探活复用 `f_dbd.driver.DbdDatasource` 的建链 `PING` 能力（`connection_timeout` 选项）与 `f_dbd` 已有的 `f_log` 依赖。

## 2. 配置

`MultiDConfig`（`f_dbd/src/multid/Config.cj`）新增两个毫秒配置：

| 键 | 默认值 | 语义 |
| --- | --- | --- |
| `multidbm_nodeCheckInterval` | `5000`（ms） | 节点健康探活周期 |
| `multidbm_nodeCheckTimeout` | `1000`（ms） | 单次探活的建链 `PING` 超时 |

- 解析规则与既有配置一致（`Config.getValue<Int64>`），新增 `positiveMillisOf(key, fallback)`：解析失败、`<= 0` 一律回落默认值，避免 `Timer.repeat` 因非法间隔抛异常或探活无限等待。
- 单位在 README 与配置注释中明确为毫秒；既有 `multidbm_databasePool*` 配置项语义不变。

## 3. 探活方式

每个节点构造一个**独立探活用** `DbdDatasource`：

```cj
probeOptions = 原 opts 中剔除 connection_timeout 后追加 ("connection_timeout", timeoutMs)
probeDatasources[i] = DbdDatasource(nodeUrl, opts: probeOptions)
```

探活执行 `probeDatasources[i].connect()`：

1. `DbdDatasource.connect()` 建 TCP 并在配置了 `connection_timeout` 后发送一次 `PING` 等 `ACK`；
2. 成功即节点在线，随后立即 `close()` 释放这条临时连接；
3. 任一步抛异常（建链失败 / `PING` 超时 / 协议错误）即节点离线，异常不向上传播。

选择独立探活数据源而非节点 `DatabasePool` 的原因：

- 不占用业务连接池的配额、不改 `leased` 计数，也不会因池耗尽误判节点失效；
- 不依赖 `multidbm_databasePoolCheckOnBorrowing` 等池参数；
- 复用 `PING` 内置 `ACK`，不执行 SQL，不触碰物理库与业务会话；
- 每次探活用新连接 + 有界超时，不会残留半死连接；`DbdDatasource.connect()` 在 `PING` 失败时已关闭传输。

探活超时只覆盖 `PING` 往返；TCP 建链沿用系统行为（与业务建链一致）。正常探活开销为每节点每周期一条短连接。

## 4. 状态与选择表

`MultiDatasource` 新增内部状态：

| 成员 | 类型 | 说明 |
| --- | --- | --- |
| `weights` | `Array<Int64>` | 校验后的原始权重（与 URL 节点同序） |
| `algorithmName` | `String` | 已校验的 `random` / `roundrobin` |
| `online` | `Array<AtomicBool>` | 每节点在线状态，初始 `true`（保持旧行为，由周期探活纠正） |
| `probeDatasources` | `Array<DbdDatasource>` | 每节点独立探活数据源 |
| `selection` | `AtomicReference<NodeSelection>` | 当前选择表快照（不可变使用） |
| `checkLock` | `Mutex` | 串行化 `refreshNodes()`，避免定时器与手动调用并发探活/重建 |
| `timer` | `?Timer` | 健康监听定时器，`close()` 取消 |

内部类 `NodeSelection` 持有 `?LoadBalance<Int64, Unit, Connection>`：当在线且正权重的节点集合为空时为 `None`。

`buildSelection(pools, weights, online, algorithmName)`：

- 只统计 `online[i] && weights[i] > 0` 的节点的累计权重 `total`；
- `total <= 0` → `NodeSelection(None)`；
- 否则按原 `algorithmOf(name, total)` 构造 `LoadBalance`，仅对在线正权重节点 `add(weight) { _ => pool.connect() }`；
- 闭包仍捕获原 `pools[i]`，**不重建任何池**。

`connect()`：

- 已关闭 → `DbdException(CONFIG)`（原逻辑）；
- 读取 `selection.load()`；为 `None` → `DbdException(TIMEOUT, 'no available fdbm node: ...')`；
- 有选择表 → 调用 `balance.call(())`，`ConnectionException` 仍按原逻辑映射 `CONFIG` / `TIMEOUT`。

状态切换只由 `refreshNodes()` 驱动：

1. `synchronized(checkLock)` 内检查 `!closed`；
2. 遍历每个节点探活，得到 `ok`；与 `online[i]` 比较，仅在状态变化时 `online[i].store(ok)` 并记日志（上线 INFO / 下线 WARN，带 `host:port`，不含密码）；
3. 有任一变化时 `selection.store(buildSelection(...))` 原子替换选择表；无变化不替换。

## 5. 定时器与生命周期

- 构造末尾创建 `Timer.repeat(interval, interval, { => ... }, style: Delay)`；回调整体 `try/catch` 住异常，内部只调用 `refreshNodes()`，异常绝不逃逸到定时器（`Timer` 任务未捕获异常会使其失效）。
- 首轮探活在 `interval` 之后执行；构造不产生同步 IO（与 `MultiD.open()` 不建链的约定一致）。
- `close()`：`closed.swap(true)` 幂等；取消 `timer`；关闭全部 `probeDatasources`（仅置关闭标志）；随后按原逻辑关闭全部 `pools`。`refreshNodes()` 在每轮开始与每个节点探活前检查 `closed`，关闭后不再变更选择表；正在进行的探活连接自生自灭（临时连接）。
- `refreshNodes()` 为包内方法（由定时回调调用，不是公开 API）；用例通过短周期后台定时器验证周期探活、排除与恢复。

## 6. 并发与竞态

- 选择表是不可变快照，`connect()` 并发读 `AtomicReference.load()` 无需加锁；替换由 `checkLock` 串行化后单次 `store` 发布。
- 正在使用旧快照的 `connect()` 可能短暂命中刚被排除的节点一次（探活与请求天然存在窗口），下一请求即使用新快照；不引入阻塞业务请求的锁。
- `close()` 与探活并发：`closed` 原子标志让探活不再发布新选择表；旧快照里的 `pool.connect()` 由原有池关闭逻辑映射为 `CONFIG`。
- `online` 每节点独立 `AtomicBool`，`buildSelection` 读取时可能看到混合快照，但最终仍只包含当时在线节点；`checkLock` 只保护探活/重建路径，不与业务路径争锁。

## 7. 文档与兼容性

- `f_dbd/README.md` 与 `f_dbd/README_en.md` 的「多节点客户端配置」表新增两行，并在「多节点驱动」补充监听/排除/恢复/不重建池的语义与全离线错误码。
- `f_dbd/doc/详细设计.md` §6.1/§6.4 同步新增 getter 与成员/行为说明。
- 公开 API 不变；默认配置下开启监听（每 5 秒一次短 `PING`）；旧配置无需改动。
- 不涉及协议、fdbm 服务端、错误码数值、依赖版本。

## 8. 测试计划（TDD）

全部在 `f_dbd/src/multid/` 的包内测试中完成，使用 `MultiStub`（`f_net.Server` 内置 `PING` 应答）模拟在线/离线/恢复：

1. **RED→GREEN 配置**：`MultiDConfig` 对两项新配置显式值、默认值、非法值/非正数回落。
2. **RED→GREEN 探活与排除**：短周期后台探活排除端口关闭的节点后，连续借还更新只命中在线节点；全部节点离线时 `connect()` 抛 `TIMEOUT`。
3. **RED→GREEN 持续监听与恢复**：离线节点在原端口重新监听后，后台探活使其重新加入，等权轮询恢复两侧命中；离线期间继续探活失败不影响在线节点。
4. **RED→GREEN 不重建连接池**：`maxSize=1` 且关闭借出检查，先在在线节点借还得到连接实例 `firstLease`，另一节点离线排除后仍借到同一实例，恢复后再次从该节点借到同一实例（`sameConnection`/`refEq`）；离线节点恢复后走原池。
5. **RED→GREEN 后台定时探活**：监听用例全部仅由 `multidbm_nodeCheckInterval=30` 的后台定时器驱动，不手动触发；`close()` 幂等且关闭后 `connect()` 抛 `CONFIG`。
6. **回归**：既有 `MultiDatasource_test.cj` / `MultiD_test.cj` 全部保持通过，`f_dbd` 全量 `cjpm test` 与 `cjpm build` 全绿；必要时跑相邻模块 `fdbm` 回归。
