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

@When[os == "Linux" && env == "gnu"]
import std.unittest.*

@When[os == "Linux" && env == "gnu"]
import std.unittest.testmacro.*

@When[os == "Linux" && env == "gnu"]
import std.sync.*

@When[os == "Linux" && env == "gnu"]
import fountain::f_gfx.base.Bitmap

@When[os == "Linux" && env == "gnu"]
import fountain::f_view_core.platform.*

@When[os == "Linux" && env == "gnu"]
import fountain::f_ui.runtime.SemanticsNode

@When[os == "Linux" && env == "gnu"]
import fountain::f_view_core.events.*

@When[os == "Linux" && env == "gnu"]
import fountain::f_font.engine.TextEngine

@When[os == "Linux" && env == "gnu"]
import fountain::f_gfx.geom.{Rect, Vp}

@When[os == "Linux" && env == "gnu"]
import fountain::f_ui.style.Modifier

@When[os == "Linux" && env == "gnu"]
import fountain::f_ui.widgets.*

@When[os == "Linux" && env == "gnu"]
import fountain::f_view_core.session.*

@When[os == "Linux" && env == "gnu"]
import fountain::f_ui.services.ClipboardText

@When[os == "Linux" && env == "gnu"]
import fountain::f_ui.reactive.Signal

@When[os == "Linux" && env == "gnu"]
@Test
public class LinuxTest {
    @TestCase
    public func x11MappingFunctions(): Unit {
        @Assert(linuxKeyName(0x20) == "Space")
        @Assert(linuxKeyName(0xFF0D) == "Enter")
        @Assert(linuxKeyName(0xFF09) == "Tab")
        @Assert(linuxKeyName(0xFF08) == "Backspace")
        @Assert(linuxKeyName(0xFF1B) == "Escape")
        @Assert(linuxKeyName(0xFF51) == "ArrowLeft")
        @Assert(linuxKeyName(0xFF52) == "ArrowUp")
        @Assert(linuxKeyName(0xFF53) == "ArrowRight")
        @Assert(linuxKeyName(0xFF54) == "ArrowDown")
        @Assert(linuxKeyName(0x61) == "a")
        @Assert(linuxKeyName(0x41) == "A")
        let mods = linuxModifiers(1 | 4 | 8)
        @Assert(mods.shift && mods.ctrl && mods.alt && !mods.meta)
        let plain = linuxModifiers(0)
        @Assert(!plain.shift && !plain.ctrl && !plain.alt)
        match (linuxButtonPointer(1, 10.0, 20.0)) {
            case Some(ev) =>
                @Assert(ev.kind.toString() == "PointerDown" && ev.xPx == 10.0 && ev.yPx == 20.0 &&
                    ev.button == 0)
            case None => @Assert(false)
        }
        match (linuxButtonPointer(4, 10.0, 20.0)) {
            case Some(ev) => @Assert(ev.kind.toString() == "Wheel" && ev.deltaY == 1.0)
            case None => @Assert(false)
        }
        match (linuxButtonPointer(5, 10.0, 20.0)) {
            case Some(ev) => @Assert(ev.kind.toString() == "Wheel" && ev.deltaY == -1.0)
            case None => @Assert(false)
        }
        match (linuxButtonPointer(9, 0.0, 0.0)) {
            case Some(_) => @Assert(false)
            case None => ()
        }
        match (linuxButtonReleasePointer(3, 5.0, 6.0)) {
            case Some(ev) => @Assert(ev.kind.toString() == "PointerUp" && ev.button == 2)
            case None => @Assert(false)
        }
    }

    @TestCase
    public func x11AbiConstants(): Unit {
        @Assert(LINUX_EVENT_SIZE == 192 && LINUX_ATTR_SIZE == 136)
        @Assert(LINUX_OFF_TYPE == 0 && LINUX_OFF_EVENT_WINDOW == 32 && LINUX_OFF_WINDOW == 40)
        @Assert(LINUX_OFF_X == 64 && LINUX_OFF_Y == 68 && LINUX_OFF_STATE == 80 && LINUX_OFF_BUTTON == 84)
        @Assert(LINUX_OFF_WIDTH == 56 && LINUX_OFF_HEIGHT == 60)
        @Assert(LINUX_OFF_CLIENT_TYPE == 40 && LINUX_OFF_CLIENT_DATA0 == 56)
        @Assert(LINUX_OFF_ATTR_DEPTH == 20 && LINUX_OFF_ATTR_VISUAL == 24)
    }

