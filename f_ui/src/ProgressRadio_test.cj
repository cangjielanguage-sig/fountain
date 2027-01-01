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
import fountain::f_gfx.base.Rgba8
import fountain::f_gfx.geom.Vp
import fountain::f_ui.events.*
import fountain::f_ui.layout.*
import fountain::f_ui.reactive.Signal
import fountain::f_ui.runtime.*
import fountain::f_ui.style.Modifier
import fountain::f_ui.theme.Theme
import fountain::f_ui.widgets.*

@Test
public class ProgressRadioTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 400.0, viewportHeightVp: 300.0)
    }

    @TestCase
    public func progressBarRendersFillClampAndSemantics(): Unit {
        let app = UiApp({ =>
            Column([
                ProgressBar(0.5, label: "下载", modifier: Modifier.empty().size(Vp(200.0), Vp(30.0)), key: "p1"),
                ProgressBar(2.0, modifier: Modifier.empty().size(Vp(200.0), Vp(14.0)), key: "p2"),
                ProgressBar(-0.3, modifier: Modifier.empty().size(Vp(200.0), Vp(14.0)), key: "p3"),
                ProgressBar(0.0, indeterminate: true, modifier: Modifier.empty().size(Vp(200.0), Vp(14.0)), key: "p4")
            ])
        }, options: opts())
        app.frame()
        let bmp = app.renderToBitmap()
        // p1: 条位于 y=22..30，前半填充为主色（蓝分量高），后半为轨道（非蓝）
        let filled = bmp.pixel(40, 26)
        let track = bmp.pixel(160, 26)
        @Assert(filled.blue > 150u8 && filled.red < 100u8)
        @Assert(track.red > 180u8 && track.blue > 150u8)
        // 夹取：progress=2 全填充；progress=-0.3 无填充
        let p2Fill = bmp.pixel(100, 40)
        let p2End = bmp.pixel(190, 40)
        @Assert(p2Fill.blue > 150u8 && p2End.blue > 150u8)
        let p3Start = bmp.pixel(4, 54)
        @Assert(!(p3Start.blue > 150u8 && p3Start.red < 100u8))
        // 不定模式：中段有填充，左端无填充
        let p4Left = bmp.pixel(4, 68)
        let p4Mid = bmp.pixel(100, 68)
        @Assert(!(p4Left.blue > 150u8 && p4Left.red < 100u8))
        @Assert(p4Mid.blue > 150u8 && p4Mid.red < 100u8)

        var barSeen = false
        var p1Value = ""
        for (n in app.semantics()) {
            if (n.role == "progressbar") {
                barSeen = true
                if (n.id.endsWith("p1")) {
                    p1Value = n.value
                    @Assert(n.label == "下载")
                }
            }
        }
        @Assert(barSeen && p1Value == "50%")
        // 进度条不可聚焦：Tab 不聚焦它
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.frame()
        @Assert(app.focusId().isNone())
    }

    @TestCase
    public func radioGroupClickAndKeyboardSelect(): Unit {
        let selected = Signal<String>("b")
        let app = UiApp({ =>
            Column([
                RadioGroup([
                    RadioOption("a", "选项 A"),
                    RadioOption("b", "选项 B"),
                    RadioOption("c", "选项 C")
                ], selectedKey: selected.value, onSelect: { k: String => selected.value = k },
                    modifier: Modifier.empty().width(Vp(200.0)), key: "grp")
            ])
        }, options: opts())
        app.frame()
        // 初始：b 选中
        var checkedA = false
        var checkedB = false
        var checkedC = false
        var roles = 0
        for (n in app.semantics()) {
            if (n.role == "radio") {
                roles += 1
                if (n.label == "选项 A") { checkedA = n.value == "true" }
                if (n.label == "选项 B") { checkedB = n.value == "true" }
                if (n.label == "选项 C") { checkedC = n.value == "true" }
            }
        }
        @Assert(roles == 3 && !checkedA && checkedB && !checkedC)
        // 点击 A（第一项矩形中心：x=100, y=14）
        app.dispatchPointer(PointerEvent(PointerKind.Down, 100.0, 14.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 100.0, 14.0))
        app.frame()
        @Assert(selected.value == "a")
        // 键盘：焦点在 A，Tab 到 C 后 Space 选中 C
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.dispatchKey(KeyEvent(KeyKind.Down, " "))
        app.frame()
        @Assert(selected.value == "c")
        var cChecked = false
        var bChecked = false
        for (n in app.semantics()) {
            if (n.role == "radio" && n.label == "选项 C") { cChecked = n.value == "true" }
            if (n.role == "radio" && n.label == "选项 B") { bChecked = n.value == "true" }
        }
        @Assert(cChecked && !bChecked)
        // 再次点击已选中的 C 不重复触发（不会取消）
        let calls = [0]
        let single = Signal<Bool>(true)
        let app2 = UiApp({ =>
            Column([
                Radio(single.value, label: "单个", onChange: { v: Bool =>
                    calls[0] += 1
                    single.value = v
                }, modifier: Modifier.empty().size(Vp(120.0), Vp(28.0)))
            ])
        }, options: opts())
        app2.frame()
        app2.dispatchPointer(PointerEvent(PointerKind.Down, 50.0, 14.0))
        app2.dispatchPointer(PointerEvent(PointerKind.Down, 50.0, 14.0))
        app2.dispatchPointer(PointerEvent(PointerKind.Up, 50.0, 14.0))
        app2.frame()
        @Assert(calls[0] == 0 && single.value)
    }

    @TestCase
    public func radioDisabledDoesNotSelect(): Unit {
        let clicked = [false]
        let app = UiApp({ =>
            Column([
                Radio(false, label: "禁用", onChange: { v: Bool => clicked[0] = v }, enabled: false,
                    modifier: Modifier.empty().size(Vp(140.0), Vp(28.0)))
            ])
        }, options: opts())
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Down, 50.0, 14.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 50.0, 14.0))
        app.frame()
        @Assert(!clicked[0])
        // 禁用时不进入焦点列表
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.frame()
        @Assert(app.focusId().isNone())
    }
}
