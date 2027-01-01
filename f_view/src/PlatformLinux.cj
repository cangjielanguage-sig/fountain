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

@When[os == "Linux" && env == "gnu"]
import fountain::f_ui.runtime.SemanticsNode
import std.collection.ArrayList

@When[os == "Linux" && env == "gnu"]
import std.fs.*

@When[os == "Linux" && env == "gnu"]
import std.sync.*

@When[os == "Linux" && env == "gnu"]
import std.time.MonoTime

@When[os == "Linux" && env == "gnu"]
import fountain::f_font.engine.TextEngine

@When[os == "Linux" && env == "gnu"]
import fountain::f_gfx.geom.Rect

@When[os == "Linux" && env == "gnu"]
import fountain::f_ui.layout.*

@When[os == "Linux" && env == "gnu"]
import fountain::f_view_core.events.*

@When[os == "Linux" && env == "gnu"]
import fountain::f_view_core.platform.*

// ---- X11 ABI 常量（与 WSL gcc offsetof/sizeof 结果一致，见 Linux_test.cj） ----

@When[os == "Linux" && env == "gnu"]
const LINUX_EVENT_SIZE: Int64 = 192

@When[os == "Linux" && env == "gnu"]
const LINUX_ATTR_SIZE: Int64 = 136

@When[os == "Linux" && env == "gnu"]
const LINUX_OFF_TYPE: Int64 = 0

@When[os == "Linux" && env == "gnu"]
const LINUX_OFF_EVENT_WINDOW: Int64 = 32

@When[os == "Linux" && env == "gnu"]
const LINUX_OFF_WINDOW: Int64 = 40

@When[os == "Linux" && env == "gnu"]
const LINUX_OFF_X: Int64 = 64

@When[os == "Linux" && env == "gnu"]
const LINUX_OFF_Y: Int64 = 68

@When[os == "Linux" && env == "gnu"]
const LINUX_OFF_STATE: Int64 = 80

@When[os == "Linux" && env == "gnu"]
const LINUX_OFF_BUTTON: Int64 = 84

@When[os == "Linux" && env == "gnu"]
const LINUX_OFF_WIDTH: Int64 = 56

@When[os == "Linux" && env == "gnu"]
const LINUX_OFF_HEIGHT: Int64 = 60

@When[os == "Linux" && env == "gnu"]
const LINUX_OFF_CLIENT_TYPE: Int64 = 40

@When[os == "Linux" && env == "gnu"]
const LINUX_OFF_CLIENT_DATA0: Int64 = 56

@When[os == "Linux" && env == "gnu"]
const LINUX_OFF_ATTR_DEPTH: Int64 = 20

@When[os == "Linux" && env == "gnu"]
const LINUX_OFF_ATTR_VISUAL: Int64 = 24

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_KEYPRESS: Int32 = 2

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_KEYRELEASE: Int32 = 3

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_BUTTONPRESS: Int32 = 4

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_BUTTONRELEASE: Int32 = 5

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_MOTION: Int32 = 6

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_ENTER: Int32 = 7

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_LEAVE: Int32 = 8

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_FOCUSIN: Int32 = 9

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_FOCUSOUT: Int32 = 10

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_EXPOSE: Int32 = 12

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_CONFIGURE: Int32 = 22

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_CLIENTMESSAGE: Int32 = 33

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_DESTROY: Int32 = 17

@When[os == "Linux" && env == "gnu"]
const LINUX_MASK_SHIFT: Int64 = 1

@When[os == "Linux" && env == "gnu"]
const LINUX_MASK_CONTROL: Int64 = 4

@When[os == "Linux" && env == "gnu"]
const LINUX_MASK_MOD1: Int64 = 8

@When[os == "Linux" && env == "gnu"]
const LINUX_POLLIN: Int16 = 1

// X11 选择协议事件与偏移（与 WSL gcc offsetof/sizeof 结果一致）
@When[os == "Linux" && env == "gnu"]
const LINUX_EV_SELECTION_CLEAR: Int32 = 29

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_SELECTION_REQUEST: Int32 = 30

@When[os == "Linux" && env == "gnu"]
const LINUX_EV_SELECTION_NOTIFY: Int32 = 31

@When[os == "Linux" && env == "gnu"]
const LINUX_SELREQ_REQUESTOR: Int64 = 40

@When[os == "Linux" && env == "gnu"]
const LINUX_SELREQ_SELECTION: Int64 = 48

@When[os == "Linux" && env == "gnu"]
const LINUX_SELREQ_TARGET: Int64 = 56

@When[os == "Linux" && env == "gnu"]
const LINUX_SELREQ_PROPERTY: Int64 = 64

@When[os == "Linux" && env == "gnu"]
const LINUX_SELREQ_TIME: Int64 = 72

@When[os == "Linux" && env == "gnu"]
const LINUX_SELNOTIFY_PROPERTY: Int64 = 56

@When[os == "Linux" && env == "gnu"]
const LINUX_SELCLEAR_SELECTION: Int64 = 40

@When[os == "Linux" && env == "gnu"]
const LINUX_EVENT_FULL_SIZE: Int64 = 192

@When[os == "Linux" && env == "gnu"]
func linuxInternAtom(dpy: CPointer<Byte>, name: String): UIntNative {
    let bytes = Array<Byte>(name.size + 1, repeat: 0)
    let src = name.toArray()
    for (i in 0..src.size) { bytes[i] = src[i] }
    unsafe {
        let h = acquireArrayRawData<Byte>(bytes)
        let a = XInternAtom(dpy, h.pointer, 0)
        releaseArrayRawData(h)
        a
    }
}