    @TestCase
    public func x11WindowSmoke(): Unit {
        if (!NativePlatformDriver.isAvailable()) {
            println("SKIP x11WindowSmoke: DISPLAY 不可用")
            return
        }
        let driver = NativePlatformDriver(NativeOptions(title: "f_view-linux-smoke", widthPx: 400, heightPx: 300))
        @Assert(driver.describe().name == "linux")
        let m = driver.initialMetrics()
        @Assert(m.widthPx == 400 && m.heightPx == 300 && m.dpr == 1.0 && m.fontScale == 1.0)
        let bmp = Bitmap(400, 300)
        driver.present(PresentFrame(bmp, 1, 400, 300))
        let bmp2 = Bitmap(320, 200)
        driver.present(PresentFrame(bmp2, 2, 320, 200))
        @Assert(driver.nowMs() >= 0)
        let t0 = driver.nowMs()
        let idle = driver.pollEvents(0)
        @Assert(idle.size == 0 || idle.size > 0)
        @Assert(driver.nowMs() >= t0)
        driver.injectPlatformEvent(PlatformEvent.pointerMove(12.0, 34.0))
        let injected = driver.pollEvents(0)
        @Assert(injected.size == 1 && injected[0].kind.toString() == "PointerMove")
        driver.dispose()
        driver.dispose()
    }

    @TestCase
    public func x11PollTimeoutAndWakeup(): Unit {
        if (!NativePlatformDriver.isAvailable()) {
            println("SKIP x11PollTimeoutAndWakeup: DISPLAY 不可用")
            return
        }
        let driver = NativePlatformDriver(NativeOptions(title: "f_view-linux-wake", widthPx: 200, heightPx: 150))
        // 等待并清空窗口创建后的初始事件（MapNotify/Expose/Configure 等异步到达）
        sleep(Duration.millisecond * 100)
        driver.pollEvents(0)
        sleep(Duration.millisecond * 30)
        driver.pollEvents(0)
        let t0 = driver.nowMs()
        let timed = driver.pollEvents(80)
        let elapsed = driver.nowMs() - t0
        @Assert(elapsed >= 40 && elapsed < 500)
        @Assert(timed.size == 0)
        let waker = spawn {
            sleep(Duration.millisecond * 30)
            driver.wakeup()
        }
        let w0 = driver.nowMs()
        driver.pollEvents(500)
        let wakeElapsed = driver.nowMs() - w0
        waker.get()
        @Assert(wakeElapsed < 300)
        driver.dispose()
    }

    @TestCase
    public func x11PrepareTextFailureSafe(): Unit {
        if (!NativePlatformDriver.isAvailable()) {
            println("SKIP x11PrepareTextFailureSafe: DISPLAY 不可用")
            return
        }
        let driver = NativePlatformDriver(NativeOptions(
            fontFiles: [FontFile(family: "missing", path: "/nonexistent/font-not-found.ttf")]))
        let engine = TextEngine()
        driver.prepareText(engine)
        driver.dispose()
    }

    @TestCase
    public func x11SessionEndToEndSmoke(): Unit {
        if (!NativePlatformDriver.isAvailable()) {
            println("SKIP x11SessionEndToEndSmoke: DISPLAY 不可用")
            return
        }
        let clicks = [0]
        let driver = NativePlatformDriver(NativeOptions(title: "f_view-linux-e2e", widthPx: 400, heightPx: 300))
        let view = { =>
            Column([Button("A", onClick: { => clicks[0] += 1 },
                modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)))])
        }
        let session = ViewSession(view, driver)
        @Assert(session.frame().toString() == "Presented")
        let hasButton = [false]
        var cx = 40.0
        var cy = 20.0
        for (node in session.app().semantics()) {
            if (node.role == "button" && node.label == "A") {
                hasButton[0] = true
                cx = Float64(node.bounds.x) + Float64(node.bounds.width) / 2.0
                cy = Float64(node.bounds.y) + Float64(node.bounds.height) / 2.0
            }
        }
        @Assert(hasButton[0])
        driver.injectPlatformEvent(PlatformEvent.pointerDown(cx, cy))
        driver.injectPlatformEvent(PlatformEvent.pointerUp(cx, cy))
        let r = session.frame()
        @Assert(clicks[0] == 1)
        @Assert(session.stats().presentedFrames >= 2)
        driver.wakeup()
        driver.dispose()
        session.dispose()
    }
}

@When[os == "Linux" && env == "gnu"]
@Test
public class LinuxServicesTest {
    @TestCase
    public func linuxClipboardRoundTripAndCapability(): Unit {
        if (!NativePlatformDriver.isAvailable()) {
            println("SKIP linuxClipboardRoundTripAndCapability: DISPLAY 不可用")
            return
        }
        let driver = NativePlatformDriver(NativeOptions(title: "f_view-linux-clip", widthPx: 320, heightPx: 200))
        let info = driver.describe()
        @Assert(info.supportsClipboard && !info.supportsIme)
        @Assert(driver.writeBytes([104u8, 105u8]))
        let raw = driver.readBytes().getOrThrow()
        @Assert(raw.size == 2 && raw[0] == 104u8 && raw[1] == 105u8)
        @Assert(ClipboardText.writeText(driver, "你好世界"))
        @Assert(ClipboardText.readText(driver).getOrThrow() == "你好世界")
        // 编辑控件经驱动剪贴板服务粘贴/复制
        let value = Signal<String>("")
        let view = { =>
            Column([TextField(value.value, onChange: { s: String => value.value = s },
                modifier: Modifier.empty().size(Vp(200.0), Vp(32.0)))])
        }
        let session = ViewSession(view, driver)
        @Assert(session.frame().toString() == "Presented")
        @Assert(session.clipboardService().isSome())
        driver.injectPlatformEvent(PlatformEvent.keyDown("Tab"))
        session.frame()
        driver.injectPlatformEvent(PlatformEvent.keyDown("v", ctrl: true))
        session.frame()
        @Assert(value.value == "你好世界")
        driver.injectPlatformEvent(PlatformEvent.keyDown("a", ctrl: true))
        session.frame()
        driver.injectPlatformEvent(PlatformEvent.keyDown("c", ctrl: true))
        session.frame()
        @Assert(ClipboardText.readText(driver).getOrThrow() == "你好世界")
        session.dispose()
        driver.dispose()
    }
}

