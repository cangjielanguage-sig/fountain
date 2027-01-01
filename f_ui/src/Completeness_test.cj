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

import std.collection.ArrayList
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
import fountain::f_ui.events.*
import fountain::f_ui.macros.*

@Widget
public func completeBadge(label: String) {
    Text(label, key: "badge")
}

@Test
public class InputViewportTest {
    func opts(w!: Float64 = 160.0, h!: Float64 = 120.0): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: w, viewportHeightVp: h)
    }

    @TestCase
    public func textFieldHorizontalScrollAndPasswordSelection(): Unit {
        let value = Signal<String>("abcdefghijklmnopqrstuvwxyz")
        let app = UiApp({ =>
            Column([TextField(value.value, onChange: { s: String => value.value = s }, key: "tf",
                modifier: Modifier.empty().size(Vp(60.0), Vp(30.0)))],
                modifier: Modifier.empty().size(Vp(60.0), Vp(40.0)))
        }, options: opts())
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Down, 20.0, 12.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 20.0, 12.0))
        app.frame()
        app.dispatchKey(KeyEvent(KeyKind.Down, "End"))
        app.frame()
        let sc = app.inputScrollOf("root/tf").getOrThrow()
        @Assert(sc[0] > 0.0)
        let caret = app.caretRectOf("root/tf").getOrThrow()
        @Assert(caret.x >= 8.0 && caret.x <= 52.0)

        // TextArea 垂直滚动
        let sb = StringBuilder()
        for (i in 0..10) {
            if (i > 0) { sb.append("\n") }
            sb.append("L${i}")
        }
        let longText = sb.toString()
        let area = Signal<String>(longText)
        let app2 = UiApp({ =>
            Column([TextArea(area.value, onChange: { s: String => area.value = s }, key: "ta",
                modifier: Modifier.empty().size(Vp(120.0), Vp(60.0)))])
        }, options: opts(w: 160.0, h: 100.0))
        app2.frame()
        app2.dispatchPointer(PointerEvent(PointerKind.Down, 20.0, 90.0))
        app2.dispatchPointer(PointerEvent(PointerKind.Up, 20.0, 90.0))
        app2.frame()
        let sc2 = app2.inputScrollOf("root/ta").getOrThrow()
        @Assert(sc2[1] > 0.0)
        let caret2 = app2.caretRectOf("root/ta").getOrThrow()
        @Assert(caret2.y >= 8.0 && caret2.y <= 92.0)

        // 密码选区高亮
        let pw = Signal<String>("abcdef")
        let app3 = UiApp({ =>
            Column([TextField(pw.value, onChange: { s: String => pw.value = s }, password: true, key: "pw",
                modifier: Modifier.empty().size(Vp(120.0), Vp(30.0)))])
        }, options: opts(w: 140.0, h: 50.0))
        app3.frame()
        app3.dispatchPointer(PointerEvent(PointerKind.Down, 9.0, 12.0))
        app3.dispatchPointer(PointerEvent(PointerKind.Up, 9.0, 12.0))
        app3.frame()
        app3.dispatchKey(KeyEvent(KeyKind.Down, "ArrowRight", shift: true))
        app3.dispatchKey(KeyEvent(KeyKind.Down, "ArrowRight", shift: true))
        app3.dispatchKey(KeyEvent(KeyKind.Down, "ArrowRight", shift: true))
        app3.frame()
        let bmp = app3.renderToBitmap()
        let px = bmp.pixel(12, 12)
        @Assert(Int64(px.blue) - Int64(px.red) > 20)
        app3.dispatchKey(KeyEvent(KeyKind.Down, "Z", text: "Z"))
        app3.frame()
        @Assert(pw.value == "Zdef")
    }
}

