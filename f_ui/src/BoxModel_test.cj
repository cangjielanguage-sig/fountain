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
import fountain::f_gfx.geom.*
import fountain::f_ui.layout.*
import fountain::f_ui.theme.Theme
import fountain::f_ui.style.*
import fountain::f_ui.widgets.*
import fountain::f_ui.runtime.*
import fountain::f_font.shape.TextStyle

@Test
public class BoxModelTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 200.0, viewportHeightVp: 120.0)
    }

    @TestCase
    public func perSidePaddingLayout(): Unit {
        let inner = Column([], modifier: Modifier.empty().size(Vp(50.0), Vp(30.0)))
        let app = UiApp({ =>
            Column([inner], modifier: Modifier.empty().size(Vp(100.0), Vp(60.0))
                .paddingEach(left: 10.0, right: 20.0, top: 5.0, bottom: 15.0))
        }, options: opts())
        app.frame()
        let outer = app.nodeBounds("root").getOrThrow()
        let b = app.nodeBounds("root/Column[0]").getOrThrow()
        @Assert(nearVal(outer.width, 100.0) && nearVal(outer.height, 60.0))
        @Assert(nearVal(b.x, 10.0) && nearVal(b.y, 5.0))
        let ml = modifierLayout(Modifier.empty().paddingEach(left: 10.0, right: 20.0, top: 5.0, bottom: 15.0))
        @Assert(ml.paddingLeftVp == Some(10.0) && ml.paddingRightVp == Some(20.0) &&
            ml.paddingTopVp == Some(5.0) && ml.paddingBottomVp == Some(15.0))
        let insets = Insets(top: 1.0, right: 2.0, bottom: 3.0, left: 4.0)
        let r = resolveStyle(RoleStyle(), Modifier.empty().padding(insets), InteractionFlags(), Theme.light(),
            UiEnv(dpr: 2.0))
        @Assert(nearVal(r.paddingLeftPx, 8.0) && nearVal(r.paddingRightPx, 4.0) &&
            nearVal(r.paddingTopPx, 2.0) && nearVal(r.paddingBottomPx, 6.0))
    }

    @TestCase
    public func perSideMarginInFlex(): Unit {
        let a = Button("A", modifier: Modifier.empty().size(Vp(40.0), Vp(20.0))
            .marginEach(left: 10.0, right: 20.0, top: 4.0, bottom: 6.0))
        let b = Button("B", modifier: Modifier.empty().size(Vp(40.0), Vp(20.0)))
        let app = UiApp({ => Row([a, b]) }, options: opts())
        app.frame()
        let root = app.nodeBounds("root").getOrThrow()
        let ba = app.nodeBounds("root/Button[0]").getOrThrow()
        let bb = app.nodeBounds("root/Button[1]").getOrThrow()
        @Assert(nearVal(ba.x, 10.0) && nearVal(ba.y, 4.0))
        @Assert(nearVal(bb.x, 70.0) && nearVal(bb.y, 0.0))
        // 行高为最大交叉尺寸：20 + 4 + 6
        @Assert(nearVal(root.height, 30.0))
    }

    @TestCase
    public func perSideBorderResolvedAndPainted(): Unit {
        let m = Modifier.empty().size(Vp(40.0), Vp(30.0)).background(Color(1.0, 1.0, 1.0))
            .borderSide(BoxSide.Left, Vp(4.0), Color(1.0, 0.0, 0.0))
            .borderSide(BoxSide.Top, Vp(2.0), Color(0.0, 0.0, 1.0))
        let r = resolveStyle(RoleStyle(), m, InteractionFlags(), Theme.light(), UiEnv(dpr: 1.0))
        @Assert(r.borderPerSide && nearVal(r.borderLeftPx, 4.0) && nearVal(r.borderTopPx, 2.0))
        let app = UiApp({ => Column([], modifier: m) }, options: opts())
        let bmp = app.renderToBitmap()
        let left = bmp.pixel(1, 15)
        let top = bmp.pixel(20, 1)
        let mid = bmp.pixel(20, 15)
        @Assert(left.red > 200u8 && left.blue < 60u8)
        @Assert(top.blue > 200u8 && top.red < 60u8)
        @Assert(mid.red > 200u8 && mid.green > 200u8 && mid.blue > 200u8)
    }

    @TestCase
    public func textEllipsisSingleLine(): Unit {
        let long = "The quick brown fox jumps over the lazy dog again and again and again"
        let eng = newUiEngine(family: "Sans")
        let o = UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 200.0, viewportHeightVp: 120.0,
            textEngine: Some(eng))
        let ell = Modifier.empty().size(Vp(120.0), Vp(24.0)).font(family: "Sans", size: 16.0)
            .textOverflow(TextOverflow.Ellipsis)
        let app = UiApp({ => Column([Text(long, modifier: ell)]) }, options: o)
        app.frame()
        let r = app.textResultOf("root/Text[0]").getOrThrow()
        @Assert(r.lineCount == 1)
        @Assert(r.width <= 120.0 + 1e-6)
        let r2 = resolveStyle(RoleStyle(), ell, InteractionFlags(), Theme.light(), UiEnv(dpr: 1.0))
        @Assert(r2.textOverflow.toString() == "Ellipsis")
        // 未指定省略时同宽文本会换行（多行）
        let plain = Modifier.empty().size(Vp(120.0), Vp(60.0)).font(family: "Sans", size: 16.0)
        let wrapped = UiApp({ => Column([Text(long, modifier: plain)]) }, options: o)
        wrapped.frame()
        let rw = wrapped.textResultOf("root/Text[0]").getOrThrow()
        @Assert(rw.lineCount >= 2)
    }
}
