# Tasks: fix-f-qwensvg-review-findings

> 编号与 `docs/review/2026-12-19/f_qwensvg.md` 的发现编号一致。每项先写失败用例（Red）再实现（Green）；轻微项（#7–#11、#21–#24、#27–#33）、优化可行性与待验证假设不在本任务内。

## 1. 规划产物与基线

- [x] 1.1 产出 `openspec/changes/fix-f-qwensvg-review-findings/` 四件套并同步副本到 `f_qwensvg/doc/spec/fix-f-qwensvg-review-findings/`；验证：`openspec validate fix-f-qwensvg-review-findings --strict` 通过（无 warning）。

## 2. 音频尺寸上限与解析边界（#1、#2、#3、#4、#5）

- [x] 2.1 先写失败用例：`CodeAudioLimits_test.cj`（或按现有测试文件扩展）覆盖 #1（`data-samples`/`data-n`/`data-sr` 超限抛 `InvalidAudio`；`AudioCodeBuilder` 的 `windowN`/`samples`/`addTone` 时长超限抛 `InvalidArgument`；`CodeAudio.encode` 超限样本抛 `InvalidArgument`）、#2（`band index` 11、第 12 个自增 band、合法 0..10 解码无算术异常）、#3（`UInt64.MAX` seed、`peakThreshold=1e-7`、极小 `at`/负 `gainOffsetDb` 往返）、#4（超长整数字符串抛 `InvalidAudio` 非 `OverflowException`）、#5（`at="0s"`/`at` 过大抛 `InvalidAudio`、`inferredSamples` 安全）；验证：新增用例在未改动实现上 Red，其余旧用例仍通过。
- [x] 2.2 实现 #1：定义 `MAX_AUDIO_SAMPLE_RATE=192000`、`MAX_AUDIO_WINDOW_N=2048`、`MAX_AUDIO_SAMPLES=8_000_000` 常量；在 `CodeAudioParser.parseSingleAudio`、`AudioCodeBuilder.init/addTone/addChord/addBandNoise`、`CodeAudio.encode`、`decodeCodeAudio`/`encodeWavBytes` 增加上限校验与溢出安全判断；验证：2.1 中 #1 用例转绿。
- [x] 2.3 实现 #2：解析器校验显式/自增 `<band index>` 在 `0..10` 并抛 `InvalidAudio`；`bandRange` 对索引与区间做防御性裁剪；验证：2.1 中 #2 用例转绿。
- [x] 2.4 实现 #3/#4：`qwenParseInt` 溢出保护（含 `Int64.MIN`）、新增 `qwenParseUInt64`、新增 `qwenFormatPreciseNumber` 并用于音频序列化的 `peakThreshold`/`at`/`gainOffsetDb`/包络时间与 dB、`noiseSeed` 无符号序列化/解析；验证：2.1 中 #3/#4 用例转绿。
- [x] 2.5 实现 #5：解析时校验 `hopIndex >= 1` 与 `at` 安全上界；`inferredSamples` 与 builder `resolvedSamples` 做溢出/上限保护；验证：2.1 中 #5 用例转绿。
- [x] 2.6 同步 `docs/Qwen-SVG技术文档.md` 的 §6.3/§6.4/§6.8 限制与数值往返说明；验证：文档列出的上限/字段与源码常量/行为一致。

## 3. 构造器与编码器共享量化规则（#6）

- [x] 3.1 先写失败用例：对同一组帧系数/帧最大值（含跨 16 帧分组边界）分别经 `AudioCodeBuilder` 与 `CodeAudio.encode` 路径（或共享内部量化入口）量化，断言 `entries()`（频点、q 值）、`baseGainDb`、`gainOffsetDb` 逐项一致且 `gainOffsetDb <= 0`；验证：新用例在旧的双份实现上 Red（至少一项差异断言失败）。
- [x] 3.2 在 `CodeAudioDct.cj` 抽取共享 `audioGroupGainDb`/`audioFrameGainDb`/`audioFrameOffsetDb`/`audioQuantizeFrame`（统一以 `frameMax` 为分母、统一 `maxBins` 选峰与 epsilon）；`AudioCodeBuilder.build` 与 `encodeCodeAudio` 均改调共享函数（builder 分组 16，encode 取 `options.groupSize`）；验证：3.1 用例与既有音频测试全绿，旧重复实现删除。

## 4. 笔顺指引 XML 转义（#13）

- [x] 4.1 先写失败用例：字形 `median` 路径 `d` 含 `"`、`<`、`>`、`&` 时 `strokeGuideSvg` 输出转义且 `QwenSvgDocument.parse` 包裹后重新解析 `d` 与原值相等；验证：旧实现 Red（输出未转义/解析失败）。
- [x] 4.2 实现内部 `qwenEscapeXmlAttr`（`& < > " '`）并在 `CodeLanguage.strokeGuideSvg` 对 `d` 与其他字符串属性转义；验证：4.1 用例与既有 `CodeLanguage_test` 全绿。

## 5. CSS 解析上限、简写词法、属性支持与告警（#12、#16、#17）

