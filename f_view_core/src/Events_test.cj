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
import fountain::f_ui.events.{PointerKind, KeyKind, PointerEvent, KeyEvent}
import fountain::f_view_core.events.*

@Test
public class EventsTest {
    @TestCase
    public func platformEventFactoriesAndFields(): Unit {
        let mv = PlatformEvent.pointerMove(12.0, 34.0)
        @Assert(mv.kind.toString() == "PointerMove" && mv.xPx == 12.0 && mv.yPx == 34.0)
        let dn = PlatformEvent.pointerDown(10.0, 20.0, button: 2)
        @Assert(dn.kind.toString() == "PointerDown" && dn.button == 2)
        let up = PlatformEvent.pointerUp(5.0, 6.0)
        @Assert(up.kind.toString() == "PointerUp")
        @Assert(PlatformEvent.pointerLeave().kind.toString() == "PointerLeave")
        let wh = PlatformEvent.wheel(1.0, 2.0, deltaX: -3.0, deltaY: 4.0)
        @Assert(wh.kind.toString() == "Wheel" && wh.deltaX == -3.0 && wh.deltaY == 4.0)
        let kd = PlatformEvent.keyDown("A", text: "a", shift: true, ctrl: true)
        @Assert(kd.kind.toString() == "KeyDown" && kd.key == "A" && kd.text == "a" && kd.shift && kd.ctrl &&
            !kd.alt && !kd.meta)
        let ku = PlatformEvent.keyUp("Tab", alt: true)
        @Assert(ku.kind.toString() == "KeyUp" && ku.alt)
        @Assert(PlatformEvent.metricsChanged().kind.toString() == "MetricsChanged")
        @Assert(PlatformEvent.focusChanged(true).focused)
        @Assert(PlatformEvent.redrawRequested().kind.toString() == "RedrawRequested")
        @Assert(PlatformEvent.closeRequested().kind.toString() == "CloseRequested")
    }

    @TestCase
    public func pointerNormalizationAndDpr(): Unit {
        let dpr = 2.0
        let down = normalizePointer(PlatformEvent.pointerDown(200.0, 100.0, button: 1), dpr).getOrThrow()
        @Assert(down.kind.toString() == "Down")
        @Assert(nearView(down.x, 100.0) && nearView(down.y, 50.0) && down.button == 1)
        let mv = normalizePointer(PlatformEvent.pointerMove(50.0, 60.0), dpr).getOrThrow()
        @Assert(mv.kind.toString() == "Move" && nearView(mv.x, 25.0) && nearView(mv.y, 30.0))
        let up = normalizePointer(PlatformEvent.pointerUp(1.0, 1.0), 1.0).getOrThrow()
        @Assert(up.kind.toString() == "Up")
        let lv = normalizePointer(PlatformEvent.pointerLeave(), 1.0).getOrThrow()
        @Assert(lv.kind.toString() == "Leave")
        @Assert(normalizePointer(PlatformEvent.metricsChanged(), 1.0).isNone())
        @Assert(normalizePointer(PlatformEvent.keyDown("Tab"), 1.0).isNone())
        expectViewError({ => normalizePointer(PlatformEvent.pointerMove(0.0, 0.0), 0.0) }, "InvalidArgument")
        expectViewError({ => normalizePointer(PlatformEvent.pointerMove(0.0, 0.0), -1.0) }, "InvalidArgument")
    }

    @TestCase
    public func keyNormalization(): Unit {
        let space = normalizeKey(PlatformEvent.keyDown("Space", shift: true)).getOrThrow()
        @Assert(space.kind.toString() == "Down" && space.key == " " && space.shift)
        let tab = normalizeKey(PlatformEvent.keyDown("Tab")).getOrThrow()
        @Assert(tab.key == "Tab")
        let up = normalizeKey(PlatformEvent.keyUp("ArrowUp", ctrl: true, meta: true)).getOrThrow()
        @Assert(up.kind.toString() == "Up" && up.key == "ArrowUp" && up.ctrl && up.meta)
        @Assert(normalizeKey(PlatformEvent.pointerMove(0.0, 0.0)).isNone())
        @Assert(normalizeKey(PlatformEvent.closeRequested()).isNone())
    }

    @TestCase
    public func inputQueueCoalescingOrderAndCapacity(): Unit {
        let q = InputQueue(capacity: 1024)
        for (i in 0..100) {
            q.pushPointer(PointerEvent(PointerKind.Move, Float64(i), Float64(i) * 2.0))
        }
        @Assert(q.size() == 1 && q.coalescedCount() == 99 && q.droppedCount() == 0)
        let out = q.drain()
        @Assert(out.size == 1)
        let last = out[0].pointer.getOrThrow()
        @Assert(last.kind.toString() == "Move" && last.x == 99.0 && last.y == 198.0)
        @Assert(q.size() == 0 && q.coalescedCount() == 99)

        // 顺序：移动、按下、移动、抬起
        q.pushPointer(PointerEvent(PointerKind.Move, 1.0, 1.0))
        q.pushPointer(PointerEvent(PointerKind.Down, 2.0, 2.0))
        q.pushPointer(PointerEvent(PointerKind.Move, 3.0, 3.0))
        q.pushPointer(PointerEvent(PointerKind.Up, 4.0, 4.0))
        let seq = q.drain()
        @Assert(seq.size == 4)
        @Assert(seq[0].pointer.getOrThrow().kind.toString() == "Move")
        @Assert(seq[1].pointer.getOrThrow().kind.toString() == "Down")
        @Assert(seq[2].pointer.getOrThrow().kind.toString() == "Move")
        @Assert(seq[3].pointer.getOrThrow().kind.toString() == "Up")
        @Assert(seq[2].pointer.getOrThrow().x == 3.0)

        // 容量上限：优先丢弃最旧 Move，保留按键事件
        let small = InputQueue(capacity: 2)
        small.pushPointer(PointerEvent(PointerKind.Move, 1.0, 1.0))
        small.pushKey(KeyEvent(KeyKind.Down, "Tab"))
        @Assert(small.size() == 2)
        small.pushKey(KeyEvent(KeyKind.Down, "Enter"))
        @Assert(small.size() == 2 && small.droppedCount() == 1)
        let kept = small.drain()
        @Assert(kept[0].key.getOrThrow().key == "Tab" && kept[1].key.getOrThrow().key == "Enter")
        // 全是按键时丢弃最旧项
        let small2 = InputQueue(capacity: 1)
        small2.pushKey(KeyEvent(KeyKind.Down, "A"))
        small2.pushKey(KeyEvent(KeyKind.Down, "B"))
        @Assert(small2.size() == 1 && small2.droppedCount() == 1)
        @Assert(small2.drain()[0].key.getOrThrow().key == "B")
        // drain 后累计统计保留
        @Assert(q.coalescedCount() == 99 && small.droppedCount() == 1)
    }
}