@When[os == "Linux" && env == "gnu"]
@C
struct LinuxPollFd {
    var fd: Int32 = 0
    var events: Int16 = 0
    var revents: Int16 = 0

    init() {}
}

// ---- Xlib / POSIX FFI ----

@When[os == "Linux" && env == "gnu"]
foreign func XOpenDisplay(name: CPointer<Byte>): CPointer<Byte>

@When[os == "Linux" && env == "gnu"]
foreign func XCloseDisplay(dpy: CPointer<Byte>): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XDefaultScreen(dpy: CPointer<Byte>): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XRootWindow(dpy: CPointer<Byte>, screen: Int32): UIntNative

@When[os == "Linux" && env == "gnu"]
foreign func XCreateSimpleWindow(dpy: CPointer<Byte>, parent: UIntNative, x: Int32, y: Int32, width: UInt32,
    height: UInt32, borderWidth: UInt32, border: UIntNative, background: UIntNative): UIntNative

@When[os == "Linux" && env == "gnu"]
foreign func XDestroyWindow(dpy: CPointer<Byte>, win: UIntNative): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XSelectInput(dpy: CPointer<Byte>, win: UIntNative, mask: Int64): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XStoreName(dpy: CPointer<Byte>, win: UIntNative, name: CPointer<Byte>): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XInternAtom(dpy: CPointer<Byte>, name: CPointer<Byte>, onlyIfExists: Int32): UIntNative

@When[os == "Linux" && env == "gnu"]
foreign func XSetWMProtocols(dpy: CPointer<Byte>, win: UIntNative, protocols: CPointer<UIntNative>,
    count: Int32): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XMapWindow(dpy: CPointer<Byte>, win: UIntNative): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XFlush(dpy: CPointer<Byte>): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XPending(dpy: CPointer<Byte>): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XNextEvent(dpy: CPointer<Byte>, ev: CPointer<Byte>): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XKeycodeToKeysym(dpy: CPointer<Byte>, keycode: UInt32, index: Int32): UInt64

@When[os == "Linux" && env == "gnu"]
foreign func XCreateGC(dpy: CPointer<Byte>, drawable: UIntNative, mask: UIntNative,
    values: CPointer<Byte>): CPointer<Byte>

@When[os == "Linux" && env == "gnu"]
foreign func XFreeGC(dpy: CPointer<Byte>, gc: CPointer<Byte>): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XCreateImage(dpy: CPointer<Byte>, visual: CPointer<Byte>, depth: UInt32, format: Int32,
    offset: Int32, data: CPointer<Byte>, width: UInt32, height: UInt32, bitmapPad: Int32,
    bytesPerLine: Int32): CPointer<Byte>

@When[os == "Linux" && env == "gnu"]
foreign func XPutImage(dpy: CPointer<Byte>, drawable: UIntNative, gc: CPointer<Byte>,
    image: CPointer<Byte>, srcX: Int32, srcY: Int32, destX: Int32, destY: Int32, width: UInt32,
    height: UInt32): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XDestroyImage(image: CPointer<Byte>): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XGetWindowAttributes(dpy: CPointer<Byte>, win: UIntNative, attrs: CPointer<Byte>): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XConnectionNumber(dpy: CPointer<Byte>): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XSetSelectionOwner(dpy: CPointer<Byte>, selection: UIntNative, owner: UIntNative, time: UIntNative): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XConvertSelection(dpy: CPointer<Byte>, selection: UIntNative, target: UIntNative, property: UIntNative,
    requestor: UIntNative, time: UIntNative): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XChangeProperty(dpy: CPointer<Byte>, window: UIntNative, property: UIntNative, propType: UIntNative,
    format: Int32, mode: Int32, data: CPointer<Byte>, nelements: Int32): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XGetWindowProperty(dpy: CPointer<Byte>, window: UIntNative, property: UIntNative,
    longOffset: IntNative, longLength: IntNative, delete: Int32, reqType: UIntNative,
    actualType: CPointer<UIntNative>, actualFormat: CPointer<Int32>, nitems: CPointer<UIntNative>,
    bytesAfter: CPointer<UIntNative>, propOut: CPointer<CPointer<Byte>>): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XDeleteProperty(dpy: CPointer<Byte>, window: UIntNative, property: UIntNative): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XFree(data: CPointer<Byte>): Int32

@When[os == "Linux" && env == "gnu"]
foreign func XSendEvent(dpy: CPointer<Byte>, window: UIntNative, propagate: Int32, eventMask: IntNative,
    ev: CPointer<Byte>): Int32

@When[os == "Linux" && env == "gnu"]
foreign func pipe(fds: CPointer<Int32>): Int32

@When[os == "Linux" && env == "gnu"]
foreign func read(fd: Int32, buf: CPointer<UInt8>, count: UIntNative): IntNative

@When[os == "Linux" && env == "gnu"]
foreign func write(fd: Int32, buf: CPointer<UInt8>, count: UIntNative): IntNative

@When[os == "Linux" && env == "gnu"]
foreign func close(fd: Int32): Int32

@When[os == "Linux" && env == "gnu"]
foreign func poll(fds: CPointer<LinuxPollFd>, nfds: UIntNative, timeout: Int32): Int32

@When[os == "Linux" && env == "gnu"]
foreign func fcntl(fd: Int32, cmd: Int32, arg: Int32): Int32

// ---- 纯映射函数 ----

@When[os == "Linux" && env == "gnu"]
public struct LinuxModifiers {
    public let shift: Bool
    public let ctrl: Bool
    public let alt: Bool
    public let meta: Bool

