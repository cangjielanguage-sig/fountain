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
package fountain::f_view_core

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.geom.{Color, Vp}
import fountain::f_gfx.base.{Bitmap, Rgba8}
import fountain::f_font.engine.TextEngine
import fountain::f_ui.layout.{Alignment, Insets, UiLimits, UiException}
import fountain::f_ui.theme.Theme
import fountain::f_ui.style.Modifier
import fountain::f_ui.widgets.*
import fountain::f_ui.runtime.UiApp
import fountain::f_ui.reactive.Signal
import fountain::f_view_core.events.*
import fountain::f_view_core.platform.*
import fountain::f_view_core.session.*

func sizedButton(label: String, onClick!: Option<() -> Unit> = None, label2!: String = ""): Widget {
    Button(label, onClick: onClick, modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)))
}

func pushClick(driver: FakePlatformDriver, session: ViewSession, label: String): Unit {
    let sem = findButtonSemantics(session.app(), label)
    let (cx, cy) = buttonCenter(sem)
    let dpr = session.metricsSnapshot().dpr
    driver.push(PlatformEvent.pointerDown(cx * dpr, cy * dpr))
    driver.push(PlatformEvent.pointerUp(cx * dpr, cy * dpr))
}

/** 测试用可变宽度持有者：模拟宿主在窗口缩放后更新视图最小宽度。 */
class ResizeWidthHolder {
    var widthVp: Float64

    init(widthVp: Float64) {
        this.widthVp = widthVp
    }
}

