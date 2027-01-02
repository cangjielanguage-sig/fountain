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
package fountain::f_gui_showcase

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_ui.events.*
import fountain::f_ui.runtime.*
import fountain::f_ui.theme.Theme

/** 自适应布局：手机竖屏/横屏/桌面宽屏均不横向溢出，窄屏单列可拖动滚动，宽屏双列。 */
@Test
public class ShowcaseResponsiveTest {
    func build(width: Float64, height: Float64): UiApp {
        let model = ShowcaseModel()
        UiApp({ => buildShowcase(model, width, height) },
            options: UiOptions(theme: Theme.light(), dpr: 1.0,
                viewportWidthVp: width, viewportHeightVp: height))
    }

    func assertNoHorizontalOverflow(app: UiApp, width: Float64): Unit {
        for (n in app.semantics()) {
            @Assert(n.bounds.x >= -0.5)
            @Assert(n.bounds.x + n.bounds.width <= width + 0.5)
        }
    }

    @TestCase
    public func portraitPhoneFitsWidthAndScrollsByDrag(): Unit {
        let app = build(360.0, 780.0)
        app.frame()
        let nodes = app.semantics()
        @Assert(nodes.size > 40)
        this.assertNoHorizontalOverflow(app, 360.0)
        var before = -1.0
        for (n in nodes) {
            if (n.role == "text" && n.label.contains("TableView 表格")) { before = n.bounds.y }
        }
        // 竖屏单列时表格卡片在首屏之外，页面内容高于视口
        @Assert(before > 780.0)
        // 内容区向上拖动应滚动页面
        app.dispatchPointer(PointerEvent(PointerKind.Down, 180.0, 700.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 180.0, 600.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 180.0, 500.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Up, 180.0, 500.0))
        app.frame()
        var after = -1.0
        for (n in app.semantics()) {
            if (n.role == "text" && n.label.contains("TableView 表格")) { after = n.bounds.y }
        }
        @Assert(after < before - 100.0)
        @Assert(app.renderToBitmap().width > 0)
    }

    @TestCase
    public func landscapePhoneFitsWidthAndScrolls(): Unit {
        let app = build(780.0, 360.0)
        app.frame()
        this.assertNoHorizontalOverflow(app, 780.0)
        var before = -1.0
        for (n in app.semantics()) {
            if (n.role == "text" && n.label.contains("TableView 表格")) { before = n.bounds.y }
        }
        @Assert(before > 360.0)
        // 横屏内容高于视口：拖动应能滚动
        app.dispatchPointer(PointerEvent(PointerKind.Down, 390.0, 300.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 390.0, 220.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Up, 390.0, 220.0))
        app.frame()
        var after = -1.0
        for (n in app.semantics()) {
            if (n.role == "text" && n.label.contains("TableView 表格")) { after = n.bounds.y }
        }
        @Assert(after < before - 40.0)
    }

    @TestCase
    public func desktopWideUsesTwoColumns(): Unit {
        let app = build(1040.0, 760.0)
        app.frame()
        this.assertNoHorizontalOverflow(app, 1040.0)
        var basicY = -1.0
        var imageY = -1.0
        for (n in app.semantics()) {
            if (n.role == "text" && n.label.contains("基础控件")) { basicY = n.bounds.y }
            if (n.role == "text" && n.label.contains("Image / Canvas")) { imageY = n.bounds.y }
        }
        // 宽屏双列：左右两列首张卡片顶部对齐
        @Assert(basicY > 0.0)
        @Assert(imageY > 0.0)
        @Assert(basicY == imageY)
    }
}
