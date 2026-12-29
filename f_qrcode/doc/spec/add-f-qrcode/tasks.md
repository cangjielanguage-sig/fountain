# 任务：add-f-qrcode

> 每个任务按 Red-Green-Refactor 推进：先写失败用例并确认失败原因正确（功能缺失/断言不满足，而非编译错误或用例错误），再写最小实现，最后重构。
> 每个阶段结束时 `cd f_qrcode && cjpm test`（WSL Ubuntu-24.04，先 `source cangjie.sh`）必须是绿的，且该阶段产物独立提交。
> 公开 API 变化同步 `f_qrcode/README.md` 与 `README_en.md`；任何 `cjpm`/`cjc` 命令按协议周期报告进度。

## 1. 模块骨架、文档与登记（M0）

- [x] 1.1 在独立 worktree `.worktrees/f_qrcode-dev`（分支 `feature/f_qrcode-dev`）工作，不触碰其他并行 worktree
- [x] 1.2 用 `fboot module f_qrcode` 创建动态链接库模块目录 `f_qrcode/`（`output-type = "dynamic"`）
- [x] 1.3 对齐 `f_qrcode/cjpm.toml`：`name = "f_qrcode"`、`organization = "fountain"`、`cjc-version = "1.2.0"`、`version = "1.3.2029"`、`compile-option = "--dy-std -O2"`、target 段（linux/mingw/darwin/ohos）、`include`/`exclude`/`profile.build`，并加入依赖 `fountain::f_base` 与 `fountain::f_svg`
- [x] 1.4 `f_qrcode/src/f_qrcode.cj` 增加 Apache-2.0 版权头与 `package fountain::f_qrcode` 模块说明
- [x] 1.5 根 `.modules` 的 `[include]` 增加 `f_qrcode`；根 `cjpm.toml` 的 `[dependencies]` 增加 `"fountain::f_qrcode" = {path = "./f_qrcode"}`
- [x] 1.6 创建 `f_qrcode/docs/需求文档.md` 与 `f_qrcode/docs/技术文档.md`
- [x] 1.7 创建 OpenSpec 变更 `add-f-qrcode` 五件套（proposal / specs×3 / design / tasks）并同步落盘 `f_qrcode/doc/spec/add-f-qrcode/`
- [x] 1.8 验证 `cd f_qrcode && cjpm build` 能编出空模块（含依赖解析）
- [x] 1.9 确认字符集方案（是否在 `f_qrcode/cjpm.toml` 增加 `cangjie_tpc::charset4cj = "1.0.5"`），并写入 design/README

## 2. 公共模型与数学基础（M1）

- [x] 2.1 先写 `QrError_test.cj`：`QrErrorKind` 取值互异且 `toString` 稳定、`QrException.kind` 保留；实现 `QrError.cj`（`QrErrorKind`、`QrException <: BaseException`）
- [x] 2.2 先写 `QrTypes_test.cj`：`QrFamily` / `QrVersion` / `QrEccLevel` / `QrMode` / `QrTextEncoding` / `QrStructuredAppendInfo` 的构造、相等、`toString`；实现 `QrTypes.cj`
- [x] 2.3 先写 `QrMatrix_test.cj`：宽高、`get`/`set`、越界抛 `InvalidArgument`、`withQuietZone` 不改原矩阵、`toLines` 格式；实现 `QrMatrix.cj`
- [x] 2.4 先写 `QrBitBuffer_test.cj`：追加位/字节、长度、字节对齐、转字节；实现包内 `QrBitBuffer.cj`
- [x] 2.5 先写 `QrGalois_test.cj`：GF(256) `exp`/`log`、乘除/幂、已知向量（含 `0` 处理）；实现 `QrGalois.cj` 的 GF(256) 部分
- [x] 2.6 先写 `QrReedSolomon_test.cj`：生成多项式与标准纠错码字向量（含 Model 2 与小尺寸 `eccCount`）；实现 `QrReedSolomon`
- [x] 2.7 先写 `QrBch_test.cj`：Model 2 格式信息 32 组合（L/M/Q/H × 掩模 0–7）黄金值、版本信息 7–40 黄金值、Micro 格式信息组合、rMQR 18 位格式信息向量；实现 `QrBch.cj`
- [x] 2.8 先写 `QrTables_test.cj`：Model 2 容量表 40×4 与锚点（V1-L=152、V40-L=23648）、分块表覆盖全部版本/纠错、对齐坐标表 2–40、余数位；Micro 4 版本参数；rMQR 32 版本×M/H 参数、对齐坐标、字符计数宽度；实现 `QrTables.cj` 中 Model 2/Micro/rMQR 表
- [x] 2.9 用例与实现先只覆盖 `QrEncoder.capacityBits`/`supportedModes`（`QrEncoder_test.cj`），校验非法组合异常；实现容量/模式查询

