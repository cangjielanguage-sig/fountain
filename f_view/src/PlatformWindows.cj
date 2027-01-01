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
package fountain::f_view

@When[os == "Windows"]
import fountain::f_ui.runtime.SemanticsNode
import std.collection.ArrayList

@When[os == "Windows"]
import std.fs.*

@When[os == "Windows"]
import std.sync.{Mutex, AtomicBool, AtomicInt64}

@When[os == "Windows"]
import std.time.MonoTime

@When[os == "Windows"]
import fountain::f_font.engine.TextEngine

@When[os == "Windows"]
import fountain::f_gfx.geom.Rect

@When[os == "Windows"]
import fountain::f_ui.layout.*

@When[os == "Windows"]
import fountain::f_view_core.events.*

@When[os == "Windows"]
import fountain::f_view_core.platform.*

// ---- Win32 常量 ----

@When[os == "Windows"]
let WIN_WM_DESTROY: UInt32 = 0x0002

@When[os == "Windows"]
let WIN_WM_SIZE: UInt32 = 0x0005

@When[os == "Windows"]
let WIN_WM_SETFOCUS: UInt32 = 0x0007

@When[os == "Windows"]
let WIN_WM_KILLFOCUS: UInt32 = 0x0008

@When[os == "Windows"]
let WIN_WM_PAINT: UInt32 = 0x000F

@When[os == "Windows"]
let WIN_WM_CLOSE: UInt32 = 0x0010

@When[os == "Windows"]
let WIN_WM_IME_STARTCOMPOSITION: UInt32 = 0x010D

@When[os == "Windows"]
let WIN_WM_IME_ENDCOMPOSITION: UInt32 = 0x010E

@When[os == "Windows"]
let WIN_WM_IME_COMPOSITION: UInt32 = 0x010F

@When[os == "Windows"]
let WIN_WM_IME_CHAR: UInt32 = 0x0286

@When[os == "Windows"]
let WIN_WM_KEYDOWN: UInt32 = 0x0100

@When[os == "Windows"]
let WIN_WM_KEYUP: UInt32 = 0x0101

@When[os == "Windows"]
let WIN_WM_MOUSEMOVE: UInt32 = 0x0200

@When[os == "Windows"]
let WIN_WM_LBUTTONDOWN: UInt32 = 0x0201

@When[os == "Windows"]
let WIN_WM_LBUTTONUP: UInt32 = 0x0202

@When[os == "Windows"]
let WIN_WM_RBUTTONDOWN: UInt32 = 0x0204

@When[os == "Windows"]
let WIN_WM_RBUTTONUP: UInt32 = 0x0205

@When[os == "Windows"]
let WIN_WM_MOUSEWHEEL: UInt32 = 0x020A

@When[os == "Windows"]
let WIN_WM_APP_WAKE: UInt32 = 0x8001

@When[os == "Windows"]
let WIN_WM_APP_STOP: UInt32 = 0x8002

@When[os == "Windows"]
let WIN_WS_OVERLAPPEDWINDOW: UInt32 = 0x00CF0000

@When[os == "Windows"]
let WIN_SW_SHOW: Int32 = 5

@When[os == "Windows"]
let WIN_SRCCOPY: UInt32 = 0x00CC0020

@When[os == "Windows"]
let WIN_VK_SHIFT: Int32 = 0x10

@When[os == "Windows"]
let WIN_VK_CONTROL: Int32 = 0x11

@When[os == "Windows"]
let WIN_VK_MENU: Int32 = 0x12

// ---- 结构体与回调 ----

@When[os == "Windows"]
@C
struct WindowsRect {
    var left: Int32 = 0
    var top: Int32 = 0
    var right: Int32 = 0
    var bottom: Int32 = 0

    init() {}
}

@When[os == "Windows"]
@C
struct WindowsPoint {
    var x: Int32 = 0
    var y: Int32 = 0

    init() {}
}

@When[os == "Windows"]
@C
struct WindowsWndClassExW {
    var cbSize: UInt32 = 80
    var style: UInt32 = 3
    var lpfnWndProc: CFunc<(CPointer<Byte>, UInt32, UIntNative, IntNative) -> IntNative>
    var cbClsExtra: Int32 = 0
    var cbWndExtra: Int32 = 0
    var hInstance: CPointer<Byte> = CPointer<Byte>()
    var hIcon: CPointer<Byte> = CPointer<Byte>()
    var hCursor: CPointer<Byte> = CPointer<Byte>()
    var hbrBackground: CPointer<Byte> = CPointer<Byte>()
    var lpszMenuName: CPointer<UInt16> = CPointer<UInt16>()
    var lpszClassName: CPointer<UInt16> = CPointer<UInt16>()
    var hIconSm: CPointer<Byte> = CPointer<Byte>()

    init() {
        this.lpfnWndProc = windowsWndProc
    }
}

@When[os == "Windows"]
@C
struct WindowsBitmapInfoHeader {
    var biSize: UInt32 = 40
    var biWidth: Int32 = 0
    var biHeight: Int32 = 0
    var biPlanes: UInt16 = 1
    var biBitCount: UInt16 = 32
    var biCompression: UInt32 = 0
    var biSizeImage: UInt32 = 0
    var biXPelsPerMeter: Int32 = 0
    var biYPelsPerMeter: Int32 = 0
    var biClrUsed: UInt32 = 0
    var biClrImportant: UInt32 = 0

