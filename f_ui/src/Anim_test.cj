/*
Copyright (c) 2027 WuJingrun（吴京润）
Licensed under the Apache License, Version 2.0 (the "License");
*/
package fountain::f_ui

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_ui.animation.*
import fountain::f_ui.layout.*

@Test
public class AnimTest {
    @TestCase
    public func easingBoundariesAndInterpolation(): Unit {
        for (e in [EasingKind.Linear, EasingKind.EaseIn, EasingKind.EaseOut, EasingKind.EaseInOut,
            EasingKind.CubicBezier(0.42, 0.0, 0.58, 1.0)]) {
            @Assert(applyEasing(e, 0.0) == 0.0)
            @Assert(applyEasing(e, 1.0) == 1.0)
            let mid = applyEasing(e, 0.5)
            @Assert(mid >= 0.0 && mid <= 1.0)
        }
        let v = lerpFloat(1.0, 3.0, 0.5)
        @Assert(v == 2.0)
        @Assert(applyEasing(EasingKind.CubicBezier(0.42, 0.0, 0.58, 1.0), 0.5) > 0.4)
        var bad = false
        try {
            cubicBezierAt(-1.0, 0.0, 0.5, 1.0, 0.5)
        } catch (e: UiException) {
            bad = true
        }
        @Assert(bad)
        let spec = TransitionSpec(durationMs: 200, easing: EasingKind.EaseInOut)
        @Assert(spec.durationMs == 200 && spec.easing.toString() == "EaseInOut")
        @Assert(SpringSpec().stiffness > 0.0)
        @Assert(MotionTokens().normal.durationMs == 200)
    }
}