@Test
public class OverlayStackTest {
    func opts(w!: Float64 = 160.0, h!: Float64 = 100.0): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: w, viewportHeightVp: h)
    }

    @TestCase
    public func tooltipTargetWrapperHoverFadeAndHide(): Unit {
        let app = UiApp({ =>
            Column([Tooltip(Button("Hover", key: "btn", modifier: Modifier.empty().size(Vp(60.0), Vp(24.0))),
                "Tip", delayMs: 100, key: "tip")], modifier: Modifier.empty().size(Vp(160.0), Vp(80.0)))
        }, options: opts())
        app.setClockMs(0)
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 20.0, 10.0))
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(false))
        app.advanceClockMs(50)
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(false))
        app.advanceClockMs(60)
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(true))
        let op1 = app.tooltipOpacityOf("root/tip").getOrThrow()
        @Assert(op1 > 0.0 && op1 < 0.5)
        app.advanceClockMs(70)
        app.frame()
        let op2 = app.tooltipOpacityOf("root/tip").getOrThrow()
        @Assert(op2 > op1 && op2 < 1.0)
        app.advanceClockMs(120)
        app.frame()
        @Assert(nearVal(app.tooltipOpacityOf("root/tip").getOrThrow(), 1.0))
        let bmp = app.renderToBitmap()
        @Assert(bmp.pixel(5, 32).alpha > 200u8)
        app.dispatchPointer(PointerEvent(PointerKind.Move, 150.0, 70.0))
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(false))
    }

    @TestCase
    public func zIndexOrdersOverlayPaintAndTopModal(): Unit {
        let openA = Signal<Bool>(true)
        let openB = Signal<Bool>(true)
        let app = UiApp({ =>
            Stack([
                Dialog(openA.value, "A", onClose: { => openA.value = false }, key: "a",
                    modifier: Modifier.empty().size(Vp(100.0), Vp(60.0)).background(Color(1.0, 0.0, 0.0))
                        .zIndex(10)),
                Dialog(openB.value, "B", onClose: { => openB.value = false }, key: "b",
                    modifier: Modifier.empty().size(Vp(100.0), Vp(60.0)).background(Color(0.0, 0.0, 1.0))
                        .zIndex(20))
            ], modifier: Modifier.empty().size(Vp(120.0), Vp(80.0)))
        }, options: opts(w: 120.0, h: 80.0))
        app.frame()
        let bmp = app.renderToBitmap()
        let px = bmp.pixel(50, 30)
        @Assert(px.blue > 200u8 && px.red < 50u8)
        // Esc 先关闭最高 zIndex 的 B
        app.dispatchKey(KeyEvent(KeyKind.Down, "Escape"))
        app.frame()
        @Assert(!openB.value && openA.value)
        let bmp2 = app.renderToBitmap()
        let px2 = bmp2.pixel(50, 30)
        @Assert(px2.red > 200u8 && px2.blue < 50u8)
        app.dispatchKey(KeyEvent(KeyKind.Down, "Escape"))
        app.frame()
        @Assert(!openA.value)
    }
}

@Test
public class DragScrollAdvancedTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 220.0, viewportHeightVp: 120.0)
    }

    @TestCase
    public func horizontalEdgeAutoScrollAcceleratesAndHasInertia(): Unit {
        let rowKids = ArrayList<Widget>()
        for (i in 0..12) {
            rowKids.add(Text("X", key: "c${i}", modifier: Modifier.empty().size(Vp(100.0), Vp(28.0))))
        }
        let app = UiApp({ =>
            Column([ScrollView(Stack([
                Row(rowKids.toArray(), key: "row"),
                Draggable("p", Text("D", modifier: Modifier.empty().size(Vp(20.0), Vp(20.0))), key: "drag",
                    modifier: Modifier.empty().size(Vp(20.0), Vp(20.0)))
            ], modifier: Modifier.empty().size(Vp(1200.0), Vp(40.0))), key: "scroll",
                modifier: Modifier.empty().size(Vp(200.0), Vp(80.0)))])
        }, options: opts())
        app.setClockMs(0)
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Down, 10.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Move, 190.0, 20.0))
        app.frame()
        let o0 = app.scrollOffsetX("root/scroll").getOrThrow()
        @Assert(o0 > 0.0)
        app.advanceClockMs(100)
        app.frame()
        let o1 = app.scrollOffsetX("root/scroll").getOrThrow()
        app.advanceClockMs(100)
        app.frame()
        let o2 = app.scrollOffsetX("root/scroll").getOrThrow()
        app.advanceClockMs(100)
        app.frame()
        let o3 = app.scrollOffsetX("root/scroll").getOrThrow()
        @Assert(o1 > o0 && o2 > o1 && o3 > o2)
        @Assert((o2 - o1) > (o0 - 0.0)) // 占比/加速后单帧步进增大（相对首个位移）
        // 释放后惯性继续滚动并最终停止
        app.dispatchPointer(PointerEvent(PointerKind.Up, 190.0, 20.0))
        app.frame()
        let afterRelease = app.scrollOffsetX("root/scroll").getOrThrow()
        @Assert(afterRelease > o3)
        var last = afterRelease
        for (_ in 0..120) {
            app.advanceClockMs(16)
            app.frame()
            last = app.scrollOffsetX("root/scroll").getOrThrow()
        }
        let settled = app.scrollOffsetX("root/scroll").getOrThrow()
        @Assert(last == settled)
        app.advanceClockMs(16)
        app.frame()
        @Assert(app.scrollOffsetX("root/scroll").getOrThrow() == settled)
    }
}