    init() {}
}

// ---- Win32 FFI ----

@When[os == "Windows"]
foreign func GetModuleHandleW(name: CPointer<UInt16>): CPointer<Byte>

@When[os == "Windows"]
foreign func RegisterClassExW(wc: CPointer<WindowsWndClassExW>): UInt16

@When[os == "Windows"]
foreign func UnregisterClassW(name: CPointer<UInt16>, hInstance: CPointer<Byte>): Int32

@When[os == "Windows"]
foreign func CreateWindowExW(exStyle: UInt32, className: CPointer<UInt16>, windowName: CPointer<UInt16>,
    style: UInt32, x: Int32, y: Int32, w: Int32, h: Int32, parent: CPointer<Byte>, menu: CPointer<Byte>,
    hInstance: CPointer<Byte>, param: CPointer<Byte>): CPointer<Byte>

@When[os == "Windows"]
foreign func ShowWindow(hwnd: CPointer<Byte>, cmd: Int32): Int32

@When[os == "Windows"]
foreign func UpdateWindow(hwnd: CPointer<Byte>): Int32

@When[os == "Windows"]
foreign func DestroyWindow(hwnd: CPointer<Byte>): Int32

@When[os == "Windows"]
foreign func DefWindowProcW(hwnd: CPointer<Byte>, msg: UInt32, wParam: UIntNative, lParam: IntNative): IntNative

@When[os == "Windows"]
foreign func TranslateMessage(msg: CPointer<Byte>): Int32

@When[os == "Windows"]
foreign func DispatchMessageW(msg: CPointer<Byte>): IntNative

@When[os == "Windows"]
foreign func PostMessageW(hwnd: CPointer<Byte>, msg: UInt32, wParam: UIntNative, lParam: IntNative): Int32

@When[os == "Windows"]
foreign func GetMessageW(msg: CPointer<Byte>, hwnd: CPointer<Byte>, filterMin: UInt32, filterMax: UInt32): Int32

@When[os == "Windows"]
foreign func PostQuitMessage(exitCode: Int32): Unit

@When[os == "Windows"]
foreign func CreateThread(attrs: CPointer<Byte>, stackSize: UIntNative,
    start: CFunc<(CPointer<Byte>) -> UInt32>, param: CPointer<Byte>, flags: UInt32, tid: CPointer<UInt32>): CPointer<Byte>

@When[os == "Windows"]
foreign func WaitForSingleObject(handle: CPointer<Byte>, timeoutMs: UInt32): UInt32

@When[os == "Windows"]
foreign func CloseHandle(handle: CPointer<Byte>): Int32

@When[os == "Windows"]
foreign func LoadLibraryW(name: CPointer<UInt16>): CPointer<Byte>

@When[os == "Windows"]
foreign func GetProcAddress(module: CPointer<Byte>, name: CPointer<Byte>): CPointer<Byte>

@When[os == "Windows"]
foreign func GetClientRect(hwnd: CPointer<Byte>, rect: CPointer<WindowsRect>): Int32

@When[os == "Windows"]
foreign func AdjustWindowRect(rect: CPointer<WindowsRect>, style: UInt32, menu: Int32): Int32

@When[os == "Windows"]
foreign func GetDpiForWindow(hwnd: CPointer<Byte>): UInt32

@When[os == "Windows"]
foreign func GetDC(hwnd: CPointer<Byte>): CPointer<Byte>

@When[os == "Windows"]
foreign func ReleaseDC(hwnd: CPointer<Byte>, dc: CPointer<Byte>): Int32

@When[os == "Windows"]
foreign func StretchDIBits(dc: CPointer<Byte>, xDest: Int32, yDest: Int32, wDest: Int32, hDest: Int32,
    xSrc: Int32, ySrc: Int32, wSrc: Int32, hSrc: Int32, bits: CPointer<Byte>,
    bmi: CPointer<WindowsBitmapInfoHeader>, usage: UInt32, rop: UInt32): Int32

@When[os == "Windows"]
foreign func GetKeyState(vk: Int32): Int16

@When[os == "Windows"]
foreign func GetTickCount64(): UInt64

@When[os == "Windows"]
foreign func ScreenToClient(hwnd: CPointer<Byte>, pt: CPointer<WindowsPoint>): Int32

@When[os == "Windows"]
foreign func OpenClipboard(hwnd: CPointer<Byte>): Int32

@When[os == "Windows"]
foreign func CloseClipboard(): Int32

@When[os == "Windows"]
foreign func EmptyClipboard(): Int32

@When[os == "Windows"]
foreign func RegisterClipboardFormatW(name: CPointer<UInt16>): UInt32

@When[os == "Windows"]
foreign func SetClipboardData(format: UInt32, mem: CPointer<Byte>): CPointer<Byte>

@When[os == "Windows"]
foreign func GetClipboardData(format: UInt32): CPointer<Byte>

@When[os == "Windows"]
foreign func GlobalAlloc(flags: UInt32, bytes: UIntNative): CPointer<Byte>

@When[os == "Windows"]
foreign func GlobalLock(mem: CPointer<Byte>): CPointer<Byte>

