# Qwen-SVG 技术文档与 f_qwensvg 模块规格

> 整理日期：2026-12-19。资料来源于 Qwen-SVG 官方 GitHub 仓库、arXiv 技术报告、官方博客与项目主页；模块规格部分为 `f_qwensvg` 的实现约定，二者明确区分。

## 1. 官方资料与可获得性

| 资料 | 地址 | 内容 |
|---|---|---|
| GitHub 仓库 | https://github.com/QwenLM/Qwen-SVG | 英文 / 中文 README、`Qwen-SVG-tech-report.pdf`（23 页）；截至 2026-12-19 未公开模型权重与推理代码 |
| 技术报告（PDF） | https://github.com/QwenLM/Qwen-SVG/blob/main/Qwen-SVG-tech-report.pdf | 标题 *Qwen-SVG: Unified Vision-Language-Audio Generation via Pure Code Representation*，Qwen-Image Team，2026 年 12 月 |
| arXiv | https://arxiv.org/abs/2612.15631 | arXiv:2612.15631v1 [cs.AI]，2026-12-09；作者 Zhang, Zekai 等 |
| 官方博客 | https://qwen.ai/blog?id=qwen-svg | 四类代码的图文说明、示例下载链接 |
| 项目主页 | https://qwen.ai/blog?id=qwen-svg&show-html=home | 交互式示例浏览 |
| 示例源文件 | https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/... | 示例 SVG / PNG / MP4 / MP3；《春晓》SVG 可直接获取并用于解析验证 |

> 本地存档：官方中英文 README、技术报告 PDF 与官方博客正文已保存在 [`official/`](official/)，索引与来源见 [`README.md`](README.md)。

官方定位是「可执行的共享代码表征」的研究配方，而不是开箱即用的模型产品：仓库提供技术报告与展示样例，不包含训练好的权重、推理代码或完整的编解码库。`f_qwensvg` 因此实现的是**代码表征层**——解析、结构化访问、动画求值、音频合成与编码，不依赖模型权重。

## 2. 核心思想

Qwen-SVG 把视觉、语言、音频统一到一份 SVG 代码文档中，使每个元素都能被阅读、定位、编辑和执行：

- **CodeImage**：以 `<path>` 与基本图形定义几何，以 `<linearGradient>` / `<radialGradient>` 与透明度表达光影和材质，以 `<g>` 按物体或部件组织。
- **CodeVideo**：在静态结构上叠加时间维——`<animateTransform>` 等 SMIL 动画，或 CSS `@keyframes` 关键帧规则控制平移、旋转、缩放与可见性。
- **CodeLanguage**：两种文字表达——`<text>` 保留 Unicode 文本并用字体、坐标、间距排版；`<path>` 直接描述字形轮廓（`class="ink"`）与书写笔顺轨迹（`class="median"`）。
- **CodeAudio**：自定义 `<audio>` 元素内的 `<cosine>` 存储分窗量化余弦系数，`<band>` 存储低幅噪声的频带能量包络，由纯 JavaScript 解码器重建波形。

一份代码文件可同时包含四类代码（如官方「喝茶对白」示例：CodeImage 画角色与茶杯，CodeVideo 举杯，CodeLanguage 字幕，CodeAudio 语音）。

### 2.1 模块包布局与导入

`f_qwensvg` 按职责拆分为根包与五个子包，根包只保留统一入口，不再重导出四类视图的公开类型；跨子包共享但仅限模块内部使用的工具、常量与构造器为 `protected`，不属于对外 API。

| 包 | 公开类型 | 职责 |
|---|---|---|
| `fountain::f_qwensvg` | `QwenSvgDocument` | 统一解析入口、四类视图聚合与摘要、序列化与帧渲染入口 |
| `fountain::f_qwensvg.base` | `QwenSvgException`、`QwenSvgErrorKind`、`QwenSvgSummary` | 统一异常、错误类别、摘要模型与共享内部工具 |
| `fountain::f_qwensvg.image` | `CodeImage`、`CodeImageShape` | CodeImage 索引、按 id 编辑与 PNG 渲染 |
| `fountain::f_qwensvg.language` | `CodeLanguage`、`CodeLanguageText`、`CodeLanguageStroke`、`CodeLanguageGlyph` | 排版文本与书法字形 / 笔顺 |
| `fountain::f_qwensvg.audio` | `CodeAudio`、`AudioCodeBuilder`、`AudioBin`、`BandKnot`、`BandEnvelope`、`CosineFrame`、`AudioDecodeOptions`、`CodeAudioEncodeOptions` | C-DCT 解码、WAV 输出、MDCT 编码与纯计算构造 |
| `fountain::f_qwensvg.video` | `CodeVideo`、`CssAnimation`、`CssKeyframesRule`、`CssKeyframeStop` | SMIL + CSS `@keyframes` 采样与帧渲染 |

