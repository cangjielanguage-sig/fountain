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
import fountain::f_gfx.geom.{Rect, Vp}
import fountain::f_ui.style.Modifier
import fountain::f_ui.widgets.*
import fountain::f_ui.reactive.Signal
import fountain::f_ui.services.{ClipboardService, ClipboardText}
import fountain::f_font.engine.TextEngine
import fountain::f_ui.events.{ImeEvent, ImeKind, KeyEvent, KeyKind}
import fountain::f_view_core.events.*
import fountain::f_view_core.platform.*
import fountain::f_view_core.session.*

/** 仅实现 PlatformDriver 的旧式驱动：用于验证服务探测返回 None 且行为兼容。 */
class BareDriver <: PlatformDriver {
    let inner: FakePlatformDriver

    init(inner!: FakePlatformDriver = FakePlatformDriver()) {
        this.inner = inner
    }

    public func describe(): PlatformInfo { this.inner.describe() }
    public func initialMetrics(): WindowMetrics { this.inner.initialMetrics() }
    public func metrics(): WindowMetrics { this.inner.metrics() }
    public func prepareText(engine: TextEngine): Unit { this.inner.prepareText(engine) }
    public func pollEvents(timeoutMs: Int64): Array<PlatformEvent> { this.inner.pollEvents(timeoutMs) }
    public func present(frame: PresentFrame): Unit { this.inner.present(frame) }
    public func wakeup(): Unit { this.inner.wakeup() }
    public func nowMs(): Int64 { this.inner.nowMs() }
    public func dispose(): Unit { this.inner.dispose() }
}

@Test
public class ServicesCoreTest {
    @TestCase
    public func eventsAndQueueImeCompatibility(): Unit {
        let pre = PlatformEvent.imePreedit("ni", caret: 2)
        let com = PlatformEvent.imeCommit("你")
        let can = PlatformEvent.imeCancel()
        @Assert(pre.kind.toString() == "ImePreedit" && pre.text == "ni" && pre.caret == 2)
        @Assert(com.kind.toString() == "ImeCommit" && com.text == "你")
        @Assert(can.kind.toString() == "ImeCancel")
        let q = InputQueue(capacity: 8)
        q.pushIme(ImeEvent(ImeKind.Preedit, "ni", caret: 2))
        q.pushKey(KeyEvent(KeyKind.Down, "a", text: "a"))
        q.pushIme(ImeEvent(ImeKind.Commit, "你"))
        let out = q.drain()
        @Assert(out.size == 3)
        @Assert(out[0].ime.isSome() && out[0].ime.getOrThrow().kind.toString() == "Preedit")
        @Assert(out[1].key.isSome() && out[2].ime.getOrThrow().kind.toString() == "Commit")
    }

    @TestCase
    public func fakeDriverServicesAndProbe(): Unit {
        let driver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 200, heightPx: 100))
        @Assert(driver.writeBytes([65u8, 66u8]))
        @Assert(driver.readBytes().getOrThrow()[0] == 65u8)
        @Assert(ClipboardText.readText(driver).getOrThrow() == "AB")
        @Assert(ClipboardText.writeText(driver, "你好"))
        @Assert(ClipboardText.readText(driver).getOrThrow() == "你好")
        driver.startIme(Rect(1.0, 2.0, 3.0, 4.0))
        driver.updateImeCursor(Rect(5.0, 6.0, 3.0, 4.0))
        driver.stopIme()
        @Assert(driver.imeStarted() == 1 && driver.imeUpdated() == 1 && driver.imeStopped() == 1)
        // 探测：实现服务的驱动返回 Some，旧式驱动返回 None
        let s1 = ViewSession({ => Column([]) }, driver)
        @Assert(s1.clipboardService().isSome() && s1.imeService().isSome())
        let bare = BareDriver()
        let s2 = ViewSession({ => Column([]) }, bare)
        @Assert(s2.clipboardService().isNone() && s2.imeService().isNone())
        @Assert(s2.frame().toString() == "Presented")
        s1.dispose()
        s2.dispose()
    }

    @TestCase
    public func viewSessionImeAndClipboardEndToEnd(): Unit {
        let driver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 300, heightPx: 120))
        let value = Signal<String>("")
        let view = { =>
            Column([
                TextField(value.value, onChange: { s: String => value.value = s },
                    modifier: Modifier.empty().size(Vp(200.0), Vp(32.0))),
                Button("B", modifier: Modifier.empty().size(Vp(80.0), Vp(30.0)))
            ])
        }
        let session = ViewSession(view, driver)
        @Assert(session.frame().toString() == "Presented")
        driver.push(PlatformEvent.keyDown("Tab"))
        session.frame()
        @Assert(driver.imeStarted() == 1 && driver.imeRect().isSome())
        // 预编辑不写入模型
        driver.push(PlatformEvent.imePreedit("ni", caret: 2))
        session.frame()
        @Assert(value.value == "")
        driver.push(PlatformEvent.imeCommit("你好"))
        session.frame()
        @Assert(value.value == "你好")
        // 取消预编辑
        driver.push(PlatformEvent.imePreedit("x", caret: 1))
        session.frame()
        driver.push(PlatformEvent.imeCancel())
        session.frame()
        @Assert(value.value == "你好")
        // 剪贴板：全选→剪切→粘贴
        driver.push(PlatformEvent.keyDown("a", ctrl: true))
        session.frame()
        driver.push(PlatformEvent.keyDown("x", ctrl: true))
        session.frame()
        @Assert(value.value == "")
        @Assert(driver.clipboardBytes().isSome())
        @Assert(ClipboardText.readText(driver).getOrThrow() == "你好")
        driver.push(PlatformEvent.keyDown("v", ctrl: true))
        session.frame()
        @Assert(value.value == "你好")
        // 焦点离开编辑控件时停止 IME
        driver.push(PlatformEvent.focusChanged(false))
        driver.push(PlatformEvent.keyDown("Tab"))
        session.frame()
        @Assert(driver.imeStopped() >= 1)
        session.dispose()
    }
}
