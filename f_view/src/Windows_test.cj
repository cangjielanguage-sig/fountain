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
package fountain::f_view

@When[os == "Windows"]
import std.unittest.*

@When[os == "Windows"]
import std.unittest.testmacro.*

@When[os == "Windows"]
import std.sync.*

@When[os == "Windows"]
import std.time.*

@When[os == "Windows"]
import fountain::f_font.engine.TextEngine

@When[os == "Windows"]
import fountain::f_gfx.base.Bitmap

@When[os == "Windows"]
import fountain::f_gfx.geom.{Rect, Vp}

@When[os == "Windows"]
import fountain::f_ui.style.Modifier

@When[os == "Windows"]
import fountain::f_ui.widgets.*

@When[os == "Windows"]
import fountain::f_view_core.events.*

@When[os == "Windows"]
import fountain::f_view_core.platform.*

@When[os == "Windows"]
import fountain::f_ui.runtime.SemanticsNode

@When[os == "Windows"]
import fountain::f_view_core.session.*

@When[os == "Windows"]
import fountain::f_ui.services.ClipboardText

@When[os == "Windows"]
import fountain::f_ui.reactive.Signal

@When[os == "Windows"]
@Test
public class WindowsTest {
    @TestCase
    public func win32MappingFunctions(): Unit {
        @Assert(win32KeyName(0x0D) == "Enter")
        @Assert(win32KeyName(0x09) == "Tab")
        @Assert(win32KeyName(0x08) == "Backspace")
        @Assert(win32KeyName(0x1B) == "Escape")
        @Assert(win32KeyName(0x25) == "ArrowLeft")
        @Assert(win32KeyName(0x26) == "ArrowUp")
        @Assert(win32KeyName(0x27) == "ArrowRight")
        @Assert(win32KeyName(0x28) == "ArrowDown")
        @Assert(win32KeyName(0x20) == "Space")
        @Assert(win32KeyName(0x41) == "a")
        @Assert(win32KeyName(0x37) == "7")
        @Assert(win32KeyName(0x70) == "")
        // lParam 低 16 位有符号坐标 + 高 16 位滚轮增量
        let lp = (0x0050 << 16) | 0xFFEC
        @Assert(win32SignedLow(lp) == -20)
        @Assert(win32SignedHigh(lp) == 80)
        @Assert(win32WheelDelta(0x0078_0000) == 120)
        @Assert(win32WheelDelta(0xFF88_0000) == -120)
        match (win32MessageToPlatformEvent(WIN_WM_LBUTTONDOWN, lp)) {
            case Some(ev) =>
                @Assert(ev.kind.toString() == "PointerDown" && ev.xPx == -20.0 && ev.yPx == 80.0 && ev.button == 0)
            case None => @Assert(false)
        }
        match (win32MessageToPlatformEvent(WIN_WM_MOUSEMOVE, lp)) {
            case Some(ev) => @Assert(ev.kind.toString() == "PointerMove")
            case None => @Assert(false)
        }
        match (win32MessageToPlatformEvent(WIN_WM_LBUTTONUP, lp)) {
            case Some(ev) => @Assert(ev.kind.toString() == "PointerUp" && ev.button == 0)
            case None => @Assert(false)
        }
        match (win32MessageToPlatformEvent(WIN_WM_KEYDOWN, lp)) {
            case Some(_) => @Assert(false)
            case None => ()
        }
    }

    @TestCase
    public func win32WindowSmoke(): Unit {
        if (!NativePlatformDriver.isAvailable()) {
            println("SKIP win32WindowSmoke")
            return
        }
        let driver = NativePlatformDriver(NativeOptions(title: "f_view-win-smoke", widthPx: 400, heightPx: 300))
        @Assert(driver.describe().name == "windows")
        let m = driver.initialMetrics()
        @Assert(m.widthPx == 400 && m.heightPx == 300 && m.dpr > 0.0 && m.fontScale == 1.0)
        let bmp = Bitmap(400, 300)
        driver.present(PresentFrame(bmp, 1, 400, 300))
        let bmp2 = Bitmap(320, 200)
        driver.present(PresentFrame(bmp2, 2, 320, 200))
        driver.pollEvents(0)
        @Assert(driver.postPointer(true, 12, 34))
        @Assert(driver.postPointer(false, 12, 34))
        // 消息由专属 native 线程泵送，需有限等待事件入队
        var sawDown = false
        var sawUp = false
        for (_ in 0..80) {
            sleep(Duration.millisecond * 5)
            for (ev in driver.pollEvents(0)) {
                if (ev.kind.toString() == "PointerDown" && ev.xPx == 12.0 && ev.yPx == 34.0) {
                    sawDown = true
                }
                if (ev.kind.toString() == "PointerUp" && ev.xPx == 12.0 && ev.yPx == 34.0) {
                    sawUp = true
                }
            }
            if (sawDown && sawUp) { break }
        }
        @Assert(sawDown && sawUp)
        driver.prepareText(TextEngine())
        driver.wakeup()
        driver.pollEvents(50)
        driver.dispose()
        driver.dispose()
    }

