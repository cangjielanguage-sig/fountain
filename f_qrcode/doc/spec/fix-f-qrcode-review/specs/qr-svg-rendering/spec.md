# qr-svg-rendering

## MODIFIED Requirements

### Requirement: 中心 Logo 与框架文字

系统 SHALL 支持 `QrLogo`（仅接受 `data:image/png;base64,...` 或 `QrLogo.fromPng(bytes)`；按 `ratio` 居中缩放；`clearModules = true` 时清除被 Logo 覆盖的数据区模块且不得清除功能图案；支持圆角/圆形裁切与衬底）以及 `QrFrame`（FrameQR 风格外框、顶部/底部文字、边框与圆角/自定义轮廓）；Logo 清空区/图片区与功能图案（定位、时序、对齐、格式/版本、暗模块）重叠时 SHALL 确定性收缩至不覆盖功能图案，无法容纳时跳过 Logo，并产生 `LogoOverlapsFunctionPattern` 告警；Logo 或文字涉及的外部资源不得加载，非法 Logo SHALL 抛 `QrException(kind: InvalidArgument)` 或产生 `InvalidLogo` 告警。

#### Scenario: Logo 渲染与清模块

- **WHEN** 为 Model 2 符号设置 `QrLogo.fromPng(pngBytes, ratio: 0.2)` 并生成 SVG
- **THEN** SVG 包含 `data:image/png;base64,` 引用的 `<image>` 元素；被 Logo 覆盖区域内的数据模块不再绘制前景；所有功能图案模块仍保持原值；`SvgParser.parse` 与 `SvgRenderer` 均成功

#### Scenario: Logo 与功能图案重叠保护

- **WHEN** 对中心 Logo 会与功能图案相交的符号（如 Micro QR M1、ratio = 0.2 的居中 Logo）调用 `QrStyleValidator.validate` 并生成 SVG/PNG，或设置 `strict = true`
- **THEN** `validate` 返回 `LogoOverlapsFunctionPattern` 告警；实际绘制确定性收缩 Logo（无法容纳则跳过）且功能图案保持完整；`strict = true` 时抛 `QrException(kind: StyleUnsafe)`

#### Scenario: 非法 Logo 拒绝

- **WHEN** 传入非 `data:image/png;base64,` 的 `href`
- **THEN** 非严格模式产生 `InvalidLogo` 告警，严格模式抛 `QrException` 且 `kind` 为 `InvalidArgument` 或 `StyleUnsafe`

#### Scenario: 框架与文字

- **WHEN** 设置带底部文字 `"扫码查看"` 的 `QrFrame`
- **THEN** SVG 画布大于符号本体，包含外框路径/矩形与文本元素 `扫码查看`，可被 `SvgParser.parse` 解析并成功渲染 PNG

### Requirement: 样式校验与严格模式

系统 SHALL 提供 `QrStyleValidator.validate(code, options)` 返回顺序稳定的样式告警；`QrCode.warnings()` 仅返回编码期告警。`QrStyleWarningKind` SHALL 覆盖静区、对比度、Logo 比例/纠错、模块覆盖率、颜色、Logo、形状与 Logo 重叠告警；颜色校验 SHALL 覆盖 `QrFrame` 三个颜色字段与 `QrLogo.background`；`logo.ratio <= 0` SHALL 不产生 Logo 告警；`strict = true` 时任一告警 SHALL 使 `toSvg`/`toPng` 抛 `QrException(kind: StyleUnsafe)`。

#### Scenario: 告警覆盖

- **WHEN** 构造静区小于标准、前景与背景对比度低于 3:1、Logo 比例大于 0.25 且纠错等级低于 Q、使用非法前景色、非法 `QrFrame.background`/`borderColor`/`foreground` 或非法 `QrLogo.background`、Logo 与功能图案重叠等场景
- **THEN** `validate` 返回包含对应 kind（`SmallQuietZone`、`LowContrast`、`LargeLogo`、`LowEccForLogo`、`NonStandardModuleCoverage`、`InvalidColor`、`InvalidLogo`、`UnsupportedShape`、`LogoOverlapsFunctionPattern`）的告警列表，顺序稳定；`strict = false` 时仍生成结果，`strict = true` 时抛 `StyleUnsafe`

#### Scenario: 合规样式无告警

- **WHEN** 使用 `QrStyle.classic()`、`QrStyle.sunCode()`（默认参数）与默认静区/前景/背景，或设置 `logo.ratio <= 0`
- **THEN** `validate` 返回空列表（`ratio <= 0` 不产生 Logo 相关告警），`code.warnings()` 为空
