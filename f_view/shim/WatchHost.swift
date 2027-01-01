// f_view watchOS 薄桥：WatchKit/SwiftUI 图像呈现、手势与 Digital Crown 事件队列与度量。
// 目标机 Xcode（arm64-apple-watchos 独立 SDK）编译；只做宿主桥，不含布局/归一化逻辑。
import Foundation
#if canImport(WatchKit)
import WatchKit
#endif
#if canImport(SwiftUI)
import SwiftUI
#endif

public struct FvWatchEvent {
    public var kind: Int64 = 0
    public var x: Double = 0
    public var y: Double = 0
    public var dx: Double = 0
    public var dy: Double = 0
    public var w: Double = 0
    public var h: Double = 0
    public var dpr: Double = 1
    public var code: Int64 = 0
    public var button: Int32 = 0
    public var shift: Int32 = 0
    public var ctrl: Int32 = 0
    public var alt: Int32 = 0
    public var meta: Int32 = 0
    public var focused: Int32 = 0
}

final class FWatchHostBox {
    var events: [FvWatchEvent] = []
    var width: Double = 176
    var height: Double = 220
    var dpr: Double = 2.0
    var fontScale: Double = 1.0
    var lastRGBA: [UInt8] = []
    var lastWidth: Int = 0
    var lastHeight: Int = 0
    var crownTotal: Double = 0
}

private func hostBox(_ ptr: UnsafeMutableRawPointer?) -> FWatchHostBox? {
    guard let ptr = ptr else { return nil }
    return Unmanaged<FWatchHostBox>.fromOpaque(ptr).takeUnretainedValue()
}

@_cdecl("fv_watch_create")
public func fv_watch_create(_ title: UnsafePointer<CChar>?, _ width: Int32, _ height: Int32) -> UnsafeMutableRawPointer? {
    let box = FWatchHostBox()
    if width > 0 { box.width = Double(width) }
    if height > 0 { box.height = Double(height) }
    return Unmanaged.passRetained(box).toOpaque()
}

@_cdecl("fv_watch_destroy")
public func fv_watch_destroy(_ handle: UnsafeMutableRawPointer?) {
    guard let h = handle else { return }
    Unmanaged<FWatchHostBox>.fromOpaque(h).release()
}

@_cdecl("fv_watch_present")
public func fv_watch_present(_ handle: UnsafeMutableRawPointer?, _ rgba: UnsafePointer<UInt8>?, _ width: Int32, _ height: Int32) {
    guard let box = hostBox(handle), let rgba = rgba, width > 0, height > 0 else { return }
    let n = Int(width) * Int(height) * 4
    box.lastRGBA = Array(UnsafeBufferPointer(start: rgba, count: n))
    box.lastWidth = Int(width)
    box.lastHeight = Int(height)
    // 宿主可在主线程读取 box.lastRGBA 并转换为 CGImage / WKInterfaceImage / SwiftUI Image 显示
}

@_cdecl("fv_watch_metrics")
public func fv_watch_metrics(_ handle: UnsafeMutableRawPointer?, _ out: UnsafeMutablePointer<Double>?) {
    guard let out = out else { return }
    let box = hostBox(handle)
    let w = box?.width ?? 176
    let h = box?.height ?? 220
    let dpr = box?.dpr ?? 2.0
    let fs = box?.fontScale ?? 1.0
    out[0] = w; out[1] = h; out[2] = dpr
    out[3] = 0; out[4] = 0; out[5] = 0; out[6] = 0; out[7] = fs
}

@_cdecl("fv_watch_wakeup")
public func fv_watch_wakeup(_ handle: UnsafeMutableRawPointer?) {}

@_cdecl("fv_watch_poll_event")
public func fv_watch_poll_event(_ handle: UnsafeMutableRawPointer?, _ out: UnsafeMutablePointer<FvWatchEvent>?) -> Int32 {
    guard let box = hostBox(handle), let out = out, !box.events.isEmpty else { return 0 }
    out.pointee = box.events.removeFirst()
    return 1
}

@_cdecl("fv_watch_push_crown")
public func fv_watch_push_crown(_ handle: UnsafeMutableRawPointer?, _ delta: Double) {
    guard let box = hostBox(handle) else { return }
    box.crownTotal += delta
    var ev = FvWatchEvent()
    ev.kind = 5 // Wheel
    ev.dx = 0; ev.dy = delta
    box.events.append(ev)
}

@_cdecl("fv_watch_push_tap")
public func fv_watch_push_tap(_ handle: UnsafeMutableRawPointer?, _ x: Double, _ y: Double) {
    guard let box = hostBox(handle) else { return }
    var down = FvWatchEvent(); down.kind = 2; down.x = x; down.y = y
    var up = FvWatchEvent(); up.kind = 3; up.x = x; up.y = y
    box.events.append(down)
    box.events.append(up)
}

@_cdecl("fv_watch_push_close")
public func fv_watch_push_close(_ handle: UnsafeMutableRawPointer?) {
    guard let box = hostBox(handle) else { return }
    var ev = FvWatchEvent(); ev.kind = 10
    box.events.append(ev)
}

@_cdecl("fv_watch_is_available")
public func fv_watch_is_available() -> Int32 {
    #if os(watchOS)
    return 1
    #else
    return 0
    #endif
}

// 无障碍桥：watchOS 以内存记录对齐（由 Cangjie 侧维持语义快照，系统播报由宿主扩展）。
@_cdecl("fv_watch_a11y_update")
public func fv_watch_a11y_update(_ handle: UnsafeMutableRawPointer?, _ tree: UnsafePointer<CChar>?) {
    _ = handle; _ = tree
}

@_cdecl("fv_watch_a11y_announce")
public func fv_watch_a11y_announce(_ handle: UnsafeMutableRawPointer?, _ text: UnsafePointer<CChar>?) {
    _ = handle; _ = text
}