    public init(shift!: Bool = false, ctrl!: Bool = false, alt!: Bool = false, meta!: Bool = false) {
        this.shift = shift
        this.ctrl = ctrl
        this.alt = alt
        this.meta = meta
    }
}

@When[os == "Linux" && env == "gnu"]
public func linuxModifiers(state: Int64): LinuxModifiers {
    LinuxModifiers(shift: (state & LINUX_MASK_SHIFT) != 0, ctrl: (state & LINUX_MASK_CONTROL) != 0,
        alt: (state & LINUX_MASK_MOD1) != 0, meta: false)
}

/** X11 KeySym 到 f_view_core 标准键名。 */
@When[os == "Linux" && env == "gnu"]
public func linuxKeyName(keysym: UInt64): String {
    match (keysym) {
        case 0x20 => "Space"
        case 0xFF0D => "Enter"
        case 0xFF09 => "Tab"
        case 0xFF08 => "Backspace"
        case 0xFF1B => "Escape"
        case 0xFF51 => "ArrowLeft"
        case 0xFF52 => "ArrowUp"
        case 0xFF53 => "ArrowRight"
        case 0xFF54 => "ArrowDown"
        case _ =>
            if (keysym >= 0x21 && keysym <= 0x7E) {
                String.fromUtf8([UInt8(Int64(keysym))])
            } else {
                ""
            }
    }
}

/** X11 ButtonPress 按钮编号（1 左键、2 中键、3 右键、4/5 滚轮）到指针事件。 */
@When[os == "Linux" && env == "gnu"]
public func linuxButtonPointer(button: Int64, x: Float64, y: Float64): Option<PlatformEvent> {
    match (button) {
        case 1 => Some(PlatformEvent.pointerDown(x, y, button: 0))
        case 2 => Some(PlatformEvent.pointerDown(x, y, button: 1))
        case 3 => Some(PlatformEvent.pointerDown(x, y, button: 2))
        case 4 => Some(PlatformEvent.wheel(x, y, deltaY: 1.0))
        case 5 => Some(PlatformEvent.wheel(x, y, deltaY: -1.0))
        case _ => None
    }
}

@When[os == "Linux" && env == "gnu"]
public func linuxButtonReleasePointer(button: Int64, x: Float64, y: Float64): Option<PlatformEvent> {
    match (button) {
        case 1 => Some(PlatformEvent.pointerUp(x, y, button: 0))
        case 2 => Some(PlatformEvent.pointerUp(x, y, button: 1))
        case 3 => Some(PlatformEvent.pointerUp(x, y, button: 2))
        case _ => None
    }
}

// ---- 指针字段读取辅助 ----

@When[os == "Linux" && env == "gnu"]
func linuxReadI32(ptr: CPointer<Byte>, byteOffset: Int64): Int32 {
    unsafe { CPointer<Int32>(ptr + byteOffset).read() }
}

@When[os == "Linux" && env == "gnu"]
func linuxReadI64(ptr: CPointer<Byte>, byteOffset: Int64): Int64 {
    unsafe { CPointer<Int64>(ptr + byteOffset).read() }
}

@When[os == "Linux" && env == "gnu"]
func linuxReadU64(ptr: CPointer<Byte>, byteOffset: Int64): UInt64 {
    unsafe { CPointer<UInt64>(ptr + byteOffset).read() }
}

@When[os == "Linux" && env == "gnu"]
func linuxWriteI32(ptr: CPointer<Byte>, byteOffset: Int64, value: Int32): Unit {
    unsafe { CPointer<Int32>(ptr + byteOffset).write(value) }
}

@When[os == "Linux" && env == "gnu"]
func linuxReadPtr(ptr: CPointer<Byte>, byteOffset: Int64): CPointer<Byte> {
    unsafe { CPointer<CPointer<Byte>>(ptr + byteOffset).read() }
}

// ---- 驱动实现 ----

@When[os == "Linux" && env == "gnu"]
func createNativePlatformDriver(options: NativeOptions): PlatformDriver {
    NativePlatformDriver(options)
}

@When[os == "Linux" && env == "gnu"]
public class NativePlatformDriver <: PlatformDriver & PlatformClipboard & PlatformAccessibility {
    let accessibilityMem = AccessibilityMemory()
    let options: NativeOptions
    let display: CPointer<Byte>
    let windowId: UIntNative
    let gc: CPointer<Byte>
    let wmProtocolsAtom: UIntNative
    let wmDeleteAtom: UIntNative
    let eventBuf: CPointer<Byte>
    let attrBuf: CPointer<Byte>
    let wakeFds: CPointer<Int32>
    let wakeReadFd: Int32
    let wakeWriteFd: Int32
    let connectionFd: Int32
    let clipboardAtom: UIntNative
    let utf8Atom: UIntNative
    let targetsAtom: UIntNative
    let selPropAtom: UIntNative
    let a11yTreeAtom: UIntNative
    let a11yAnnounceAtom: UIntNative
    let origin: MonoTime = MonoTime.now()
    let lock: Mutex = Mutex()
    let queued = ArrayList<PlatformEvent>()
    var currentMetrics: WindowMetrics
    var image: CPointer<Byte> = CPointer<Byte>()
    var imageData: CPointer<Byte> = CPointer<Byte>()
    var imageWidth: Int64 = 0
    var imageHeight: Int64 = 0
    var disposed: Bool = false
    var clipboardBytes: Option<Array<Byte>> = None
    var ownsClipboard: Bool = false
    var selDone: Bool = false
    var selResult: Option<Array<Byte>> = None
    var nativeNotifyCount: Int64 = 0
    var atspiBridge: Option<AtspiBridge> = None

