# code-video Specification

## ADDED Requirements

### Requirement: CSS @keyframes 与 animation 解析

`CodeVideo` MUST 解析文档 `<style>` 中的 `@keyframes <name>` 规则：支持 `from`、`to` 与百分比关键帧偏移（允许多个逗号分隔偏移），偏移 MUST 位于 `[0%, 100%]`，关键帧按偏移升序排列。MUST 解析规则块的 `animation` 简写与 `animation-name` / `animation-duration` / `animation-delay` / `animation-timing-function` / `animation-iteration-count` / `animation-fill-mode` / `animation-direction` 长写；时间支持 `s` 与 `ms`，`iteration-count` 支持 `infinite` 与正数。非法偏移或非法时间 MUST 抛出 `QwenSvgErrorKind.InvalidAnimation`；无法识别的属性或选择器 MUST 忽略并记录警告，不得使解析失败。

#### Scenario: 解析关键帧与动画

- **WHEN** `<style>` 含 `@keyframes slide { from { transform: translate(0px, 0px); } 50% { transform: translate(10px, 0px); } to { transform: translate(20px, 0px); } }` 且 `.mover { animation: slide 2s linear infinite; }`
- **THEN** `keyframeNames()` 包含 `slide`
- **AND** `keyframes()` 中 `slide` 含 3 个按偏移 `0, 0.5, 1` 排序的关键帧
- **AND** `animations()` 含选择器 `.mover`、时长 2、延迟 0、无限迭代、`linear` 的动画

#### Scenario: 非法动画值

- **WHEN** `@keyframes bad { 120% { opacity: 1 } }` 或 `animation-duration: abc`
- **THEN** 抛出 `QwenSvgException` 且 `kind == InvalidAnimation`

### Requirement: 关键帧插值与缓动

`CodeVideo.sample(time)` MUST 返回应用了动画的新 `SvgDocument`，且 MUST NOT 修改原文档。求值 MUST 支持线性插值、CSS 缓动预设（`ease` / `ease-in` / `ease-out` / `ease-in-out`）与 `steps(n)` / `steps(n, end)` / `steps(n, start)` 离散阶跃；`transform` 函数列表（`translate`、`scale`、`rotate`、`skewX`、`skewY`、`matrix`）在两端同构时 MUST 逐参数线性插值，否则按离散取值；`opacity` 等数值属性 MUST 线性插值，其他属性按离散关键帧取值。

#### Scenario: steps(1,end) 离散切换

- **WHEN** `.kf_blink { animation: blink 0.5s steps(1,end) forwards; }` 且 `blink` 在 0% 为 `opacity: 0`、100% 为 `opacity: 1`
- **THEN** `sample(0.375)` 与 `sample(0.0)` 中目标元素 `opacity` 为 `0`
- **AND** `sample(0.5)` 中为 `1`（到达末尾时跳到 end 值）

#### Scenario: steps(2,end) 中间插值

- **WHEN** 关键帧 0% 为 `opacity: 0.2`、100% 为 `opacity: 0.8`，动画 0.4 s `steps(2,end)`，在 0.3 s 采样（进度 0.75 阶跃为 0.5）
- **THEN** 目标元素 `opacity` 为 `0.5`

#### Scenario: transform 线性插值

- **WHEN** 关键帧 0% 为 `transform: translate(2px, -54px)`、100% 为 `transform: translate(2px, 0px)`，动画 1 s linear，目标类 `.kf_cup`
- **THEN** `sample(0.5)` 中目标元素 `transform` 属性为 `translate(2,-27)`（对应数值允许 1e-6 误差）

#### Scenario: 采样不修改原文档

- **WHEN** 对文档调用 `sample(0.5)` 两次
- **THEN** 原文档序列化结果不变，且两次采样结果一致

### Requirement: 时间轴、选择器与 SMIL 叠加

求值 MUST 支持 `delay`、`iteration-count`（含 `infinite`）、`direction`（`normal` / `reverse` / `alternate` / `alternate-reverse`）与 `fill-mode`（`none` / `forwards` / `backwards` / `both`）；选择器 MUST 支持 `#id`、`.class`、`tag`、`tag.class`、`#id.class` 与逗号分隔列表，含组合符时匹配最后一个简单选择器；MUST 与 `f_svg::SvgTimeline` 的 SMIL 动画叠加，同一时刻两者效果都体现。

#### Scenario: 延迟、迭代、方向与填充

- **WHEN** 动画为 `a 1s linear 1s 2 alternate both`，关键帧 0% 为 `opacity: 0`、100% 为 `opacity: 1`
- **THEN** `sample(0.5)` 为 `0`（backwards 填首值）、`sample(1.5)` 为 `0.5`、`sample(2.5)` 为 `0.5`（第二轮反向）、`sample(3.5)` 为 `0`（forwards 保持终值）

#### Scenario: 与 SMIL 动画叠加

- **WHEN** 文档同时含 CSS `@keyframes` 与 `<animateTransform dur="1s" repeatCount="indefinite"/>`
- **THEN** `sample(0.5)` 同时体现两种动画结果

### Requirement: 动画时长与帧渲染

`CodeVideo.duration()` MUST 返回所有动画（含 SMIL）总时长的最大值；存在 `infinite` 迭代时返回正无穷。`renderFramePng(time, options)` MUST 对 `sample(time)` 的结果渲染 PNG 字节并以 PNG 魔数开头。

#### Scenario: 有限与无限时长

- **WHEN** CSS 动画 `delay: 1s`、`duration: 2s`、迭代 3 次且无 SMIL 动画
- **THEN** `duration()` 约为 7.0
- **WHEN** 同一动画迭代次数为 `infinite`
- **THEN** `duration()` 为正无穷

#### Scenario: 帧渲染

- **WHEN** 对含动画的文档调用 `renderFramePng(0.5, options: SvgRenderOptions(width: 32, height: 32))`
- **THEN** 返回 PNG 字节且前四字节为 `89 50 4E 47`
