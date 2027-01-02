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
package fountain::f_gui_showcase

import std.collection.ArrayList
import fountain::f_gfx.base.{Bitmap, Rgba8, quantize}
import fountain::f_gfx.geom.{Color, Rect, Vp}
import fountain::f_gfx.raster.Brush
import fountain::f_ui.layout.Alignment
import fountain::f_ui.reactive.Signal
import fountain::f_ui.style.Modifier
import fountain::f_ui.theme.TextStyleToken
import fountain::f_ui.widgets.*

/** 总览界面状态：全部控件共用同一份响应式模型。 */
public class ShowcaseModel {
    public let clicks = Signal<Int64>(0)
    public let name = Signal<String>("张三")
    public let notes = Signal<String>("多行文本：支持输入、滚动和选区。")
    public let notify = Signal<Bool>(true)
    public let darkPreview = Signal<Bool>(true)
    public let volume = Signal<Float64>(0.6)
    public let choice = Signal<String>("std")
    public let tab = Signal<String>("basic")
    public let accordionOpen = Signal<Array<String>>(["a1"])
    public let treeOpen = Signal<Array<String>>(["root"])
    public let treeSel = Signal<String>("f1")
    public let listSel = Signal<String>("l2")
    public let tableSel = Signal<String>("r2")
    public let bladeOpen = Signal<Array<String>>(["b1"])
    public let dialogOpen = Signal<Bool>(false)
    public let menuOpen = Signal<Bool>(false)
    public let menuPick = Signal<String>("未选择")

    public init() {}
}

/** 控件总览配色：浅色（默认）与深色两套，配合 `buildShowcase(..., dark: true)` 使用。 */
public class ShowcasePalette {
    public let pageBg: Color
    public let cardBg: Color
    public let cardBorder: Color
    public let ink: Color
    public let muted: Color
    public let inputBg: Color
    public let primary: Color
    public let secondary: Color
    public let canvasBg: Color
    public let barColor: Color
    public let onPrimary: Color

    public init(pageBg: Color, cardBg: Color, cardBorder: Color, ink: Color, muted: Color, inputBg: Color,
        primary: Color, secondary: Color, canvasBg: Color, barColor: Color, onPrimary: Color) {
        this.pageBg = pageBg
        this.cardBg = cardBg
        this.cardBorder = cardBorder
        this.ink = ink
        this.muted = muted
        this.inputBg = inputBg
        this.primary = primary
        this.secondary = secondary
        this.canvasBg = canvasBg
        this.barColor = barColor
        this.onPrimary = onPrimary
    }

    public static func light(): ShowcasePalette {
        ShowcasePalette(Color(0.92, 0.94, 0.97), Color(1.0, 1.0, 1.0), Color(0.84, 0.87, 0.92),
            Color(0.10, 0.13, 0.20), Color(0.40, 0.44, 0.52), Color(0.97, 0.98, 0.995),
            Color(0.17, 0.38, 0.90), Color(0.30, 0.36, 0.48), Color(0.94, 0.96, 1.0),
            Color(0.28, 0.55, 0.92), Color(1.0, 1.0, 1.0))
    }

    public static func dark(): ShowcasePalette {
        ShowcasePalette(Color(0.06, 0.08, 0.12), Color(0.12, 0.15, 0.20), Color(0.24, 0.29, 0.37),
            Color(0.92, 0.94, 0.97), Color(0.62, 0.67, 0.75), Color(0.08, 0.10, 0.14),
            Color(0.32, 0.52, 0.98), Color(0.27, 0.33, 0.44), Color(0.09, 0.12, 0.17),
            Color(0.42, 0.64, 1.0), Color(1.0, 1.0, 1.0))
    }
}

func toggleKey(keys: Array<String>, key: String): Array<String> {
    let out = ArrayList<String>()
    var exists = false
    for (k in keys) {
        if (k == key) {
            exists = true
        } else {
            out.add(k)
        }
    }
    if (!exists) { out.add(key) }
    out.toArray()
}

