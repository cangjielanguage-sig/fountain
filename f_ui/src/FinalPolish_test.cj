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

@Test
public class TransformHitTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 120.0, viewportHeightVp: 80.0)
    }

    @TestCase
    public func translatedButtonHitsAndClicksAtVisualPosition(): Unit {
        let clicks = [0]
        let app = UiApp({ =>
            Column([Button("T", onClick: { => clicks[0] += 1 }, key: "btn",
                modifier: Modifier.empty().size(Vp(40.0), Vp(20.0)).transform(translateX: 50.0, translateY: 30.0))],
                modifier: Modifier.empty().size(Vp(120.0), Vp(80.0)))
        }, options: opts())
        app.frame()
        // 视觉矩形 (50,30)-(90,50)
        @Assert(app.hitTest(70.0, 40.0) == Some("root/btn"))
        @Assert(app.hitTest(10.0, 10.0) != Some("root/btn"))
        app.dispatchPointer(PointerEvent(PointerKind.Down, 70.0, 40.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 70.0, 40.0))
        app.frame()
        @Assert(clicks[0] == 1)
        // 原布局位置不触发
        app.dispatchPointer(PointerEvent(PointerKind.Down, 10.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 10.0, 10.0))
        app.frame()
        @Assert(clicks[0] == 1)
    }

    @TestCase
    public func scaledAndRotatedButtonHitMapping(): Unit {
        // 缩放 0.5：20x20 以中心 (10,10) 缩为 (5,5)-(15,15)
        let sClicks = [0]
        let appS = UiApp({ =>
            Column([Button("S", onClick: { => sClicks[0] += 1 }, key: "btn",
                modifier: Modifier.empty().size(Vp(20.0), Vp(20.0)).transform(scale: 0.5))],
                modifier: Modifier.empty().size(Vp(120.0), Vp(80.0)))
        }, options: opts())
        appS.frame()
        @Assert(appS.hitTest(10.0, 10.0) == Some("root/btn"))
        @Assert(appS.hitTest(2.0, 2.0) != Some("root/btn"))
        @Assert(appS.hitTest(18.0, 18.0) != Some("root/btn"))
        appS.dispatchPointer(PointerEvent(PointerKind.Down, 10.0, 10.0))
        appS.dispatchPointer(PointerEvent(PointerKind.Up, 10.0, 10.0))
        appS.frame()
        @Assert(sClicks[0] == 1)

        // 旋转 90 度：40x10 绕中心 (20,5) 变为 x∈[10,20], y∈[-15,25]
        let rClicks = [0]
        let appR = UiApp({ =>
            Column([Button("R", onClick: { => rClicks[0] += 1 }, key: "btn",
                modifier: Modifier.empty().size(Vp(40.0), Vp(10.0)).transform(rotateDeg: 90.0))],
                modifier: Modifier.empty().size(Vp(120.0), Vp(80.0)))
        }, options: opts())
        appR.frame()
        @Assert(appR.hitTest(15.0, 10.0) == Some("root/btn"))
        @Assert(appR.hitTest(35.0, 5.0) != Some("root/btn"))
        appR.dispatchPointer(PointerEvent(PointerKind.Down, 15.0, 10.0))
        appR.dispatchPointer(PointerEvent(PointerKind.Up, 15.0, 10.0))
        appR.frame()
        @Assert(rClicks[0] == 1)
    }
}

