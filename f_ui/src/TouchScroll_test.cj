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
import std.collection.ArrayList
import fountain::f_gfx.geom.Vp
import fountain::f_ui.style.Modifier
import fountain::f_ui.widgets.*
import fountain::f_ui.layout.*
import fountain::f_ui.theme.Theme
import fountain::f_ui.runtime.*
import fountain::f_ui.events.*
import fountain::f_ui.reactive.Signal

/** 触摸拖动滚动：内容区拖拽应滚动可滚动容器、松手有惯性、拖动不算点击，滑块拖动不被劫持。 */
@Test
public class TouchScrollTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 400.0, viewportHeightVp: 300.0)
    }

    @TestCase
    public func dragInsideScrollViewScrollsAndFlicks(): Unit {
        let rows = ArrayList<Widget>()
        let clicks = Signal<Int64>(0)
        for (i in 0..20) {
            rows.add(Button("R${i}", onClick: { => clicks.value = clicks.value + 1 },
                modifier: Modifier.empty().size(Vp(200.0), Vp(40.0))))
        }
        let ctrl = ScrollController()
        let app = UiApp({ =>
            ScrollView(Column(rows.toArray()), controller: Some(ctrl),
                modifier: Modifier.empty().size(Vp(200.0), Vp(100.0)))
        }, options: opts())
        app.frame()
        // 手指从内容上方向上划：Down(50,80) → Move(50,50) → Move(50,20)
        app.dispatchPointer(PointerEvent(PointerKind.Down, 50.0, 80.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 50.0, 50.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 50.0, 20.0))
        app.frame()
        @Assert(ctrl.offset() > 50.0)
        @Assert(clicks.value == 0)
        let beforeUp = ctrl.offset()
        app.dispatchPointer(PointerEvent(PointerKind.Up, 50.0, 20.0))
        app.frame()
        var frames = 0
        while (frames < 40) {
            app.frame()
            frames += 1
        }
        @Assert(ctrl.offset() > beforeUp)
        @Assert(clicks.value == 0)
    }

    @TestCase
    public func plainClickInsideScrollViewStillClicks(): Unit {
        let clicks = Signal<Int64>(0)
        let ctrl = ScrollController()
        let rows = ArrayList<Widget>()
        rows.add(Button("C", onClick: { => clicks.value = clicks.value + 1 },
            modifier: Modifier.empty().size(Vp(200.0), Vp(40.0))))
        rows.add(Button("D", modifier: Modifier.empty().size(Vp(200.0), Vp(400.0))))
        let app = UiApp({ =>
            ScrollView(Column(rows.toArray()), controller: Some(ctrl),
                modifier: Modifier.empty().size(Vp(200.0), Vp(100.0)))
        }, options: opts())
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Down, 50.0, 20.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 50.0, 20.0))
        app.frame()
        @Assert(clicks.value == 1)
        @Assert(ctrl.offset() == 0.0)
    }

    @TestCase
    public func sliderDragInsideScrollViewIsNotHijacked(): Unit {
        let volume = Signal<Float64>(0.5)
        let ctrl = ScrollController()
        let app = UiApp({ =>
            ScrollView(Column([
                Slider(volume.value, min: 0.0, max: 1.0, onChange: { v: Float64 => volume.value = v },
                    modifier: Modifier.empty().size(Vp(200.0), Vp(28.0)), key: "sl"),
                Button("Big", modifier: Modifier.empty().size(Vp(200.0), Vp(400.0)))
            ]), controller: Some(ctrl), modifier: Modifier.empty().size(Vp(200.0), Vp(100.0)))
        }, options: opts())
        app.frame()
        // 在滑块中心（x=100,y=14）按下并左移到 x=60
        app.dispatchPointer(PointerEvent(PointerKind.Down, 100.0, 14.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 60.0, 14.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Up, 60.0, 14.0))
        app.frame()
        @Assert(ctrl.offset() == 0.0)
        @Assert(volume.value < 0.5)
    }

    @TestCase
    public func listDragScrollsList(): Unit {
        let items = ArrayList<ListItem>()
        for (i in 0..30) {
            items.add(ListItem("k${i}", "Item ${i}"))
        }
        let ctrl = ScrollController()
        let app = UiApp({ =>
            List(items.toArray(), controller: Some(ctrl),
                modifier: Modifier.empty().size(Vp(200.0), Vp(84.0)))
        }, options: opts())
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Down, 50.0, 70.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 50.0, 40.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 50.0, 10.0))
        app.frame()
        @Assert(ctrl.offset() > 50.0)
        app.dispatchPointer(PointerEvent(PointerKind.Up, 50.0, 10.0))
        app.frame()
    }
}

/** 滚动量化：触摸拖动与惯性滚动步进对齐整数像素，避免文本/形状亚像素抖动。 */
@Test
public class ScrollQuantizeTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 400.0, viewportHeightVp: 300.0)
    }

    @TestCase
    public func scrollStepsQuantizeToWholePixels(): Unit {
        let rows = ArrayList<Widget>()
        for (i in 0..20) {
            rows.add(Text("Row ${i}", key: "row${i}", modifier: Modifier.empty().size(Vp(200.0), Vp(40.0))))
        }
        let ctrl = ScrollController()
        let app = UiApp({ =>
            ScrollView(Column(rows.toArray()), controller: Some(ctrl),
                modifier: Modifier.empty().size(Vp(200.0), Vp(100.0)))
        }, options: opts())
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Down, 50.0, 90.0))
        app.frame()
        // 首次移动 11px（超过 6px 阈值）激活滚动 → offset 11
        app.dispatchPointer(PointerEvent(PointerKind.Move, 50.0, 79.0))
        app.frame()
        @Assert(ctrl.offset() == 11.0)
        // 0.4px 小步：第一次不足半像素不进位，第二次累积进位到 1px
        app.dispatchPointer(PointerEvent(PointerKind.Move, 50.0, 78.6))
        app.frame()
        @Assert(ctrl.offset() == 11.0)
        app.dispatchPointer(PointerEvent(PointerKind.Move, 50.0, 78.2))
        app.frame()
        @Assert(ctrl.offset() == 12.0)
        app.dispatchPointer(PointerEvent(PointerKind.Up, 50.0, 78.2))
        app.frame()
        // 惯性滚动期间偏移也保持整数像素
        var k = 0
        while (k < 30) {
            app.frame()
            @Assert(ctrl.offset() == Float64(Int64(ctrl.offset())))
            k += 1
        }
    }
}
