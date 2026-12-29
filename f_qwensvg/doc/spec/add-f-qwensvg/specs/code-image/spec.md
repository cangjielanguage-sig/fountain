# code-image Specification

## ADDED Requirements

### Requirement: CodeImage 结构索引

`CodeImage` MUST 按文档顺序索引可绘制形状（`path`、`rect`、`circle`、`ellipse`、`line`、`polyline`、`polygon`），每个形状 MUST 暴露 `id`（可缺省）、标签名、`fill`、`stroke`、`opacity`（可缺省）以及是否引用渐变（`fill` 或 `stroke` 为 `url(#...)` 形式）。同时 MUST 提供全部分组（`<g>`）、全部渐变（`linearGradient` / `radialGradient`）与全部 `path` 的列表。

#### Scenario: 提取路径、分组与渐变

- **WHEN** 文档包含一个带 `id` 的 `<g>`、一条引用 `url(#g1)` 填充的 `<path>`、一个使用 `#f00` 填充且 `opacity="0.5"` 的 `<rect>` 与一个 `linearGradient id="g1"`
- **THEN** `shapes()` 返回 2 项，`path` 的 `usesGradient() == true` 且 `fill == "url(#g1)"`
- **AND** `rect` 的 `opacity() == Some(0.5)` 且 `usesGradient() == false`
- **AND** `groups()` 含该分组，`gradients()` 含 `id == "g1"` 的渐变，`paths()` 返回 1 项

### Requirement: 按 id 编辑

`CodeImage` MUST 支持按元素 `id` 修改填充、透明度与 `transform`：命中时返回 `true` 并更新文档，未命中时返回 `false` 且不改变文档。透明度 MUST 限制在 `[0, 1]`，越界或非有限值 MUST 抛出 `QwenSvgErrorKind.InvalidAttribute`。修改 MUST 反映到 `toSvg()` 的序列化结果中。

#### Scenario: 修改填充与透明度

- **WHEN** 文档含 `id="petal"` 的 `path` 与 `id="glass"` 的 `rect`，分别调用 `setFill("petal", "#8e6bbf")` 与 `setOpacity("glass", 0.6)`
- **THEN** 两次均返回 `true`
- **AND** 序列化文本包含 `fill="#8e6bbf"` 与 `opacity="0.6"`

#### Scenario: 未命中与越界

- **WHEN** 调用 `setFill("missing", "red")`
- **THEN** 返回 `false`
- **WHEN** 调用 `setOpacity("glass", 1.5)`
- **THEN** 抛出 `QwenSvgException` 且 `kind == InvalidAttribute`

### Requirement: 静态图像渲染

`CodeImage` MUST 支持按指定宽高与可选背景色渲染为 PNG 字节，结果以 PNG 魔数开头且对同一输入确定。

#### Scenario: 渲染 32×32 红色矩形

- **WHEN** 文档含 `<rect width="32" height="32" fill="#ff0000"/>`，调用 `renderPng(32, 32)`
- **THEN** 返回 PNG 字节且前四字节为 `89 50 4E 47`
- **AND** 再次调用得到完全相同的字节