@Test
public class RadiusAdvancedTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 80.0, viewportHeightVp: 80.0)
    }

    @TestCase
    public func percentAndEllipticalRadii(): Unit {
        let m = Modifier.empty().size(Vp(40.0), Vp(20.0)).background(Color(0.0, 1.0, 0.0))
            .borderRadiusEachPercent(topLeft: 50.0, topRight: 50.0, bottomRight: 50.0, bottomLeft: 50.0)
        let app = UiApp({ => Column([], modifier: m) }, options: opts())
        let bmp = app.renderToBitmap()
        @Assert(bmp.pixel(2, 2).alpha == 0u8)
        @Assert(bmp.pixel(20, 10).green > 200u8 && bmp.pixel(20, 10).alpha > 200u8)
        let res = app.resolvedStyleOf("root").getOrThrow()
        @Assert(res.radiusPercent && nearVal(res.radiusTopLeftPercent, 50.0))
        let e = resolveStyle(RoleStyle(), Modifier.empty().borderRadiusElliptical(topLeftX: Vp(12.0),
            topLeftY: Vp(4.0), topRightX: Vp(12.0), topRightY: Vp(4.0), bottomRightX: Vp(12.0),
            bottomRightY: Vp(4.0), bottomLeftX: Vp(12.0), bottomLeftY: Vp(4.0)), InteractionFlags(),
            Theme.light(), UiEnv(dpr: 2.0))
        @Assert(nearVal(e.radiusTopLeftPx, 24.0) && nearVal(e.radiusTopLeftYPx, 8.0))
    }

    @TestCase
    public func perCornerRadiusTransition(): Unit {
        let on = Signal<Bool>(false)
        let app = UiApp({ =>
            Column([], modifier: Modifier.empty().size(Vp(40.0), Vp(40.0))
                .borderRadiusEach(topLeft: Vp(if (on.value) { 10.0 } else { 0.0 }),
                    topRight: Vp(if (on.value) { 20.0 } else { 0.0 }),
                    bottomRight: Vp(if (on.value) { 30.0 } else { 0.0 }),
                    bottomLeft: Vp(if (on.value) { 40.0 } else { 0.0 }))
                .transition(durationMs: 100, easing: EasingKind.Linear))
        }, options: opts())
        app.setClockMs(0)
        app.frame()
        on.value = true
        app.frame()
        app.advanceClockMs(50)
        app.frame()
        let mid = app.resolvedStyleOf("root").getOrThrow()
        @Assert(nearVal(mid.radiusTopLeftPx, 5.0) && nearVal(mid.radiusTopRightPx, 10.0) &&
            nearVal(mid.radiusBottomRightPx, 15.0) && nearVal(mid.radiusBottomLeftPx, 20.0))
        app.advanceClockMs(60)
        app.frame()
        let end = app.resolvedStyleOf("root").getOrThrow()
        @Assert(nearVal(end.radiusTopLeftPx, 10.0) && nearVal(end.radiusBottomLeftPx, 40.0))
        @Assert(!app.isAnimating())
    }
}

