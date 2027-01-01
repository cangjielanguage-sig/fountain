# Spec Delta: f-gfx/transform

## Purpose

定义 `f_gfx` 的仿射变换组命令契约。

## ADDED Requirements

### Requirement: 仿射变换组命令
系统 SHALL 提供 `CommandKind.TransformGroup`、`TransformGroupSpec(rect, transform: Transform2D, children, opacity)` 与 `Canvas.transformGroup(rect, transform, children, opacity!)`；`CpuRasterizer` MUST 将子命令按局部坐标绘制到 `rect` 尺寸的离屏位图，再以逆变换对目标像素双线性采样合成，支持 `opacity`，奇异矩阵时安全跳过，并累计 `RenderStats.offscreenPeakBytes`（超限标记降级）。

#### Scenario: 平移缩放旋转合成
- **WHEN** 10×10 红色矩形分别以 `translate(20,30)`、`scale(2,2)` 变换，20×10 蓝色矩形以 `rotate(π/2).then(translate(30,10))` 变换并渲染
- **THEN** 目标位图在平移/缩放/旋转后的对应像素出现颜色且原位置为空；`TransformGroupSpec` 的 `bounds()` 返回变换后的包围盒

#### Scenario: 组透明度与奇异矩阵
- **WHEN** 变换组 opacity=0.5，或以 `scale(0,0)` 奇异矩阵执行
- **THEN** 合成结果 alpha 约为一半；奇异矩阵不绘制且不抛异常
