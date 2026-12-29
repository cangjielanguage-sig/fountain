# Design: add-audio-code-builder

## Context

`CodeAudio` 已支持从 PCM 采样编码（`encode(samples)`）、解析 `<audio>`（`fromDocument` / `parse`）、C-DCT 解码（`decode` / `toWav`）与序列化（`toSvg`）。现有 `encode` 必须由调用方先准备 PCM 数组；对于提示音、和弦、音乐片段与频带噪声，`<audio>` 代码可直接由解析参数计算得到。本变更新增 `AudioCodeBuilder`；需求见 `specs/code-audio/spec.md`，动机见 `proposal.md`。

## Goals / Non-Goals

**Goals**

1. 直接由频率、时间、幅度 / 增益、频带包络计算 `<cosine>` / `<band>` 代码，不要求已有音频或 PCM 缓冲。
2. 与现有 `CodeAudio` 的解析、解码、序列化与 q9 规则完全兼容；`build()` 结果可直接 `decode()` / `toWav()` / `toSvg()`。
3. 保持确定性：同一 builder 重复构建/解码结果一致；频带噪声沿用 `decode` 的确定性 PRNG。

**Non-Goals**

- 不做文本转语音、语音克隆或自然语音合成；只做参数化计算声源（正弦、和弦、频带噪声）。
- 不新增解码器格式或改变现有 q9 权重公式。
- 不做混响、滤波、包络整形等复杂音效链；只提供单音调 / 和弦 / 频带噪声三个入口与固定短淡入淡出。

## Decisions

### D1. 解析投影而非先合成 PCM 再编码

`build()` 按帧 `m = 1..ceil(samples / N)`（帧起点 `(m-1)N`，窗长 `2N`）计算目标解析信号
`x(t) = Σ_tone amplitude·10^(gainDb/20)·envelope(t)·sin(2π f t)`，
再直接投影 `a_{m,k} = (2/N)·Σ_r x(t_r)·ψ(r,k)`，随后按既有 `encode` 的 q9 规则量化、选峰、分组增益。理由：

- 与 `encode(samples)` 的数学结果一致，解码端无需任何改动；
- 真正绕开 PCM 缓冲，符合“纯计算生成代码”的语义；
- 解析信号求值只在投影循环内进行，无需保存整段 PCM。

### D2. 固定 5 ms 线性淡入淡出，不裁剪帧

每个音调在自身 `[at, at+duration]` 内施加 `min(0.005s, duration/2)` 的线性淡入与淡出，避免起止爆音；不在时域单独加窗裁剪帧（MDCT 帧本身仍覆盖完整 2N 窗）。取舍：淡入淡出会轻微降低极短音调的有效幅度，测试用 0.08–0.1 s 时长规避边界影响。

### D3. 预计算基函数表

`build()` 内按 `N` 预计算 `ψ(r,k)` 表（`2N × N` 个 `Float64`，`N=512` 约 4 MiB），逐帧投影退化为乘加循环。理由：默认 `N=512` 时若每次投影重算 `cos/sin` 代价过高；表只存活于单次 `build()`，不常驻 builder。

### D4. 量化与增益复用 encode 规则

- 每 16 帧一组：`groupGainDb = ceil(20·log10(groupMax))`（`groupMax <= 1e-12` 记为 0）；
- 每帧 `frameGainDb = 20·log10(frameMax)`，`gainOffsetDb = frameGainDb − groupGainDb <= 0`；
- `|q| = min(9, round(9·sqrt(|a_k| / 10^{frameGainDb/20})))`，保留符号；
- 每帧保留幅度最大的 `maxBins` 个非零项（`maxBins == 0` 不截断），按频点升序存储。

理由：与既有 `CodeAudio.encode` 产物同构，避免出现两套增益/量化语义；测试可复用既有解码断言。

### D5. 频带噪声通过空帧 + `<band>` 表达

`addBandNoise` 只登记包络与覆盖范围；`build()` 为整个推断/声明时长生成帧（无音调覆盖的帧 `bins` 为空），使现有 `decode` 在每个帧时间点上按 `<band>` 包络填充未被主系数占用的频点。理由：`decode` 的噪声迭代挂在帧上，这是让纯噪声时段生效的最小改动且不改解码器语义。频带 `index` 限制在 `0..10`，`knots` 存储前按时间稳定排序。

### D6. 采样点数推断

`init(samples)` 为 0 时：`samples = max(max_tone ceil((at+duration)·fs), max_band ceil(maxKnotTime·fs))`；无任何事件时为 0。`samples > 0` 时优先使用显式值。理由：调用方通常只关心“最后一秒结束在哪”；同时允许显式补齐尾音或前置静音。

### D7. 校验错误统一为 InvalidArgument

构造参数与三个 add 方法的非法输入统一抛 `QwenSvgException(kind: InvalidArgument)`，`path` 指向 `builder.*` 或 `builder.band`；不做静默钳制。理由：生成代码是离线构造，应尽早失败；与模块既有异常模型一致。

### D8. 测试用小窗长 + 相关度断言

单元测试用 `windowN = 16`、`sampleRate = 16000`（频点间隔 500 Hz）让目标频率落在频点中心，解码后用正弦相关度而非逐点相等断言（q9 量化有损）；另测 `maxBins`、增益比例、往返解析与确定性。

## Risks / Trade-offs

- **[投影 + q9 量化导致频率泄漏与轻微失真]** → 测试选频点中心频率并接受相关度阈值；文档注明复杂频谱 / 人声需 `encode(samples)` 或外部音源。
- **[大 `N` / 长时长构建耗时与内存（基函数表）]** → 预计算表只存单次 `build()`；默认 `maxBins=32` 限制代码体积；后续可按需缓存到 builder。
- **[频带噪声需要帧才能触发]** → 已由“空帧覆盖推断时长”的设计解决，并在规格场景中验证仅频带噪声的构建与解码。
- **[与现有 `CodeAudio.encode` 产物不逐字节一致]** → 两者遵循同一公式与量化规则，但 builder 以解析信号直接投影；只要求解码结果与语义一致，不要求编码字节相同。

## Migration Plan

纯新增公开 API，无迁移。发布时随 `f_qwensvg` 一起登记即可。

## Open Questions

无。后续若需要音乐包络 / 多段 ADSR 或语音拼接，可在 `AudioCodeBuilder` 上演进新增方法，不改变本变更的既有契约。
