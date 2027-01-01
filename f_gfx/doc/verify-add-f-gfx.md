# add-f-gfx 验证报告（opsx:verify 口径）

- 变更：`add-f-gfx`（`f_gfx` 渲染内核）
- 验证时间：2026-12-30
- 证据来源：`cjpm test`（47/47 通过）、`cjpm test --filter "GfxBenchTest" --show-all-output`（5 项基准预算全过）、`openspec validate add-f-gfx --strict`（valid）
- 产物：proposal / specs（7 个 delta spec，共 55 条 ADDED Requirement）/ design / tasks（65 条，全部勾选）

## Summary

| Dimension | Status |
| --- | --- |
| Completeness | 65/65 tasks, 55 reqs |
| Correctness | 55/55 ADDED reqs mapped to code + tests（静态核对与测试证据，无自动化映射工具） |
| Coherence | Design 决策 D1–D15 已遵循；D2 依赖偏差已回写 design.md「实现偏差与落地记录」 |

## Spec Coverage（按子包）

- geometry（5 条）：`geom/Units.cj`、`Math2.cj`、`Math3.cj`、`Color.cj`、`Path.cj`；测试 `GfxGeomTest` 8 例（单位换算与 `.vp/.deg` 字面量、Rect/Transform2D 组合与奇异求逆、Mat4/四元数/平面射线/视锥、Color 互转与裁剪、路径命令/自适应扁平化/弧/变换）。
- shapes（7 条）：`shapes/Shapes2D.cj`、`Shapes3D.cj`、`Mesh.cj`；测试 `GfxShapesTest` 6 例（2D 图元与曲线、3D 多面体与曲面、材质分离与网格缓存、Points/Line/Sprite 校验）。
- raster（11 条）：`raster/Scene.cj`（CoW、Canvas、命令）、`Rasterizer.cj`（填充/描边/渐变/裁剪/图层/阴影/效果组/图片/九宫格/文本/增量/诊断）、`Cache.cj`、`Glass.cj`；测试 `GfxRasterTest` 10 例（场景 CoW、圆角与退化、AA 与描边、渐变、裁剪图层、阴影效果组图片、文本与降级上限、增量逐字节一致、玻璃、缓存淘汰）。
- glass（7 条）：`raster/Glass.cj`、`Rasterizer.cj:drawGlass`；测试 `glassFrostedSubsetAndDegrade`、`contentCacheEvictionAndGlassCacheEdge`（背景抓取/前景清晰、圆角裁剪、高光、High/refraction 降级标记、Off/opaqueFallback 不抓背景、模糊半径与嵌套深度上限、缓存键命中/失效）。
- scene3d（8 条）：`scene3d/Scene3D.cj`；测试 `GfxScene3DTest` 6 例（相机/投影、深度与正交、着色与线框、节点树图层裁剪、点线精灵与半透明排序、Canvas 嵌入/裁剪/离屏上限降级）。
- png（4 条）：`png/Png.cj`；测试 `GfxPngTest` 6 例（结构/确定性、RGB/灰度、filter 0–4、PLTE+tRNS、错误映射、安全上限与预算）。
- performance（5 条）：`bench/GfxBench_test.cj`；实测（WSL Ubuntu-24.04，cjc 1.3.0-alpha.20261231001009，`-O2` 单线程 headless）：`2d-typical-1024` 8.33/8.62 ms、`2d-hover-dirty` 0.13/1.62 ms、`2d-text-scroll-line` 0.09/0.10 ms、`glass-frosted-256` 3.26/3.51 ms、`3d-sphere-4k-512` 15.08/15.32 ms（均达标）。

## Design Adherence

- D1 子包结构与无环依赖、D3 单位/路径、D4 图元、D5 场景与光栅、D6 3D、D7 PNG、D8 性能口径、D9–D14 行为：按设计实现。
- D2 依赖偏差（`f_base` 在本机 SDK 编译失败，`f_gfx` 改为仅标准库 + `stdx.compress.zlib`）已写入 design.md「实现偏差与落地记录」，属已回写的设计决策，不作为遗留矛盾。
- D15 液态玻璃：阶段 0 仅交付原语 + CPU 磨砂子集 + 降级/回退/上限/缓存/诊断；完整折射与动态高光留阶段 5.2。

## Issues

- CRITICAL：无。
- WARNING：无。
- SUGGESTION：
  1. `f_base` 等 path 依赖待 SDK/上游修复后评估是否接入（当前零依赖对 wasm 与构建稳定性更有利，可在下一里程碑复评）。
  2. 基准测试中位数判定在共享高负载机器上偶有抖动（本次测量时机器 load average 约 19 仍有 2× 余量）；可在 CI 固定独占 runner 或允许重试一次。
  3. 3D 光栅全屏裁剪（`clipRect`）仍逐像素清屏；后续可改为按脏区/边界处理。

## Final Assessment

无 CRITICAL 问题；3 条 SUGGESTION。可归档。
