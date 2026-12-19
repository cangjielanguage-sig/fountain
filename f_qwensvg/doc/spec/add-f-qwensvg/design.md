# Design: add-f-qwensvg

## Context

fountain 已有 `f_svg`（SVG 解析、类型化 DOM、序列化、渲染、`SvgTimeline` SMIL 动画）与 `f_base`（异常基类）。Qwen-SVG 官方仅公开技术报告、README 与展示样例，没有可直接复用的解析 / 动画 / 音频解码实现。本变更在 `f_qwensvg` 中实现 Qwen-SVG 纯代码表征的语义层；动机见 `proposal.md`，行为契约见 `specs/` 下五个规格。

## Goals / Non-Goals

**Goals**

1. 一份 SVG 文档统一解析四类代码，视图互不干扰，可序列化往返。
2. 复用 `f_svg` 的文档模型、解析、渲染、SMIL 时间线，不复制 DOM、不重写 XML/SVG。
3. CSS `@keyframes` 求值与 SMIL 叠加，按时刻得到可渲染帧。
4. CodeAudio 严格按论文公式实现 C-DCT 解码，并提供 MDCT 分析与 q9 编码回路。
5. 所有公开行为有单元测试，`cjpm test` 全绿。

**Non-Goals**

- 不实现模型推理 / 训练，不下载或依赖权重。
- 不实现完整 CSS 级联、`transform-origin`、颜色插值、`@media` 动画。
- 不实现心理声学编码、多声道音频、MP3/AAC 封装。
- 不修改 `f_svg` / `f_base` 公开 API，不新增第三方依赖。

## Architecture

```
QwenSvgDocument（统一入口）
 ├── CodeImage   → f_svg DOM 索引与编辑；f_svg::renderToPng 渲染
 ├── CodeVideo   → CssAnimation/CssTransform 解析求值 + f_svg::SvgTimeline
 ├── CodeLanguage→ f_svg DOM 中 <text> 与 data-glyph 分组提取
 └── CodeAudio   → CodeAudioParser + CodeAudioDct + WAV 输出
```

- 包名 `fountain::f_qwensvg`，`output-type = "dynamic"`；`cjpm.toml` 与 `f_chart` 同构；依赖仅 `f_base`、`f_svg`。
- 源文件按公开类型一类一文件；辅助实现 `internal`。
- 注册：根 `cjpm.toml` 增加 path 依赖，根 `.modules` `[include]` 增加 `f_qwensvg`；聚合根 shim 与 `src/` 不动。

## Decisions

### D1. 语义视图共享同一 `SvgDocument`，不复制

`CodeImage` / `CodeLanguage` 直接持有文档引用，`CodeVideo` 额外缓存解析后的 CSS 动画集与 `SvgTimeline`，`CodeAudio` 持有从 `<audio>` 解析出的帧与包络列表并在序列化时写回规范格式；查询实时遍历 DOM，编辑直接改 `SvgElement` 属性。理由：避免双份状态漂移；`f_svg` 的 `attributes` 已是唯一事实源。替代方案（各视图解析成独立模型再合并写回）成本高且易丢未知属性，不采用。

### D2. CodeVideo 在 SMIL 快照上叠加 CSS 动画

`f_svg::SvgTimeline` 只处理 SMIL，不解释 `<style>`。`sample(t)` 先调用 `SvgTimeline(document).sample(t)` 得到 SMIL 快照（克隆），再对快照中的目标元素应用 CSS 关键帧插值后的 `transform` / `opacity` 等属性，最后返回新 `SvgDocument`。理由：复用已验证的 SMIL 引擎；原文档不变。取舍：SMIL 与 CSS 同属性冲突时 CSS 最后写入（符合浏览器中 CSS 动画通常覆盖表现属性的直觉）。

### D3. CSS 解析器与求值器自研手写扫描器

`f_svg::CssStyleSheet` 不解析 `@keyframes` 与 `animation*`。本模块在 `CssAnimation.cj` 中用字符扫描解析 `<style>`：先抽取 `@keyframes` 块，再解析普通规则块。选择器支持 `#id`、`.class`、`tag`、`tag.class`、`#id.class` 与逗号列表；含组合符取最后简单选择器。时间函数实现 `linear`、四个 CSS 缓动预设（三次贝塞尔 + 牛顿/二分求解）与 `steps(n, end|start)`。理由：需求覆盖面可控，避免正则回溯与解析歧义；非法值抛 `InvalidAnimation`。

### D4. `transform` 按同名函数列表插值

