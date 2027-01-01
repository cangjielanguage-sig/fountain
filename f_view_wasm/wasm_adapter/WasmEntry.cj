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
// wasm_adapter：浏览器应用入口（@C 导出 fview_*，由 js/fview_wasm_runtime.js 调用）。
package fountain::f_view_wasm

import std.collection.{ArrayList, HashMap}
import fountain::f_ui.reactive.Signal
import fountain::f_ui.style.Modifier
import fountain::f_ui.theme.Theme
import fountain::f_ui.widgets.{Button, Column, Row, ScrollView, TextField, Widget}
import fountain::f_gfx.geom.{Color, Vp}
import fountain::f_view_core.session.{SessionOptions, ViewSession}
import fountain::f_view_core.platform.WindowMetrics
import fountain::f_gui_showcase.{ShowcaseModel, buildShowcase}

var gEntrySession: Option<ViewSession> = None
var gEntryDriver: Option<WasmPlatformDriver> = None
var gEntryFonts: Option<HashMap<String, Array<Byte>>> = None
var gShowcaseMode: Bool = false
var gShowcaseDark: Bool = false
var gEntryWidthVp: Float64 = 240.0
var gEntryHeightVp: Float64 = 260.0

func entryFontMap(): HashMap<String, Array<Byte>> {
    match (gEntryFonts) {
        case Some(m) => m
        case None =>
            let m = HashMap<String, Array<Byte>>()
            gEntryFonts = Some(m)
            m
    }
}

func entryReadUtf8(ptr: CPointer<Byte>, len: Int32): String {
    if (len <= 0 || ptr.isNull()) { return "" }
    let n = Int64(len)
    let out = Array<Byte>(n, repeat: 0)
    for (i in 0..n) {
        out[i] = unsafe { CPointer<Byte>(ptr + i).read() }
    }
    String.fromUtf8(out)
}

func entryShutdownInternal(): Unit {
    match (gEntrySession) {
        case Some(s) =>
            try {
                s.dispose()
            } catch (e: Exception) {
                ()
            }
        case None => ()
    }
    gEntrySession = None
    gEntryDriver = None
}

/** 切换为控件总览界面（须在 fview_init 前调用；默认保持内置演示界面）。 */
@C
public func fview_use_showcase(): Int32 {
    gShowcaseMode = true
    gShowcaseDark = false
    1
}

/** 切换为深色版控件总览界面（须在 fview_init 前调用）。 */
@C
public func fview_use_showcase_dark(): Int32 {
    gShowcaseMode = true
    gShowcaseDark = true
    1
}

/** 初始化 wasm 应用：创建驱动/会话并注册内置演示界面；返回 handlerId（1 成功，0 失败）。 */
@C
public func fview_init(widthPx: Int32, heightPx: Int32, dpr: Float64): Int32 {
    try {
        if (widthPx <= 0 || heightPx <= 0 || dpr <= 0.0) { return 0 }
        entryShutdownInternal()
        let count = Signal<Int64>(0)
        let text = Signal<String>("")
        gEntryWidthVp = Float64(widthPx) / dpr
        gEntryHeightVp = Float64(heightPx) / dpr
        let showcase = ShowcaseModel()
        let view = { =>
            if (gShowcaseMode) {
                buildShowcase(showcase, gEntryWidthVp, gEntryHeightVp, dark: gShowcaseDark)
            } else {
            let active = count.value % 2 == 1
            let swatch = if (active) { Color(0.1, 0.8, 0.2) } else { Color(0.85, 0.15, 0.15) }
            let rows = ArrayList<Widget>()
            for (i in 0..8) {
                let shade = if (i % 2 == 0) { Color(0.25, 0.35, 0.55) } else { Color(0.45, 0.30, 0.50) }
                rows.add(Row([], key: "row${i}",
                    modifier: Modifier.empty().size(Vp(224.0), Vp(24.0)).background(shade)))
            }
            Column([
                Row([], key: "swatch",
                    modifier: Modifier.empty().size(Vp(64.0), Vp(48.0)).background(swatch)),
                Button("Count " + count.value.toString(), key: "btn",
                    onClick: { => count.value = count.value + 1 },
                    modifier: Modifier.empty().size(Vp(160.0), Vp(40.0)).background(Color(0.2, 0.4, 0.9))),
                TextField(text.value, key: "input", onChange: { s: String => text.value = s },
                    modifier: Modifier.empty().size(Vp(200.0), Vp(36.0))),
                ScrollView(Column(rows.toArray(), key: "rows",
                        modifier: Modifier.empty().size(Vp(224.0), Vp(192.0))),
                    key: "list",
                    modifier: Modifier.empty().size(Vp(224.0), Vp(80.0)).background(Color(0.15, 0.15, 0.2)))
            ], modifier: Modifier.empty().size(Vp(gEntryWidthVp), Vp(gEntryHeightVp))
                .padding(Vp(8.0)).background(Color(0.08, 0.08, 0.1)))
            }
        }
        let fontList = ArrayList<WasmFont>()
        match (gEntryFonts) {
            case Some(m) =>
                for (family in m.keys()) {
                    match (m.get(family)) {
                        case Some(bytes) => fontList.add(WasmFont(family: family, bytes: bytes.clone()))
                        case None => ()
                    }
                }
            case None => ()
        }
        let opts = WasmDriverOptions(widthPx: Int64(widthPx), heightPx: Int64(heightPx), dpr: dpr,
            fonts: fontList.toArray())
        let driver = WasmPlatformDriver(JsWasmHost(), options: opts)
        let sessionTheme = if (gShowcaseDark) { Theme.dark() } else { Theme.light() }
        let session = ViewSession(view, driver, options: SessionOptions(theme: sessionTheme))
        gEntryDriver = Some(driver)
        gEntrySession = Some(session)
        1
    } catch (e: Exception) {
        0
    }
}

