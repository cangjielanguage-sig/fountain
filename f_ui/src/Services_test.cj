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
import cangjie_tpc::charset4cj.charset.Charsets
import fountain::f_gfx.geom.*
import fountain::f_ui.layout.*
import fountain::f_ui.theme.Theme
import fountain::f_ui.style.Modifier
import fountain::f_ui.text.{TextCodec, TextEditOps}
import fountain::f_ui.widgets.*
import fountain::f_ui.runtime.*
import fountain::f_ui.events.*
import fountain::f_ui.reactive.Signal
import fountain::f_ui.services.*

class TestClipboard <: ClipboardService {
    var data: Option<Array<Byte>> = None
    var writes: Int64 = 0

    public func readBytes(): Option<Array<Byte>> {
        match (this.data) {
            case Some(b) => Some(b.clone())
            case None => None
        }
    }

    public func writeBytes(bytes: Array<Byte>): Bool {
        this.writes += 1
        this.data = Some(bytes.clone())
        true
    }
}

class TestIme <: ImeService {
    var starts: Int64 = 0
    var updates: Int64 = 0
    var stops: Int64 = 0
    var lastRect: Option<Rect> = None

    public func startIme(cursorRect: Rect): Unit {
        this.starts += 1
        this.lastRect = Some(cursorRect)
    }

    public func updateImeCursor(cursorRect: Rect): Unit {
        this.updates += 1
        this.lastRect = Some(cursorRect)
    }

    public func stopIme(): Unit {
        this.stops += 1
    }
}

