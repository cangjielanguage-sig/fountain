# Proposal: add-gui-native-completion

## Why

补齐上一轮明确标注为“简化/子集/仅抽象”的剩余能力：CSS 常用子集、GSUB 连字/简化 Bidi/竖排堆叠、GPU 批次保守四边形且 CPU 仍是唯一渲染后端、无障碍统一内存接口尚未接各系统原生 API。

## What Changes

- CSS：@media/@supports/@layer、calc()/min()/max()/clamp()、属性选择器/兄弟组合器/:not/:nth-child/:is/:where、rgb()/rgba()/hsl()、CSS 继承（color/font）与自动样式解析 `StyleSheet.modifierForElement`，并在 f_ui 中支持样式表集成入口。
- 文本：GSUB 支持 script/feature 选择与 type 1 single + type 4 ligature 多 lookup 顺序应用；UAX#9 风格 Bidi（显式嵌入 LRE/RLE/LRO/RLO/PDF、弱类型/中性处理、奇偶层重排）；竖排解析 vhea/vmtx 纵向 advance，非 CJK 字形 90° 旋转及竖排布局/组装。
- GPU：GpuCommandEncoder 真实三角化圆角/路径/描边/文本 quad（不再用保守包围盒），跟踪裁剪栈与图层透明度；新增 `GpuBatchRasterizer` 作为消费批次的第二渲染后端（纹理/颜色/三角形光栅化），并与 CPU 光栅结果对照验证。
- 无障碍原生桥：`PlatformAccessibility` 增加可用原生通告的驱动实现：wasm DOM ARIA 语义树/aria-live 播报；Apple 垫片 NSAccessibility/UIAccessibility 通知；Windows `NotifyWinEvent`；Linux X11 无障碍属性/AT-SPI 通知适配；Android/Harmony 内存记录保持对齐并由测试验证协议。
- 文档/技能/验证同步。

## Impact

- `f_ui`、`f_font`、`f_gfx`、`f_view_core`、`f_view`、`f_view_wasm`；所有新增能力附确定性测试与各端构建验证。
