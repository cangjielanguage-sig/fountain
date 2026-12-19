# code-video (delta)

## ADDED Requirements

### Requirement: 无限 SMIL 时长

`CodeVideo.duration()` MUST 在所有动画（含 SMIL）中任一为无限时返回正无穷：仅含 `repeatCount="indefinite"` 等无限 SMIL 动画且无 CSS 动画的文档 MUST 返回 `Float64.Inf`，不得返回 `0.0` 或有限值。

#### Scenario: 仅无限 SMIL 动画

- **WHEN** 文档含 `<animateTransform ... dur="1s" repeatCount="indefinite"/>` 且无 CSS 动画
- **THEN** `video.duration().isInf()` 为 `true` 且大于 0

### Requirement: 关键帧属性支持范围与告警

`CodeVideo` MUST 支持对一组显式 SVG 表现属性（至少含 `transform`、`opacity`、`visibility`、`display`、`fill`、`stroke`、`stroke-width`、`stroke-dasharray`、`stroke-dashoffset`、`stroke-opacity`、`stroke-linecap`、`stroke-linejoin`、`fill-opacity`、`fill-rule`、`stop-opacity`、`color`、`font-size`、`font-weight`、`text-anchor`、`x`、`y`、`cx`、`cy`、`r`、`width`、`height`）按数值插值或离散关键帧应用。`warnings()` MUST 记录不支持的属性名、未匹配任何元素的选择器以及引用不存在关键帧规则的动画名；同一告警在同一次解析中 MUST 去重，且 MUST NOT 因重复 `sample()` 增长。

#### Scenario: 支持属性按离散应用

- **WHEN** `@keyframes` 在 0% 设 `font-size: 10px`、100% 设 `font-size: 20px`，`sample(0.5)` 对目标元素生效
- **THEN** 目标元素 `font-size` 被设置为按离散规则取到的值（进度未到 100% 时为 `10px`）

#### Scenario: 未支持属性与未匹配选择器产生告警

- **WHEN** `@keyframes` 含未支持属性 `foo-prop: 1`，或规则选择器 `.missing` 不在文档中，或动画引用未定义的 `nope` 规则
- **THEN** `warnings()` 分别包含对应告警且重复 `sample()` 不增加条目数

### Requirement: 带单位数值插值

CSS 关键帧的非 `transform` 数值属性插值 MUST 解析为「数值 + 可选单位后缀」：两端均为完整数值且单位相同（均无单位或同一后缀，如 `px`/`%`/`deg`）时 MUST 按数值线性插值并在结果中保留该单位；单位不同、单位缺失或任一值不是完整数值时 MUST 按离散关键帧取值。MUST NOT 使用恒真判断或剥离单位后跨单位混算。

#### Scenario: 同单位插值保留单位

- **WHEN** 关键帧 0% 为 `stroke-width: 2px`、100% 为 `stroke-width: 4px`，中间采样进度 0.5
- **THEN** 目标元素 `stroke-width` 为 `3px`

#### Scenario: 跨单位按离散取值

- **WHEN** 关键帧 0% 为 `stroke-width: 2em`、100% 为 `stroke-width: 4px`，在进度 0.5 采样
- **THEN** 取离散值 `2em`（进度 1.0 时取 `4px`），不得输出无单位的 `3`

### Requirement: animation 简写词法边界

CSS `animation` 简写解析 MUST 仅把「以数字、符号或 `.` 开头且能被时间语法解析」的 token 视为时长/延迟；自定义动画名以 `s`/`ms` 结尾时 MUST 仍作为名称解析。简写中纯数字 token MUST 作为 `iteration-count` 解析，MUST NOT 覆盖已经解析出的动画名；迭代次数出现在时长之前（如 `spin 2 1s`）时 MUST 得到名称 `spin`、迭代 2、时长 1 s。

#### Scenario: 名称以 s 结尾

- **WHEN** `.card { animation: moves 1s linear; }` 且存在 `@keyframes moves`
- **THEN** 解析成功且 `animations()` 的名称、时长为 `moves`、1.0

#### Scenario: 迭代次数先于时长

- **WHEN** `.spin { animation: spin 2 1s linear; }` 且存在 `@keyframes spin`
- **THEN** `animations()` 得到名称 `spin`、`iterationCount == 2`、`duration == 1.0`

### Requirement: 动画采样边界与副作用隔离

CSS 解析 MUST 限制数值范围：`duration`/`delay` 的绝对值不超过 `1e9` 秒、正时长不小于 `1e-9` 秒、`iteration-count` 不超过 `1_000_000`（`infinite` 除外），超限抛 `InvalidAnimation`；`CodeVideo.sample(time)` MUST 要求 `0 <= time <= 1e9` 有限，否则抛 `InvalidArgument`，且不得因 `Int64` 转换溢出抛算术异常。`CodeVideo` MUST NOT 缓存带可变 `warnings` 的共享 `SvgTimeline` 供多次采样复用；`sample()` 每次使用独立时间线，重复/并发采样不得累积内部状态或互相干扰。

#### Scenario: 超大采样时间与迭代数

- **WHEN** 对无限动画调用 `sample(1e19)`，或声明 `animation-iteration-count: 1e300`
- **THEN** 前者抛 `QwenSvgException(InvalidArgument)`，后者解析抛 `InvalidAnimation`（不抛 `ArithmeticException`/`OverflowException`）

#### Scenario: 重复采样不累积共享状态

- **WHEN** 对含畸形 SMIL 关键帧的文档连续调用 `sample(0.5)` 多次，或并发调用 `sample` 与 `duration`
- **THEN** 各次结果一致，`CodeVideo.warnings()` 条目数不随采样次数增长，未抛数据竞争异常