## 3. QR Code Model 2 编码（M2）

- [x] 3.1 先写 `QrSegment_test.cj`：Numeric/Alphanumeric/Byte/Kanji/Hanzi/ECI/FNC1 的位编码与字符计数宽度（版本分组与 Micro/rMQR 长度表）、非法字符抛 `InvalidCharacter`；实现 `QrSegment.cj`
- [x] 3.2 先写 `QrOptimizer_test.cj`：混合内容自动分段总位数不劣于单模式、`optimizeSegments = false` 行为、自动选最小版本、`boostEcc` 行为；实现 `QrOptimizer.cj`
- [x] 3.3 先写 Model 2 位流与分块用例：终止符、字节对齐、`0xEC`/`0x11` 填充、分块与交织、余数位；实现 `QrModel2Encoder.cj` 相应阶段
- [x] 3.4 先写功能图案用例：定位/分隔/时序/对齐（坐标表）、暗模块、功能模块标记 `isFunctionModule`；实现矩阵功能图案与数据放置
- [x] 3.5 先写掩模用例：8 种掩模函数、4 项惩罚（N1–N4）逐项与总分、自动选掩模、强制掩模 0–7、非法掩模抛 `InvalidMask`；实现掩模与格式信息（双副本）、版本信息（≥7）
- [x] 3.6 先写 `QrModel2_test.cj` 黄金矩阵：覆盖版本 1/2/7/10/27/40 × L/M/Q/H × 模式（Numeric/Alphanumeric/Byte/Kanji）与掩模（自动/强制 0–7）；实现并在参考实现黄金向量上逐位对齐
- [x] 3.7 先写 ECI/FNC1/Structured Append 用例：ECI 8/16/24 位赋值号、FNC1 第一/第二位置、SA 头与 parity；实现后补齐黄金矩阵
- [x] 3.8 先写 Kanji（Shift_JIS）与 Hanzi（GB2312，模式 `1101`）用例（按 1.9 字符集方案）；实现并验证黄金矩阵
- [x] 3.9 先写 `QrStructuredAppend_test.cj`：自动拆分（2–16 片）、单符号不拆分、parity 异或、超过 16 片抛 `DataTooLong`；实现 `QrStructuredAppend.cj` 与 `encodeStructured`

## 4. Micro QR Code（M3）

- [x] 4.1 先写 `QrMicro_test.cj`：M1–M4 模式指示符/字符计数/终止符（3/5/7/9 bit）与容量边界；实现 `QrMicroEncoder.cj` 位流
- [x] 4.2 先写 Micro 功能图案与放置用例：单定位、时序、无对齐/版本信息、数据折返路径、格式信息 15 位；实现矩阵构建
- [x] 4.3 先写 Micro 掩模评分（4 种）与强制掩模用例；实现掩模与格式信息
- [x] 4.4 先写 M1–M4 黄金矩阵（全部合法模式/纠错组合）；实现并对齐参考黄金向量
- [x] 4.5 先写非法组合用例（M1 Byte/Kanji、M2 Q/H、M1 指定 ECI/FNC1 等）抛 `Unsupported`；补齐校验

## 5. rMQR Code（M4）

