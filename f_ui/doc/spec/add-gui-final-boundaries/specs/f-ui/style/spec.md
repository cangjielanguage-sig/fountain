# Spec Delta: f-ui/style

## ADDED Requirements

### Requirement: @keyframes 解析、animation 声明与采样
系统 SHALL 解析 `@keyframes <name> { from|to|<percent>% { declarations } }` 为 `CssKeyframes`，并解析元素的 `animation-name`、`animation-duration`、`animation-timing-function`、`animation-iteration-count`、`animation-direction`、`animation-delay` 为 `CssAnimation`；`StyleSheet.sampleKeyframes(name, t)` 与 `StyleSheet.sampleAnimation(anim, timeMs)` MUST 返回按缓动/方向/迭代/延迟计算的 `Modifier`（支持 opacity、color、background-color、border-color、transform 与 border-radius 的线性插值）。

#### Scenario: 关键帧与动画采样
- **WHEN** 解析含 `@keyframes pulse { from { opacity: 0; transform: translateX(0px); } to { opacity: 1; transform: translateX(10px); } }` 与 `.box { animation: pulse 1000ms linear infinite; }` 的样式表并在 0ms、500ms、1500ms 采样
- **THEN** 0ms 时 opacity=0、translateX=0；500ms 时 opacity≈0.5、translateX≈5；1500ms 越过一轮后回到 opacity≈0.5 且 direction=alternate 反向时 1000ms 为 1.0

#### Scenario: 关键帧中间帧与属性
- **WHEN** 关键帧包含 `50% { background-color: #00ff00; border-radius: 8px; }` 且起止分别为红与蓝
- **THEN** 采样 0.5 得到绿色背景与 8px 圆角，采样 0.25 得到红绿插值背景

### Requirement: :has() 与扩展选择器
系统 SHALL 支持 `:has(selector)`（后代与 `>` 直接子元素匹配）、`:empty`、`:only-child`、`:nth-last-child()`、属性选择器 `*=`（包含）与 `|=`（连字符前缀），并在选择器特异性中计入 `:has()` 参数。

#### Scenario: 父子关系伪类与属性选择器
- **WHEN** 解析 `.card:has(.badge) { border-color: red }`、`.card:has(> .header) { background: blue }`、`:empty`、`:only-child`、`[data-tags*=hot]` 与 `[lang|=zh]` 规则并对相应 CssElement 调用 `modifierForElement`
- **THEN** 含 `.badge` 后代的 `.card` 命中边框红色，直接含 `.header` 的命中背景蓝色，无后代/非直接子元素不命中；空元素命中 `:empty`；独生元素命中 `:only-child`；属性包含/前缀匹配生效，`|` 只匹配 `zh` 或 `zh-` 前缀

### Requirement: @font-face 解析
系统 SHALL 解析 `@font-face` 规则的 `font-family`、`src`（`url(...)` 与可选 `format(...)`）、`font-weight` 与 `font-style`，并通过 `StyleSheet.fontFaces()` 暴露为 `CssFontFace` 列表，`StyleSheet.fontFaceFor(family)` 返回首个匹配声明。

#### Scenario: 字体声明解析
- **WHEN** 样式表包含 `@font-face { font-family: "Ui Sans"; src: url("ui.woff2") format("woff2"), url("ui.ttf") format("truetype"); font-weight: 600; font-style: italic; }`
- **THEN** `fontFaces()` 返回 1 项，family 为 `Ui Sans`，src 为 `ui.woff2`，format 为 `woff2`，weight 为 600，italic 为 true；`fontFaceFor("Ui Sans")` 有值，未登记族返回 None

### Requirement: 扩展 CSS 单位与百分比
系统 SHALL 在长度解析中支持 `vw`/`vh`/`vmin`/`vmax`（按 `CssMedia` 视口宽高）、`rem`（根字号，默认 16，可由 `:root`/`html` 的 `font-size` 设定）、`em`（元素计算字号，缺省继承父级解析字号或 16）与百分比（width 依视口宽、height 依视口高、padding/margin 依视口宽），并贯穿 `calc()/min()/max()/clamp()` 内部单位换算。

#### Scenario: 视口/字体相对单位与百分比
- **WHEN** 在 `CssMedia(widthPx: 800, heightPx: 600)` 下解析 `:root { font-size: 20px; } .box { width: 50vw; height: 25vh; padding: 10vh 2rem; font-size: 1.5em; margin: 10%; border-radius: 5vmin; }` 及带父级字号的子元素
- **THEN** width=400、height=150、padding 上下=60、左右=40（rem=20）；子元素 `1.5em` 依父级字号计算；margin=80（视口宽 10%）；radius=30

### Requirement: ::before/::after 伪元素内容评估
系统 SHALL 识别 `::before`/`::after` 规则并在 `StyleSheet.pseudoElement(el, which)` 返回 `CssPseudoElement(content, modifier)`（`content` 去引号，其余声明映射为 Modifier），不把伪元素规则当作元素自身样式。

#### Scenario: 伪元素内容与样式
- **WHEN** 解析 `.note::before { content: "★ "; color: red; } .note::after { content: "!"; background: blue; }` 并查询 `.note` 元素的 before/after
- **THEN** before 返回 content=`★ ` 与红色前景，after 返回 content=`!` 与蓝色背景；元素自身 `modifierForElement` 不包含伪元素声明

### Requirement: 动画与伪元素可编程采样测试
系统 SHALL 为上述 CSS 新能力提供确定性单元测试覆盖，并回归既有 `CssAdvancedTest`。

#### Scenario: f_ui 回归
- **WHEN** 运行 `f_ui` 测试套件
- **THEN** 既有 109 项测试与新增 CSS 测试全部通过