@When[os == "Windows"]
foreign func GlobalUnlock(mem: CPointer<Byte>): Int32

@When[os == "Windows"]
foreign func GlobalSize(mem: CPointer<Byte>): UIntNative

@When[os == "Windows"]
foreign func GlobalFree(mem: CPointer<Byte>): CPointer<Byte>

@When[os == "Windows"]
foreign func NotifyWinEvent(event: UInt32, hwnd: CPointer<Byte>, idObject: Int32, idChild: Int32): Unit

@When[os == "Windows"]
foreign func ImmGetContext(hwnd: CPointer<Byte>): CPointer<Byte>

@When[os == "Windows"]
foreign func ImmReleaseContext(hwnd: CPointer<Byte>, himc: CPointer<Byte>): Int32

@When[os == "Windows"]
foreign func ImmGetCompositionStringW(himc: CPointer<Byte>, index: UInt32, buf: CPointer<Byte>, len: UInt32): Int32

/** WM_IME_COMPOSITION 的 lParam 分类：GCS_RESULTSTR=0x800 提交，GCS_COMPSTR=0x8 预编辑。 */
@When[os == "Windows"]
public func win32ImeKind(lParam: Int64): String {
    if ((lParam & 0x800) != 0) { "commit" } else if ((lParam & 0x8) != 0) { "preedit" } else { "none" }
}

/** UTF-16 字符单元序列（BMP）转 UTF-8 字符串（代理对以替换字符处理）。 */
@When[os == "Windows"]
func win32Utf16ToString(units: Array<UInt16>, count: Int64): String {
    let sb = StringBuilder()
    let pairs = ArrayList<UInt32>()
    for (i in 0..count) {
        let u = UInt32(units[Int64(i)])
        if (u >= 0xD800 && u <= 0xDBFF) {
            pairs.add(0x10000u32 + ((u - 0xD800u32) << 10))
        } else if (u >= 0xDC00 && u <= 0xDFFF) {
            if (pairs.size > 0) {
                let base = pairs[pairs.size - 1]
                pairs[pairs.size - 1] = base + (u - 0xDC00u32)
            }
        } else {
            pairs.add(u)
        }
    }
    for (cp in pairs) {
        sb.append(cpToString(cp))
    }
    sb.toString()
}

@When[os == "Windows"]
func cpToString(cp: UInt32): String {
    if (cp < 0x80u32) {
        String.fromUtf8([UInt8(cp)])
    } else if (cp < 0x800u32) {
        String.fromUtf8([UInt8(0xC0u32 | (cp >> 6)), UInt8(0x80u32 | (cp & 0x3Fu32))])
    } else if (cp < 0x10000u32) {
        String.fromUtf8([UInt8(0xE0u32 | (cp >> 12)), UInt8(0x80u32 | ((cp >> 6) & 0x3Fu32)),
            UInt8(0x80u32 | (cp & 0x3Fu32))])
    } else {
        String.fromUtf8([UInt8(0xF0u32 | (cp >> 18)), UInt8(0x80u32 | ((cp >> 12) & 0x3Fu32)),
            UInt8(0x80u32 | ((cp >> 6) & 0x3Fu32)), UInt8(0x80u32 | (cp & 0x3Fu32))])
    }
}

// ---- 纯映射函数 ----

@When[os == "Windows"]
public func win32KeyName(vk: Int64): String {
    match (vk) {
        case 0x0D => "Enter"
        case 0x09 => "Tab"
        case 0x08 => "Backspace"
        case 0x1B => "Escape"
        case 0x25 => "ArrowLeft"
        case 0x26 => "ArrowUp"
        case 0x27 => "ArrowRight"
        case 0x28 => "ArrowDown"
        case 0x20 => "Space"
        case _ =>
            if (vk >= 0x30 && vk <= 0x39) {
                String.fromUtf8([UInt8(vk)])
            } else if (vk >= 0x41 && vk <= 0x5A) {
                String.fromUtf8([UInt8(vk + 32)])
            } else {
                ""
            }
    }
}

@When[os == "Windows"]
public func win32SignedLow(lParam: Int64): Int64 {
    let low = lParam & 0xFFFF
    if (low >= 0x8000) { low - 0x10000 } else { low }
}

@When[os == "Windows"]
public func win32SignedHigh(lParam: Int64): Int64 {
    let high = (lParam >> 16) & 0xFFFF
    if (high >= 0x8000) { high - 0x10000 } else { high }
}

@When[os == "Windows"]
public func win32WheelDelta(wParam: Int64): Int64 {
    win32SignedHigh(wParam)
}

@When[os == "Windows"]
public func win32MessageToPlatformEvent(msg: UInt32, lParam: Int64): Option<PlatformEvent> {
    let x = Float64(win32SignedLow(lParam))
    let y = Float64(win32SignedHigh(lParam))
    if (msg == WIN_WM_MOUSEMOVE) {
        Some(PlatformEvent.pointerMove(x, y))
    } else if (msg == WIN_WM_LBUTTONDOWN) {
        Some(PlatformEvent.pointerDown(x, y, button: 0))
    } else if (msg == WIN_WM_LBUTTONUP) {
        Some(PlatformEvent.pointerUp(x, y, button: 0))
    } else if (msg == WIN_WM_RBUTTONDOWN) {
        Some(PlatformEvent.pointerDown(x, y, button: 2))
    } else if (msg == WIN_WM_RBUTTONUP) {
        Some(PlatformEvent.pointerUp(x, y, button: 2))
    } else {
        None
    }
}