    public init(options: NativeOptions) {
        this.options = options
        if (options.widthPx <= 0 || options.heightPx <= 0) {
            throw UiException(InvalidArgument, "窗口尺寸必须为正：${options.widthPx}x${options.heightPx}")
        }
        let dpy = unsafe { XOpenDisplay(CPointer<Byte>()) }
        if (dpy.isNull()) {
            throw UiException(InvalidArgument, "XOpenDisplay 失败（DISPLAY 不可用）")
        }
        let screen = unsafe { XDefaultScreen(dpy) }
        let root = unsafe { XRootWindow(dpy, screen) }
        let win = unsafe {
            XCreateSimpleWindow(dpy, root, 0, 0, UInt32(options.widthPx), UInt32(options.heightPx), 0, 0, 0)
        }
        // 掩码：KeyPress/KeyRelease/ButtonPress/ButtonRelease/Enter/Leave/PointerMotion/Exposure/StructureNotify/FocusChange
        let mask: Int64 = 1 | 2 | 4 | 8 | 16 | 32 | 64 | 32768 | 131072 | 2097152
        unsafe {
            XSelectInput(dpy, win, mask)
            let titleBytes = Array<Byte>(options.title.size + 1, repeat: 0)
            let titleUtf8 = options.title.toArray()
            for (i in 0..titleUtf8.size) {
                titleBytes[i] = titleUtf8[i]
            }
            let th = acquireArrayRawData<Byte>(titleBytes)
            XStoreName(dpy, win, th.pointer)
            releaseArrayRawData(th)
        }
        let protocolsName: Array<Byte> = [87u8, 77u8, 95u8, 80u8, 82u8, 79u8, 84u8, 79u8, 67u8, 79u8, 76u8, 83u8, 0u8]
        let deleteName: Array<Byte> = [87u8, 77u8, 95u8, 68u8, 69u8, 76u8, 69u8, 84u8, 69u8, 95u8, 87u8, 73u8, 78u8, 68u8, 79u8, 87u8, 0u8]
        var wmProtocols: UIntNative = 0
        var wmDelete: UIntNative = 0
        unsafe {
            let ph = acquireArrayRawData<Byte>(protocolsName)
            wmProtocols = XInternAtom(dpy, ph.pointer, 0)
            releaseArrayRawData(ph)
            let dh = acquireArrayRawData<Byte>(deleteName)
            wmDelete = XInternAtom(dpy, dh.pointer, 0)
            releaseArrayRawData(dh)
            let protos = [wmDelete]
            let hh = acquireArrayRawData<UIntNative>(protos)
            XSetWMProtocols(dpy, win, hh.pointer, 1)
            releaseArrayRawData(hh)
            XMapWindow(dpy, win)
            XFlush(dpy)
        }
        let gc = unsafe { XCreateGC(dpy, win, 0, CPointer<Byte>()) }
        let evBuf = LibC.malloc<Byte>(count: LINUX_EVENT_SIZE)
        let atBuf = LibC.malloc<Byte>(count: LINUX_ATTR_SIZE)
        if (evBuf.isNull() || atBuf.isNull()) {
            throw UiException(InvalidArgument, "X11 事件缓冲分配失败")
        }
        if (unsafe { XGetWindowAttributes(dpy, win, atBuf) } == 0) {
            throw UiException(InvalidArgument, "XGetWindowAttributes 失败")
        }
        let wf = LibC.malloc<Int32>(count: 2)
        if (wf.isNull() || unsafe { pipe(wf) } != 0) {
            throw UiException(InvalidArgument, "唤醒管道创建失败")
        }
        let wakeRead = unsafe { wf.read(0) }
        let wakeWrite = unsafe { wf.read(1) }
        // 唤醒管道读端/写端设为非阻塞，避免 drainWakePipe 阻塞或管道满时写阻塞
        unsafe {
            let flRead = fcntl(wakeRead, 3, 0)
            fcntl(wakeRead, 4, flRead | 2048)
            let flWrite = fcntl(wakeWrite, 3, 0)
            fcntl(wakeWrite, 4, flWrite | 2048)
        }
        let connFd = unsafe { XConnectionNumber(dpy) }
        let clipAtom = linuxInternAtom(dpy, "CLIPBOARD")
        let utf8Atom = linuxInternAtom(dpy, "UTF8_STRING")
        let targetsAtom = linuxInternAtom(dpy, "TARGETS")
        let selPropAtom = linuxInternAtom(dpy, "FOUNTAIN_SELECTION")
        this.clipboardAtom = clipAtom
        this.utf8Atom = utf8Atom
        this.targetsAtom = targetsAtom
        this.selPropAtom = selPropAtom
        this.a11yTreeAtom = linuxInternAtom(dpy, "_FOUNTAIN_A11Y_TREE")
        this.a11yAnnounceAtom = linuxInternAtom(dpy, "_FOUNTAIN_A11Y_ANNOUNCE")
        this.display = dpy
        this.windowId = win
        this.gc = gc
        this.wmProtocolsAtom = wmProtocols
        this.wmDeleteAtom = wmDelete
        this.eventBuf = evBuf
        this.attrBuf = atBuf
        this.wakeFds = wf
        this.wakeReadFd = wakeRead
        this.wakeWriteFd = wakeWrite
        this.connectionFd = connFd
        this.currentMetrics = WindowMetrics(widthPx: options.widthPx, heightPx: options.heightPx)
        // 深色标题栏：请求 GTK 风格窗口装饰为 dark（支持 _GTK_THEME_VARIANT 的窗口管理器生效）
        if (options.darkTitleBar) {
            let variantAtom = linuxInternAtom(dpy, "_GTK_THEME_VARIANT")
            let variantVal = "dark".toArray()
            unsafe {
                let vh = acquireArrayRawData<Byte>(variantVal)
                XChangeProperty(dpy, win, variantAtom, utf8Atom, 8, 0, vh.pointer, Int32(variantVal.size))
                releaseArrayRawData(vh)
                XFlush(dpy)
            }
        }
        // 尽力连接 AT-SPI D-Bus 桥（无会话总线/无障碍总线时保持 X11 属性桥）
        if (AtspiBridge.isSupported()) {
            let bridge = AtspiBridge()
            if (bridge.connect()) {
                this.atspiBridge = Some(bridge)
            } else {
                bridge.close()
            }
        }
    }

