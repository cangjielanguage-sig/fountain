# Design: fix-f-qwensvg-review-findings

## Context

`docs/review/2026-12-19/f_qwensvg.md` 给出 3 严重 + 14 一般缺陷（编号 #N 与报告一致）。本变更逐项修复这 17 条，并保持既有公开 API 与四类代码视图的已有行为（除非法输入改为契约异常、增加资源上限外）。行为契约见 `specs/` 下四份 delta；动机与范围见 `proposal.md`。

## Goals / Non-Goals

**Goals**

1. 消除 3 个严重风险：音频/builder 无界尺寸、`@keyframes` 解析内存放大、笔顺指引 XML 注入/非良构。
2. 修复 14 个一般缺陷：解析/序列化边界与错误分类、CSS 动画语义与边界、视图缓存竞态、`sample()` 共享状态、文档示例与中英同步。
3. 抽出 `AudioCodeBuilder` 与 `CodeAudio.encode` 的共享 q9 量化/增益规则，消除重复实现漂移。
4. 每条修复先写失败用例（Red）再实现（Green），全量回归保持通过；不改 `f_svg` / `f_base`、不引入依赖。

**Non-Goals**

- 不修复报告中的 16 条轻微项（#7–#11、#21–#24、#27–#33）。
- 不实施 7 项优化可行性方案与 10 条待验证假设（无性能基线数据，不写入 tasks）。
- 不改变公开 API 的既有名称/签名与正常输入输出语义；不新增 `Image`/`Video` 等生成能力。

## Decisions

### D1（#1）音频尺寸上限集中定义

在 `QwenSvgUtil.cj` 或新内部文件定义统一常量：`MAX_AUDIO_SAMPLE_RATE = 192000`、`MAX_AUDIO_WINDOW_N = 2048`、`MAX_AUDIO_SAMPLES = 8_000_000`（约 64 MiB Float64 缓冲量级）。校验落点：

- `CodeAudioParser.parseSingleAudio`：采样率 `1..192000`、`windowN 1..2048`、`declaredSamples 0..MAX_AUDIO_SAMPLES`；每帧 `at` 派生 `hopIndex` 后校验 `1 <= hopIndex` 且帧终点 `((hopIndex + 1) * windowN) <= MAX_AUDIO_SAMPLES + 2 * windowN`（用除法形式避免乘法溢出）；超限抛 `InvalidAudio`。`declaredSamples > MAX_AUDIO_SAMPLES` 同样 `InvalidAudio`。
- `AudioCodeBuilder.init` 校验 `samples <= MAX_AUDIO_SAMPLES`、`windowN <= 2048`、`sampleRate <= 192000`；`addTone`/`addChord`/`addBandNoise` 校验事件终点换算采样数 `ceil(end·fs) <= MAX_AUDIO_SAMPLES` 与 `at` 在安全范围，超限抛 `InvalidArgument`。
- `CodeAudio.encode` 入口校验 `samples.size <= MAX_AUDIO_SAMPLES`、`sampleRate`/`windowN` 上限；超限抛 `InvalidArgument`。
- `decodeCodeAudio` / `encodeWavBytes` 在分配前复核 `n` 与 `length` 上限（防御内部构造），超限抛 `InvalidArgument`。

上限写入 `docs/Qwen-SVG技术文档.md` §6.3/§8 与模块 README 限制段。

### D2（#2）`<band index>` 与解码频带区间

`CodeAudioParser` 对显式 `index`/`band` 与省略时的 `autoIndex` 统一校验 `0..10`，其他值抛 `InvalidAudio`。`bandRange` 对输入 `index` 做 `clamp(index, 0, 10)` 防御性裁剪并保证 `low/high` 在 `[0, N]`，避免 `Int64` 溢出与算术异常；正常路径由解析器保证合法。

### D3（#3/#4）数值解析与序列化无损

- `qwenParseInt` 增加溢出保护（`value > (Int64.Max - digit) / 10` 返回 `None`，负号与 `Int64.MIN` 单独处理），不抛 `OverflowException`；新增 `qwenParseUInt64` 支持 `0..UInt64.MAX`。
- 音频序列化新增 `qwenFormatPreciseNumber(value)`：`formatSvgNumber` 可表示 `value`（含 `|value| >= 1e-6`、整数）时沿用原输出；`0 < |value| < 1e-6` 时使用 `value.toString()`（科学计数法，`qwenParseFloat` 可解析）。仅用于音频属性（`peakThreshold`、`at`、`gainOffsetDb`、包络时间/dB），避免影响 SVG 其他序列化。
- `noiseSeed` 序列化用 `audio.noiseSeed().toString()`（无符号十进制），解析用 `qwenParseUInt64`；超范围抛 `InvalidAudio`。
- 所有数值解析失败（溢出/非数）由调用边界转为 `InvalidAudio` 或 `InvalidArgument`，不泄漏算术异常。