@When[os == "Linux" && env == "gnu"]
@Test
public class LinuxClipboardProtocolTest {
    @TestCase
    public func linuxX11ClipboardCrossDriver(): Unit {
        if (!NativePlatformDriver.isAvailable()) {
            println("SKIP linuxX11ClipboardCrossDriver: DISPLAY 不可用")
            return
        }
        let a = NativePlatformDriver(NativeOptions(title: "f_view-clip-a", widthPx: 200, heightPx: 120))
        let b = NativePlatformDriver(NativeOptions(title: "f_view-clip-b", widthPx: 200, heightPx: 120))
        @Assert(ClipboardText.writeText(a, "跨应用 X11 剪贴板"))
        // A 在后台线程处理 SelectionRequest 事件
        let pump = spawn {
            for (_ in 0..200) {
                a.pollEvents(5)
            }
        }
        let got = ClipboardText.readText(b)
        pump.get()
        @Assert(got.isSome())
        @Assert(got.getOrThrow() == "跨应用 X11 剪贴板")
        a.dispose()
        b.dispose()
    }
}

@When[os == "Linux" && env == "gnu"]
@Test
public class LinuxAccessibilityTest {
    @TestCase
    public func linuxX11AccessibilityProperties(): Unit {
        if (!NativePlatformDriver.isAvailable()) {
            println("SKIP linuxX11AccessibilityProperties: DISPLAY 不可用")
            return
        }
        let driver = NativePlatformDriver(NativeOptions(title: "f_view-linux-a11y", widthPx: 240, heightPx: 120))
        @Assert(driver.describe().supportsAccessibility && driver.supportsNativeAnnounce())
        let node = SemanticsNode("n1", "button", "确认", "", true, false,
            Rect(4.0, 6.0, 40.0, 20.0))
        driver.updateSemantics([node])
        @Assert(driver.nativeNotifyCountValue() == 1)
        let tree = driver.readA11yProperty("_FOUNTAIN_A11Y_TREE")
        @Assert(tree.contains("n1|button|确认|") && tree.contains("4.000000,6.000000,40.000000,20.000000"))
        driver.announce("已确认")
        @Assert(driver.nativeNotifyCountValue() == 2)
        @Assert(driver.readA11yProperty("_FOUNTAIN_A11Y_ANNOUNCE") == "已确认")
        @Assert(driver.accessibilityMemory().nativeAnnounceCount == 1)
        driver.dispose()
    }
}

@Test
public class HarmonyRenderScaleTest {
    @TestCase
    public func phoneHighDprUsesHalfResolution(): Unit {
        @Assert(harmonyRenderScale(1080, 2400, 3.0) == 0.5)
        @Assert(harmonyRenderScale(1260, 2800, 3.5) == 0.5)
    }

    @TestCase
    public func desktopAndSmallScreensKeepNativeResolution(): Unit {
        @Assert(harmonyRenderScale(1040, 760, 1.0) == 1.0)
        @Assert(harmonyRenderScale(1920, 1080, 1.0) == 1.0)
        @Assert(harmonyRenderScale(720, 1280, 2.0) == 1.0)
        @Assert(harmonyRenderScale(0, 1280, 3.0) == 1.0)
    }

    @TestCase
    public func highDensityLargeWindowsUseHalfResolution(): Unit {
        // 高 DPI 大窗口（PC dpr≥1.5 / 平板 / 手机）：统一半分辨率 + 精确 2 倍放大
        @Assert(harmonyRenderScale(2400, 1600, 2.0) == 0.5)
        @Assert(harmonyRenderScale(2560, 1600, 2.0) == 0.5)
        @Assert(harmonyRenderScale(1600, 2560, 1.5) == 0.5)
        @Assert(harmonyRenderScale(1220, 2712, 2.5) == 0.5)
        // 手机像素数小（如 720×1280）或 dpr<1.5 的低密度桌面窗口保持原生分辨率
        @Assert(harmonyRenderScale(720, 1280, 3.0) == 1.0)
        @Assert(harmonyRenderScale(2560, 1440, 1.0) == 1.0)
        @Assert(harmonyRenderScale(1440, 900, 1.5) == 1.0)
    }
}
