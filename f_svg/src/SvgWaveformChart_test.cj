/*
Copyright (c) 2026 WuJingrun（吴京润）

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
package fountain::f_svg

import std.fs.*
import std.math.*
import std.unittest.*
import std.unittest.testmacro.*

let WAVEFORM_WIDTH = 853.0
let WAVEFORM_HEIGHT = 1030.0
let WAVEFORM_GREEN = "#00ff00"
let WAVEFORM_ORANGE = "#e68e10"
let WAVEFORM_STROKE = 9.0

//f_svg/doc/image/SvgWaveformChart.svg
/** 高亮折线段：曲线平缓处，连同圆角端点一起画实心绿线。 */
private let WAVEFORM_CHUNKS: Array<Array<(Float64, Float64)>> = [
    [(61.0, 603.0), (61.0, 608.0)],
    [(65.0, 667.0), (68.0, 672.0), (74.0, 671.0), (78.0, 668.0), (81.0, 673.0), (82.0, 680.0), (84.0, 688.0)],
    [(88.0, 75.0), (88.0, 54.0)],
    [(94.0, 677.0), (96.0, 690.0), (101.0, 706.0), (107.0, 722.0), (112.0, 733.0), (115.0, 736.0)],
    [(116.0, 776.0), (117.0, 788.0)],
    [(121.0, 823.0), (123.0, 833.0), (126.0, 840.0), (129.0, 847.0), (130.0, 853.0)],
    [(133.0, 870.0), (134.0, 888.0)],
    [(139.0, 836.0), (140.0, 828.0), (141.0, 823.0)],
    [(157.0, 728.0), (159.0, 734.0), (160.0, 736.0), (165.0, 736.0), (168.0, 731.0), (168.0, 724.0)],
    [(173.0, 114.0), (173.0, 94.0)],
    [(179.0, 714.0), (179.0, 734.0)],
    [(213.0, 74.0), (213.0, 54.0)],
    [(218.0, 702.0), (218.0, 724.0)],
    [(224.0, 121.0), (226.0, 126.0), (227.0, 133.0), (230.0, 140.0), (230.0, 145.0)],
    [(236.0, 782.0), (235.0, 801.0)],
    [(257.0, 926.0), (258.0, 935.0), (261.0, 941.0), (263.0, 946.0)],
    [(266.0, 949.0), (269.0, 961.0)],
    [(281.0, 958.0), (280.0, 965.0), (286.0, 970.0), (289.0, 977.0), (292.0, 983.0), (296.0, 984.0),
        (298.0, 977.0)],
    [(308.0, 806.0), (309.0, 791.0)],
    [(382.0, 787.0), (382.0, 811.0)],
    [(388.0, 210.0), (388.0, 190.0)],
    [(393.0, 824.0), (394.0, 830.0), (403.0, 829.0), (411.0, 822.0), (416.0, 820.0), (421.0, 827.0),
        (427.0, 826.0)],
    [(433.0, 850.0), (435.0, 855.0), (438.0, 857.0), (444.0, 849.0), (448.0, 850.0), (456.0, 856.0),
        (470.0, 871.0), (478.0, 872.0), (485.0, 875.0), (491.0, 876.0), (498.0, 882.0), (503.0, 882.0),
        (507.0, 875.0)],
    [(546.0, 973.0), (546.0, 995.0)],
    [(625.0, 959.0), (628.0, 948.0), (632.0, 941.0), (635.0, 929.0), (638.0, 922.0), (643.0, 906.0)],
    [(646.0, 884.0), (649.0, 878.0), (653.0, 876.0), (663.0, 875.0), (670.0, 869.0)],
    [(690.0, 922.0), (691.0, 932.0), (693.0, 937.0)],
    [(699.0, 297.0), (700.0, 286.0), (703.0, 278.0), (706.0, 286.0), (706.0, 298.0)],
    [(710.0, 897.0), (712.0, 884.0), (715.0, 879.0), (719.0, 867.0), (724.0, 858.0), (728.0, 849.0),
        (733.0, 844.0), (738.0, 843.0), (741.0, 849.0), (744.0, 854.0), (749.0, 853.0), (753.0, 852.0),
        (758.0, 850.0)]
]

/**
 * 陡峭连接段：起止点与高亮段首尾相接，透明度沿纵向分成
 * 「两端亮、中间淡」的渐变；`floor` 对应淡出后的底色透明度。
 */
private struct WaveformConnector {
    let x1: Float64
    let y1: Float64
    let x2: Float64
    let y2: Float64
    let floor: Float64

    init(x1: Float64, y1: Float64, x2: Float64, y2: Float64, floor!: Float64 = 0.05) {
        this.x1 = x1
        this.y1 = y1
        this.x2 = x2
        this.y2 = y2
        this.floor = floor
    }
}