依赖方向为：根包依赖四个视图子包与 `base`；四个视图子包只依赖 `base` 与 `f_svg` / `f_base`，彼此不依赖；`base` 不依赖根包或视图子包。典型导入方式：

```cangjie
import fountain::f_qwensvg.QwenSvgDocument
import fountain::f_qwensvg.base.*       // QwenSvgException / QwenSvgErrorKind / QwenSvgSummary
import fountain::f_qwensvg.image.*      // CodeImage / CodeImageShape
import fountain::f_qwensvg.language.*   // CodeLanguage 与文本 / 字形模型
import fountain::f_qwensvg.audio.*      // CodeAudio / AudioCodeBuilder 等
import fountain::f_qwensvg.video.*      // CodeVideo / CssAnimation 等
```

`CodeAudio.parse(svgText)` 直接经 `base` 的共享 SVG 解析包装解析，不依赖根包 `QwenSvgDocument`；解析失败同样抛出 `QwenSvgException(ParseError)` 且 `path == "document.parse"`。

## 3. CodeImage

### 3.1 官方描述

- 路径与基础图形构建物体；渐变描述光影、材质；`<g>` 按物体或部件分组，便于查找与局部修改。
- 紫花与茶杯示例：路径勾勒轮廓，渐变表现花瓣与茶汤层次，透明度呈现玻璃质感。
- 名字分组（如 `g-bouquet`、`g-cup`、`g-saucer`）把提示词中提到的物体与部件和绘制它们的路径对应起来。

### 3.2 `f_qwensvg` 映射

- 直接复用 `f_svg` 的 `SvgParser` / `SvgDocument` / `SvgElement` / `SvgRenderer`：解析、路径与渐变模型、光栅化渲染不在本模块重复实现。
- `CodeImage` 提供语义索引与编辑：
  - `shapes()`：文档顺序列出可绘制形状（`path` / `rect` / `circle` / `ellipse` / `line` / `polyline` / `polygon`），包含 `id`、`tag`、`fill`、`stroke`、`opacity`、是否引用渐变（`url(#...)`）。
  - `groups()`：列出所有 `<g>`；`gradients()`：列出线性 / 径向渐变；`paths()`：列出所有路径。
  - `setFill(id, paint)`、`setOpacity(id, value)`、`setTransform(id, transform)`：按 `id` 定位并修改。
  - `renderPng(width, height, background?)`：调用 `f_svg` 离线渲染 RGBA8 PNG。
- 边界：不执行脚本、不联网、不解析外部资源。

## 4. CodeVideo

### 4.1 官方描述

- 用 `<animateTransform>` 或 CSS `@keyframes` 控制对象的平移、旋转、缩放，将静态物体组织为动态场景。
- 例：蝴蝶扇翅、身体姿态与飘移分别由不同关键帧规则控制；`kf_sign` 让木牌右移并从 0° 旋转到 122°；`kf_ship-travel` 把船右移 560 像素；`kf_dark_drive` 在 45.45% 等关键帧切换显示 / 隐藏不同手臂姿势。
- 关键帧可配合 `steps(1,end)` 实现离散姿势切换（如 `pose-thought` 在 0.375 s 出现）。

### 4.2 `f_qwensvg` 映射

