# code-audio (delta)

## MODIFIED Requirements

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

#### Scenario: maxBins 截断

- **WHEN** 以 `sampleRate = 16000`、`windowN = 16`、`maxBins = 1` 调用 `addChord(frequencies: [250.0, 2750.0], at: 0.0, duration: 0.1)` 并 `build()`
- **THEN** 每帧 `entries()` 的数量不超过 1
- **AND** 对 `maxBins = 0` 构建的同输入结果，至少一帧包含的频点数大于 1（说明截断确实生效而非输入本身只有一个频点）

#### Scenario: 分组增益与帧偏移

- **WHEN** 以 `sampleRate = 16000`、`windowN = 16` 调用 `addTone(frequency: 750.0, at: 0.0, duration: 0.4)`（跨越 16 帧分组边界）并 `build()`
- **THEN** 每一帧的 `baseGainDb()` 为整数（等于其 `ceil` 值）且 `gainOffsetDb <= 0`
- **AND** 同一 16 帧分组内的帧共享相同的 `baseGainDb()`
