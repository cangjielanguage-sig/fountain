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
package fountain::f_ui

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.geom.*
import fountain::f_ui.layout.*
import fountain::f_ui.theme.Theme
import fountain::f_ui.style.*
import fountain::f_ui.animation.*
import fountain::f_ui.reactive.Signal
import fountain::f_ui.widgets.*
import fountain::f_ui.runtime.*

@Test
public class AnimRuntimeTest {
    func opts(reduceMotion!: Bool = false): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 200.0, viewportHeightVp: 120.0,
            reduceMotion: reduceMotion)
    }

    @TestCase
    public func opacityTransitionSettlesAndStopsPainting(): Unit {
        let on = Signal<Bool>(true)
        let app = UiApp({ =>
            Column([], modifier: Modifier.empty().size(Vp(40.0), Vp(40.0))
                .background(Color(1.0, 0.0, 0.0)).opacity(if (on.value) { 1.0 } else { 0.0 })
                .transition(durationMs: 200, easing: EasingKind.Linear))
        }, options: opts())
        app.setClockMs(0)
        app.frame()
        @Assert(nearVal(app.resolvedStyleOf("root").getOrThrow().opacity, 1.0))
        on.value = false
        app.frame()
        @Assert(nearVal(app.resolvedStyleOf("root").getOrThrow().opacity, 1.0))
        @Assert(app.stats().animationsStarted == 1)
        @Assert(app.isAnimating())
        app.advanceClockMs(100)
        app.frame()
        @Assert(nearVal(app.resolvedStyleOf("root").getOrThrow().opacity, 0.5))
        app.advanceClockMs(120)
        app.frame()
        @Assert(nearVal(app.resolvedStyleOf("root").getOrThrow().opacity, 0.0))
        @Assert(!app.isAnimating())
        @Assert(app.stats().animationsCompleted == 1)
        let paints = app.stats().paints
        app.frame()
        app.advanceClockMs(50)
        app.frame()
        @Assert(app.stats().paints == paints)
    }

    @TestCase
    public func transitionInterruptRetargetsFromCurrentValue(): Unit {
        let on = Signal<Bool>(true)
        let app = UiApp({ =>
            Column([], modifier: Modifier.empty().size(Vp(40.0), Vp(40.0))
                .opacity(if (on.value) { 1.0 } else { 0.0 })
                .transition(durationMs: 200, easing: EasingKind.Linear))
        }, options: opts())
        app.setClockMs(0)
        app.frame()
        on.value = false
        app.frame()
        app.advanceClockMs(100)
        app.frame()
        @Assert(nearVal(app.resolvedStyleOf("root").getOrThrow().opacity, 0.5))
        on.value = true
        app.frame()
        @Assert(nearVal(app.resolvedStyleOf("root").getOrThrow().opacity, 0.5))
        app.advanceClockMs(100)
        app.frame()
        let mid = app.resolvedStyleOf("root").getOrThrow().opacity
        @Assert(mid > 0.6 && mid < 0.9)
        app.advanceClockMs(200)
        app.frame()
        @Assert(nearVal(app.resolvedStyleOf("root").getOrThrow().opacity, 1.0))
        @Assert(!app.isAnimating())
    }

    @TestCase
    public func backgroundAndRadiusTransition(): Unit {
        let blue = Signal<Bool>(false)
        let app = UiApp({ =>
            Column([], modifier: Modifier.empty().size(Vp(40.0), Vp(40.0))
                .background(if (blue.value) { Color(0.0, 0.0, 1.0) } else { Color(1.0, 0.0, 0.0) })
                .borderRadius(if (blue.value) { Vp(10.0) } else { Vp(0.0) })
                .transition(durationMs: 100, easing: EasingKind.Linear))
        }, options: opts())
        app.setClockMs(0)
        app.frame()
        blue.value = true
        app.frame()
        app.advanceClockMs(50)
        app.frame()
        let res = app.resolvedStyleOf("root").getOrThrow()
        let bg = res.background.getOrThrow()
        @Assert(nearVal(bg.red, 0.5) && nearVal(bg.blue, 0.5))
        @Assert(nearVal(res.radiusPx, 5.0))
        app.advanceClockMs(80)
        app.frame()
        let end = app.resolvedStyleOf("root").getOrThrow()
        @Assert(nearVal(end.radiusPx, 10.0))
    }

    @TestCase
    public func reduceMotionCompletesImmediately(): Unit {
        let on = Signal<Bool>(true)
        let app = UiApp({ =>
            Column([], modifier: Modifier.empty().size(Vp(40.0), Vp(40.0))
                .opacity(if (on.value) { 1.0 } else { 0.0 })
                .transition(durationMs: 300, easing: EasingKind.EaseInOut))
        }, options: opts(reduceMotion: true))
        app.setClockMs(0)
        app.frame()
        on.value = false
        app.frame()
        @Assert(nearVal(app.resolvedStyleOf("root").getOrThrow().opacity, 0.0))
        @Assert(app.stats().animationsStarted == 0)
        @Assert(!app.isAnimating())
    }

    @TestCase
    public func dialogFadeInDisposeAndDynamicReduceMotion(): Unit {
        let open = Signal<Bool>(false)
        let show = Signal<Bool>(true)
        let app = UiApp({ =>
            Column(if (show.value) {
                [Dialog(open.value, "Title", message: "Msg",
                    modifier: Modifier.empty().size(Vp(120.0), Vp(80.0)))]
            } else {
                Array<Widget>()
            })
        }, options: opts())
        app.setClockMs(0)
        app.frame()
        open.value = true
        app.frame()
        let startOpacity = app.resolvedStyleOf("root/Dialog[0]").getOrThrow().opacity
        @Assert(startOpacity < 0.05)
        @Assert(app.isAnimating())
        app.advanceClockMs(60)
        app.frame()
        let mid = app.resolvedStyleOf("root/Dialog[0]").getOrThrow().opacity
        @Assert(mid > 0.05 && mid < 1.0)
        app.advanceClockMs(300)
        app.frame()
        @Assert(nearVal(app.resolvedStyleOf("root/Dialog[0]").getOrThrow().opacity, 1.0))
        @Assert(!app.isAnimating())
        // 动画中移除节点：清理动画且后续帧不访问已释放节点
        open.value = false
        app.frame()
        open.value = true
        app.frame()
        @Assert(app.isAnimating())
        show.value = false
        app.frame()
        app.advanceClockMs(50)
        app.frame()
        @Assert(!app.isAnimating())
        // 动态开启 reduceMotion 会立即完成进行中的过渡
        show.value = true
        open.value = false
        app.frame()
        open.value = true
        app.frame()
        @Assert(app.isAnimating())
        app.setEnvironment(dpr: 1.0, fontScale: 1.0, safeArea: Insets(), reduceTransparency: false,
            reduceMotion: true)
        app.frame()
        @Assert(!app.isAnimating())
        @Assert(nearVal(app.resolvedStyleOf("root/Dialog[0]").getOrThrow().opacity, 1.0))
    }
}