@Test
public class GlyphTextSelectionTest {
    func glyphOpts(w!: Float64 = 200.0, h!: Float64 = 120.0): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: w, viewportHeightVp: h,
            textEngine: Some(newUiEngine(family: "Sans")))
    }

    @TestCase
    public func proportionalAdvanceClickDragAndCaretRect(): Unit {
        let value = Signal<String>("中文A")
        let app = UiApp({ =>
            Column([TextField(value.value, onChange: { s: String => value.value = s }, key: "tf",
                modifier: Modifier.empty().size(Vp(160.0), Vp(40.0)))])
        }, options: glyphOpts())
        app.frame()
        // 字号 16px：中=16px、文=16px、A=8px，内边距 8
        // 点击 中/文 边界 x = 8 + 16 = 24
        app.dispatchPointer(PointerEvent(PointerKind.Down, 24.0, 16.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 24.0, 16.0))
        app.frame()
        let caret1 = app.caretRectOf("root/tf").getOrThrow()
        @Assert(nearVal(caret1.x, 24.0) && nearVal(caret1.y, 8.0))
        @Assert(nearVal(caret1.height, 22.4))
        app.dispatchKey(KeyEvent(KeyKind.Down, "X", text: "X"))
        app.frame()
        @Assert(value.value == "中X文A")
        // 拖选 "文"：x 从 8+16+8=32（中之后 X 是 9.6? 重新从 "中文A" 开始测）
        value.value = "中文A"
        app.frame()
        // 重新点击末尾并拖到中间
        app.dispatchPointer(PointerEvent(PointerKind.Down, 40.0, 16.0))
        app.dispatchPointer(PointerEvent(PointerKind.Move, 8.0 + 16.0, 16.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 8.0 + 16.0, 16.0))
        app.frame()
        app.dispatchKey(KeyEvent(KeyKind.Down, "Z", text: "Z"))
        app.frame()
        @Assert(value.value == "中ZA")
        // 点击首个字符左侧，光标回到 0
        app.dispatchPointer(PointerEvent(PointerKind.Down, 9.0, 16.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 9.0, 16.0))
        app.frame()
        @Assert(nearVal(app.caretRectOf("root/tf").getOrThrow().x, 8.0))
    }

    @TestCase
    public func passwordMapsRunesToStars(): Unit {
        let value = Signal<String>("中文")
        let app = UiApp({ =>
            Column([TextField(value.value, onChange: { s: String => value.value = s }, password: true, key: "pw",
                modifier: Modifier.empty().size(Vp(160.0), Vp(40.0)))])
        }, options: glyphOpts())
        app.frame()
        // 星号按缺失字形 glyph0 宽度 0.6em=9.6px；点击第 2 个星号中心左侧落在 rune 1（中之后）
        let caret = app.caretRectOf("root/pw").getOrThrow()
        @Assert(nearVal(caret.x, 8.0))
        app.dispatchPointer(PointerEvent(PointerKind.Down, 8.0 + 12.0, 16.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 8.0 + 12.0, 16.0))
        app.frame()
        let caret2 = app.caretRectOf("root/pw").getOrThrow()
        @Assert(nearVal(caret2.x, 8.0 + 9.6))
        app.dispatchKey(KeyEvent(KeyKind.Down, "Y", text: "Y"))
        app.frame()
        @Assert(value.value == "中Y文")
    }

    @TestCase
    public func multilineLineHeightAndVerticalMoveByGlyphWidth(): Unit {
        let value = Signal<String>("中\n文")
        let app = UiApp({ =>
            Column([TextArea(value.value, onChange: { s: String => value.value = s }, key: "ta",
                modifier: Modifier.empty().size(Vp(160.0), Vp(80.0)))])
        }, options: glyphOpts())
        app.frame()
        // 第二行行盒 y=8+22.4=30.4；点击第二行末尾 x=8+16
        app.dispatchPointer(PointerEvent(PointerKind.Down, 24.0, 35.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 24.0, 35.0))
        app.frame()
        let c2 = app.caretRectOf("root/ta").getOrThrow()
        @Assert(nearVal(c2.x, 24.0) && nearVal(c2.y, 8.0 + 22.4))
        // 上移：目标行末 x=24 → 第一行末（字节 3）
        app.dispatchKey(KeyEvent(KeyKind.Down, "ArrowUp"))
        app.frame()
        let c1 = app.caretRectOf("root/ta").getOrThrow()
        @Assert(nearVal(c1.x, 24.0) && nearVal(c1.y, 8.0))
        app.dispatchKey(KeyEvent(KeyKind.Down, "Q", text: "Q"))
        app.frame()
        @Assert(value.value == "中Q\n文")
    }
}

