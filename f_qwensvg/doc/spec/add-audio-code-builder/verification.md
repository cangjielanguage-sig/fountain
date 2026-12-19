# Verification: add-audio-code-builder

校验日期：2026-12-19。按 `openspec-verify-change` 的 Completeness / Correctness / Coherence 三个维度核验。

## 1. Completeness（完整性）

- **Task Completion**：`openspec instructions apply --change add-audio-code-builder --json` 显示 11/11 任务完成（`remaining = 0`）。
- **TDD 证据**：
  - Red：先以公开 API 骨架 + `AudioCodeBuilder_test.cj` 运行 `cjpm test`，新增 9 个用例全部失败/报错（`未实现` / 断言失败），既有 55 个用例保持通过（TOTAL 64，PASSED 55，ERROR 8，FAILED 1）。
  - Green：实现 `AudioCodeBuilder.cj` 后全量 `cjpm test` 通过：TOTAL 64，PASSED 64，SKIPPED 0，ERROR 0，FAILED 0。
- **Spec Coverage**：delta `specs/code-audio/spec.md` 共 6 条 ADDED 需求、9 个场景，全部有实现与测试落点（`AudioCodeBuilder.cj` / `AudioCodeBuilder_test.cj`）：

| 需求 | 测试场景（`AudioCodeBuilder_test`） |
|---|---|
| AudioCodeBuilder 构造与默认值 | `defaultEmptyBuild`、`rejectsInvalidArguments` |
| 音调、和弦与频带参数校验 | `rejectsInvalidArguments` |
| 解析投影生成音调 | `singleToneProjectsToTargetBin`、`amplitudeAndGainAffectLevel`、`repeatedBuildIsDeterministic` |
| 和弦叠加 | `chordContainsAllComponents` |
| 频带噪声与时长推断 | `bandNoiseOnly`、`bandBoundsRoundTrip`（含显式 `samples`） |
| `<audio>` 序列化往返 | `combinedSerializationRoundTrip` |

- **验证命令**：
  - `openspec validate add-audio-code-builder --strict` → `Change 'add-audio-code-builder' is valid`（无 warning）。
  - `f_qwensvg` `cjpm test` → 64/64 通过；`f_qwensvg/src` 无 warning。
  - `git diff -- f_svg` 为空；`f_svg` 未修改，沿用 `add-f-qwensvg` 的 1242/1242 回归结果；本次 `f_qwensvg` 构建同时编译了 `f_svg` 依赖。

## 2. Correctness（正确性）

- **Requirement Implementation Mapping**：
  - 构造默认与校验：`AudioCodeBuilder.init` 校验采样率 / 窗长 / samples / maxBins / 阈值；`addTone` / `addChord` / `addBandNoise` 校验频率 Nyquist、时间、幅度、增益、频带 index 与边界，统一抛 `InvalidArgument`。
  - 解析投影：`build()` 预计算 `ψ(r,k)` 表，逐帧求解析信号（含 5 ms 线性淡入淡出）并直接投影 `a_k=(2/N)Σ x(t_r)ψ(r,k)`，无 PCM 缓冲；q9 量化、`maxBins` 截断、16 帧分组增益与 `CodeAudio.encode` 规则一致。
  - 实测断言：750 Hz 单音调（`f_s1=16000, N=16` 的频点 1）解码后频点 1 非零、与 750 Hz 正弦相关度 > 0.85、RMS > 0.05；250 Hz + 2750 Hz 和弦在部分帧同时含频点 0 与 5，两频率相关度均 > 0.5；幅度 0.5 + −6 dB 的 RMS 比例为 0.15–0.35；仅频带噪声推断 640 采样并确定性解码。
  - 序列化：`AudioCodeBuilder.toSvg()` 与 `build().toSvg()` 一致，重新解析后采样率、窗长、声明采样点数、帧数、频带数一致。
- **Scenario Coverage**：delta 的 9 个场景全部由上表用例执行并断言通过，无跳过或占位测试。

## 3. Coherence（一致性）

- **Design Adherence**：`design.md` D1–D8 与代码一致（解析投影而非 PCM 预合成；5 ms 淡入淡出；基函数表预计算；复用 encode 量化/分组规则；空帧 + `<band>` 表达噪声；时长推断；`InvalidArgument` 校验；小窗长相关度测试）。
- **Code Pattern Consistency**：公开类单独文件、内部辅助 `private`/`internal`、`Apache-2.0` 版权头、LF 换行；测试位于 `*_test.cj`；文档中出现的公开符号均可在 `src/` 找到声明；未修改既有 `CodeAudio` API 行为，未引入第三方依赖。
- **Scope Coherence**：未修改 `f_svg` / `f_base`；未改动聚合根 shim。

## 4. 发现项

- CRITICAL：0
- WARNING：0
- SUGGESTION：1 —— `AudioCodeBuilder` 当前仅提供正弦音调、和弦与频带噪声三类计算声源；自然中文人声仍需 TTS / 语音克隆或由模型直接预测帧系数，文档已在技术文档 6.6 节与已知限制中写明。
