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
package fountain::f_gui_showcase_android

import std.sync.Mutex
import fountain::f_gui_showcase.{ShowcaseModel, buildShowcase}
import fountain::f_ui.theme.Theme
import fountain::f_view.{EmbeddedFont, NativeOptions, NativePlatformDriver}
import fountain::f_view_core.session.{SessionOptions, ViewSession}

// ---- libandroid / liblog FFI ----

foreign func ANativeActivity_finish(activity: CPointer<Byte>): Unit
foreign func ANativeWindow_acquire(window: CPointer<Byte>): Unit
foreign func ANativeWindow_release(window: CPointer<Byte>): Unit
foreign func ANativeWindow_getWidth(window: CPointer<Byte>): Int32
foreign func ANativeWindow_getHeight(window: CPointer<Byte>): Int32
foreign func AInputQueue_hasEvents(queue: CPointer<Byte>): Int32
foreign func AInputQueue_getEvent(queue: CPointer<Byte>, outEvent: CPointer<CPointer<Byte>>): Int32
foreign func AInputQueue_finishEvent(queue: CPointer<Byte>, event: CPointer<Byte>, handled: Int32): Unit
foreign func AInputEvent_getType(event: CPointer<Byte>): Int32
foreign func AKeyEvent_getAction(event: CPointer<Byte>): Int32
foreign func AKeyEvent_getKeyCode(event: CPointer<Byte>): Int32
foreign func AKeyEvent_getMetaState(event: CPointer<Byte>): Int32
foreign func AMotionEvent_getAction(event: CPointer<Byte>): Int32
foreign func AMotionEvent_getX(event: CPointer<Byte>, pointerIndex: UIntNative): Float32
foreign func AMotionEvent_getY(event: CPointer<Byte>, pointerIndex: UIntNative): Float32
foreign func AAssetManager_open(mgr: CPointer<Byte>, filename: CPointer<Byte>, mode: Int32): CPointer<Byte>
foreign func AAsset_getLength(asset: CPointer<Byte>): Int64
foreign func AAsset_read(asset: CPointer<Byte>, buf: CPointer<Byte>, count: UIntNative): Int32
foreign func AAsset_close(asset: CPointer<Byte>): Unit
foreign func AConfiguration_new(): CPointer<Byte>
foreign func AConfiguration_fromAssetManager(out: CPointer<Byte>, am: CPointer<Byte>): Unit
foreign func AConfiguration_getDensity(config: CPointer<Byte>): Int32
foreign func AConfiguration_delete(config: CPointer<Byte>): Unit
foreign func __android_log_write(prio: Int32, tag: CPointer<Byte>, text: CPointer<Byte>): Int32

// ---- NDK 结构（与 android/native_activity.h 一致） ----

@C
struct AndroidActivity {
    var callbacks: CPointer<Byte> = CPointer<Byte>()
    var vm: CPointer<Byte> = CPointer<Byte>()
    var env: CPointer<Byte> = CPointer<Byte>()
    var clazz: CPointer<Byte> = CPointer<Byte>()
    var internalDataPath: CPointer<Byte> = CPointer<Byte>()
    var externalDataPath: CPointer<Byte> = CPointer<Byte>()
    var sdkVersion: Int32 = 0
    var instance: CPointer<Byte> = CPointer<Byte>()
    var assetManager: CPointer<Byte> = CPointer<Byte>()
    var obbPath: CPointer<Byte> = CPointer<Byte>()

    init() {}
}

