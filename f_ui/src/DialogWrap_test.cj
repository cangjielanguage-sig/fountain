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
import fountain::f_gfx.geom.{Rect, Vp}
import fountain::f_gfx.raster.*
import fountain::f_ui.layout.*
import fountain::f_ui.runtime.*
import fountain::f_ui.style.*
import fountain::f_ui.theme.Theme
import fountain::f_ui.widgets.*

/** 对话框文本：长消息按对话框内宽自动换行，不超出对话框左右边界。 */
@Test
public class DialogTextWrapTest {
    @TestCase
    public func dialogMessageWrapsInsideDialogWidth(): Unit {
        // 合成测试字体覆盖「中文」，重复 60 字确保超宽换行
        let longMsg = "中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文中文"
        let app = UiApp({ =>
            Stack([Dialog(true, "A", message: longMsg, key: "dlg",
                modifier: Modifier.empty().size(Vp(280.0), Vp(170.0)))],
                alignment: Alignment.Center,
                modifier: Modifier.empty().size(Vp(320.0), Vp(300.0)))
        }, options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 320.0, viewportHeightVp: 300.0,
            textEngine: Some(newUiEngine())))
        app.frame()
        let scene = app.paintScene()
        var dlg = Rect(0.0, 0.0, 0.0, 0.0)
        var found = false
        for (n in app.semantics()) {
            if (n.role == "dialog") {
                dlg = n.bounds
                found = true
            }
        }
        @Assert(found)
        var maxRight = 0.0
        var glyphCount = 0
        var lines = 0
        var lastY = -9999.0
        for (cmd in scene.commands) {
            match (cmd.textRun) {
                case Some(run) =>
                    for (g in run.glyphs) {
                        match (g.bitmap) {
                            case Some(bmp) =>
                                let right = g.x + Float64(bmp.width)
                                if (right > maxRight) { maxRight = right }
                                glyphCount += 1
                                if (g.y != lastY) {
                                    lines += 1
                                    lastY = g.y
                                }
                            case None => ()
                        }
                    }
                case None => ()
            }
        }
        @Assert(glyphCount > 40)
        // 消息换行成多行，且不超出对话框右边界
        @Assert(lines >= 2)
        @Assert(maxRight <= dlg.x + dlg.width - 4.0)
    }
}
