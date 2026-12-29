# 设计：add-f-qrcode

## Context

fountain 已有 `f_base`（`BaseException`、字节/字符串工具）与 `f_svg`（类型化 SVG DOM、`SvgBuilder`、`SvgWriter`、`SvgParser`、`SvgRenderer`、`SvgPngEncoder`、渐变/裁剪/滤镜/图片）。需求见 `f_qrcode/docs/需求文档.md`，技术细化见 `f_qrcode/docs/技术文档.md`。

本模块要解决两件事：

1. **标准编码**：QR Code 家族现行标准——ISO/IEC 18004 的 QR Code Model 2（V1–40）与 Micro QR（M1–M4）、ISO/IEC 23941 的 rMQR（32 个尺寸），以及 GB/T 18284 汉字模式、JIS X 0510 Kanji、ECI、FNC1、Structured Append。
2. **异形渲染**：在 `f_svg` 之上把矩阵渲染成经典或艺术化二维码（形状、定位样式、渐变、轮廓、Logo、框架、辐射状太阳码风格），同时用校验器守护常规样式可扫描性；官方微信小程序码（wxacode）协议未公开，只实现其辐射状可见形态（非标准方形矩阵布局，不保证通用扫码器可识别）。

## Goals / Non-Goals

**Goals**

1. 以单包 `fountain::f_qrcode` 暴露统一模型与编码/渲染入口；标准表全部内置、可测试。
2. 编码器纯函数、确定性；版本 1–40 × L/M/Q/H、Micro M1–M4、rMQR 32 版本 × M/H 全部覆盖。
3. 渲染完全走 `f_svg`（不手拼 SVG 字符串、不自写光栅化器）；SVG 可被 `SvgParser` 解析、PNG 可被 `SvgPngDecoder` 校验。
4. 异形样式以 `QrStyle` + `QrRenderOptions` 表达，提供预设与 `QrStyleValidator` 告警/严格模式。

**Non-Goals**

- QR Code Model 1、iQR/FrameQR/SQRC/LogoQ 专有码制、官方微信小程序码（wxacode）专有协议、Data Matrix/Aztec/PDF417/Han Xin 等非 QR 家族二维条码。
- 位图/照片识别与解码。
- 修改 `f_svg` 公开 API 或引入第三方二维码库。

## 架构

```
公共 API：QrEncoder / QrCode / QrMatrix / QrSegment / QrEncodeOptions
          QrRenderOptions / QrStyle / QrStyleValidator / QrException
   ├── 编码层：QrModel2Encoder、QrMicroEncoder、QrRmqrEncoder、QrStructuredAppend、QrOptimizer
   ├── 基础层：QrTables（标准表）、QrGalois/GF(256)、QrReedSolomon、QrBch、QrBitBuffer
   └── 渲染层：QrSvgRenderer、QrPngRenderer
底层依赖：f_base（BaseException、字符串工具）；f_svg（DOM/Builder/Writer/Parser/Renderer/PngEncoder）
```

## 关键决策