@Test
public class ServicesUiTest {
    func opts(clipboard!: Option<ClipboardService> = None, ime!: Option<ImeService> = None): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 400.0, viewportHeightVp: 300.0,
            clipboard: clipboard, ime: ime)
    }

    func press(app: UiApp, key: String, ctrl!: Bool = false, shift!: Bool = false, text!: String = ""): Unit {
        app.dispatchKey(KeyEvent(KeyKind.Down, key, text: text, ctrl: ctrl, shift: shift))
        app.frame()
    }

    @TestCase
    public func clipboardCopyCutPasteAndCharset(): Unit {
        let cb = TestClipboard()
        let value = Signal<String>("hello")
        let app = UiApp({ =>
            TextField(value.value, onChange: { s: String => value.value = s },
                modifier: Modifier.empty().size(Vp(200.0), Vp(32.0)))
        }, options: opts(clipboard: Some(cb)))
        app.frame()
        press(app, "Tab")
        press(app, "a", ctrl: true)
        press(app, "c", ctrl: true)
        let bytes = cb.readBytes().getOrThrow()
        @Assert(TextCodec.decodeText(bytes) == "hello")
        press(app, "x", ctrl: true)
        @Assert(value.value == "")
        press(app, "v", ctrl: true)
        @Assert(value.value == "hello")
        @Assert(app.stats().clipboardOps >= 3)

        // GBK 字段：剪贴板字节按控件字符集编码
        let gbkVal = Signal<String>("中文")
        let app2 = UiApp({ =>
            TextField(gbkVal.value, onChange: { s: String => gbkVal.value = s },
                charset: Charsets.GBK, modifier: Modifier.empty().size(Vp(200.0), Vp(32.0)))
        }, options: opts(clipboard: Some(cb)))
        app2.frame()
        press(app2, "Tab")
        press(app2, "a", ctrl: true)
        press(app2, "c", ctrl: true)
        let gbkBytes = cb.readBytes().getOrThrow()
        @Assert(gbkBytes.size == TextCodec.encodeText("中文", charset: Charsets.GBK).size)
        @Assert(TextCodec.decodeText(gbkBytes, charset: Charsets.GBK) == "中文")
        press(app2, "Backspace")
        @Assert(gbkVal.value == "")
        press(app2, "v", ctrl: true)
        @Assert(gbkVal.value == "中文")
    }

    @TestCase
    public func clipboardReadOnlyAndMissingServiceFallback(): Unit {
        let cb = TestClipboard()
        let ro = Signal<String>("fixed")
        let app = UiApp({ =>
            TextField(ro.value, readOnly: true, modifier: Modifier.empty().size(Vp(120.0), Vp(32.0)))
        }, options: opts(clipboard: Some(cb)))
        app.frame()
        press(app, "Tab")
        press(app, "a", ctrl: true)
        press(app, "c", ctrl: true)
        @Assert(TextCodec.decodeText(cb.readBytes().getOrThrow()) == "fixed")
        press(app, "x", ctrl: true)
        @Assert(ro.value == "fixed")
        press(app, "v", ctrl: true)
        @Assert(ro.value == "fixed")
        // 无剪贴板服务：安全降级并计数
        let val = Signal<String>("abc")
        let app2 = UiApp({ =>
            TextField(val.value, onChange: { s: String => val.value = s },
                modifier: Modifier.empty().size(Vp(120.0), Vp(32.0)))
        }, options: opts())
        app2.frame()
        press(app2, "Tab")
        press(app2, "a", ctrl: true)
        press(app2, "c", ctrl: true)
        @Assert(val.value == "abc")
        @Assert(app2.stats().clipboardUnavailable >= 1)
    }

    @TestCase
    public func shiftSelectionAndPasteRespectsMaxLength(): Unit {
        let cb = TestClipboard()
        let val = Signal<String>("abcdef")
        let app = UiApp({ =>
            TextField(val.value, onChange: { s: String => val.value = s }, maxLength: 8,
                modifier: Modifier.empty().size(Vp(200.0), Vp(32.0)))
        }, options: opts(clipboard: Some(cb)))
        app.frame()
        press(app, "Tab")
        // 光标初始在末尾；Shift+Home 选中全部，Backspace 删除
        press(app, "Home", shift: true)
        press(app, "Backspace")
        @Assert(val.value == "")
        // 写入超过上限的内容，粘贴应被拒绝
        let _ = cb.writeBytes(TextCodec.encodeText("1234567890"))
        press(app, "v", ctrl: true)
        @Assert(val.value == "")
        let _ = cb.writeBytes(TextCodec.encodeText("1234"))
        press(app, "v", ctrl: true)
        @Assert(val.value == "1234")
    }

    @TestCase
    public func imePreeditCommitCancelAndFocusLifecycle(): Unit {
        let ime = TestIme()
        let val = Signal<String>("")
        let app = UiApp({ =>
            Column([
                TextField(val.value, onChange: { s: String => val.value = s },
                    modifier: Modifier.empty().size(Vp(200.0), Vp(32.0))),
                Button("B", modifier: Modifier.empty().size(Vp(80.0), Vp(30.0)))
            ])
        }, options: opts(ime: Some(ime)))
        app.frame()
        press(app, "Tab")
        @Assert(ime.starts == 1)
        @Assert(ime.lastRect.isSome())
        // 预编辑不写入模型
        app.dispatchIme(ImeEvent(ImeKind.Preedit, "ni", caret: 2))
        app.frame()
        @Assert(val.value == "")
        @Assert(app.stats().imeEvents == 1)
        let _ = app.renderToBitmap()
        app.dispatchIme(ImeEvent(ImeKind.Commit, "你好"))
        app.frame()
        @Assert(val.value == "你好")
        let updatesBefore = ime.updates
        press(app, "ArrowLeft")
        @Assert(ime.updates > updatesBefore)
        // 取消预编辑
        app.dispatchIme(ImeEvent(ImeKind.Preedit, "x", caret: 1))
        app.frame()
        app.dispatchIme(ImeEvent(ImeKind.Cancel, ""))
        app.frame()
        @Assert(val.value == "你好")
        // 焦点离开编辑控件：停止 IME
        press(app, "Tab")
        @Assert(ime.stops == 1)
        // 非编辑控件聚焦时的 IME 事件被忽略
        app.dispatchIme(ImeEvent(ImeKind.Commit, "zz"))
        app.frame()
        @Assert(val.value == "你好")
    }
}
