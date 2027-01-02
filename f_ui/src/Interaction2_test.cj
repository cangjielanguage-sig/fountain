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
import fountain::f_ui.reactive.Signal
import fountain::f_ui.widgets.*
import fountain::f_ui.runtime.*
import fountain::f_ui.events.*

@Test
public class Interaction2Test {
    func opts(w!: Float64 = 300.0, h!: Float64 = 240.0): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: w, viewportHeightVp: h)
    }

    @TestCase
    public func mouseClickAndDragSelectionInTextField(): Unit {
        let value = Signal<String>("abcdef")
        let app = UiApp({ =>
            Column([TextField(value.value, onChange: { s: String => value.value = s },
                modifier: Modifier.empty().size(Vp(200.0), Vp(32.0)))])
        }, options: opts())
        app.frame()
        // 点击第 3 个字符前：px = pad(8) + 3*8 + 2 = 34
        app.dispatchPointer(PointerEvent(PointerKind.Down, 34.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 34.0, 10.0))
        app.frame()
        app.dispatchKey(KeyEvent(KeyKind.Down, "X", text: "X"))
        app.frame()
        @Assert(value.value == "abcXdef")
        // 重置后拖选 [1,4) 并替换
        value.value = "abcdef"
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Down, 18.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Move, 42.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 42.0, 10.0))
        app.frame()
        app.dispatchKey(KeyEvent(KeyKind.Down, "Z", text: "Z"))
        app.frame()
        @Assert(value.value == "aZef")
    }

    @TestCase
    public func scrollViewWheelKeyboardAndScrollbar(): Unit {
        let rows = ArrayList<Widget>()
        for (i in 0..10) {
            rows.add(Button("R${i}", modifier: Modifier.empty().size(Vp(180.0), Vp(30.0))))
        }
        let app = UiApp({ =>
            ScrollView(Column(rows.toArray()), modifier: Modifier.empty().size(Vp(200.0), Vp(80.0)))
        }, options: opts(w: 200.0, h: 120.0))
        app.frame()
        @Assert(app.scrollOffset("root").getOrThrow() == 0.0)
        let top0 = app.nodeBounds("root/Column[0]/Button[0]").getOrThrow().y
        // 滚轮向下：每单位 40px
        app.dispatchWheel(WheelEvent(50.0, 40.0, deltaY: 1.0))
        app.frame()
        let off1 = app.scrollOffset("root").getOrThrow()
        @Assert(off1 > 0.0)
        let top1 = app.nodeBounds("root/Column[0]/Button[0]").getOrThrow().y
        @Assert(top1 < top0)
        // 键盘 PageDown（需先聚焦 ScrollView）
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.frame()
        app.dispatchKey(KeyEvent(KeyKind.Down, "PageDown"))
        app.frame()
        @Assert(app.scrollOffset("root").getOrThrow() > off1)
        // 滚动条像素：右边缘出现非透明滚动条
        let bmp = app.renderToBitmap()
        var barPixels = 0
        for (y in 2..78) {
            let px = bmp.pixel(195, y)
            if (px.alpha > 0u8) { barPixels += 1 }
        }
        @Assert(barPixels > 0)
    }

    @TestCase
    public func listWheelScrollAnd10kBenchmark(): Unit {
        let items = ArrayList<ListItem>()
        for (i in 0..100) { items.add(ListItem("k${i}", "Item ${i}")) }
        let sel = Signal<String>("")
        let app = UiApp({ =>
            Column([List(items.toArray(), selectedKey: sel.value, onSelect: { k: String => sel.value = k },
                modifier: Modifier.empty().size(Vp(200.0), Vp(80.0)))])
        }, options: opts(w: 200.0, h: 120.0))
        app.frame()
        app.dispatchWheel(WheelEvent(20.0, 30.0, deltaY: 1.0))
        app.frame()
        let off = app.scrollOffset("root/List[0]").getOrThrow()
        @Assert(off > 0.0)
        app.dispatchPointer(PointerEvent(PointerKind.Down, 20.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 20.0, 10.0))
        app.frame()
        @Assert(sel.value == "k1")

        // 10,000 项虚拟化滚动帧基准
        let big = ArrayList<ListItem>()
        for (i in 0..10000) { big.add(ListItem("b${i}", "Item ${i}")) }
        let ctrl = ScrollController()
        let bigApp = UiApp({ =>
            Column([List(big.toArray(), controller: Some(ctrl),
                modifier: Modifier.empty().size(Vp(240.0), Vp(160.0)))])
        }, options: opts(w: 300.0, h: 240.0))
        bigApp.frame()
        let step = [0]
        let res = runUiBench("ui-list-10k-scroll-frame", 6.0, { =>
            step[0] += 1
            let target = Float64(step[0] % 1000) * 28.0
            ctrl.scrollTo(target)
            bigApp.frame()
        }, runs: 5)
        @Assert(res.passed)
        ctrl.scrollTo(100000.0)
        bigApp.frame()
        @Assert(bigApp.scrollOffset("root/List[0]").getOrThrow() > 1000.0)
        @Assert(bigApp.renderToBitmap().width == 300)
    }

    @TestCase
    public func radialGradientRenders(): Unit {
        let m = Modifier.empty().size(Vp(60.0), Vp(60.0))
            .radialGradient([Color(1.0, 0.0, 0.0), Color(0.0, 0.0, 1.0)], radius: Vp(30.0))
        let app = UiApp({ => Column([], modifier: m) }, options: opts(w: 60.0, h: 60.0))
        let bmp = app.renderToBitmap()
        let center = bmp.pixel(30, 30)
        let corner = bmp.pixel(1, 1)
        @Assert(center.red > corner.red && corner.blue > center.blue)
        let r = resolveStyle(RoleStyle(), m, InteractionFlags(), Theme.light(), UiEnv(dpr: 1.0))
        @Assert(r.radialGradient.isSome() && r.gradient.isNone())
        var bad = false
        try { Modifier.empty().radialGradient([Color(1.0, 0.0, 0.0)]) } catch (e: UiException) { bad = true }
        @Assert(bad)
    }

    @TestCase
    public func controlDefaultFlashTransition(): Unit {
        let tab = Signal<String>("t1")
        let app = UiApp({ =>
            Tabs([TabItem("t1", "One", content: "C1"), TabItem("t2", "Two", content: "C2")],
                selectedKey: tab.value, onSelect: { k: String => tab.value = k },
                modifier: Modifier.empty().size(Vp(160.0), Vp(80.0)))
        }, options: opts(w: 200.0, h: 120.0))
        app.setClockMs(0)
        app.frame()
        tab.value = "t2"
        app.frame()
        let start = app.resolvedStyleOf("root").getOrThrow().opacity
        @Assert(start < 0.95)
        @Assert(app.isAnimating())
        app.advanceClockMs(60)
        app.frame()
        let mid = app.resolvedStyleOf("root").getOrThrow().opacity
        @Assert(mid > start && mid < 1.0)
        app.advanceClockMs(200)
        app.frame()
        @Assert(nearVal(app.resolvedStyleOf("root").getOrThrow().opacity, 1.0))
        @Assert(!app.isAnimating())
        // reduceMotion 下不产生动画
        let tab2 = Signal<String>("t1")
        let app2 = UiApp({ =>
            Tabs([TabItem("t1", "One", content: "C1"), TabItem("t2", "Two", content: "C2")],
                selectedKey: tab2.value, onSelect: { k: String => tab2.value = k },
                modifier: Modifier.empty().size(Vp(160.0), Vp(80.0)))
        }, options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 200.0, viewportHeightVp: 120.0,
            reduceMotion: true))
        app2.frame()
        let before = app2.stats().animationsStarted
        tab2.value = "t2"
        app2.frame()
        @Assert(app2.stats().animationsStarted == before)
        @Assert(nearVal(app2.resolvedStyleOf("root").getOrThrow().opacity, 1.0))
    }
}