- SMIL 部分直接使用 `f_svg::SvgTimeline`（支持 `animate` / `animateTransform` / `animateMotion` / `set` 等）。
- CSS 部分由本模块解析与求值（`f_svg` 不解释 CSS 动画）：
  - 解析 `<style>` 中的 `@keyframes <name> { from | to | <百分比>, ... { prop: value; ... } }`。
  - 解析规则块中的 `animation` 简写与 `animation-name` / `animation-duration` / `animation-delay` / `animation-timing-function` / `animation-iteration-count` / `animation-fill-mode` / `animation-direction` / `animation-play-state` 长写。
  - 支持的选择器：`#id`、`.class`、`tag`、`tag.class`、`#id.class` 及逗号分隔列表；带组合符时取最后一个简单选择器。
  - 时间函数：`linear`、`ease`、`ease-in`、`ease-out`、`ease-in-out`、`steps(n)`、`steps(n, end)`、`steps(n, start)`。
  - 可插值属性：`transform`（`translate` 系列、`scale` 系列、`rotate`、`skewX` / `skewY`、`matrix` 数值逐项插值）；带相同单位的数值属性（如 `opacity`、`stroke-width: 2px → 4px` 输出 `3px`）线性插值并保留单位，单位不同或非完整数值时按离散关键帧取值；`visibility` 等非数值属性按离散取值。
  - 支持应用的表现属性集合：`transform`、`opacity`、`visibility`、`display`、`fill`、`stroke`、`stroke-width`、`stroke-dasharray`、`stroke-dashoffset`、`stroke-opacity`、`stroke-linecap`、`stroke-linejoin`、`fill-opacity`、`fill-rule`、`stop-opacity`、`color`、`font-size`、`font-weight`、`text-anchor`、`x`、`y`、`cx`、`cy`、`r`、`width`、`height`；其余属性忽略并在 `warnings()` 记录一次，未匹配任何元素的选择器与缺失的关键帧规则同样记入 `warnings()`。
  - 数值上限：`<style>` 文本不超过 1,000,000 字节；单 `@keyframes` 块偏移数不超过 1024、声明数不超过 256；`duration`/`delay` 绝对值不超过 `1e9` 秒、正时长不小于 `1e-9` 秒；`iteration-count` 不超过 `1,000,000`；`sample(time)` 要求 `0 <= time <= 1e9`，超限分别抛 `InvalidAnimation` / `InvalidArgument`。
  - 无限时长：任一无限 SMIL 动画（如 `repeatCount="indefinite"`）使 `CodeVideo.duration()` 返回正无穷；`sample()` 每次使用独立 `SvgTimeline`，不共享可变告警。
  - `CodeVideo.sample(time)` 返回合并 SMIL 与 CSS 动画后的新 `SvgDocument`（不修改原文档）；`renderFramePng(time, options)` 输出该时刻的 PNG。
  - `duration()` 取 SMIL 与有限 CSS 动画总时长的最大值；存在无限循环时返回正无穷。

## 5. CodeLanguage

### 5.1 官方描述

- **排版**：`<text>` 保存 Unicode 字符串与位置、字体、字号、间距、填充；英文诗 *Hope is the thing with feathers* 每行一个文本元素。
- **书法**：每个字一个 `<g>`（例如 `04spring.svg` 中 `<g id="glyph-01" data-glyph="春" transform="translate(0 94) scale(.074 -.074)">`），`path.ink` 定义字形轮廓（`M` / `Q` / `Z` 贝塞尔轮廓），`path.median` 描述笔顺，带 `data-order`、`data-width`、`data-region` 属性；诗句按 `data-verse` 分组。
- 官方《春晓》示例包含 5 组诗句、20 个字形（每字 1 条 `ink` 轮廓与多条 `median` 轨迹），可直接作为解析回归样本。

### 5.2 `f_qwensvg` 映射

- `CodeLanguage.texts()`：提取所有 `<text>`，给出内容、`x` / `y`、`font-family`、`font-size`、`letter-spacing`、`fill` 与对应元素。
- `CodeLanguage.setContent(index, text)`：替换文本内容，序列化后即得到可编辑排版。
- `CodeLanguage.glyphs()`：提取带 `data-glyph`（兼容 `data-text`）的 `<g>`；`CodeLanguageGlyph` 暴露字符、`id`、`transform`、`inkPath()`、按 `data-order` 排序的 `strokes()`（每条含路径、宽度、区域、顺序）。
- `CodeLanguage.glyphByCharacter(ch)`：按字符查找字形；`strokeGuideSvg(glyphId)` 输出按笔顺绘制的 SVG 指引片段。

## 6. CodeAudio

### 6.1 官方数学定义（技术报告 §3.3）

C-DCT 基于修正离散余弦变换（MDCT）：窗口长 `2N` 采样，跳长 `N` 采样（50% 重叠）。解码器先丢弃一个前导跳，帧 `m` 从输出采样 `(m-1)N` 开始；设输出采样 `n` 的帧内偏移 `r = n - (m-1)N`：

