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
import std.collection.ArrayList

@When[os == "Windows"]
import std.fs.*

@When[os == "Windows"]
import std.sync.{Mutex, AtomicInt64}

@When[os == "Windows"]
import std.time.MonoTime

@When[os == "Windows"]
import fountain::f_font.engine.TextEngine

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
let WIN_WS_OVERLAPPEDWINDOW: UInt32 = 0x00CF0000

@When[os == "Windows"]
let WIN_SW_SHOW: Int32 = 5

@When[os == "Windows"]
let WIN_PM_REMOVE: UInt32 = 1

@When[os == "Windows"]
let WIN_QS_ALLINPUT: UInt32 = 0x04FF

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
foreign func PeekMessageW(msg: CPointer<Byte>, hwnd: CPointer<Byte>, filterMin: UInt32, filterMax: UInt32,
    remove: UInt32): Int32

@When[os == "Windows"]
foreign func TranslateMessage(msg: CPointer<Byte>): Int32

@When[os == "Windows"]
foreign func DispatchMessageW(msg: CPointer<Byte>): IntNative

@When[os == "Windows"]
foreign func PostMessageW(hwnd: CPointer<Byte>, msg: UInt32, wParam: UIntNative, lParam: IntNative): Int32

@When[os == "Windows"]
foreign func MsgWaitForMultipleObjects(count: UInt32, handles: CPointer<Byte>, waitAll: Int32, timeoutMs: UInt32,
    wakeMask: UInt32): UInt32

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

// ---- 驱动实现 ----

@When[os == "Windows"]
func createNativePlatformDriver(options: NativeOptions): PlatformDriver {
    NativePlatformDriver(options)
}

@When[os == "Windows"]
public class NativePlatformDriver <: PlatformDriver {
    let options: NativeOptions
    let hwnd: CPointer<Byte>
    let hInstance: CPointer<Byte>
    let className: Array<UInt16>
    let lock: Mutex = Mutex()
    let queued = ArrayList<PlatformEvent>()
    let origin: MonoTime = MonoTime.now()
    var currentMetrics: WindowMetrics
    var disposed: Bool = false
    var painted: Int64 = 0

    public init(options: NativeOptions) {
        this.options = options
        if (options.widthPx <= 0 || options.heightPx <= 0) {
            throw UiException(InvalidArgument, "窗口尺寸必须为正：${options.widthPx}x${options.heightPx}")
        }
        let inst = unsafe { GetModuleHandleW(CPointer<UInt16>()) }
        let seq = winClassCounter.fetchAdd(1)
        let cls = winUtf16("FViewWnd_${seq}")
        let title16 = winUtf16(options.title)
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
        var rect = WindowsRect()
        rect.left = 0
        rect.top = 0
        rect.right = Int32(options.widthPx)
        rect.bottom = Int32(options.heightPx)
        unsafe { AdjustWindowRect(inout rect, WIN_WS_OVERLAPPEDWINDOW, 0) }
        let outerW = rect.right - rect.left
        let outerH = rect.bottom - rect.top
        var hwndPtr = CPointer<Byte>()
        unsafe {
            let ch = acquireArrayRawData<UInt16>(cls)
            let th = acquireArrayRawData<UInt16>(title16)
            hwndPtr = CreateWindowExW(0, ch.pointer, th.pointer, WIN_WS_OVERLAPPEDWINDOW, 0, 0, outerW,
                outerH, CPointer<Byte>(), CPointer<Byte>(), inst, CPointer<Byte>())
            releaseArrayRawData(th)
            releaseArrayRawData(ch)
        }
        if (hwndPtr.isNull()) {
            throw UiException(InvalidArgument, "CreateWindowExW 失败")
        }
        this.hwnd = hwndPtr
        this.hInstance = inst
        this.className = cls
        this.currentMetrics = WindowMetrics(widthPx: options.widthPx, heightPx: options.heightPx)
        WindowsDriverRegistry.setActive(this)
        unsafe {
            ShowWindow(hwndPtr, WIN_SW_SHOW)
            UpdateWindow(hwndPtr)
        }
        this.refreshMetrics(false)
    }

    public static func isAvailable(): Bool {
        true
    }

    public func describe(): PlatformInfo {
        PlatformInfo(name: "windows")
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
        if (msg == WIN_WM_CLOSE) {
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

    func drainMessages(): Unit {
        unsafe {
            let msgBuf = LibC.malloc<Byte>(count: 48)
            if (!msgBuf.isNull()) {
                while (PeekMessageW(msgBuf, CPointer<Byte>(), 0, 0, WIN_PM_REMOVE) != 0) {
                    TranslateMessage(msgBuf)
                    DispatchMessageW(msgBuf)
                }
                LibC.free<Byte>(msgBuf)
            }
        }
    }

    public func pollEvents(timeoutMs: Int64): Array<PlatformEvent> {
        if (this.disposed) {
            return []
        }
        this.drainMessages()
        var out = this.drainQueue()
        if (out.size > 0 || timeoutMs <= 0) {
            return out
        }
        let wait = if (timeoutMs > Int64(UInt32.Max)) { UInt32.Max } else { UInt32(timeoutMs) }
        unsafe { MsgWaitForMultipleObjects(0, CPointer<Byte>(), 0, wait, WIN_QS_ALLINPUT) }
        this.drainMessages()
        out = this.drainQueue()
        out
    }

    public func present(frame: PresentFrame): Unit {
        if (this.disposed) {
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
        if (this.disposed) {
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
        unsafe {
            DestroyWindow(this.hwnd)
            let ch = acquireArrayRawData<UInt16>(this.className)
            UnregisterClassW(ch.pointer, this.hInstance)
            releaseArrayRawData(ch)
        }
    }
}