// ---- 驱动实例注册与窗口过程 ----

@When[os == "Windows"]
class WindowsDriverRegistry {
    static let lock = Mutex()
    static var active: ?NativePlatformDriver = None

    static func setActive(driver: ?NativePlatformDriver): Unit {
        synchronized(lock) {
            active = driver
        }
    }

    static func currentDriver(): ?NativePlatformDriver {
        synchronized(lock) {
            active
        }
    }

    static func onMessage(hwnd: CPointer<Byte>, msg: UInt32, wParam: UIntNative, lParam: IntNative): IntNative {
        var handled: ?IntNative = None
        synchronized(lock) {
            match (active) {
                case Some(driver) =>
                    handled = driver.handleMessage(msg, wParam, lParam)
                case None => ()
            }
        }
        match (handled) {
            case Some(v) => v
            case None => unsafe { DefWindowProcW(hwnd, msg, wParam, lParam) }
        }
    }
}

@When[os == "Windows"]
@C
func windowsWndProc(hwnd: CPointer<Byte>, msg: UInt32, wParam: UIntNative, lParam: IntNative): IntNative {
    WindowsDriverRegistry.onMessage(hwnd, msg, wParam, lParam)
}

@When[os == "Windows"]
let winClassCounter = AtomicInt64(0)

@When[os == "Windows"]
func winUtf16(text: String): Array<UInt16> {
    let out = ArrayList<UInt16>()
    for (r in text.toRuneArray()) {
        let cp = Int64(UInt32(r))
        if (cp <= 0xFFFF) {
            out.add(UInt16(cp))
        } else {
            let v = cp - 0x10000
            out.add(UInt16(0xD800 + (v >> 10)))
            out.add(UInt16(0xDC00 + (v & 0x3FF)))
        }
    }
    out.add(0)
    out.toArray()
}

/**
 * Win32 消息泵线程入口：仓颉采用 M:N 线程模型（仓颉线程会在 native 线程间迁移），
 * 而窗口消息队列绑定到创建窗口的 native 线程。故窗口创建与消息循环放到专属 native 线程，
 * 仓颉侧帧循环只通过加锁队列与之通信，避免线程迁移导致窗口收不到消息、无法激活/点击。
 */
@When[os == "Windows"]
@C
func windowsPumpThreadEntry(param: CPointer<Byte>): UInt32 {
    match (WindowsDriverRegistry.currentDriver()) {
        case Some(driver) => driver.runMessagePump()
        case None => ()
    }
    0
}

/** ASCII 字符串转以 0 结尾的字节数组（供 GetProcAddress 使用）。 */
@When[os == "Windows"]
func winAsciiCString(text: String): Array<Byte> {
    let out = Array<Byte>(text.size + 1, repeat: 0)
    for (i in 0..text.size) {
        out[i] = text[i]
    }
    out
}

/**
 * 深色标题栏：DWM 沉浸式深色（属性 20，旧版 Win10 回退 19）+ Win11 标题栏/文字/边框配色（35/36/34）。
 * 低版本系统不支持时会返回错误码但不影响窗口；dwmapi 动态加载避免硬依赖。
 */
@When[os == "Windows"]
func winApplyDarkTitleBar(hwnd: CPointer<Byte>): Unit {
    unsafe {
        let libName = winUtf16("dwmapi.dll")
        let lh = acquireArrayRawData<UInt16>(libName)
        let mod = LoadLibraryW(lh.pointer)
        releaseArrayRawData(lh)
        if (mod.isNull()) { return }
        let procName = winAsciiCString("DwmSetWindowAttribute")
        let ph = acquireArrayRawData<Byte>(procName)
        let addr = GetProcAddress(mod, ph.pointer)
        releaseArrayRawData(ph)
        if (addr.isNull()) { return }
        let setAttr = CFunc<(CPointer<Byte>, UInt32, CPointer<Byte>, UInt32) -> Int32>(addr)
        let one = Array<Byte>(4, repeat: 0)
        one[0] = 1u8
        let oh = acquireArrayRawData<Byte>(one)
        let _ = setAttr(hwnd, 20u32, oh.pointer, 4u32)
        let _ = setAttr(hwnd, 19u32, oh.pointer, 4u32)
        releaseArrayRawData(oh)
        // COLORREF 为 0x00BBGGRR 小端字节序：标题栏底 RGB(15,20,31)，标题文字 RGB(235,240,247)，边框 RGB(61,74,94)
        let cap = Array<Byte>(4, repeat: 0)
        cap[0] = 15u8
        cap[1] = 20u8
        cap[2] = 31u8
        let ch = acquireArrayRawData<Byte>(cap)
        let _ = setAttr(hwnd, 35u32, ch.pointer, 4u32)
        releaseArrayRawData(ch)
        let txt = Array<Byte>(4, repeat: 0)
        txt[0] = 235u8
        txt[1] = 240u8
        txt[2] = 247u8
        let th = acquireArrayRawData<Byte>(txt)
        let _ = setAttr(hwnd, 36u32, th.pointer, 4u32)
        releaseArrayRawData(th)
        let brd = Array<Byte>(4, repeat: 0)
        brd[0] = 61u8
        brd[1] = 74u8
        brd[2] = 94u8
        let bh = acquireArrayRawData<Byte>(brd)
        let _ = setAttr(hwnd, 34u32, bh.pointer, 4u32)
        releaseArrayRawData(bh)
    }
}

