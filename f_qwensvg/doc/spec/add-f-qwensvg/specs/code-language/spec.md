# code-language Specification

## ADDED Requirements

### Requirement: 排版文本提取与改写

`CodeLanguage` MUST 按文档顺序提取全部 `<text>` 元素，每个文本 MUST 暴露内容（含后代文本拼接）、`x`、`y`（缺省 0）、`font-size`（缺省 0）、`font-family`、`letter-spacing` 与 `fill`（可缺省）。MUST 支持按索引改写文本内容，越界索引返回 `false`，命中返回 `true` 且序列化后可见新内容。

#### Scenario: 多语种排版提取

- **WHEN** 文档含 `<text x="20" y="40" font-family="FandolKai" font-size="18" letter-spacing="2" fill="#333">春眠不觉晓</text>` 与 `<text x="0" y="80">Hope is the thing with feathers</text>`
- **THEN** `texts()` 返回 2 项且顺序与文档一致
- **AND** 第一项内容为 `春眠不觉晓`、`x == 20`、`y == 40`、`fontSize == 18`、`fontFamily == Some("FandolKai")`、`letterSpacing == Some(2)`、`fill == Some("#333")`
- **AND** 第二项缺省字体与间距属性返回 `None`

#### Scenario: 改写文本

- **WHEN** 调用 `setContent(0, "处处闻啼鸟")`
- **THEN** 返回 `true`，`toSvg()` 包含 `处处闻啼鸟` 且不再包含 `春眠不觉晓`
- **WHEN** 调用 `setContent(5, "x")`
- **THEN** 返回 `false`

### Requirement: 书法字形与笔顺提取

`CodeLanguage` MUST 提取带 `data-glyph`（兼容 `data-text`）的 `<g>` 为字形：暴露 `id`、字符、`transform`，并收集其内部 `class` 含 `ink` 的路径作为轮廓、`class` 含 `median` 的路径作为笔顺轨迹。笔顺 MUST 按 `data-order` 数值升序排列（缺失 `data-order` 的轨迹排在有序轨迹之后并保持文档顺序）；每条轨迹 MUST 暴露 `order`、路径数据、`data-width` 与 `data-region`（可缺省）。

#### Scenario: 提取「春」字

- **WHEN** 文档含 `<g id="glyph-01" data-glyph="春" transform="translate(0 94) scale(.074 -.074)">`，内部有 `class="ink"` 的路径与 `data-order` 分别为 2、1 的两条 `class="median"` 路径
- **THEN** `glyphs()` 返回 1 项，`character == "春"`、`id == Some("glyph-01")`
- **AND** `inkPath()` 返回 `ink` 路径的 `d`
- **AND** `strokes()` 先返回 `order == 1` 再返回 `order == 2`

#### Scenario: 按字符与 id 查找

- **WHEN** 文档含字形 `春`（`id="g1"`）与 `眠`（`id="g2"`）
- **THEN** `glyphByCharacter("春")` 返回 `g1`，`glyphByCharacter("秋")` 返回 `None`
- **AND** `glyphById("g2")` 返回 `眠`

### Requirement: 笔顺指引 SVG

`CodeLanguage.strokeGuideSvg(glyphId)` MUST 对存在且含至少一条笔顺轨迹的字形生成 SVG 文本，按 `data-order` 顺序包含各条轨迹路径；字形不存在时返回 `None`。

#### Scenario: 生成笔顺指引

- **WHEN** 调用 `strokeGuideSvg("glyph-01")`
- **THEN** 返回的 SVG 文本包含 `order == 1` 的路径数据与 `order == 2` 的路径数据，且前者位置在后者之前
- **WHEN** 调用 `strokeGuideSvg("missing")`
- **THEN** 返回 `None`
