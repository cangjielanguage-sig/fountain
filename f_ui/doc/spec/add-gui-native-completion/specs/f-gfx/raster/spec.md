# Spec Delta: f-gfx/raster

## ADDED Requirements

### Requirement: GPU 真实三角化批次与批量渲染后端
系统 SHALL 将矩形/圆角/路径/描边/图片/文本命令三角化为真实三角形批次（非保守包围盒），携带裁剪矩形与累积透明度；提供 `GpuBatchRasterizer` 实现 `Painter`，消费批次完成带纹理/颜色/裁剪的三角形光栅化，并与 `CpuRasterizer` 在相同场景下像素级一致。

#### Scenario: 三角化编码与双后端像素一致性
- **WHEN** 编码并分别渲染含圆角矩形、填充路径、描边、图片与文本的 DrawScene
- **THEN** 批次顶点/索引随几何复杂度增长且无保守整框；GpuBatchRasterizer 与 CpuRasterizer 的渲染位图在容差内一致

### Requirement: GPU 硬件上下文绑定（OpenGL ES / WebGPU）
系统 SHALL 提供 `EglGlesRenderer`：在 Linux/Android 经 `dlopen`/`dlsym` 绑定 `libEGL` 与 `libGLESv2`，创建离屏上下文与 FBO、编译 GLSL ES 3 着色器、上传批次并回读像素；无可用 EGL 的目标 MUST 回退 CPU 批次渲染并在 `RenderStats.degraded` 标记。系统 SHALL 提供 `WebGpuEncoder` 输出 WGSL 与 `WebGpuUpload`（交错顶点/uint32 索引/纹理/裁剪），供 wasm 宿主绑定 `navigator.gpu` 管线。

#### Scenario: EGL 实际渲染与回退
- **WHEN** 在具备 `libEGL` 的 Linux 环境用 `EglGlesRenderer` 渲染纯色矩形与图片场景并与 `CpuRasterizer` 对照；或在无 EGL 的平台构造该渲染器
- **THEN** 可用时 `degraded=false`、`backendName()=="opengl-es-3"` 且关键像素与 CPU 一致、裁剪与重复渲染生效；不可用时回退 CPU 且 `degraded=true`

### Requirement: WebGPU 帧编码
系统 SHALL 将 `GpuEncodedScene` 转换为 `WebGpuFrame`：包含可用的 WGSL 顶点/片元着色器源码、每批次 8×Float32 交错顶点与 uint32 索引、透明度并入顶点 alpha、纹理/裁剪/包围盒与批次统计；空场景 SHALL 产出 0 绘制且 `bounds` 为空。

#### Scenario: WGSL 与批次缓冲
- **WHEN** 编码含纯色矩形与图片的 DrawScene
- **THEN** 帧含 `@vertex`/`@fragment` 与 uniform/sampler 声明，绘制数为 2，每绘制 4 顶点 6 索引，顶点布局与透明度/纹理引用正确