// ---- 驱动实现 ----

@When[os == "Windows"]
func createNativePlatformDriver(options: NativeOptions): PlatformDriver {
    NativePlatformDriver(options)
}

@When[os == "Windows"]
public class NativePlatformDriver <: PlatformDriver & PlatformClipboard & PlatformIme & PlatformAccessibility {
    let accessibilityMem = AccessibilityMemory()
    let options: NativeOptions
    var hwnd: CPointer<Byte> = CPointer<Byte>()
    var hInstance: CPointer<Byte> = CPointer<Byte>()
    var className: Array<UInt16> = []
    let lock: Mutex = Mutex()
    let queued = ArrayList<PlatformEvent>()
    let origin: MonoTime = MonoTime.now()
    var currentMetrics: WindowMetrics
    let windowReady = AtomicBool(false)
    var initError: String = ""
    var pumpThread: CPointer<Byte> = CPointer<Byte>()
    var disposed: Bool = false
    var painted: Int64 = 0
    var imeRect: Option<Rect> = None
    var imeStarts: Int64 = 0
    var nativeNotifyCount: Int64 = 0

    public init(options: NativeOptions) {
        this.options = options
        if (options.widthPx <= 0 || options.heightPx <= 0) {
            throw UiException(InvalidArgument, "窗口尺寸必须为正：${options.widthPx}x${options.heightPx}")
        }
        let inst = unsafe { GetModuleHandleW(CPointer<UInt16>()) }
        let seq = winClassCounter.fetchAdd(1)
        let cls = winUtf16("FViewWnd_${seq}")
        var wc = WindowsWndClassExW()
        wc.hInstance = inst
        unsafe {
            let ch = acquireArrayRawData<UInt16>(cls)
            wc.lpszClassName = ch.pointer
            let rcClass = RegisterClassExW(inout wc)
            releaseArrayRawData(ch)
            if (rcClass == 0) {
                throw UiException(InvalidArgument, "RegisterClassExW 失败")
            }
        }
        this.hInstance = inst
        this.className = cls
        this.currentMetrics = WindowMetrics(widthPx: options.widthPx, heightPx: options.heightPx)
        WindowsDriverRegistry.setActive(this)
        let start: CFunc<(CPointer<Byte>) -> UInt32> = windowsPumpThreadEntry
        let th = unsafe {
            CreateThread(CPointer<Byte>(), 0, start, CPointer<Byte>(), 0, CPointer<UInt32>())
        }
        if (th.isNull()) {
            WindowsDriverRegistry.setActive(None)
            throw UiException(InvalidArgument, "CreateThread 失败")
        }
        this.pumpThread = th
        var waited = 0
        while (!this.windowReady.load() && waited < 5000) {
            sleep(Duration.millisecond)
            waited += 1
        }
        if (this.initError != "") {
            throw UiException(InvalidArgument, this.initError)
        }
        if (!this.windowReady.load()) {
            throw UiException(InvalidArgument, "创建窗口超时")
        }
    }

    /** 在专属 native 线程上创建窗口并运行 Win32 消息循环（收到 WIN_WM_APP_STOP 后 WM_QUIT 退出）。 */
    public func runMessagePump(): Unit {
        let title16 = winUtf16(this.options.title)
        var rect = WindowsRect()
        rect.left = 0
        rect.top = 0
        rect.right = Int32(this.options.widthPx)
        rect.bottom = Int32(this.options.heightPx)
        unsafe { AdjustWindowRect(inout rect, WIN_WS_OVERLAPPEDWINDOW, 0) }
        let outerW = rect.right - rect.left
        let outerH = rect.bottom - rect.top
        var hwndPtr = CPointer<Byte>()
        unsafe {
            let ch = acquireArrayRawData<UInt16>(this.className)
            let th = acquireArrayRawData<UInt16>(title16)
            hwndPtr = CreateWindowExW(0, ch.pointer, th.pointer, WIN_WS_OVERLAPPEDWINDOW, 0, 0, outerW,
                outerH, CPointer<Byte>(), CPointer<Byte>(), this.hInstance, CPointer<Byte>())
            releaseArrayRawData(th)
            releaseArrayRawData(ch)
        }
        if (hwndPtr.isNull()) {
            this.initError = "CreateWindowExW 失败"
            this.windowReady.store(true)
            return
        }
        this.hwnd = hwndPtr
        if (this.options.darkTitleBar) {
            winApplyDarkTitleBar(hwndPtr)
        }
        unsafe {
            ShowWindow(hwndPtr, WIN_SW_SHOW)
            UpdateWindow(hwndPtr)
        }
        this.refreshMetrics(false)
        this.windowReady.store(true)
        unsafe {
            let msgBuf = LibC.malloc<Byte>(count: 48)
            if (!msgBuf.isNull()) {
                while (GetMessageW(msgBuf, CPointer<Byte>(), 0, 0) > 0) {
                    TranslateMessage(msgBuf)
                    DispatchMessageW(msgBuf)
                }
                LibC.free<Byte>(msgBuf)
            }
        }
        if (!this.hwnd.isNull()) {
            unsafe { DestroyWindow(this.hwnd) }
            this.hwnd = CPointer<Byte>()
        }
    }

