# 细横画丢失（「框」字笔画不完整）修复验证

## 问题

深色总览按钮「打开对话框」中「框」字笔画不完整（外框上横与「王」的细横缺失）。经对比 PIL/FreeType 渲染与项目 `GlyphRasterizer` 的 14px 输出，逐轮廓排查确认：

- `TrueTypeFont` 解析出的 3 条轮廓 104 个点与字体原始 glyf 数据逐点一致，问题不在解析。
- 原栅格化每个像素行只在行中心 y+0.5 处取 1 条扫描线求水平覆盖率。14px 下「框」的细横画高度约 0.7~0.8px，且恰好落在两条扫描线中心之间，单条采样线完全错开 → 整段横画 alpha 为 0。

## 修复（`f_font/src/glyph/GlyphRaster.cj`）

- 每个像素行改为 8 条纵向子扫描线（`y = bandTop + (sy + 0.5) / 8`）分别求交、排序、按非零环绕累加水平覆盖率，最后除以 8 得到像素面积近似。
- 每行先筛出与行带 `[ry, ry+1]` 相交的候选边（`rowEdges`），子扫描线只在候选边内求交，控制开销。
- 结果：14px「框」位图与 PIL（FreeType）逐行对比基本一致（细横画补全，抗锯齿更平滑）。

## 新增回归测试

`f_font/src/Glyph_test.cj`：`rasterizerKeepsThinHorizontalStrokeBetweenRows` 构造 1000upem 下高 36 单位（14px 时约 0.5px）的细横矩形，恰好跨两行像素中心之间，断言两行都有非零 alpha（旧实现两行均为 0）。

## 实测

- WSL `cjpm test`（f_font）：37/37 通过（含基准 `glyph-raster-32` 预算 0.5ms）；f_ui：118/118 通过。
- wasm 自测：WSL 24/24、5/5、36/36、截图 10/10、CSP 6/6；Windows Chrome 24/24、5/5、36/36、截图经 WSL Pillow 校验 10/10。
- 基线更新：`browser_app.mjs` 快照哈希 → `e41e6370…`；`verify_screenshots.py` demo Canvas 哈希 WSL `ab28650b…` / Windows `87db25ec…`。
- 截图重生成：四张 `docs/gui-showcase*-wasm*.png`；Windows 原生窗口截图确认「打开对话框」的「框」笔画完整；Linux/Windows 示例均重新构建。
