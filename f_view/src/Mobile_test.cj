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

import fountain::f_gfx.geom.Rect
import fountain::f_ui.widgets.Column
import fountain::f_view_core.session.{SessionOptions, ViewSession}

@When[os == "Linux" && env == "android"]
import std.unittest.*
@When[os == "Linux" && env == "android"]
import std.unittest.testmacro.*
@When[os == "Linux" && env == "android"]
import fountain::f_view_core.events.PlatformEvent
@When[os == "Linux" && env == "ohos"]
import std.unittest.*
@When[os == "Linux" && env == "ohos"]
import std.unittest.testmacro.*
@When[os == "Linux" && env == "ohos"]
import fountain::f_gfx.base.Bitmap
@When[os == "Linux" && env == "ohos"]
import fountain::f_view_core.platform.PresentFrame





@When[os == "Linux" && env == "android"]
@Test
public class AndroidTest {
    @TestCase
    public func androidMappingsAndDriver(): Unit {
        @Assert(androidPointerKind(0) == 1 && androidPointerKind(1) == 2 && androidPointerKind(2) == 0 &&
            androidPointerKind(3) == 3 && androidPointerKind(9) == -1)
        @Assert(androidKeyName(66) == "Enter" && androidKeyName(61) == "Tab" && androidKeyName(67) == "Backspace")
        @Assert(androidKeyName(111) == "Escape" && androidKeyName(62) == "Space")
        @Assert(androidKeyName(19) == "ArrowUp" && androidKeyName(20) == "ArrowDown")
        @Assert(androidKeyName(21) == "ArrowLeft" && androidKeyName(22) == "ArrowRight")
        @Assert(androidKeyName(29) == "a" && androidKeyName(54) == "z")
        let m = androidKeyModifiers(1 | 2 | 4096 | 65536)
        @Assert(m.shift && m.ctrl && m.alt && m.meta)
        match (androidTouchEvent(0, 120.0, 80.0)) {
            case Some(ev) => @Assert(ev.kind.toString() == "PointerDown" && ev.xPx == 120.0 && ev.yPx == 80.0)
            case None => @Assert(false)
        }
        let driver = NativePlatformDriver(NativeOptions(widthPx: 400, heightPx: 300))
        @Assert(driver.describe().name == "android" && driver.describe().supportsTouch)
        driver.onPointer(0, 120.0, 80.0)
        driver.onPointer(1, 120.0, 80.0)
        let evs = driver.pollEvents(0)
        @Assert(evs.size == 2 && evs[0].kind.toString() == "PointerDown" && evs[1].kind.toString() == "PointerUp")
        driver.updateMetrics(800, 600, 2.0)
        @Assert(driver.metrics().widthPx == 800 && driver.metrics().dpr == 2.0)
        @Assert(driver.pollEvents(0).size == 1)
        driver.dispose()
        driver.dispose()
    }
}



@When[os == "Linux" && env == "ohos"]
@Test
public class HarmonyTest {
    @TestCase
    public func harmonyMappingsAndLifecycle(): Unit {
        @Assert(harmonyPointerKind(0) == 1 && harmonyPointerKind(1) == 2 && harmonyPointerKind(2) == 0 &&
            harmonyPointerKind(9) == -1)
        @Assert(harmonyKeyName(2054) == "Enter" && harmonyKeyName(2050) == "Space")
        @Assert(harmonyKeyName(2012) == "ArrowUp" && harmonyKeyName(2017) == "a")
        match (harmonyTouchEvent(0, 10.0, 20.0)) {
            case Some(ev) => @Assert(ev.kind.toString() == "PointerDown" && ev.xPx == 10.0)
            case None => @Assert(false)
        }
        let driver = NativePlatformDriver(NativeOptions(widthPx: 400, heightPx: 300))
        @Assert(driver.describe().name == "harmony")
        driver.onSurfaceChanged(640, 480)
        @Assert(driver.metrics().widthPx == 640 && driver.metrics().heightPx == 480)
        let evs = driver.pollEvents(0)
        @Assert(evs.size == 1 && evs[0].kind.toString() == "MetricsChanged")
        driver.onTouch(0, 50.0, 60.0)
        driver.onKey(true, 2054)
        let evs2 = driver.pollEvents(0)
        @Assert(evs2.size == 2 && evs2[0].kind.toString() == "PointerDown" && evs2[1].key == "Enter")
        driver.dispose()
        driver.dispose()
    }

    @TestCase
    public func harmonyPresentRecordsFrame(): Unit {
        let driver = NativePlatformDriver(NativeOptions(widthPx: 64, heightPx: 48))
        @Assert(driver.lastPresentedFrame().isNone())
        @Assert(driver.presentedFrameCount() == 0)
        let bmp = Bitmap(64, 48)
        driver.present(PresentFrame(bmp, 1, 64, 48))
        @Assert(driver.presentedFrameCount() == 1)
        match (driver.lastPresentedFrame()) {
            case Some(f) =>
                @Assert(f.generation == 1 && f.widthPx == 64 && f.heightPx == 48 && f.bitmap.width == 64)
            case None => @Assert(false)
        }
        driver.dispose()
        driver.present(PresentFrame(bmp, 2, 64, 48))
        @Assert(driver.presentedFrameCount() == 1)
        match (driver.lastPresentedFrame()) {
            case Some(f) => @Assert(f.generation == 1)
            case None => @Assert(false)
        }
    }
}

@When[os == "Linux" && env == "android"]
@Test
public class AndroidServicesTest {
    @TestCase
    public func androidClipboardAndImeService(): Unit {
        let driver = NativePlatformDriver(NativeOptions(widthPx: 400, heightPx: 300))
        let info = driver.describe()
        @Assert(info.supportsClipboard && info.supportsIme)
        @Assert(driver.writeBytes([1u8, 2u8, 3u8]))
        @Assert(driver.readBytes().getOrThrow().size == 3)
        @Assert(driver.readBytes().getOrThrow().size > 0)
        let session = ViewSession({ => Column([]) }, driver,
            options: SessionOptions(diagnosticsEnabled: true))
        @Assert(session.clipboardService().isSome() && session.imeService().isSome())
        @Assert(session.frame().toString() == "Presented")
        driver.startIme(Rect(1.0, 2.0, 3.0, 4.0))
        @Assert(driver.imeStartCount() == 1)
        driver.stopIme()
        @Assert(driver.imeStopCount() == 1)
        session.dispose()
    }
}

@When[os == "Linux" && env == "ohos"]
@Test
public class HarmonyServicesTest {
    @TestCase
    public func harmonyClipboardAndImeService(): Unit {
        let driver = NativePlatformDriver(NativeOptions(widthPx: 400, heightPx: 300))
        let info = driver.describe()
        @Assert(info.supportsClipboard && info.supportsIme)
        @Assert(driver.writeBytes([4u8, 5u8]))
        @Assert(driver.readBytes().getOrThrow().size == 2)
        let session = ViewSession({ => Column([]) }, driver)
        @Assert(session.clipboardService().isSome() && session.imeService().isSome())
        @Assert(session.frame().toString() == "Presented")
        driver.startIme(Rect(1.0, 2.0, 3.0, 4.0))
        @Assert(driver.imeStartCount() == 1)
        driver.stopIme()
        @Assert(driver.imeStopCount() == 1)
        session.dispose()
    }
}
