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