- [x] 5.1 先写 `QrRmqr_test.cj`：32 个合法尺寸的版本解析/校验、非法尺寸抛 `InvalidVersion`、仅 M/H、模式限制；实现 `QrRmqrEncoder.cj` 参数解析
- [x] 5.2 先写 rMQR 位流、分块（32 版本 × M/H）、RS 生成多项式表与交织用例；实现相应管线
- [x] 5.3 先写 rMQR 功能图案用例：主 7×7 定位、副 5×5 定位、角部定位、对齐图案（按宽度）、水平/垂直时序、18 位格式信息两份；实现矩阵构建
- [x] 5.4 先写 rMQR 数据放置与单掩模用例：从右下双列折返、跳过功能模块、余数位、`(y/2 + x/3) % 2 == 0` 掩模；实现放置与掩模
- [x] 5.5 先写 rMQR 32 版本 × M/H 黄金矩阵（各模式代表输入）；实现并对齐参考黄金向量

## 6. 经典 SVG 与 PNG 渲染（M5）

- [x] 6.1 先写 `QrSvgRenderer_test.cj`：默认输出可被 `SvgParser.parse`、画布尺寸/静区/模块覆盖、`moduleSize`/`outputSize`/`margin`/前景/背景/`title` 选项、输出确定性；实现 `QrSvgRenderer.cj`（经 `f_svg` DOM/`SvgBuilder`/`writeSvgString`）
- [x] 6.2 先写 `QrCode.toSvg`/`saveSvg` 用例：写入 UTF-8 文件、I/O 失败抛 `RenderError`；实现便捷入口与异常包装
- [x] 6.3 先写 `QrPngRenderer_test.cj`：PNG 魔数、尺寸（`moduleSize`/`outputSize`/`pngWidth`/`pngHeight`）、模块中心像素、超像素上限抛 `RenderError`、确定性；实现 `QrPngRenderer.cj`（`SvgRenderer` + `SvgPngEncoder`）

## 7. 异形 / 艺术化样式与校验（M6）

- [x] 7.1 先写 `QrStyle_test.cj`：各模块形状（含 `Connected` 连通融合与 `CustomPath`）、定位图案形状（外环+内芯配色）、`alignmentShape`/`timingShape`、`moduleInset`；实现 `QrStyle.cj` 与渲染分支，断言 SVG 可解析且模块中心覆盖正确
- [x] 7.2 先写渐变与区域配色用例：线性/径向渐变（stops/offset/opacity）写入 `defs`、按区域配色、背景透明；实现并断言 `SvgParser` 解析出渐变元素
- [x] 7.3 先写异形背景用例：`Rounded`/`Circle`/`Capsule`/`Hexagon`/`CustomPath`/`None` 与阴影/发光 filter；实现并断言 SVG 结构
- [x] 7.4 先写 Logo 用例：`QrLogo.fromPng` Base64 编码、`data:image/png;base64,` 校验、居中缩放、`clearModules` 不伤功能图案、圆角/圆形裁切、非法 Logo 告警/异常；实现 Logo 渲染
- [x] 7.5 先写 `QrFrame`/文字/`<title>` 用例与各样式预设等价性用例（`classic`/`rounded`/`dots`/`liquid`/`gradient`/`neon`/`image`/`frame`）；实现预设与框架
- [x] 7.6 先写 `QrStyleValidator_test.cj`：逐告警 kind 构造场景（SmallQuietZone/LowContrast/LargeLogo/LowEccForLogo/NonStandardModuleCoverage/InvalidColor/InvalidLogo/UnsupportedShape）、告警顺序稳定、合规样式无告警、`strict` 抛 `StyleUnsafe`；实现 `QrStyleValidator.cj`
- [x] 7.7 异形样式 PNG 渲染用例：渐变/Logo/框架样式 `toPng` 成功且尺寸正确
- [x] 7.8 先写圆形太阳码用例：`QrLayout.Circular` + `QrStyle.sunCode()` 生成圆形画布/背景/裁剪、同心圆环定位（半径 3.5/2.5/1.5 模块、直径比例 1:1:3:1:1）、圆点数据模块、中心圆形 Logo 留白（不清功能图案）、Model 2 / Micro QR / rMQR 适配与 `toPng`；实现 `QrLayout`、`QrRenderOptions.layout`、`QrStyle.sunCode()` 与圆形渲染分支（初版圆形方阵样式，后由 §10 改为辐射状布局）
- [x] 7.9 先写圆形太阳码校验用例：`sunCode()` 默认无告警；圆形留白不足/内缩过大触发对应告警；`strict` 抛 `StyleUnsafe`；在 README/文档中明确官方微信 wxacode 专有协议不实现

