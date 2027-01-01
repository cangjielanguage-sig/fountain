# Spec Delta: f-ui/runtime

## ADDED Requirements

### Requirement: 运行期环境更新
系统 SHALL 提供 `UiApp.setEnvironment(dpr!, fontScale!, safeArea!, reduceTransparency!, reduceMotion!)` 与 `UiApp.environment(): UiEnv`：在运行期更新布局环境（DPI、字体缩放、安全区、减少透明/动态效果开关），MUST 校验非法值（非正 dpr/fontScale 或负安全区抛 `UiException(InvalidArgument)`）；环境项实际变化时 MUST 使整棵树的布局与绘制失效（清空缓存的文本布局与文本行，按新环境重新测量、布局与绘制），同时保持节点身份、路径/语义 id 与焦点不变；新环境的值未变化时 MUST 不产生额外布局或绘制工作；更新后下一次 `frame()` MUST 产出对应新环境的几何与像素。

#### Scenario: 更新 DPR 与字体缩放
- **WHEN** 运行中的界面调用 `setEnvironment(dpr: 2.0, fontScale: 1.5, ...)` 后执行下一帧
- **THEN** 环境查询返回新值，带 `vp`/`fp` 尺寸的布局与文本按新换算重新计算并绘制，节点路径与焦点保持

#### Scenario: 更新安全区与无障碍开关
- **WHEN** `safeArea` inset 或 `reduceTransparency` 改变后执行下一帧
- **THEN** 根内容区域与玻璃回退行为随新环境变化

#### Scenario: 非法环境值拒绝
- **WHEN** 传入非正的 `dpr` 或 `fontScale`
- **THEN** 抛出 `UiException(InvalidArgument)`，当前环境保持不变

#### Scenario: 等值更新无额外工作
- **WHEN** 以与当前完全相同的环境值调用 `setEnvironment`
- **THEN** 后续帧返回无工作，布局/绘制计数不增加
