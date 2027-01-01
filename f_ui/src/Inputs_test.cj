/*
Copyright (c) 2027 WuJingrun（吴京润）
Licensed under the Apache License, Version 2.0 (the "License");
*/
package fountain::f_ui

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.geom.Vp
import fountain::f_gfx.base.Rgba8
import fountain::f_ui.style.Modifier
import fountain::f_ui.widgets.*
import fountain::f_ui.layout.*
import fountain::f_ui.theme.Theme
import fountain::f_ui.runtime.*
import fountain::f_ui.events.*
import fountain::f_ui.reactive.Signal
import fountain::f_ui.text.TextEditOps

@Test
public class InputsTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 400.0, viewportHeightVp: 300.0)
    }

    @TestCase
    public func textEditRuneBoundaries(): Unit {
        let s = "a中é"
        @Assert(s.size == 6)
        @Assert(TextEditOps.prevRuneBoundary(s, 6) == 4)
        @Assert(TextEditOps.prevRuneBoundary(s, 4) == 1)
        @Assert(TextEditOps.prevRuneBoundary(s, 1) == 0)
        @Assert(TextEditOps.nextRuneBoundary(s, 0) == 1)
        @Assert(TextEditOps.nextRuneBoundary(s, 1) == 4)
        let (t, c) = TextEditOps.replaceRange(s, 1, 4, "x")
        @Assert(t == "axé" && c == 2)
        let (d, dc) = TextEditOps.deleteBackward(s, 4)
        @Assert(d == "aé" && dc == 1)
    }

    @TestCase
    public func textFieldTypingSubmitAndSemantics(): Unit {
        let value = Signal<String>("")
        let submitted = [""]
        let app = UiApp({ =>
            Column([
                TextField(value.value, onChange: { s: String => value.value = s },
                    onSubmit: { s: String => submitted[0] = s }, modifier: Modifier.empty().size(Vp(200.0), Vp(36.0))),
                TextField("ro", readOnly: true)
            ])
        }, options: opts())
        app.frame()
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.frame()
        @Assert(app.focusId().isSome())
        app.dispatchKey(KeyEvent(KeyKind.Down, "a", text: "a"))
        app.frame()
        @Assert(value.value == "a")
        app.dispatchKey(KeyEvent(KeyKind.Down, "b", text: "b"))
        app.frame()
        @Assert(value.value == "ab")
        app.dispatchKey(KeyEvent(KeyKind.Down, "Backspace"))
        app.frame()
        @Assert(value.value == "a")
        app.dispatchKey(KeyEvent(KeyKind.Down, "Enter"))
        app.frame()
        @Assert(submitted[0] == "a")
        var sawField = false
        for (n in app.semantics()) {
            if (n.role == "textfield") { sawField = true }
        }
        @Assert(sawField)
    }

    @TestCase
    public func basicToggleAndSlider(): Unit {
        let checked = Signal<Bool>(false)
        let sw = Signal<Bool>(false)
        let slider = Signal<Float64>(0.0)
        let app = UiApp({ =>
            Column([
                Checkbox(checked.value, label: "C", onChange: { b: Bool => checked.value = b },
                    modifier: Modifier.empty().size(Vp(120.0), Vp(28.0))),
                Switch(sw.value, label: "S", onChange: { b: Bool => sw.value = b },
                    modifier: Modifier.empty().size(Vp(120.0), Vp(28.0))),
                Slider(slider.value, min: 0.0, max: 1.0, step: 0.25,
                    onChange: { v: Float64 => slider.value = v },
                    modifier: Modifier.empty().size(Vp(120.0), Vp(32.0)))
            ])
        }, options: opts())
        app.frame()
        // click checkbox
        app.dispatchPointer(PointerEvent(PointerKind.Down, 10.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 10.0, 10.0))
        app.frame()
        @Assert(checked.value)
        // 焦点在 checkbox，Tab 到 switch 后 Space 切换
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.dispatchKey(KeyEvent(KeyKind.Down, " "))
        app.frame()
        @Assert(sw.value)
        // Tab 到 slider 后 ArrowRight 步进
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.dispatchKey(KeyEvent(KeyKind.Down, "ArrowRight"))
        app.frame()
        @Assert(slider.value == 0.25)
        // click slider near midpoint
        app.dispatchPointer(PointerEvent(PointerKind.Down, 60.0, 70.0))
        app.dispatchPointer(PointerEvent(PointerKind.Move, 60.0, 70.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 60.0, 70.0))
        app.frame()
        @Assert(slider.value > 0.2 && slider.value <= 1.0)
    }

    @TestCase
    public func textAreaNewlineAndPasswordMask(): Unit {
        let value = Signal<String>("ab")
        let app = UiApp({ =>
            Column([
                TextArea(value.value, onChange: { s: String => value.value = s },
                    modifier: Modifier.empty().size(Vp(200.0), Vp(60.0))),
                TextField("secret", password: true, modifier: Modifier.empty().size(Vp(200.0), Vp(36.0)))
            ])
        }, options: opts())
        app.frame()
        app.dispatchKey(KeyEvent(KeyKind.Down, "Tab"))
        app.dispatchKey(KeyEvent(KeyKind.Down, "Enter"))
        app.frame()
        @Assert(value.value == "ab\n")
        let bmp = app.renderToBitmap()
        @Assert(bmp.width > 0 && bmp.height > 0)
    }
}