    /** 返回已连接的 AT-SPI 桥（未连接为 None），用于诊断与协议级测试。 */
    public func atspiBridgeHandle(): Option<AtspiBridge> {
        this.atspiBridge
    }

    func pumpAtspi(timeoutMs: Int64): Unit {
        match (this.atspiBridge) {
            case Some(b) => if (b.isConnected()) { let _ = b.pump(timeoutMs) }
            case None => ()
        }
    }

    public static func isAvailable(): Bool {
        let dpy = unsafe { XOpenDisplay(CPointer<Byte>()) }
        if (dpy.isNull()) {
            false
        } else {
            unsafe { XCloseDisplay(dpy) }
            true
        }
    }

    func setX11TextProperty(atom: UIntNative, text: String): Unit {
        if (this.disposed) { return }
        let bytes = text.toArray()
        unsafe {
            let h = acquireArrayRawData<Byte>(bytes)
            if (bytes.size == 0) {
                let empty = Array<Byte>(1, repeat: 0)
                let eh = acquireArrayRawData<Byte>(empty)
                XChangeProperty(this.display, this.windowId, atom, this.utf8Atom, 8, 0, eh.pointer, 0)
                releaseArrayRawData(eh)
            } else {
                XChangeProperty(this.display, this.windowId, atom, this.utf8Atom, 8, 0, h.pointer, Int32(bytes.size))
            }
            releaseArrayRawData(h)
            XFlush(this.display)
        }
        this.nativeNotifyCount += 1
    }

    public func updateSemantics(nodes: Array<SemanticsNode>): Unit {
        this.accessibilityMem.updateSemantics(nodes)
        this.accessibilityMem.recordNativeUpdate()
        match (this.atspiBridge) {
            case Some(b) => b.updateSemantics(nodes)
            case None => ()
        }
        let sb = StringBuilder()
        for (n in nodes) {
            sb.append(n.id)
            sb.append("|")
            sb.append(n.role)
            sb.append("|")
            sb.append(n.label)
            sb.append("|")
            sb.append(n.value)
            sb.append("|")
            sb.append(if (n.enabled) { "1" } else { "0" })
            sb.append("|")
            sb.append(if (n.focused) { "1" } else { "0" })
            sb.append("|")
            sb.append("${n.bounds.x},${n.bounds.y},${n.bounds.width},${n.bounds.height}")
            sb.append("\n")
        }
        this.setX11TextProperty(this.a11yTreeAtom, sb.toString())
    }

    public func announce(text: String): Unit {
        this.accessibilityMem.announce(text)
        this.accessibilityMem.recordNativeAnnounce()
        this.setX11TextProperty(this.a11yAnnounceAtom, text)
        match (this.atspiBridge) {
            case Some(b) => b.announce(text)
            case None => ()
        }
    }

    public func supportsNativeAnnounce(): Bool {
        true
    }

    public func nativeNotifyCountValue(): Int64 {
        this.nativeNotifyCount
    }

    public func readA11yProperty(atomName: String): String {
        let atom = linuxInternAtom(this.display, atomName)
        let actualType = LibC.malloc<UIntNative>(count: 1)
        let actualFormat = LibC.malloc<Int32>(count: 1)
        let nitems = LibC.malloc<UIntNative>(count: 1)
        let bytesAfter = LibC.malloc<UIntNative>(count: 1)
        let propOut = LibC.malloc<CPointer<Byte>>(count: 1)
        var result = ""
        unsafe {
            let rc = XGetWindowProperty(this.display, this.windowId, atom, 0, IntNative(262144), 0, 0,
                actualType, actualFormat, nitems, bytesAfter, propOut)
            if (rc == 0 && nitems.read() > 0 && !propOut.read().isNull()) {
                let data = propOut.read()
                let n = Int64(nitems.read())
                let out = Array<Byte>(n, repeat: 0)
                for (i in 0..n) {
                    out[i] = CPointer<Byte>(data + i).read()
                }
                result = String.fromUtf8(out)
                let _ = XFree(data)
            }
            LibC.free<UIntNative>(actualType)
            LibC.free<Int32>(actualFormat)
            LibC.free<UIntNative>(nitems)
            LibC.free<UIntNative>(bytesAfter)
            LibC.free<CPointer<Byte>>(propOut)
        }
        result
    }

    public func accessibilityMemory(): AccessibilityMemory {
        this.accessibilityMem
    }

    public func describe(): PlatformInfo {
        PlatformInfo(name: "linux", supportsClipboard: true)
    }

    // ---- X11 CLIPBOARD 选择协议：UTF8_STRING/TARGETS，SelectionRequest/Notify/Clear ----