把 `transform` 拆成函数列表 `(name, args)`；两侧函数数量与名称一致时逐参数线性插值，否则按离散关键帧取起点 / 终点。理由：关键帧两端通常同构（如 `translate(2px,-54px)` → `translate(2px,0px)`）；对 `matrix` / `rotate` / `scale` / `skew` 通用。

### D5. C-DCT 严格按论文公式，规范格式兼容别名

- 基函数、窗、中心频率、q9 权重逐字对应技术报告公式 (1)–(3)；帧起点 `(hopIndex-1)·N`，`hopIndex = round(at·fs/N)`。
- 官方未公开 `<audio>` 完整属性表与 JS 解码器；模块定义规范格式（`data-sr` / `data-samples` / `data-n` / `data-profile` / `gainDb` / `at` / `gainOffsetDb` / `bins` / `<band index env>`），解析兼容常见别名，序列化写规范名。该决策与限制记录在技术文档 6.3 节与 README。
- `bins` 段语法：`起始频点:系数1,系数2,...`，最多 16 个系数，段间空白或分号；解析时排序并校验 `[0,N)` 与 `[-9,9]`。
- 背景噪声：频带默认把 `N` 个频点均分 11 段，可用 `from` / `to` 覆盖；用固定 LCG（种子来自 `data-noise-seed`，默认 0）生成 `[-1,1]` 权重，乘以 `10^(db/20)`，叠加到主系数为零的频点。理由：论文未给出随机序列算法与频带边界，确定性方案可测试、可复现。

### D6. 编码器采用 MDCT 分析 + q9 量化

`a_k=(2/N)Σ x[r]ψ(r,k)` 与合成基函数互为转置缩放，满足标准 MDCT 正交关系；每 16 帧一组取组内最大帧幅度对应整数 dB 为 `gainDb`，帧幅度 dB 为 `g_m`，`gainOffsetDb = g_m - gainDb`；`|q| = min(9, round(9·sqrt(|a|/10^{g_m/20})))`。理由：与式 (3) 互逆，保证 `encode → decode` 可还原；不追求最高压缩率。

### D7. 异常与错误语义

`QwenSvgException` 继承 `f_base::BaseException`，带 `kind` 与 `path`；解析 `f_svg::SvgException` 包装为 `ParseError`；编辑参数越界 / 非法为 `InvalidAttribute` 或 `InvalidArgument`；音频解析 / 数值错误为 `InvalidAudio`；动画解析错误为 `InvalidAnimation`；字形辅助错误为 `InvalidLanguage`。只读查询（`glyphByCharacter` 等）未命中返回 `None`，不抛异常。

### D8. 测试策略

每个公开类配 `*_test.cj`；使用内嵌最小 SVG 文本，不读外部文件、不联网；音频测试用小 `N`（如 4、8）与解析公式对照，编码测试验证往返误差阈值；PNG 测试只断言魔数与确定性；schema 校验用 `openspec validate --strict`。

## Risks / Trade-offs

- **[论文公式与官方 JS 解码器细节可能有出入]** → 严格按论文公式实现并在文档注明规范来源；公式与测试一一对应，便于后续按官方解码器校准。
- **[Cangjie std 数学函数或 Float64 行为差异]** → 实现前用 `cangjie-coding` 知识库确认 `sin` / `cos` / `pow` / `round` / `sqrt` / `log10` 等 API，类型以编译器为准；必要时用 `Float64` 扩展函数替代。
- **[CSS 解析覆盖面有限]** → 明确支持的语法子集并忽略未知属性写入 warnings；核心示例（`.kf_*`、`translate`、`steps(1,end)`、无限循环）有测试覆盖。
- **[SVG `<audio>` 在 f_svg 解析中被安全过滤或告警]** → 先写探测测试确认未知元素保留；若被默认策略移除，向用户报告并评估 `f_svg` 选项（不擅自改 `f_svg` 公开 API）。
- **[WSL 构建环境耗时或失败]** → 按仓库既有 WSL 配方执行 `cjpm build` / `cjpm test`；失败先排除环境与语法问题，不伪造进度。

## Migration Plan

纯新增，无迁移。合并后调用方在自身 `cjpm.toml` 增加 `f_qwensvg` 依赖即可；发布时随 fountain 模块一起登记。

## Open Questions

无阻塞问题。以下可在实现后按官方后续公开资料校准，不改变本变更规格：官方 JS 解码器的噪声 PRNG、`<audio>` 真实属性名、`<band>` 频带边界算法。
