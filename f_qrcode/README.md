# f_qrcode

**QR Code 家族全员 + 异形艺术化渲染**的纯仓颉实现：

| 能力 | 入口 | 说明 |
|---|---|---|
| QR Code Model 2 | `QrEncoder.encode` + `QrFamily.QrModel2` | ISO/IEC 18004，版本 1–40，L/M/Q/H，Numeric / Alphanumeric / Byte / Kanji / Hanzi / ECI / FNC1 / Structured Append |
| Micro QR Code | `QrFamily.MicroQr` | M1–M4，全部合法模式与纠错组合 |
| rMQR Code | `QrFamily.Rmqr` | ISO/IEC 23941:2022，32 个尺寸版本，M/H，单掩模 |
| 异形 / 艺术化样式 | `QrStyle` / `QrRenderOptions` | 模块形状、定位图案、渐变、异形轮廓、Logo、框架、阴影/发光、预设 |
| 辐射状太阳码风格 | `QrStyle.sunCode()` + `QrLayout.Circular` | 微信小程序码形态：圆形画布/背景/裁剪、72 条径向射线（长短交替）、3 个圆形牛眼定位点（左上/右上/左下）+ 右下辅助定位点、中心 Logo |
| 渲染输出 | `QrCode.toSvg` / `saveSvg` / `toPng` / `savePng` | SVG 经 `f_svg` 类型化 DOM 与 `SvgWriter` 生成；PNG 经 `f_svg::SvgRenderer` + `SvgPngEncoder` |

> 设计、取舍与里程碑见 [`docs/需求文档.md`](docs/需求文档.md)、[`docs/技术文档.md`](docs/技术文档.md) 与 [`doc/spec/add-f-qrcode/`](doc/spec/add-f-qrcode/)。

## 依赖与安装

```
f_qrcode
├── f_base          BaseException、字符串/字节工具
├── f_svg           SVG DOM / SvgBuilder / SvgWriter / SvgRenderer / SvgPngEncoder
│   ├── f_xml
│   └── f_base
└── charset4cj      Kanji（Shift_JIS）/ Hanzi（GB2312）字符集编码（仓库既有依赖）
```

在 fountain 仓库内通过 path 依赖引用：

```toml
[dependencies]
  "fountain::f_qrcode" = { path = "../fountain/f_qrcode" }
```

`f_qrcode/cjpm.toml` 已声明 `f_base`、`f_svg` 与 `cangjie_tpc::charset4cj = "1.0.5"`；模块版本与仓库一致（当前 `1.3.2030`）。

## 标准覆盖

| 标准 / 码制 | 版本 / 尺寸 | 纠错 | 支持模式 |
|---|---|---|---|
| QR Code Model 2（ISO/IEC 18004 / JIS X 0510） | 1–40（21×21–177×177） | L / M / Q / H | Numeric、Alphanumeric、Byte、Kanji、Hanzi（GB/T 18284）、ECI、FNC1（一/二位置）、Structured Append |
| Micro QR Code（ISO/IEC 18004） | M1–M4（11×11–17×17） | M1 无；M2/M3：L/M；M4：L/M/Q | Numeric（M1–M4）、Alphanumeric（M2+）、Byte/Kanji（M3+） |
| rMQR Code（ISO/IEC 23941:2022） | 32 个有效尺寸（高 7/9/11/13/15/17 × 宽 27/43/59/77/99/139） | M / H | Numeric、Alphanumeric、Byte、Kanji |

不覆盖（详见需求文档 §2.2）：QR Model 1、iQR/FrameQR/SQRC/LogoQ 等专有码制、**官方微信小程序码（wxacode）协议**、Data Matrix/Aztec/PDF417/Han Xin 等非 QR 家族二维条码、位图识别/解码。

> **关于「微信小程序码那种圆形二维码」**：微信官方小程序码（wxacode / 太阳码）的编码比特布局未公开，只能由微信服务端接口在线生成；`f_qrcode` 不伪造该专有协议，而是提供**辐射状太阳码风格渲染**（`QrStyle.sunCode()` / `QrLayout.Circular`）：圆形画布/背景/裁剪；72 条 5° 间隔的径向射线（偶数长射线、奇数短射线，长度比例约 `1 : 0.62`）承载标准 QR 矩阵非定位区的位序列，深色位绘制为圆头径向短线段；3 个圆形“牛眼”定位点位于左上/右上/左下（组成等腰直角三角形，环宽比例 `0.8 : 1.2 : 1 : 1.2 : 0.8`），右下角为辅助定位点；中心为 Logo 留白区。该布局是艺术化视觉样式，改变了标准方形矩阵坐标，**不保证被通用 QR 扫码器或微信识别**。