@Test
public class AnimatedAdvancedTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 240.0, viewportHeightVp: 120.0)
    }

    @TestCase
    public func colorTransformSizeInterpolationAndSpring(): Unit {
        let spec = TransitionSpec(durationMs: 200, easing: EasingKind.Linear)
        let toggle = Signal<Bool>(false)
        let app = UiApp({ =>
            Column([
                AnimatedColor(if (toggle.value) { Color(0.0, 0.0, 1.0) } else { Color(1.0, 0.0, 0.0) },
                    { c: Color => Column([], key: "cb", modifier: Modifier.empty().size(Vp(10.0), Vp(10.0)).background(c)) },
                    spec: spec, key: "ac"),
                AnimatedTransform(if (toggle.value) { TransformSpec(translateX: 100.0, scale: 2.0, rotateDeg: 90.0) }
                    else { TransformSpec() },
                    { t: TransformSpec => Column([], key: "tb", modifier: Modifier.empty().size(Vp(10.0), Vp(10.0))
                        .transform(translateX: t.translateX, translateY: t.translateY, scale: t.scale, rotateDeg: t.rotateDeg)) },
                    spec: spec, key: "at"),
                AnimatedSize(if (toggle.value) { 110.0 } else { 10.0 }, if (toggle.value) { 40.0 } else { 20.0 },
                    { w: Float64, h: Float64 => Column([], key: "sb", modifier: Modifier.empty().size(Vp(w), Vp(h))) },
                    spec: spec, key: "as")
            ])
        }, options: opts())
        app.setClockMs(0)
        app.frame()
        toggle.value = true
        app.frame()
        app.advanceClockMs(100)
        app.frame()
        let cb = app.resolvedStyleOf("root/ac/cb").getOrThrow().background.getOrThrow()
        @Assert(nearVal(cb.red, 0.5) && nearVal(cb.blue, 0.5))
        let tb = app.resolvedStyleOf("root/at/tb").getOrThrow().transform.getOrThrow()
        @Assert(nearVal(tb.translateX, 50.0) && nearVal(tb.scale, 1.5) && nearVal(tb.rotateDeg, 45.0))
        let sb = app.nodeBounds("root/as/sb").getOrThrow()
        @Assert(nearVal(sb.width, 60.0) && nearVal(sb.height, 30.0))
        app.advanceClockMs(120)
        app.frame()
        @Assert(!app.isAnimating())

        // 弹簧收敛
        let springTarget = Signal<Float64>(0.0)
        let springSpec = SpringSpec(stiffness: 180.0, damping: 20.0)
        let app2 = UiApp({ =>
            Column([Animated(springTarget.value, { v: Float64 =>
                Column([], key: "box", modifier: Modifier.empty().size(Vp(v), Vp(10.0)))
            }, spring: Some(springSpec), key: "anim")])
        }, options: opts())
        app2.setClockMs(0)
        app2.frame()
        springTarget.value = 100.0
        app2.frame()
        app2.advanceClockMs(16)
        app2.frame()
        let w1 = app2.nodeBounds("root/anim/box").getOrThrow().width
        @Assert(w1 > 0.0 && w1 < 100.0)
        for (_ in 0..400) {
            app2.advanceClockMs(16)
            app2.frame()
        }
        @Assert(nearVal(app2.nodeBounds("root/anim/box").getOrThrow().width, 100.0))
        @Assert(!app2.isAnimating())
    }

    @TestCase
    public func animatedFrameBenchmark(): Unit {
        let target = Signal<Float64>(0.0)
        let spec = TransitionSpec(durationMs: 200, easing: EasingKind.EaseInOut)
        let app = UiApp({ =>
            Column([Animated(target.value, { v: Float64 =>
                Column([], key: "box", modifier: Modifier.empty().size(Vp(max(1.0, v)), Vp(20.0))
                    .background(Color(v / 100.0, 0.2, 0.5)))
            }, spec: spec, key: "anim")])
        }, options: opts())
        app.setClockMs(0)
        app.frame()
        let step = [0]
        let res = runUiBench("ui-animated-frame-16ms", 8.0, { =>
            step[0] += 1
            target.value = if (step[0] % 2 == 0) { 100.0 } else { 0.0 }
            app.advanceClockMs(16)
            app.frame()
        }, runs: 5)
        @Assert(res.passed)
    }
}

