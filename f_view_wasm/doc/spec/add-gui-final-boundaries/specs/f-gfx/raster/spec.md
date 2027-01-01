# Spec Delta: f-gfx/raster

## ADDED Requirements

### Requirement: Windows 原生 OpenGL（WGL）Painter
系统 SHALL 在 Windows 目标实现 `EglGlesRenderer` 为基于 WGL 的 OpenGL 离屏渲染后端：动态加载 `opengl32.dll`/`gdi32.dll`/`user32.dll`/`kernel32.dll`，创建隐藏窗口与 WGL 上下文，编译 GLSL 着色器，在 RGBA8 FBO 上绘制批次并用 `glReadPixels` 回读，翻转并反预乘为与 CPU 光栅器一致的位图；`backendName()` MUST 返回 `"opengl-wgl"`，`versionString()` 返回 GL 版本字符串。

#### Scenario: Windows 本机硬件渲染与 CPU 对照
- **WHEN** 在 Windows 本机以 cjcj 编译并运行 `EglGlesBackendTest` 渲染纯色矩形、2×2 蓝色纹理、透明区域、scissor 裁剪与重复渲染
- **THEN** `render` 返回非降级统计，`backendName()=="opengl-wgl"`，纯色与纹理采样点像素与 `CpuRasterizer` 一致，透明区域 alpha 为 0，裁剪外区域保持透明，重复渲染结果一致

### Requirement: 后端不可用降级
系统 SHALL 在 Windows 无法创建 WGL 上下文、缺少 GL 2.0+ 或 FBO 不完整时回退 `GpuBatchRasterizer` 并 `markDegraded` 标记原因，`close()` 释放上下文与窗口资源；非 Windows 非 Linux 目标维持现有降级占位实现。

#### Scenario: 资源释放与降级原因
- **WHEN** 渲染器渲染后调用 `close()` 并再次检查；或强制构造失败路径
- **THEN** 上下文/窗口释放且不崩溃；降级时 `stats.degraded==true` 且 `failureText()` 给出原因字符串

### Requirement: 会话级 GPU 无回归
系统 SHALL 保证 `f_view_core` 的 `SessionOptions(preferGpu: true)` 在 Linux（EGL）与 Windows（WGL）都使用对应硬件后端，既有 f_gfx 与 f_view_core 测试通过。

#### Scenario: f_gfx/f_view_core 回归
- **WHEN** 在 WSL 运行 f_gfx 与 f_view_core 测试、在 Windows 运行 f_gfx 测试
- **THEN** 既有测试全部通过（f_gfx 新增 Windows 后端测试计数增加）