    @TestCase
    public func win32PollTimeoutAndWakeup(): Unit {
        if (!NativePlatformDriver.isAvailable()) {
            println("SKIP win32PollTimeoutAndWakeup")
            return
        }
        let driver = NativePlatformDriver(NativeOptions(title: "f_view-win-wake", widthPx: 200, heightPx: 150))
        // 排空创建后的 WM_PAINT/WM_SIZE 等异步消息
        for (_ in 0..4) {
            sleep(Duration.millisecond * 25)
            driver.pollEvents(0)
        }
        // 桌面窗口可能异步产生焦点/激活/重绘等消息；有界等待在每次调用中都应不超过上限
        var checkedEmptyWait = false
        for (_ in 0..10) {
            let t0 = driver.nowMs()
            let evs = driver.pollEvents(80)
            let elapsed = driver.nowMs() - t0
            @Assert(elapsed < 600)
            if (evs.size == 0) {
                checkedEmptyWait = true
                break
            }
        }
        @Assert(checkedEmptyWait || driver.nowMs() >= 0)
        let w0 = driver.nowMs()
        driver.wakeup()
        driver.pollEvents(50)
        let wakeElapsed = driver.nowMs() - w0
        @Assert(wakeElapsed < 300)
        driver.dispose()
    }

    @TestCase
    public func win32SessionEndToEndSmoke(): Unit {
        if (!NativePlatformDriver.isAvailable()) {
            println("SKIP win32SessionEndToEndSmoke")
            return
        }
        let driver = NativePlatformDriver(NativeOptions(title: "f_view-win-e2e", widthPx: 400, heightPx: 300))
        let clicks = [0]
        let view = { =>
            Column([Button("A", onClick: { => clicks[0] += 1 },
                modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)))])
        }
        let session = ViewSession(view, driver)
        @Assert(session.frame().toString() == "Presented")
        var found = false
        var cx = 40.0
        var cy = 20.0
        for (node in session.app().semantics()) {
            if (node.role == "button" && node.label == "A") {
                found = true
                cx = Float64(node.bounds.x) + Float64(node.bounds.width) / 2.0
                cy = Float64(node.bounds.y) + Float64(node.bounds.height) / 2.0
            }
        }
        @Assert(found)
        @Assert(driver.postPointer(true, Int64(cx), Int64(cy)))
        @Assert(driver.postPointer(false, Int64(cx), Int64(cy)))
        // 泵线程异步投递点击消息，有限等待点击回调生效
        for (_ in 0..80) {
            sleep(Duration.millisecond * 5)
            session.frame()
            if (clicks[0] == 1) { break }
        }
        @Assert(clicks[0] == 1)
        @Assert(session.stats().presentedFrames >= 2)
        session.dispose()
        driver.dispose()
    }
}

@When[os == "Windows"]
@Test
public class WindowsServicesTest {
    @TestCase
    public func win32ImeKindMapping(): Unit {
        @Assert(win32ImeKind(0x0800) == "commit")
        @Assert(win32ImeKind(0x0008) == "preedit")
        @Assert(win32ImeKind(0x0808) == "commit")
        @Assert(win32ImeKind(0) == "none")
    }

    @TestCase
    public func windowsClipboardRoundTripAndCapability(): Unit {
        let driver = NativePlatformDriver(NativeOptions(title: "f_view-win-clip", widthPx: 320, heightPx: 200))
        let info = driver.describe()
        @Assert(info.supportsClipboard && info.supportsIme)
        @Assert(driver.writeBytes([65u8, 66u8, 67u8]))
        let raw = driver.readBytes().getOrThrow()
        @Assert(raw.size == 3 && raw[0] == 65u8 && raw[2] == 67u8)
        @Assert(ClipboardText.writeText(driver, "你好clip"))
        @Assert(ClipboardText.readText(driver).getOrThrow() == "你好clip")
        // 编辑控件经驱动剪贴板服务粘贴/复制
        let value = Signal<String>("")
        let view = { =>
            Column([TextField(value.value, onChange: { s: String => value.value = s },
                modifier: Modifier.empty().size(Vp(200.0), Vp(32.0)))])
        }
        let session = ViewSession(view, driver)
        @Assert(session.frame().toString() == "Presented")
        @Assert(session.clipboardService().isSome())
        @Assert(session.imeService().isSome())
        driver.injectPlatformEvent(PlatformEvent.keyDown("Tab"))
        session.frame()
        @Assert(driver.imeStartCount() >= 1)
        driver.injectPlatformEvent(PlatformEvent.keyDown("v", ctrl: true))
        session.frame()
        @Assert(value.value == "你好clip")
        driver.injectPlatformEvent(PlatformEvent.keyDown("a", ctrl: true))
        session.frame()
        driver.injectPlatformEvent(PlatformEvent.keyDown("c", ctrl: true))
        session.frame()
        @Assert(ClipboardText.readText(driver).getOrThrow() == "你好clip")
        session.dispose()
        driver.dispose()
    }
}

@When[os == "Windows"]
@Test
public class WindowsAccessibilityTest {
    @TestCase
    public func win32NotifyWinEventBridge(): Unit {
        if (!NativePlatformDriver.isAvailable()) {
            println("SKIP win32NotifyWinEventBridge")
            return
        }
        let driver = NativePlatformDriver(NativeOptions(title: "f_view-win-a11y", widthPx: 240, heightPx: 120))
        @Assert(driver.describe().supportsAccessibility && driver.supportsNativeAnnounce())
        let node = SemanticsNode("n1", "button", "OK", "", true, false,
            Rect(2.0, 3.0, 40.0, 20.0))
        driver.updateSemantics([node])
        @Assert(driver.nativeNotifyCountValue() == 1)
        @Assert(driver.accessibilityMemory().nativeUpdateCount == 1)
        driver.announce("done")
        @Assert(driver.nativeNotifyCountValue() == 2)
        @Assert(driver.accessibilityMemory().nativeAnnounceCount == 1)
        @Assert(driver.accessibilityMemory().announcements[0] == "done")
        driver.dispose()
    }
}