@Test
public class OverlayInfraTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 300.0, viewportHeightVp: 200.0)
    }

    @TestCase
    public func dialogModalMaskFocusTrapAndRestore(): Unit {
        let open = Signal<Bool>(false)
        let bgClicks = [0]
        let okClicks = [0]
        let app = UiApp({ =>
            Column([
                Button("BG", onClick: { => bgClicks[0] += 1 }, key: "bg",
                    modifier: Modifier.empty().size(Vp(120.0), Vp(30.0))),
                Dialog(open.value, "T", message: "M",
                    content: Some(Button("OK", onClick: { => okClicks[0] += 1 }, key: "ok",
                        modifier: Modifier.empty().size(Vp(80.0), Vp(28.0)))),
                    onClose: { => open.value = false }, key: "dlg",
                    modifier: Modifier.empty().size(Vp(200.0), Vp(120.0)))
            ])
        }, options: opts())
        app.frame()
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.frame()
        @Assert(app.focusId() == Some("root/bg"))
        open.value = true
        app.frame()
        // 打开后焦点不自动变，但 Tab 焦点陷阱只在对话框内循环
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.frame()
        @Assert(app.focusId() == Some("root/dlg/ok"))
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.frame()
        @Assert(app.focusId() == Some("root/dlg/ok"))
        // 背景按钮点击被遮罩拦截（BG 中心 (60, 15)，位于 Dialog 外）
        app.dispatchPointer(PointerEvent(PointerKind.Down, 60.0, 15.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 60.0, 15.0))
        app.frame()
        @Assert(bgClicks[0] == 0)
        // 对话框内 OK 按钮（绝对位置 x=12, y=30+34=64, 80x28）可点击
        let ob = app.nodeBounds("root/dlg/ok")
        @Assert(ob.isSome())
        let ord = ob.getOrThrow()
        if (!(ord.x == 12.0 && ord.y == 64.0)) {
            let hitPath = match (app.hitTest(52.0, 78.0)) { case Some(v) => v; case None => "none" }
            throw UiException(InvalidArgument, "ok=${ord.x},${ord.y},${ord.width},${ord.height} hit=${hitPath}")
        }
        let hp = match (app.hitTest(52.0, 78.0)) { case Some(v) => v; case None => "none" }
        if (hp != "root/dlg/ok") { throw UiException(InvalidArgument, "hit=${hp}") }
        @Assert(app.hitTest(52.0, 78.0) == Some("root/dlg/ok"))
        app.dispatchPointer(PointerEvent(PointerKind.Down, 52.0, 78.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 52.0, 78.0))
        app.frame()
        @Assert(okClicks[0] == 1)
        // 遮罩像素：对话框外背景区域被压暗且不透明
        let bmp = app.renderToBitmap()
        let mask = bmp.pixel(280, 5)
        @Assert(mask.alpha > 0u8 && mask.red < 120u8)
        // Esc 关闭对话框并恢复此前焦点到 BG
        app.dispatchKey(KeyEvent(KeyKind.Down, "Escape"))
        app.frame()
        @Assert(!open.value)
        @Assert(app.focusId() == Some("root/bg"))
    }

    @TestCase
    public func menuKeyboardAndOutsideClickDismiss(): Unit {
        let open = Signal<Bool>(true)
        let selected = Signal<String>("")
        let dismissed = [0]
        let app = UiApp({ =>
            Column([Menu(open.value, [MenuItem("m1", "One"), MenuItem("m2", "Two")],
                onSelect: { k: String => selected.value = k },
                onClose: { => dismissed[0] += 1; open.value = false }, key: "menu",
                modifier: Modifier.empty().size(Vp(140.0), Vp(56.0)))])
        }, options: opts())
        app.frame()
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.frame()
        @Assert(app.focusId() == Some("root/menu"))
        app.dispatchKey(KeyEvent(KeyKind.Down, "ArrowDown"))
        app.dispatchKey(KeyEvent(KeyKind.Down, "Enter"))
        app.frame()
        @Assert(selected.value == "m2" && !open.value)
        // 重新打开；点击菜单外部关闭
        open.value = true
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Down, 250.0, 150.0))
        app.frame()
        @Assert(dismissed[0] >= 1 && !open.value)
    }
}

