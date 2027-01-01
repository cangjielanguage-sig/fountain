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
import fountain::f_gfx.base.Bitmap
import fountain::f_font.engine.TextEngine
import fountain::f_ui.layout.{Insets, UiException}
import fountain::f_view_core.events.*
import fountain::f_view_core.platform.*

@Test
public class PlatformTest {
    @TestCase
    public func windowMetricsValidationAndEquality(): Unit {
        let m = WindowMetrics(widthPx: 800, heightPx: 600, dpr: 2.0, fontScale: 1.5,
            safeArea: Insets(top: 10.0, bottom: 5.0), reduceTransparency: true)
        @Assert(m.widthPx == 800 && m.heightPx == 600 && m.dpr == 2.0 && m.fontScale == 1.5 &&
            m.safeArea.top == 10.0 && m.reduceTransparency && !m.reduceMotion)
        let same = WindowMetrics(widthPx: 800, heightPx: 600, dpr: 2.0, fontScale: 1.5,
            safeArea: Insets(top: 10.0, bottom: 5.0), reduceTransparency: true)
        @Assert(m.equalsMetrics(same))
        @Assert(!m.equalsMetrics(m.withSize(801, 600)))
        @Assert(!m.equalsMetrics(m.withDpr(1.0)))
        @Assert(!m.equalsMetrics(m.withFontScale(1.0)))
        @Assert(!m.equalsMetrics(m.withSafeArea(Insets())))
        @Assert(!m.equalsMetrics(m.withAccessibility(false, true)))
        expectViewError({ => WindowMetrics(widthPx: 0, heightPx: 100) }, "InvalidArgument")
        expectViewError({ => WindowMetrics(widthPx: 100, heightPx: -1) }, "InvalidArgument")
        expectViewError({ => WindowMetrics(dpr: 0.0) }, "InvalidArgument")
        expectViewError({ => WindowMetrics(fontScale: 0.0) }, "InvalidArgument")
    }

    @TestCase
    public func fakePlatformDriverBehaviour(): Unit {
        let hookCalls = [0]
        let fake = FakePlatformDriver(info: PlatformInfo(name: "fake-host", supportsIme: true),
            metrics: WindowMetrics(widthPx: 320, heightPx: 200),
            textHook: Some({ e: TextEngine =>
                hookCalls[0] += 1
            }), nowMs: 100)
        @Assert(fake.describe().name == "fake-host" && fake.describe().supportsIme)
        @Assert(fake.initialMetrics().widthPx == 320 && fake.metrics().heightPx == 200)
        @Assert(fake.nowMs() == 100)
        fake.advance(50)
        @Assert(fake.nowMs() == 150)
        fake.setNow(7)
        @Assert(fake.nowMs() == 7)

        // 事件队列：取出即清空
        fake.push(PlatformEvent.pointerMove(1.0, 2.0))
        fake.push(PlatformEvent.keyDown("Tab"))
        let batch = fake.pollEvents(0)
        @Assert(batch.size == 2 && batch[0].kind.toString() == "PointerMove" && batch[1].key == "Tab")
        @Assert(fake.pollEvents(0).size == 0)

        // 度量通知开关
        fake.setMetrics(WindowMetrics(widthPx: 500, heightPx: 400), notify: false)
        @Assert(fake.metrics().widthPx == 500 && fake.pollEvents(0).size == 0)
        fake.setMetrics(WindowMetrics(widthPx: 600, heightPx: 400), notify: true)
        let metricsEvents = fake.pollEvents(0)
        @Assert(metricsEvents.size == 1 && metricsEvents[0].kind.toString() == "MetricsChanged")

        // 文本准备 hook
        let engine = TextEngine()
        fake.prepareText(engine)
        @Assert(hookCalls[0] == 1 && fake.wasTextPrepared())

        // 呈现与唤醒记录
        let bmp = Bitmap(10, 10)
        fake.present(PresentFrame(bmp, 1, 10, 10))
        fake.present(PresentFrame(bmp, 2, 10, 10))
        @Assert(fake.presentCount() == 2)
        @Assert(fake.lastPresented().getOrThrow().generation == 2)
        fake.wakeup()
        fake.wakeup()
        @Assert(fake.wakeupCount() == 2)

        // 释放幂等，释放后不再记录呈现
        fake.dispose()
        fake.dispose()
        @Assert(fake.isDisposed())
        fake.present(PresentFrame(bmp, 3, 10, 10))
        @Assert(fake.presentCount() == 2)
    }
}
