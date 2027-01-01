# Spec Delta: f-ui/reactive

## Purpose

定义 `f_ui` 的细粒度响应式内核：可写状态、派生值、副作用与生命周期域，支持自动依赖收集、批量刷新、判等策略与可靠释放，使界面更新只落到受影响的依赖者。

## ADDED Requirements

### Requirement: 可写状态与只读能力
系统 SHALL 提供可写状态 `Signal<T>` 与只读能力接口 `Readable<T>`；读取 `value` 时 MUST 记录当前活跃依赖并返回当前值，写入时 MUST 更新值、递增版本并按判等策略决定是否通知订阅者；`Readable` 不得暴露写入能力。

#### Scenario: 读写与版本递增
- **WHEN** 创建 `Signal<Int64>(1)`，读取 `value` 后写入 2
- **THEN** 读取返回 1 与 2，版本号随每次写递增

#### Scenario: 相等值不通知
- **WHEN** 对 `Signal<Int64>(5)` 写入相同值 5（默认判等策略）
- **THEN** 依赖者不被标记为脏，版本号不递增

#### Scenario: 自定义判等与永不相等策略
- **WHEN** 以自定义比较器或以总是判定为不相等的策略构造状态并写入等值
- **THEN** 按自定义比较结果决定是否通知，或每次写入都通知

#### Scenario: 只读接口不暴露写入
- **WHEN** 仅持有 `Readable<T>` 引用的调用方尝试写入状态
- **THEN** 编译期不可用写入操作（不提供写入方法）

### Requirement: 派生值与无 glitch 更新
系统 SHALL 提供 `Computed<T>` 派生值：求值时自动收集依赖、懒求值并缓存结果；当多个上游依赖在同一批次中变化时 MUST 仅重算一次且基于最新上游值，不产生中间态（glitch）；依赖集合变化时 MUST 先清空旧依赖再收集新依赖，不累积。

#### Scenario: 懒求值与缓存
- **WHEN** 构造 `Computed` 并在未读取前多次修改上游状态
- **THEN** 构造与修改期间求值函数不执行，首次读取时才执行一次并缓存

#### Scenario: 同批多上游只重算一次
- **WHEN** 在与两个上游状态相关的派生值被读取前同时修改两个上游
- **THEN** 派生值只重算一次且看到两个上游的最新值

#### Scenario: 动态依赖
- **WHEN** 派生值依据条件只读取两个状态之一，随后条件切换
- **THEN** 旧依赖不再触发重算，新依赖触发重算

### Requirement: 批量更新与不追踪读取
系统 SHALL 提供 `batch(fn)` 与 `untracked(fn)`：嵌套 `batch` 只在最外层结束时统一通知并去重待通知节点；`untracked(fn)` 内读取任何状态 MUST 不建立依赖；`batch` 内的异常 MUST 保证批次仍能结束且不留下半提交的订阅状态。

#### Scenario: 嵌套 batch 合并通知
- **WHEN** 在嵌套 `batch` 中多次修改同一状态并在最外层结束后读取派生值
- **THEN** 订阅者与派生值在批次结束后只收到一次通知/重算

#### Scenario: untracked 不建立依赖
- **WHEN** 在 `Computed` 内用 `untracked` 读取某状态后再修改该状态
- **THEN** 该 `Computed` 不因该状态变化而失效

#### Scenario: 异常后状态一致
- **WHEN** `batch` 回调抛出异常
- **THEN** 异常向上传播，批次结束且后续写入仍能正常通知

### Requirement: 副作用与重入保护
系统 SHALL 提供 `Effect`：依赖变化后标记为脏并合并到统一 flush 时执行（同帧多次写入只执行一次）；副作用执行中如写入了自身依赖 MUST 标记为待执行并在本次执行结束后再执行一次，不得递归导致栈溢出；无限重入超过次数上限 MUST 终止并报告诊断错误。

#### Scenario: 合并多次写入
- **WHEN** 一次 `batch` 中多次修改某状态，随后 flush 副作用
- **THEN** 副作用只执行一次且读到最终值

#### Scenario: 自触发再执行
- **WHEN** 副作用执行中修改自身依赖一次
- **THEN** 本次执行结束后再执行一次，不递归溢出，第二次不再自触发后停止

#### Scenario: 重入超限报错
- **WHEN** 副作用每次执行都修改自身依赖形成无限循环直到超过上限
- **THEN** 达到上限后停止执行并给出可读诊断错误，不崩溃

### Requirement: 生命周期域与释放
系统 SHALL 提供 `Scope` 生命周期域：在域内创建的订阅、`Effect` 与子域 MUST 在域 `dispose()` 时全部取消订阅并标记失效；重复 `dispose()` 安全；域释放后其副作用 MUST 不再执行；订阅 MUST 支持按标识精确退订，释放后源上的订阅数 MUST 归零。

#### Scenario: 释放域取消全部副作用
- **WHEN** 在 `Scope` 内创建依赖某状态的 `Effect`，随后 `dispose()` 域并修改状态
- **THEN** 副作用不再执行，状态上该域的订阅数归零

#### Scenario: 重复释放安全
- **WHEN** 对同一 `Scope` 调用两次 `dispose()`
- **THEN** 第二次调用无异常且不重复释放内部资源

#### Scenario: 嵌套子域
- **WHEN** 父域包含子域，释放父域
- **THEN** 子域同时失效，子域内的副作用与订阅都被释放

### Requirement: 原地修改与强制通知
系统 SHALL 提供 `modify(fn)`：在回调中对当前值原地修改或替换后绕过判等强制通知依赖者（遵循 `batch` 合并）；回调抛出异常时 MUST 不通知且保留异常传播。

#### Scenario: 原地修改强制通知
- **WHEN** 对持有引用对象的 `Signal` 调用 `modify` 修改其内部字段
- **THEN** 即使引用未变，依赖者也被标脏并在后续读取/刷新时得到更新结果

#### Scenario: 回调异常不通知
- **WHEN** `modify` 回调抛出异常
- **THEN** 异常向上传播，依赖者不被通知