/** 卡片内容区宽度（卡片宽减去左右内边距 8vp×2）。 */
func cardInnerWidth(width: Float64): Float64 {
    let v = width - 16.0
    if (v > 1.0) { v } else { 1.0 }
}

/** 卡片宽度小于该阈值时按窄屏（单列/手机）方式纵向排布控件。 */
func isNarrowCard(width: Float64): Bool {
    cardInnerWidth(width) < 452.0
}

func cardTitle(title: String, pal: ShowcasePalette): Widget {
    Text(title, style: Some(TextStyleToken("Sans", 13.0, weight: 700)),
        modifier: Modifier.empty().foreground(pal.ink), key: "title-${title}")
}

/** 生成一张确定性的渐变 + 光点示例位图，供 Image 控件展示。 */
public func showcaseImage(): Bitmap {
    let w: Int64 = 148
    let h: Int64 = 82
    let bmp = Bitmap(w, h)
    for (y in 0..h) {
        for (x in 0..w) {
            let fx = Float64(x) / Float64(w - 1)
            let fy = Float64(y) / Float64(h - 1)
            let r = 0.12 + 0.50 * fx
            let g = 0.34 + 0.45 * fy
            let b = 0.88 - 0.35 * fx
            bmp.setPixel(x, y, Rgba8(quantize(r * 255.0), quantize(g * 255.0), quantize(b * 255.0)))
        }
    }
    let cx = Float64(w) * 0.72
    let cy = Float64(h) * 0.36
    for (y in 0..h) {
        for (x in 0..w) {
            let dx = Float64(x) - cx
            let dy = Float64(y) - cy
            if (dx * dx + dy * dy < 14.0 * 14.0) {
                bmp.setPixel(x, y, Rgba8(255, 235, 160))
            }
        }
    }
    bmp
}

func card(title: String, width: Float64, children: Array<Widget>, pal: ShowcasePalette): Widget {
    let items = ArrayList<Widget>()
    items.add(cardTitle(title, pal))
    for (c in children) {
        items.add(c)
    }
    Column(items.toArray(), gap: Vp(6.0), padding: Vp(8.0),
        modifier: Modifier.empty().width(Vp(width)).background(pal.cardBg).border(Vp(1.0), pal.cardBorder)
            .borderRadius(Vp(10.0)))
}

func headerLogo(): Widget {
    Canvas({ ctx: DrawContext =>
        let x = ctx.x
        let y = ctx.y
        let w = ctx.width
        let h = ctx.height
        ctx.canvas.fillRoundedRect(Rect(x, y, w, h), min(w, h) * 0.22,
            Brush.solid(Color(0.17, 0.38, 0.90)))
        let bw = w * 0.16
        let bh = h * 0.48
        ctx.canvas.fillRoundedRect(Rect(x + w * 0.22, y + h * 0.26, bw, bh), bw * 0.35,
            Brush.solid(Color(1.0, 1.0, 1.0)))
        ctx.canvas.fillRoundedRect(Rect(x + w * 0.44, y + h * 0.26, bw, bh), bw * 0.35,
            Brush.solid(Color(1.0, 1.0, 1.0, alpha: 0.85)))
        ctx.canvas.fillRoundedRect(Rect(x + w * 0.66, y + h * 0.26, bw, bh), bw * 0.35,
            Brush.solid(Color(1.0, 1.0, 1.0, alpha: 0.65)))
    }, modifier: Modifier.empty().size(Vp(38.0), Vp(38.0)), key: "logo")
}