| 决策 | 选择 | 理由 / 备选 |
| --- | --- | --- |
| 包组织 | 单包 `fountain::f_qrcode`，多文件按职责拆分 | 与 `f_svg`/`f_chart` 一致，调用方一次 `import fountain::f_qrcode.*`；备选多子包增加导入成本 |
| 版本表示 | `QrVersion` 枚举：`Model2(Int64)` / `Micro(Int64)` / `Rmqr(Int64, Int64)` | 覆盖三类符号；备选三个独立类型会重复大量重载 |
| 纠错等级 | `QrEccLevel` 只有 L/M/Q/H；M1 的 `ecc()` 返回 `Option<QrEccLevel>` = `None` | 不伪造 M1 的纠错等级；容量查询对非法组合抛 `Unsupported` |
| 标准表 | `QrTables.cj` 静态只读数组集中定义，开发期与 `segno`/`rmqrcode` 交叉校验但运行时零依赖 | 表是标准事实；避免运行时解析/生成 |
| 掩模 | Model 2：8 种掩模 + 4 项惩罚评分；Micro：4 种按 Micro 规则；rMQR：规范规定的单掩模 | 严格按标准；支持强制掩模用于测试与特殊场景 |
| rMQR 定位/格式 | 独立编码器 `QrRmqrEncoder`：主 7×7 + 副 5×5 + 角部 + 对齐 + 18 位格式信息（两份不同掩模） | 与 Model 2 差异大，复用数学/位缓冲但不强行共用放置逻辑 |
| 自动分段 | 动态规划按模式/版本分组求最小位数；`optimizeSegments = false` 时按单模式顺序 | 保证容量最优且可关闭以便确定性调试 |
| 渲染生成方式 | 用 `f_svg` 类型化 DOM（`SvgRoot`/`SvgContainer`/`SvgRect`/`SvgPath`/`SvgLinearGradient`/`SvgStop`/`SvgFilter`/`SvgImage` 等）构建，再 `writeSvgString` / `writeSvg` 输出 | 复用转义、数值格式化、安全与稳定性；不手拼 XML |
| PNG | 先得到 `SvgDocument`，交 `SvgRenderer` + `SvgPngEncoder`；异常包装为 `QrException(RenderError)` | 零重复光栅化代码 |
| 异形形状 | `QrModuleShape` / `QrFinderShape` 枚举 + 单位格路径模板（0..1 坐标）+ `moduleInset`；`Connected` 用连通域与桥接并集 | 表达力强、渲染确定性好；自定义模板由校验器检查占位符 |
| Logo | `href` 仅 `data:image/png;base64,...`；`fromPng` 内部 Base64；`clearModules` 只清数据区并避让功能图案 | 与 `f_svg` 安全边界一致（不加载外部资源） |
| 可扫描性 | `QrStyleValidator` 输出 `QrStyleWarning`；`QrRenderOptions.strict = true` 升级为 `QrException(StyleUnsafe)` | 默认不阻断创意样式，严格场景可控 |
| 辐射状太阳码风格 | `QrLayout.Circular` + `QrStyle.sunCode()`：圆形画布/背景、`clipPath` 圆形裁剪、72 条径向射线（长短交替约 `1 : 0.62`，映射标准 QR 矩阵非定位区位序列）、3 个圆形“牛眼”主定位点（环宽 `0.8:1.2:1:1.2:0.8`，左上/右上/左下，组成等腰直角三角形）+ 右下辅助定位点、中心 Logo 留白 | 视觉形态贴近微信小程序码；改变标准方形矩阵布局，不保证通用扫码器/微信识别；官方 wxacode 专有协议不伪造 |
| 字符集 | UTF-8/ISO-8859-1 自带；Shift_JIS/GB2312 复用仓库既有 `cangjie_tpc::charset4cj = "1.0.5"`（已确认并接入），否则 Kanji/Hanzi 只收预编码字节 | 避免手写巨表、不引入新第三方；仓库多模块已在用 |
| 解码 | 非目标 | 编码/渲染是本次核心；交叉验证用参考实现离线生成黄金向量 |

## 编码流程要点

- **Model 2**：分段编码 → 结构化追加/FNC1/ECI 头 → 终结符/按 `(8 - len % 8) % 8` 补位到字节边界/填充 `0xEC`/`0x11` → 按版本/纠错分块 → RS（GF(256) `0x11D`）→ 交织 → 矩阵功能图案（定位/分隔/时序/对齐/暗模块）→ Z 字形放置 → 8 掩模评分（N1–N4）→ 格式信息 BCH(15,5)+`0x5412` 双副本、版本 ≥ 7 写 18 位版本信息。
- **Micro QR**：M1–M4 专用模式指示符/计数宽度/终止符（3/5/7/9 bit）/容量/单块 RS；单定位 + 时序 + 15 位格式信息；4 种 Micro 掩模评分。
- **rMQR**：32 版本表（`version_indicator`/高宽/总码字/余数位/字符计数宽度/M/H 分块）；RS 专属生成多项式表；主/副定位 + 角部 + 对齐 + 水平/垂直时序；18 位格式信息两份不同掩模；数据从右下双列折返；单掩模 `(y/2 + x/3) % 2 == 0`。
- **Structured Append**：按字节 XOR 求 parity；自动拆 2–16 片；每片头 `0011` + 4 bit 序号 + 4 bit 总数-1 + 8 bit parity。

## 渲染流程要点