@Test
public class TransformStyleTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 80.0, viewportHeightVp: 80.0)
    }

    @TestCase
    public func translateScaleRotateRender(): Unit {
        // 平移：20x10 红块平移到 (15,10)
        let appT = UiApp({ =>
            Column([], modifier: Modifier.empty().size(Vp(20.0), Vp(10.0))
                .background(Color(1.0, 0.0, 0.0)).transform(translateX: 15.0, translateY: 10.0))
        }, options: opts())
        let bmpT = appT.renderToBitmap()
        let hitT = bmpT.pixel(25, 15)
        @Assert(hitT.red > 200u8 && hitT.alpha > 200u8)
        @Assert(bmpT.pixel(5, 5).alpha == 0u8)

        // 缩放 2 倍：10x10 蓝块覆盖 (-5,-5)..(15,15)
        let appS = UiApp({ =>
            Column([], modifier: Modifier.empty().size(Vp(10.0), Vp(10.0))
                .background(Color(0.0, 0.0, 1.0)).transform(scale: 2.0))
        }, options: opts())
        let bmpS = appS.renderToBitmap()
        let hitS = bmpS.pixel(12, 12)
        @Assert(hitS.blue > 200u8 && hitS.alpha > 200u8)
        @Assert(bmpS.pixel(25, 25).alpha == 0u8)

        // 旋转 90 度：40x10 绿块变为 x∈[15,25], y∈[-15,25] 竖条
        let appR = UiApp({ =>
            Column([], modifier: Modifier.empty().size(Vp(40.0), Vp(10.0))
                .background(Color(0.0, 1.0, 0.0)).transform(rotateDeg: 90.0))
        }, options: opts())
        let bmpR = appR.renderToBitmap()
        let hitR = bmpR.pixel(20, 20)
        @Assert(hitR.green > 200u8 && hitR.alpha > 200u8)
        @Assert(bmpR.pixel(5, 5).alpha == 0u8)

        // 样式解析与非法缩放
        let r = resolveStyle(RoleStyle(), Modifier.empty().transform(translateX: 1.0, scale: 1.5,
            rotateDeg: 30.0), InteractionFlags(), Theme.light(), UiEnv(dpr: 2.0))
        let tr = r.transform.getOrThrow()
        @Assert(tr.translateX == 1.0 && tr.scale == 1.5 && tr.rotateDeg == 30.0)
        var bad = false
        try { Modifier.empty().transform(scale: 0.0) } catch (e: UiException) { bad = true }
        @Assert(bad)
    }
}

