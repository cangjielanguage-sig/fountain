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
import fountain::f_gfx.base.Bitmap
import fountain::f_ui.reactive.*
import fountain::f_ui.layout.*
import fountain::f_ui.theme.*
import fountain::f_ui.style.*
import fountain::f_ui.widgets.*
import fountain::f_ui.events.*
import fountain::f_ui.runtime.*

func baseOptions(width!: Float64 = 1024.0, height!: Float64 = 768.0): UiOptions {
    UiOptions(viewportWidthVp: width, viewportHeightVp: height, textEngine: Some(newUiEngine()))
}

func clickPx(app: UiApp, px: Float64, py: Float64, dpr!: Float64 = 1.0): Unit {
    app.dispatchPointer(PointerEvent(PointerKind.Down, px / dpr, py / dpr))
    app.dispatchPointer(PointerEvent(PointerKind.Up, px / dpr, py / dpr))
}

func semanticsOf(app: UiApp, role: String, label: String): Option<SemanticsNode> {
    for (s in app.semantics()) {
        if (s.role == role && s.label == label) {
            return Some(s)
        }
    }
    None
}

func centerOf(s: SemanticsNode): (Float64, Float64) {
    (s.bounds.x + s.bounds.width / 2.0, s.bounds.y + s.bounds.height / 2.0)
}

@Test
public class RuntimeTest {
    @TestCase
    public func widgetsImmutableAndKeyedReconcile(): Unit {
        let items = Signal<Array<String>>(["A", "B", "C"])
        let view = { =>
            Column([
                ForEach(items.value, { s: String => s }, { s: String => Button(s, key: s) })
            ])
        }
        let app = UiApp(view, options: baseOptions())
        app.frame()
        let initialCreated = app.stats().nodesCreated
        @Assert(initialCreated >= 4)
        @Assert(semanticsOf(app, "button", "A").isSome())
        @Assert(semanticsOf(app, "button", "B").isSome())
        @Assert(semanticsOf(app, "button", "C").isSome())

        // 请求焦点到 B 并重排列表
        requestFocusApp(app, "root/B")
        app.frame()
        @Assert(app.focusId() == Some("root/B"))
        let beforeReorder = app.stats()
        let created0 = beforeReorder.nodesCreated
        let disposed0 = beforeReorder.nodesDisposed
        items.value = ["C", "A", "B"]
        app.frame()
        @Assert(app.stats().nodesCreated == created0)
        @Assert(app.stats().nodesDisposed == disposed0)
        @Assert(app.focusId() == Some("root/B"))
        let sems = app.semantics()
        var order = ""
        for (s in sems) {
            if (s.role == "button") {
                order = order + s.label
            }
        }
        @Assert(order == "CAB")

        // 删除焦点所在项 B：移动到剩余可聚焦节点（或清空）
        items.value = ["C", "A"]
        app.frame()
        @Assert(app.stats().nodesDisposed == disposed0 + 1)
        @Assert(app.stats().nodesCreated == created0)
        let fid = app.focusId()
        @Assert(fid == Some("root/A") || fid.isNone())
        @Assert(semanticsOf(app, "button", "B").isNone())

        // 条件分支切换：key 变化重建
        let show = Signal<Bool>(true)
        let branchApp = UiApp({ =>
            Column([
                if (show.value) { Text("A", key: "first") } else { Button("A", key: "second") }
            ])
        }, options: baseOptions())
        branchApp.frame()
        let c1 = branchApp.stats().nodesCreated
        show.value = false
        branchApp.frame()
        @Assert(branchApp.stats().nodesCreated == c1 + 1)
        @Assert(branchApp.stats().nodesDisposed == 1)
    }