## 快速开始

```cangjie
import fountain::f_qrcode.*

let options = QrEncodeOptions()
options.version = Some(QrVersion.Model2(4))
options.ecc = QrEccLevel.M
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/getting-started", options: options)

let renderOptions = QrRenderOptions()
code.saveSvg("classic.svg", options: renderOptions)
code.savePng("classic.png", options: renderOptions)
```

常用入口：

```cangjie
QrEncoder.encode(content: String, options!: QrEncodeOptions = QrEncodeOptions()): QrCode
QrEncoder.encodeBytes(data: Array<Byte>, options!: QrEncodeOptions = QrEncodeOptions()): QrCode
QrEncoder.encodeSegments(segments: Array<QrSegment>, options!: QrEncodeOptions = QrEncodeOptions()): QrCode
QrEncoder.encodeStructured(content: String, options!: QrEncodeOptions = QrEncodeOptions()): Array<QrCode>
QrEncoder.capacityBits(version: QrVersion, ecc: ?QrEccLevel): Int64
QrEncoder.supportedModes(version: QrVersion, ecc: ?QrEccLevel): Array<QrMode>
```

`QrCode`：`family()` / `version()` / `ecc()` / `mask()` / `width()` / `height()` / `quietZone()` / `moduleAt(x, y)` / `isFunctionModule(x, y)` / `matrix()` / `segments()` / `eci()` / `structuredAppend()` / `warnings()` / `toSvg` / `saveSvg` / `toPng` / `savePng`。

### 编码选项 `QrEncodeOptions`

| 字段 | 类型 | 默认值 | 说明 |
|---|---|---|---|
| `family` | `QrFamily` | `QrModel2` | `QrModel2` / `MicroQr` / `Rmqr` |
| `version` | `?QrVersion` | `None` | 不指定时自动选最小可行版本；便捷构造：`QrVersion.v(n)`、`m(n)`、`rmqr(h, w)` |
| `ecc` | `QrEccLevel` | `M` | Model 2：L/M/Q/H；Micro：L/M/Q（H 抛 `Unsupported`，M1 忽略该值）；rMQR：M/H |
| `mask` | `?Int64` | `None` | `None` 自动评分；Model 2 可设 0–7，Micro 0–3 |
| `mode` | `?QrMode` | `None` | 强制单段模式（Numeric / Alphanumeric / Byte / Kanji / Hanzi）；`None` 自动分段/启发式 |
| `encoding` | `QrTextEncoding` | `Utf8` | `Utf8` / `Iso8859_1` / `ShiftJis` / `Gb2312` |
| `eci` | `?Int64` | `None` | 写入 ECI 头（0..999999，按 8/16/24 bit 编码） |
| `gs1` | `Bool` | `false` | 在段首插入 FNC1 第一位置指示符；不自动转义 `%` |
| `structuredAppend` | `?QrStructuredAppendInfo` | `None` | 单符号 SA 信息（`index` / `total` / `parity` 只读）；`encodeStructured` 自动切分 |
| `optimizeSegments` | `Bool` | `true` | 仅 Model 2 且 `mode = None` 时自动混合分段 |
| `boostEcc` | `Bool` | `false` | 指定版本下尽可能提升纠错等级（L→M→Q→H） |

### 分段 `QrSegment`

- 字段：`mode: QrMode`、`charCount: Int64`、`bitLength: Int64`（**仅数据位**，不含模式指示符、字符计数或 Hanzi 子集头）。
- 工厂：`QrSegment.numeric(text)`、`alphanumeric(text)`、`bytes(data)`、`text(text, encoding!)`、`kanji(text)`、`hanzi(text)`、`eci(assignment)`、`fnc1FirstPosition()`、`fnc1SecondPosition(applicationIndicator)`。

### 其他公开类型与工具