    public func readBytes(): Option<Array<Byte>> {
        if (this.disposed) { return None }
        this.drainXEvents()
        if (this.ownsClipboard) {
            match (this.clipboardBytes) {
                case Some(b) => return Some(b.clone())
                case None => ()
            }
        }
        this.selDone = false
        this.selResult = None
        unsafe {
            XConvertSelection(this.display, this.clipboardAtom, this.utf8Atom, this.selPropAtom, this.windowId, 0)
            XFlush(this.display)
        }
        let deadline = this.nowMs() + 300
        while (!this.selDone && this.nowMs() < deadline) {
            this.drainXEvents()
            if (this.selDone) { break }
            var p1 = LinuxPollFd()
            p1.fd = this.connectionFd
            p1.events = LINUX_POLLIN
            let pfds = [p1]
            unsafe {
                let h = acquireArrayRawData<LinuxPollFd>(pfds)
                let _ = poll(h.pointer, 1, 5)
                releaseArrayRawData(h)
            }
        }
        this.drainXEvents()
        if (this.selDone) {
            let res = this.selResult
            this.selDone = false
            this.selResult = None
            return res
        }
        None
    }

    public func writeBytes(bytes: Array<Byte>): Bool {
        if (this.disposed) { return false }
        this.clipboardBytes = Some(bytes.clone())
        this.ownsClipboard = true
        unsafe {
            XSetSelectionOwner(this.display, this.clipboardAtom, this.windowId, 0)
            XFlush(this.display)
        }
        true
    }

    func respondSelectionRequest(): Unit {
        let requestor = UIntNative(linuxReadU64(this.eventBuf, LINUX_SELREQ_REQUESTOR))
        let selection = UIntNative(linuxReadU64(this.eventBuf, LINUX_SELREQ_SELECTION))
        let target = UIntNative(linuxReadU64(this.eventBuf, LINUX_SELREQ_TARGET))
        var property = UIntNative(linuxReadU64(this.eventBuf, LINUX_SELREQ_PROPERTY))
        let time = UIntNative(linuxReadU64(this.eventBuf, LINUX_SELREQ_TIME))
        if (property == UIntNative(0)) { property = target }
        var served = false
        if (selection == this.clipboardAtom) {
            if (target == this.targetsAtom) {
                let data = LibC.malloc<Byte>(count: 8)
                if (!data.isNull()) {
                    unsafe { for (i in 0..8) { data.write(i, 0) } }
                    unsafe { CPointer<UInt64>(data).write(UInt64(this.utf8Atom)) }
                    unsafe {
                        let _ = XChangeProperty(this.display, requestor, property, this.targetsAtom, 32, 0, data, 1)
                        XFree(data)
                    }
                    served = true
                }
            } else if (target == this.utf8Atom || UInt64(target) == 31u64) {
                match (this.clipboardBytes) {
                    case Some(b) =>
                        unsafe {
                            let h = acquireArrayRawData<Byte>(b)
                            let _ = XChangeProperty(this.display, requestor, property, this.utf8Atom, 8, 0,
                                h.pointer, Int32(b.size))
                            releaseArrayRawData(h)
                        }
                        served = true
                    case None => ()
                }
            }
        }
        if (!served) { property = UIntNative(0) }
        this.sendSelectionNotify(requestor, selection, target, property, time)
    }

    func sendSelectionNotify(requestor: UIntNative, selection: UIntNative, target: UIntNative,
        property: UIntNative, time: UIntNative): Unit {
        let ev = LibC.malloc<Byte>(count: LINUX_EVENT_FULL_SIZE)
        if (ev.isNull()) { return }
        unsafe { for (i in 0..LINUX_EVENT_FULL_SIZE) { ev.write(i, 0) } }
        linuxWriteI32(ev, 0, LINUX_EV_SELECTION_NOTIFY)
        linuxWriteI32(ev, 16, 1)
        unsafe {
            CPointer<CPointer<Byte>>(ev + 24).write(this.display)
            CPointer<UInt64>(ev + 32).write(UInt64(requestor))
            CPointer<UInt64>(ev + 40).write(UInt64(selection))
            CPointer<UInt64>(ev + 48).write(UInt64(target))
            CPointer<UInt64>(ev + 56).write(UInt64(property))
            CPointer<UInt64>(ev + 64).write(UInt64(time))
            let _ = XSendEvent(this.display, requestor, 0, 0, ev)
            XFlush(this.display)
            LibC.free<Byte>(ev)
        }
    }

    func readSelectionProperty(property: UIntNative): Option<Array<Byte>> {
        let tBuf = LibC.malloc<UIntNative>(count: 1)
        let fBuf = LibC.malloc<Int32>(count: 1)
        let nBuf = LibC.malloc<UIntNative>(count: 1)
        let bBuf = LibC.malloc<UIntNative>(count: 1)
        let pBuf = LibC.malloc<CPointer<Byte>>(count: 1)
        if (tBuf.isNull() || fBuf.isNull() || nBuf.isNull() || bBuf.isNull() || pBuf.isNull()) {
            return None
        }
        let rc = unsafe {
            XGetWindowProperty(this.display, this.windowId, property, 0, IntNative(262144), 1, 0,
                tBuf, fBuf, nBuf, bBuf, pBuf)
        }
        var result: Option<Array<Byte>> = None
        if (rc == 0) {
            let format = unsafe { CPointer<Int32>(fBuf).read() }
            let nitems = unsafe { CPointer<UIntNative>(nBuf).read() }
            let data = unsafe { CPointer<CPointer<Byte>>(pBuf).read() }
            if (!data.isNull() && format == 8 && nitems > 0) {
                let n = Int64(nitems)
                let out = Array<Byte>(n, repeat: 0u8)
                for (i in 0..n) { out[i] = unsafe { data.read(i) } }
                result = Some(out)
            }
            if (!data.isNull()) { unsafe { XFree(data) } }
        }
        unsafe {
            let _ = XDeleteProperty(this.display, this.windowId, property)
            LibC.free<UIntNative>(tBuf)
            LibC.free<Int32>(fBuf)
            LibC.free<UIntNative>(nBuf)
            LibC.free<UIntNative>(bBuf)
            LibC.free<CPointer<Byte>>(pBuf)
        }
        result
    }