func buildHeader(model: ShowcaseModel, pal: ShowcasePalette, width!: Float64 = 1008.0): Widget {
    let title = Text("Fountain GUI 控件总览", style: Some(TextStyleToken("Sans", 21.0, weight: 700)),
        modifier: Modifier.empty().foreground(pal.ink))
    let subtitle = Text("按钮 / 输入 / 选择 / 列表 / 表格 / 树 / 折叠 / 刀片 / 标签页 / 图像 / 浮层",
        style: Some(TextStyleToken("Sans", 12.0)),
        modifier: Modifier.empty().foreground(pal.muted))
    if (width < 468.0) {
        // 窄屏（手机）：副标题可换行，提示气泡另起一行
        let textW = if (width - 48.0 > 100.0) { width - 48.0 } else { 100.0 }
        return Column([
            Row([headerLogo(), Column([title, subtitle], gap: Vp(2.0),
                modifier: Modifier.empty().width(Vp(textW)))], gap: Vp(10.0), align: CrossAlign.Center),
            Tooltip(true, "Tooltip 提示气泡", delayMs: 0,
                modifier: Modifier.empty().size(Vp(152.0), Vp(28.0)), key: "tip-visible")
        ], gap: Vp(6.0), modifier: Modifier.empty().width(Vp(width)))
    }
    Row([
        headerLogo(),
        Column([title, subtitle], gap: Vp(2.0)),
        Spacer(),
        Tooltip(true, "Tooltip 提示气泡", delayMs: 0,
            modifier: Modifier.empty().size(Vp(152.0), Vp(28.0)), key: "tip-visible")
    ], gap: Vp(10.0), align: CrossAlign.Center,
        modifier: Modifier.empty().width(Vp(width)).height(Vp(46.0)))
}

func countButton(model: ShowcaseModel, pal: ShowcasePalette): Widget {
    Button("点击 +1  (${model.clicks.value})",
        onClick: { => model.clicks.value = model.clicks.value + 1 },
        modifier: Modifier.empty().size(Vp(176.0), Vp(32.0)).background(pal.primary)
            .foreground(pal.onPrimary).borderRadius(Vp(8.0)), key: "btn-count")
}

func notifyCheck(model: ShowcaseModel): Widget {
    Checkbox(model.notify.value, label: "接收通知",
        onChange: { v: Bool => model.notify.value = v },
        modifier: Modifier.empty().size(Vp(128.0), Vp(32.0)), key: "chk-notify")
}

func previewSwitch(model: ShowcaseModel): Widget {
    Switch(model.darkPreview.value, label: "预览开关",
        onChange: { v: Bool => model.darkPreview.value = v },
        modifier: Modifier.empty().size(Vp(140.0), Vp(32.0)), key: "sw-preview")
}

func nameLabel(pal: ShowcasePalette): Widget {
    Text("姓名", style: Some(TextStyleToken("Sans", 13.0)),
        modifier: Modifier.empty().foreground(pal.muted))
}

func nameField(model: ShowcaseModel): Widget {
    TextField(model.name.value, onChange: { s: String => model.name.value = s },
        placeholder: "请输入姓名", modifier: Modifier.empty().size(Vp(190.0), Vp(32.0)), key: "tf-name")
}

func volumeSlider(model: ShowcaseModel): Widget {
    Slider(model.volume.value, min: 0.0, max: 1.0, step: 0.05,
        onChange: { v: Float64 => model.volume.value = v },
        modifier: Modifier.empty().size(Vp(132.0), Vp(28.0)), key: "slider-volume")
}

func volumeLabel(model: ShowcaseModel, pal: ShowcasePalette): Widget {
    Text("音量 ${Int64(model.volume.value * 100.0)}%", style: Some(TextStyleToken("Sans", 13.0)),
        modifier: Modifier.empty().foreground(pal.ink))
}

func stdRadio(model: ShowcaseModel): Widget {
    Radio(model.choice.value == "std", label: "标准", onChange: { v: Bool =>
        if (v) { model.choice.value = "std" }
    }, modifier: Modifier.empty().size(Vp(84.0), Vp(28.0)), key: "radio-std")
}

func fastRadio(model: ShowcaseModel): Widget {
    Radio(model.choice.value == "fast", label: "快速", onChange: { v: Bool =>
        if (v) { model.choice.value = "fast" }
    }, modifier: Modifier.empty().size(Vp(84.0), Vp(28.0)), key: "radio-fast")
}

func customRadio(model: ShowcaseModel): Widget {
    Radio(model.choice.value == "custom", label: "自定义", onChange: { v: Bool =>
        if (v) { model.choice.value = "custom" }
    }, modifier: Modifier.empty().size(Vp(96.0), Vp(28.0)), key: "radio-custom")
}