@Test
public class CssRtlMacroTest {
    func opts(dir!: LayoutDirection = LayoutDirection.Ltr): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 100.0, viewportHeightVp: 60.0,
            layoutDirection: dir)
    }

    @TestCase
    public func stylesheetVariablesPseudosAndCascade(): Unit {
        let css = """
        /* comment */
        :root { --accent: #ff0000; }
        .btn { background: var(--accent); border-radius: 4px; padding: 2px 4px; }
        .btn:hover { background: #0000ff; }
        #go.btn { color: white !important; opacity: 0.5; }
        """
        let sheet = StyleSheet.parse(css)
        @Assert(sheet.ruleCount() >= 3)
        let normal = sheet.modifierFor("button", "go", "btn", flags: InteractionFlags())
        let rNormal = resolveStyle(RoleStyle(), normal, InteractionFlags(), Theme.light(), UiEnv(dpr: 1.0))
        @Assert(nearVal(rNormal.background.getOrThrow().red, 1.0) && nearVal(rNormal.radiusPx, 4.0))
        @Assert(nearVal(rNormal.foreground.getOrThrow().red, 1.0) && nearVal(rNormal.foreground.getOrThrow().blue, 1.0))
        @Assert(nearVal(rNormal.opacity, 0.5) && nearVal(rNormal.paddingLeftPx, 4.0) && nearVal(rNormal.paddingTopPx, 2.0))
        let hoverMod = sheet.modifierFor("button", "go", "btn", flags: InteractionFlags(hovered: true))
        let rHover = resolveStyle(RoleStyle(), hoverMod, InteractionFlags(hovered: true), Theme.light(), UiEnv(dpr: 1.0))
        @Assert(nearVal(rHover.background.getOrThrow().blue, 1.0))
    }

    @TestCase
    public func rtlMirrorsRowAndTextAlignment(): Unit {
        let app = UiApp({ =>
            Row([
                Text("A", key: "a", modifier: Modifier.empty().size(Vp(40.0), Vp(20.0))),
                Text("B", key: "b", modifier: Modifier.empty().size(Vp(60.0), Vp(20.0)))
            ], modifier: Modifier.empty().size(Vp(100.0), Vp(20.0)))
        }, options: opts(dir: LayoutDirection.Rtl))
        app.frame()
        @Assert(nearVal(app.nodeBounds("root/a").getOrThrow().x, 60.0))
        @Assert(nearVal(app.nodeBounds("root/b").getOrThrow().x, 0.0))
        // 默认文本对齐在 RTL 下靠右：minX 不再贴近左边
        let eng = newUiEngine(family: "Sans")
        let app2 = UiApp({ =>
            Text("A", modifier: Modifier.empty().size(Vp(100.0), Vp(20.0))
                .foreground(Color(0.0, 0.0, 0.0)))
        }, options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 100.0, viewportHeightVp: 20.0,
            textEngine: Some(eng), layoutDirection: LayoutDirection.Rtl))
        let bmp = app2.renderToBitmap()
        var minX = 100
        for (x in 0..100) {
            for (y in 0..20) {
                if (bmp.pixel(x, y).alpha > 0u8 && x < minX) { minX = x }
            }
        }
        @Assert(minX > 50)
    }

    @TestCase
    public func widgetMacroReturnsWidget(): Unit {
        let app = UiApp({ =>
            Column([completeBadge("Hello")], modifier: Modifier.empty().size(Vp(120.0), Vp(40.0)))
        }, options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 120.0, viewportHeightVp: 40.0))
        app.frame()
        var found = false
        for (s in app.semantics()) {
            if (s.label == "Hello") { found = true }
        }
        @Assert(found)
    }

    @TestCase
    public func verticalTextLayoutAndRender(): Unit {
        let eng = newUiEngine(family: "Sans")
        let app = UiApp({ =>
            Column([Text("AB", key: "v", modifier: Modifier.empty().verticalText()
                .foreground(Color(0.0, 0.0, 0.0)))],
                modifier: Modifier.empty().size(Vp(100.0), Vp(100.0)))
        }, options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 100.0, viewportHeightVp: 100.0,
            textEngine: Some(eng)))
        app.frame()
        let res = app.textResultOf("root/v").getOrThrow()
        let lay = res.layout.getOrThrow()
        @Assert(lay.writingMode.toString() == "Vertical")
        @Assert(lay.height > lay.width)
        let bmp = app.renderToBitmap()
        var minX = 100
        var maxX = 0
        var minY = 100
        var maxY = 0
        for (x in 0..100) {
            for (y in 0..100) {
                if (bmp.pixel(x, y).alpha > 0u8) {
                    if (x < minX) { minX = x }
                    if (x > maxX) { maxX = x }
                    if (y < minY) { minY = y }
                    if (y > maxY) { maxY = y }
                }
            }
        }
        @Assert(maxY - minY > maxX - minX && maxY > minY)
    }
}