1. 画布：`(width + 2*margin) * moduleSize`，默认静区 Model 2=4、Micro/rMQR=2；`outputSize` 等比缩放。
2. 背景：按 `backgroundShape`（Rect/Rounded/Circle/Capsule/Hexagon/CustomPath/NoBackground）绘制纯色/渐变；可选 `clipPath`。
3. 模块：按区域分组 `<g>`（数据/定位/对齐/时序）；`Square` 可合并水平游程为 `<path>`；其他形状为逐模块路径/图元；`Connected` 计算 4 邻接连通域与外轮廓；`moduleInset` 控制缩放。
4. 定位图案：`QrFinderShape` 生成外环（7×7 减 5×5 内孔，even-odd）+ 3×3 内芯，外/内分别配色。
5. 渐变/滤镜：`defs` 中构造 `SvgLinearGradient`/`SvgRadialGradient` + `SvgStop`、`SvgFilter`（`feDropShadow`、`feGaussianBlur` + `feMerge`），id 固定前缀保证确定性。
6. Logo：居中矩形；`clearModules` 清除数据区（避开功能模块）；`qrLogoFit` 在模块坐标检测与功能图案重叠，重叠时收缩/跳过并告警 `LogoOverlapsFunctionPattern`（圆形太阳码布局跳过检查）；`SvgImage` 渲染并可按需 `clipPath` 圆角/圆形；告警 `LargeLogo` / `LowEccForLogo`，`ratio <= 0` 不产生 Logo 告警。
7. 框架/文字：`QrFrame` 容器、标题文字经 `SvgText`；`QrRenderOptions.title` 写 SVG `<title>`。
8. 辐射状太阳码：`layout = Circular` 或 `sunCode()` 时圆形裁剪/背景；去除定位图案后的矩阵位序列按 72 条 5° 间隔径向射线（长/短交替约 `1 : 0.62`）投影为圆头径向线段；3 个圆形牛眼（环宽 `0.8:1.2:1:1.2:0.8`，左上/右上/左下）+ 右下辅助定位点，定位点与中心 Logo 区用背景色挖空；Logo 清空区扩大射线起始半径；矩形 rMQR 取外接圆。
9. PNG：`QrPngRenderer` 复用内部 `SvgDocument`，经 `SvgRenderer` + `SvgPngEncoder` 输出。

## 边界与异常

- 空内容/非法参数/越界版本/非法掩模/不支持组合/非法字符/超容量/写出失败分别映射 `QrErrorKind`（见技术文档 §6）。
- `QrStyleValidator` 规则：SmallQuietZone、LowContrast（对比度 < 3:1）、LargeLogo（ratio > 0.25）、LowEccForLogo（`clearModules` 且 ecc < Q）、LogoOverlapsFunctionPattern、NonStandardModuleCoverage、InvalidColor（含 `QrFrame` 颜色与 `QrLogo.background`）、InvalidLogo、UnsupportedShape；`strict = true` 抛 `StyleUnsafe`。
- 结果对象与表数据只读；`segments()`/`warnings()` 返回防御性拷贝、`QrStructuredAppendInfo` 字段只读；渲染不修改 `QrCode` / `QrMatrix`。

## 测试策略

- 数学：GF(256) 乘除/表、RS 生成多项式与标准码字、BCH 格式/版本信息全表、掩模惩罚函数。
- 表：条目数与关键锚点（如 V1-L 152 bit、V40-L 23648 bit、R7x43 总码字 13、R17x139 M 数据 1216 bit）。
- 矩阵黄金向量：Model 2 按模式×纠错×代表版本×掩模；Micro M1–M4 全合法组合；rMQR 32 版本×M/H；Kanji/Hanzi/ECI/FNC1/SA 专项。
- 渲染：所有 SVG 过 `SvgParser.parse`；模块覆盖/静区/尺寸断言；渐变/Logo/框架/预设有结构断言；辐射状太阳码断言圆形裁剪、`0.82R` 圆周（超出方形矩阵外接范围）射线采样、牛眼环带与辅助定位点像素、Logo 扩大内半径及三家族适配；PNG 魔数、尺寸、模块中心像素；确定性两次输出相等；样式校验逐告警与 strict。
- 文档：README 中英示例展示（代码 + 生成结果文件 + 原文）由模块实际生成，结果存 `f_qrcode/docs/samples/` 并核对三者一致。
- 每个任务先 Red 后 Green，跑绿才勾选；交付前 `cd f_qrcode && cjpm test` 与全量回归、`fboot build`。

## 风险与待决

1. Model 1、Han Xin、解码识别是否纳入（当前 Non-Goals）。
2. 是否批准 `f_qrcode` 直接依赖 `cangjie_tpc::charset4cj = "1.0.5"`（用于 Kanji/Hanzi 文本输入）。
3. `Connected`/自定义路径等样式的覆盖率阈值与预设默认 ECC/Logo 比例需评审确认。
4. rMQR/汉字等数据表体量大，靠交叉校验与分阶段测试控制风险。