@Test
public class TooltipHoverAutoTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 100.0, viewportHeightVp: 40.0)
    }

    @TestCase
    public func hoverDelayLeaveCancelPressHideAndReenter(): Unit {
        let app = UiApp({ =>
            Row([
                Text("x", modifier: Modifier.empty().size(Vp(70.0), Vp(10.0))),
                Tooltip(false, "Tip", delayMs: 200, hover: true, key: "tip",
                    modifier: Modifier.empty().size(Vp(80.0), Vp(24.0)))
            ])
        }, options: opts())
        app.setClockMs(0)
        app.frame()
        // 移入触发区
        app.dispatchPointer(PointerEvent(PointerKind.Move, 80.0, 10.0))
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(false))
        app.advanceClockMs(100)
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(false))
        // 提前移出：取消计时
        app.dispatchPointer(PointerEvent(PointerKind.Move, 5.0, 5.0))
        app.frame()
        app.advanceClockMs(200)
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(false))
        // 再次移入并等待到期：可见且右溢出翻转到左边缘
        app.dispatchPointer(PointerEvent(PointerKind.Move, 80.0, 10.0))
        app.frame()
        app.advanceClockMs(250)
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(true))
        let bmp = app.renderToBitmap()
        @Assert(bmp.pixel(5, 5).alpha > 0u8)
        // 移出触发区立即隐藏
        app.dispatchPointer(PointerEvent(PointerKind.Move, 5.0, 5.0))
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(false))
        // 移入后按下立即隐藏；指针留在触发区内推进时间也不复现
        app.dispatchPointer(PointerEvent(PointerKind.Move, 80.0, 10.0))
        app.frame()
        app.advanceClockMs(250)
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(true))
        app.dispatchPointer(PointerEvent(PointerKind.Down, 80.0, 10.0))
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(false))
        app.advanceClockMs(400)
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(false))
        // 移出再进入重新计时
        app.dispatchPointer(PointerEvent(PointerKind.Up, 80.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Move, 5.0, 5.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 80.0, 10.0))
        app.frame()
        app.advanceClockMs(250)
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(true))
    }
}

@Test
public class DragAutoScrollTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 200.0, viewportHeightVp: 140.0)
    }

    @TestCase
    public func dragNearScrollViewEdgeAutoScrollsAndDropsOnRevealedTarget(): Unit {
        let dropped = Signal<String>("")
        let rows = ArrayList<Widget>()
        rows.add(Draggable("payload", Text("D", modifier: Modifier.empty().size(Vp(180.0), Vp(30.0))),
            key: "drag", modifier: Modifier.empty().size(Vp(180.0), Vp(30.0))))
        for (i in 0..9) {
            rows.add(DropTarget(Text("T", modifier: Modifier.empty().size(Vp(180.0), Vp(30.0))),
                onDrop: { ev: DragEvent => dropped.value = ev.targetKey }, key: "drop${i}",
                modifier: Modifier.empty().size(Vp(180.0), Vp(30.0))))
        }
        let app = UiApp({ =>
            ScrollView(Column(rows.toArray()), key: "scroll", modifier: Modifier.empty().size(Vp(200.0), Vp(80.0)))
        }, options: opts())
        app.frame()
        @Assert(app.scrollOffset("root").getOrThrow() == 0.0)
        // 按下拖拽源中心 (90,15)，拖到容器底部边缘区 (50,75)
        app.dispatchPointer(PointerEvent(PointerKind.Down, 90.0, 15.0))
        app.dispatchPointer(PointerEvent(PointerKind.Move, 50.0, 75.0))
        app.frame()
        let off1 = app.scrollOffset("root").getOrThrow()
        @Assert(off1 > 0.0)
        // 逐帧继续自动滚动到底
        for (_ in 0..40) {
            app.advanceClockMs(16)
            app.frame()
        }
        let maxOff = app.scrollOffset("root").getOrThrow()
        @Assert(maxOff > off1 && nearVal(maxOff, 220.0))
        // 释放：此时最底部的 drop8 已滚入视口并位于指针下
        app.dispatchPointer(PointerEvent(PointerKind.Up, 50.0, 75.0))
        app.frame()
        @Assert(dropped.value == "drop8")
        let after = app.scrollOffset("root").getOrThrow()
        app.advanceClockMs(16)
        app.frame()
        @Assert(app.scrollOffset("root").getOrThrow() == after)
    }

    @TestCase
    public func dragOverListEdgeScrollsAndMiddleStops(): Unit {
        let items = ArrayList<ListItem>()
        for (i in 0..100) { items.add(ListItem("k${i}", "Item ${i}")) }
        let app = UiApp({ =>
            Column([
                Draggable("p", Text("D", modifier: Modifier.empty().size(Vp(60.0), Vp(20.0))),
                    key: "drag", modifier: Modifier.empty().size(Vp(60.0), Vp(20.0))),
                List(items.toArray(), key: "list", modifier: Modifier.empty().size(Vp(200.0), Vp(80.0)))
            ])
        }, options: opts())
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Down, 30.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Move, 100.0, 95.0))
        app.frame()
        let off1 = app.scrollOffset("root/list").getOrThrow()
        @Assert(off1 > 0.0)
        app.advanceClockMs(16)
        app.frame()
        let off2 = app.scrollOffset("root/list").getOrThrow()
        @Assert(off2 > off1)
        // 移到列表中部：离开边缘后进入惯性衰减，最终停止
        app.dispatchPointer(PointerEvent(PointerKind.Move, 100.0, 55.0))
        app.frame()
        let mid = app.scrollOffset("root/list").getOrThrow()
        for (_ in 0..80) {
            app.advanceClockMs(16)
            app.frame()
        }
        let settled = app.scrollOffset("root/list").getOrThrow()
        @Assert(settled >= mid)
        app.advanceClockMs(16)
        app.frame()
        @Assert(app.scrollOffset("root/list").getOrThrow() == settled)
        app.dispatchPointer(PointerEvent(PointerKind.Up, 100.0, 55.0))
        app.frame()
    }
}