- `QrMatrix(width, height)`：宽高限制 `1..177`（非法抛 `InvalidArgument`）；`width()`、`height()`、`get(x, y)`、`set(x, y, dark)`、`withQuietZone(modules)`（返回新矩阵）、`toLines()`（`#` 深色 / `.` 浅色）。
- `QrStructuredAppendInfo(index!, total!, parity!)`：字段均为只读 `let`，可安全共享。
- `QrTextEncoding`：`Utf8`、`Iso8859_1`、`ShiftJis`、`Gb2312`。
- `QrStyleValidator.contrastRatio(foreground, background)`：返回 WCAG 对比度，非法颜色抛 `InvalidArgument`。
- `QrStyle.circular`（等价 `QrLayout.Circular`，启用辐射状太阳码布局）与 `moduleInset`（默认 0.0，推荐 `< 0.45`；`Connected` 建议 `<= 0.25`）。

### 行为边界与版本变更（BREAKING）

- **补位与黄金向量**：Model 2 / Micro M2/M4 在数据位流已按字节对齐时不再追加 8 个 `0` 位（补位数 `(8 - len % 8) % 8`），对齐输入的矩阵相对旧版会变化；黄金向量由 `f_qrcode/tools/gen_golden_vectors.py` 生成（对 `segno` 应用 ISO 补位补丁，文件头记录参考库版本与输入清单 SHA-256）。
- **GS1/FNC1**：`gs1 = true` 仅写入 FNC1 第一位置指示符，不自动改写 `%`；调用方按 ISO/IEC 18004 自行转义（例如 Alphanumeric 字面 `%` 写作 `%%`）。
- **`QrCode.warnings()` 契约**：仅返回编码/构造期告警的防御性拷贝（当前编码器不产生告警，恒为空数组）；样式告警统一通过 `QrStyleValidator.validate(code, options)` 获取，`strict = true` 时 `toSvg`/`toPng` 抛 `StyleUnsafe`。`segments()` / `warnings()` 返回防御性拷贝，`QrStructuredAppendInfo` 字段只读（BREAKING）。
- **Logo 安全**：居中 Logo 的清空区/图片区与功能图案重叠时，校验器产生 `LogoOverlapsFunctionPattern` 告警；渲染确定性收缩至不覆盖功能图案（无法容纳则跳过），`strict = true` 抛 `StyleUnsafe`；`logo.ratio <= 0` 不产生 Logo 相关告警。圆形太阳码布局不做该重叠检查。
- **输入上限**：`encode` 单符号上限 UTF-8 11812 字节 / 7089 字符（显式模式更紧：Numeric 7089、Alphanumeric 4296、Byte UTF-8 2953 / 其他 5906 字节、Kanji/Hanzi 5451 字节）；`encodeBytes` ≤ 2953 字节；`encodeStructured` 上限 UTF-8 113424 字节（16 符号）；超限在分配前抛 `DataTooLong`。
- **`QrStyleWarningKind`**：新增 `LogoOverlapsFunctionPattern`，下游穷举匹配需补分支（BREAKING）。

## 异形 / 艺术化样式

| 能力 | 入口 |
|---|---|
| 模块形状 | `QrModuleShape`：`Square`、`RoundedSquare(radius)`、`Circle`、`Diamond`、`Triangle`、`Hexagon`、`Star`、`Leaf`、`Connected`、`CustomPath(template)` |
| 定位图案 | `QrFinderShape`：`Square`、`Rounded(radius)`、`Circle`、`Leaf`、`CustomPath(template)`；外框/内芯分别配色 |
| 校正 / 时序 | `alignmentShape` / `timingShape` 可单独覆盖；`alignmentColor` / `timingColor` |
| 颜色与渐变 | 前景/背景纯色或 `linearGradient` / `radialGradient`（多 stop、offset、opacity），按区域配色 |
| 背景与轮廓 | `QrBackgroundShape`：`Rect`、`Rounded(radius)`、`Circle`、`Capsule`、`Hexagon`、`CustomPath`（0..100 坐标盒）、`NoBackground` |
| 中心 Logo | `QrLogo`：`data:image/png;base64,...` 或 `QrLogo.fromPng(bytes)`；`ratio`、`clearModules`、`padding`、`background`、`rounding` |
| 框架 / 文字 | `QrFrame`（`frameStyle` 字段）：`shape`、`text`、`textPosition`、`padding`、`borderWidth`、`borderColor`、`background`、`foreground` |
| 效果 | `shadow`（`feDropShadow`）、`glow`（发光） |
| 预设 | `QrStyle.classic()`、`rounded(...)`、`dots()`、`liquid()`、`gradient(start, end)`、`neon(color)`、`image(logo)`、`frame(frame)`、`sunCode(logo?)` |
| 可扫描性校验 | `QrStyleValidator.validate(code, options)`，告警 kind：`SmallQuietZone`、`LowContrast`、`LargeLogo`、`LowEccForLogo`、`LogoOverlapsFunctionPattern`、`NonStandardModuleCoverage`、`InvalidColor`、`InvalidLogo`、`UnsupportedShape`；`QrRenderOptions.strict = true` 时告警升级为 `QrException(kind: StyleUnsafe)` |