private let WAVEFORM_CONNECTORS: Array<WaveformConnector> = [
    WaveformConnector(61.0, 608.0, 65.0, 667.0),
    WaveformConnector(84.0, 688.0, 88.0, 75.0),
    WaveformConnector(88.0, 54.0, 94.0, 677.0),
    WaveformConnector(115.0, 736.0, 116.0, 776.0),
    WaveformConnector(117.0, 788.0, 121.0, 823.0),
    WaveformConnector(130.0, 853.0, 133.0, 870.0),
    WaveformConnector(134.0, 888.0, 139.0, 836.0),
    WaveformConnector(141.0, 823.0, 157.0, 728.0),
    WaveformConnector(168.0, 724.0, 173.0, 114.0),
    WaveformConnector(173.0, 94.0, 179.0, 714.0),
    WaveformConnector(179.0, 734.0, 213.0, 74.0),
    WaveformConnector(213.0, 54.0, 218.0, 702.0),
    WaveformConnector(218.0, 724.0, 224.0, 121.0),
    WaveformConnector(230.0, 145.0, 236.0, 782.0),
    WaveformConnector(235.0, 801.0, 257.0, 926.0),
    WaveformConnector(263.0, 946.0, 266.0, 949.0),
    WaveformConnector(269.0, 961.0, 281.0, 958.0),
    WaveformConnector(298.0, 977.0, 308.0, 806.0),
    WaveformConnector(309.0, 791.0, 324.0, -500.0, floor: 0.024),
    WaveformConnector(376.0, -500.0, 382.0, 787.0, floor: 0.024),
    WaveformConnector(382.0, 811.0, 388.0, 210.0),
    WaveformConnector(388.0, 190.0, 393.0, 824.0),
    WaveformConnector(427.0, 826.0, 433.0, 850.0),
    WaveformConnector(507.0, 875.0, 542.0, -60.0, floor: 0.045),
    WaveformConnector(545.0, -60.0, 546.0, 973.0, floor: 0.045),
    WaveformConnector(546.0, 995.0, 552.0, -500.0, floor: 0.024),
    WaveformConnector(617.5, -500.0, 625.0, 959.0, floor: 0.024),
    WaveformConnector(643.0, 906.0, 646.0, 884.0),
    WaveformConnector(670.0, 869.0, 690.0, 922.0),
    WaveformConnector(693.0, 937.0, 699.0, 297.0),
    WaveformConnector(706.0, 298.0, 710.0, 897.0)
]

private func waveformPathData(points: Array<(Float64, Float64)>): String {
    var d = ""
    for (i in 0..points.size) {
        let p = points[i]
        let cmd = if (i == 0) { "M" } else { "L" }
        d += "${cmd}${p[0]} ${p[1]} "
    }
    d
}

/** 构造透明度的纵向渐变：距两端越近越亮，中段回落到 `floor`。 */
private func waveformAddFadeGradient(defs: SvgElement, id: String, c: WaveformConnector): Unit {
    let yTop = min(c.y1, c.y2)
    let yBot = max(c.y1, c.y2)
    let fade = 50.0
    let gain = 0.60
    let gradient = SvgTag.create("linearGradient").getOrThrow()
    gradient.setAttr("id", id)
    gradient.setAttr("gradientUnits", "userSpaceOnUse")
    gradient.setAttr("x1", "0")
    gradient.setAttr("y1", "${yTop}")
    gradient.setAttr("x2", "0")
    gradient.setAttr("y2", "${yBot}")
    for (i in 0..41) {
        let t = Float64(i) / 40.0
        let y = yTop + (yBot - yTop) * t
        let dTop = y - yTop
        let dBot = yBot - y
        var alpha = c.floor + gain * (exp(-dTop / fade) + exp(-dBot / fade))
        if (alpha > 0.98) {
            alpha = 0.98
        }
        let stop = SvgTag.create("stop").getOrThrow()
        stop.setAttr("offset", "${t}")
        stop.setAttr("stop-color", WAVEFORM_GREEN)
        // 渐变描边合成时 stop-opacity 会被乘两次，取平方根抵消后实际不透明度等于 alpha。
        stop.setAttr("stop-opacity", "${sqrt(alpha)}")
        gradient.appendElement(stop)
    }
    defs.appendElement(gradient)
}