@Test
public class PerCornerRadiusTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 60.0, viewportHeightVp: 60.0)
    }

    @TestCase
    public func asymmetricCornerFillAndStyleResolution(): Unit {
        let m = Modifier.empty().size(Vp(40.0), Vp(40.0)).background(Color(1.0, 0.0, 0.0))
            .borderRadiusEach(topLeft: Vp(20.0), topRight: Vp(0.0), bottomRight: Vp(0.0), bottomLeft: Vp(0.0))
        let app = UiApp({ => Column([], modifier: m) }, options: opts())
        let bmp = app.renderToBitmap()
        // 左上角圆角区域未填充；其余三角保持矩形
        @Assert(bmp.pixel(2, 2).alpha == 0u8)
        @Assert(bmp.pixel(37, 2).red > 200u8 && bmp.pixel(37, 2).alpha > 200u8)
        @Assert(bmp.pixel(2, 37).red > 200u8 && bmp.pixel(2, 37).alpha > 200u8)
        @Assert(bmp.pixel(37, 37).red > 200u8 && bmp.pixel(37, 37).alpha > 200u8)
        let res = app.resolvedStyleOf("root").getOrThrow()
        @Assert(nearVal(res.radiusTopLeftPx, 20.0) && nearVal(res.radiusTopRightPx, 0.0) &&
            nearVal(res.radiusBottomRightPx, 0.0) && nearVal(res.radiusBottomLeftPx, 0.0))
        // 统一 borderRadius 仍写四角
        let r2 = resolveStyle(RoleStyle(), Modifier.empty().borderRadius(Vp(10.0)), InteractionFlags(),
            Theme.light(), UiEnv(dpr: 1.0))
        @Assert(nearVal(r2.radiusPx, 10.0) && nearVal(r2.radiusTopLeftPx, 10.0) &&
            nearVal(r2.radiusTopRightPx, 10.0) && nearVal(r2.radiusBottomRightPx, 10.0) &&
            nearVal(r2.radiusBottomLeftPx, 10.0))
    }

    @TestCase
    public func oversizedCornerRadiiClampLikeCss(): Unit {
        let m = Modifier.empty().size(Vp(20.0), Vp(20.0)).background(Color(0.0, 0.0, 1.0))
            .borderRadiusEach(topLeft: Vp(30.0), topRight: Vp(30.0), bottomRight: Vp(30.0), bottomLeft: Vp(30.0))
        let app = UiApp({ => Column([], modifier: m) }, options: opts())
        let bmp = app.renderToBitmap()
        // 半径被 clamp 到 10：边角透明、中心填充
        @Assert(bmp.pixel(1, 1).alpha == 0u8)
        @Assert(bmp.pixel(10, 10).blue > 200u8 && bmp.pixel(10, 10).alpha > 200u8)
    }
}