@Test
public class SessionTest {
    @TestCase
    public func sessionCreateFirstFrameAndOptions(): Unit {
        let hookRuns = [0]
        let driver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 800, heightPx: 600, dpr: 2.0),
            textHook: Some({ e: TextEngine => hookRuns[0] += 1 }))
        let view = { =>
            Column([Button("A", modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)))])
        }
        let session = ViewSession(view, driver)
        @Assert(hookRuns[0] == 1 && driver.wasTextPrepared())
        let env = session.app().environment()
        @Assert(env.dpr == 2.0 && nearView(env.viewportWidthVp, 400.0) && nearView(env.viewportHeightVp, 300.0))
        let r = session.frame()
        @Assert(r.toString() == "Presented")
        @Assert(driver.presentCount() == 1)
        let frame = driver.lastPresented().getOrThrow()
        @Assert(frame.widthPx == 800 && frame.heightPx == 600 && frame.generation == 1)
        @Assert(frame.bitmap.width == 800 && frame.bitmap.height == 600)
        @Assert(session.stats().presentedFrames == 1 && session.stats().generation == 1)
        @Assert(session.app().stats().paints == 1)
        let btn = findButtonSemantics(session.app(), "A")
        @Assert(nearView(btn.bounds.width, 160.0) && nearView(btn.bounds.height, 80.0))
        var hasMissing = false
        for (d in session.app().stats().diagnostics) {
            if (d.kind.toString() == "MissingFont") { hasMissing = true }
        }
        @Assert(hasMissing)

        // 选项透传：诊断关闭 → UiApp 统计保持 0；自定义主题生效
        let driver2 = FakePlatformDriver(metrics: WindowMetrics(widthPx: 400, heightPx: 300))
        let opts = SessionOptions(theme: Theme.dark(), diagnosticsEnabled: false,
            limits: UiLimits(maxNodes: 100))
        let session2 = ViewSession(view, driver2, options: opts)
        @Assert(session2.frame().toString() == "Presented")
        @Assert(session2.app().stats().paints == 0 && session2.app().stats().nodesCreated == 0)
        @Assert(session2.stats().presentedFrames == 1)
        // 节点上限透传：创建阶段/首帧超限抛 LimitExceeded
        let driver3 = FakePlatformDriver(metrics: WindowMetrics(widthPx: 400, heightPx: 300))
        let limited = ViewSession({ =>
            Column([Button("A"), Button("B"), Button("C")])
        }, driver3, options: SessionOptions(limits: UiLimits(maxNodes: 1)))
        var limitErr = false
        try {
            limited.frame()
        } catch (e: UiException) {
            limitErr = e.kind.toString() == "LimitExceeded"
        }
        @Assert(limitErr)
    }

    @TestCase
    public func sessionEventsDispatchAndControls(): Unit {
        let clicks = [0]
        let view = { =>
            Column([Button("A", onClick: { => clicks[0] += 1 },
                modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)))])
        }
        let driver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 400, heightPx: 300))
        let session = ViewSession(view, driver)
        @Assert(session.frame().toString() == "Presented")
        @Assert(driver.presentCount() == 1)
        let btn = findButtonSemantics(session.app(), "A")
        let (cx, cy) = buttonCenter(btn)

        // 滚轮忽略并计数：不呈现
        driver.push(PlatformEvent.wheel(cx, cy, deltaY: 1.0))
        let rWheel = session.frame()
        @Assert(rWheel.toString() == "Idle")
        @Assert(session.stats().wheelEventsDispatched == 1)
        @Assert(driver.presentCount() == 1)
        @Assert(session.stats().skippedFrames == 1)

        // 点击：按下+抬起同位置
        driver.push(PlatformEvent.pointerDown(cx, cy))
        driver.push(PlatformEvent.pointerUp(cx, cy))
        let rClick = session.frame()
        @Assert(rClick.toString() == "Presented")
        @Assert(clicks[0] == 1)
        @Assert(driver.presentCount() == 2)
        @Assert(session.stats().inputsDispatched == 2)
        let layoutsAfterClick = session.app().stats().layouts

        // 悬停移出/移入与焦点失活清除悬停：均只影响绘制
        driver.push(PlatformEvent.pointerMove(390.0, 290.0))
        @Assert(session.frame().toString() == "Presented")
        driver.push(PlatformEvent.pointerMove(cx, cy))
        @Assert(session.frame().toString() == "Presented")
        driver.push(PlatformEvent.focusChanged(false))
        @Assert(session.frame().toString() == "Presented")
        @Assert(session.app().stats().layouts == layoutsAfterClick)

        // 重绘请求：重新呈现但不重建节点、不增加绘制计数
        let paintsBefore = session.app().stats().paints
        let createdBefore = session.app().stats().nodesCreated
        let presentBefore = driver.presentCount()
        driver.push(PlatformEvent.redrawRequested())
        let rRedraw = session.frame()
        @Assert(rRedraw.toString() == "Presented")
        @Assert(driver.presentCount() == presentBefore + 1)
        @Assert(session.app().stats().paints == paintsBefore)
        @Assert(session.app().stats().nodesCreated == createdBefore)

        // 关闭请求：停止派发、不呈现、后续帧不再轮询驱动
        driver.push(PlatformEvent.closeRequested())
        driver.push(PlatformEvent.pointerDown(cx, cy))
        driver.push(PlatformEvent.pointerUp(cx, cy))
        let rClose = session.frame()
        @Assert(rClose.toString() == "Closed")
        @Assert(session.isClosed() && session.stats().closed)
        @Assert(clicks[0] == 1)
        let presentAfterClose = driver.presentCount()
        let polledAfterClose = session.stats().eventsPolled
        @Assert(session.frame().toString() == "Closed")
        @Assert(driver.presentCount() == presentAfterClose)
        @Assert(session.stats().eventsPolled == polledAfterClose)
    }

    @TestCase
    public func sessionRunLoopCloseAndControl(): Unit {
        let driver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 300, heightPx: 200))
        let session = ViewSession({ => sizedButton("A") }, driver)
        let res = session.run(maxIterations: 5, timeoutMs: 0)
        @Assert(res.frames == 5 && !res.closed && res.stopReason.toString() == "IterationLimit")
        @Assert(session.stats().frames == 5 && session.stats().presentedFrames == 1 &&
            session.stats().skippedFrames == 4)
        @Assert(session.stats().frames == session.stats().presentedFrames + session.stats().skippedFrames)

        // run 期间关闭
        let driver2 = FakePlatformDriver(metrics: WindowMetrics(widthPx: 300, heightPx: 200))
        let session2 = ViewSession({ => sizedButton("A") }, driver2)
        driver2.push(PlatformEvent.closeRequested())
        let res2 = session2.run(maxIterations: 10, timeoutMs: 0)
        @Assert(res2.frames == 1 && res2.closed && res2.stopReason.toString() == "Closed")
        @Assert(session2.stats().presentedFrames == 0 && session2.stats().skippedFrames == 1)
        @Assert(driver2.presentCount() == 0)

        // requestFrame 触发视图更新与呈现
        let title = Signal<String>("A")
        let driver3 = FakePlatformDriver(metrics: WindowMetrics(widthPx: 300, heightPx: 200))
        let session3 = ViewSession({ => sizedButton(title.value) }, driver3)
        @Assert(session3.frame().toString() == "Presented")
        title.value = "B"
        session3.requestFrame()
        @Assert(session3.frame().toString() == "Presented")
        @Assert(session3.app().stats().rebuilds >= 1)

        // wake 仅唤醒驱动；stop 请求关闭
        let driver4 = FakePlatformDriver(metrics: WindowMetrics(widthPx: 300, heightPx: 200))
        let session4 = ViewSession({ => sizedButton("A") }, driver4)
        @Assert(session4.frame().toString() == "Presented")
        let wakesBefore = driver4.wakeupCount()
        session4.wake()
        @Assert(driver4.wakeupCount() == wakesBefore + 1)
        @Assert(session4.frame().toString() == "Idle")
        session4.stop()
        @Assert(session4.isClosed())
        @Assert(driver4.wakeupCount() == wakesBefore + 2)
        let presentsBefore = driver4.presentCount()
        @Assert(session4.frame().toString() == "Closed")
        @Assert(driver4.presentCount() == presentsBefore)
    }

    @TestCase
    public func sessionMetricsSync(): Unit {
        let view = { => Column([Button("A", modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)))]) }
        let driver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 400, heightPx: 300))
        let session = ViewSession(view, driver)
        @Assert(session.frame().toString() == "Presented")
        let btn0 = findButtonSemantics(session.app(), "A")
        @Assert(nearView(btn0.bounds.width, 80.0))
        @Assert(session.app().requestFocus("root/Button[0]"))
        session.frame()
        @Assert(session.app().focusId() == Some("root/Button[0]"))
        let created0 = session.app().stats().nodesCreated

        // 尺寸与 DPR 变化
        driver.setMetrics(WindowMetrics(widthPx: 800, heightPx: 600, dpr: 2.0))
        @Assert(session.frame().toString() == "Presented")
        let frame1 = driver.lastPresented().getOrThrow()
        @Assert(frame1.bitmap.width == 800 && frame1.bitmap.height == 600)
        @Assert(session.app().environment().dpr == 2.0)
        let btn1 = findButtonSemantics(session.app(), "A")
        @Assert(nearView(btn1.bounds.width, 160.0))
        @Assert(session.app().focusId() == Some("root/Button[0]"))
        @Assert(session.app().stats().nodesCreated == created0)

        // 安全区与字体缩放变化
        driver.setMetrics(WindowMetrics(widthPx: 800, heightPx: 600, dpr: 2.0, fontScale: 1.5,
            safeArea: Insets(top: 20.0, bottom: 10.0)))
        @Assert(session.frame().toString() == "Presented")
        @Assert(session.app().environment().fontScale == 1.5 &&
            session.app().environment().safeArea.top == 20.0)
        let rootBounds = session.app().nodeBounds("root").getOrThrow()
        @Assert(nearView(rootBounds.y, 40.0))
        @Assert(session.app().focusId() == Some("root/Button[0]"))
        @Assert(session.app().stats().nodesCreated == created0)

        // 度量未变：上报 MetricsChanged 不触发呈现
        let presentBefore = driver.presentCount()
        driver.setMetrics(WindowMetrics(widthPx: 800, heightPx: 600, dpr: 2.0, fontScale: 1.5,
            safeArea: Insets(top: 20.0, bottom: 10.0)))
        @Assert(session.frame().toString() == "Idle")
        @Assert(driver.presentCount() == presentBefore)
        @Assert(session.stats().skippedFrames >= 1)

        // 仅逻辑视口变化（同 DPR）
        driver.setMetrics(WindowMetrics(widthPx: 1000, heightPx: 600, dpr: 2.0, fontScale: 1.5,
            safeArea: Insets(top: 20.0, bottom: 10.0)))
        @Assert(session.frame().toString() == "Presented")
        @Assert(driver.lastPresented().getOrThrow().bitmap.width == 1000)
        @Assert(nearView(session.app().environment().viewportWidthVp, 500.0))
    }

    @TestCase
    public func sessionPresentThrottleBitmapReuseAndClear(): Unit {
        let view = { =>
            Column([
                Button("A", modifier: Modifier.empty().size(Vp(80.0), Vp(40.0))),
                Text("B")
            ])
        }
        let driver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 400, heightPx: 300))
        let session = ViewSession(view, driver)
        @Assert(session.frame().toString() == "Presented")
        @Assert(driver.presentCount() == 1)
        let bmp1 = driver.lastPresented().getOrThrow().bitmap
        // 空闲帧不呈现、不重建/布局/绘制
        let paints0 = session.app().stats().paints
        let layouts0 = session.app().stats().layouts
        let rebuilds0 = session.app().stats().rebuilds
        @Assert(session.frame().toString() == "Idle")
        @Assert(session.frame().toString() == "Idle")
        @Assert(driver.presentCount() == 1)
        @Assert(session.app().stats().paints == paints0 && session.app().stats().layouts == layouts0 &&
            session.app().stats().rebuilds == rebuilds0)
        @Assert(session.stats().skippedFrames == 2)

        // 手工脏像素 + 重绘请求：清空后渲染，无残影
        bmp1.setPixel(390, 290, Rgba8(255, 0, 255, alpha: 255))
        driver.push(PlatformEvent.redrawRequested())
        @Assert(session.frame().toString() == "Presented")
        let frame2 = driver.lastPresented().getOrThrow()
        @Assert(frame2.generation == 2 && frame2.bitmap.width == 400)
        @Assert(frame2.bitmap.pixel(390, 290).alpha == 0)

        // 悬停：绘制变化重新呈现，不重建不重排
        let btn = findButtonSemantics(session.app(), "A")
        let (cx, cy) = buttonCenter(btn)
        let px0 = frame2.bitmap.pixel(Int64(btn.bounds.x) + 4, Int64(btn.bounds.y) + 4)
        let rebuildsBefore = session.app().stats().rebuilds
        let layoutsBefore = session.app().stats().layouts
        let paintsBefore = session.app().stats().paints
        let presentBefore = driver.presentCount()
        driver.push(PlatformEvent.pointerMove(cx, cy))
        @Assert(session.frame().toString() == "Presented")
        @Assert(driver.presentCount() == presentBefore + 1)
        @Assert(session.app().stats().rebuilds == rebuildsBefore &&
            session.app().stats().layouts == layoutsBefore)
        @Assert(session.app().stats().paints == paintsBefore + 1)
        let px1 = driver.lastPresented().getOrThrow().bitmap.pixel(Int64(btn.bounds.x) + 4,
            Int64(btn.bounds.y) + 4)
        @Assert(!(px0.red == px1.red && px0.green == px1.green && px0.blue == px1.blue))

        // 尺寸变化：新建位图并完整呈现
        driver.setMetrics(WindowMetrics(widthPx: 500, heightPx: 300))
        @Assert(session.frame().toString() == "Presented")
        let frame3 = driver.lastPresented().getOrThrow()
        @Assert(frame3.bitmap.width == 500 && frame3.bitmap.height == 300)
        @Assert(frame3.generation == 4)
    }

    @TestCase
    public func sessionStatsDisposeAndKeyboardSmoke(): Unit {
        let clicksA = [0]
        let clicksB = [0]
        let view = { =>
            Column([
                Button("A", onClick: { => clicksA[0] += 1 }, modifier: Modifier.empty().size(Vp(80.0), Vp(40.0))),
                Button("B", onClick: { => clicksB[0] += 1 }, modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)))
            ])
        }
        let driver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 300, heightPx: 200))
        let session = ViewSession(view, driver)
        @Assert(session.frame().toString() == "Presented")
        // Tab 聚焦 A（KeyDown/KeyUp 均为平台事件）
        driver.push(PlatformEvent.keyDown("Tab"))
        driver.push(PlatformEvent.keyUp("Tab"))
        @Assert(session.frame().toString() == "Presented")
        @Assert(session.app().focusId() == Some("root/Button[0]"))
        // Enter 激活 A（无视觉变化，允许无呈现）
        driver.push(PlatformEvent.keyDown("Enter"))
        let _ = session.frame()
        @Assert(clicksA[0] == 1)
        // Tab 到 B（焦点样式变化 → 呈现），Space 激活 B
        driver.push(PlatformEvent.keyDown("Tab"))
        @Assert(session.frame().toString() == "Presented")
        @Assert(session.app().focusId() == Some("root/Button[1]"))
        driver.push(PlatformEvent.keyDown("Space"))
        let _ = session.frame()
        @Assert(clicksB[0] == 1)
        @Assert(session.app().focusId() == Some("root/Button[1]"))

        // 统计：容量丢弃、合并与派发计数；帧数 = 呈现 + 跳过
        let driver2 = FakePlatformDriver(metrics: WindowMetrics(widthPx: 300, heightPx: 200))
        let session2 = ViewSession({ => sizedButton("A") }, driver2,
            options: SessionOptions(eventQueueCapacity: 2))
        @Assert(session2.frame().toString() == "Presented")
        driver2.push(PlatformEvent.pointerMove(1.0, 1.0))
        driver2.push(PlatformEvent.pointerMove(2.0, 2.0))
        driver2.push(PlatformEvent.keyUp("x"))
        driver2.push(PlatformEvent.keyUp("y"))
        driver2.push(PlatformEvent.keyUp("z"))
        @Assert(session2.frame().toString() == "Idle")
        let st = session2.stats()
        @Assert(st.frames == 2 && st.frames == st.presentedFrames + st.skippedFrames)
        @Assert(st.eventsPolled == 5)
        @Assert(st.coalescedInputs == 1 && st.droppedInputs == 2 && st.inputsDispatched == 2)
        @Assert(st.lastFrameNs >= 0 && st.presentedFrames == 1 && st.skippedFrames == 1)

        // 释放：幂等、驱动释放、后续帧不访问驱动
        session2.dispose()
        session2.dispose()
        @Assert(session2.isClosed() && session2.stats().closed && driver2.isDisposed())
        let presentsBefore = driver2.presentCount()
        let polledBefore = session2.stats().eventsPolled
        @Assert(session2.frame().toString() == "Closed")
        @Assert(driver2.presentCount() == presentsBefore)
        @Assert(session2.stats().eventsPolled == polledBefore)
        @Assert(session2.run(maxIterations: 3).frames == 0)
    }
}