- [x] 5.1 先写失败用例：多偏移 `@keyframes` 共享块级声明、单块偏移数 >1024/声明数 >256/`<style>` >1_000_000 字节抛 `InvalidAnimation`、排序保持稳定；动画名 `moves`、简写 `spin 2 1s` 正确解析；支持属性（如 `font-size`）按离散应用，未支持属性/未匹配选择器/缺失规则写入 `warnings` 且重复 `sample()` 不增长；验证：旧实现 Red。
- [x] 5.2 实现 #12：`parseKeyframesBody` 每块只构建一份声明 `HashMap` 并由同块所有偏移共享（内部只读）；`<style>` 长度、单块偏移数、声明数上限校验；偏移排序改为 O(k log k) 稳定排序（优先 `std.sort`，否则内部归并）；验证：5.1 中 #12 用例转绿。
- [x] 5.3 实现 #16：`animation` 简写 token 按「数字/符号/`.` 开头且时间解析成功」判时间；纯数字按 `iteration-count` 处理且不覆盖名称；验证：`moves`、`spin 2 1s` 用例转绿。
- [x] 5.4 实现 #17：定义支持表现属性数组，`applyCssProperty` 仅应用支持集合；解析/构造期收集并冻结去重 warnings（未支持属性、未匹配选择器、缺失规则），`warnings()` 返回副本且 `sample()` 不追加；验证：5.1 中 #17 用例转绿，既有告警用例不回归。

## 6. CSS 数值单位、时间边界、无限 SMIL 与采样隔离（#14、#15、#18、#20）

- [x] 6.1 先写失败用例：`stroke-width: 2px`→`4px` 中段为 `3px`、`2em`→`4px` 按离散；仅无限 SMIL 的 `duration().isInf()`；`sample(1e19)` 抛 `InvalidArgument`、`iteration-count: 1e300` 解析抛 `InvalidAnimation`；含畸形 SMIL 的文档重复/并发 `sample` 结果一致且 `warnings()` 不增长；验证：旧实现 Red。
- [x] 6.2 实现 #15：内部 `parseCssNumericValue`（完整数值+单位），同单位线性插值并保留单位、否则离散；删除恒真判断与 `hasNonNumericText` 误判；验证：单位用例转绿。
- [x] 6.3 实现 #14/#18/#20：解析期限制 `duration`/`delay`（`|v| <= 1e9`、正时长 `>= 1e-9`）与 `iteration-count <= 1_000_000`（`infinite` 除外），`sample` 限制 `0 <= time <= 1e9`；`CodeVideo` 构造时计算 `smilDuration`（任何 `animations()` 项 `end/begin` 为 Inf 即 Inf），移除共享 `timeline` 字段，`sample()` 每次用局部 `SvgTimeline`，`warnings()` 冻结；验证：6.1 相关用例转绿。
- [x] 6.4 同步 `docs/Qwen-SVG技术文档.md` 与 `doc/f_qwensvg模块设计.md` 的 CSS 支持属性/边界说明；验证：文档中的属性集合/数值限制与源码常量一致。

## 7. 视图缓存并发安全（#19）

- [x] 7.1 先写并发用例：多线程（或大量并发任务）同时首次调用同一 `QwenSvgDocument` 的 `image()`/`video()`/`language()`/`summary()`，断言全部成功、结果一致、无异常；验证：基线先跑并记录结果（若竞态未稳定复现，保留压力用例作为回归并在验证记录说明）。
- [x] 7.2 为 `QwenSvgDocument` 三个惰性视图缓存加 `Mutex` + `synchronized` 保护（锁只覆盖检查/构造/赋值），`summary()` 保持经 getter 访问；验证：7.1 用例及既有 `QwenSvgDocument_test` 全绿。

## 8. README 示例与中英同步（#25、#26）

- [x] 8.1 修正 `f_qwensvg/README.md` 的 `renderFramePng` 示例为 `renderFramePng(0.4, options: SvgRenderOptions(width: 400, height: 300))`（或默认选项），补齐所需 import；验证：示例签名与 `CodeVideo.cj:91` 及 `f_svg` 的 `SvgRenderOptions` 一致。
- [x] 8.2 按中文版补齐 `f_qwensvg/README_en.md` 的统一解析/摘要、CodeImage、CodeVideo、CodeLanguage、CodeAudio 解码/编码、AudioCodeBuilder 快速开始小节与示例；验证：中英文各 `###` 小节一一对应，示例中标识符均可在 `src/` 找到公开声明。

## 9. 全量验证与收尾

- [x] 9.1 WSL 运行 `cjpm build` 与全量 `cjpm test`（含全部新增用例）；验证：构建成功、`f_qwensvg/src` 无 warning、测试全绿。
- [x] 9.2 运行 `openspec validate --specs --strict`、`openspec validate fix-f-qwensvg-review-findings --strict` 与三对齐检查，写 `verification.md`（记录每项 Red→Green 与回归证据）；验证：CRITICAL/WARNING 清零。
- [x] 9.3 提交变更并按 `fountain-fix`/OpenSpec 流程归档（归档后用最终版覆盖 `f_qwensvg/doc/spec/fix-f-qwensvg-review-findings/`），并把修复记录回填到审查报告/方案；验证：`openspec validate --archived --strict` 通过、`git status` 干净。
- [x] 9.4 确认 `f_svg` 未修改（`git diff -- f_svg` 为空）并复跑上一轮 `f_svg` 回归结论或按需运行；验证：依赖编译通过且无 `f_svg` 改动。
