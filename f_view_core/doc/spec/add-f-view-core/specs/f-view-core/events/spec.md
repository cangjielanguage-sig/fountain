# Spec Delta: f-view-core/events

## Purpose

定义平台无关的原始事件模型与归一化规则：坐标从物理像素换算为逻辑 vp、键名映射到 `f_ui` 约定、输入队列保序合并与容量保护，使各平台只负责产生原始事件。

## ADDED Requirements

### Requirement: 平台事件模型与工厂
系统 SHALL 提供 `PlatformEvent` 与事件种类：指针移动/按下/抬起/离开、滚轮、键按下/抬起、度量变更、焦点变更、重绘请求、关闭请求；每类 MUST 有明确的字段与工厂构造（指针事件携带物理像素坐标与按钮；键事件携带键名、可选文本与修饰键 shift/ctrl/alt/meta；滚轮携带增量）；未知字段 MUST 忽略而不报错。

#### Scenario: 构造指针与键事件
- **WHEN** 使用工厂构造指针按下事件（坐标、按钮）与键按下事件（键名、修饰键）
- **THEN** 事件种类、坐标、按钮、键名与修饰键可被读取且与构造参数一致

#### Scenario: 其他控制事件
- **WHEN** 构造度量变更、焦点变更、重绘请求、关闭请求事件
- **THEN** 事件种类正确并由会话按约定处理，不需要额外坐标字段

### Requirement: 指针坐标归一化与键名映射
系统 SHALL 提供 `normalizePointer(event, dpr)` 把物理像素坐标除以 `dpr` 转换为逻辑 vp 并映射到 `f_ui` 的 `PointerEvent`（Move/Down/Up/Leave）；`normalizeKey(event)` 把平台键名规范化为 `f_ui` 键名（`Space` 映射为 `" "`，其余标准键名保持不变）；非指针或非键事件 MUST 返回缺失；`dpr` 非正 MUST 抛出 `UiException(InvalidArgument)`。

#### Scenario: DPR 坐标换算
- **WHEN** `dpr = 2.0`，指针按下事件坐标为物理像素 (200, 100)
- **THEN** 归一化后的 `PointerEvent` 坐标为逻辑 vp (100, 50)，种类为 Down 且按钮一致

#### Scenario: 键名与修饰键映射
- **WHEN** 平台键事件键名为 `Space` 且 `shift` 为真
- **THEN** 归一化键名为 `" "`（空格），`shift` 保持为真；`Tab`、`Enter`、`ArrowUp` 等保持原名

#### Scenario: 忽略非输入事件
- **WHEN** 对 `MetricsChanged`、`RedrawRequested` 等控制事件调用归一化
- **THEN** 返回缺失，不产生指针或键事件

### Requirement: 输入队列保序与指针移动合并
系统 SHALL 提供 `InputQueue`：按入队顺序保存归一化的指针/键输入，`drain()` 一次取出并清空；连续入队的多个指针 `Move` MUST 合并为保留最新位置的一条（后续出现非 Move 事件后不跨其合并）；容量超过上限时 MUST 丢弃最旧的非关键项或新项并计数，不无限增长；队列 MUST 提供待处理数与合并/丢弃计数，且 `drain()` 后计数归零但累计统计保留。

#### Scenario: 连续 Move 合并
- **WHEN** 连续入队同一帧内的 100 个不同坐标的指针移动事件后 `drain()`
- **THEN** 输出仅包含一条移动事件且坐标为最后一个位置，合并计数增加

#### Scenario: 事件顺序保持
- **WHEN** 依次入队移动、按下、移动、抬起
- **THEN** `drain()` 输出保持「移动（合并后的位置）、按下、移动、抬起」的相对顺序

#### Scenario: 容量上限
- **WHEN** 持续入队超过队列容量的事件且不消费
- **THEN** 队列长度不超过上限，被丢弃事件计入丢弃计数，后续入队不抛异常