@Test
public class TextAreaLineTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 200.0, viewportHeightVp: 120.0)
    }

    @TestCase
    public func multilineSelectionAndVerticalNavigation(): Unit {
        let value = Signal<String>("ab\ncd\nef")
        let app = UiApp({ =>
            Column([TextArea(value.value, onChange: { s: String => value.value = s },
                modifier: Modifier.empty().size(Vp(120.0), Vp(80.0)))])
        }, options: opts())
        app.frame()
        // 第 0 行第 1 列：x = 8 + 8 + 2 = 18, y = 8 + 10 = 18
        app.dispatchPointer(PointerEvent(PointerKind.Down, 18.0, 18.0))
        // 拖到第 2 行第 1 列：y = 8 + 40 + 10 = 58
        app.dispatchPointer(PointerEvent(PointerKind.Move, 18.0, 58.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 18.0, 58.0))
        app.frame()
        app.dispatchKey(KeyEvent(KeyKind.Down, "X", text: "X"))
        app.frame()
        @Assert(value.value == "aXf")

        // 上下键与 Shift 扩选跨行
        value.value = "ab\ncd\nef"
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Down, 18.0, 58.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 18.0, 58.0))
        app.frame()
        app.dispatchKey(KeyEvent(KeyKind.Down, "ArrowUp"))
        app.dispatchKey(KeyEvent(KeyKind.Down, "ArrowUp"))
        app.frame()
        app.dispatchKey(KeyEvent(KeyKind.Down, "ArrowDown"))
        app.frame()
        app.dispatchKey(KeyEvent(KeyKind.Down, "ArrowDown", shift: true))
        app.frame()
        app.dispatchKey(KeyEvent(KeyKind.Down, "Backspace"))
        app.frame()
        @Assert(value.value == "ab\ncf")
        // 多行渲染冒烟（含跨行选区绘制）
        value.value = "ab\ncd\nef"
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Down, 10.0, 18.0))
        app.dispatchPointer(PointerEvent(PointerKind.Move, 30.0, 58.0))
        app.frame()
        @Assert(app.renderToBitmap().height == 120)
    }
}

