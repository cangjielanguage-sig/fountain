# Spec Delta: f-gfx/raster

## ADDED Requirements

### Requirement: GPU 批编码抽象与 Painter 多后端
系统 SHALL 提供 `GpuCommandEncoder.encode(scene)`，把 `DrawScene` 的矩形/圆角/路径/图片/文本等命令转换为 `GpuDrawBatch`（顶点、索引、纹理/颜色/批次统计，包含裁剪与层不透明度的近似边界），并与 `Painter` 接口保持 CPU `CpuRasterizer` 兼容；编码 MUST 对空场景产出 0 批且不崩溃，并对 `TransformGroup`/`EffectGroup` 递归编码子命令。

#### Scenario: 场景批编码统计
- **WHEN** 编码含填充矩形、圆角矩形、描边路径、图片与文本 run 的 DrawScene
- **THEN** 返回的批次包含正数顶点/索引与对应 draw call 分类统计，包围盒覆盖场景 bounds；空场景返回空批次