@Test
public class SessionResizeTest {
    @TestCase
    public func viewportResizeRebuildsViewWithNewWidth(): Unit {
        let holder = ResizeWidthHolder(400.0)
        let driver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 800, heightPx: 600, dpr: 2.0))
        let view = { =>
            Column([Button("A", modifier: Modifier.empty().size(Vp(holder.widthVp), Vp(40.0)))])
        }
        let session = ViewSession(view, driver)
        @Assert(session.frame().toString() == "Presented")
        let a1 = findButtonSemantics(session.app(), "A")
        @Assert(nearView(a1.bounds.width, 800.0))
        // 窗口放大到 1200x600（dpr 2 → 600x300 vp）：视图按新视口宽度重建并重新渲染
        holder.widthVp = 600.0
        driver.setMetrics(WindowMetrics(widthPx: 1200, heightPx: 600, dpr: 2.0))
        @Assert(session.frame().toString() == "Presented")
        let env = session.app().environment()
        @Assert(nearView(env.viewportWidthVp, 600.0) && nearView(env.viewportHeightVp, 300.0))
        let a2 = findButtonSemantics(session.app(), "A")
        @Assert(nearView(a2.bounds.width, 1200.0))
        let frame = driver.lastPresented().getOrThrow()
        @Assert(frame.widthPx == 1200 && frame.heightPx == 600)
        @Assert(frame.bitmap.width == 1200 && frame.bitmap.height == 600)
        @Assert(session.stats().presentedFrames == 2)
    }
}