    @TestCase
    public func subscriptionCaptureAndBranchRelease(): Unit {
        let show = Signal<Bool>(true)
        let label = Signal<String>("A")
        let view = { =>
            let branch = if (show.value) { Text(label.value) } else { Text("B") }
            Column([Button("T"), branch])
        }
        let app = UiApp(view, options: baseOptions())
        app.frame()
        @Assert(show.observerCount() == 1)
        @Assert(label.observerCount() == 1)
        // 分支切换释放旧依赖
        show.value = false
        app.frame()
        @Assert(label.observerCount() == 0)
        @Assert(show.observerCount() == 1)
        // 隐藏分支依赖变化不应要求工作
        let before = app.frame()
        label.value = "X"
        let r = app.frame()
        @Assert(r.toString() == "NoWork")
        // 反复重建不累积订阅
        show.value = true
        app.frame()
        @Assert(show.observerCount() == 1 && label.observerCount() == 1)
        for (_ in 0..5) {
            label.value = label.value + "A"
            app.frame()
        }
        @Assert(show.observerCount() == 1 && label.observerCount() == 1)
        // 卸载根后归零
        show.value = false
        app.frame()
        app.dispose()
        @Assert(show.observerCount() == 0 && label.observerCount() == 0)
    }

    @TestCase
    public func dirtyFlagsFrameAndIncremental(): Unit {
        let label = Signal<String>("A")
        let view = { =>
            Column([
                Text(label.value),
                Text("B"),
                Button("A")
            ])
        }
        let app = UiApp(view, options: baseOptions())
        let r1 = app.frame()
        @Assert(r1.toString() == "Updated")
        let s1 = app.stats()
        @Assert(s1.nodesCreated >= 4 && s1.rebuilds == 0 && s1.paints == 1)
        let paints1 = s1.paints
        let layouts1 = s1.layouts
        let measures1 = s1.textMeasureCount
        @Assert(measures1 >= 1)

        let r2 = app.frame()
        @Assert(r2.toString() == "NoWork")
        @Assert(app.stats().paints == paints1 && app.stats().layouts == layouts1)
        @Assert(app.stats().rebuilds == 0)

        // 仅一个文本变化：重建 1 个节点、布局只涉及路径、未变节点不重复测量
        label.value = "AB"
        let r3 = app.frame()
        @Assert(r3.toString() == "Updated")
        let s3 = app.stats()
        @Assert(s3.rebuilds == 1)
        @Assert(s3.layouts - layouts1 <= 2)
        @Assert(s3.textMeasureCount - measures1 == 1)

        // 同批多次写入一帧完成
        let a = Signal<String>("A")
        let b = Signal<String>("B")
        let app2 = UiApp({ =>
            Column([
                Text(a.value),
                Text(b.value)
            ])
        }, options: baseOptions())
        app2.frame()
        batch({ =>
            a.value = "AA"
            b.value = "BB"
        })
        let r4 = app2.frame()
        @Assert(r4.toString() == "Updated")
        @Assert(app2.stats().rebuilds == 2)
    }

