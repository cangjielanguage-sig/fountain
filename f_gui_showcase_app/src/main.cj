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
package fountain::f_gui_showcase_app

import std.env.getVariable
import std.fs.*
import std.unicode.UnicodeStringExtension
import fountain::f_gfx.png.PngEncoder
import fountain::f_gui_showcase.{ShowcaseModel, buildShowcase}
import fountain::f_ui.theme.Theme
import fountain::f_view.*
import fountain::f_view_core.session.{SessionOptions, ViewSession}

@When[os == "Windows"]
func showcaseFontPath(): String {
    "C:/Windows/Fonts/simhei.ttf"
}

@When[os == "Linux" && env == "ohos"]
func showcaseFontPath(): String {
    "/system/fonts/FZHeiT-SC-Regular.ttf"
}

@When[os != "Windows" && env != "ohos"]
func showcaseFontPath(): String {
    "/mnt/c/Windows/Fonts/simhei.ttf"
}

func showcaseDarkRequested(args: Array<String>): Bool {
    for (a in args) {
        if (a == "--dark" || a == "-d") { return true }
    }
    match (getVariable("FOUNTAIN_SHOWCASE_THEME")) {
        case Some(v) => v.trimAscii().toLower() == "dark"
        case None => false
    }
}

/** 截图输出目录（`--out-dir <目录>`，默认当前目录）。 */
func showcaseOutDir(args: Array<String>): String {
    var i = 0
    while (i + 1 < args.size) {
        if (args[i] == "--out-dir") { return args[i + 1] }
        i += 1
    }
    "."
}

/**
 * 鸿蒙 PC 单态渲染与截图：创建 NativePlatformDriver → ViewSession 渲染 → 读取最近呈现帧编码 PNG。
 * tapButton 为 true 时通过语义树定位「点击 +1」按钮，用真实触摸事件（DOWN/UP）注入并校验计数。
 */
@When[os == "Linux" && env == "ohos"]
func renderHarmonyState(outPath: String, width: Int64, height: Int64, dark: Bool, title: String,
    dialogOpen: Bool, menuOpen: Bool, tapButton: Bool): Bool {
    let model = ShowcaseModel()
    model.dialogOpen.value = dialogOpen
    model.menuOpen.value = menuOpen
    let driver = NativePlatformDriver(NativeOptions(title: title, widthPx: width, heightPx: height,
        fontFiles: [FontFile(family: "Sans", path: showcaseFontPath())], darkTitleBar: dark))
    let theme = if (dark) { Theme.dark() } else { Theme.light() }
    let session = ViewSession({ => buildShowcase(model, Float64(width), Float64(height), dark: dark) }, driver,
        options: SessionOptions(theme: theme, fontFamily: Some("Sans")))
    let first = session.frame(timeoutMs: 0)
    println("state=${outPath} frame=${first.toString()} metrics=${driver.metrics().widthPx}x${driver.metrics().heightPx} semantics=${session.app().semantics().size}")
    var ok = true
    if (first.toString() != "Presented") {
        ok = false
        println("  ERROR: first frame should be Presented, got ${first.toString()}")
    }
    if (tapButton) {
        var found = false
        var cx = 0.0
        var cy = 0.0
        for (n in session.app().semantics()) {
            if (n.role == "button" && n.label.contains("点击 +1")) {
                found = true
                cx = n.bounds.x + n.bounds.width / 2.0
                cy = n.bounds.y + n.bounds.height / 2.0
            }
        }
        if (found) {
            driver.onTouch(0, cx, cy)
            driver.onTouch(1, cx, cy)
            let _ = session.frame(timeoutMs: 0)
            let clicks = model.clicks.value
            println("  tap button at (${cx}, ${cy}) -> clicks=${clicks}")
            if (clicks != 1) {
                ok = false
                println("  ERROR: tap did not increment clicks (got ${clicks})")
            }
        } else {
            ok = false
            println("  ERROR: button '点击 +1' not found in semantics tree")
        }
    }
    match (driver.lastPresentedFrame()) {
        case Some(frame) =>
            let png = PngEncoder.encode(frame.bitmap)
            File.writeTo(Path(outPath), png)
            println("  png=${outPath} bytes=${png.size} bitmap=${frame.bitmap.width}x${frame.bitmap.height} generation=${frame.generation} frames=${driver.presentedFrameCount()}")
            if (png.size < 1000 || frame.bitmap.width != width || frame.bitmap.height != height) {
                ok = false
                println("  ERROR: unexpected capture (png bytes=${png.size}, bitmap=${frame.bitmap.width}x${frame.bitmap.height})")
            }
        case None =>
            ok = false
            println("  ERROR: no presented frame captured")
    }
    session.dispose()
    ok
}

@When[os == "Linux" && env == "ohos"]
func runHarmonyShowcase(args: Array<String>): Int64 {
    let width: Int64 = 1040
    let height: Int64 = 760
    let dark = showcaseDarkRequested(args)
    let dir = showcaseOutDir(args)
    let title = if (dark) { "Fountain GUI 控件总览（鸿蒙 PC · 深色）" } else { "Fountain GUI 控件总览（鸿蒙 PC）" }
    var passed: Int64 = 0
    var total: Int64 = 0
    total += 1
    if (renderHarmonyState("${dir}/fountain-showcase-ohos-main.png", width, height, dark, title, false, false,
        true)) {
        passed += 1
    }
    total += 1
    if (renderHarmonyState("${dir}/fountain-showcase-ohos-dialog.png", width, height, dark, title, true, false,
        false)) {
        passed += 1
    }
    total += 1
    if (renderHarmonyState("${dir}/fountain-showcase-ohos-menu.png", width, height, dark, title, false, true,
        false)) {
        passed += 1
    }
    println("HARMONY_SHOWCASE states=${passed}/${total}")
    if (passed == total) { 0 } else { 1 }
}

func runDesktopShowcase(args: Array<String>): Int64 {
    let width: Int64 = 1040
    let height: Int64 = 760
    let dark = showcaseDarkRequested(args)
    let title = if (dark) { "Fountain GUI 控件总览（深色）" } else { "Fountain GUI 控件总览" }
    let driver = createPlatformDriver(options: NativeOptions(title: title, widthPx: width,
        heightPx: height, fontFiles: [FontFile(family: "Sans", path: showcaseFontPath())],
        darkTitleBar: dark))
    let model = ShowcaseModel()
    let theme = if (dark) { Theme.dark() } else { Theme.light() }
    let session = ViewSession({ => buildShowcase(model, Float64(width), Float64(height), dark: dark) }, driver,
        options: SessionOptions(theme: theme, fontFamily: Some("Sans")))
    let _ = session.run()
    session.dispose()
    0
}

@When[os == "Linux" && env == "ohos"]
func runShowcase(args: Array<String>): Int64 {
    runHarmonyShowcase(args)
}

@When[os != "Linux"]
func runShowcase(args: Array<String>): Int64 {
    runDesktopShowcase(args)
}

@When[os == "Linux" && env != "ohos"]
func runShowcase(args: Array<String>): Int64 {
    runDesktopShowcase(args)
}

main(args: Array<String>): Int64 {
    runShowcase(args)
}
