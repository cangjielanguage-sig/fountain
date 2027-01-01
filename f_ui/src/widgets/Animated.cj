/*
Copyright (c) 2027 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/
package fountain::f_ui.widgets

import fountain::f_gfx.geom.Color
import fountain::f_ui.style.TransformSpec
import fountain::f_ui.animation.*

/** 声明式插值包装：target 变化时把当前显示值按 spec 缓动（或按 spring 弹簧）到新目标，并用插值调用 builder 重建子控件。 */
public func Animated(target: Float64, builder: (Float64) -> Widget,
    spec!: TransitionSpec = TransitionSpec(durationMs: 200, easing: EasingKind.EaseInOut),
    spring!: Option<SpringSpec> = None, key!: String = ""): Widget {
    Widget(WidgetKind.Animated, key: key, animatedTarget: target, animatedSpec: Some(spec),
        animatedBuilder: Some(builder), animatedMode: "float", animatedSpring: spring)
}

/** 颜色动画包装：逐通道 RGB(A) 插值。 */
public func AnimatedColor(target: Color, builder: (Color) -> Widget,
    spec!: TransitionSpec = TransitionSpec(durationMs: 200, easing: EasingKind.EaseInOut),
    key!: String = ""): Widget {
    Widget(WidgetKind.Animated, key: key, animatedSpec: Some(spec), animatedMode: "color",
        animatedColorTarget: Some(target), animatedColorBuilder: Some(builder))
}

/** Transform 动画包装：逐分量插值 translate/scale/rotate。 */
public func AnimatedTransform(target: TransformSpec, builder: (TransformSpec) -> Widget,
    spec!: TransitionSpec = TransitionSpec(durationMs: 200, easing: EasingKind.EaseInOut),
    key!: String = ""): Widget {
    Widget(WidgetKind.Animated, key: key, animatedSpec: Some(spec), animatedMode: "transform",
        animatedTransformTarget: Some(target), animatedTransformBuilder: Some(builder))
}

/** 尺寸动画包装：宽高双分量插值。 */
public func AnimatedSize(targetW: Float64, targetH: Float64, builder: (Float64, Float64) -> Widget,
    spec!: TransitionSpec = TransitionSpec(durationMs: 200, easing: EasingKind.EaseInOut),
    key!: String = ""): Widget {
    Widget(WidgetKind.Animated, key: key, animatedSpec: Some(spec), animatedMode: "size",
        animatedSizeTargetW: targetW, animatedSizeTargetH: targetH, animatedSizeBuilder: Some(builder))
}
