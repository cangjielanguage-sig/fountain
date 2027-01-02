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
package fountain::f_gui_showcase_ohos

import fountain::f_gui_showcase.{ShowcaseModel, buildShowcase}
import fountain::f_ui.theme.Theme
import fountain::f_view.*
import fountain::f_view_core.session.{SessionOptions, ViewSession}

/** 诊断记录：记录宿主启动/缩放各阶段；由 NAPI 桥在每阶段后读取并写入 hilog。 */
var showcaseDiag: String = ""

/** 最近一次失败原因（异常/错误的字符串表示）；成功后清空。 */
var showcaseError: String = ""

func appendDiag(tag: String): Unit {
    showcaseDiag += tag + ";"
}

func resetDiag(): Unit {
    showcaseDiag = ""
    showcaseError = ""
}

func copyTextOut(text: String, buf: CPointer<UInt8>, cap: Int64): Int64 {
    if (cap <= 0) {
        return 0
    }
    let bytes = text.toArray()
    var n = Int64(bytes.size)
    if (n > cap - 1) {
        n = cap - 1
    }
    var i = 0
    while (i < n) {
        unsafe { (buf + i).write(bytes[i]) }
        i += 1
    }
    unsafe { (buf + n).write(0) }
    n
}

/** 拷贝启动诊断文本到调用方缓冲区，返回写入字节数（不含结尾 0）。 */
@C
public func fv_showcase_diag_copy(buf: CPointer<UInt8>, cap: Int64): Int64 {
    copyTextOut(showcaseDiag, buf, cap)
}

/** 拷贝最近一次错误文本到调用方缓冲区，返回写入字节数（不含结尾 0）。 */
@C
public func fv_showcase_error_copy(buf: CPointer<UInt8>, cap: Int64): Int64 {
    copyTextOut(showcaseError, buf, cap)
}

/** 可变视口逻辑尺寸（vp）：视图闭包每帧读取，窗口缩放后由宿主更新并触发重建。 */
class ViewSize {
    var widthVp: Float64
    var heightVp: Float64

    init(widthVp: Float64, heightVp: Float64) {
        this.widthVp = widthVp
        this.heightVp = heightVp
    }
}

/** 鸿蒙原生窗口宿主：生命周期与 f_view 鸿蒙驱动、控件总览会话绑定。 */
class ShowcaseHost {
    let model: ShowcaseModel
    let driver: NativePlatformDriver
    let session: ViewSession
    let viewSize: ViewSize

    init(widthPx: Int64, heightPx: Int64, dpr: Float64) {
        appendDiag("I1model")
        let model = ShowcaseModel()
        this.model = model
        let size = ViewSize(Float64(widthPx) / dpr, Float64(heightPx) / dpr)
        this.viewSize = size
        appendDiag("I2driver")
        let opts = NativeOptions(title: "Fountain GUI 控件总览（鸿蒙 PC）", widthPx: widthPx,
            heightPx: heightPx,
            fontFiles: [FontFile(family: "Sans", path: "/system/fonts/FZHeiT-SC-Regular.ttf")])
        this.driver = NativePlatformDriver(opts)
        appendDiag("I3metrics")
        this.driver.setSurfaceMetrics(widthPx, heightPx, dpr)
        appendDiag("I4session")
        this.session = ViewSession(
            { => buildShowcase(model, size.widthVp, size.heightVp) }, this.driver,
            options: SessionOptions(theme: Theme.light(), fontFamily: Some("Sans")))
        appendDiag("I5done")
    }

    func bind(surfaceId: UInt64): Unit {
        appendDiag("B1bind")
        this.driver.bindSurface(surfaceId)
        var boundTag = "0"
        if (this.driver.isSurfaceBound()) {
            boundTag = "1"
        }
        appendDiag("B2bound=" + boundTag)
    }

    /** 窗口/表面尺寸变化：更新逻辑视口与物理指标，重建布局并重绘（自适应）。 */
    func resize(widthPx: Int64, heightPx: Int64, dpr: Float64): Unit {
        if (widthPx <= 0 || heightPx <= 0 || dpr <= 0.0) {
            return
        }
        this.viewSize.widthVp = Float64(widthPx) / dpr
        this.viewSize.heightVp = Float64(heightPx) / dpr
        this.driver.setSurfaceMetrics(widthPx, heightPx, dpr)
        appendDiag("Z1resize")
        this.render()
    }

    func render(): Unit {
        appendDiag("R1frame")
        let _ = this.session.frame(timeoutMs: 0)
        appendDiag("R2done")
    }

    func touch(action: Int64, xPx: Float64, yPx: Float64): Unit {
        this.driver.onTouch(action, xPx, yPx)
        this.render()
    }

    func key(down: Bool, keyCode: Int64): Unit {
        if (!harmonyKeyName(keyCode).isEmpty()) {
            this.driver.onKey(down, keyCode)
            this.render()
        }
    }

    func tick(): Unit {
        this.render()
    }

    func close(): Unit {
        this.session.dispose()
    }

    func presentedFrames(): Int64 {
        this.driver.presentedFrameCount()
    }

