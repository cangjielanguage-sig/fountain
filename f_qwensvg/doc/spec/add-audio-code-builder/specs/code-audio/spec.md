# code-audio (delta)

## ADDED Requirements

### Requirement: AudioCodeBuilder 构造与默认值

`f_qwensvg` MUST 提供公开类 `AudioCodeBuilder`，用于不经过 PCM 输入直接构造 `<audio>` 代码。构造参数 MUST 支持默认值：采样率 16000 Hz、`windowN = 512`、`samples = 0`、`maxBins = 32`、峰值限幅开启、阈值 0.98、噪声种子 0。采样率或 `windowN` 非正、`samples` 或 `maxBins` 为负、阈值非正或非有限值 MUST 抛出 `QwenSvgErrorKind.InvalidArgument`。

#### Scenario: 默认参数与空构建

- **WHEN** 使用默认参数创建 `AudioCodeBuilder` 并调用 `build()`
- **THEN** 返回的 `CodeAudio` 采样率 16000、窗长 512、声明采样点数 0、帧数 0、频带数 0

#### Scenario: 非法构造参数被拒绝

- **WHEN** 创建 `AudioCodeBuilder(windowN: 0)`、`AudioCodeBuilder(sampleRate: 0)`、`AudioCodeBuilder(maxBins: -1)` 或 `AudioCodeBuilder(peakThreshold: 0.0)`
- **THEN** 均抛出 `QwenSvgException` 且 `kind == QwenSvgErrorKind.InvalidArgument`

### Requirement: 音调、和弦与频带参数校验

`addTone` / `addChord` 的 `frequency` MUST 为 `(0, sampleRate/2)` 内的有限数，`at` MUST 为不小于 0 的有限数，`duration` MUST 为正有限数，`amplitude` MUST 为正有限数，`gainDb` MUST 为有限数；`addChord` 的 `frequencies` MUST 非空且每项合法。`addBandNoise` 的 `index` MUST 在 `0..10`，`knots` MUST 非空且时间非负、dB 有限，`fromBin` / `toBin` 显式给出时 MUST 在 `[0, windowN]` 且 `fromBin <= toBin`。非法输入 MUST 抛出 `InvalidArgument`。

#### Scenario: 非法音调与和弦参数

- **WHEN** 对 `sampleRate = 16000` 的 builder 调用 `addTone(frequency: 9000.0, at: 0.0, duration: 0.1)`、`addTone(frequency: 440.0, at: -1.0, duration: 0.1)`、`addTone(frequency: 440.0, at: 0.0, duration: 0.0)`、`addTone(frequency: 440.0, at: 0.0, duration: 0.1, amplitude: 0.0)` 或 `addChord(frequencies: Array<Float64>(), at: 0.0, duration: 0.1)`
- **THEN** 均抛出 `QwenSvgException` 且 `kind == InvalidArgument`

#### Scenario: 非法频带参数

- **WHEN** 调用 `addBandNoise(index: 11, knots: [(0.0, -20.0)])`、`addBandNoise(index: 0, knots: Array<(Float64, Float64)>())`、`addBandNoise(index: 0, knots: [(0.0, -20.0)], fromBin: 5, toBin: 2)` 或 `addBandNoise(index: 0, knots: [(-1.0, -20.0)])`
- **THEN** 均抛出 `QwenSvgException` 且 `kind == InvalidArgument`

### Requirement: 解析投影生成音调

`AudioCodeBuilder.addTone(frequency!, at!, duration!, gainDb!, amplitude!)` MUST 把目标正弦信号（绝对时间 `at` 开始、持续 `duration`、线性幅度 `amplitude · 10^(gainDb/20)`、首尾线性淡入淡出不大于 5 ms）按帧直接投影到 C-DCT 基函数 `ψ(r,k)` 得到帧系数，不得要求调用方提供或缓存 PCM 采样数组。系数 MUST 按 q9 公式量化并保留每帧幅度最大的 `maxBins` 个频点（`maxBins == 0` 不截断），每 16 帧一组选择整数增益 `gainDb` 与每帧 `gainOffsetDb <= 0`。

#### Scenario: 单音调落在目标频点