`QrRenderOptions` 字段：`moduleSize`（默认 8.0）、`outputSize`、`margin`（默认标准静区：Model 2 = 4，Micro/rMQR = 2）、`foreground`、`background`、`style`、`layout`（`QrLayout.Square` / `Circular`）、`title`（SVG `<title>`）、`strict`、`pngWidth`、`pngHeight`。

`QrStyle` 字段：`dataShape`、`alignmentShape`、`timingShape`、`finderShape`、`foreground`、`foregroundGradient`、`background`、`backgroundGradient`、`finderOuterColor`、`finderInnerColor`、`alignmentColor`、`timingColor`、`moduleInset`、`backgroundShape`、`logo`、`frameStyle`、`shadow`、`glow`、`circular`（`true` 等价于 `QrLayout.Circular`）。

## 示例展示

以下示例均由 `fountain::f_qrcode` 实际生成，生成结果存放在 [`docs/samples/`](docs/samples/)（每项同时提供 `.svg` 与 `.png`）。所有示例共用同一套准备步骤，Logo 示例使用 `f_svg` 现场绘制的一张 48×48 PNG 图标：

```cangjie
import fountain::f_qrcode.*
import fountain::f_svg.{SvgBitmap, SvgColor}

// 生成 Logo PNG 字节（48×48，蓝底黄色圆形）
let logoBitmap = SvgBitmap(48, 48)
logoBitmap.fill(SvgColor.parse("#0d47a1"))
for (y in 10..38) {
    for (x in 10..38) {
        if ((x - 24) * (x - 24) + (y - 24) * (y - 24) <= 144) {
            logoBitmap.setPixel(x, y, SvgColor.parse("#ffb300"))
        }
    }
}
let logo = QrLogo.fromPng(logoBitmap.toPngBytes(), ratio: 0.22)

// Model 2 编码选项
let options = QrEncodeOptions()
options.family = QrFamily.QrModel2
options.version = Some(QrVersion.Model2(4))
options.ecc = QrEccLevel.M
```

### 1. 经典样式（classic）

- **原文**：`https://fountain-framework.example/qrcode/getting-started`
- **生成代码**：

```cangjie
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/getting-started", options: options)
code.saveSvg("classic.svg")
code.savePng("classic.png")
```

- **生成结果**：![classic](docs/samples/classic.png)（[SVG](docs/samples/classic.svg)）

### 2. 圆角样式（rounded）

- **原文**：`https://fountain-framework.example/qrcode/rounded`
- **生成代码**：

```cangjie
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/rounded", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.rounded()
code.saveSvg("rounded.svg", options: renderOptions)
code.savePng("rounded.png", options: renderOptions)
```

- **生成结果**：![rounded](docs/samples/rounded.png)（[SVG](docs/samples/rounded.svg)）

### 3. 圆点样式（dots）

- **原文**：`https://fountain-framework.example/qrcode/dots`
- **生成代码**：

```cangjie
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/dots", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.dots()
code.saveSvg("dots.svg", options: renderOptions)
code.savePng("dots.png", options: renderOptions)
```

- **生成结果**：![dots](docs/samples/dots.png)（[SVG](docs/samples/dots.svg)）

### 4. 液态连通样式（liquid）

- **原文**：`https://fountain-framework.example/qrcode/liquid`
- **生成代码**：

```cangjie
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/liquid", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.liquid()
code.saveSvg("liquid.svg", options: renderOptions)
code.savePng("liquid.png", options: renderOptions)
```