\[
\psi_{m,k}[n] = w[r]\cos\left[\frac{\pi}{N}\left(r+\frac12+\frac{N}{2}\right)\left(k+\frac12\right)\right], \quad
w[r] = \sin\left[\frac{\pi}{2N}\left(r+\frac12\right)\right], \quad 0 \le r < 2N
\]

窗外的基函数为 0；采样率 `f_s` 下第 `k` 个频点的中心频率为：

\[
f_k = \left(k+\frac12\right)\frac{f_s}{2N}
\]

主成分是该帧中非零系数的加窗余弦加权和：

\[
x_m^{\text{main}}[n] = \sum_{k \in \mathcal{K}_m} \psi_{m,k}[n]\,\hat{a}_{m,k}
\]

在 q9 配置下，存储整数 `q_{m,k} ∈ {-9, …, 9}`，帧增益 `g_m`（dB）为所在组基础增益 `gainDb` 加本帧 `gainOffsetDb`，解码权重为：

\[
\hat{a}_{m,k} = \operatorname{sgn}(q_{m,k}) \cdot 10^{g_m/20} \cdot \left(\frac{|q_{m,k}|}{9}\right)^2
\]

例：`27:-3 → 27:-6` 使该频点幅度变为 4 倍；16 kHz 时 `k=21, 44, 66` 约对应 336、695、1039 Hz（`N=512`）。每帧 `gainOffsetDb` 相对 16 帧一组的 `gainDb`；例：0.960 s 帧继承组增益 −13 dB、自身偏移 0 dB；9.536 s 帧在单簧管样例中 `gainOffsetDb=-20`、`bins="50:-9"`。

### 6.2 位流与背景成分

- 每个 `<cosine>` 记录一帧：`at` 为该帧在跳长网格上的绝对时间地址；`bins` 由若干「段」组成，每段以频点索引开头，后跟最多 16 个连续频点的带符号量化系数，例如 `bins="1:4,5,-8,-7 37:-8,-6"`（每段为 `起始频点:系数1,系数2,...`；段间用空格或分号分隔，每段最多 16 个系数）。
- 背景成分由 11 个固定频带组成，每个 `<band>` 以「时间–dB」结点记录该频带能量包络；解码器在 dB 域线性插值包络，并用伪随机序列填补主成分为零的频点。
- 解码器将所有窗口的重叠相加，丢弃前导跳并返回声明长度的采样；若开启峰值限幅且波形超过阈值，则整体缩放。
- 官方示例：16 kHz、64 ms 窗（32 ms 跳）、`N=512`（32 ms × 16 kHz = 512）；107 行代码重建 73,168 个采样点。

### 6.3 `f_qwensvg` 规范格式约定

官方未公开完整解码器源码与全部属性名；本模块采用如下规范格式，并兼容若干常见别名（解析时读取，序列化时写规范名）：

```xml
<audio xmlns="http://www.w3.org/2000/svg" data-sr="16000" data-samples="73168" data-n="512" data-profile="q9" gainDb="0">
  <g gainDb="-13">
    <cosine at="0.960s" gainOffsetDb="0" bins="1:4,5,-8,-7 21:6,0 44:9"/>
    <cosine at="0.992s" gainOffsetDb="6" bins="50:-9"/>
  </g>
  <band index="0" env="0:-60 0.5:-40 1:-70"/>
</audio>
```

| 元素 / 属性 | 规范名 | 别名（解析兼容） | 说明 |
|---|---|---|---|
| `<audio>` 采样率 | `data-sr` | `sample-rate`、`sr` | 默认 16000 Hz；范围 `1..192000` |
| `<audio>` 采样点数 | `data-samples` | `samples` | 缺省按帧覆盖范围推断；上限 `8,000,000` |
| `<audio>` 半窗长 | `data-n` | `n`、`window-n` | 默认 512（窗口 `2N`）；范围 `1..2048` |
| `<audio>` 量化配置 | `data-profile` | `profile` | 目前仅 `q9`（默认） |
| `<audio>` / `<g>` 组增益 | `gainDb` | `gain-db` | 默认 0 dB |
| `<audio>` 限幅开关 | `data-peak-limit` | `peakLimit` | 默认开启 |
| `<audio>` 限幅阈值 | `data-peak-threshold` | `peakThreshold` | 默认 0.98（满幅比例） |
| `<audio>` 随机种子 | `data-noise-seed` | `noiseSeed` | 默认 0，背景噪声可复现；`UInt64` 十进制无损往返 |
| `<audio>` 序列化数值 | — | — | 极小正阈值/时间/负偏移保留非零值（不折叠为 `0`） |
| `<cosine>` 帧地址 | `at` | — | 秒，支持 `s` / `ms`；`hopIndex = round(at·fs/N)` |
| `<cosine>` 帧偏移增益 | `gainOffsetDb` | `gain-offset-db` | 相对所属组 `gainDb` |
| `<cosine>` 频点系数 | `bins` | — | 段：`起始频点` + 最多 16 个系数；未写系数视为 0 |
| `<band>` 频带序号 | `index` | `band` | 必须为 0–10（含省略时的自增序号），越界抛 `InvalidAudio` |
| `<band>` 包络结点 | `env` | `points` | `时间:dB` 列表，时间单位秒；首尾可外推为端点值 |

