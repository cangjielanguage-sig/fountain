# qr-svg-rendering

## ADDED Requirements

### Requirement: 基于 f_svg 的经典 SVG 输出

系统 SHALL 使用 `fountain::f_svg` 的 DOM/构建与序列化 API 生成 SVG（不得手工拼接 XML 字符串），默认按标准静区（Model 2 为 4，Micro/rMQR 为 2）、`moduleSize`（默认 8.0）、前景 `#000000`、背景 `#ffffff` 绘制；`QrRenderOptions` SHALL 支持 `moduleSize`、`outputSize`、`margin`、`foreground`、`background`、`title`；`QrCode.toSvg` SHALL 返回可被 `SvgParser.parse` 解析的 SVG 字符串，且连续两次调用结果逐字节一致。

#### Scenario: 默认 SVG 结构与可解析

- **WHEN** 编码任意 Model 2 版本 1 符号并调用 `toSvg()`
- **THEN** 返回的字符串以 SVG 文档形式可被 `SvgParser.parse` 解析，画布边长等于 `(21 + 8) * 8.0`，深色模块数量与矩阵一致

#### Scenario: 选项生效

- **WHEN** 设置 `moduleSize = 4.0`、`outputSize = 400.0`、`foreground = "#112233"`、`background = None`、`title = "发票码"`
- **THEN** 根尺寸与 `viewBox` 为 400×400，前景色为 `#112233`，无背景矩形，SVG 包含 `<title>` 文本 `发票码`

#### Scenario: 输出确定性

- **WHEN** 对同一 `QrCode` 与同一 `QrRenderOptions` 连续两次调用 `toSvg()`
- **THEN** 两次结果字符串完全相等

### Requirement: 异形模块与定位图案样式

系统 SHALL 支持 `QrModuleShape` 的 `Square`、`RoundedSquare(radius)`、`Circle`、`Diamond`、`Triangle`、`Hexagon`、`Star`、`Leaf`、`Connected` 与 `CustomPath`（单位格路径模板），以及 `QrFinderShape` 的 `Square`、`Rounded(radius)`、`Circle`、`Leaf`、`CustomPath`；SHALL 支持 `moduleInset`（0–0.45）、`alignmentShape`/`timingShape` 覆盖、定位图案外框与内芯分别配色；`Connected` SHALL 基于 4 邻接连通域生成相邻模块融合的轮廓。生成的异形 SVG SHALL 仍可被 `SvgParser.parse` 解析，且功能图案的位置与取值不变。

#### Scenario: 各形状均可渲染

- **WHEN** 分别以每种模块形状与每种定位形状生成 SVG
- **THEN** 全部 SVG 可被 `SvgParser.parse` 解析，包含对应的路径/圆形元素，且深色模块被前景元素覆盖、浅色模块不被覆盖（考虑 `moduleInset` 后模块中心仍被覆盖）

#### Scenario: Connected 连通融合

- **WHEN** 使用 `QrModuleShape.Connected` 渲染含相邻深色模块的矩阵
- **THEN** 相邻深色模块的轮廓相连（不存在模块间空隙），孤立深色模块仍是独立圆角形状，SVG 可被解析且功能图案不变

#### Scenario: 自定义路径模板

- **WHEN** 使用 `CustomPath("M0.1 0.1 H0.9 V0.9 H0.1 Z")` 渲染
- **THEN** 每个深色模块按该单位路径缩放绘制；模板不合法时产生 `UnsupportedShape` 告警，严格模式抛 `QrException(kind: StyleUnsafe)`

### Requirement: 颜色、渐变与异形背景

系统 SHALL 支持前景/背景的任意合法 SVG 颜色、线性/径向渐变（多 stop，含 offset、颜色与 opacity）、按区域配色（数据/定位外框/定位内芯/对齐/时序），以及 `QrBackgroundShape` 的 `Rect`、`Rounded`、`Circle`、`Capsule`、`Hexagon`、`CustomPath`、`NoBackground`；SHALL 支持阴影与发光效果（`f_svg` filter），且所有渐变/滤镜 id 固定以保证输出确定性。

#### Scenario: 渐变输出

- **WHEN** 使用 `foregroundGradient`（线性，从 `#ff0000` 到 `#0000ff`）与 `backgroundGradient`（径向）渲染
- **THEN** SVG 的 `defs` 包含对应的 `linearGradient` 与 `radialGradient` 及 stop，前景元素使用 `url(#...)` 引用，且 `SvgParser.parse` 能解析并识别渐变元素

#### Scenario: 异形背景

- **WHEN** 分别以 `Circle`、`Hexagon`、`CustomPath` 背景形状渲染
- **THEN** 生成的 SVG 包含对应轮廓/裁剪路径，画布尺寸不变，且导出 PNG 成功（非透明区域仅位于轮廓内）

