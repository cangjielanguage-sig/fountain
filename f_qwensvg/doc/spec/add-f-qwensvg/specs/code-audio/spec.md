# code-audio Specification

## ADDED Requirements

### Requirement: `<audio>` 配置解析

`CodeAudio` MUST 从 `<audio>` 解析采样率（默认 16000 Hz）、半窗长 `N`（默认 512）、采样点数、量化配置（默认 `q9`，仅支持 `q9`）、峰值限幅开关（默认开启）、阈值（默认 0.98）与随机种子（默认 0）；采样点数缺省时 MUST 按帧覆盖范围推断。数值非法、采样率或 `N` 非正、不支持的 profile MUST 抛出 `QwenSvgErrorKind.InvalidAudio`。

#### Scenario: 默认配置

- **WHEN** 文档含 `<audio><cosine at="0.032s" bins="0:1"/></audio>`
- **THEN** 采样率为 16000、`N` 为 512、profile 为 `q9`、限幅开启且阈值 0.98、随机种子 0，`decode()` 返回 1024 个采样

### Requirement: 属性别名兼容

解析 MUST 兼容技术文档 6.3 节的属性别名：`data-sr` / `sample-rate` / `sr`、`data-samples` / `samples`、`data-n` / `n` / `window-n`、`data-profile` / `profile`、`gainDb` / `gain-db`、`data-peak-limit` / `peakLimit`、`data-peak-threshold` / `peakThreshold`、`data-noise-seed` / `noiseSeed`、`gainOffsetDb` / `gain-offset-db`、`env` / `points`、`index` / `band`。

#### Scenario: 解析带别名的 `<audio>`

- **WHEN** 文档含 `<audio data-sr="16000" data-samples="1024" data-n="512" gainDb="-3" peakLimit="false">`，内含 `<cosine at="32ms" gain-offset-db="6" bins="1:4,-9"/>` 与 `<band band="0" points="0:-60 0.5:-40"/>`
- **THEN** `sampleRate() == 16000`、`declaredSamples() == 1024`、`windowN() == 512`、`profile() == "q9"`
- **AND** 帧的 `at` 约为 0.032、`gainOffsetDb == 6`、组增益 `-3`，解析出频点 1 系数 4 与频点 2 系数 -9
- **AND** 频带序号为 0，包络在 0.25 s 处插值为 `-50` dB（1e-9 误差内）

#### Scenario: 非法音频配置

- **WHEN** `data-n="0"`、`data-profile="q12"` 或 `<cosine at="x" .../>`
- **THEN** 抛出 `QwenSvgException` 且 `kind == InvalidAudio`

### Requirement: `bins` 段与帧访问

`<cosine>` 的 `bins` MUST 解析为若干「段」：每段以频点索引开头，后跟最多 16 个连续频点的带符号整数系数；段之间以空白或分号分隔，索引与系数之间用 `:`，系数之间用 `,`。系数 MUST 为 `[-9, 9]` 内整数且频点 MUST 落在 `[0, N)`，否则抛出 `InvalidAudio`。帧 MUST 暴露 `at`、`gainOffsetDb`、所在组 `gainDb`、全部 `(bin, q)` 项，以及按 q9 公式计算的权重与按 `f_k = (k+1/2)·f_s/(2N)` 计算的频点中心频率。

#### Scenario: 解析多段并排序

- **WHEN** `bins="5:9,-3 0:1 6:-4,5"`（`N=512`）
- **THEN** 解析得到频点 0→1、5→9、6→-4、7→5 等项；`weight(5)` 按 `10^(g/20)` 计算
- **WHEN** `bins` 中系数为 `10` 或频点为 `-1` 或 `512`
- **THEN** 抛出 `InvalidAudio`

#### Scenario: 频点中心频率

- **WHEN** `f_s = 16000`、`N = 512`、`k = 21`
- **THEN** `binFrequency(21)` 等于 335.9375 Hz（误差 < 1e-9），`binFrequency(0)` 等于 7.8125 Hz

### Requirement: C-DCT 合成与重叠相加

`decode()` MUST 按技术报告公式合成每个帧的窗内波形并重叠相加：对频点 `k` 与窗内偏移 `r ∈ [0, 2N)`，基函数为

`ψ(r,k) = sin(π/(2N)·(r+1/2)) · cos(π/N·(r+1/2+N/2)·(k+1/2))`

帧 `hopIndex = round(at·f_s/N)` 的输出起点为 `(hopIndex-1)·N`，帧权重为 `a = sgn(q)·10^(g_m/20)·(|q|/9)^2`，其中 `g_m = 组 gainDb + gainOffsetDb`。`decode()` MUST 返回声明长度的采样（未声明时返回自然覆盖长度），帧之间 MUST 正确叠加；未开启限幅时 MUST NOT 改变振幅。

#### Scenario: 单帧合成与公式一致

- **WHEN** `f_s=16000`、`N=4`、`samples=8`，`<audio>` 含 `<cosine at="0.00025s" gainOffsetDb="0" bins="0:9"/>`（`gainDb=0`，`at` 对应 hop 1，起点 0）
- **THEN** `decode(peakLimit: false)` 返回 8 个采样，第 `r` 个采样等于 `ψ(r, 0)`（误差 < 1e-9）

#### Scenario: 两帧重叠相加

- **WHEN** `N=4`、声明 `samples=12`，两帧分别在 hop 1 与 hop 2 各只含频点 0 且 `q=9`
- **THEN** 采样 `[4, 8)` 等于两帧基函数之和，`[0, 4)` 只含第一帧贡献，`[8, 12)` 只含第二帧贡献