    public static func isAvailable(): Bool {
        true
    }

    public func updateSemantics(nodes: Array<SemanticsNode>): Unit {
        this.accessibilityMem.updateSemantics(nodes)
        this.accessibilityMem.recordNativeUpdate()
        this.nativeNotifyCount += 1
        unsafe { NotifyWinEvent(0x8004u32, this.hwnd, -4, 0) }
    }

    public func announce(text: String): Unit {
        this.accessibilityMem.announce(text)
        this.accessibilityMem.recordNativeAnnounce()
        this.nativeNotifyCount += 1
        unsafe { NotifyWinEvent(0x800Cu32, this.hwnd, -4, 0) }
    }

    public func supportsNativeAnnounce(): Bool {
        true
    }

    public func nativeNotifyCountValue(): Int64 {
        this.nativeNotifyCount
    }

    public func accessibilityMemory(): AccessibilityMemory {
        this.accessibilityMem
    }

    public func describe(): PlatformInfo {
        PlatformInfo(name: "windows", supportsIme: true, supportsClipboard: true)
    }

    // ---- 剪贴板：自定义字节格式（FountainClipboard）+ 系统文本格式回退 ----

    func clipboardFormat(): UInt32 {
        let name = winUtf16("FountainClipboard")
        unsafe {
            let h = acquireArrayRawData<UInt16>(name)
            let f = RegisterClipboardFormatW(h.pointer)
            releaseArrayRawData(h)
            f
        }
    }

    public func writeBytes(bytes: Array<Byte>): Bool {
        if (this.disposed) { return false }
        let fmt = this.clipboardFormat()
        if (fmt == 0u32) { return false }
        if (unsafe { OpenClipboard(this.hwnd) } == 0) { return false }
        let ok = this.writeClipboardData(fmt, bytes)
        unsafe { CloseClipboard() }
        ok
    }

    func writeClipboardData(fmt: UInt32, bytes: Array<Byte>): Bool {
        unsafe { EmptyClipboard() }
        let size = bytes.size
        let mem = unsafe { GlobalAlloc(0x0002u32, UIntNative(size)) }
        if (mem.isNull()) { return false }
        unsafe {
            let p = GlobalLock(mem)
            if (p.isNull()) {
                GlobalFree(mem)
                return false
            }
            for (i in 0..size) {
                p.write(i, bytes[i])
            }
            GlobalUnlock(mem)
            let r = SetClipboardData(fmt, mem)
            if (r.isNull()) {
                GlobalFree(mem)
                return false
            }
        }
        true
    }

    public func readBytes(): Option<Array<Byte>> {
        if (this.disposed) { return None }
        let fmt = this.clipboardFormat()
        if (fmt == 0u32) { return None }
        if (unsafe { OpenClipboard(this.hwnd) } == 0) { return None }
        let out = this.readClipboardData(fmt)
        unsafe { CloseClipboard() }
        out
    }

    func readClipboardData(fmt: UInt32): Option<Array<Byte>> {
        let h = unsafe { GetClipboardData(fmt) }
        if (h.isNull()) { return None }
        unsafe {
            let p = GlobalLock(h)
            if (p.isNull()) { return None }
            let size = Int64(GlobalSize(h))
            let out = Array<Byte>(size, repeat: 0u8)
            for (i in 0..size) {
                out[i] = p.read(i)
            }
            GlobalUnlock(h)
            Some(out)
        }
    }

    // ---- IME 服务：WM_IME_* 在窗口过程中处理；光标矩形仅记录（未调用 ImmSetCompositionWindow） ----

    public func startIme(cursorRect: Rect): Unit {
        this.imeStarts += 1
        this.imeRect = Some(cursorRect)
    }

    public func updateImeCursor(cursorRect: Rect): Unit {
        this.imeRect = Some(cursorRect)
    }

    public func stopIme(): Unit {
        this.imeRect = None
    }

    public func imeRectValue(): Option<Rect> {
        this.imeRect
    }

    public func imeStartCount(): Int64 {
        this.imeStarts
    }

    /** 测试用：向驱动队列注入平台事件。 */
    public func injectPlatformEvent(ev: PlatformEvent): Unit {
        this.pushQueue(ev)
    }

    public func initialMetrics(): WindowMetrics {
        this.currentMetrics
    }

    public func metrics(): WindowMetrics {
        this.currentMetrics
    }

    public func windowHandle(): CPointer<Byte> {
        this.hwnd
    }

