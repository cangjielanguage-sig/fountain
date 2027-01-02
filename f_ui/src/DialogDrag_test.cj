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
import fountain::f_gfx.geom.{Color, Vp}
import fountain::f_ui.events.*
import fountain::f_ui.layout.*
import fountain::f_ui.runtime.*
import fountain::f_ui.style.*
import fountain::f_ui.theme.Theme
import fountain::f_ui.widgets.*
import fountain::f_ui.reactive.Signal

/** 对话框拖动：按住拖动移动位置（不关闭）、钳制在视口内；关闭的对话框/菜单不遮挡下层点击。 */
@Test
public class DialogDragTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 320.0, viewportHeightVp: 300.0,
            textEngine: Some(newUiEngine()))
    }

    @TestCase
    public func dialogDragMovesAndStaysOpen(): Unit {
        let closed = Signal<Int64>(0)
        let app = UiApp({ =>
            Stack([Dialog(true, "A", message: "中文", onClose: { => closed.value = closed.value + 1 },
                key: "dlg", modifier: Modifier.empty().size(Vp(280.0), Vp(170.0)))],
                alignment: Alignment.Center,
                modifier: Modifier.empty().size(Vp(320.0), Vp(300.0)))
        }, options: opts())
        app.frame()
        // 对话框初始 (20,65,280,170)；框内按下拖动 +40,+20 → x 被钳制到 0，新位置 (40,85)
        app.dispatchPointer(PointerEvent(PointerKind.Down, 100.0, 100.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 120.0, 110.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 140.0, 120.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Up, 140.0, 120.0))
        app.frame()
        @Assert(closed.value == 0)
        // 原位置左上角 (25,70) 已不在拖动后的对话框内 → 不关闭
        app.dispatchPointer(PointerEvent(PointerKind.Down, 25.0, 70.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 25.0, 70.0))
        app.frame()
        @Assert(closed.value == 0)
        // 新位置右下角 (315,250) 属于拖动后的区域（原矩形之外）→ 命中并关闭
        app.dispatchPointer(PointerEvent(PointerKind.Down, 315.0, 250.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 315.0, 250.0))
        app.frame()
        @Assert(closed.value == 1)
    }

    @TestCase
    public func dialogDragClampsInsideViewport(): Unit {
        let closed = Signal<Int64>(0)
        let app = UiApp({ =>
            Stack([Dialog(true, "A", message: "中文", onClose: { => closed.value = closed.value + 1 },
                key: "dlg", modifier: Modifier.empty().size(Vp(280.0), Vp(170.0)))],
                alignment: Alignment.Center,
                modifier: Modifier.empty().size(Vp(320.0), Vp(300.0)))
        }, options: opts())
        app.frame()
        // 拖到视口外很远：钳制到右下 (40,130)
        app.dispatchPointer(PointerEvent(PointerKind.Down, 100.0, 100.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Move, 900.0, 900.0))
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Up, 900.0, 900.0))
        app.frame()
        @Assert(closed.value == 0)
        // 视口右下角内侧 (45,135) 命中对话框（若未钳制对话框会在屏外）
        app.dispatchPointer(PointerEvent(PointerKind.Down, 45.0, 135.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 45.0, 135.0))
        app.frame()
        @Assert(closed.value == 1)
    }

    @TestCase
    public func closedOverlaysDoNotBlockUnderlyingClicks(): Unit {
        let clicks = Signal<Int64>(0)
        let app = UiApp({ =>
            Stack([
                Button("点我", onClick: { => clicks.value = clicks.value + 1 },
                    modifier: Modifier.empty().size(Vp(200.0), Vp(60.0))),
                Dialog(false, "A", message: "m", key: "dlg",
                    modifier: Modifier.empty().size(Vp(280.0), Vp(170.0))),
                Menu(false, [MenuItem("m1", "一")], key: "menu",
                    modifier: Modifier.empty().size(Vp(150.0), Vp(108.0)))
            ], alignment: Alignment.Center,
                modifier: Modifier.empty().size(Vp(320.0), Vp(300.0)))
        }, options: opts())
        app.frame()
        // 按钮居中 (60,120,200,60)，点其中心：该点同时位于关闭的对话框/菜单矩形内
        app.dispatchPointer(PointerEvent(PointerKind.Down, 160.0, 150.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 160.0, 150.0))
        app.frame()
        @Assert(clicks.value == 1)
    }

    @TestCase
    public func dragMoveFrameReportsPartialDirtyRect(): Unit {
        let open = Signal<Bool>(true)
        let app = UiApp({ =>
            Stack([Dialog(open.value, "", message: "", onClose: { => open.value = false },
                key: "dlg", modifier: Modifier.empty().size(Vp(200.0), Vp(120.0))
                    .background(Color(0.9, 0.9, 0.9)))],
                alignment: Alignment.Center,
                modifier: Modifier.empty().size(Vp(320.0), Vp(300.0)).background(Color(0.2, 0.3, 0.4)))
        }, options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 320.0, viewportHeightVp: 300.0))
        app.frame()
        @Assert(app.lastPaintDirtyRect().isNone())
        // 对话框初始 (60,90,200,120)：按下帧不产生局部脏区
        app.dispatchPointer(PointerEvent(PointerKind.Down, 120.0, 140.0))
        app.frame()
        @Assert(app.lastPaintDirtyRect().isNone())
        // 拖动 Move 帧：局部脏区覆盖新旧对话框矩形（含边距）
        app.dispatchPointer(PointerEvent(PointerKind.Move, 140.0, 150.0))
        app.frame()
        let dirty = app.lastPaintDirtyRect().getOrThrow()
        @Assert(dirty.x <= 60.0 && dirty.y <= 90.0)
        @Assert(dirty.x + dirty.width >= 280.0 && dirty.y + dirty.height >= 220.0)
        // 松手帧回到整帧重绘
        app.dispatchPointer(PointerEvent(PointerKind.Up, 140.0, 150.0))
        app.frame()
        @Assert(app.lastPaintDirtyRect().isNone())
        // 点击对话框关闭（视图重建）也是整帧重绘
        app.dispatchPointer(PointerEvent(PointerKind.Down, 100.0, 130.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 100.0, 130.0))
        app.frame()
        @Assert(app.lastPaintDirtyRect().isNone())
    }
}