## 8. 文档、回归与 OpenSpec 收尾（M7）

- [x] 8.1 编写 `f_qrcode/README.md` 与 `README_en.md`（标准覆盖表、快速开始、经典与异形/圆形太阳码渲染示例、API/样式/不支持项，与最终实现一致）
- [x] 8.2 生成 README「示例展示」：用模块实际 API 生成 `f_qrcode/docs/samples/` 下的 SVG/PNG 结果文件（经典/渐变/圆点/圆角/液态/Logo/框架/圆形太阳码/Micro QR/rMQR/结构化追加/汉字等），README 中英逐项给出生成代码、生成结果与生成原文，并核对三者一一对应、可复现
- [x] 8.3 根 `README.md` / `README_en.md` 模块清单增加 `f_qrcode`（表格与模块详情段同步）
- [x] 8.4 全量回归：`cd f_qrcode && cjpm test` 全绿、`cjpm build` 无新增 warning；根 `fboot build` 与受影响模块测试无回归
- [x] 8.5 执行 `opsx:verify`（Completeness / Correctness / Coherence），CRITICAL 清零，WARNING/SUGGESTION 与用户确认
- [x] 8.6 本地提交（按 delivery-workflow，提交前统一 LF）；推送与打 tag 不在本次范围，留给用户按发布流程执行
- [x] 8.7 执行 `opsx:archive` 归档变更，并用最终版覆盖更新 `f_qrcode/doc/spec/add-f-qrcode/` 四件套

## 9. verify 后补测与对齐（2026-12-19）

- [x] 9.1 版本合法性 spec 对齐：校验时机改为编码/容量查询入口，补 `Model2(0)` / `Micro(5)` 入口拒绝用例
- [x] 9.2 补元数据（family/version/ecc/quietZone/moduleAt）、重复编码与渲染前后矩阵不变、Micro/rMQR 功能模块标记用例
- [x] 9.3 扩充黄金向量：Model 2 v7/10/27/40 × L/M/Q/H × Alphanumeric/Byte/Kanji；Micro M1–M4 全合法模式/纠错组合（共 319 组）；显式混合分段参考矩阵
- [x] 9.4 补自动版本 200-bit、混合分段最优性、结构化追加 parity、FNC1 第一/第二位置头部位、rMQR L/Q 纠错拒绝用例
- [x] 9.5 补标准表完整性（40×4、4 版本、32 版本、对齐/余数位）与掩模惩罚分参考向量用例
- [x] 9.6 补渲染测试：模块中心像素覆盖、Connected 桥接像素、异形背景轮廓外透明、阴影/发光确定性、Logo 清模块计数与功能图案保留、框架尺寸、预设等价/可修改/全预设、圆形太阳码 `clipPath` 与同心圆环径向采样（后由 §10 改为辐射状射线/牛眼采样）、告警顺序稳定性
- [x] 9.7 实现圆形布局内容 `clipPath`（`qr-circle-clip`）；修复 Connected 圆/桥重叠因填充方向相反导致镂空的问题；重生成 `docs/samples/liquid.*` 与 `docs/samples/suncode.*`
- [x] 9.8 同步 design/技术文档命名（`NoBackground`、`frameStyle`）与 charset4cj 状态，更新 README 测试计数与混合分段 spec 表述

## 10. sunCode 辐射状修正（2026-12-19）

- [x] 10.1 将 `QrLayout.Circular` / `QrStyle.sunCode()` 改为辐射状太阳码布局：圆形画布/裁剪、72 条径向射线（长短交替约 1:0.62）映射标准 QR 非定位区位序列、3 个圆形牛眼（0.8:1.2:1:1.2:0.8，左上/右上/左下）+ 右下辅助定位点、中心 Logo 留白区
- [x] 10.2 更新 `QrRender_test` sunCode 用例：径向分组/圆形裁剪、牛眼三环带像素采样、辅助定位点、`0.82R` 圆周（超出方形矩阵外接范围）深色射线采样、Logo 扩大内半径与定位点稳定、Model 2/Micro/rMQR 适配
- [x] 10.3 同步 spec/design/需求/技术文档/README 对辐射状太阳码的描述与「非标准扫码器可识别」边界，重生成 `docs/samples/suncode.*`