#### Scenario: 阴影与发光

- **WHEN** 启用 `shadow = true` 或 `glow = true`
- **THEN** SVG 包含 `filter` 定义（`feDropShadow` 或 `feGaussianBlur` + `feMerge`）并作用于内容组，输出可被解析且重复渲染字节一致

### Requirement: 中心 Logo 与框架文字

系统 SHALL 支持 `QrLogo`（仅接受 `data:image/png;base64,...` 或 `QrLogo.fromPng(bytes)`；按 `ratio` 居中缩放；`clearModules = true` 时清除被 Logo 覆盖的数据区模块且不得清除功能图案；Logo 清空区/图片区与功能图案（定位、时序、对齐、格式/版本、暗模块）重叠时 SHALL 确定性收缩至不覆盖功能图案，无法容纳时跳过 Logo，并产生 `LogoOverlapsFunctionPattern` 告警；支持圆角/圆形裁切与衬底）以及 `QrFrame`（FrameQR 风格外框、顶部/底部文字、边框与圆角/自定义轮廓）；Logo 或文字涉及的外部资源不得被加载，非法 Logo SHALL 抛 `QrException(kind: InvalidArgument)` 或产生 `InvalidLogo` 告警。

#### Scenario: Logo 渲染与清模块

- **WHEN** 为 Model 2 符号设置 `QrLogo.fromPng(pngBytes, ratio: 0.2)` 并生成 SVG
- **THEN** SVG 包含 `data:image/png;base64,` 引用的 `<image>` 元素；被 Logo 覆盖区域内的数据模块不再绘制前景；所有功能图案模块仍保持原值；`SvgParser.parse` 与 `SvgRenderer` 均成功

#### Scenario: Logo 与功能图案重叠保护

- **WHEN** 对中心 Logo 会与功能图案相交的符号（如 Micro QR M1、rMQR R7x43 或 Model 2 版本 1，ratio = 0.2 的居中 Logo）调用 `QrStyleValidator.validate` 并生成 SVG/PNG，或设置 `strict = true`
- **THEN** `validate` 返回 `LogoOverlapsFunctionPattern` 告警；实际绘制确定性收缩（无法容纳则跳过）且功能图案保持完整；`strict = true` 时抛 `QrException(kind: StyleUnsafe)`

#### Scenario: 非法 Logo 拒绝

- **WHEN** 传入非 `data:image/png;base64,` 的 `href`
- **THEN** 非严格模式产生 `InvalidLogo` 告警，严格模式抛 `QrException` 且 `kind` 为 `InvalidArgument` 或 `StyleUnsafe`

#### Scenario: 框架与文字

- **WHEN** 设置带底部文字 `"扫码查看"` 的 `QrFrame`
- **THEN** SVG 画布大于符号本体，包含外框路径/矩形与文本元素 `扫码查看`，可被 `SvgParser.parse` 解析并成功渲染 PNG

### Requirement: 样式预设

系统 SHALL 提供 `QrStyle.classic()`、`rounded(...)`、`dots()`、`liquid()`、`gradient(...)`、`neon(...)`、`image(logo)`、`frame(frame)` 预设，每个预设返回可继续修改的 `QrStyle`，且其默认参数下生成的 SVG 可被 `SvgParser.parse` 与 `SvgRenderer` 正常处理。

#### Scenario: 预设等价于显式样式

- **WHEN** 分别用 `dots()` 与手工构造相同字段的 `QrStyle` 渲染同一符号
- **THEN** 两者输出的 SVG 逐字节一致

#### Scenario: 预设可继续修改

- **WHEN** 基于 `rounded()` 修改 `finderShape` 后渲染
- **THEN** 修改后的字段生效，生成 SVG 可解析

### Requirement: 辐射状太阳码风格（小程序码形态）

系统 SHALL 支持辐射状太阳码风格渲染：`QrLayout.Circular` 与 `QrStyle.sunCode(...)` SHALL 启用圆形画布/背景/裁剪，将标准 QR 矩阵非定位区的位序列投影到 72 条 5° 间隔径向射线（偶长奇短、约 1:0.62、共享径向步长），深色位绘制为圆头径向线段；SHALL 绘制左上/右上/左下 3 个圆形牛眼主定位点（环宽 0.8:1.2:1:1.2:0.8）与右下辅助定位点，并支持中心 Logo 留白区；SHALL 适用于 Model 2、Micro QR、rMQR。系统 SHALL 明确不实现微信官方 wxacode 专有协议；该样式改变标准方形矩阵布局，不保证被通用扫码器或微信识别。

#### Scenario: 辐射状太阳码默认结构

