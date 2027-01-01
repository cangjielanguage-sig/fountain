# Spec Delta

## Purpose

定义 `f_gfx` 的液态玻璃（Liquid Glass）渲染原语：背景抓取、模糊与着色、圆角裁剪、边缘高光、折射/透镜位移接口与混合，以及质量档位、降级、缓存和性能基准；阶段 0 CPU 光栅交付磨砂玻璃子集，完整折射/动态高光由阶段 5.2 GPU 后端实现。

## ADDED Requirements

### Requirement: 玻璃效果原语与后端中立

系统 MUST 提供 `GlassEffect`（绘制场景中的玻璃效果指令/effect pass）：接收目标形状（圆角矩形或路径）、背景区域与参数（模糊半径、tint/vibrancy、折射强度、边缘高光强度、质量档位、可选 elevation），并可写入写时复制的 `DrawScene`；场景 MUST 可被检查且不依赖 CPU 光栅；MUST NOT 把「液态玻璃」写死成控件或主题语义（主题/角色样式由 `f_ui` 声明）；负模糊半径、非法质量档位等参数 MUST 拒绝。

#### Scenario: 场景构造与检查

- **WHEN** 在 `DrawScene` 中添加一个圆角矩形 `GlassEffect` 而不执行光栅
- **THEN** 场景构造成功，可读取其形状、参数与版本号

#### Scenario: 写时复制

- **WHEN** 修改场景中玻璃效果的 tint 生成新场景
- **THEN** 旧场景的玻璃参数与输出不变，新场景仅该效果变化

#### Scenario: 非法参数

- **WHEN** 传入 `blur = -1` 或未知质量档位
- **THEN** 返回明确 `GfxException(InvalidArgument)`，不生成场景节点

### Requirement: 背景抓取与前后景分离

玻璃效果 MUST 只抓取并处理目标表面/背景层中**已绘制的内容**（不包含玻璃自身，也不包含其后绘制的前景内容）；抓取 MUST 遵守当前裁剪栈、坐标变换与 DPR；玻璃区域外像素 MUST 保持不变；玻璃上方的文本/图标/子节点 MUST 在玻璃之后绘制且保持清晰，不因 backdrop 模糊而被模糊；嵌套玻璃的背景抓取深度 MUST 有可配置上限（默认 1），超限 MUST 降级或拒绝并标记 `degraded`。

#### Scenario: 只模糊背景

- **WHEN** 先绘制棋盘格背景，再绘制玻璃层，再在玻璃上绘制清晰文本
- **THEN** 玻璃区域内背景被模糊，区域内文本边缘保持清晰，区域外棋盘格不变

#### Scenario: 裁剪栈生效

- **WHEN** 在裁剪矩形内绘制玻璃效果
- **THEN** 背景抓取与合成均被同一裁剪矩形裁剪

#### Scenario: 嵌套深度超限

- **WHEN** 玻璃内部再嵌套玻璃且深度超过配置上限
- **THEN** 内层降级为磨砂/不透明或拒绝，`RenderStats.degraded` 为 true，不崩溃

### Requirement: CPU 磨砂玻璃子集

阶段 0 CPU 光栅 MUST 实现磨砂玻璃子集：backdrop 模糊（可分离高斯或等价近似）+ tint/vibrancy 着色 + 圆角裁剪 + 边缘高光（渐变或描边实现）；该子集 MUST 不要求折射位移；输出 MUST 确定性（同输入两次渲染逐字节一致）；相同参数下模糊后背景区域应有平滑过渡、tint 改变区域颜色、圆角外透明、高光沿边缘分布。

#### Scenario: 模糊平滑

- **WHEN** 对黑白棋盘格背景以模糊半径 6 绘制磨砂玻璃
- **THEN** 玻璃区域内相邻黑白块的边界出现灰度过渡，区域外棋盘格保持锐利

#### Scenario: 着色

- **WHEN** 对白色背景应用蓝色 tint 的磨砂玻璃
- **THEN** 玻璃区域像素整体偏蓝且仍为半透明混合结果

#### Scenario: 圆角与高光

- **WHEN** 绘制圆角半径 8 的玻璃区域并开启高光
- **THEN** 圆角外像素透明，圆角/边缘内侧出现比中心更亮的高光过渡

#### Scenario: 确定性

- **WHEN** 以相同场景连续渲染两次
- **THEN** 两次输出位图逐字节一致

### Requirement: 折射、动态高光与降级接口

