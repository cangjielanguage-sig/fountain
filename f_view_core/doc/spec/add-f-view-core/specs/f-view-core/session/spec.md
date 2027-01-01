# Spec Delta: f-view-core/session

## Purpose

定义 `ViewSession` 的宿主会话契约：把平台事件归一化后送入 `UiApp`，按需渲染并呈现帧，同步窗口度量变化，提供运行循环、关闭/重绘/唤醒、统计与释放，做到无工作不渲染、不重复呈现。

## ADDED Requirements

### Requirement: 会话创建与初始环境
系统 SHALL 提供 `ViewSession(view, driver, options!)`：创建时调用 `driver.prepareText(engine)` 准备文本引擎，读取 `driver.initialMetrics()`，以 `widthPx/dpr`、`heightPx/dpr` 作为逻辑视口、度量中的 dpr/fontScale/安全区/无障碍开关构造 `UiApp`；视图函数、选项主题与诊断/上限配置 MUST 透传给 `UiApp`；`session.app()` 暴露内部 `UiApp` 供查询与状态写入。

#### Scenario: 首次帧完成呈现
- **WHEN** 创建会话并调用一次 `frame(timeoutMs: 0)`
- **THEN** 驱动收到一次 `present`，位图尺寸等于度量的物理宽高，`session.app()` 已完成首次布局与绘制

#### Scenario: 初始度量决定逻辑视口
- **WHEN** 初始度量物理宽高 800×600、`dpr = 2.0`
- **THEN** `UiApp` 的逻辑视口为 400×300vp，根节点按此约束布局

#### Scenario: 选项透传
- **WHEN** 创建会话时传入自定义主题与关闭诊断的选项
- **THEN** 会话内 `UiApp` 的主题与诊断开关与传入选项一致

### Requirement: 事件轮询、归一化与派发
系统 SHALL 在每帧开始时调用 `driver.pollEvents(timeoutMs)` 取得原始事件：指针与键事件经归一化后进入输入队列并在本帧内派发给 `UiApp`；滚轮事件本期忽略并计数；度量变更、焦点变更、重绘请求、关闭请求 MUST 按控制事件处理；遇到关闭请求后会话 MUST 停止后续事件派发并在本帧返回已关闭状态。

#### Scenario: 点击事件到达视图
- **WHEN** 驱动注入同一物理位置的指针按下与抬起事件且该位置位于按钮矩形内，随后执行一帧
- **THEN** 按钮的点击回调执行一次且会话触发一次呈现

#### Scenario: 多事件按顺序消费
- **WHEN** 单帧轮询返回移动、按下、移动、抬起事件
- **THEN** 它们按轮询与队列顺序派发到 `UiApp`，队列在派发后清空

#### Scenario: 关闭请求
- **WHEN** 驱动注入 `CloseRequested` 后执行一帧
- **THEN** 会话标记已关闭，此后 `frame()` 不再呈现，`run()` 退出并报告已关闭

#### Scenario: 重绘请求
- **WHEN** 驱动注入 `RedrawRequested` 且视图状态未变
- **THEN** 会话请求 `UiApp` 重绘并在本帧重新呈现一帧，节点不重建

### Requirement: 度量变更同步
系统 SHALL 在收到 `MetricsChanged` 时重新读取 `driver.metrics()`：若 dpr、fontScale、安全区或无障碍开关变化 MUST 调用 `UiApp.setEnvironment` 更新环境；若物理尺寸或 dpr 变化导致逻辑视口变化 MUST 调用 `UiApp.setViewport`；位图物理尺寸变化 MUST 调整或重建可复用位图；上述变化 MUST 触发布局与重绘并在本帧呈现；度量未变时 MUST 不触发额外布局/呈现。

#### Scenario: DPR 与窗口尺寸变化
- **WHEN** 驱动上报新的 800×600 物理度量与 `dpr = 2.0`（原为 400×300、dpr 1.0）
- **THEN** `UiApp` 环境与逻辑视口更新，布局重算，呈现位图为 800×600 且该帧呈现一次