    public func initialMetrics(): WindowMetrics {
        this.currentMetrics
    }

    public func metrics(): WindowMetrics {
        this.currentMetrics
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

    public func pollEvents(timeoutMs: Int64): Array<PlatformEvent> {
        if (this.disposed) {
            return []
        }
        this.pumpAtspi(0)
        this.drainXEvents()
        var out = this.drainQueue()
        if (out.size > 0 || timeoutMs <= 0) {
            return out
        }
        var p1 = LinuxPollFd()
        p1.fd = this.connectionFd
        p1.events = LINUX_POLLIN
        var p2 = LinuxPollFd()
        p2.fd = this.wakeReadFd
        p2.events = LINUX_POLLIN
        let pfds = [p1, p2]
        let tout = if (timeoutMs > Int64(Int32.Max)) {
            Int32.Max
        } else {
            Int32(timeoutMs)
        }
        let rc = unsafe {
            let h = acquireArrayRawData<LinuxPollFd>(pfds)
            let r = poll(h.pointer, 2, tout)
            releaseArrayRawData(h)
            r
        }
        if (rc > 0) {
            this.drainWakePipe()
            this.drainXEvents()
        }
        out = this.drainQueue()
        out
    }

    func drainWakePipe(): Unit {
        if (this.wakeReadFd >= 0) {
            unsafe {
                let buf = Array<UInt8>(64, repeat: 0)
                let h = acquireArrayRawData<UInt8>(buf)
                while (read(this.wakeReadFd, h.pointer, 64) > 0) {}
                releaseArrayRawData(h)
            }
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

    func pushQueue(ev: PlatformEvent): Unit {
        synchronized(this.lock) {
            this.queued.add(ev)
        }
    }

    func drainXEvents(): Unit {
        while (unsafe { XPending(this.display) } > 0) {
            if (unsafe { XNextEvent(this.display, this.eventBuf) } != 0) {
                break
            }
            this.decodeEvent()
        }
    }

    func decodeEvent(): Unit {
        let evType = linuxReadI32(this.eventBuf, LINUX_OFF_TYPE)
        let x = Float64(linuxReadI32(this.eventBuf, LINUX_OFF_X))
        let y = Float64(linuxReadI32(this.eventBuf, LINUX_OFF_Y))
        let state = Int64(linuxReadI32(this.eventBuf, LINUX_OFF_STATE))
        if (evType == LINUX_EV_MOTION) {
            this.pushQueue(PlatformEvent.pointerMove(x, y))
        } else if (evType == LINUX_EV_BUTTONPRESS) {
            let button = Int64(linuxReadI32(this.eventBuf, LINUX_OFF_BUTTON))
            match (linuxButtonPointer(button, x, y)) {
                case Some(ev) => this.pushQueue(ev)
                case None => ()
            }
        } else if (evType == LINUX_EV_BUTTONRELEASE) {
            let button = Int64(linuxReadI32(this.eventBuf, LINUX_OFF_BUTTON))
            match (linuxButtonReleasePointer(button, x, y)) {
                case Some(ev) => this.pushQueue(ev)
                case None => ()
            }
        } else if (evType == LINUX_EV_ENTER) {
            this.pushQueue(PlatformEvent.pointerMove(x, y))
        } else if (evType == LINUX_EV_LEAVE) {
            this.pushQueue(PlatformEvent.pointerLeave())
        } else if (evType == LINUX_EV_KEYPRESS) {
            this.emitKey(true, state)
        } else if (evType == LINUX_EV_KEYRELEASE) {
            this.emitKey(false, state)
        } else if (evType == LINUX_EV_CONFIGURE) {
            let w = Int64(linuxReadI32(this.eventBuf, LINUX_OFF_WIDTH))
            let h = Int64(linuxReadI32(this.eventBuf, LINUX_OFF_HEIGHT))
            if (w > 0 && h > 0 && (w != this.currentMetrics.widthPx || h != this.currentMetrics.heightPx)) {
                this.currentMetrics = this.currentMetrics.withSize(w, h)
                this.pushQueue(PlatformEvent.metricsChanged())
            }
        } else if (evType == LINUX_EV_EXPOSE) {
            this.pushQueue(PlatformEvent.redrawRequested())
        } else if (evType == LINUX_EV_FOCUSIN) {
            this.pushQueue(PlatformEvent.focusChanged(true))
        } else if (evType == LINUX_EV_FOCUSOUT) {
            this.pushQueue(PlatformEvent.focusChanged(false))
        } else if (evType == LINUX_EV_CLIENTMESSAGE) {
            let msgType = linuxReadU64(this.eventBuf, LINUX_OFF_CLIENT_TYPE)
            let data0 = linuxReadI64(this.eventBuf, LINUX_OFF_CLIENT_DATA0)
            if (msgType == UInt64(this.wmProtocolsAtom) && UInt64(data0) == UInt64(this.wmDeleteAtom)) {
                this.pushQueue(PlatformEvent.closeRequested())
            }
        } else if (evType == LINUX_EV_DESTROY) {
            this.pushQueue(PlatformEvent.closeRequested())
        } else if (evType == LINUX_EV_SELECTION_CLEAR) {
            let sel = UIntNative(linuxReadU64(this.eventBuf, LINUX_SELCLEAR_SELECTION))
            if (sel == this.clipboardAtom) {
                this.ownsClipboard = false
                this.clipboardBytes = None
            }
        } else if (evType == LINUX_EV_SELECTION_REQUEST) {
            this.respondSelectionRequest()
        } else if (evType == LINUX_EV_SELECTION_NOTIFY) {
            this.selDone = true
            let property = UIntNative(linuxReadU64(this.eventBuf, LINUX_SELNOTIFY_PROPERTY))
            if (property == UIntNative(0)) {
                this.selResult = None
            } else {
                this.selResult = this.readSelectionProperty(property)
            }
        }
    }

    func emitKey(down: Bool, state: Int64): Unit {
        let keycode = UInt32(linuxReadI32(this.eventBuf, LINUX_OFF_BUTTON))
        let keysym = unsafe { XKeycodeToKeysym(this.display, keycode, 0) }
        let key = linuxKeyName(keysym)
        let mods = linuxModifiers(state)
        if (down) {
            let text = if (key.size == 1 && key != " ") {
                key
            } else if (key == "Space") {
                " "
            } else {
                ""
            }
            this.pushQueue(PlatformEvent.keyDown(key, text: text, shift: mods.shift, ctrl: mods.ctrl,
                alt: mods.alt, meta: mods.meta))
        } else {
            this.pushQueue(PlatformEvent.keyUp(key, shift: mods.shift, ctrl: mods.ctrl, alt: mods.alt,
                meta: mods.meta))
        }
    }

    /** 测试用：向内部队列注入平台事件，模拟真实 X11 输入。 */
    public func injectPlatformEvent(event: PlatformEvent): Unit {
        this.pushQueue(event)
    }

    func ensureImage(width: Int64, height: Int64): Bool {
        if (!this.image.isNull() && this.imageWidth == width && this.imageHeight == height) {
            return true
        }
        if (!this.image.isNull()) {
            unsafe { XDestroyImage(this.image) }
            this.image = CPointer<Byte>()
            this.imageData = CPointer<Byte>()
        }
        let pixelBytes = width * height * 4
        let data = LibC.malloc<Byte>(count: pixelBytes)
        if (data.isNull()) {
            return false
        }
        let visual = linuxReadPtr(this.attrBuf, LINUX_OFF_ATTR_VISUAL)
        let depth = UInt32(linuxReadI32(this.attrBuf, LINUX_OFF_ATTR_DEPTH))
        let img = unsafe {
            XCreateImage(this.display, visual, depth, 2, 0, data, UInt32(width), UInt32(height), 32, Int32(width * 4))
        }
        if (img.isNull()) {
            unsafe { LibC.free<Byte>(data) }
            return false
        }
        this.image = img
        this.imageData = data
        this.imageWidth = width
        this.imageHeight = height
        true
    }

    public func present(frame: PresentFrame): Unit {
        if (this.disposed) {
            return
        }
        let w = frame.widthPx
        let h = frame.heightPx
        if (w <= 0 || h <= 0) {
            return
        }
        if (!this.ensureImage(w, h)) {
            return
        }
        let pixels = frame.bitmap.pixels
        let pixelCount = w * h
        let buf = this.imageData
        let count = if (Int64(pixels.size) / 4 < pixelCount) { Int64(pixels.size) / 4 } else { pixelCount }
        unsafe {
            for (i in 0..count) {
                let r = pixels[Int64(i * 4)]
                let g = pixels[Int64(i * 4 + 1)]
                let b = pixels[Int64(i * 4 + 2)]
                let di = Int64(i * 4)
                buf.write(di, b)
                buf.write(di + 1, g)
                buf.write(di + 2, r)
                buf.write(di + 3, 0)
            }
            XPutImage(this.display, this.windowId, this.gc, this.image, 0, 0, 0, 0, UInt32(w), UInt32(h))
            XFlush(this.display)
        }
    }

    public func wakeup(): Unit {
        if (this.disposed) {
            return
        }
        unsafe {
            let b = Array<UInt8>(1, repeat: 1)
            let h = acquireArrayRawData<UInt8>(b)
            write(this.wakeWriteFd, h.pointer, 1)
            releaseArrayRawData(h)
        }
    }

    public func nowMs(): Int64 {
        (MonoTime.now() - this.origin).toNanoseconds() / 1_000_000
    }

    public func dispose(): Unit {
        if (this.disposed) {
            return
        }
        this.disposed = true
        match (this.atspiBridge) {
            case Some(b) =>
                b.close()
                this.atspiBridge = None
            case None => ()
        }
        if (!this.image.isNull()) {
            unsafe { XDestroyImage(this.image) }
            this.image = CPointer<Byte>()
            this.imageData = CPointer<Byte>()
        }
        if (!this.gc.isNull()) {
            unsafe { XFreeGC(this.display, this.gc) }
        }
        unsafe {
            XDestroyWindow(this.display, this.windowId)
            XCloseDisplay(this.display)
            if (!this.eventBuf.isNull()) {
                LibC.free<Byte>(this.eventBuf)
            }
            if (!this.attrBuf.isNull()) {
                LibC.free<Byte>(this.attrBuf)
            }
            if (!this.wakeFds.isNull()) {
                close(this.wakeReadFd)
                close(this.wakeWriteFd)
                LibC.free<Int32>(this.wakeFds)
            }
        }
    }
}