@Test
public class OverlayAnchorTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 200.0, viewportHeightVp: 150.0)
    }

    @TestCase
    public func menuAnchorFlippingInViewport(): Unit {
        let picked = Signal<String>("")
        let app = UiApp({ =>
            Column([Menu(true, [MenuItem("m1", "One"), MenuItem("m2", "Two")],
                onSelect: { k: String => picked.value = k }, anchorX: 180.0, anchorY: 130.0, key: "menu",
                modifier: Modifier.empty().size(Vp(100.0), Vp(60.0)))],
                modifier: Modifier.empty().size(Vp(200.0), Vp(150.0)))
        }, options: opts())
        app.frame()
        // 右/下溢出：翻转后矩形 (80,70,100,60)；第二行中心 (100, 70+42=112)
        app.dispatchPointer(PointerEvent(PointerKind.Down, 100.0, 112.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 100.0, 112.0))
        app.frame()
        @Assert(picked.value == "m2")

        // 不溢出时按锚点定位 (10,10)；第一行中心 (30,24)
        let picked2 = Signal<String>("")
        let app2 = UiApp({ =>
            Column([Menu(true, [MenuItem("m1", "One"), MenuItem("m2", "Two")],
                onSelect: { k: String => picked2.value = k }, anchorX: 10.0, anchorY: 10.0, key: "menu",
                modifier: Modifier.empty().size(Vp(100.0), Vp(56.0)))],
                modifier: Modifier.empty().size(Vp(200.0), Vp(150.0)))
        }, options: opts())
        app2.frame()
        app2.dispatchPointer(PointerEvent(PointerKind.Down, 30.0, 24.0))
        app2.dispatchPointer(PointerEvent(PointerKind.Up, 30.0, 24.0))
        app2.frame()
        @Assert(picked2.value == "m1")
    }

    @TestCase
    public func tooltipHoverDelayEdgeAvoidanceAndPressHide(): Unit {
        let show = Signal<Bool>(false)
        let app = UiApp({ =>
            Row([
                Text("x", modifier: Modifier.empty().size(Vp(70.0), Vp(10.0))),
                Tooltip(show.value, "Tip", delayMs: 200, key: "tip",
                    modifier: Modifier.empty().size(Vp(80.0), Vp(24.0)))
            ])
        }, options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 100.0, viewportHeightVp: 40.0))
        app.setClockMs(0)
        app.frame()
        show.value = true
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(false))
        app.advanceClockMs(100)
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(false))
        app.advanceClockMs(150)
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(true))
        // 右溢出翻转：内联 x=70、宽 80 > 100 → 翻到 x=0，像素 (5,5) 可见
        let bmp = app.renderToBitmap()
        @Assert(bmp.pixel(5, 5).alpha > 0u8)
        // 指针按下立即隐藏
        app.dispatchPointer(PointerEvent(PointerKind.Down, 50.0, 30.0))
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(false))
        // 重新打开后重新计时
        show.value = false
        app.frame()
        show.value = true
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(false))
        app.advanceClockMs(250)
        app.frame()
        @Assert(app.tooltipShown("root/tip") == Some(true))
    }
}