/** 推进一帧（含事件派发、布局、绘制、present 回调）；返回 1 表示帧已推进，0 表示无会话/关闭。 */
@C
public func fview_frame(handlerId: Int32): Int32 {
    match (gEntrySession) {
        case Some(s) =>
            try {
                let result = s.frame()
                if (result.toString() == "Closed") { 0 } else { 1 }
            } catch (e: Exception) {
                0
            }
        case None => 0
    }
}

/** 指针事件：kind 0=Move 1=Down 2=Up 3=Leave，坐标为物理像素。 */
@C
public func fview_pointer(handlerId: Int32, kind: Int32, xPx: Float64, yPx: Float64, button: Int32): Int32 {
    match (gEntryDriver) {
        case Some(d) =>
            try {
                d.onPointer(Int64(kind), xPx, yPx, button: Int64(button))
                1
            } catch (e: Exception) {
                0
            }
        case None => 0
    }
}

/** 滚轮事件：坐标与增量为物理像素。 */
@C
public func fview_wheel(handlerId: Int32, xPx: Float64, yPx: Float64, deltaX: Float64, deltaY: Float64): Int32 {
    match (gEntryDriver) {
        case Some(d) =>
            try {
                d.onWheel(xPx, yPx, deltaX, deltaY)
                1
            } catch (e: Exception) {
                0
            }
        case None => 0
    }
}

/** 窗口尺寸/DPR 变化：更新驱动度量并入队 MetricsChanged，下一帧重建视口与界面。 */
@C
public func fview_resize(handlerId: Int32, widthPx: Int32, heightPx: Int32, dpr: Float64): Int32 {
    if (widthPx <= 0 || heightPx <= 0 || dpr <= 0.0) { return 0 }
    match (gEntryDriver) {
        case Some(d) =>
            try {
                gEntryWidthVp = Float64(widthPx) / dpr
                gEntryHeightVp = Float64(heightPx) / dpr
                d.configureMetrics(WindowMetrics(widthPx: Int64(widthPx), heightPx: Int64(heightPx), dpr: dpr),
                    notify: true)
                1
            } catch (e: Exception) {
                0
            }
        case None => 0
    }
}

/** 键盘事件：keyPtr/keyLen 为 UTF-8 键名（"a"/"Enter"/"ArrowLeft"/"Space" 等）。 */
@C
public func fview_key(handlerId: Int32, down: Int32, keyPtr: CPointer<Byte>, keyLen: Int32,
    shift: Int32, ctrl: Int32, alt: Int32, meta: Int32): Int32 {
    let key = entryReadUtf8(keyPtr, keyLen)
    if (key.isEmpty()) { return 0 }
    match (gEntryDriver) {
        case Some(d) =>
            try {
                d.onKey(down != 0, key, shift: shift != 0, ctrl: ctrl != 0, alt: alt != 0, meta: meta != 0)
                1
            } catch (e: Exception) {
                0
            }
        case None => 0
    }
}