- **生成结果**：![liquid](docs/samples/liquid.png)（[SVG](docs/samples/liquid.svg)）

### 5. 渐变样式（gradient）

- **原文**：`https://fountain-framework.example/qrcode/gradient`
- **生成代码**：

```cangjie
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/gradient", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.gradient(start: "#0d47a1", end: "#00c853")
code.saveSvg("gradient.svg", options: renderOptions)
code.savePng("gradient.png", options: renderOptions)
```

- **生成结果**：![gradient](docs/samples/gradient.png)（[SVG](docs/samples/gradient.svg)）

### 6. 中心 Logo（logo）

- **原文**：`https://fountain-framework.example/qrcode/logo`
- **生成代码**（使用上方 `logo`）：

```cangjie
let options = QrEncodeOptions()
options.family = QrFamily.QrModel2
options.version = Some(QrVersion.Model2(5))
options.ecc = QrEccLevel.Q
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/logo", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.image(logo: logo)
code.saveSvg("logo.svg", options: renderOptions)
code.savePng("logo.png", options: renderOptions)
```

- **生成结果**：![logo](docs/samples/logo.png)（[SVG](docs/samples/logo.svg)）

### 7. 框架样式（frame）

- **原文**：`https://fountain-framework.example/qrcode/frame`
- **生成代码**：

```cangjie
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/frame", options: options)
let frame = QrFrame()
let renderOptions = QrRenderOptions()
renderOptions.style.frameStyle = Some(frame)
code.saveSvg("frame.svg", options: renderOptions)
code.savePng("frame.png", options: renderOptions)
```

- **生成结果**：![frame](docs/samples/frame.png)（[SVG](docs/samples/frame.svg)）

### 8. 辐射状太阳码风格（sunCode）

- **原文**：`https://fountain-framework.example/qrcode/suncode`
- **生成代码**（使用上方 `logo`）：

```cangjie
let options = QrEncodeOptions()
options.family = QrFamily.QrModel2
options.version = Some(QrVersion.Model2(5))
options.ecc = QrEccLevel.Q
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/suncode", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.sunCode(logo: Some(logo))
code.saveSvg("suncode.svg", options: renderOptions)
code.savePng("suncode.png", options: renderOptions)
```

- **生成结果**：![suncode](docs/samples/suncode.png)（[SVG](docs/samples/suncode.svg)）

### 9. Micro QR（M4-L）

- **原文**：`12345`
- **生成代码**：

```cangjie
let options = QrEncodeOptions()
options.family = QrFamily.MicroQr
options.version = Some(QrVersion.Micro(4))
options.ecc = QrEccLevel.L
let code = QrEncoder.encode("12345", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.rounded()
code.saveSvg("micro-12345.svg", options: renderOptions)
code.savePng("micro-12345.png", options: renderOptions)
```

- **生成结果**：![micro-12345](docs/samples/micro-12345.png)（[SVG](docs/samples/micro-12345.svg)）

### 10. rMQR（R11x77 M）

- **原文**：`FOUNTAIN-RMQR-2026`
- **生成代码**：

```cangjie
let options = QrEncodeOptions()
options.family = QrFamily.Rmqr
options.version = Some(QrVersion.Rmqr(11, 77))
options.ecc = QrEccLevel.M
let code = QrEncoder.encode("FOUNTAIN-RMQR-2026", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.dots()
code.saveSvg("rmqr-fountain.svg", options: renderOptions)
code.savePng("rmqr-fountain.png", options: renderOptions)
```

- **生成结果**：![rmqr-fountain](docs/samples/rmqr-fountain.png)（[SVG](docs/samples/rmqr-fountain.svg)）

### 11. 汉字模式（GB2312 Hanzi）

- **原文**：`书读百遍其义自现`
- **生成代码**：

```cangjie
let options = QrEncodeOptions()
options.family = QrFamily.QrModel2
options.version = Some(QrVersion.Model2(1))
options.ecc = QrEccLevel.M
options.mode = Some(QrMode.Hanzi)
let code = QrEncoder.encode("书读百遍其义自现", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.gradient(start: "#b71c1c", end: "#ff6f00")
code.saveSvg("hanzi-shudu.svg", options: renderOptions)
code.savePng("hanzi-shudu.png", options: renderOptions)
```

