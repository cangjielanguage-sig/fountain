# add-f-qrcode

## Why

fountain 现有 `f_xml`、`f_svg`、`f_chart` 等文档与图形模块，却没有二维码编码与渲染能力：业务要生成发票二维码、设备标签（细长空间）、防伪/品牌海报艺术二维码时，既无法保证符号符合 ISO/IEC 18004 与 ISO/IEC 23941，也无法复用 `f_svg` 的 SVG 生成、渐变、裁剪、滤镜与 PNG 渲染链路。新增 `fountain::f_qrcode`，把 QR Code 家族标准编码与异形/艺术化渲染做成纯仓颉、无第三方依赖、可确定性复现的模块。

## What Changes

- 新增动态链接库模块 `f_qrcode`（`package fountain::f_qrcode`，`output-type = "dynamic"`），依赖 `fountain::f_base` 与 `fountain::f_svg`（均在 `f_qrcode/cjpm.toml` 与根 `cjpm.toml` 登记）。
- 新增统一符号模型：`QrMatrix`、`QrCode`、`QrVersion`（Model 2 / Micro / rMQR）、`QrFamily`、`QrEccLevel`、`QrMode`、`QrSegment`、`QrStructuredAppendInfo`、`QrException`（`QrErrorKind`）、容量/模式查询。
- 新增标准编码器：
  - QR Code Model 2（ISO/IEC 18004）：版本 1–40、L/M/Q/H、Numeric/Alphanumeric/Byte/Kanji/ECI/FNC1/Structured Append、Hanzi（GB/T 18284）、自动分段与版本/掩模选择、Reed-Solomon 与 BCH 格式/版本信息；
  - Micro QR Code（ISO/IEC 18004）：M1–M4、全部合法模式/纠错组合、4 种掩模；
  - rMQR Code（ISO/IEC 23941:2022）：全部 32 个尺寸版本、M/H、双定位/角部/对齐/时序、18 位格式信息、单掩模。
- 新增基于 `f_svg` 的渲染层：经典 SVG（`SvgBuilder`/`SvgDocument`/`SvgWriter` 生成，不手拼 XML）、PNG（`SvgRenderer` + `SvgPngEncoder`），以及异形/艺术化样式：
  - 模块形状（Square/RoundedSquare/Circle/Diamond/Triangle/Hexagon/Star/Leaf/Connected/CustomPath）、定位图案样式、对齐/时序样式、区域配色；
  - 线性/径向渐变、异形背景与轮廓（圆角/圆形/胶囊/六边形/自定义 clipPath）、阴影/发光；
  - 中心 Logo（PNG data URI，清模块与纠错告警）、框架/标题文字（FrameQR 风格）、**辐射状太阳码风格（`QrStyle.sunCode()`，微信小程序码形态：圆形画布/裁剪、72 条长短交替径向射线承载非定位区位序列、3 个圆形牛眼 + 右下辅助定位点、中心 Logo 留白；非标准方形矩阵布局）**、样式预设；
  - `QrStyleValidator` 可扫描性告警与 `strict` 模式。
- 新增文档与规格：`f_qrcode/docs/需求文档.md`、`f_qrcode/docs/技术文档.md`、README 中英成对（含**示例展示**：每种二维码的生成代码、仓库内生成结果文件 `f_qrcode/docs/samples/` 与生成原文）、根 README 模块表、本变更四件套落盘 `f_qrcode/doc/spec/add-f-qrcode/`。
- 明确不覆盖：Model 1、iQR/FrameQR/SQRC/LogoQ 等专有加密码制、**官方微信小程序码（wxacode）协议（编码格式未公开，仅提供辐射状太阳码视觉风格渲染，不保证通用扫码器/微信识别，不伪造协议）**、Data Matrix/Aztec/PDF417/Han Xin 等非 QR 家族二维条码、位图识别解码（详见需求文档 §2.2）。

## Capabilities

### New Capabilities

- `qr-symbol-model`: 统一的二维码符号模型（矩阵、模块查询、功能模块标记、版本/家族/纠错/掩模元数据、容量与模式查询、错误语义与确定性结果对象）。
- `qr-encoding`: QR Code Model 2、Micro QR、rMQR 的标准编码管线（分段与自动优化、字符计数、Reed-Solomon 纠错、分块交织、功能图案、掩模评分、格式/版本信息、结构化追加、ECI/FNC1/Kanji/Hanzi）。
- `qr-svg-rendering`: 基于 `f_svg` 的经典 SVG 与 PNG 输出，以及异形/艺术化样式（模块/定位形状、渐变、背景轮廓、Logo、框架、预设）和可扫描性告警。

### Modified Capabilities

- 无（纯新增模块，不修改既有能力需求）。

## Impact

- 新增 `f_qrcode/`（`cjpm.toml`、`src/`、`docs/`、`doc/spec/`、`README.md`、`README_en.md`）。
- 修改根 `cjpm.toml`（增加 `"fountain::f_qrcode" = {path = "./f_qrcode"}`）、根 `.modules`（`[include]` 增加 `f_qrcode`）、根 `README.md` / `README_en.md` 模块清单。
- 依赖方向：`f_qrcode → f_base`、`f_qrcode → f_svg → f_xml/f_base`；若评审确认支持 Kanji/Hanzi 文本输入，`f_qrcode` 额外直接依赖仓库既有 `cangjie_tpc::charset4cj = "1.0.5"`（非新第三方）。
- 不修改 `f_svg` 公开 API；不登记聚合根 `src/f_qrcode` shim；不引入新的第三方包。
- 兼容性：纯新增，无既有调用方破坏；模块版本号随仓库（`1.3.2029`）。
- 验收锚点：标准黄金矩阵覆盖 Model 2 全版本/纠错/模式、Micro M1–M4、rMQR 32 版本 × M/H；所有 SVG 可被 `f_svg::SvgParser.parse`；`cjpm test` 全绿且构建无新增 warning。