func progressWidget(): Widget {
    ProgressBar(0.65, label: "构建进度", modifier: Modifier.empty().size(Vp(190.0), Vp(30.0)), key: "progress")
}

func notesArea(model: ShowcaseModel, pal: ShowcasePalette, innerWidth: Float64): Widget {
    TextArea(model.notes.value, onChange: { s: String => model.notes.value = s }, rows: 2,
        modifier: Modifier.empty().size(Vp(innerWidth), Vp(54.0)).background(pal.inputBg)
            .border(Vp(1.0), pal.cardBorder).borderRadius(Vp(6.0)), key: "ta-notes")
}

func basicCard(model: ShowcaseModel, pal: ShowcasePalette, width!: Float64 = 500.0): Widget {
    let innerWidth = cardInnerWidth(width)
    let controls = ArrayList<Widget>()
    if (isNarrowCard(width)) {
        // 窄屏：每行最多两个控件，纵向堆叠
        controls.add(Row([countButton(model, pal), notifyCheck(model)], gap: Vp(8.0), align: CrossAlign.Center,
            modifier: Modifier.empty().width(Vp(innerWidth))))
        controls.add(Row([previewSwitch(model), stdRadio(model)], gap: Vp(6.0), align: CrossAlign.Center,
            modifier: Modifier.empty().width(Vp(innerWidth))))
        controls.add(Row([nameLabel(pal), nameField(model)], gap: Vp(8.0), align: CrossAlign.Center,
            modifier: Modifier.empty().width(Vp(innerWidth))))
        controls.add(Row([volumeSlider(model), volumeLabel(model, pal)], gap: Vp(8.0), align: CrossAlign.Center,
            modifier: Modifier.empty().width(Vp(innerWidth))))
        controls.add(Row([fastRadio(model), customRadio(model)], gap: Vp(6.0), align: CrossAlign.Center,
            modifier: Modifier.empty().width(Vp(innerWidth))))
        controls.add(Row([progressWidget()], modifier: Modifier.empty().width(Vp(innerWidth))))
    } else {
        controls.add(Row([countButton(model, pal), notifyCheck(model), previewSwitch(model)],
            gap: Vp(8.0), align: CrossAlign.Center))
        controls.add(Row([nameLabel(pal), nameField(model), volumeSlider(model), volumeLabel(model, pal)],
            gap: Vp(8.0), align: CrossAlign.Center))
        controls.add(Row([stdRadio(model), fastRadio(model), customRadio(model), progressWidget()],
            gap: Vp(6.0), align: CrossAlign.Center))
    }
    controls.add(Row([notesArea(model, pal, innerWidth)],
        modifier: Modifier.empty().width(Vp(innerWidth)).height(Vp(54.0))))
    card("基础控件 · Button / TextField / Checkbox / Radio / ProgressBar", width, controls.toArray(), pal)
}

func tabsCard(model: ShowcaseModel, pal: ShowcasePalette, width!: Float64 = 500.0): Widget {
    let innerWidth = cardInnerWidth(width)
    let items: Array<TabItem> = [
        TabItem("basic", "基础", content: "基础页签：按钮、输入框、开关与滑块。"),
        TabItem("advanced", "高级", content: "高级页签：Tabs / Accordion / BladeView / Tree。"),
        TabItem("about", "关于", content: "关于页签：Fountain GUI 控件总览示例。")
    ]
    let tabs = Tabs(items, selectedKey: model.tab.value,
        onSelect: { k: String => model.tab.value = k },
        modifier: Modifier.empty().size(Vp(innerWidth), Vp(92.0)), key: "tabs-demo")
    card("Tabs 标签页", width, [tabs], pal)
}