    @TestCase
    public func hoverPaintOnlyAndPointerClicks(): Unit {
        let clicks = [0]
        let view = { =>
            Column([
                Button("A", onClick: { => clicks[0] += 1 }, modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)))
            ])
        }
        let app = UiApp(view, options: baseOptions(width: 200.0, height: 100.0))
        app.frame()
        let btn = semanticsOf(app, "button", "A").getOrThrow()
        let (cx, cy) = centerOf(btn)
        let bmpBefore = app.renderToBitmap()
        let pxBefore = bmpBefore.pixel(Int64(btn.bounds.x + 5.0), Int64(btn.bounds.y + 5.0))
        let paints0 = app.stats().paints
        let layouts0 = app.stats().layouts
        let measures0 = app.stats().textMeasureCount
        let rebuilds0 = app.stats().rebuilds

        app.dispatchPointer(PointerEvent(PointerKind.Move, cx, cy))
        app.frame()
        @Assert(app.stats().paints == paints0 + 1)
        @Assert(app.stats().layouts == layouts0 && app.stats().rebuilds == rebuilds0 &&
            app.stats().textMeasureCount == measures0)
        let bmpHover = app.renderToBitmap()
        let pxHover = bmpHover.pixel(Int64(btn.bounds.x + 5.0), Int64(btn.bounds.y + 5.0))
        @Assert(!(pxBefore.red == pxHover.red && pxBefore.green == pxHover.green && pxBefore.blue == pxHover.blue))

        // 移出后恢复
        app.dispatchPointer(PointerEvent(PointerKind.Move, 199.0, 99.0))
        app.frame()
        @Assert(app.stats().layouts == layouts0)

        // 点击按钮一次
        clickPx(app, cx, cy)
        app.frame()
        @Assert(clicks[0] == 1)
        // 按下在按钮内、抬起在外：不点击
        app.dispatchPointer(PointerEvent(PointerKind.Down, cx, cy))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 150.0, 80.0))
        app.frame()
        @Assert(clicks[0] == 1)

        // 禁用按钮不响应点击
        let disabledClicks = [0]
        let disabledApp = UiApp({ =>
            Button("D", enabled: false, onClick: { => disabledClicks[0] += 1 },
                modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)))
        }, options: baseOptions(width: 200.0, height: 100.0))
        disabledApp.frame()
        let db = disabledApp.semantics()[0]
        let (dx, dy) = centerOf(db)
        clickPx(disabledApp, dx, dy)
        disabledApp.frame()
        @Assert(disabledClicks[0] == 0)

        // 父 Listener 捕获/冒泡：按钮点击后不再冒泡到父级
        let bubbles = [0]
        let consumed = [0]
        let bubbleApp = UiApp({ =>
            Listener(Button("L", onClick: { => consumed[0] += 1 },
                modifier: Modifier.empty().size(Vp(80.0), Vp(40.0))),
                onPointer: { e: PointerEvent => bubbles[0] += 1; false })
        }, options: baseOptions(width: 200.0, height: 100.0))
        bubbleApp.frame()
        let lb = bubbleApp.semantics()
        let lbtn = semanticsOf(bubbleApp, "button", "L").getOrThrow()
        let (bx, by) = centerOf(lbtn)
        clickPx(bubbleApp, bx, by)
        bubbleApp.frame()
        @Assert(consumed[0] == 1)
        // Down：捕获+冒泡各一次（2）；Up：捕获一次后按钮消费，不再冒泡（+1）
        @Assert(bubbles[0] == 3)

        // 捕获阶段消费：按钮不点击
        let consumed2 = [0]
        let capHandler = [0]
        let capApp = UiApp({ =>
            Listener(Button("C", onClick: { => consumed2[0] += 1 },
                modifier: Modifier.empty().size(Vp(80.0), Vp(40.0))),
                onPointer: { e: PointerEvent =>
                    capHandler[0] += 1
                    true
                })
        }, options: baseOptions(width: 200.0, height: 100.0))
        capApp.frame()
        let cb = semanticsOf(capApp, "button", "C").getOrThrow()
        let (ccx, ccy) = centerOf(cb)
        clickPx(capApp, ccx, ccy)
        capApp.frame()
        @Assert(consumed2[0] == 0 && capHandler[0] >= 1)
    }

    @TestCase
    public func hitTestingOrderAndDisabled(): Unit {
        let topClicks = [0]
        let bottomClicks = [0]
        let app = UiApp({ =>
            Stack([
                Button("Bottom", modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)), key: "bottom",
                    onClick: { => bottomClicks[0] += 1 }),
                Button("Top", modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)), key: "top",
                    onClick: { => topClicks[0] += 1 })
            ])
        }, options: baseOptions(width: 200.0, height: 100.0))
        app.frame()
        @Assert(app.hitTest(40.0, 20.0) == Some("root/top"))
        clickPx(app, 40.0, 20.0)
        app.frame()
        @Assert(topClicks[0] == 1 && bottomClicks[0] == 0)
        // 区域外无命中
        @Assert(app.hitTest(150.0, 80.0).isNone())
    }

    @TestCase
    public func focusTabEnterAndPersistence(): Unit {
        let clicksA = [0]
        let clicksC = [0]
        let focusA = [0]
        let blurA = [0]
        let view = { =>
            Column([
                Button("A", onClick: { => clicksA[0] += 1 }, onFocus: { => focusA[0] += 1 },
                    onBlur: { => blurA[0] += 1 }),
                Button("B", enabled: false),
                Button("C", onClick: { => clicksC[0] += 1 })
            ])
        }
        let app = UiApp(view, options: baseOptions(width: 300.0, height: 200.0))
        app.frame()
        @Assert(app.focusId().isNone())
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.frame()
        @Assert(app.focusId() == Some("root/Button[0]"))
        @Assert(focusA[0] == 1)
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.frame()
        @Assert(app.focusId() == Some("root/Button[2]"))
        @Assert(focusA[0] == 1 && blurA[0] == 1)
        // Tab 循环回 A
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.frame()
        @Assert(app.focusId() == Some("root/Button[0]"))
        // Shift+Tab 回到 C
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab", shift: true))
        app.frame()
        @Assert(app.focusId() == Some("root/Button[2]"))
        // Enter 激活焦点按钮
        app.dispatchKey(KeyEvent(KeyKind.Down, "Enter"))
        app.frame()
        @Assert(clicksC[0] == 1)

        // 重建保持焦点
        let bump = Signal<Int64>(0)
        let rootedView = { =>
            Column([
                Button("A", onClick: { => clicksA[0] += 1 }),
                Button("C", onClick: { => clicksC[0] += 1 }),
                Text(bump.value.toString())
            ])
        }
        let app2 = UiApp(rootedView, options: baseOptions(width: 300.0, height: 200.0))
        app2.frame()
        requestFocusApp(app2, "root/Button[1]")
        app2.frame()
        @Assert(app2.focusId() == Some("root/Button[1]"))
        bump.value = 1
        app2.frame()
        @Assert(app2.focusId() == Some("root/Button[1]"))

        // 删除焦点节点
        let showC = Signal<Bool>(true)
        let app3 = UiApp({ =>
            Column([
                Button("A"),
                if (showC.value) { Button("C") } else { Text("C") }
            ])
        }, options: baseOptions())
        app3.frame()
        requestFocusApp(app3, "root/Button[1]")
        app3.frame()
        @Assert(app3.focusId() == Some("root/Button[1]"))
        showC.value = false
        app3.frame()
        @Assert(app3.focusId() == Some("root/Button[0]"))

        // 键盘事件沿焦点链冒泡到父 Listener；Enter 激活按钮后不再冒泡
        let keyHits = [0]
        let clicks = [0]
        let keyApp = UiApp({ =>
            Listener(Button("K", onClick: { => clicks[0] += 1 }),
                onKey: { e: KeyEvent => keyHits[0] += 1; false })
        }, options: baseOptions(width: 200.0, height: 100.0))
        keyApp.frame()
        requestFocusApp(keyApp, "root/Button[0]")
        keyApp.frame()
        keyApp.dispatchKey(KeyEvent(KeyKind.Down, "x"))
        keyApp.frame()
        @Assert(keyHits[0] == 1)
        keyApp.dispatchKey(KeyEvent(KeyKind.Down, "Enter"))
        keyApp.frame()
        @Assert(clicks[0] == 1 && keyHits[0] == 1)
    }

    @TestCase
    public func environmentUpdate(): Unit {
        let app = UiApp({ =>
            Column([
                Button("A", modifier: Modifier.empty().width(Vp(80.0)).height(Vp(40.0))),
                Text("A", modifier: Modifier.empty().width(Vp(80.0)))
            ], modifier: Modifier.empty().glass())
        }, options: UiOptions(viewportWidthVp: 300.0, viewportHeightVp: 200.0,
            textEngine: Some(newUiEngine())))
        app.frame()
        requestFocusApp(app, "root/Button[0]")
        app.frame()
        let b0 = app.nodeBounds("root/Button[0]").getOrThrow()
        let t0 = app.nodeBounds("root/Text[1]").getOrThrow()
        @Assert(app.focusId() == Some("root/Button[0]"))
        @Assert(app.environment().dpr == 1.0)

        // DPR 与字体缩放更新：几何/文字随环境变化，身份与焦点保持
        app.setEnvironment(dpr: 2.0, fontScale: 1.5, safeArea: Insets(), reduceTransparency: false,
            reduceMotion: false)
        @Assert(app.environment().dpr == 2.0 && app.environment().fontScale == 1.5)
        app.frame()
        let b1 = app.nodeBounds("root/Button[0]").getOrThrow()
        let t1 = app.nodeBounds("root/Text[1]").getOrThrow()
        @Assert(nearVal(b0.width, 80.0) && nearVal(b1.width, 160.0) && nearVal(b1.height, 80.0))
        @Assert(t1.height > t0.height)
        @Assert(app.focusId() == Some("root/Button[0]"))
        @Assert(semanticsOf(app, "button", "A").getOrThrow().id == "root/Button[0]")

        // 等值更新无额外工作
        let beforeLayouts = app.stats().layouts
        let beforePaints = app.stats().paints
        app.setEnvironment(dpr: 2.0, fontScale: 1.5, safeArea: Insets(), reduceTransparency: false,
            reduceMotion: false)
        @Assert(app.frame().toString() == "NoWork")
        @Assert(app.stats().layouts == beforeLayouts && app.stats().paints == beforePaints)

        // 安全区改变根内容区域
        app.setEnvironment(dpr: 1.0, fontScale: 1.0, safeArea: Insets(top: 30.0, bottom: 10.0),
            reduceTransparency: false, reduceMotion: false)
        app.frame()
        let rootBox = app.nodeBounds("root").getOrThrow()
        @Assert(nearVal(rootBox.y, 30.0))
        @Assert(rootBox.height <= 160.0 + 1e-6)

        // 减少透明效果 → 玻璃回退
        app.setEnvironment(dpr: 1.0, fontScale: 1.0, safeArea: Insets(), reduceTransparency: true,
            reduceMotion: false)
        app.frame()
        @Assert(app.stats().glassFallbacks >= 1)

        // 非法值拒绝且环境不变
        expectUiError({ => app.setEnvironment(dpr: 0.0, fontScale: 1.0, safeArea: Insets(),
            reduceTransparency: false, reduceMotion: false) }, "InvalidArgument")
        expectUiError({ => app.setEnvironment(dpr: 1.0, fontScale: -1.0, safeArea: Insets(),
            reduceTransparency: false, reduceMotion: false) }, "InvalidArgument")
        @Assert(app.environment().dpr == 1.0 && app.environment().reduceTransparency)
    }

    @TestCase
    public func semanticsDeterminismAndDiagnosticsToggle(): Unit {
        let app = UiApp({ =>
            Column([
                Text("A"),
                Button("A", modifier: Modifier.empty().size(Vp(80.0), Vp(40.0))),
                Canvas({ ctx: DrawContext => () }, modifier: Modifier.empty().size(Vp(30.0), Vp(20.0)))
            ])
        }, options: baseOptions(width: 300.0, height: 200.0))
        app.frame()
        let textSem = semanticsOf(app, "text", "A").getOrThrow()
        let btnSem = semanticsOf(app, "button", "A").getOrThrow()
        let canvasSem = semanticsOf(app, "canvas", "").getOrThrow()
        @Assert(textSem.id == "root/Text[0]")
        @Assert(btnSem.enabled && !btnSem.focused)
        @Assert(app.nodeBounds(btnSem.id).isSome())
        let nb = app.nodeBounds(btnSem.id).getOrThrow()
        @Assert(nearVal(nb.x, btnSem.bounds.x) && nearVal(nb.width, btnSem.bounds.width))
        // 命中与语义几何一致
        let hit = app.hitTest(btnSem.bounds.x + 5.0, btnSem.bounds.y + 5.0)
        @Assert(hit == Some("root/Button[1]"))

        requestFocusApp(app, "root/Button[1]")
        app.frame()
        let btnSem2 = semanticsOf(app, "button", "A").getOrThrow()
        @Assert(btnSem2.focused)

        // 确定性：同一状态下两次渲染逐字节一致
        let b1 = app.renderToBitmap()
        let b2 = app.renderToBitmap()
        @Assert(b1.equalsBitmap(b2))

        // 诊断关闭：统计不更新，输出一致
        let off = UiApp({ =>
            Column([
                Text("A"),
                Button("A", modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)))
            ])
        }, options: UiOptions(viewportWidthVp: 300.0, viewportHeightVp: 200.0, diagnosticsEnabled: false,
            textEngine: Some(newUiEngine())))
        off.frame()
        let st = off.stats()
        @Assert(st.frameIndex == 0 && st.rebuilds == 0 && st.layouts == 0 && st.paints == 0)
        @Assert(st.nodesCreated == 0 && st.textMeasureCount == 0 && st.diagnostics.size == 0)
        let on = UiApp({ =>
            Column([
                Text("A"),
                Button("A", modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)))
            ])
        }, options: baseOptions(width: 300.0, height: 200.0))
        on.frame()
        @Assert(on.renderToBitmap().equalsBitmap(off.renderToBitmap()))
    }
}

func requestFocusApp(app: UiApp, path: String): Unit {
    let ok = app.requestFocus(path)
    @Assert(ok)
}
