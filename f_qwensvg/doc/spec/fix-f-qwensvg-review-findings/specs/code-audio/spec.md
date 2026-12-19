# code-audio (delta)

## ADDED Requirements

### Requirement: 音频尺寸上限

`f_qwensvg` MUST 对音频规模设置显式上限：`sampleRate <= 192000`、`windowN <= 2048`、声明/推断/编码采样数 `<= 8_000_000`。`<audio>` 解析、`AudioCodeBuilder` 构造与添加事件（含 `at + duration` / 包络末点）、`CodeAudio.encode` 入参、`decode()` 分配前 MUST 校验上限；超限时解析抛 `InvalidAudio`，构造/编码/解码参数超限抛 `InvalidArgument`。`windowN`/采样率非正等既有校验保持 `InvalidAudio`（解析）或 `InvalidArgument`（构造）。

#### Scenario: 解析超限音频

- **WHEN** 文档含 `<audio data-samples="8000001">`、`<audio data-n="2049">` 或 `<audio data-sr="192001">`
- **THEN** 解析均抛出 `QwenSvgException` 且 `kind == InvalidAudio`

#### Scenario: 构造与编码超限

- **WHEN** `AudioCodeBuilder(windowN: 2049)`、`AudioCodeBuilder(samples: 8000001)`、`addTone(frequency: 440.0, at: 0.0, duration: 501.0)`（16 kHz 下超过 8,000,000 采样）或向 `CodeAudio.encode` 传入超过 8,000,000 个采样
- **THEN** 均抛出 `QwenSvgException` 且 `kind == InvalidArgument`

### Requirement: 帧地址与频带边界

`<cosine>` 的 `at` MUST 落在能产生 `hopIndex >= 1` 且其 2N 窗覆盖终点不超过采样数上限的范围内，否则抛出 `InvalidAudio`；`<band>` 的显式 `index` 与省略 `index` 时的自增序号 MUST 在 `0..10` 内，否则抛出 `InvalidAudio`。解码的频带区间计算 MUST 对已校验的 `0..10` 索引防御性裁剪，不得出现整数溢出或算术异常。

#### Scenario: 非法帧地址

- **WHEN** 文档含 `<audio><cosine at="0s" bins="0:1"/></audio>`（`hopIndex == 0`）或 `at` 极大使 `round(at·fs/N)` 超过安全上限
- **THEN** 解析抛出 `QwenSvgException` 且 `kind == InvalidAudio`

#### Scenario: 非法频带序号

- **WHEN** 文档含 `<band index="11" env="0:-20"/>`，或含 12 个省略 `index` 的 `<band>` 元素
- **THEN** 解析抛出 `QwenSvgException` 且 `kind == InvalidAudio`
- **AND** 合法 `index="0"`..`index="10"` 的频带解码不抛算术异常

### Requirement: 畸形数值属性错误分类

音频属性解析 MUST 对超长整数、负数非法值或不符合目标范围的数值返回 `None` 由边界统一转为 `QwenSvgException(InvalidAudio)`；`Int64` 累加溢出（含 `Int64.MIN`）与后续 `Int32/Int64` 转换溢出 MUST NOT 以 `OverflowException`/`ArithmeticException` 逃逸。`noiseSeed` MUST 支持完整 `UInt64` 范围解析并拒绝超范围值。

#### Scenario: 超长整数与极值

- **WHEN** 文档含 `<cosine at="0.032s" bins="99999999999999999999:1"/>`、`<band index="99999999999999999999" env="0:-20"/>` 或 `data-noise-seed` 为 `18446744073709551616`
- **THEN** 均抛出 `QwenSvgException` 且 `kind == InvalidAudio`（不抛 `OverflowException`/`ArithmeticException`）

#### Scenario: 最大无符号种子

- **WHEN** `data-noise-seed="18446744073709551615"`（`UInt64.MAX`）
- **THEN** 解析成功且 `noiseSeed() == UInt64.Max`，`toSvg()` 输出同值并可再次解析

### Requirement: 无损序列化往返

`<audio>` 序列化 MUST 保持数值域闭环：`noiseSeed` 以无符号十进制输出；正数 `peakThreshold`、帧地址 `at`、`gainOffsetDb`、频带包络时间与 dB 等数值 MUST NOT 被截断为 `0` 后重新解析失败。对任意合法 `CodeAudio`（含 `UInt64` 大种子、`peakThreshold ∈ (0, 1e-6)`、极小负帧偏移与极小正时间），`toSvg()` 后的文本 MUST 能被解析为与原对象等值的配置/帧/频带。

#### Scenario: 大种子与极小阈值往返

- **WHEN** 以 `peakThreshold = 1e-7`、`noiseSeed = UInt64.Max` 构造带帧的 `CodeAudio` 并执行 `toSvg()` → 包裹 `<svg>` → `QwenSvgDocument.parse`
- **THEN** 重新解析得到的 `peakThreshold() == 1e-7`、`noiseSeed() == UInt64.Max`、帧数与 `at` 保持原值

#### Scenario: 极小时间与负偏移不被归零

- **WHEN** 频带包络结点时间为 `1e-7`（正数且小于 `1e-6`）、某合法帧（`hopIndex >= 1`）的 `gainOffsetDb` 为负且绝对值小于 `1e-6`
- **THEN** 序列化文本保留非零值与符号，重新解析后数值在浮点精度内等于原值

### Requirement: 构造与编码共享量化规则

`AudioCodeBuilder` 与 `CodeAudio.encode` MUST 共用同一套 q9 分组增益、帧偏移、量化与 `maxBins` 选峰规则：分组大小为 16（编码器取 `CodeAudioEncodeOptions.groupSize`），组增益为组内最大帧幅度的 `ceil(20·log10(max))`，帧偏移 `frameGainDb − groupGainDb <= 0`，量化以帧最大系数 `frameMax` 为分母、`|q| = min(9, round(9·sqrt(|a_k| / frameMax)))`。两条路径对相同帧系数与相同 `frameMax` MUST 得到相同的 `entries()`（频点与 q 值）及增益字段，不得保留各自的复制公式。

#### Scenario: 相同系数在两路径得到相同量化结果

- **WHEN** 同一组帧系数（含跨 16 帧分组边界）分别经 `AudioCodeBuilder` 投影路径与 `CodeAudio.encode` 编码路径量化，且 `maxBins` 相同
- **THEN** 两条路径输出的每帧 `entries()`（频点、q 值）、`baseGainDb` 与 `gainOffsetDb` 逐项一致
- **AND** 每帧 `gainOffsetDb <= 0` 且同组帧共享 `baseGainDb`