- **WHEN** 使用 `QrStyle.sunCode()` 与 `QrLayout.Circular` 渲染 Model 2 符号
- **THEN** SVG 可被 `SvgParser.parse` 解析，包含圆形裁剪 `qr-circle-clip`、径向射线分组 `qr-sun-rays` 与定位点分组 `qr-sun-locators`，且连续两次输出字节一致；PNG 在 `0.82 * 圆半径` 圆周上（超出原方形矩阵外接范围）采样仍出现深色射线（证明辐射排布而非方形网格）

#### Scenario: 牛眼定位点比例与位置

- **WHEN** 渲染 `sunCode()` 符号并解码 PNG
- **THEN** 3 个牛眼位于画布中心周围 `(±0.52R, ±0.52R)` 的左上/右上/左下位置：中心深色、半径 `0.20R_b` 内深色、`0.20R_b..0.68R_b` 白色间隙、`0.68R_b..R_b` 深色外环；右下角存在深色辅助定位点

#### Scenario: 跨符号家族与 Logo

- **WHEN** 分别对 Model 2、Micro QR、rMQR 套用 `sunCode()`，并对 Model 2 传入圆形 `QrLogo`
- **THEN** 三种符号均可生成可解析 SVG 并成功 `toPng`；rMQR 矩形矩阵所有模块位于圆形可见区域内；Logo 清空区外扩射线起始半径、定位点分组保持不变且 Logo 使用圆形裁切

#### Scenario: 官方小程序码协议边界

- **WHEN** 查阅模块文档/API 与不支持的微信 wxacode 协议请求
- **THEN** 文档明确说明官方小程序码为专有协议不实现；`sunCode()` 仅提供辐射状视觉风格，不保证被通用 QR 扫码器或微信识别

### Requirement: 样式校验与严格模式

系统 SHALL 提供 `QrStyleValidator.validate(code, options)` 按稳定顺序报告 `QrStyleWarningKind`：`SmallQuietZone`、`LowContrast`、`LargeLogo`、`LowEccForLogo`、`LogoOverlapsFunctionPattern`、`NonStandardModuleCoverage`、`InvalidColor`、`InvalidLogo`、`UnsupportedShape`；`QrCode.warnings()` 仅返回编码期告警（样式告警以 `validate` 为准）。颜色校验 SHALL 覆盖 `QrFrame`（`background`/`borderColor`/`foreground`）与 `QrLogo.background`；`logo.ratio <= 0` SHALL 不产生 Logo 告警；`strict = true` 时任何告警 SHALL 使 `toSvg`/`toPng` 抛 `QrException(kind: StyleUnsafe)`。

#### Scenario: 告警覆盖

- **WHEN** 构造静区小于标准、前景与背景对比度低于 3:1、Logo 比例大于 0.25 且纠错等级低于 Q、使用非法前景色、非法 `QrFrame` 颜色或非法 `QrLogo.background`、Logo 与功能图案重叠等场景
- **THEN** `validate` 返回包含对应 kind（`SmallQuietZone`、`LowContrast`、`LargeLogo`、`LowEccForLogo`、`NonStandardModuleCoverage`、`InvalidColor`、`InvalidLogo`、`UnsupportedShape`、`LogoOverlapsFunctionPattern`）的告警列表，顺序稳定；`strict = false` 时仍生成结果，`strict = true` 时抛 `StyleUnsafe`

#### Scenario: 合规样式无告警

- **WHEN** 使用 `QrStyle.classic()`、`QrStyle.sunCode()`（默认参数）、默认静区/前景/背景、无 Logo，或设置 `logo.ratio <= 0`
- **THEN** `validate` 返回空列表（`ratio <= 0` 不产生 Logo 相关告警），`code.warnings()` 为空

### Requirement: 基于 f_svg 的 PNG 输出

系统 SHALL 提供 `QrCode.toPng(options)` 与 `savePng(path, options)`：通过 `f_svg` 的 `SvgRenderer` 渲染为 RGBA8 位图并由 `SvgPngEncoder` 编码 PNG；PNG 尺寸由 `pngWidth`/`pngHeight`、`outputSize` 或 `moduleSize * 总模块数` 决定；超出 `f_svg` 像素上限或渲染失败 SHALL 抛 `QrException(kind: RenderError)`；写出失败 SHALL 抛 `QrException(kind: RenderError)`。

#### Scenario: PNG 有效性与像素

- **WHEN** 对经典样式 Model 2 版本 1 符号调用 `toPng()`（`moduleSize = 8`）
- **THEN** 返回字节以 PNG 魔数 `89 50 4E 47 0D 0A 1A 0A` 开头，解码后尺寸为 232×232，深色模块中心像素为前景色、浅色模块中心像素为背景色

#### Scenario: 尺寸与错误

- **WHEN** 指定 `pngWidth = 512` 或指定超过 `f_svg` 上限的尺寸
- **THEN** 正常尺寸返回对应宽度的 PNG；超限时抛 `QrException(kind: RenderError)`