    func semanticsCount(): Int64 {
        this.session.app().semantics().size
    }
}

var showcaseHost: Option<ShowcaseHost> = None

/** 阶段 1：按物理尺寸创建宿主（模型、驱动、会话），不触碰 XComponent surface。 */
@C
public func fv_showcase_init(widthPx: Int64, heightPx: Int64, dpr: Float64): Int32 {
    resetDiag()
    appendDiag("init")
    try {
        match (showcaseHost) {
            case Some(h) =>
                appendDiag("closeOld")
                h.close()
            case None => ()
        }
        appendDiag("newHost")
        let host = ShowcaseHost(widthPx, heightPx, dpr)
        showcaseHost = Some(host)
        appendDiag("initOk")
        0
    } catch (e: Exception) {
        showcaseError = "Exception: " + e.message
        showcaseHost = None
        appendDiag("initEx")
        -1
    } catch (e: Error) {
        showcaseError = "Error: " + e.message
        showcaseHost = None
        appendDiag("initErr")
        -1
    }
}

/** 阶段 2：把宿主绑定到 XComponent surfaceId；0 已绑定，2 绑定失败，-1 异常。 */
@C
public func fv_showcase_bind(surfaceId: UInt64): Int32 {
    appendDiag("bind")
    try {
        match (showcaseHost) {
            case Some(h) =>
                h.bind(surfaceId)
                if (h.driver.isSurfaceBound()) { 0 } else { 2 }
            case None => -3
        }
    } catch (e: Exception) {
        showcaseError = "bind Exception: " + e.message
        appendDiag("bindEx")
        -1
    } catch (e: Error) {
        showcaseError = "bind Error: " + e.message
        appendDiag("bindErr")
        -1
    }
}

/** 阶段 3：渲染首帧并提交到原生窗口；0 成功，-1 异常，-3 无宿主。 */
@C
public func fv_showcase_render(): Int32 {
    appendDiag("render")
    try {
        match (showcaseHost) {
            case Some(h) =>
                h.render()
                0
            case None => -3
        }
    } catch (e: Exception) {
        showcaseError = "render Exception: " + e.message
        appendDiag("renderEx")
        -1
    } catch (e: Error) {
        showcaseError = "render Error: " + e.message
        appendDiag("renderErr")
        -1
    }
}

/** 窗口/表面尺寸变化回调（物理像素 + dpr）：自适应重建布局并重绘；0 成功。 */
@C
public func fv_showcase_resize(widthPx: Int64, heightPx: Int64, dpr: Float64): Int32 {
    showcaseError = ""
    appendDiag("Zresize")
    try {
        match (showcaseHost) {
            case Some(h) =>
                h.resize(widthPx, heightPx, dpr)
                0
            case None => -3
        }
    } catch (e: Exception) {
        showcaseError = "resize Exception: " + e.message
        appendDiag("resizeEx")
        -1
    } catch (e: Error) {
        showcaseError = "resize Error: " + e.message
        appendDiag("resizeErr")
        -1
    }
}

/** 兼容入口：init + bind + render 一次完成。 */
@C
public func fv_showcase_start(surfaceId: UInt64, widthPx: Int64, heightPx: Int64, dpr: Float64): Int32 {
    let rc = unsafe { fv_showcase_init(widthPx, heightPx, dpr) }
    if (rc != 0) {
        return rc
    }
    let brc = unsafe { fv_showcase_bind(surfaceId) }
    if (brc != 0) {
        return brc
    }
    unsafe { fv_showcase_render() }
}

@C
public func fv_showcase_stop(): Unit {
    try {
        match (showcaseHost) {
            case Some(h) =>
                h.close()
                showcaseHost = None
            case None => ()
        }
    } catch (e: Exception) {
        showcaseHost = None
    }
}

@C
public func fv_showcase_touch(action: Int32, xPx: Float64, yPx: Float64): Unit {
    try {
        match (showcaseHost) {
            case Some(h) => h.touch(Int64(action), xPx, yPx)
            case None => ()
        }
    } catch (e: Exception) {
        ()
    }
}

@C
public func fv_showcase_key(down: Bool, keyCode: Int32): Unit {
    try {
        match (showcaseHost) {
            case Some(h) => h.key(down, Int64(keyCode))
            case None => ()
        }
    } catch (e: Exception) {
        ()
    }
}

@C
public func fv_showcase_tick(): Unit {
    try {
        match (showcaseHost) {
            case Some(h) => h.tick()
            case None => ()
        }
    } catch (e: Exception) {
        ()
    }
}

@C
public func fv_showcase_is_running(): Int32 {
    match (showcaseHost) {
        case Some(h) => if (h.driver.isSurfaceBound()) { 1 } else { 0 }
        case None => 0
    }
}

@C
public func fv_showcase_presented_frames(): Int64 {
    match (showcaseHost) {
        case Some(h) => h.presentedFrames()
        case None => 0
    }
}

@C
public func fv_showcase_semantics_count(): Int64 {
    match (showcaseHost) {
        case Some(h) => h.semanticsCount()
        case None => 0
    }
}