#### Scenario: 安全区与字体缩放变化
- **WHEN** 度量中的安全区 inset 或 fontScale 改变并上报
- **THEN** 会话调用环境更新，布局与绘制结果随之变化，节点身份与焦点保持不变

#### Scenario: 度量未变不额外呈现
- **WHEN** 收到 `MetricsChanged` 但驱动返回的度量与当前完全一致
- **THEN** 不重复布局/渲染，帧无工作且不调用 `present`

### Requirement: 按需渲染与呈现节流
系统 SHALL 复用一块物理尺寸位图；每帧先执行 `app.frame()`，仅当首次呈现、位图尺寸变化、或 `UiStats.paints` 在本次帧中增加时 MUST 清空位图、渲染当前场景并调用 `driver.present`；无事件、无脏且已呈现过时 MUST 跳过渲染与呈现并计入跳过帧统计；每次成功呈现 MUST 递增帧序号。

#### Scenario: 空闲帧不呈现
- **WHEN** 首帧呈现后连续执行两个无事件帧
- **THEN** 三次调用中仅首帧呈现，后续帧计入跳过，驱动帧序号保持为 1

#### Scenario: 仅绘制变化时重新呈现
- **WHEN** 指针移入按钮导致悬停绘制变化后执行一帧
- **THEN** 会话重新渲染并呈现一次，`UiApp` 的布局/重建计数不增加

#### Scenario: 位图复用与尺寸变化
- **WHEN** 尺寸不变的多帧依次呈现，随后度量改为新尺寸
- **THEN** 尺寸不变期间复用同一位图实例；尺寸变化后位图按新物理尺寸重建并完整渲染

### Requirement: 运行循环、唤醒与请求帧
系统 SHALL 提供 `run(maxIterations!, timeoutMs!)` 反复执行帧直到会话关闭或达到最大迭代次数，并返回运行结果（已关闭/达到上限）；`requestFrame()` MUST 请求下一帧重建/重绘；`wake()` 与驱动的 `wakeup` 对应，用于打破空闲等待并标记待处理；`stop()` MUST 请求关闭（与 `CloseRequested` 等价）；运行循环在无事件时使用驱动的有界超时而不是忙等。

#### Scenario: 关闭请求结束运行循环
- **WHEN** 在 `run` 执行期间驱动在第 3 次轮询注入 `CloseRequested`
- **THEN** `run` 在有限帧内退出并报告已关闭，退出后不再呈现

#### Scenario: 迭代上限
- **WHEN** 无关闭请求且达到 `maxIterations`
- **THEN** `run` 返回达到迭代上限，驱动轮询次数等于迭代次数

#### Scenario: 外部请求帧与唤醒
- **WHEN** 外部修改状态后调用 `requestFrame()` 并执行一帧
- **THEN** 视图更新并呈现；调用 `wake()` 使下一次空闲等待立即返回且仅触发必要的帧

### Requirement: 会话统计与释放
系统 SHALL 提供 `SessionStats`：已执行帧数、已呈现帧数、跳过帧数、轮询事件总数、派发输入数、丢弃/合并输入数、忽略滚轮数、当前帧序号、最近一次呈现尺寸与各阶段耗时（轮询/派发/布局绘制/渲染呈现，驱动提供时间时记录）；`session.dispose()` MUST 释放 `UiApp` 与位图并标记关闭，重复调用安全；关闭后 `frame()`/`run()` MUST 不访问驱动进行呈现。

#### Scenario: 统计计数一致
- **WHEN** 执行包含事件注入、悬停变化与空转的若干帧
- **THEN** 帧数 = 呈现数 + 跳过数，事件总数与输入数符合注入与控制事件分类

#### Scenario: 释放幂等
- **WHEN** 对同一会话调用两次 `dispose()`
- **THEN** 第二次调用无异常；此前花费的位图与 `UiApp` 不再被后续操作使用，驱动不再收到呈现

#### Scenario: 关闭后执行帧
- **WHEN** 会话关闭后调用 `frame()`
- **THEN** 立即返回已关闭结果，不调用驱动轮询或呈现