func accordionCard(model: ShowcaseModel, pal: ShowcasePalette, width!: Float64 = 500.0): Widget {
    let innerWidth = cardInnerWidth(width)
    let sections: Array<AccordionSection> = [
        AccordionSection("a1", "常规设置", content: "主题、字体与启动行为。"),
        AccordionSection("a2", "通知设置", content: "桌面通知与声音提醒。"),
        AccordionSection("a3", "高级设置", content: "实验特性与诊断日志。")
    ]
    let acc = Accordion(sections, expandedKeys: model.accordionOpen.value, allowMultiple: true,
        onToggle: { k: String => model.accordionOpen.value = toggleKey(model.accordionOpen.value, k) },
        modifier: Modifier.empty().size(Vp(innerWidth), Vp(116.0)), key: "accordion-demo")
    card("Accordion 折叠面板", width, [acc], pal)
}

func bladeCard(model: ShowcaseModel, pal: ShowcasePalette, width!: Float64 = 500.0): Widget {
    let innerWidth = cardInnerWidth(width)
    let items: Array<BladeItem> = [
        BladeItem("b1", "主页", content: "最近文档与入口"),
        BladeItem("b2", "插入", content: "表格、图片与链接"),
        BladeItem("b3", "格式", content: "字体与段落样式")
    ]
    let blade = BladeView(items, openKeys: model.bladeOpen.value, autoCollapseCountThreshold: 2,
        onChangeKeys: { ks: Array<String> => model.bladeOpen.value = ks },
        modifier: Modifier.empty().size(Vp(innerWidth), Vp(76.0)), key: "blade-demo")
    card("BladeView 刀片视图", width, [blade], pal)
}

func dialogButton(model: ShowcaseModel, pal: ShowcasePalette): Widget {
    Button("打开对话框", onClick: { => model.dialogOpen.value = true },
        modifier: Modifier.empty().size(Vp(116.0), Vp(30.0)).background(pal.primary)
            .foreground(pal.onPrimary).borderRadius(Vp(8.0)), key: "btn-dialog")
}

func menuButton(model: ShowcaseModel, pal: ShowcasePalette): Widget {
    Button("打开菜单", onClick: { => model.menuOpen.value = true },
        modifier: Modifier.empty().size(Vp(104.0), Vp(30.0)).background(pal.secondary)
            .foreground(pal.onPrimary).borderRadius(Vp(8.0)), key: "btn-menu")
}

func barsCanvas(pal: ShowcasePalette, width: Float64): Widget {
    Canvas({ ctx: DrawContext =>
        let x = ctx.x + 4.0
        let y = ctx.y + 4.0
        let w = ctx.width - 8.0
        let h = ctx.height - 8.0
        ctx.canvas.fillRoundedRect(Rect(x, y, w, h), 6.0, Brush.solid(pal.canvasBg))
        let bars: Array<Float64> = [0.35, 0.62, 0.48, 0.86, 0.70]
        let bw = w / Float64(bars.size + 1)
        for (i in 0..bars.size) {
            let bh = h * bars[i] * 0.8
            ctx.canvas.fillRoundedRect(
                Rect(x + bw * (Float64(i) + 0.5), y + h - 3.0 - bh, bw * 0.62, bh), 2.0,
                Brush.solid(pal.barColor))
        }
    }, modifier: Modifier.empty().size(Vp(width), Vp(30.0)).borderRadius(Vp(6.0)), key: "canvas-bars")
}

func imageWidget(): Widget {
    Image(showcaseImage(), fit: ImageFit.Cover, alt: "示例渐变图",
        modifier: Modifier.empty().size(Vp(148.0), Vp(82.0)).borderRadius(Vp(8.0)), key: "img-demo")
}