#### Scenario: 权重公式与增益

- **WHEN** 帧在组 `gainDb=13` 下 `gainOffsetDb=-1`、系数 `q=-6`，则 `g_m=12`，权重约为 `-10^(12/20)·(6/9)^2`
- **THEN** `weight(bin)` 与该值误差 < 1e-9
- **AND** 若 `q=0`，权重为 0 且不产生贡献

### Requirement: `<band>` 包络与确定性背景噪声

`<band>` MUST 解析为按时间升序排列的「时间–dB」结点；`dbAt(t)` 在 dB 域线性插值，时间早于首结点取首值、晚于末结点取末值。解码时对每种带包络的频带：频带 `i` 未指定 `from` / `to` 时覆盖频点 `[floor(i·N/11), floor((i+1)·N/11))`；在帧时间 `at` 取得包络 dB 后，以 `10^(db/20)` 为振幅基准，对「落在该频带内且该帧主系数为零」的频点用确定性伪随机序列生成权重并叠加窗内余弦贡献。相同输入与相同随机种子 MUST 产生逐字节一致的输出；背景成分 MUST 可被关闭（无 `<band>` 时不产生噪声）。

#### Scenario: 包络插值

- **WHEN** `<band index="2" env="0.5:-40 1.5:-20"/>`
- **THEN** `dbAt(0.0) == -40`、`dbAt(1.0) == -30`、`dbAt(2.0) == -20`

#### Scenario: 确定性噪声

- **WHEN** 同一含 `<band>` 的 `<audio>` 以默认选项调用 `decode()` 两次
- **THEN** 两次结果逐元素相等
- **WHEN** 仅含主成分余弦帧（无 `<band>`）且每个频点都有系数时
- **THEN** 解码结果等于主成分之和，不引入随机噪声

### Requirement: 峰值限幅与 WAV 输出

默认开启峰值限幅：当解码结果最大绝对值超过阈值 `peakThreshold` 时，MUST 将整段波形乘以 `threshold / maxAbs`；未超过时 MUST 保持不变。`toWav()` MUST 输出 16-bit 单声道 PCM WAV：包含 `RIFF` / `WAVE` / `fmt ` / `data` 块、`PCM=1`、声道数 1、采样率与 `decode()` 一致的采样点数，样本值按 `round(clamp(s, -1, 1)·32767)` 编码为小端有符号 16 位。

#### Scenario: 限幅生效

- **WHEN** 单帧系数 `q=9` 产生峰值大于 0.98 的波形，分别以 `peakLimit: true` 与 `false` 解码
- **THEN** 开启限幅时 `max(|sample|) <= 0.98 + 1e-9` 且等于 0.98
- **AND** 未开启时限幅前峰值保持不变

#### Scenario: WAV 头与长度

- **WHEN** 声明 `samples=100`、`sampleRate=8000` 的 `<audio>` 调用 `toWav()`
- **THEN** 字节长度等于 `44 + 100·2`
- **AND** 前 4 字节为 ASCII `RIFF`，第 8–11 字节为 `WAVE`，偏移 24 处的采样率为 8000，偏移 22 处声道数为 1，偏移 40 处数据长度为 200

### Requirement: MDCT 分析编码

`CodeAudio.encode(samples, sampleRate, options)` MUST 按跳长 `N` 分帧（帧 1 覆盖 `[0, 2N)`，`at = N/f_s`）并逐帧计算 MDCT 分析 `a_k = (2/N)·Σ x[s+r]·ψ(r,k)`。编码 MUST 每 `16` 帧一组选择整数 `gainDb` 并为每帧计算 `gainOffsetDb`；按 q9 公式反推 `|q| = min(9, round(9·sqrt(|a_k| / 10^{g_m/20})))` 并保留符号；每帧只保留幅度最大的 `maxBins` 个频点（0 表示 `N`）；连续频点 MUST 打包为每段最多 16 个系数的 `bins` 字符串。空输入 MUST 返回 0 帧、0 声明长度的对象；非有限采样 MUST 抛出 `InvalidArgument`。

#### Scenario: 编码—解码往返

- **WHEN** 以 16 kHz 生成一段 2 个跳长窗口的已知波形，调用 `CodeAudio.encode(samples, sampleRate: 16000)` 再调用返回值的 `decode(peakLimit: false)`
- **THEN** 解码采样数与输入一致，逐点误差峰值小于 0.12

#### Scenario: maxBins 截断

- **WHEN** 以 `maxBins = 2` 编码
- **THEN** 每一帧的 `entries()` 数量不超过 2

#### Scenario: 连续频点打包

- **WHEN** 一帧保留频点 5、6、7、20 且系数绝对值非零
- **THEN** `bins` 形如 `5:c5,c6,c7 20:c20`，每段系数个数不超过 16

### Requirement: 音频序列化与往返

`toSvg()` MUST 输出包含 `<audio>`、`<cosine>` 与必要属性（`data-sr`、`data-samples`、`data-n`、`data-profile`、`gainDb`、`at`、`gainOffsetDb`、`bins`）的合法片段；该片段 MUST 可经 `QwenSvgDocument.parse` 重新解析为等价 `CodeAudio`（采样率、窗长、声明长度、帧数一致，解码波形保持往返误差要求）。

#### Scenario: 序列化往返

- **WHEN** 对编码结果调用 `toSvg()`，包装进 `<svg>` 后经 `QwenSvgDocument.parse` 重新解析
- **THEN** 重新解析对象的采样率、窗长、声明采样点数与帧数与编码结果一致
- **AND** 重新解码波形相对原始输入的逐点误差峰值小于 0.12
