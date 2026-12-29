# Verification: fix-f-qwensvg-review-findings

校验日期：2026-12-19。对照 `docs/review/2026-12-19/f_qwensvg.md` 的严重 + 一般 17 项（#1–#6、#12–#20、#25–#26）核验实现、测试与文档。

## 1. Completeness（完整性）

- **Task Completion**：`tasks.md` 全部勾选完成（含 TDD、文档、回归与收尾任务）。
- **覆盖映射（报告编号 → 测试 → 实现）**：

| 报告编号 | 测试落点 | 实现落点 |
|---|---|---|
| #1 音频尺寸上限 | `CodeAudioHardening_test.audioSizeLimits` | `QwenSvgUtil.cj` 上限常量；`CodeAudioParser`/`AudioCodeBuilder`/`CodeAudioDct` 入口校验 |
| #2 `<band index>` 0..10 | `CodeAudioHardening_test.bandIndexValidation` | `CodeAudioParser.parseSingleAudio`；`CodeAudioDct.bandRange` 防御裁剪 |
| #3 无损序列化往返 | `CodeAudioHardening_test.preciseSerializationRoundTrip` | `qwenParseUInt64`/`qwenFormatPreciseNumber`/`audioToSvg` |
| #4 整数溢出错误归类 | `CodeAudioHardening_test.malformedNumbersClassification` | `qwenParseInt` 溢出保护（含 `Int64.MIN`） |
| #5 帧地址边界 | `CodeAudioHardening_test.frameAddressBounds` | `parseSingleAudio` 的 `hopIndex >= 1`/`at` 上界；`CodeAudio.inferredSamples` 溢出保护 |
| #6 共享 q9 规则 | `CodeAudioHardening_test.sharedQuantizationRules` | `CodeAudioDct.cj` 新增 `audioGroupGainDb`/`audioFrameGainDb`/`audioFrameOffsetDb`/`audioQuantizeFrame`，builder 与 encode 共用 |
| #12 `@keyframes` 内存/排序/上限 | `CssVideoReview_test.keyframesParserLimits` | `CssAnimation.parseKeyframesBody` 共享声明 map、稳定归并排序、style/偏移/声明上限 |
| #13 `strokeGuideSvg` XML 安全 | `CodeLanguageReview_test.strokeGuideEscapesXml` | `QwenSvgUtil.qwenEscapeXmlAttr`；`CodeLanguage.strokeGuideSvg` 转义 |
| #14 无限 SMIL 时长 | `CssVideoReview_test.infiniteSmilDuration` | `CodeVideo` 构造期检查 `animations()` 的 `begin/end` 推 `smilDuration` |
| #15 带单位数值插值 | `CssVideoReview_test.numericInterpolationUnits` | `parseCssNumericValue` + 同单位线性插值/保留单位/异单位离散 |
| #16 简写词法边界 | `CssVideoReview_test.animationShorthandLexing` | `parseAnimationShorthand` 按数字/时间语法分类，纯数字作迭代次数 |
| #17 属性支持集合与 warnings | `CssVideoReview_test.keyframePropertiesAndWarnings` | `SUPPORTED_CSS_ANIMATED_PROPERTIES`、`applyCssProperty`、`collectDocumentWarnings` 去重冻结 |
| #18 采样/迭代/时长边界 | `CssVideoReview_test.sampleAndIterationBounds` | `validateCssDuration`/`validateCssDelay`/`parseIterationValue`/`CodeVideo.sample` 边界校验 |
| #19 视图缓存并发安全 | `QwenSvgDocumentConcurrency_test.concurrentFirstViewAccess` | `QwenSvgDocument` `Mutex` + `synchronized` 保护三个惰性缓存 |
| #20 采样隔离 | `CssVideoReview_test.repeatedAndConcurrentSampling` | `CodeVideo` 移除共享 `timeline`，`sample()` 每次新建 `SvgTimeline`，warnings 构造期冻结 |
| #25 README `renderFramePng` 示例 | 文档核对 | `README.md` 使用 `SvgRenderOptions` |
| #26 `README_en.md` 同步 | 文档核对 | 按中文版补齐 7 个快速开始小节与示例 |

- **TDD 证据**：
  - Red：加入 4 个新测试文件后对未修改实现运行 `cjpm test`：`TOTAL 80 / PASSED 68 / ERROR 4 / FAILED 8`，12 个行为用例失败（`audioSizeLimits`、`bandIndexValidation`、`malformedNumbersClassification`、`frameAddressBounds`、`preciseSerializationRoundTrip`、`strokeGuideEscapesXml`、`keyframesParserLimits`、`animationShorthandLexing`、`keyframePropertiesAndWarnings`、`numericInterpolationUnits`、`infiniteSmilDuration`、`sampleAndIterationBounds`）。
  - Green：实现后 `cjpm build` 成功；`cjpm test`：`TOTAL 81 / PASSED 81 / SKIPPED 0 / ERROR 0 / FAILED 0`；`f_qwensvg/src` 编译 warning 0。
  - 说明：#6 为内部重复逻辑重构，旧双份实现对外无稳定可复现的断言差异，测试 `sharedQuantizationRules` 在重构后加入并覆盖共享 helper 行为；#19 并发竞态在基线压力下未稳定复现（用例保留为回归），加锁后通过多线程压力测试 #20 等为重构/防御性用例，基线即通过。

## 2. Correctness（正确性）

- 音频上限与边界：解析/构造/编码超限均按契约抛 `InvalidAudio` / `InvalidArgument`；`<band index>` 显式与自增均限制 0..10；`at` 的 `hopIndex >= 1` 与上界生效；溢出整数属性转 `InvalidAudio`；`UInt64.Max` seed、`1e-7` 阈值、极小 `gainOffsetDb`、包络 `1e-7` 时间往返一致。
- CSS/动画：超限 `@keyframes`、语法与单位插值、简写词法、属性白名单与 warnings、采样/迭代/时长边界、无限 SMIL 时长、重复/并发采样均通过新增断言；既有 64 个用例无回归（仅更新 `groupGainInheritance` 的 `at="0s"` 夹具为合法 `0.032s` 以符合 #5 新边界）。
- 文档：`README.md` 示例签名与 `CodeVideo.cj`/`SvgRenderOptions` 一致；`README_en.md` 与中文版小节对应；技术文档 §4.2/§6.3/§6.4 与模块设计 §5.1 记录上限、属性集合与序列化规则。
- **CRITICAL：0；WARNING：0**

## 3. Coherence（一致性）

- 规格增量与实现/测试一一对应，未引入公开 API 破坏性变更；`AudioCodeBuilder`/`CodeAudio.encode` 合并到唯一量化实现；`f_svg` 未修改；未触碰历史归档副本。
- 文件格式：新增/修改 `.cj`/`.md` 均为 LF，`.cj` 保留 Apache-2.0 头；未提交日志或过程目录。
- 范围：仅处理报告 #1–#6、#12–#20、#25–#26；轻微项 #7–#11、#21–#24、#27–#33 与优化/待验证假设未纳入。

## 4. 发现项

- CRITICAL：0
- WARNING：0
- SUGGESTION：0