频带与频点的映射：未显式给出 `from` / `to` 时，频带 `i` 覆盖 `[floor(i·N/11), floor((i+1)·N/11))`；可用 `from` / `to`（频点闭开区间）覆盖。

### 6.4 解码流程（`CodeAudio.decode`）

1. 解析 `<audio>` 配置、`<cosine>` 帧与 `<band>` 包络。
2. 对每帧计算 `g_m = groupGainDb + gainOffsetDb`，按公式 (3) 得到各频点权重 `a_hat`。
3. 主成分：对 `r ∈ [0, 2N)` 计算 `w[r]·cos(...)` 累加到输出缓冲 `start + r`，其中 `start = (hopIndex - 1)·N`。
4. 背景成分：对每个频带，按包络在帧时间 `at` 处插值得到能量 dB，使用确定性伪随机序列（LCG）为「主系数为零且落在该频带内」的频点生成权重，并乘以对应 `gainDb`；对窗内采样求和。只处理存在包络的频带。
5. 窗口重叠相加；取声明长度采样（若未声明则取缓冲自然长度）；开启限幅时按 `threshold / maxAbs` 整体缩放。
6. `toWav()` 输出 16-bit 单声道 PCM WAV（RIFF 头 + 小端采样）。

资源与边界（v1.3.2029 审查修复后）：`sampleRate <= 192000`、`windowN <= 2048`、采样数 `<= 8,000,000`；`<cosine at>` 必须使 `hopIndex >= 1` 且帧终点不超上限（否则 `InvalidAudio`）；畸形/溢出整数属性统一抛 `InvalidAudio` 而非算术异常；`AudioCodeBuilder` 与 `CodeAudio.encode` 共用同一 q9 分组增益/帧偏移/量化选峰实现。

### 6.5 编码流程（`CodeAudio.encode`）

1. 对输入采样按 `N` 跳长分帧（帧 1 覆盖输入 `[0, 2N)`，`at = N/fs`）。
2. 对每帧做 MDCT 分析 `X_k = Σ x[r]·ψ_k[r]`，取 `a_k = (2/N)·X_k`。
3. 每 16 帧一组：取组内最大 `|a_k|` 的 dB 值为整数 `gainDb`；每帧 `g_m = 20·log10(maxFrameAmp)`，`gainOffsetDb = g_m − gainDb`。
4. 按 `|q| = round(9·sqrt(|a_k| / 10^{g_m/20}))`（钳制到 9）量化并保留符号；按 `maxBins` 选取幅度最大的频点；将连续频点打包为最多 16 个系数的段。
5. 输出 `CodeAudio`，其 `toSvg()` 生成 `<audio>` 片段，可追加到任意 SVG 文档。

### 6.6 纯计算构造（`AudioCodeBuilder`）

`CodeAudio.encode(samples)` 需要先有 PCM 采样；对于提示音、和弦、音乐片段与频带噪声，可直接由解析参数计算 `<audio>` 代码，无需 PCM 缓冲：

```cangjie
let code = AudioCodeBuilder(sampleRate: 16000, windowN: 512, samples: 24000)
    .addTone(frequency: 523.25, at: 0.0, duration: 0.3, gainDb: -6.0)
    .addChord(frequencies: [261.63, 329.63, 392.0], at: 0.4, duration: 0.6)
    .addBandNoise(index: 0, knots: [(0.0, -36.0), (1.0, -30.0)])
    .build()
let audioTag = code.toSvg()
let wav = code.toWav()
```

