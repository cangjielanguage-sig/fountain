# fix-f-qwensvg-review-findings

## Why

`docs/review/2026-12-19/f_qwensvg.md` 对 `f_qwensvg` 完成全量审查（52/52 文件），报告 **3 条严重 + 14 条一般** 缺陷：不可信 `<audio>` 长度/窗长与 builder 尺寸参数无上界可致 OOM（#1）；CSS `@keyframes` 解析逐偏移克隆声明 map 造成 O(L²) 内存放大（#12）；`strokeGuideSvg` 未转义路径数据可输出非法/可注入 SVG（#13）；以及一批解析边界、CSS 动画语义、并发共享状态与 README/文档一致性问题。需要按审查结果形成一份修复变更，把严重与一般项逐项修复并补齐回归测试。

## What Changes

按审查报告编号逐项修复（范围 = 审查的**严重 + 一般** 17 项，轻微项、优化可行性与待验证假设不在本变更内）：

**严重（3）**
- #1 对 `<audio>` 的 `sampleRate` / `windowN` / `declaredSamples`、`AudioCodeBuilder` 尺寸/时长与 `CodeAudio.encode` 输入加显式上限；解析、构建、编解码入口超限抛 `InvalidAudio` / `InvalidArgument`，解码分配前复核。
- #12 `@keyframes` 同一块内多个偏移共享块级声明（不按偏移克隆 map）；关键帧排序改为 O(k log k) 稳定排序；限制 `<style>` 长度、单块偏移数、声明数，超限抛 `InvalidAnimation`。
- #13 `CodeLanguage.strokeGuideSvg` 对路径数据等属性值做 XML 属性转义（或经 `f_svg` 序列化），保证输出良构且不可注入。

**一般（14）**
- #2 解析器校验 `<band index>`（含自增）在 `0..10`；`bandRange` 做防御性裁剪，越界抛/不抛算术异常。
- #3 修复 `<audio>` 序列化域不一致：`noiseSeed` 按无符号字符串无损往返；极小正 `peakThreshold` 与极小时间/增益不被格式化为 `0`，保证合法值往返可重解析。
- #4 `qwenParseInt` 累加溢出（含 `Int64.MIN`）返回 `None`，由调用方转成 `QwenSvgException`，不再泄漏 `OverflowException`/`ArithmeticException`。
- #5 解析帧地址校验 `hopIndex >= 1` 与 `at` 上界；`inferredSamples` 乘法溢出保护。
- #6 抽取 `AudioCodeBuilder` 与 `encodeCodeAudio` 共享的 q9 分组增益/帧偏移/量化/选峰规则（统一以 `frameMax` 为分母、共享 epsilon 与 `maxBins` 语义），消除两条路径漂移。
- #14 `CodeVideo.duration()` 检测无限 SMIL 动画并返回正无穷。
- #15 CSS 数值属性插值解析「数值 + 单位」，要求两端单位一致才数值插值并保留单位，不同单位按离散取值；删除恒真判据。
- #16 CSS `animation` 简写按「合法时间语法」判断时间 token（支持以 `s`/`ms` 结尾的动画名）；纯数字不再覆盖已读名称，正确处理迭代次数先于时长。
- #17 明确关键帧属性支持集合：支持的 SVG 表现属性按数值/离散应用，不支持的属性、未匹配选择器、缺失规则写入（去重后的）`warnings`；文档/规格同步该边界。
- #18 为 CSS `time` / `duration` / `iterations` 设置安全上下界（超限抛 `InvalidAnimation`/`InvalidArgument`），消除 `Int64` 转换溢出异常。
- #19 `QwenSvgDocument` 的三类惰性视图缓存加互斥锁（`Mutex`/`synchronized`），保证并发只读访问安全。
- #20 `CodeVideo` 不再跨调用共享带可变 `warnings` 的 `SvgTimeline`：`sample()` 使用一次性时间线，避免告警无界增长与并发写；`duration()` 基于不可变计算结果。
- #25 修正 `README.md` 的 `CodeVideo.renderFramePng` 示例（使用 `SvgRenderOptions` 或默认选项）。
- #26 按中文版补齐 `README_en.md` 快速开始各小节与示例。

**明确不做（不在本变更范围）**：轻微项 #7–#11、#21–#24、#27–#33；7 项优化可行性方案与 10 条待验证假设（无实测数据，不进 tasks）。

## Capabilities

### New Capabilities

无。

### Modified Capabilities

- `code-audio`：音频资源上限、帧地址/频带边界校验、畸形数值属性错误归类、无损序列化往返、builder 与编码器量化规则一致性。
- `code-video`：无限 SMIL 时长、带单位数值插值、`animation` 简写词法、属性支持集合与 warnings、采样时间/迭代边界、采样副作用隔离。
- `code-language`：笔顺指引 SVG 的 XML 属性转义与良构保证。
- `qwensvg-document`：三类视图惰性缓存的并发访问安全。

## Impact

- 主要修改：`f_qwensvg/src/{CodeAudioParser,CodeAudio,CodeAudioDct,AudioCodeBuilder,CodeLanguage,CodeVideo,CssAnimation,CssTransform,QwenSvgDocument,QwenSvgUtil}.cj` 及对应 `*_test.cj`；文档 `README.md`、`README_en.md`、`docs/Qwen-SVG技术文档.md`、`doc/f_qwensvg模块设计.md`。
- 公开 API 兼容性：不删除/不重命名既有公开 API；新增的行为约束是非法输入改为抛 `QwenSvgException`（`InvalidAudio`/`InvalidAnimation`/`InvalidArgument`）并增加资源上限；`CodeVideo` 的 `sample()` 行为语义与结果不变，仅去掉共享可变状态；`QwenSvgDocument` 视图访问结果不变。
- 依赖方向：不修改 `f_svg` / `f_base`；不引入第三方依赖。
- 参考报告：`docs/review/2026-12-19/f_qwensvg.md`（本变更编号与报告 #N 一致）。
- 验收：`openspec validate fix-f-qwensvg-review-findings --strict`；`f_qwensvg` `cjpm build` 与全量 `cjpm test` 通过（新增用例先 Red 后 Green）。
