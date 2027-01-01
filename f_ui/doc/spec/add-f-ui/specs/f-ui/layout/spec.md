# Spec Delta: f-ui/layout

## Purpose

定义 `f_ui` 的布局契约：约束与单位（vp/px/fp 及 dpr/fontScale）、Flex/Stack/Grid 等容器布局、测量与布局缓存、容器断点与安全区、文本测量接入及溢出诊断，使绘制、命中与无障碍共用同一份几何结果。

## ADDED Requirements

### Requirement: 约束与单位换算
系统 SHALL 使用约束（最小/最大宽高，紧约束与松约束）驱动测量与布局，并支持 `vp`、`px`、`fp` 长度按环境 `dpr` 与 `fontScale` 换算：`1vp = dpr px`，`fp` 随 `fontScale` 缩放；约束非法（最小大于最大或非有限值）MUST 规范化或抛出 `UiException(InvalidArgument)`；根布局 MUST 受视口尺寸约束。

#### Scenario: 单位换算
- **WHEN** 环境 `dpr = 2.0`、`fontScale = 1.5`，布局使用 100vp 宽与 16fp 字号
- **THEN** 换算为 200 像素宽与 24 像素字号

#### Scenario: 非法约束拒绝
- **WHEN** 构造最小宽大于最大宽的约束或传入负尺寸
- **THEN** 规范化或抛出可判别的 `InvalidArgument` 异常，不产生负尺寸布局

#### Scenario: 松约束取子尺寸
- **WHEN** 容器收到 0 到 400 的松约束而子内容首选宽度为 120
- **THEN** 子内容布局宽度为 120 而不是 400

### Requirement: Flex 行列布局
系统 SHALL 提供 `Row` 与 `Column`（Flex）布局：支持间距 `gap`、内边距 `padding`、主轴 `justify`（起点/居中/终点/两端/均分）、交叉轴 `align`（起点/居中/终点/拉伸）、子项 `flex` 权重分配剩余空间及固定/内容尺寸；总和超出可用主轴且无 `flex` 可压缩时 MUST 按可用空间约束子项且不抛出异常，并记录溢出诊断。

#### Scenario: 间距与内边距
- **WHEN** `Row(gap: 8vp, padding: 16vp)` 包含两个 100vp 宽子项
- **THEN** 总宽为 16 + 100 + 8 + 100 + 16 = 240vp，子项依次位于正确横坐标

#### Scenario: flex 权重分配
- **WHEN** `Row` 宽 400vp 含固定 100vp 子项与两个 `flex: 1` 子项且无间距
- **THEN** 固定子项 100vp，两个弹性子项各 150vp

#### Scenario: 主轴对齐
- **WHEN** `Column` 高 300vp、子项共 100vp 高且 `justify: Center`
- **THEN** 子项起始纵坐标使内容在主轴居中

#### Scenario: 交叉轴拉伸
- **WHEN** `Row` 高 200vp、子项未指定高度且 `align: Stretch`
- **THEN** 子项布局高度为 200vp

### Requirement: Stack 与 Grid 布局
系统 SHALL 提供 `Stack`（子项重叠，按 `Alignment` 对齐到九宫格位置，尺寸默认取内容最大值且可被外层约束拉伸）与 `Grid`（固定列数 `columns`、`gap`、可选自动折行 `wrap`）；`Grid` 子项 MUST 等宽分配到列且行高取该行最高子项；列数非正 MUST 抛出 `InvalidArgument`。

#### Scenario: Stack 对齐
- **WHEN** `Stack` 尺寸 200×100 含 40×20 子项且对齐右下
- **THEN** 子项布局矩形位于 (160, 80, 40, 20)

#### Scenario: Grid 等宽与行高
- **WHEN** `Grid(columns: 3, gap: 10vp)` 宽 320vp 含 4 个不同高度子项
- **THEN** 每列宽 (320 - 20) / 3，第一行高为前 3 个子项最大高度，第 4 个子项位于第二行第一列

#### Scenario: 非法列数
- **WHEN** `Grid(columns: 0)`
- **THEN** 布局前抛出 `InvalidArgument`

### Requirement: 断点与安全区
系统 SHALL 依据可用宽度（容器可用尺寸优先）判定断点 `compact`（小于 600vp）、`medium`（600 至 839vp）、`expanded`（不小于 840vp）；视口布局 MUST 应用安全区 inset（上/下/左/右）再分配内容区域，并暴露当前断点与安全区给控件与测试。

#### Scenario: 断点判定
- **WHEN** 可用宽分别为 320vp、768vp、1024vp
- **THEN** 断点依次为 `compact`、`medium`、`expanded`

#### Scenario: 安全区收缩内容
- **WHEN** 视口 400×800vp、安全区上 40vp 下 20vp，根内容撑满
- **THEN** 根内容布局区域纵坐标为 40、高度为 740vp

#### Scenario: 字体缩放 200%
- **WHEN** `fontScale = 2.0`，文本以 16fp 设置并在 320vp 容器内换行
- **THEN** 文本实际字号 32 像素、按 `f_font` 断行规则换行且高度随行数增长，不截断

### Requirement: 文本测量与布局缓存
系统 SHALL 通过 `f_font` 的布局结果测量文本节点尺寸（使用主题字体族/字号/行高与可用宽度换行）；测量与布局 MUST 支持按「内容变化 / 约束变化 / 样式变化」失效的两级缓存，未变化子树在父级重排时 MUST 复用上次结果而不重复测量文本；未登记字体族 MUST 记录缺失字体诊断并回退为零宽、按字号与行高计算的占位高度，不崩溃。

#### Scenario: 文本换行测量
- **WHEN** 以合成字体 16fp、最大宽 100vp 布局含 20 个 10px 宽字符的文本
- **THEN** 文本高度等于 `f_font` 布局行数乘以行高，宽度不超过 100

#### Scenario: 缓存命中复用布局
- **WHEN** 仅右侧按钮文字变化而左侧文本节点未变并重新布局
- **THEN** 左侧文本节点不重新执行文本测量，最终几何保持正确

#### Scenario: 缺失字体回退
- **WHEN** 文本样式引用未登记字体族
- **THEN** 布局不崩溃，产生缺失字体诊断，节点尺寸为占位高度且宽度为 0

### Requirement: 溢出诊断与布局上限
系统 SHALL 在子内容超出父约束时记录溢出诊断（节点标识、期望尺寸、可用尺寸、方向）并在 `UiStats` 中统计；布局树深度或节点数超过 `UiLimits` 上限 MUST 抛出 `UiException(LimitExceeded)`；`Text` 单行超出可用宽且禁止换行时 MUST 不溢出父约束（按裁剪/省略策略处理并记录诊断）。

#### Scenario: 溢出记录
- **WHEN** 200vp 宽的固定尺寸子项放入 100vp 宽且不收缩的容器
- **THEN** 布局不崩溃，诊断中出现该节点的水平溢出记录

#### Scenario: 超过节点上限
- **WHEN** 控件树节点数超过 `UiLimits.maxNodes`
- **THEN** 抛出 `LimitExceeded` 且不继续分配节点

#### Scenario: 禁用换行的文本
- **WHEN** `Text(wrap: false)` 的内容宽于可用宽度
- **THEN** 节点宽度被约束在可用宽度内并记录文本截断/裁剪诊断