@C
struct AndroidActivityCallbacks {
    var onStart: CFunc<(CPointer<Byte>) -> Unit> = CFunc<(CPointer<Byte>) -> Unit>(CPointer<Unit>())
    var onResume: CFunc<(CPointer<Byte>) -> Unit> = CFunc<(CPointer<Byte>) -> Unit>(CPointer<Unit>())
    var onSaveInstanceState: CFunc<(CPointer<Byte>, CPointer<UIntNative>) -> CPointer<Byte>> =
        CFunc<(CPointer<Byte>, CPointer<UIntNative>) -> CPointer<Byte>>(CPointer<Unit>())
    var onPause: CFunc<(CPointer<Byte>) -> Unit> = CFunc<(CPointer<Byte>) -> Unit>(CPointer<Unit>())
    var onStop: CFunc<(CPointer<Byte>) -> Unit> = CFunc<(CPointer<Byte>) -> Unit>(CPointer<Unit>())
    var onDestroy: CFunc<(CPointer<Byte>) -> Unit> = CFunc<(CPointer<Byte>) -> Unit>(CPointer<Unit>())
    var onWindowFocusChanged: CFunc<(CPointer<Byte>, Int32) -> Unit> =
        CFunc<(CPointer<Byte>, Int32) -> Unit>(CPointer<Unit>())
    var onNativeWindowCreated: CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit> =
        CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit>(CPointer<Unit>())
    var onNativeWindowResized: CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit> =
        CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit>(CPointer<Unit>())
    var onNativeWindowRedrawNeeded: CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit> =
        CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit>(CPointer<Unit>())
    var onNativeWindowDestroyed: CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit> =
        CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit>(CPointer<Unit>())
    var onInputQueueCreated: CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit> =
        CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit>(CPointer<Unit>())
    var onInputQueueDestroyed: CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit> =
        CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit>(CPointer<Unit>())
    var onContentRectChanged: CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit> =
        CFunc<(CPointer<Byte>, CPointer<Byte>) -> Unit>(CPointer<Unit>())
    var onConfigurationChanged: CFunc<(CPointer<Byte>) -> Unit> = CFunc<(CPointer<Byte>) -> Unit>(CPointer<Unit>())
    var onLowMemory: CFunc<(CPointer<Byte>) -> Unit> = CFunc<(CPointer<Byte>) -> Unit>(CPointer<Unit>())

    init() {}
}

// ---- 全局状态 ----

class ShowcaseAndroidState {
    var activity: CPointer<Byte> = CPointer<Byte>()
    var assetManager: CPointer<Byte> = CPointer<Byte>()
    let inputLock = Mutex()
    var inputQueue: CPointer<Byte> = CPointer<Byte>()
    var fontBytes: Array<Byte> = []
    var session: Option<ViewSession> = None
    var driver: Option<NativePlatformDriver> = None
    var runner: Option<Future<Unit>> = None
    var vpW: Float64 = 1040.0
    var vpH: Float64 = 760.0
}

var gShowcaseAndroid: ?ShowcaseAndroidState = None

// ---- 资源与几何辅助 ----

func asciiCString(text: String): Array<Byte> {
    let out = Array<Byte>(text.size + 1, repeat: 0)
    for (i in 0..text.size) {
        out[i] = text[i]
    }
    out
}

/** 输出一条 INFO 日志到 logcat（tag: FountainShowcase）。 */
func alog(text: String): Unit {
    let tb = asciiCString(text)
    let tag = asciiCString("FountainShowcase")
    unsafe {
        let th = acquireArrayRawData<Byte>(tb)
        let gh = acquireArrayRawData<Byte>(tag)
        let _ = __android_log_write(4, gh.pointer, th.pointer)
        releaseArrayRawData(th)
        releaseArrayRawData(gh)
    }
}

func loadAssetBytes(mgr: CPointer<Byte>, name: String): Option<Array<Byte>> {
    if (mgr.isNull()) { return None }
    let nameBytes = asciiCString(name)
    let asset = unsafe {
        let nh = acquireArrayRawData<Byte>(nameBytes)
        let a = AAssetManager_open(mgr, nh.pointer, 3) // AASSET_MODE_BUFFER
        releaseArrayRawData(nh)
        a
    }
    if (asset.isNull()) { return None }
    let len = unsafe { AAsset_getLength(asset) }
    if (len <= 0) {
        unsafe { AAsset_close(asset) }
        return None
    }
    let out = Array<Byte>(Int64(len), repeat: 0)
    let n = unsafe {
        let oh = acquireArrayRawData<Byte>(out)
        let r = AAsset_read(asset, oh.pointer, UIntNative(Int64(len)))
        releaseArrayRawData(oh)
        r
    }
    unsafe { AAsset_close(asset) }
    if (n < 0) { return None }
    Some(out)
}

/** 屏幕密度（dpi / 160）；未知时按 2.0 处理。 */
func androidDensityDpr(assetManager: CPointer<Byte>): Float64 {
    let cfg = unsafe { AConfiguration_new() }
    if (cfg.isNull()) { return 2.0 }
    unsafe { AConfiguration_fromAssetManager(cfg, assetManager) }
    let dpi = unsafe { AConfiguration_getDensity(cfg) }
    unsafe { AConfiguration_delete(cfg) }
    if (dpi <= 0) { return 2.0 }
    Float64(dpi) / 160.0
}

