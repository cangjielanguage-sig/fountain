# add-f-font 验证报告（opsx:verify 口径）

- 变更：`add-f-font`（`f_font` 字体与文本内核）
- 验证时间：2027-01-01
- 证据：`f_font` 24/24 测试通过、`f_gfx` 47/47 回归通过、4 项基准全部达标（`glyph-raster-32` 0.025/0.035 ms ≤0.5；`shape-layout-1000cjk` 0.223/0.288 ms ≤8；重复 0.199/0.262 ms ≤8；`glyph-cache-lookup-1000` 0.012/0.012 ms ≤1）；`openspec validate add-f-font --strict` 通过。

## Summary

| Dimension | Status |
| --- | --- |
| Completeness | 48/48 tasks, 26 reqs |
| Correctness | 26/26 ADDED reqs 在代码与测试中有落点 |
| Coherence | 设计 D1–D12 遵循；偏差（`engine` 子包、`cjk-version` 1.3.0、`BasicShaper` 未登记族异常、缺失字形不栅格化、位图上限定为 4M 像素等）已回写 design.md「实现偏差与落地记录」 |

## Spec Coverage（按能力）

- `f-font/ttf`（6 条）：`ttf/FontError.cj`、`FontReader.cj`、`TrueTypeFont.cj`；测试 `TtfTest`（解析/错误分类、cmap 4/12/双表/字形数组/超 BMP/不支持格式、度量/hmtx 尾部复用/OS/2/ kern、简单/曲线/复合偏移/缩放/2×2/循环引用/深度上限、FontLimits 与损坏单字形）。
- `f-font/shaping`（4 条）：`font/FontRegistry.cj`、`shape/Shaping.cj`；测试 `ShapingTest`（注册与字重/斜体选择、回退链顺序与全缺失、逐码点整形/kerning/letterSpacing/度量、样式校验）。
- `f-font/layout`（5 条）：`layout/TextLayout.cj`；测试 `LayoutTest`（断行机会、CJK 禁则与回退、贪心换行与超长硬断、显式换行与空白、几何/缺失/确定性、自定义 `TextShaper`）。
- `f-font/raster`（5 条）：`glyph/GlyphRaster.cj`；测试 `GlyphTest`（覆盖率/AA/孔洞/y 翻转/空字形/确定性、尺寸量化与缓存键、缓存上限/淘汰/单条超限、`TextRun` 组装位置/多行/缺失字形、`f_gfx` Canvas 集成与 `skippedGlyphs`）与 `EngineTest`。
- `f-font/performance`（6 条）：`FontBench_test.cj`、`FontStats`；测试 `FontBenchTest` 与 `EngineTest`（预算断言、报告字段与非门禁标记、统计字段、诊断开关零更新、重复调用稳定）。

## Design Adherence

- D1–D12 实现；偏差项已记录：`engine` 子包；`TextLayout` 合并原 `LineBreaker`；禁则回退策略；`GlyphRasterizer` 4M 像素上限；`TextRunBuilder` 缺失字形 `bitmap=None`；`cjc-version` 按用户要求为 1.3.0（全仓模块统一）。
- 依赖仅 `f_gfx`；不依赖 `f_base` / `f_svg` / `std.fs`；`f_gfx` 公开 API 未改动。

## Issues

- CRITICAL：无。
- WARNING：无。
- SUGGESTION：
  1. `std.time.MonoTime` 与 `f_gfx` 依赖链（`stdx.compress.zlib`）在 wasm/cjcj 的可用性待 wasm 里程碑实测；必要时计时改为注入。
  2. `name` 表自动族名发现、CFF/OTF 与复杂整形按设计留待后续；`TextShaper` 接口已就绪。
  3. 基准在共享高负载机器上可能有抖动，建议 CI 独占 runner。

## Final Assessment

无 CRITICAL 问题；3 条 SUGGESTION。可归档。
