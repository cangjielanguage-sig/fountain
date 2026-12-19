# add-audio-code-builder

## Why

现有 `CodeAudio` 只能从 PCM 采样通过 `CodeAudio.encode(samples)` 间接生成 `<audio>` 代码；对于提示音、和弦、电子配乐、音效与频带噪声等合成声音，不需要也不应先构造一段音频再编码。`<audio>` 本质上是帧级余弦系数与频带包络的参数化代码，应支持直接从频率、时间与增益等计算参数生成。

新增 `AudioCodeBuilder` 直接面向解析信号做逐帧 MDCT 投影、q9 量化与频带噪声描述，产出可被 `CodeAudio.parse()` 重新解析、可 `decode()` 的 `<audio>` 代码，为纯计算生成演示视频音频提供公开 API。

## What Changes

- 新增公开类 `AudioCodeBuilder`（`fountain::f_qwensvg`）：
  - `init(sampleRate!: Int64 = 16000, windowN!: Int64 = 512, samples!: Int64 = 0, maxBins!: Int64 = 32, peakLimit!: Bool = true, peakThreshold!: Float64 = 0.98, noiseSeed!: UInt64 = 0)`；
  - `addTone(frequency!: Float64, at!: Float64, duration!: Float64, gainDb!: Float64 = 0.0, amplitude!: Float64 = 1.0): AudioCodeBuilder`；
  - `addChord(frequencies!: Array<Float64>, at!: Float64, duration!: Float64, gainDb!: Float64 = 0.0, amplitude!: Float64 = 1.0): AudioCodeBuilder`；
  - `addBandNoise(index!: Int64, knots!: Array<(Float64, Float64)>, fromBin!: ?Int64 = None, toBin!: ?Int64 = None): AudioCodeBuilder`；
  - `build(): CodeAudio` 与 `toSvg(): String`。
- 实现细节：目标解析信号按帧直接投影到 C-DCT 基函数，不创建 PCM 缓冲也不读取音频输入；逐帧做 q9 量化与 `maxBins` 截断、16 帧一组增益分组；音调带 5 ms 线性淡入淡出；频带噪声通过 `<band>` 包络与确定性噪声实现；采样点数缺省时由最大事件终点推断。
- 更新 `f_qwensvg/docs/Qwen-SVG技术文档.md`、`README.md` / `README_en.md`、`doc/f_qwensvg模块设计.md`，补 `AudioCodeBuilder` 用法与限制说明。
- 新增 OpenSpec 变更产物与 `f_qwensvg/doc/spec/add-audio-code-builder/` 副本。

不修改既有 `CodeAudio.encode` / `decode` / `parse` 行为；不引入第三方依赖；不修改 `f_svg` / `f_base` 公开 API。

## Capabilities

### New Capabilities

无。

### Modified Capabilities

- `code-audio`：新增 `AudioCodeBuilder` 纯计算生成 `<audio>` 代码的行为契约（构造参数校验、解析投影音调/和弦、增益与 q9 量化、频带噪声、构建与序列化）。

## Impact

- 新增 `f_qwensvg/src/AudioCodeBuilder.cj` 与 `AudioCodeBuilder_test.cj`。
- 更新文档（技术文档、模块 README 中英、模块设计）。
- 兼容性：纯新增公开 API，不改变既有调用方。
- 验收：`f_qwensvg` `cjpm build` 与全量 `cjpm test` 通过；`openspec validate add-audio-code-builder --strict` 通过。