/** 计算有效 DPR：保留设备密度，但保证视口至少能放下 1040x760 的总览布局。 */
func pickShowcaseDpr(widthPx: Int64, heightPx: Int64, densityDpr: Float64): Float64 {
    var dpr = densityDpr
    if (dpr <= 0.0) { dpr = 2.0 }
    let fitW = Float64(widthPx) / 1040.0
    let fitH = Float64(heightPx) / 760.0
    if (fitW < dpr) { dpr = fitW }
    if (fitH < dpr) { dpr = fitH }
    if (dpr < 1.0) { dpr = 1.0 }
    dpr
}

// ---- 输入轮询与渲染循环（工作线程） ----

func pollAndroidInput(state: ShowcaseAndroidState, driver: NativePlatformDriver): Unit {
    var guard = 0
    while (guard < 16) {
        guard += 1
        state.inputLock.lock()
        let q = state.inputQueue
        if (q.isNull()) {
            state.inputLock.unlock()
            break
        }
        let has = unsafe { AInputQueue_hasEvents(q) }
        if (has <= 0) {
            state.inputLock.unlock()
            break
        }
        let slot = Array<CPointer<Byte>>(1, repeat: CPointer<Byte>())
        var ev = CPointer<Byte>()
        var rc: Int32 = -1
        unsafe {
            let sh = acquireArrayRawData<CPointer<Byte>>(slot)
            rc = AInputQueue_getEvent(q, sh.pointer)
            if (rc == 0) {
                ev = sh.pointer.read()
            }
            releaseArrayRawData(sh)
        }
        if (rc != 0 || ev.isNull()) {
            state.inputLock.unlock()
            break
        }
        var handled: Int32 = 1
        unsafe {
            let typ = AInputEvent_getType(ev)
            if (typ == 2) {
                // 触摸：AMOTION_EVENT_ACTION_DOWN=0 / UP=1 / MOVE=2 / CANCEL=3
                let action = Int64(AMotionEvent_getAction(ev) & 0xff)
                let x = Float64(AMotionEvent_getX(ev, 0))
                let y = Float64(AMotionEvent_getY(ev, 0))
                driver.onPointer(action, x, y)
            } else if (typ == 1) {
                let kc = Int64(AKeyEvent_getKeyCode(ev))
                let act = Int32(AKeyEvent_getAction(ev))
                if (kc == 4 && act == 0) {
                    // 返回键：结束 Activity
                    handled = 0
                    ANativeActivity_finish(state.activity)
                } else {
                    driver.onKey(act == 0, kc, Int64(AKeyEvent_getMetaState(ev)))
                }
            } else {
                handled = 0
            }
            AInputQueue_finishEvent(q, ev, handled)
        }
        state.inputLock.unlock()
    }
}

func runShowcaseWorker(state: ShowcaseAndroidState, session: ViewSession, driver: NativePlatformDriver): Unit {
    while (true) {
        pollAndroidInput(state, driver)
        let r = session.frame(timeoutMs: 16)
        if (r.toString() == "Closed") {
            break
        }
    }
}

func haltShowcase(state: ShowcaseAndroidState): Unit {
    match (state.session) {
        case Some(s) =>
            s.stop()
            match (state.runner) {
                case Some(f) =>
                    try {
                        f.get()
                    } catch (e: Exception) {
                        ()
                    }
                case None => ()
            }
            s.dispose()
        case None => ()
    }
    state.runner = None
    state.session = None
    match (state.driver) {
        case Some(d) =>
            d.dispose()
        case None => ()
    }
    state.driver = None
}

// ---- NativeActivity 回调（主线程） ----

@C
func androidOnNativeWindowCreated(activityPtr: CPointer<Byte>, window: CPointer<Byte>): Unit {
    if (window.isNull()) { return }
    let state = match (gShowcaseAndroid) {
        case Some(s) => s
        case None => return
    }
    unsafe { ANativeWindow_acquire(window) }
    let w = Int64(unsafe { ANativeWindow_getWidth(window) })
    let h = Int64(unsafe { ANativeWindow_getHeight(window) })
    if (w <= 0 || h <= 0) {
        unsafe { ANativeWindow_release(window) }
        return
    }
    let density = androidDensityDpr(state.assetManager)
    let dpr = pickShowcaseDpr(w, h, density)
    state.vpW = Float64(w) / dpr
    state.vpH = Float64(h) / dpr
    alog("win w=${w} h=${h} density=${density} dpr=${dpr} vpW=${state.vpW} vpH=${state.vpH}")
    let font = state.fontBytes
    let driver = NativePlatformDriver(NativeOptions(title: "Fountain GUI 控件总览", widthPx: w, heightPx: h,
        embeddedFonts: [EmbeddedFont(family: "Sans", bytes: font)]))
    driver.updateMetrics(w, h, dpr)
    driver.attachSurface(window)
    let model = ShowcaseModel()
    let session = ViewSession({ => buildShowcase(model, state.vpW, state.vpH, dark: true) }, driver,
        options: SessionOptions(theme: Theme.dark(), fontFamily: Some("Sans")))
    state.driver = Some(driver)
    state.session = Some(session)
    state.runner = Some(spawn { => runShowcaseWorker(state, session, driver) })
}

