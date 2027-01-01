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

@When[os == "macOS"]
import std.unittest.*
@When[os == "macOS"]
import std.unittest.testmacro.*
@When[os == "iOS" && fview_watchos == "0"]
import std.unittest.*
@When[os == "iOS" && fview_watchos == "0"]
import std.unittest.testmacro.*
@When[os == "iOS" && fview_watchos == "0"]
import fountain::f_ui.layout.*
@When[fview_watchos == "1"]
import std.unittest.*
@When[fview_watchos == "1"]
import std.unittest.testmacro.*
@When[fview_watchos == "1"]
import fountain::f_ui.layout.*




@When[os == "macOS"]
@Test
public class MacosTest {
    @TestCase
    public func macKeyMapping(): Unit {
        @Assert(macKeyName(36) == "Enter")
        @Assert(macKeyName(48) == "Tab")
        @Assert(macKeyName(51) == "Backspace")
        @Assert(macKeyName(53) == "Escape")
        @Assert(macKeyName(49) == "Space")
        @Assert(macKeyName(123) == "ArrowLeft" && macKeyName(124) == "ArrowRight")
        @Assert(macKeyName(125) == "ArrowDown" && macKeyName(126) == "ArrowUp")
        @Assert(macKeyName(0) == "a" && macKeyName(6) == "z" && macKeyName(12) == "q")
        @Assert(macKeyName(999) == "")
    }
}




@When[os == "iOS" && fview_watchos == "0"]
@Test
public class IosTest {
    @TestCase
    public func iosMetricsAndKeyMapping(): Unit {
        let m = iosMetricsFromArray([1200.0, 780.0, 3.0, 47.0, 0.0, 34.0, 0.0, 1.2])
        @Assert(m.widthPx == 1200 && m.heightPx == 780 && m.dpr == 3.0 && m.fontScale == 1.2)
        @Assert(m.safeArea.top == 47.0 && m.safeArea.bottom == 34.0 && m.safeArea.left == 0.0)
        let fallback = iosMetricsFromArray([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
        @Assert(fallback.widthPx == 1 && fallback.heightPx == 1 && fallback.dpr == 1.0 && fallback.fontScale == 1.0)
        @Assert(iosKeyName(40) == "Enter" && iosKeyName(44) == "Space" && iosKeyName(41) == "Escape")
        @Assert(iosKeyName(79) == "ArrowRight" && iosKeyName(80) == "ArrowLeft")
        @Assert(iosKeyName(81) == "ArrowDown" && iosKeyName(82) == "ArrowUp")
        @Assert(iosKeyName(4) == "a" && iosKeyName(29) == "z")
    }
}




@When[fview_watchos == "1"]
@Test
public class WatchosTest {
    @TestCase
    public func watchMetricsCrownAndKeys(): Unit {
        let m = watchMetricsFromArray([352.0, 440.0, 2.0, 20.0, 0.0, 24.0, 0.0, 1.0])
        @Assert(m.widthPx == 352 && m.heightPx == 440 && m.dpr == 2.0)
        @Assert(m.safeArea.top == 20.0 && m.safeArea.bottom == 24.0)
        let fallback = watchMetricsFromArray([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
        @Assert(fallback.widthPx == 176 && fallback.heightPx == 220 && fallback.dpr == 2.0)
        @Assert(watchCrownDeltaToScroll(1.5) == 1.5)
        @Assert(watchCrownDeltaToScroll(50.0) == 10.0 && watchCrownDeltaToScroll(-50.0) == -10.0)
        @Assert(watchPressedKeyName(0) == "Enter" && watchPressedKeyName(1) == "Escape" && watchPressedKeyName(9) == "")
    }
}

@When[os == "macOS"]
@Test
public class MacosClipboardTest {
    @TestCase
    public func macClipboardRoundTrip(): Unit {
        let bytes: Array<Byte> = [104u8, 105u8]
        unsafe {
            let h = acquireArrayRawData<Byte>(bytes)
            let ok = fv_macos_clipboard_write(h.pointer, 2)
            releaseArrayRawData(h)
            @Assert(ok != 0)
            var len: Int32 = 0
            let p = fv_macos_clipboard_read(inout len)
            @Assert(len == 2 && !p.isNull())
            let b0 = p.read(0)
            @Assert(b0 == 104)
            fv_macos_clipboard_free(p)
        }
    }
}

@When[os == "iOS" && fview_watchos == "0"]
@Test
public class IosClipboardTest {
    @TestCase
    public func iosClipboardRoundTrip(): Unit {
        let bytes: Array<Byte> = [7u8, 8u8, 9u8]
        unsafe {
            let h = acquireArrayRawData<Byte>(bytes)
            let ok = fv_ios_clipboard_write(h.pointer, 3)
            releaseArrayRawData(h)
            @Assert(ok != 0)
            var len: Int32 = 0
            let p = fv_ios_clipboard_read(inout len)
            @Assert(len == 3 && !p.isNull())
            @Assert(p.read(1) == 8)
            fv_ios_clipboard_free(p)
        }
    }
}