func imageCard(model: ShowcaseModel, pal: ShowcasePalette, width!: Float64 = 496.0): Widget {
    let innerWidth = cardInnerWidth(width)
    let menuText = Text("菜单选择：${model.menuPick.value}", style: Some(TextStyleToken("Sans", 12.0)),
        modifier: Modifier.empty().foreground(pal.muted))
    let hint = Text("Image 位图 + Canvas 自绘；右下为浮层入口", style: Some(TextStyleToken("Sans", 12.0)),
        modifier: Modifier.empty().foreground(pal.muted))
    if (isNarrowCard(width)) {
        // 窄屏：图片与说明并排在上，图表与浮层按钮在下
        let textW = if (innerWidth - 158.0 > 60.0) { innerWidth - 158.0 } else { 60.0 }
        let chartW = min(82.0, max(48.0, innerWidth - 116.0 - 104.0 - 16.0))
        let topRow = Row([imageWidget(), Column([menuText, hint], gap: Vp(4.0),
            modifier: Modifier.empty().width(Vp(textW)))], gap: Vp(10.0), align: CrossAlign.Center)
        let actions = Row([barsCanvas(pal, chartW), dialogButton(model, pal), menuButton(model, pal)],
            gap: Vp(8.0), align: CrossAlign.Center)
        return card("Image / Canvas 与浮层", width, [topRow, actions], pal)
    }
    let right = Column([
        Row([dialogButton(model, pal), menuButton(model, pal), barsCanvas(pal, 82.0)],
            gap: Vp(8.0), align: CrossAlign.Center),
        menuText,
        hint
    ], gap: Vp(5.0), justify: Justify.Center)
    card("Image / Canvas 与浮层", width,
        [Row([imageWidget(), right], gap: Vp(10.0), align: CrossAlign.Center)], pal)
}

func treeCard(model: ShowcaseModel, pal: ShowcasePalette, width!: Float64 = 496.0): Widget {
    let innerWidth = cardInnerWidth(width)
    let nodes: Array<TreeNode> = [
        TreeNode("root", "Fountain GUI"),
        TreeNode("f1", "f_ui 控件库", parentKey: "root"),
        TreeNode("f2", "f_gfx 渲染内核", parentKey: "root"),
        TreeNode("f3", "f_view 平台层", parentKey: "root")
    ]
    let tree = Tree(nodes, expandedKeys: model.treeOpen.value, selectedKey: model.treeSel.value,
        onToggle: { k: String => model.treeOpen.value = toggleKey(model.treeOpen.value, k) },
        onSelect: { k: String => model.treeSel.value = k },
        modifier: Modifier.empty().size(Vp(innerWidth), Vp(102.0)), key: "tree-demo")
    card("Tree 树形视图（当前选中：${model.treeSel.value}）", width, [tree], pal)
}

func listCard(model: ShowcaseModel, pal: ShowcasePalette, width!: Float64 = 496.0): Widget {
    let innerWidth = cardInnerWidth(width)
    let items: Array<ListItem> = [
        ListItem("l1", "行项目 A", subtitle: "支持点击选中"),
        ListItem("l2", "行项目 B（默认选中）", subtitle: "高亮与回调"),
        ListItem("l3", "行项目 C", subtitle: "可配合滚动"),
        ListItem("l4", "行项目 D", subtitle: "列表项副标题")
    ]
    let list = List(items, selectedKey: model.listSel.value,
        onSelect: { k: String => model.listSel.value = k },
        modifier: Modifier.empty().size(Vp(innerWidth), Vp(124.0)), key: "list-demo")
    card("List 列表", width, [list], pal)
}

func tableCard(model: ShowcaseModel, pal: ShowcasePalette, width!: Float64 = 496.0): Widget {
    let innerWidth = cardInnerWidth(width)
    let headers: Array<String> = ["部门", "进度", "状态"]
    let rows: Array<Array<String>> = [
        ["UI 控件", "95%", "已完成"],
        ["渲染内核", "80%", "进行中"],
        ["平台适配", "65%", "进行中"]
    ]
    let keys: Array<String> = ["r1", "r2", "r3"]
    let table = TableView(headers, rows, keys, selectedKey: model.tableSel.value,
        onSelect: { k: String => model.tableSel.value = k },
        modifier: Modifier.empty().size(Vp(innerWidth), Vp(124.0)), key: "table-demo")
    card("TableView 表格", width, [table], pal)
}