@Test
public class AnimatedWrapperTest {
    func opts(reduce!: Bool = false): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 240.0, viewportHeightVp: 120.0,
            reduceMotion: reduce)
    }

    @TestCase
    public func interpolationSettlesAndStopsFrames(): Unit {
        let target = Signal<Float64>(0.0)
        let spec = TransitionSpec(durationMs: 200, easing: EasingKind.EaseInOut)
        let app = UiApp({ =>
            Column([
                Animated(target.value, { v: Float64 =>
                    Column([], key: "box", modifier: Modifier.empty().size(Vp(v), Vp(20.0)))
                }, spec: spec, key: "anim")
            ])
        }, options: opts())
        app.setClockMs(0)
        app.frame()
        @Assert(nearVal(app.nodeBounds("root/anim/box").getOrThrow().width, 0.0))
        target.value = 100.0
        app.frame()
        // 启动帧仍显示旧值
        @Assert(nearVal(app.nodeBounds("root/anim/box").getOrThrow().width, 0.0))
        @Assert(app.isAnimating())
        app.advanceClockMs(100)
        app.frame()
        @Assert(nearVal(app.nodeBounds("root/anim/box").getOrThrow().width, 50.0))
        app.advanceClockMs(100)
        app.frame()
        @Assert(nearVal(app.nodeBounds("root/anim/box").getOrThrow().width, 100.0))
        @Assert(!app.isAnimating())
        @Assert(app.stats().animationsStarted == 1 && app.stats().animationsCompleted == 1)
        // settled 后空闲帧不重绘
        let paints = app.stats().paints
        app.frame()
        app.advanceClockMs(16)
        app.frame()
        @Assert(app.stats().paints == paints)
    }

    @TestCase
    public func retargetFromCurrentAndReduceMotionJumps(): Unit {
        let target = Signal<Float64>(0.0)
        let spec = TransitionSpec(durationMs: 200, easing: EasingKind.EaseInOut)
        let app = UiApp({ =>
            Column([
                Animated(target.value, { v: Float64 =>
                    Column([], key: "box", modifier: Modifier.empty().size(Vp(v), Vp(20.0)))
                }, spec: spec, key: "anim")
            ])
        }, options: opts())
        app.setClockMs(0)
        app.frame()
        target.value = 100.0
        app.frame()
        app.advanceClockMs(100)
        app.frame()
        @Assert(nearVal(app.nodeBounds("root/anim/box").getOrThrow().width, 50.0))
        // 中途改目标：从当前 50 续接到 200
        target.value = 200.0
        app.frame()
        @Assert(nearVal(app.nodeBounds("root/anim/box").getOrThrow().width, 50.0))
        app.advanceClockMs(100)
        app.frame()
        @Assert(nearVal(app.nodeBounds("root/anim/box").getOrThrow().width, 125.0))
        app.advanceClockMs(100)
        app.frame()
        @Assert(nearVal(app.nodeBounds("root/anim/box").getOrThrow().width, 200.0))
        @Assert(app.stats().animationsStarted == 2 && app.stats().animationsCompleted == 1)

        // reduceMotion：目标变化首帧直达终值，不启动动画
        let target2 = Signal<Float64>(0.0)
        let app2 = UiApp({ =>
            Column([
                Animated(target2.value, { v: Float64 =>
                    Column([], key: "box", modifier: Modifier.empty().size(Vp(v), Vp(20.0)))
                }, spec: spec, key: "anim")
            ])
        }, options: opts(reduce: true))
        app2.frame()
        target2.value = 100.0
        app2.frame()
        @Assert(nearVal(app2.nodeBounds("root/anim/box").getOrThrow().width, 100.0))
        @Assert(!app2.isAnimating())
        @Assert(app2.stats().animationsStarted == 0)
    }
}