### D4（#5）帧地址边界

`at` 解析后计算 `hopIndex = Int64(round(at * fs / N))` 前先限制 `at` 为有限且不超过由 `MAX_AUDIO_SAMPLES`、`fs`、`N` 推导的安全上界（如 `at <= (MAX_AUDIO_SAMPLES / fs) + N / fs`），`hopIndex >= 1`；`inferredSamples` 用除法/检查后的加法计算，不越过 `MAX_AUDIO_SAMPLES`。`AudioCodeBuilder` 的 `resolvedSamples` 与 `CodeAudio.encode` 同样避免乘法溢出（使用 `Int64` 检查或浮点上界预判）。

### D5（#6）共享 q9 量化与分组增益

在 `CodeAudioDct.cj` 抽取内部共享函数：

- `audioGroupGainDb(groupMax: Float64): Float64`（`<= 1e-12` 返回 0，否则 `ceil(20·log10)`）；
- `audioFrameGainDb(frameMax: Float64): Float64` 与 `audioFrameOffsetDb(frameMax, groupGainDb)`（保证 `<= 0`）；
- `audioQuantizeFrame(coeffs: Array<Float64>, frameMax: Float64, maxBins: Int64): ArrayList<AudioBin>`（统一以 `frameMax` 为分母、`round(9·sqrt(|a|/frameMax))`、`maxBins` 选峰按幅度降序、输出按 bin 升序）；
- `MAX_BINS` 语义：`0` 不截断。

`AudioCodeBuilder.build` 与 `encodeCodeAudio` 都调用这些函数；builder 分组大小固定 16，encode 使用 `options.groupSize`。移除 `AudioCodeBuilder` 内 `quantizeBuilderFrame` 的独立实现与 `CodeAudioDct.FrameCoefficientEntry` 的写入未读字段依赖（#7 轻微项顺带涉及处仅做必要清理，不扩大范围）。测试用相同系数数组直接断言两条路径输出一致（同一 helper 入口 + 公开 frames 对照）。

### D6（#12）`@keyframes` 解析内存与排序上限

- `parseKeyframesBody` 每块只解析一次声明 `HashMap`，同一块内多个偏移的 `CssKeyframeStop` 共享该只读声明表（内部不再修改；`CssKeyframeStop.declarations` 仅内存一份）。为兼容公开类型，继续保留 `CssKeyframeStop` 当前字段类型，后续如要深拷贝只读视图属轻微项 #23，不在本变更内。
- 排序改用 `std.sort.sort`（或稳定归并实现）O(k log k)，保持偏移升序与相同偏移时的输入顺序。
- 解析入口限制：`<style>` 文本总字节 `<= 1_000_000`；单 `@keyframes` 块偏移选择器个数 `<= 1024`；单块声明条数 `<= 256`；超限抛 `InvalidAnimation`。限制值定义内部常量并写入技术文档。
- 测试：大偏移列表（如 1024 个偏移）解析成功且耗时/内存线性合理；1025 个偏移与 1 MiB+ `<style>` 抛 `InvalidAnimation`；多个偏移共享声明（修改测试通过 `valueOf` 核对同一值，且构造过程不再按偏移复制 map 的逻辑由代码审查/性能 sanity 验证）。

### D7（#15/#16/#17/#14/#18）CSS 动画修复

- **#15 单位插值**：新增内部 `parseCssNumericValue(text): ?CssNumericValue{value, unit}`，严格校验完整数字前缀与单位后缀（允许空单位、`px`/`%`/`deg`/`em`/`rem` 等字母或 `%` 后缀；空白 trim）；`interpolateCssValue` 仅当两端均成功且单位相同才线性插值并输出 `format(number)+unit`；否则离散取值；删除恒真条件与 `hasNonNumericText` 误判。
- **#16 简写词法**：时间 token 判定改为「首字节是数字/符号/`.` 且 `qwenParseTimeSeconds` 成功」；纯数字 token 一律按 `parseIterationValue` 处理（不覆盖已读名称）；名称可任意非数字开头的标识符。测试覆盖 `moves`、`spin 2 1s`。
- **#17 属性集合与 warnings**：维护显式支持属性数组（见 delta 要求列表）；`applyCssProperty` 仅应用该集合（数值/离散值已由 `evaluateKeyframes` 计算）；解析/构造期计算并冻结 `warnings`：未知属性（不在支持集合）、未匹配任何元素的选择器、动画引用不存在的规则，经 `CssAnimationSet.addWarningOnce` 去重；`warnings()` 返回副本。`sample()` 不修改 warnings。
- **#14 无限 SMIL**：`CodeVideo` 构造时用一次性 `SvgTimeline(document)` 读取 `animations()`：任一项 `end.isInf()` 或 `begin.isInf()` 时 smil 时长记为 `Inf`；`duration()` 取 CSS 与 SMIL 最大值（任一 `Inf` 即 `Inf`）。CSS `duration` 仍按 `animationSet.totalDuration()`。
- **#18 时间/迭代边界**：解析 `duration`/`delay` 要求有限且 `|v| <= 1e9`，`duration > 0` 时 `>= 1e-9`；`iteration-count` 要求有限 `<= 1_000_000`（或 `infinite`），超限抛 `InvalidAnimation`；`sample(time)` 校验 `0 <= time <= 1e9` 有限，否则 `InvalidArgument`。在 `computeEasedFraction` 中转换前仍做 Float64 范围保护；测试 `sample(1e19)` 与 `iteration-count: 1e300`。

