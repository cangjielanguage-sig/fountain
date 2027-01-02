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

import fountain::f_view_core.platform.PlatformDriver

/** 内嵌字体字节：family 为字体族名，bytes 为完整字体文件内容。 */
public class EmbeddedFont {
    public let family: String
    public let bytes: Array<Byte>

    public init(family!: String, bytes!: Array<Byte>) {
        this.family = family
        this.bytes = bytes
    }
}

/** 字体文件路径：桌面平台由 prepareText 读取该路径并注册到族名 family。 */
public class FontFile {
    public let family: String
    public let path: String

    public init(family!: String, path!: String) {
        this.family = family
        this.path = path
    }
}

/** 平台驱动创建选项：窗口标题/初始客户区物理尺寸与字体来源。 */
public class NativeOptions {
    public let title: String
    public let widthPx: Int64
    public let heightPx: Int64
    public let fontFiles: Array<FontFile>
    public let embeddedFonts: Array<EmbeddedFont>
    /** 为 true 时请求深色系统标题栏（Windows：DWM 沉浸式深色 + 标题栏配色；Linux/X11：_GTK_THEME_VARIANT=dark）。 */
    public let darkTitleBar: Bool

    public init(title!: String = "Fountain", widthPx!: Int64 = 400, heightPx!: Int64 = 300,
        fontFiles!: Array<FontFile> = [], embeddedFonts!: Array<EmbeddedFont> = [],
        darkTitleBar!: Bool = false) {
        this.title = title
        this.widthPx = widthPx
        this.heightPx = heightPx
        this.fontFiles = fontFiles
        this.embeddedFonts = embeddedFonts
        this.darkTitleBar = darkTitleBar
    }
}

/** 创建当前目标平台的 PlatformDriver；各平台文件以条件编译提供 createNativePlatformDriver。 */
public func createPlatformDriver(options!: NativeOptions = NativeOptions()): PlatformDriver {
    createNativePlatformDriver(options)
}

/** 单帧渲染像素上限：超过时降低渲染分辨率，提交到窗口时再放大（软件光栅化成本与像素数成正比）。 */
const HARMONY_MAX_RENDER_PIXELS: Int64 = 1300000

/**
 * 渲染缩放系数：像素数超过上限且像素密度较高（dpr ≥ 1.5：手机及高 DPI 桌面窗口）时取 1/2
 * （长宽各半，提交时精确 2 倍最近邻放大，字形比例不变，只降清晰度不产生变形）；
 * 低 dpr 桌面窗口与像素数不超限的小屏保持 1.0 原生分辨率，避免字体粗糙。
 */
func harmonyRenderScale(widthPx: Int64, heightPx: Int64, dpr: Float64): Float64 {
    if (widthPx <= 0 || heightPx <= 0 || dpr < 1.5) {
        return 1.0
    }
    if (widthPx * heightPx <= HARMONY_MAX_RENDER_PIXELS) {
        return 1.0
    }
    0.5
}