/** 构建完整总览界面（按给定视口尺寸自适应布局）。
 *
 * 布局规则（默认行为，自动跟随窗口/屏幕方向变化）：
 * - 视口宽度 ≥ 700vp：双列；否则单列按顺序堆叠（手机竖屏）。
 * - 卡片宽度不足 468vp 时内部控件改为紧凑排布（每行最多两个）。
 * - 页面整体放在 ScrollView 中，内容超过视口高度时可用滚轮/触摸拖动滚动；窄屏与手机横屏可上下滑动。
 * - `dark: true` 切换为深色配色。
 */
public func buildShowcase(model: ShowcaseModel, widthVp: Float64, heightVp: Float64,
    dark!: Bool = false): Widget {
    let pal = if (dark) { ShowcasePalette.dark() } else { ShowcasePalette.light() }
    let pad = 16.0
    let colGap = 12.0
    // 自适应：内容宽度随视口伸展，无固定下限；两列总宽 = 内容宽度
    let contentWidth = if (widthVp - pad * 2.0 > 1.0) { widthVp - pad * 2.0 } else { 1.0 }
    let twoCol = widthVp >= 700.0
    let body = if (twoCol) {
        let colW = (contentWidth - colGap) / 2.0
        let leftCol = Column([
            basicCard(model, pal, width: colW),
            tabsCard(model, pal, width: colW),
            accordionCard(model, pal, width: colW),
            bladeCard(model, pal, width: colW)
        ], gap: Vp(10.0), modifier: Modifier.empty().width(Vp(colW)))
        let rightCol = Column([
            imageCard(model, pal, width: colW),
            treeCard(model, pal, width: colW),
            listCard(model, pal, width: colW),
            tableCard(model, pal, width: colW)
        ], gap: Vp(10.0), modifier: Modifier.empty().width(Vp(colW)))
        Row([leftCol, rightCol], gap: Vp(colGap), align: CrossAlign.Start,
            modifier: Modifier.empty().width(Vp(contentWidth)))
    } else {
        Column([
            basicCard(model, pal, width: contentWidth),
            tabsCard(model, pal, width: contentWidth),
            accordionCard(model, pal, width: contentWidth),
            bladeCard(model, pal, width: contentWidth),
            imageCard(model, pal, width: contentWidth),
            treeCard(model, pal, width: contentWidth),
            listCard(model, pal, width: contentWidth),
            tableCard(model, pal, width: contentWidth)
        ], gap: Vp(10.0), modifier: Modifier.empty().width(Vp(contentWidth)))
    }
    let page = Column([
        buildHeader(model, pal, width: contentWidth),
        body
    ], gap: Vp(10.0), padding: Vp(pad),
        modifier: Modifier.empty().width(Vp(widthVp)))
    let menuItems: Array<MenuItem> = [
        MenuItem("m1", "新建窗口"),
        MenuItem("m2", "保存截图"),
        MenuItem("m3", "退出")
    ]
    let dialogW = min(360.0, max(200.0, widthVp - 32.0))
    let dialog = Dialog(model.dialogOpen.value, "关于 Fountain GUI",
        message: "模态对话框示例：打开时显示遮罩并阻止背景交互。",
        onClose: { => model.dialogOpen.value = false },
        modifier: Modifier.empty().size(Vp(dialogW), Vp(170.0)).background(pal.cardBg)
            .border(Vp(1.0), pal.cardBorder).borderRadius(Vp(12.0)).zIndex(40), key: "dialog-demo")
    let menu = Menu(model.menuOpen.value, menuItems,
        onSelect: { k: String =>
            model.menuPick.value = k
            model.menuOpen.value = false
        },
        onClose: { => model.menuOpen.value = false },
        anchorKey: "btn-menu",
        modifier: Modifier.empty().size(Vp(150.0), Vp(108.0)).background(pal.cardBg)
            .border(Vp(1.0), pal.cardBorder).borderRadius(Vp(8.0)).zIndex(50), key: "menu-demo")
    let scroll = ScrollView(page, key: "page-scroll",
        modifier: Modifier.empty().size(Vp(widthVp), Vp(heightVp)))
    Stack([scroll, dialog, menu], alignment: Alignment.Center,
        modifier: Modifier.empty().size(Vp(widthVp), Vp(heightVp)).background(pal.pageBg))
}
