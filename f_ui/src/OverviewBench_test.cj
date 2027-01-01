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

import std.collection.ArrayList
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.base.{Bitmap, Rgba8}
import fountain::f_gfx.geom.*
import fountain::f_ui.layout.*
import fountain::f_ui.theme.Theme
import fountain::f_ui.style.*
import fountain::f_ui.animation.*
import fountain::f_ui.reactive.Signal
import fountain::f_ui.widgets.*
import fountain::f_ui.runtime.*

@Test
public class OverviewAndServicesBenchTest {
    @TestCase
    public func overviewAllWidgetsSmoke(): Unit {
        let text = Signal<String>("hello")
        let checked = Signal<Bool>(true)
        let sw = Signal<Bool>(false)
        let slider = Signal<Float64>(0.3)
        let tab = Signal<String>("t1")
        let sel = Signal<String>("")
        let blade = Signal<Array<String>>(["b1"])
        let items = ArrayList<ListItem>()
        for (i in 0..20) {
            items.add(ListItem("k${i}", "Item ${i}"))
        }
        let bmp = Bitmap(8, 8)
        bmp.fill(Rgba8(255, 0, 0, alpha: 255))
        let app = UiApp({ =>
            Column([
                Text("ellipsis long text", modifier: Modifier.empty().size(Vp(80.0), Vp(20.0))
                    .textOverflow(TextOverflow.Ellipsis)),
                TextField(text.value, onChange: { s: String => text.value = s },
                    modifier: Modifier.empty().size(Vp(160.0), Vp(30.0))),
                TextArea(text.value, onChange: { s: String => text.value = s },
                    modifier: Modifier.empty().size(Vp(160.0), Vp(50.0))),
                Row([
                    Checkbox(checked.value, label: "C", onChange: { b: Bool => checked.value = b },
                        modifier: Modifier.empty().size(Vp(80.0), Vp(26.0))),
                    Switch(sw.value, label: "S", onChange: { b: Bool => sw.value = b },
                        modifier: Modifier.empty().size(Vp(80.0), Vp(26.0)))
                ]),
                Slider(slider.value, min: 0.0, max: 1.0, onChange: { v: Float64 => slider.value = v },
                    modifier: Modifier.empty().size(Vp(160.0), Vp(28.0))),
                Image(bmp, fit: ImageFit.Contain, alt: "red",
                    modifier: Modifier.empty().size(Vp(32.0), Vp(32.0))),
                Tabs([TabItem("t1", "One", content: "C1"), TabItem("t2", "Two", content: "C2")],
                    selectedKey: tab.value, onSelect: { k: String => tab.value = k },
                    modifier: Modifier.empty().size(Vp(160.0), Vp(60.0))),
                Tree([TreeNode("root", "Root"), TreeNode("r1", "R1", parentKey: "root")],
                    expandedKeys: ["root"], modifier: Modifier.empty().size(Vp(160.0), Vp(56.0))),
                Accordion([AccordionSection("a1", "A1", content: "Content")], expandedKeys: ["a1"],
                    modifier: Modifier.empty().size(Vp(160.0), Vp(60.0))),
                BladeView([BladeItem("b1", "B1", content: "Body")], openKeys: blade.value,
                    autoCollapseCountThreshold: 2, onChangeKeys: { ks: Array<String> => blade.value = ks },
                    modifier: Modifier.empty().size(Vp(240.0), Vp(60.0))),
                ScrollView(Column([Button("InScroll", modifier: Modifier.empty().size(Vp(100.0), Vp(28.0)))]),
                    modifier: Modifier.empty().size(Vp(160.0), Vp(50.0))),
                List(items.toArray(), selectedKey: sel.value,
                    onSelect: { k: String => sel.value = k }, modifier: Modifier.empty().size(Vp(160.0), Vp(60.0))),
                TableView(["H1", "H2"], [["a", "b"], ["c", "d"]], ["r1", "r2"], selectedKey: sel.value,
                    onSelect: { k: String => sel.value = k }, modifier: Modifier.empty().size(Vp(160.0), Vp(70.0))),
                Dialog(false, "Title", message: "Msg", modifier: Modifier.empty().size(Vp(160.0), Vp(60.0))),
                Menu(true, [MenuItem("m1", "One"), MenuItem("m2", "Two")],
                    modifier: Modifier.empty().size(Vp(120.0), Vp(56.0))),
                Tooltip(true, "Tip", modifier: Modifier.empty().size(Vp(100.0), Vp(24.0))),
                Row([
                    Draggable("payload", Text("D", modifier: Modifier.empty().size(Vp(40.0), Vp(28.0))),
                        modifier: Modifier.empty().size(Vp(40.0), Vp(28.0))),
                    DropTarget(Text("T", modifier: Modifier.empty().size(Vp(40.0), Vp(28.0))),
                        modifier: Modifier.empty().size(Vp(40.0), Vp(28.0)))
                ]),
                Canvas({ ctx: DrawContext => () },
                    modifier: Modifier.empty().size(Vp(32.0), Vp(32.0)).backgroundGradient(
                        [Color(1.0, 0.0, 0.0), Color(0.0, 0.0, 1.0)]).borderRadius(Vp(4.0)))
            ])
        }, options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 360.0, viewportHeightVp: 900.0))
        let out = app.renderToBitmap()
        @Assert(out.width == 360 && out.height == 900)
        var roles = 0
        for (n in app.semantics()) { roles += 1 }
        @Assert(roles > 10)
        // 交互冒烟：Tab 聚焦并输入
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.frame()
        @Assert(app.focusId().isSome())
        app.dispatchKey(KeyEvent(KeyKind.Down, "x", text: "x"))
        app.frame()
        @Assert(app.renderToBitmap().width == 360)
    }

    @TestCase
    public func animationAndStyleBenchmarks(): Unit {
        // 1) 动画帧推进（16ms 步进 200ms 过渡）
        let on = Signal<Bool>(true)
        let app = UiApp({ =>
            Column([], modifier: Modifier.empty().size(Vp(200.0), Vp(120.0))
                .background(if (on.value) { Color(0.9, 0.9, 0.9) } else { Color(0.1, 0.3, 0.7) })
                .borderRadius(Vp(6.0)).transition(durationMs: 200, easing: EasingKind.EaseOut))
        }, options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 320.0, viewportHeightVp: 240.0))
        app.setClockMs(0)
        app.frame()
        on.value = false
        app.frame()
        let frames = [0]
        let animRes = runUiBench("ui-transition-frame-16ms", 8.0, { =>
            app.advanceClockMs(16)
            app.frame()
            frames[0] += 1
        }, runs: 5)
        @Assert(frames[0] >= 5)
        @Assert(animRes.passed)
        app.advanceClockMs(400)
        app.frame()
        @Assert(!app.isAnimating())
        // settled 后空闲帧不重绘
        let paints = app.stats().paints
        app.frame()
        app.advanceClockMs(16)
        app.frame()
        @Assert(app.stats().paints == paints)

        // 2) 样式切换（前景/背景）只重绘不重建/重排
        let fg = Signal<Bool>(false)
        let app2 = UiApp({ =>
            Column([Text("hello style", modifier: Modifier.empty()
                .foreground(if (fg.value) { Color(0.0, 0.5, 0.0) } else { Color(0.0, 0.0, 0.0) })
                .background(if (fg.value) { Color(1.0, 1.0, 0.0) } else { Color(0.8, 0.8, 0.8) })
                .size(Vp(160.0), Vp(40.0)))])
        }, options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 320.0, viewportHeightVp: 240.0))
        app2.frame()
        let layoutsBefore = app2.stats().layouts
        let rebuildsBefore = app2.stats().rebuilds
        let styleRes = runUiBench("ui-style-color-toggle", 4.0, { =>
            fg.value = !fg.value
            app2.frame()
        }, runs: 5)
        @Assert(styleRes.passed)
        @Assert(app2.stats().layouts == layoutsBefore)
        // 重建计数为每次颜色切换一次（非布局重建）
        @Assert(app2.stats().rebuilds > rebuildsBefore)
    }
}