@C
func androidOnNativeWindowResized(activityPtr: CPointer<Byte>, window: CPointer<Byte>): Unit {
    if (window.isNull()) { return }
    let state = match (gShowcaseAndroid) {
        case Some(s) => s
        case None => return
    }
    let w = Int64(unsafe { ANativeWindow_getWidth(window) })
    let h = Int64(unsafe { ANativeWindow_getHeight(window) })
    if (w <= 0 || h <= 0) { return }
    let dpr = pickShowcaseDpr(w, h, androidDensityDpr(state.assetManager))
    state.vpW = Float64(w) / dpr
    state.vpH = Float64(h) / dpr
    match (state.driver) {
        case Some(d) =>
            d.updateMetrics(w, h, dpr)
            d.attachSurface(window)
            d.requestRedraw()
        case None => ()
    }
}

@C
func androidOnNativeWindowRedrawNeeded(activityPtr: CPointer<Byte>, window: CPointer<Byte>): Unit {
    match (gShowcaseAndroid) {
        case Some(state) =>
            match (state.driver) {
                case Some(d) => d.requestRedraw()
                case None => ()
            }
        case None => ()
    }
}

@C
func androidOnNativeWindowDestroyed(activityPtr: CPointer<Byte>, window: CPointer<Byte>): Unit {
    match (gShowcaseAndroid) {
        case Some(state) => haltShowcase(state)
        case None => ()
    }
}

@C
func androidOnInputQueueCreated(activityPtr: CPointer<Byte>, queue: CPointer<Byte>): Unit {
    match (gShowcaseAndroid) {
        case Some(state) =>
            state.inputLock.lock()
            state.inputQueue = queue
            state.inputLock.unlock()
        case None => ()
    }
}

@C
func androidOnInputQueueDestroyed(activityPtr: CPointer<Byte>, queue: CPointer<Byte>): Unit {
    match (gShowcaseAndroid) {
        case Some(state) =>
            state.inputLock.lock()
            state.inputQueue = CPointer<Byte>()
            state.inputLock.unlock()
        case None => ()
    }
}

@C
func androidOnDestroy(activityPtr: CPointer<Byte>): Unit {
    match (gShowcaseAndroid) {
        case Some(state) =>
            haltShowcase(state)
            gShowcaseAndroid = None
        case None => ()
    }
}

// ---- NativeActivity 入口 ----

/** 由 C 垫片在初始化仓颉运行时（CJ_MRT_CjRuntimeInit）之后调用：注册 NativeActivity 回调。 */
@C
public func fountain_showcase_on_create(activityPtr: CPointer<Byte>, savedState: CPointer<Byte>,
    savedSize: UIntNative): Unit {
    let act = unsafe { CPointer<AndroidActivity>(activityPtr).read() }
    let state = ShowcaseAndroidState()
    state.activity = activityPtr
    state.assetManager = act.assetManager
    match (loadAssetBytes(act.assetManager, "simhei.ttf")) {
        case Some(b) => state.fontBytes = b
        case None => ()
    }
    gShowcaseAndroid = Some(state)
    var cbs = AndroidActivityCallbacks()
    cbs.onNativeWindowCreated = androidOnNativeWindowCreated
    cbs.onNativeWindowResized = androidOnNativeWindowResized
    cbs.onNativeWindowRedrawNeeded = androidOnNativeWindowRedrawNeeded
    cbs.onNativeWindowDestroyed = androidOnNativeWindowDestroyed
    cbs.onInputQueueCreated = androidOnInputQueueCreated
    cbs.onInputQueueDestroyed = androidOnInputQueueDestroyed
    cbs.onDestroy = androidOnDestroy
    unsafe {
        CPointer<AndroidActivityCallbacks>(act.callbacks).write(cbs)
    }
}