/** Menu 按 anchorKey 锚定触发按钮：紧贴按钮上方（放不下时下方），水平居中并钳制在视口内，滚动时跟随。 */
@Test
public class MenuAnchorKeyTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 300.0, viewportHeightVp: 220.0)
    }

    func menuItems(): Array<MenuItem> {
        [MenuItem("m1", "新建窗口"), MenuItem("m2", "保存截图"), MenuItem("m3", "退出")]
    }

    func press(app: UiApp, x: Float64, y: Float64): Unit {
        app.dispatchPointer(PointerEvent(PointerKind.Down, x, y))
        app.dispatchPointer(PointerEvent(PointerKind.Up, x, y))
        app.frame()
    }

    @TestCase
    public func menuSitsAboveTriggerButtonCentered(): Unit {
        let picked = Signal<String>("")
        let app = UiApp({ =>
            Stack([
                Column([Button("打开菜单", key: "trigger",
                        modifier: Modifier.empty().size(Vp(104.0), Vp(30.0)))],
                    modifier: Modifier.empty().size(Vp(300.0), Vp(220.0))
                        .paddingEach(left: 98.0, top: 150.0)),
                Menu(true, this.menuItems(), onSelect: { k: String => picked.value = k },
                    anchorKey: "trigger", key: "menu",
                    modifier: Modifier.empty().size(Vp(150.0), Vp(108.0)))
            ], alignment: Alignment.TopStart,
                modifier: Modifier.empty().size(Vp(300.0), Vp(220.0)))
        }, options: opts())
        app.frame()
        // 按钮在 (98,150)，菜单紧贴上方：x=98+(104-150)/2=75，y=150-108=42；第一项中心 (95, 56)
        this.press(app, 95.0, 56.0)
        @Assert(picked.value == "m1")
    }

    @TestCase
    public func menuFlipsBelowWhenNoRoomAbove(): Unit {
        let picked = Signal<String>("")
        let app = UiApp({ =>
            Stack([
                Column([Button("打开菜单", key: "trigger",
                        modifier: Modifier.empty().size(Vp(104.0), Vp(30.0)))],
                    modifier: Modifier.empty().size(Vp(300.0), Vp(220.0))
                        .paddingEach(left: 98.0, top: 0.0)),
                Menu(true, this.menuItems(), onSelect: { k: String => picked.value = k },
                    anchorKey: "trigger", key: "menu",
                    modifier: Modifier.empty().size(Vp(150.0), Vp(108.0)))
            ], alignment: Alignment.TopStart,
                modifier: Modifier.empty().size(Vp(300.0), Vp(220.0)))
        }, options: opts())
        app.frame()
        // 按钮在 (98,0)：上方放不下 → 菜单紧贴按钮下方 y=30；第一项中心 (95, 44)
        this.press(app, 95.0, 44.0)
        @Assert(picked.value == "m1")
    }

    @TestCase
    public func menuFollowsTriggerWhileScrolled(): Unit {
        let picked = Signal<String>("")
        let app = UiApp({ =>
            Stack([
                ScrollView(Column([
                    Button("打开菜单", key: "trigger",
                        modifier: Modifier.empty().size(Vp(104.0), Vp(30.0))),
                    Canvas({ _: DrawContext => () }, modifier: Modifier.empty().size(Vp(300.0), Vp(400.0)))
                ], modifier: Modifier.empty().width(Vp(300.0)).paddingEach(left: 98.0, top: 200.0)),
                    modifier: Modifier.empty().size(Vp(300.0), Vp(220.0))),
                Menu(true, this.menuItems(), onSelect: { k: String => picked.value = k },
                    anchorKey: "trigger", key: "menu",
                    modifier: Modifier.empty().size(Vp(150.0), Vp(108.0)))
            ], alignment: Alignment.TopStart,
                modifier: Modifier.empty().size(Vp(300.0), Vp(220.0)))
        }, options: opts())
        app.frame()
        // 从右侧空白处向上拖动，滚动页面
        app.dispatchPointer(PointerEvent(PointerKind.Down, 280.0, 180.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 280.0, 150.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 280.0, 120.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Up, 280.0, 120.0))
        app.frame()
        var k = 0
        while (k < 80) {
            app.frame()
            k += 1
        }
        // 从语义树读取按钮滚动后的屏幕位置
        var bx = -1.0
        var by = -1.0
        for (n in app.semantics()) {
            if (n.role == "button" && n.label == "打开菜单") {
                bx = n.bounds.x
                by = n.bounds.y
            }
        }
        @Assert(bx > 0.0 && by > 0.0)
        @Assert(by < 200.0)
        // 菜单紧贴按钮上方（上方空间不足则翻到下方），水平居中
        let mx = if (bx - 23.0 < 0.0) { 0.0 } else { bx - 23.0 }
        let my = if (by - 108.0 >= 0.0) { by - 108.0 } else { by + 30.0 }
        this.press(app, mx + 20.0, my + 14.0)
        @Assert(picked.value == "m1")
    }
}