private func waveformChartDocument(): SvgDocument {
    let builder = SvgBuilder(WAVEFORM_WIDTH, WAVEFORM_HEIGHT)

    // 黑色背景。
    builder.rect(x: 0.0, y: 0.0, width: WAVEFORM_WIDTH, height: WAVEFORM_HEIGHT).fill("#000000")

    // 纵向虚线网格与横向实线网格。
    for (k in 0..7) {
        let x = 39.5 + 121.5 * Float64(k)
        builder.line(x1: x, y1: 0.0, x2: x, y2: WAVEFORM_HEIGHT)
            .fill("none")
            .stroke("#363636")
            .strokeWidth(1.0)
            .attr("stroke-dasharray", "4.4 2.9")
    }
    for (k in 0..19) {
        let y = 26.7 + 53.48 * Float64(k)
        builder.line(x1: 0.0, y1: y, x2: WAVEFORM_WIDTH, y2: y)
            .fill("none")
            .stroke("#464646")
            .strokeWidth(1.05)
    }

    // 陡峭段先画（由下层渐变描边），高亮段覆盖在其上。
    for (i in 0..WAVEFORM_CONNECTORS.size) {
        let c = WAVEFORM_CONNECTORS[i]
        let d = "M${c.x1} ${c.y1} L${c.x2} ${c.y2}"
        builder.path(d: d)
            .fill("none")
            .stroke("url(#waveformFade${i})")
            .strokeWidth(WAVEFORM_STROKE)
            .attr("stroke-linecap", "round")
            .attr("stroke-linejoin", "round")
    }
    for (i in 0..WAVEFORM_CHUNKS.size) {
        builder.path(d: waveformPathData(WAVEFORM_CHUNKS[i]))
            .fill("none")
            .stroke(WAVEFORM_GREEN)
            .strokeWidth(WAVEFORM_STROKE)
            .attr("stroke-opacity", "0.98")
            .attr("stroke-linecap", "round")
            .attr("stroke-linejoin", "round")
    }

    // 橙色十字线。
    builder.line(x1: 430.0, y1: 0.0, x2: 430.0, y2: WAVEFORM_HEIGHT)
        .fill("none")
        .stroke(WAVEFORM_ORANGE)
        .strokeWidth(3.04)
        .strokeOpacity(0.61)
    builder.line(x1: 0.0, y1: 833.4, x2: WAVEFORM_WIDTH, y2: 833.4)
        .fill("none")
        .stroke(WAVEFORM_ORANGE)
        .strokeWidth(1.1)
        .strokeOpacity(0.55)

    let document = builder.document()
    let defs = SvgTag.create("defs").getOrThrow()
    for (i in 0..WAVEFORM_CONNECTORS.size) {
        waveformAddFadeGradient(defs, "waveformFade${i}", WAVEFORM_CONNECTORS[i])
    }
    match (document.root.children[0]) {
        case ElementNode(first) => document.root.insertBefore(ElementNode(defs), Some(first))
        case _ => document.root.appendChild(ElementNode(defs))
    }
    document
}

@Test
public class SvgWaveformChart_test {
    /** 复刻黑底绿线示波器风格图：写出 SVG/PNG 并校验关键像素与渐变结构。 */
    @TestCase
    public func renderWaveformChart(): Unit {
        let document = waveformChartDocument()
        @Assert(document.root.children.size > 0)
        match (document.root.children[0]) {
            case ElementNode(first) => @Assert(first.tag == "defs")
            case _ => @Fail("根首个子节点应为 defs")
        }
        @Assert(document.elementsByTag("linearGradient").size == WAVEFORM_CONNECTORS.size)
        @Assert(document.elementsByTag("path").size == WAVEFORM_CHUNKS.size + WAVEFORM_CONNECTORS.size)

        let svg = writeSvgString(document, options: SvgWriteOptions(indent: Some("  ")))
        @Assert(svg.contains("<linearGradient id=\"waveformFade0\""))
        @Assert(svg.contains("stroke=\"url(#waveformFade30)\""))

        let bitmap = SvgRenderer(
            options: SvgRenderOptions(
                width: 853,
                height: 1030,
                background: Some(SvgColor.Black),
                antiAlias: SvgAntiAliasMode.Analytic
            )
        ).render(document)
        @Assert(bitmap.width == 853 && bitmap.height == 1030)

        // 黑底与网格。
        let background = bitmap.pixel(5, 5)
        @Assert(background.red == 0 && background.green == 0 && background.blue == 0)
        let grid = bitmap.pixel(100, 240)
        @Assert(grid.red == grid.green && grid.green == grid.blue && grid.red > 40)
        let gap = bitmap.pixel(350, 500)
        @Assert(gap.red == 0 && gap.green == 0 && gap.blue == 0)

        // 橙色十字线：纵向核心在 x≈430，横向在 y≈833。
        let verticalOrange = bitmap.pixel(430, 500)
        @Assert(verticalOrange.red > 120 && verticalOrange.green > 70 && verticalOrange.blue < 30)
        let horizontalOrange = bitmap.pixel(300, 833)
        @Assert(horizontalOrange.red > 90 && horizontalOrange.green > 50 && horizontalOrange.blue < 30)

        // 高亮绿线、圆角端点与淡出拖尾。
        let spikeCap = bitmap.pixel(388, 190)
        @Assert(spikeCap.red < 20 && spikeCap.green > 220 && spikeCap.blue < 20)
        let rightCurve = bitmap.pixel(730, 848)
        @Assert(rightCurve.red < 20 && rightCurve.green > 220 && rightCurve.blue < 20)
        let trail = bitmap.pixel(386, 500)
        @Assert(trail.red == 0 && trail.blue == 0 && trail.green > 5 && trail.green < 80)

        let outDir = Path("target")
        if (!exists(outDir)) {
            Directory.create(outDir, recursive: true)
        }
        File.writeTo(Path("target/svg-waveform-chart.svg"), svg.toArray())
        bitmap.savePng(Path("target/svg-waveform-chart.png"))

        let reparsed = SvgParser.parse(Path("target/svg-waveform-chart.svg"))
        @Assert(reparsed.elementsByTag("linearGradient").size == WAVEFORM_CONNECTORS.size)
        @Assert(File.readFrom(Path("target/svg-waveform-chart.png")).size > 0)
    }
}
