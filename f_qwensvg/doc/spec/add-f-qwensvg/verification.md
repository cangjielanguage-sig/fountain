# Verification: add-f-qwensvg

校验日期：2026-12-19。按 `openspec-verify-change` 的三个维度核验实现与规划产物的一致性。

## 1. Completeness（完整性）

- **Task Completion**：`openspec instructions apply --change add-f-qwensvg --json` 显示 23/23 任务完成（`progress.complete = total = 23`，`remaining = 0`）。每个任务在 `tasks.md` 中注明的验证方式均已执行：
  - `f_qwensvg` clean 构建：`cjpm clean && cjpm build` 成功；清理无用函数/导入后 `cjpm build` 再次成功，`f_qwensvg/src` 无 warning。
  - `f_qwensvg` 全量测试：`cjpm test` 通过，TOTAL 55、PASSED 55、SKIPPED 0、ERROR 0、FAILED 0。
  - `f_svg` 回归：`cjpm test` 通过，TOTAL 1242、PASSED 1242、SKIPPED 0、ERROR 0、FAILED 0（`f_svg` 源码未修改）。
  - `openspec validate add-f-qwensvg --strict`：`Change 'add-f-qwensvg' is valid`。
- **Spec Coverage**：五份 delta 规格共 19 条 ADDED 需求，全部有对应实现与测试文件：

| Capability | 需求数 | 实现落点 | 测试落点 |
|---|---|---|---|
| `qwensvg-document` | 5 | `QwenSvgDocument.cj`、`QwenSvgSummary.cj`、`QwenSvgException.cj` | `QwenSvgDocument_test.cj`、`QwenSvgException_test.cj` |
| `code-image` | 3 | `CodeImage.cj` | `CodeImage_test.cj` |
| `code-video` | 4 | `CssAnimation.cj`、`CssTransform.cj`、`CodeVideo.cj` | `CssAnimation_test.cj`、`CodeVideo_test.cj` |
| `code-language` | 3 | `CodeLanguage.cj` | `CodeLanguage_test.cj` |
| `code-audio` | 7（拆分后 9 条需求头，含场景） | `CodeAudio.cj`、`CodeAudioParser.cj`、`CodeAudioDct.cj` | `CodeAudioParser_test.cj`、`CodeAudioDct_test.cj`、`CodeAudioEncode_test.cj` |

- **Scenario Coverage**：delta 中每个 `#### Scenario:` 均由上表测试或用例中的断言覆盖（混合文档摘要、非法 XML、PNG 魔数、按 id 编辑与越界异常、关键帧解析与非法值、steps(1,end)/steps(2,end)/transform 插值、采样不修改原文、SMIL 叠加、duration 有限/无限、排版提取与改写、字形与笔顺顺序、笔顺指引 SVG、音频别名/默认值/非法配置/多段 bins/包络插值/权重公式/单帧与重叠相加/确定性噪声/峰值限幅/WAV 头与样本编码/MDCT 往返/maxBins/打包/序列化往返）。

## 2. Correctness（正确性）

- **Requirement Implementation Mapping**：每条需求均有可观察行为支撑，关键断言与实测一致：
  - 频点中心频率实测 `binFrequency(21) = 335.9375 Hz`、`binFrequency(0) = 7.8125 Hz`（按 `(k+1/2)·f_s/(2N)` 公式）。
  - 单帧合成逐点等于 `ψ(r,k)`（误差 < 1e-9）；两帧重叠相加在重叠区等于两帧之和。
  - 编码→解码往返对单频点纯音误差峰值 < 0.12（实际测试通过）；序列化后重新解析再解码同样通过。
  - WAV 长度 `44 + samples·2`，RIFF/WAVE/fmt/data 块与 16-bit 符号编码测试通过。
- **Scenario Correctness**：所有场景在 `cjpm test` 中实际执行并断言通过，未使用跳过或占位测试。
- **一致性修正**：实现过程中将规格中 `steps(1,end)` 场景与频点中心频率示例修正为与标准 CSS 语义 / 公式一致的数值（见最终 specs）。

## 3. Coherence（一致性）

- **Design Adherence**：`design.md` D1–D8 与代码一致：
  - D1 视图共享 `SvgDocument`；D2 `SvgTimeline` 快照 + CSS 叠加；D3 手写 CSS 扫描器；D4 transform 同构插值；D5 C-DCT 按论文公式与规范音频格式；D6 MDCT 分析 + q9 量化 + 16 帧分组；D7 `QwenSvgException` 分类与路径；D8 每类测试 + 小 N 公式对照。
- **Code Pattern Consistency**：遵循仓库既有风格——包名 `fountain::f_qwensvg`、一公开类型一文件、`internal` 辅助、`*_test.cj` 测试、`Apache-2.0` 版权头、LF 换行、中英文 README 成对；`cjpm.toml` 与 `f_chart` 同构；根 `.modules` 与根 `cjpm.toml` 已登记。
- **Scope Coherence**：未修改 `f_svg` / `f_base` 公开 API；未修改聚合根 shim；未引入第三方依赖；未提交构建产物与日志。

## 4. 发现项

- CRITICAL：0
- WARNING：0
- SUGGESTION：1 —— 官方尚未公开 `<audio>` 完整属性表与 JS 解码器源码，当前规范格式与别名兼容基于技术报告推导并在 `docs/Qwen-SVG技术文档.md` 6.3 节显式记录；后续若官方发布解码器，可据此校准属性名、频带划分与噪声 PRNG（不影响现有测试与 API 契约）。