    func refreshMetrics(notify: Bool): Unit {
        var rect = WindowsRect()
        let ok = unsafe { GetClientRect(this.hwnd, inout rect) }
        if (ok != 0) {
            let w = Int64(rect.right - rect.left)
            let h = Int64(rect.bottom - rect.top)
            if (w > 0 && h > 0) {
                var dpr = this.currentMetrics.dpr
                let dpi = unsafe { GetDpiForWindow(this.hwnd) }
                if (dpi > 0) {
                    dpr = Float64(dpi) / 96.0
                }
                if (w != this.currentMetrics.widthPx || h != this.currentMetrics.heightPx ||
                    dpr != this.currentMetrics.dpr) {
                    this.currentMetrics = WindowMetrics(widthPx: w, heightPx: h, dpr: dpr,
                        fontScale: this.currentMetrics.fontScale, safeArea: this.currentMetrics.safeArea,
                        reduceTransparency: this.currentMetrics.reduceTransparency,
                        reduceMotion: this.currentMetrics.reduceMotion)
                    if (notify) {
                        this.pushQueue(PlatformEvent.metricsChanged())
                    }
                }
            }
        }
    }

    public func prepareText(engine: TextEngine): Unit {
        for (file in this.options.fontFiles) {
            try {
                let bytes = File.readFrom(file.path)
                engine.register(bytes, file.family)
            } catch (e: Exception) {
                ()
            }
        }
        for (ef in this.options.embeddedFonts) {
            try {
                engine.register(ef.bytes, ef.family)
            } catch (e: Exception) {
                ()
            }
        }
    }

    func pushQueue(ev: PlatformEvent): Unit {
        synchronized(this.lock) {
            this.queued.add(ev)
        }
    }

    func drainQueue(): Array<PlatformEvent> {
        let out = ArrayList<PlatformEvent>()
        synchronized(this.lock) {
            for (i in 0..this.queued.size) {
                out.add(this.queued[i])
            }
            this.queued.clear()
        }
        out.toArray()
    }

    func handleMessage(msg: UInt32, wParam: UIntNative, lParam: IntNative): ?IntNative {
        if (msg == WIN_WM_APP_STOP) {
            unsafe { PostQuitMessage(0) }
            Some(0)
        } else if (msg == WIN_WM_CLOSE) {
            this.pushQueue(PlatformEvent.closeRequested())
            Some(0)
        } else if (msg == WIN_WM_DESTROY) {
            this.pushQueue(PlatformEvent.closeRequested())
            Some(0)
        } else if (msg == WIN_WM_APP_WAKE) {
            Some(0)
        } else if (msg == WIN_WM_SIZE) {
            this.refreshMetrics(true)
            Some(0)
        } else if (msg == WIN_WM_PAINT) {
            this.pushQueue(PlatformEvent.redrawRequested())
            this.painted += 1
            None
        } else if (msg == WIN_WM_SETFOCUS) {
            this.pushQueue(PlatformEvent.focusChanged(true))
            Some(0)
        } else if (msg == WIN_WM_KILLFOCUS) {
            this.pushQueue(PlatformEvent.focusChanged(false))
            Some(0)
        } else if (msg == WIN_WM_KEYDOWN) {
            this.emitKey(true, Int64(wParam), lParam)
            Some(0)
        } else if (msg == WIN_WM_KEYUP) {
            this.emitKey(false, Int64(wParam), lParam)
            Some(0)
        } else if (msg == WIN_WM_IME_STARTCOMPOSITION) {
            this.pushQueue(PlatformEvent.imePreedit("", caret: 0))
            None
        } else if (msg == WIN_WM_IME_COMPOSITION) {
            this.emitImeComposition(lParam)
            None
        } else if (msg == WIN_WM_IME_ENDCOMPOSITION) {
            this.pushQueue(PlatformEvent.imeCancel())
            None
        } else if (msg == WIN_WM_IME_CHAR) {
            let ch = cpToString(UInt32(wParam) & 0xFFFFu32)
            if (ch != "") {
                this.pushQueue(PlatformEvent.imeCommit(ch))
            }
            None
        } else if (msg == WIN_WM_MOUSEWHEEL) {
            let delta = win32WheelDelta(Int64(wParam))
            let lp = Int64(lParam)
            var pt = WindowsPoint()
            pt.x = Int32(win32SignedLow(lp))
            pt.y = Int32(win32SignedHigh(lp))
            unsafe { ScreenToClient(this.hwnd, inout pt) }
            this.pushQueue(PlatformEvent.wheel(Float64(pt.x), Float64(pt.y), deltaY: Float64(delta) / 120.0))
            Some(0)
        } else {
            match (win32MessageToPlatformEvent(msg, Int64(lParam))) {
                case Some(ev) =>
                    this.pushQueue(ev)
                    Some(0)
                case None => None
            }
        }
    }

