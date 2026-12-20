## ADDED Requirements

### Requirement: RESP 帧解析必须有上界与错误隔离
客户端 SHALL 对帧长度、行长度、容器预分配数量、嵌套深度、数字位数和浮点指数施加明确上限；超过上限或遇到畸形帧时 MUST 抛出 `RedisErrorException`，并回滚解码位置、关闭连接，使连接不得以错位缓冲回池。

#### Scenario: 超限长度帧
- **WHEN** 服务端发送声明超大长度（数组、批量串、行）或深层嵌套的 RESP 帧
- **THEN** 解码器在预分配/递归前拒绝，抛出 `RedisErrorException`，不分配对应规模数组或栈帧

#### Scenario: RESP2 批量串长度上限
- **WHEN** RESP2 连接收到 `$` 后声明超出批量长度上限（与容器上限同量级或独立常量）的数字
- **THEN** 解码器立即抛出 `RedisErrorException`，不得仅依赖缓冲区上限或等待声明长度字节到达

#### Scenario: 协议解析中途失败
- **WHEN** 解码器在读取非法前缀、非法数字、非法 UTF-8 行或负属性数后抛错
- **THEN** 解码位置恢复到帧起始或连接被关闭，`Resp.readReply` 不再让异常后的连接返回池

### Requirement: RESP3 double 与数值文本遵循 Redis 语法
RESP3 double 解析 MUST 支持 `inf`、`-inf`、`nan`、正号、指数形式并拒绝尾随字符；RESP2 批量浮点转换 MUST 接受 `%.17g` 指数形式与 `inf`，且在异常时抛出 `RedisConnection`/`RedisErrorException` 而非返回错误数值。

#### Scenario: 合法特殊浮点
- **WHEN** 服务端返回 `,inf`、`,-inf`、`,nan` 或 `"1.5e+10"`
- **THEN** 解析为对应浮点值，不抛异常且数值正确

#### Scenario: 非法尾随字符
- **WHEN** 浮点文本为 `"1.5abc"`
- **THEN** 转换失败并抛出 `RedisErrorException`

### Requirement: 超时实现不得线性创建休眠线程
带超时的连接/命令读取 MUST 使用有界超时机制（socket 读超时或共享调度），不得为每次命令创建睡满超时时间的线程；命令成功返回后 MUST 不残留看门狗线程，且超时边界不得出现“命令已成功但连接被关闭”的竞态。

#### Scenario: 高频带超时命令
- **WHEN** 连续执行大量 `commandTimeout: Some(30s)` 命令且均快速成功
- **THEN** 存活线程数不随命令数线性增长

### Requirement: RESP2 回落连接上的订阅必须可用
`Subscription` MUST 在 RESP3 与 RESP2 回落下均能解析订阅确认与消息（RESP2 的 `*N` 数组帧），不得静默丢弃；读线程遇到非 UTF-8 负载或解析异常时 MUST 标记停止/关闭并释放连接，不得假死。

#### Scenario: RESP2 订阅消息
- **WHEN** 连接协商回落到 RESP2 并收到 `message`/`pmessage`/`subscribe` 数组帧
- **THEN** 订阅队列可消费对应 `PubSubMessage`，且 `next` 不再永久返回空

#### Scenario: 非 UTF-8 负载
- **WHEN** 订阅消息负载包含任意字节序列
- **THEN** 读线程不因 UTF-8 转换异常退出，按二进制安全契约暴露负载或明确失败并关闭订阅

### Requirement: 订阅队列与写路径有界且线程安全
订阅队列 MUST 有容量上限或明确拒绝/丢弃策略并暴露可观测计数；所有 `subscribe`/`unsubscribe`/`psubscribe`/`punsubscribe`/`close` MUST 对同一 `Resp` 的写入串行化，关闭与写操作并发不得交错 RESP 帧。

#### Scenario: 队列达到上限
- **WHEN** 消费停止且服务端持续推送消息
- **THEN** 队列不无限增长，按设定策略拒绝/丢弃并计数

#### Scenario: 并发订阅调用
- **WHEN** 多线程同时调用订阅方法与 `close()`
- **THEN** 写出帧保持完整，连接关闭后不再写入

#### Scenario: 多订阅队列丢弃计数
- **WHEN** `MultiSubscription` 队列达到上限后继续有消息到达
- **THEN** 按有界策略丢弃并可通过公开方法读取累计丢弃计数，队列不无限增长

### Requirement: 推送分发与协议类型可见性符合契约
`onPush(handler: (PushFrame) -> Unit)` 与 `droppedPushCount(): Int64` MUST 作为公开 API 在 `SingleClient`（及可用的池委派入口）上可用，覆盖 RESP3 `CLIENT TRACKING` 推送等场景；无回调时内建推送 MUST 丢弃并累计丢弃计数。`Reply` MUST 保持模块内 `protected`（不出现在类型化命令公开签名中），`rawExecute`/`rawExecuteBytes` 返回 `PendingReply`；`PushFrame` 作为公开回调载荷类型对外可见，相关文档（含 `docs/08-RESP层设计.md`）MUST 与实现一致。

#### Scenario: CLIENT TRACKING 推送接线
- **WHEN** 开启 `CLIENT TRACKING` 并使服务端推送失效通知（RESP3 push 帧）
- **THEN** 已注册 `onPush` 收到 `PushFrame`；未注册回调时 `droppedPushCount()` 递增

#### Scenario: 协议类型可见性
- **WHEN** 模块外调用类型化命令或使用 `rawExecute`/`rawExecuteBytes`
- **THEN** 公开签名不出现 `Reply`，原始逃生口返回 `PendingReply`，回调参数类型 `PushFrame` 可被外部引用

### Requirement: Resp 写失败与关闭生命周期一致
`Resp` 任何写失败路径 MUST 关闭底层 socket 并置终态；`close()` MUST 幂等且无论终态如何都确保 socket 关闭；pipeline 写异常与错误帧语义 MUST 与文档一致，不得将半包/残留回复连接归还池。

#### Scenario: 写失败后调用 close
- **WHEN** 对端 RST 或断连导致写失败，随后调用方/池调用 `close()`
- **THEN** socket 被关闭，不泄漏 fd，后续使用抛连接关闭异常