- **投影方式**：对每个 2N 窗内的采样位置直接求解析信号 `x(t) = Σ amplitude·10^(gainDb/20)·envelope(t)·sin(2π f t)` 并投影到 `ψ(r,k)` 得帧系数 `a_k = (2/N)·Σ x(t_r)·ψ(r,k)`；随后沿用 6.5 节的 q9 量化、`maxBins` 选峰与 16 帧分组增益规则。不分配整段 PCM 缓冲。
- **时间与增益**：`at` 为秒，`duration` 为秒；音调首尾各有不超过 5 ms 的线性淡入淡出；`amplitude` 与 `gainDb` 相乘得到线性幅度。
- **和弦**：`addChord` 等价于对每个频率以相同参数调用 `addTone`，直接叠加在解析信号上。
- **频带噪声**：`addBandNoise(index, knots, fromBin, toBin)` 写入 `<band>` 包络并保证覆盖全时长的空帧，使 `decode()` 为未占用频点生成确定性噪声。
- **时长推断**：`samples = 0` 时取「所有音调终点 `ceil((at+duration)·fs)`」与「频带包络最大时间 `ceil(maxKnotTime·fs)`」的较大值；显式 `samples` 优先。
- **适用边界**：适合纯音、和弦、电子配乐、提示音、节奏与噪声材质；自然中文人声仍需要 TTS/录音或音素-韵律模型，不能仅靠正弦与噪声参数合成。`AudioCodeBuilder` 只是把“计算声源 → 直接生成系数”的路径打通，不包含 TTS。


## 7. 统一文档

`QwenSvgDocument` 位于根包 `fountain::f_qwensvg`（依赖 `base` 与 `image` / `language` / `audio` / `video` 四个子包）。`QwenSvgDocument.parse(text | bytes | Path)` 基于 `f_svg::SvgParser` 解析同一份 SVG，并提供：

- `image(): CodeImage`、`video(): CodeVideo`、`language(): CodeLanguage`、`audio(): ?CodeAudio`、`audios(): ArrayList<CodeAudio>`；
- `summary(): QwenSvgSummary`：记录形状数、分组数、渐变色数、动画数、关键帧规则数、文本数、字形数、音频元素数、余弦帧数、频带数；
- `toSvg(): String`：经 `f_svg::writeSvgString` 序列化；
- `renderFramePng(time, options)`：对指定时刻的合并动画帧做 PNG 渲染。

## 8. 已知限制与取舍

- 官方仓库不含模型权重与推理代码；本模块不生成模型推理结果，只处理代码表征。
- `<band>` 的精确频带划分、随机序列算法与 `bins` 的完整语法未在论文中逐字给出；本模块采用 6.3 节的确定性规范，`CodeAudio` 的解析对字段别名保持宽松。
- CSS 动画求值实现常用变换与数值属性插值，不实现完整 CSS 级联、`transform-origin`、颜色插值或组合 `animation` 的完整 W3C 语义。
- 文本排版由 `f_svg` 的字体能力负责；本模块只提取和修改代码层属性。
- 音频编码不做感知模型（如心理声学掩蔽）；q9 量化与频点选择是直接投影。
- `AudioCodeBuilder` 只计算参数化声源（音调 / 和弦 / 频带噪声），不提供文本转语音或声纹克隆；自然语言人声需外部 TTS/语音模型生成的波形或由模型直接预测谱系数。

## 9. 参考资料

1. [Qwen-SVG GitHub 仓库](https://github.com/QwenLM/Qwen-SVG)
2. [Qwen-SVG Technical Report (PDF)](https://github.com/QwenLM/Qwen-SVG/blob/main/Qwen-SVG-tech-report.pdf)
3. [Qwen-SVG arXiv:2612.15631](https://arxiv.org/abs/2612.15631)
4. [Qwen-SVG 官方博客](https://qwen.ai/blog?id=qwen-svg)
5. [Qwen-SVG 项目主页](https://qwen.ai/blog?id=qwen-svg&show-html=home)
6. [Qwen-SVG 中文 README](https://raw.githubusercontent.com/QwenLM/Qwen-SVG/main/README.zh-CN.md)
7. [Qwen-SVG 英文 README](https://raw.githubusercontent.com/QwenLM/Qwen-SVG/main/README.md)