`GlassEffect` MUST 接受折射强度与高光强度参数；完整折射/透镜位移（按圆角轮廓高度场或位移映射偏移 backdrop 采样）与动态高光 MUST 由阶段 5.2 GPU 后端实现；CPU 后端收到高质量/折射请求时 MUST 降级为磨砂子集并设置 `degraded` 标志，不得输出错误像素或崩溃；`refraction = 0` 且 `highlight = 0` MUST 等价于纯磨砂玻璃。

#### Scenario: CPU 请求完整效果降级

- **WHEN** 在 CPU 后端设置 `quality = High` 与 `refraction > 0`
- **THEN** 渲染成功，输出与同等参数的磨砂子集一致，`degraded = true`

#### Scenario: 关闭折射与高光

- **WHEN** 设置 `refraction = 0, highlight = 0`
- **THEN** 输出与磨砂玻璃子集逐字节一致

#### Scenario: GPU 完整效果契约

- **WHEN** 后端实现并声明支持完整玻璃效果（GPU），使用 `refraction > 0`
- **THEN** 圆角边缘附近的 backdrop 采样发生透镜位移（与位移映射/轮廓一致），高光随光照/边缘变化（阶段 5.2 验收）

### Requirement: 质量档位与可访问性回退

系统 MUST 提供质量档位（至少 `Off` / `Low` / `Medium` / `High`）与不透明回退开关：`Off` 或调用方要求不透明回退（对应系统「减少透明效果」）时 MUST 输出不透明表面而不执行 backdrop 抓取/模糊；`Low`/`Medium` 在 CPU 上 MUST 可运行磨砂子集；`High` 在 CPU 上 MUST 降级并标记；所有档位 MUST NOT 崩溃或泄漏离屏资源。

#### Scenario: 关闭效果

- **WHEN** 设置 `quality = Off`
- **THEN** 玻璃区域输出不透明填色，不抓取背景，统计中无玻璃模糊耗时

#### Scenario: 减少透明效果回退

- **WHEN** 调用方传入不透明回退开关
- **THEN** 输出与 `Off` 一致的不透明表面并忽略折射/高光/模糊参数

#### Scenario: 低档位可运行

- **WHEN** 设置 `quality = Low` 与任意合法参数
- **THEN** 在 CPU 后端完成渲染且 `degraded` 不因质量档位本身触发

### Requirement: 缓存、上限与离屏资源

玻璃效果 MUST 复用离屏/缓存/资源体系：背景快照或模糊结果 MUST 按 `(背景内容签名, 区域, 模糊半径, tint/vibrancy 参数, DPR)` 缓存，相同键 MUST 命中且不重复模糊；背景内容或参数变化 MUST 失效；缓存 MUST 有容量/字节上限与淘汰；模糊半径、离屏字节、嵌套深度 MUST 有可配置上限，超限 MUST 降级或明确拒绝；离屏层/缓存条目释放 MUST 走引用计数与确定性释放。

#### Scenario: 缓存命中

- **WHEN** 连续两次渲染背景签名与参数相同的玻璃区域
- **THEN** 第二次命中缓存，玻璃模糊阶段耗时/计数不增加

#### Scenario: 参数变化失效

- **WHEN** 修改模糊半径或 tint 后重新渲染
- **THEN** 缓存未命中并重新生成结果

#### Scenario: 超限降级

- **WHEN** 请求的模糊半径或离屏内存超过配置上限
- **THEN** 按策略降低半径/质量或拒绝并标记，不无界分配内存

### Requirement: 玻璃性能基准与诊断

系统 MUST 为玻璃效果提供固定基准：CPU 磨砂子集在单线程 `-O2`、headless 下，256×256 圆角玻璃区域（模糊半径 12）每帧 ≤ 8 ms；基准 MUST 同时报告质量档位与降级状态；`RenderStats` MUST 记录玻璃阶段的背景抓取/模糊/着色/高光耗时、缓存命中/未命中与 `degraded`；玻璃基准不得导致既有 §4.3/§4.5 基准回归；完整玻璃的 GPU 基准在阶段 5.2 验收。

#### Scenario: CPU 磨砂基准

- **WHEN** 在固定场景运行玻璃基准（`-O2` 单线程）
- **THEN** 报告中位数 ≤ 8 ms 且通过

#### Scenario: 统计包含玻璃阶段

- **WHEN** 开启诊断并渲染玻璃效果
- **THEN** `RenderStats` 可读取玻璃各阶段耗时、缓存命中与降级标志

#### Scenario: 既有基准不回归

- **WHEN** 加入玻璃实现后重新运行 2D/3D 既有基准
- **THEN** 原预算全部通过，无性能回归