    func emitImeComposition(lParam: IntNative): Unit {
        let kind = win32ImeKind(Int64(lParam))
        if (kind == "none") { return }
        let himc = unsafe { ImmGetContext(this.hwnd) }
        if (himc.isNull()) { return }
        let isCommit = kind == "commit"
        let gcs = if (isCommit) { 0x0800u32 } else { 0x0008u32 }
        let byteLen = unsafe { ImmGetCompositionStringW(himc, gcs, CPointer<Byte>(), 0u32) }
        if (byteLen > 0) {
            let buf = Array<Byte>(Int64(byteLen), repeat: 0u8)
            let h = unsafe { acquireArrayRawData<Byte>(buf) }
            let n = unsafe { ImmGetCompositionStringW(himc, gcs, h.pointer, UInt32(byteLen)) }
            unsafe { releaseArrayRawData(h) }
            if (n > 0) {
                let units = Array<UInt16>(Int64(n) / 2, repeat: 0u16)
                for (i in 0..units.size) {
                    units[i] = (UInt16(buf[i * 2]) & 0xFFu16) | ((UInt16(buf[i * 2 + 1]) & 0xFFu16) << 8)
                }
                let text = win32Utf16ToString(units, units.size)
                if (isCommit) {
                    this.pushQueue(PlatformEvent.imeCommit(text))
                } else {
                    this.pushQueue(PlatformEvent.imePreedit(text, caret: Int64(text.size)))
                }
            }
        } else if (!isCommit) {
            this.pushQueue(PlatformEvent.imeCancel())
        }
        unsafe { ImmReleaseContext(this.hwnd, himc) }
    }

    func emitKey(down: Bool, vk: Int64, lParam: IntNative): Unit {
        let key = win32KeyName(vk)
        let shift = (unsafe { Int32(GetKeyState(WIN_VK_SHIFT)) } & 0x8000) != 0
        let ctrl = (unsafe { Int32(GetKeyState(WIN_VK_CONTROL)) } & 0x8000) != 0
        let alt = (unsafe { Int32(GetKeyState(WIN_VK_MENU)) } & 0x8000) != 0
        if (down) {
            let text = if (key.size == 1 && key != " ") {
                key
            } else if (key == "Space") {
                " "
            } else {
                ""
            }
            this.pushQueue(PlatformEvent.keyDown(key, text: text, shift: shift, ctrl: ctrl, alt: alt))
        } else {
            this.pushQueue(PlatformEvent.keyUp(key, shift: shift, ctrl: ctrl, alt: alt))
        }
    }

    public func pollEvents(timeoutMs: Int64): Array<PlatformEvent> {
        if (this.disposed) {
            return []
        }
        // 消息泵已在专属 native 线程运行并把事件写入 this.queued；这里只取队列，无事件时按上限等待。
        var out = this.drainQueue()
        if (out.size > 0 || timeoutMs <= 0) {
            return out
        }
        sleep(timeoutMs * Duration.millisecond)
        out = this.drainQueue()
        out
    }

    public func present(frame: PresentFrame): Unit {
        if (this.disposed || this.hwnd.isNull()) {
            return
        }
        let w = Int32(frame.widthPx)
        let h = Int32(frame.heightPx)
        if (w <= 0 || h <= 0) {
            return
        }
        let count = Int64(w) * Int64(h)
        let pixels = frame.bitmap.pixels
        let buf = Array<Byte>(count * 4, repeat: 0)
        let avail = Int64(pixels.size) / 4
        let n = if (avail < count) { avail } else { count }
        for (i in 0..n) {
            buf[i * 4] = pixels[i * 4 + 2]
            buf[i * 4 + 1] = pixels[i * 4 + 1]
            buf[i * 4 + 2] = pixels[i * 4]
            buf[i * 4 + 3] = 0
        }
        var bmi = WindowsBitmapInfoHeader()
        bmi.biWidth = w
        bmi.biHeight = -h
        bmi.biSizeImage = UInt32(count * 4)
        unsafe {
            let dc = GetDC(this.hwnd)
            let bh = acquireArrayRawData<Byte>(buf)
            StretchDIBits(dc, 0, 0, w, h, 0, 0, w, h, bh.pointer, inout bmi, 0, WIN_SRCCOPY)
            releaseArrayRawData(bh)
            ReleaseDC(this.hwnd, dc)
        }
    }

    public func wakeup(): Unit {
        if (this.disposed || this.hwnd.isNull()) {
            return
        }
        unsafe { PostMessageW(this.hwnd, WIN_WM_APP_WAKE, 0, 0) }
    }

    public func nowMs(): Int64 {
        let ticks = unsafe { GetTickCount64() }
        Int64(ticks)
    }

    /** 测试用：以 PostMessageW 注入鼠标按下/抬起消息。 */
    public func postPointer(down: Bool, x: Int64, y: Int64): Bool {
        let msg = if (down) { WIN_WM_LBUTTONDOWN } else { WIN_WM_LBUTTONUP }
        let lp = ((y & 0xFFFF) << 16) | (x & 0xFFFF)
        unsafe { PostMessageW(this.hwnd, msg, 0, IntNative(lp)) != 0 }
    }

    public func dispose(): Unit {
        if (this.disposed) {
            return
        }
        this.disposed = true
        WindowsDriverRegistry.setActive(None)
        if (!this.pumpThread.isNull()) {
            if (!this.hwnd.isNull()) {
                unsafe { PostMessageW(this.hwnd, WIN_WM_APP_STOP, 0, 0) }
            }
            unsafe {
                let _ = WaitForSingleObject(this.pumpThread, 3000)
                CloseHandle(this.pumpThread)
            }
            this.pumpThread = CPointer<Byte>()
        }
        if (!this.hInstance.isNull() && this.className.size > 0) {
            unsafe {
                let ch = acquireArrayRawData<UInt16>(this.className)
                UnregisterClassW(ch.pointer, this.hInstance)
                releaseArrayRawData(ch)
            }
        }
    }
}
