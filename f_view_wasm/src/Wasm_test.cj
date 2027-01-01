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
package fountain::f_view_wasm

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.geom.{Rect, Vp}
import fountain::f_font.engine.TextEngine
import fountain::f_ui.layout.*
import fountain::f_ui.style.Modifier
import fountain::f_ui.widgets.*
import fountain::f_ui.reactive.Signal
import fountain::f_view_core.events.*
import fountain::f_view_core.platform.*
import fountain::f_ui.runtime.SemanticsNode
import fountain::f_view_core.session.*

@Test
public class WasmTest {
    @TestCase
    public func wasmDriverMetricsAndPresent(): Unit {
        let host = MemoryWasmHost()
        let driver = WasmPlatformDriver(host, options: WasmDriverOptions(widthPx: 800, heightPx: 600, dpr: 2.0))
        @Assert(driver.describe().name == "wasm" && driver.describe().supportsTouch)
        let m = driver.initialMetrics()
        @Assert(m.widthPx == 800 && m.heightPx == 600 && m.dpr == 2.0 && m.fontScale == 1.0)
        let view = { => Column([Button("A")]) }
        let session = ViewSession(view, driver)
        @Assert(session.frame().toString() == "Presented")
        @Assert(host.presentCount() == 1)
        let frame = host.lastPresented().getOrThrow()
        @Assert(frame.widthPx == 800 && frame.heightPx == 600 && frame.rgba.size == 800 * 600 * 4)
        @Assert(host.wakeupCount() == 0)
        driver.wakeup()
        @Assert(host.wakeupCount() == 1)
        host.advance(1234)
        @Assert(driver.nowMs() == 1234)
        driver.configureMetrics(WindowMetrics(widthPx: 400, heightPx: 300, dpr: 1.5))
        @Assert(driver.metrics().dpr == 1.5 && driver.metrics().widthPx == 400)
        let evs = driver.pollEvents(0)
        @Assert(evs.size == 1 && evs[0].kind.toString() == "MetricsChanged")
        driver.prepareText(TextEngine())
        driver.dispose()
        driver.dispose()
    }

    @TestCase
    public func wasmEventCodecAndSessionClick(): Unit {
        let host = MemoryWasmHost()
        let driver = WasmPlatformDriver(host, options: WasmDriverOptions(widthPx: 400, heightPx: 300, dpr: 1.0))
        let clicks = [0]
        let view = { =>
            Column([Button("A", onClick: { => clicks[0] += 1 },
                modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)))])
        }
        let session = ViewSession(view, driver)
        @Assert(session.frame().toString() == "Presented")
        var cx = 40.0
        var cy = 20.0
        for (node in session.app().semantics()) {
            if (node.role == "button" && node.label == "A") {
                cx = Float64(node.bounds.x) + Float64(node.bounds.width) / 2.0
                cy = Float64(node.bounds.y) + Float64(node.bounds.height) / 2.0
            }
        }
        driver.onPointer(WasmEventKind.POINTER_DOWN, cx, cy)
        driver.onPointer(WasmEventKind.POINTER_UP, cx, cy)
        session.frame()
        @Assert(clicks[0] == 1)
        @Assert(host.presentCount() >= 2)
        // 纯编码映射
        match (WasmEventCodec.pointer(WasmEventKind.POINTER_MOVE, 12.0, 34.0, 0)) {
            case Some(ev) => @Assert(ev.kind.toString() == "PointerMove" && ev.xPx == 12.0 && ev.yPx == 34.0)
            case None => @Assert(false)
        }
        let wheel = WasmEventCodec.wheel(5.0, 6.0, 1.0, -2.0)
        @Assert(wheel.kind.toString() == "Wheel" && wheel.deltaX == 1.0 && wheel.deltaY == -2.0)
        let kd = WasmEventCodec.key(true, WasmEventCodec.normalizeDomKey(" "), false, false, false, false)
        @Assert(kd.kind.toString() == "KeyDown" && kd.key == "Space" && kd.text == " ")
        let ku = WasmEventCodec.key(false, "Enter", true, false, false, false)
        @Assert(ku.kind.toString() == "KeyUp" && ku.key == "Enter" && ku.shift)
        @Assert(WasmEventCodec.focus(false).kind.toString() == "FocusChanged" &&
            !WasmEventCodec.focus(false).focused)
        @Assert(WasmEventCodec.close().kind.toString() == "CloseRequested")
        driver.onFocus(false)
        driver.onClose()
        let evs = driver.pollEvents(0)
        var focusSeen = false
        var closeSeen = false
        for (ev in evs) {
            if (ev.kind.toString() == "FocusChanged") { focusSeen = true }
            if (ev.kind.toString() == "CloseRequested") { closeSeen = true }
        }
        @Assert(focusSeen && closeSeen)
        session.dispose()
        driver.dispose()
    }

    @TestCase
    public func wasmRegistryAndCoalescer(): Unit {
        let reg = WasmHandlerRegistry()
        let a = reg.register(42)
        let b = reg.register(7)
        @Assert(a == 1 && b == 2 && reg.size() == 2)
        @Assert(reg.lookup(a) == Some(42))
        @Assert(reg.remove(a))
        @Assert(reg.lookup(a).isNone() && reg.size() == 1)
        let co = WasmEventCoalescer()
        co.push(PlatformEvent.pointerMove(1.0, 1.0))
        co.push(PlatformEvent.pointerMove(2.0, 2.0))
        co.push(PlatformEvent.pointerMove(3.0, 3.0))
        co.push(PlatformEvent.wheel(0.0, 0.0, deltaY: 1.0))
        co.push(PlatformEvent.wheel(0.0, 0.0, deltaY: 2.0))
        co.push(PlatformEvent.focusChanged(true))
        co.push(PlatformEvent.closeRequested())
        let out = co.take()
        @Assert(co.merged() == 3)
        @Assert(out.size == 4)
        @Assert(out[0].kind.toString() == "PointerMove" && out[0].xPx == 3.0)
        @Assert(out[1].kind.toString() == "Wheel" && out[1].deltaY == 2.0)
        @Assert(out[2].kind.toString() == "FocusChanged")
        @Assert(out[3].kind.toString() == "CloseRequested")
        @Assert(co.take().size == 0)
    }
}