- **WHEN** 使用 `sampleRate = 16000`、`windowN = 16`（频点间隔 500 Hz，`f_k = (k+0.5)·16000/32`），调用 `addTone(frequency: 750.0, at: 0.0, duration: 0.08)`（750 Hz 为频点 1 的中心频率）并 `build()`、`decode(显式关闭峰值限幅)`
- **THEN** 至少一帧的 `entries()` 包含频点 1，且解码波形与 750 Hz 正弦的相关系数绝对值大于 0.85
- **AND** 解码波形 RMS 大于 0.05

#### Scenario: 增益与幅度影响解码电平

- **WHEN** 同一音调分别以 `amplitude: 1.0, gainDb: 0.0` 与 `amplitude: 0.5, gainDb: -6.0` 构建并关闭峰值限幅解码
- **THEN** 后者解码波形的 RMS 显著小于前者（比例小于 0.35 且大于 0.15）

#### Scenario: 重复构建确定

- **WHEN** 同一 builder 连续调用 `build()` 两次并分别 `decode(关闭限幅)`
- **THEN** 两次解码采样数组逐元素相等，且两次 `toSvg()` 文本相同

### Requirement: 和弦叠加

`addChord(frequencies!, at!, duration!, gainDb!, amplitude!)` MUST 等价于对 `frequencies` 中每个频率以相同参数调用 `addTone`；解码结果 MUST 同时包含各频率成分。

#### Scenario: 和弦包含多个频率成分

- **WHEN** 使用 `sampleRate = 16000`、`windowN = 16`，调用 `addChord(frequencies: [250.0, 2750.0], at: 0.0, duration: 0.1)`（250 Hz 与 2750 Hz 分别为频点 0 与 5 的中心频率）
- **THEN** 某些帧同时包含频点 0 与频点 5 的非零系数
- **AND** 解码波形在 250 Hz 与 2750 Hz 处与对应正弦的相关系数绝对值均大于 0.5

### Requirement: 频带噪声与时长推断

`addBandNoise(index!, knots!, fromBin!, toBin!)` MUST 把 `knots` 按时间升序保存为 `<band>` 包络，并保证 `build()` 至少生成覆盖该包络最大时间点的帧（即使该时段没有音调，也 MUST 生成 `bins` 为空的帧），使 `decode()` 的确定性背景噪声在该时段生效。`samples` 为 0 时，`build()` MUST 取以下较大值推断声明采样点数：所有音调终点 `ceil((at + duration)·sampleRate)` 与所有频带包络最大时间 `ceil(maxKnotTime·sampleRate)`；无任何事件时为 0。显式 `samples > 0` MUST 优先于推断值。

#### Scenario: 仅频带噪声

- **WHEN** 以 `sampleRate = 16000`、`windowN = 16` 创建 builder，调用 `addBandNoise(index: 0, knots: [(0.0, -20.0), (0.04, -20.0)])` 并 `build()`
- **THEN** `declaredSamples()` 为 640，`frameCount()` 大于 0，`bandCount()` 为 1
- **AND** `decode()` 返回 640 个采样且不全为 0；同一 builder 两次构建的解码结果逐元素相等

#### Scenario: 频带边界与显式 samples

- **WHEN** 调用 `addBandNoise(index: 3, knots: [(0.0, -30.0), (0.02, -30.0)], fromBin: 2, toBin: 5)`
- **THEN** `toSvg()` 生成的 `<band>` 保留 `from="2"` 与 `to="5"`，重新解析后仍保留该频带与两个结点
- **WHEN** 使用 `samples: 1000` 显式创建并 `build()`
- **THEN** `declaredSamples()` 为 1000 而不使用推断值

### Requirement: `<audio>` 序列化往返

`AudioCodeBuilder.toSvg()` MUST 返回与 `build().toSvg()` 相同的 `<audio>` 片段；该片段 MUST 包含采样率、声明采样点数、窗长、`data-profile="q9"`、`gainDb`、`<cosine>` 帧与 `<band>` 包络，并可经包裹 `<svg>` 后的 `QwenSvgDocument.parse` 重新解析为采样率、窗长、声明长度、帧数、频带数一致的 `CodeAudio`。

#### Scenario: 音调与噪声一起往返

- **WHEN** builder 同时包含 `addTone(frequency: 750.0, at: 0.0, duration: 0.05)` 与 `addBandNoise(index: 0, knots: [(0.0, -30.0), (0.08, -30.0)])` 并调用 `toSvg()`
- **THEN** 重新解析对象的采样率、窗长、声明采样点数（1280）、帧数与频带数与 `build()` 结果一致