### D8（#19/#20）并发与副作用隔离

- **#19 `QwenSvgDocument`**：新增 `private let viewLock = Mutex()`；`image()`/`video()`/`language()` 的 `if None -> construct -> assign` 包在 `synchronized(this.viewLock)` 内（`std.sync.Mutex` 用法参考 `f_base/src/FutureTask.cj`）；`summary()` 通过 getter 间接受保护。语义保持惰性初始化（首次调用的异常行为不变）。测试用多线程（`spawn`/`Future` 或批量子任务）并发调用新文档的四个入口并校验结果一致、无异常。
- **#20 `CodeVideo`**：移除 `private let timeline` 字段；`init` 用局部 `SvgTimeline(document)` 计算 `smilDuration`（含无限判定）后丢弃；`sample(time)` 每次新建局部 `SvgTimeline(this.document)` 采样，再应用 CSS 动画，局部 `warnings` 丢弃；`animationSet` 在 init 后只读使用（`apply` 不写 warnings）。`warnings()` 返回 init 冻结的 CSS 告警副本。测试重复采样畸形 SMIL 文档，`warnings()` 不变、多次结果一致；并发采样基本用例（多线程调用无异常/结果相同）。

### D9（#13）笔顺指引 XML 转义

在 `CodeLanguage.strokeGuideSvg` 中通过内部 `qwenEscapeXmlAttr(text)`（替换顺序 `&`→`&amp;`、`<`→`&lt;`、`>`→`&gt;`、`"`→`&quot;`、`'`→`&apos;`）转义 `d`（`stroke.path`）以及可能的其他字符串属性；同时把 `StringBuilder` 拼接保持链式结构避免插值串（#9 轻微项顺带不改变语义）。测试含引号/`<`/`&` 的路径：输出不含未转义 `" />`、`QwenSvgDocument.parse` 包裹后 `d` 还原相等。

### D10（#25/#26）README 同步

- `README.md` 的 `renderFramePng` 示例改为 `scene.video().renderFramePng(0.4, options: SvgRenderOptions(width: 400, height: 300))`（或默认选项），并说明需 `import fountain::f_svg.SvgRenderOptions`。
- `README_en.md` 按中文版补齐统一解析/摘要、CodeImage、CodeVideo、CodeLanguage、CodeAudio 解码/编码、AudioCodeBuilder 各小节示例，保持能力表与版本一致。

## Risks / Trade-offs

- **[资源上限误拒合法大音频]** → 常量取官方示例（73,168 采样 / N=512）百倍以上的余量，并在技术文档列出明确数值；将来需要更大规模时再评审上调或配置化。
- **[`CssKeyframeStop.declarations` 多偏移共享可变 map]** → 内部不再修改；公开返回值可被调用方修改会影响同块兄弟（轻微项 #23 不在本变更），在 `CssKeyframeStop` 注释/技术文档注明只读；本变更测试不改公开返回值。
- **[`QwenSvgDocument` 惰性缓存加锁可能与 `f_svg` 内部回调互锁]** → 构造视图仅访问自有文档且不回调用户代码；锁只覆盖缓存检查与赋值，持锁时间短；测试并发访问验证无死锁。
- **[`CodeVideo.sample` 每次重建 `SvgTimeline` 增加耗时]** → 换取无共享可变状态与并发安全；性能影响无基线数据，不写成优化结论，列入现有待验证假设。
- **[数值格式化改为科学计数法可能影响已有序列化文本断言]** → 只在 `0 < |v| < 1e-6` 时改用 `toString()`，常规值仍走 `formatSvgNumber`；既有测试（普通值）不受影响，新增极小值往返测试覆盖。
- **[#17 支持属性列表选择可能仍少于使用者预期]** → 以明确文档列表为契约，未支持属性进入 warnings；后续扩展列表只需改常量与测试。

## Migration Plan

纯修复与测试增强，无迁移；不修改既有公开 API 签名。发布时随 `f_qwensvg` 版本一起交付；文档中的上限与属性列表为调用方可见的边界说明。

## Open Questions

无。若实现阶段 `std.sort` 稳定排序重载不可用，改用自写 O(k log k) 归并（保持相同偏移输入顺序），不改变设计契约。