/** 嵌套/偏移容器内的控件点击坐标：命中计算必须用绝对屏幕坐标（曾因用相对父坐标导致树/列表/表格点不中）。 */
func toggleKeysInTest(keys: Array<String>, key: String): Array<String> {
    let out = ArrayList<String>()
    var exists = false
    for (k in keys) {
        if (k == key) {
            exists = true
        } else {
            out.add(k)
        }
    }
    if (!exists) { out.add(key) }
    out.toArray()
}

@Test
public class NestedHitCoordinatesTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 400.0, viewportHeightVp: 300.0)
    }

    @TestCase
    public func treeToggleAndSelectInsideOffsetContainer(): Unit {
        let expanded = Signal<Array<String>>(["root"])
        let selected = Signal<String>("")
        let app = UiApp({ =>
            Column([Tree([
                    TreeNode("root", "Root"),
                    TreeNode("c1", "Child1", parentKey: "root"),
                    TreeNode("c2", "Child2", parentKey: "root")
                ], expandedKeys: expanded.value, selectedKey: selected.value,
                    onToggle: { k: String => expanded.value = toggleKeysInTest(expanded.value, k) },
                    onSelect: { k: String => selected.value = k },
                    modifier: Modifier.empty().size(Vp(240.0), Vp(120.0)), key: "tree")],
                modifier: Modifier.empty().width(Vp(320.0)).paddingEach(left: 40.0, top: 100.0))
        }, options: opts())
        app.frame()
        // 树位于 (40,100)，行高 26：根节点行中心 y=113，箭头区 x≤60 → 点击折叠
        app.dispatchPointer(PointerEvent(PointerKind.Down, 50.0, 113.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 50.0, 113.0))
        app.frame()
        @Assert(expanded.value.size == 0)
        // 再点一次展开
        app.dispatchPointer(PointerEvent(PointerKind.Down, 50.0, 113.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 50.0, 113.0))
        app.frame()
        @Assert(expanded.value.size == 1)
        // 第一子项行中心 y=139，点击文本区域 (x=100) → 选中 c1 而非折叠
        app.dispatchPointer(PointerEvent(PointerKind.Down, 100.0, 139.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 100.0, 139.0))
        app.frame()
        @Assert(selected.value == "c1")
        @Assert(expanded.value.size == 1)
    }

    @TestCase
    public func listAndTableSelectionInsideOffsetContainer(): Unit {
        let listSel = Signal<String>("")
        let tableSel = Signal<String>("")
        let items: Array<ListItem> = [ListItem("l1", "A"), ListItem("l2", "B"), ListItem("l3", "C")]
        let app = UiApp({ =>
            Column([
                List(items, selectedKey: listSel.value, onSelect: { k: String => listSel.value = k },
                    modifier: Modifier.empty().size(Vp(240.0), Vp(84.0))),
                TableView(["H1", "H2"], [["a1", "b1"], ["a2", "b2"]], ["r1", "r2"],
                    selectedKey: tableSel.value, onSelect: { k: String => tableSel.value = k },
                    modifier: Modifier.empty().size(Vp(240.0), Vp(120.0)))
            ], modifier: Modifier.empty().width(Vp(300.0)).paddingEach(left: 30.0, top: 80.0))
        }, options: opts())
        app.frame()
        // List 位于 (30,80)，行高 28：第 2 行中心 y=80+28+14=122
        app.dispatchPointer(PointerEvent(PointerKind.Down, 60.0, 122.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 60.0, 122.0))
        app.frame()
        @Assert(listSel.value == "l2")
        // Table 位于 (30,164)，表头 28 + 行高 28：第 1 行中心 y=164+28+14=206
        app.dispatchPointer(PointerEvent(PointerKind.Down, 60.0, 206.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 60.0, 206.0))
        app.frame()
        @Assert(tableSel.value == "r1")
    }
}