@Test
public class WasmServicesTest {
    @TestCase
    public func wasmServicesImeClipboard(): Unit {
        let host = MemoryWasmHost()
        let driver = WasmPlatformDriver(host, options: WasmDriverOptions(widthPx: 300, heightPx: 120))
        let info = driver.describe()
        @Assert(info.supportsClipboard && info.supportsIme && info.supportsTouch)
        @Assert(driver.writeBytes([10u8, 20u8]))
        @Assert(host.clipboardData().getOrThrow()[1] == 20u8)
        @Assert(driver.readBytes().getOrThrow().size == 2)
        let value = Signal<String>("")
        let view = { =>
            Column([TextField(value.value, onChange: { s: String => value.value = s },
                modifier: Modifier.empty().size(Vp(200.0), Vp(32.0)))])
        }
        let session = ViewSession(view, driver)
        @Assert(session.frame().toString() == "Presented")
        @Assert(session.clipboardService().isSome() && session.imeService().isSome())
        driver.onKey(true, "Tab")
        session.frame()
        @Assert(driver.imeStartCount() == 1)
        driver.onImePreedit("ni", caret: 2)
        session.frame()
        @Assert(value.value == "")
        driver.onImeCommit("你好")
        session.frame()
        @Assert(value.value == "你好")
        driver.onKey(true, "a", ctrl: true)
        driver.onKey(true, "c", ctrl: true)
        session.frame()
        @Assert(host.clipboardData().getOrThrow().size > 0)
        driver.onKey(true, "x", ctrl: true)
        session.frame()
        @Assert(value.value == "")
        driver.onKey(true, "v", ctrl: true)
        session.frame()
        @Assert(value.value == "你好")
        session.dispose()
        @Assert(driver.imeStopCount() == 1)
    }
}

@Test
public class WasmAccessibilityTest {
    @TestCase
    public func wasmDomAriaBridge(): Unit {
        let host = MemoryWasmHost()
        let driver = WasmPlatformDriver(host, options: WasmDriverOptions(widthPx: 300, heightPx: 120))
        let info = driver.describe()
        @Assert(info.supportsAccessibility && driver.supportsNativeAnnounce())
        let node = SemanticsNode("n1", "button", "Run", "", true, false,
            Rect(1.0, 2.0, 30.0, 12.0))
        driver.updateSemantics([node])
        @Assert(host.accessibilityUpdateCount() == 1)
        let tree = host.accessibilityTree()
        @Assert(tree.contains("n1|button|Run|") && tree.contains("1.000000,2.000000,30.000000,12.000000"))
        driver.announce("已点击")
        @Assert(host.accessibilityAnnouncements().size == 1 && host.accessibilityAnnouncements()[0] == "已点击")
        @Assert(driver.accessibilityMemory().nativeAnnounceCount == 1)
    }
}