- **生成结果**：![hanzi-shudu](docs/samples/hanzi-shudu.png)（[SVG](docs/samples/hanzi-shudu.svg)）

### 12. 结构化追加（Structured Append，3 个符号）

- **原文**：`STRUCTURED-APPEND-TEST-0123456789-ABCDEFGHIJK`
- **生成代码**：

```cangjie
let options = QrEncodeOptions()
options.family = QrFamily.QrModel2
options.version = Some(QrVersion.Model2(1))
options.ecc = QrEccLevel.L
options.mode = Some(QrMode.Byte)
let codes = QrEncoder.encodeStructured("STRUCTURED-APPEND-TEST-0123456789-ABCDEFGHIJK", options: options)
for (i in 0..codes.size) {
    codes[i].saveSvg("sa-${i + 1}.svg")
    codes[i].savePng("sa-${i + 1}.png")
}
```

- **生成结果**：![sa-1](docs/samples/sa-1.png) ![sa-2](docs/samples/sa-2.png) ![sa-3](docs/samples/sa-3.png)（[sa-1.svg](docs/samples/sa-1.svg)、[sa-2.svg](docs/samples/sa-2.svg)、[sa-3.svg](docs/samples/sa-3.svg)）

## 错误与告警

- 所有非法输入抛 `QrException <: BaseException`，`kind` 为 `QrErrorKind`：`InvalidArgument`、`DataTooLong`、`InvalidCharacter`、`Unsupported`、`InvalidVersion`、`InvalidMask`、`EncodingError`、`RenderError`、`StyleUnsafe`。
- 样式告警由 `QrStyleValidator.validate(code, options)` 返回；`QrCode.warnings()` 仅返回编码/构造期告警（当前恒为空，防御性拷贝），`strict = true` 时在 `toSvg` / `toPng` 抛 `StyleUnsafe`。
- 输出确定性：同一 `QrCode` + 同 `QrRenderOptions` 连续两次 `toSvg()` 逐字节一致；SVG 可被 `f_svg::SvgParser.parse` 解析。

## 测试

```bash
cd f_qrcode
cjpm test
```

当前测试覆盖：GF(256)/Reed-Solomon、BCH 格式/版本信息、Model 2 全版本（1–40 × L/M/Q/H）、补位对齐边界与白盒码字、掩模评分/强制掩模、自动分段/纠错提升、ECI/FNC1/Structured Append（含片数与 parity）、Kanji/Hanzi、Micro QR M1–M4、rMQR 32 版本 × M/H、输入上限、经典与异形 SVG、辐射状太阳码风格（径向射线、牛眼/辅助定位点、圆形裁剪）、Logo 重叠收缩/跳过、框架、PNG 输出、样式校验与严格模式（共 321 组黄金矩阵向量 + 5 组完整矩阵行 + 渲染/校验用例，44 个测试用例）。黄金向量由 `f_qrcode/tools/gen_golden_vectors.py` 生成（参考 `segno` 1.6.6 打 ISO 补位补丁 + `rmqrcode` 0.3.2）。

## 更多文档

- 需求文档：[`docs/需求文档.md`](docs/需求文档.md)
- 技术文档：[`docs/技术文档.md`](docs/技术文档.md)
- OpenSpec 规格副本：[`doc/spec/add-f-qrcode/`](doc/spec/add-f-qrcode/)
- 示例结果：[`docs/samples/`](docs/samples/)

---

## 其他公开 API

以下声明未在上文展开，按「模块级 / 类型」分组列出（`extend` 里的成员归到被扩展的类型）；完整语义见 `src/` 下对应文件。

- 模块级：`QrFrameTextPosition`（enum）、`QrGradient`（class）、`QrGradientKind`（enum）、`QrGradientStop`（class）、`QrStyleWarning`（struct）
- `QrGradient`：`var cx: Float64 = 0.5`、`var cy: Float64 = 0.5`、`linear`（func）、`radial`（func）、`var stops: Array<QrGradientStop>`、`var x1: Float64 = 0.0`、`var x2: Float64 = 1.0`、`var y1: Float64 = 0.0`、`var y2: Float64 = 0.0`
- `QrGradientStop`：`var offset: Float64`、`var opacity: Float64`
- `QrLogo`：`var href: String`
- `QrStyleWarning`：`let message: String`
