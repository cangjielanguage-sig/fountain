# Spec Delta: f-ui/style

## Purpose

补充 `Modifier.transform` 样式契约。

## ADDED Requirements

### Requirement: 2D 变换样式
系统 SHALL 提供 `Modifier.transform(translateX, translateY, scale, rotateDeg)`（平移单位 vp、缩放必须 >0 否则抛 `UiException`、旋转单位度）与 `TransformSpec`，解析到 `ResolvedStyle.transform`；绘制时 MUST 以节点中心为支点组合 平移→缩放→旋转→平移 并发出 `transformGroup` 命令渲染子树，透明度与既有样式一致。

#### Scenario: CSS translate/scale/rotate 渲染
- **WHEN** 20×10 红块平移 (15,10)、10×10 蓝块缩放 2 倍、40×10 绿块旋转 90 度并分别渲染
- **THEN** 平移后 (25,15) 为红且 (5,5) 透明；缩放后 (12,12) 为蓝且 (25,25) 透明；旋转后 (20,20) 为绿且 (5,5) 透明