/** IME 预编辑：textPtr/textLen 为 UTF-8 文本，caret 为编辑光标。 */
@C
public func fview_ime_preedit(handlerId: Int32, textPtr: CPointer<Byte>, textLen: Int32, caret: Int32): Int32 {
    let value = entryReadUtf8(textPtr, textLen)
    match (gEntryDriver) {
        case Some(d) =>
            try {
                d.onImePreedit(value, caret: Int64(caret))
                1
            } catch (e: Exception) {
                0
            }
        case None => 0
    }
}

/** IME 提交：textPtr/textLen 为 UTF-8 文本。 */
@C
public func fview_ime_commit(handlerId: Int32, textPtr: CPointer<Byte>, textLen: Int32): Int32 {
    let value = entryReadUtf8(textPtr, textLen)
    match (gEntryDriver) {
        case Some(d) =>
            try {
                d.onImeCommit(value)
                1
            } catch (e: Exception) {
                0
            }
        case None => 0
    }
}

@C
public func fview_ime_cancel(handlerId: Int32): Int32 {
    match (gEntryDriver) {
        case Some(d) =>
            try {
                d.onImeCancel()
                1
            } catch (e: Exception) {
                0
            }
        case None => 0
    }
}

@C
public func fview_focus(handlerId: Int32, focused: Int32): Int32 {
    match (gEntryDriver) {
        case Some(d) =>
            try {
                d.onFocus(focused != 0)
                1
            } catch (e: Exception) {
                0
            }
        case None => 0
    }
}

@C
public func fview_close(handlerId: Int32): Int32 {
    match (gEntryDriver) {
        case Some(d) =>
            try {
                d.onClose()
                1
            } catch (e: Exception) {
                0
            }
        case None => 0
    }
}

func entryRegisterFontBytes(family: String, bytes: Array<Byte>): Int32 {
    if (family.isEmpty() || bytes.size == 0) { return 0 }
    match (gEntrySession) {
        case Some(s) =>
            if (!s.registerFont(bytes, family)) { return 0 }
        case None => ()
    }
    entryFontMap().add(family, bytes.clone())
    1
}

/** 注册字体字节（fview_init 前注册在初始化加载；init 后注册立即刷新文本布局）。返回 1 成功。 */
@C
public func fview_register_font(familyPtr: CPointer<Byte>, familyLen: Int32,
    dataPtr: CPointer<Byte>, dataLen: Int32): Int32 {
    try {
        let family = entryReadUtf8(familyPtr, familyLen)
        if (family.isEmpty() || dataLen <= 0 || dataPtr.isNull()) { return 0 }
        let bytes = Array<Byte>(Int64(dataLen), repeat: 0)
        let n = Int64(dataLen)
        for (i in 0..n) {
            bytes[i] = unsafe { CPointer<Byte>(dataPtr + i).read() }
        }
        entryRegisterFontBytes(family, bytes)
    } catch (e: Exception) {
        0
    }
}

/** 经宿主回调 env.fview_js_load_font 加载字体并注册/重注册（运行时 loadFont/loadFontBytes 使用）。 */
@C
public func fview_load_font(familyPtr: CPointer<Byte>, familyLen: Int32): Int32 {
    try {
        let family = entryReadUtf8(familyPtr, familyLen)
        if (family.isEmpty()) { return 0 }
        match (JsWasmHost().loadFont(family)) {
            case Some(bytes) => entryRegisterFontBytes(family, bytes)
            case None => 0
        }
    } catch (e: Exception) {
        0
    }
}

/** 已注册字体数量（测试/诊断用）。 */
@C
public func fview_font_count(): Int32 {
    match (gEntryFonts) {
        case Some(m) => Int32(m.size)
        case None => 0
    }
}

/** 释放会话、驱动与 GL/渲染资源。 */
@C
public func fview_shutdown(handlerId: Int32): Int32 {
    entryShutdownInternal()
    1
}