@Test
public class SessionPartialPaintTest {
    @TestCase
    public func dialogDragFrameMatchesFullRender(): Unit {
        let open = Signal<Bool>(true)
        let driver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 200, heightPx: 160, dpr: 1.0))
        let session = ViewSession({ =>
            Stack([Dialog(open.value, "", message: "", onClose: { => open.value = false },
                key: "dlg", modifier: Modifier.empty().size(Vp(120.0), Vp(70.0))
                    .background(Color(0.9, 0.9, 0.9)))],
                alignment: Alignment.Center,
                modifier: Modifier.empty().size(Vp(200.0), Vp(160.0)).background(Color(0.2, 0.3, 0.4)))
        }, driver)
        @Assert(session.frame().toString() == "Presented")
        // 对话框 (40,45,120,70)：按下并拖动 +20,+15
        driver.push(PlatformEvent.pointerDown(100.0, 80.0))
        @Assert(session.frame().toString() == "Presented")
        driver.push(PlatformEvent.pointerMove(120.0, 95.0))
        @Assert(session.frame().toString() == "Presented")
        // 拖动帧走局部重绘（脏区非空）
        @Assert(session.app().lastPaintDirtyRect().isSome())
        // 局部重绘的呈现帧应与当前状态全量重绘逐像素一致
        let presented = driver.lastPresented().getOrThrow()
        let expected = session.app().renderToBitmap()
        @Assert(presented.bitmap.width == expected.width && presented.bitmap.height == expected.height)
        @Assert(presented.bitmap.pixels.size == expected.pixels.size)
        var mismatch = 0
        for (i in 0..presented.bitmap.pixels.size) {
            if (presented.bitmap.pixels[i] != expected.pixels[i]) { mismatch += 1 }
        }
        @Assert(mismatch == 0)
    }
}
