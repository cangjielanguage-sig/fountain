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

let WHALE_W = 1200.0
let WHALE_H = 514.0
let WHALE_VIEWBOX = SvgViewBox(0.0, 0.0, 1200.0, 514.0)
let WHALE_GOLD = "#d8b25e"
let WHALE_GOLD_DARK = "#654716"
let WHALE_FUR = "#f3f5fb"
let WHALE_FUR_SHADOW = "#c2cee4"

//svg-whale-girl-market.svg
/** 线性或放射渐变都按 (offset, color, alpha) 三元组生成 `<stop>`。 */
private func whaleStop(parent: SvgElement, offset: Float64, color: String, alpha: Float64): Unit {
    let stop = SvgTag.create("stop").getOrThrow()
    stop.setAttr("offset", formatSvgNumber(offset))
    stop.setAttr("stop-color", color)
    if (alpha < 1.0) {
        stop.setAttr("stop-opacity", formatSvgNumber(alpha))
    }
    parent.appendElement(stop)
}

/** userSpaceOnUse 线性渐变。 */
private func whaleLinear(
    defs: SvgElement,
    id: String,
    x1: Float64,
    y1: Float64,
    x2: Float64,
    y2: Float64,
    stops: Array<(Float64, String, Float64)>
): Unit {
    let gradient = SvgTag.create("linearGradient").getOrThrow()
    gradient.setAttr("id", id)
    gradient.setAttr("gradientUnits", "userSpaceOnUse")
    gradient.setAttr("x1", formatSvgNumber(x1))
    gradient.setAttr("y1", formatSvgNumber(y1))
    gradient.setAttr("x2", formatSvgNumber(x2))
    gradient.setAttr("y2", formatSvgNumber(y2))
    for ((offset, color, alpha) in stops) {
        whaleStop(gradient, offset, color, alpha)
    }
    defs.appendElement(gradient)
}

/** objectBoundingBox 线性渐变（用于描边/填充都随元素盒变化的金属与发色）。 */
private func whaleLinearBox(
    defs: SvgElement,
    id: String,
    stops: Array<(Float64, String, Float64)>
): Unit {
    let gradient = SvgTag.create("linearGradient").getOrThrow()
    gradient.setAttr("id", id)
    gradient.setAttr("x1", "0")
    gradient.setAttr("y1", "0")
    gradient.setAttr("x2", "1")
    gradient.setAttr("y2", "1")
    for ((offset, color, alpha) in stops) {
        whaleStop(gradient, offset, color, alpha)
    }
    defs.appendElement(gradient)
}

/** userSpaceOnUse 放射渐变。 */
private func whaleRadial(
    defs: SvgElement,
    id: String,
    cx: Float64,
    cy: Float64,
    radius: Float64,
    stops: Array<(Float64, String, Float64)>
): Unit {
    let gradient = SvgTag.create("radialGradient").getOrThrow()
    gradient.setAttr("id", id)
    gradient.setAttr("gradientUnits", "userSpaceOnUse")
    gradient.setAttr("cx", formatSvgNumber(cx))
    gradient.setAttr("cy", formatSvgNumber(cy))
    gradient.setAttr("r", formatSvgNumber(radius))
    for ((offset, color, alpha) in stops) {
        whaleStop(gradient, offset, color, alpha)
    }
    defs.appendElement(gradient)
}

/** objectBoundingBox 放射渐变（虹膜）。 */
private func whaleRadialBox(
    defs: SvgElement,
    id: String,
    stops: Array<(Float64, String, Float64)>
): Unit {
    let gradient = SvgTag.create("radialGradient").getOrThrow()
    gradient.setAttr("id", id)
    gradient.setAttr("cx", "0.45")
    gradient.setAttr("cy", "0.36")
    gradient.setAttr("r", "0.68")
    for ((offset, color, alpha) in stops) {
        whaleStop(gradient, offset, color, alpha)
    }
    defs.appendElement(gradient)
}

private func whaleFill(b: SvgBuilder, d: String, fill: String, opacity!: Float64 = 1.0): Unit {
    b.path(d: d)
    b.fill(fill)
    if (opacity < 1.0) {
        b.opacity(opacity)
    }
}

private func whalePaint(
    b: SvgBuilder,
    d: String,
    fill: String,
    stroke!: String = "none",
    width!: Float64 = 1.0,
    opacity!: Float64 = 1.0
): Unit {
    b.path(d: d)
    b.fill(fill)
    if (stroke != "none") {
        b.stroke(stroke).strokeWidth(width).attr("stroke-linecap", "round").attr("stroke-linejoin", "round")
    }
    if (opacity < 1.0) {
        b.opacity(opacity)
    }
}

private func whaleLine(
    b: SvgBuilder,
    d: String,
    color: String,
    width!: Float64 = 1.0,
    opacity!: Float64 = 1.0,
    cap!: String = "round"
): Unit {
    b.path(d: d)
    b.fill("none").stroke(color).strokeWidth(width).attr("stroke-linecap", cap).attr("stroke-linejoin", "round")
    if (opacity < 1.0) {
        b.opacity(opacity)
    }
}

private func whaleCircle(
    b: SvgBuilder,
    cx: Float64,
    cy: Float64,
    r: Float64,
    fill: String,
    stroke!: String = "none",
    width!: Float64 = 1.0,
    opacity!: Float64 = 1.0
): Unit {
    b.circle(cx: cx, cy: cy, r: r)
    b.fill(fill)
    if (stroke != "none") {
        b.stroke(stroke).strokeWidth(width)
    }
    if (opacity < 1.0) {
        b.opacity(opacity)
    }
}

private func whaleEllipse(
    b: SvgBuilder,
    cx: Float64,
    cy: Float64,
    rx: Float64,
    ry: Float64,
    fill: String,
    stroke!: String = "none",
    width!: Float64 = 1.0,
    opacity!: Float64 = 1.0,
    rotate!: Float64 = 0.0
): Unit {
    b.ellipse(cx: cx, cy: cy, rx: rx, ry: ry)
    b.fill(fill)
    if (stroke != "none") {
        b.stroke(stroke).strokeWidth(width)
    }
    if (opacity < 1.0) {
        b.opacity(opacity)
    }
    if (rotate != 0.0) {
        b.attr("transform", "rotate(${formatSvgNumber(rotate)} ${formatSvgNumber(cx)} ${formatSvgNumber(cy)})")
    }
}

private func whaleRect(
    b: SvgBuilder,
    x: Float64,
    y: Float64,
    w: Float64,
    h: Float64,
    fill: String,
    rx!: ?Float64 = None,
    stroke!: String = "none",
    width!: Float64 = 1.0,
    opacity!: Float64 = 1.0
): Unit {
    b.rect(x: x, y: y, width: w, height: h, rx: rx, ry: rx)
    b.fill(fill)
    if (stroke != "none") {
        b.stroke(stroke).strokeWidth(width)
    }
    if (opacity < 1.0) {
        b.opacity(opacity)
    }
}

/** 六瓣金饰十字：两根圆角横竖条 + 端头圆珠 + 中心宝石。 */
private func whaleCross(b: SvgBuilder, cx: Float64, cy: Float64, s: Float64): Unit {
    b.rect(x: cx - 7.0 * s, y: cy - 38.0 * s, width: 14.0 * s, height: 78.0 * s, rx: Some(6.0 * s), ry: Some(6.0 * s))
        .fill("url(#goldG)").stroke(WHALE_GOLD_DARK).strokeWidth(1.6 * s)
    b.rect(x: cx - 28.0 * s, y: cy - 8.0 * s, width: 56.0 * s, height: 16.0 * s, rx: Some(6.0 * s), ry: Some(6.0 * s))
        .fill("url(#goldG)").stroke(WHALE_GOLD_DARK).strokeWidth(1.6 * s)
    let ends: Array<(Float64, Float64)> = [
        (cx, cy - 38.0 * s), (cx, cy + 40.0 * s), (cx - 28.0 * s, cy), (cx + 28.0 * s, cy)
    ]
    for ((ex, ey) in ends) {
        whaleCircle(b, ex, ey, 5.0 * s, "#d9b462", stroke: WHALE_GOLD_DARK, width: 1.2 * s)
        whaleCircle(b, ex - 1.2 * s, ey - 1.2 * s, 1.5 * s, "#fff3c9", opacity: 0.85)
    }
    whaleEllipse(b, cx, cy, 5.5 * s, 5.5 * s, "#f6e5b3", stroke: "#7c5a20", width: 1.3 * s)
    whaleCircle(b, cx - 1.6 * s, cy - 1.8 * s, 1.8 * s, "#fffbe9")
    whaleLine(
        b,
        "M ${formatSvgNumber(cx - 2.6 * s)} ${formatSvgNumber(cy - 24.0 * s)} " +
            "L ${formatSvgNumber(cx - 2.6 * s)} ${formatSvgNumber(cy + 26.0 * s)}",
        "#f7e7bb",
        width: 1.4 * s,
        opacity: 0.75
    )
}

private func whaleBeadChain(b: SvgBuilder, pts: Array<(Float64, Float64)>, r!: Float64 = 2.8): Unit {
    for ((x, y) in pts) {
        whaleCircle(b, x, y, r, WHALE_GOLD, stroke: "#6a4b1a", width: 0.9)
        whaleCircle(b, x - r * 0.35, y - r * 0.4, r * 0.35, "#fff3c9", opacity: 0.9)
    }
}

/** 金穗：顶珠、穗帽、梯形穗身与丝线。 */
private func whaleTassel(b: SvgBuilder, cx: Float64, top: Float64, len: Float64, w: Float64): Unit {
    whaleCircle(b, cx, top, w * 0.28, "#d9b462", stroke: "#6a4b1a", width: 1.2)
    whaleEllipse(b, cx, top + w * 0.3, w * 0.44, w * 0.24, "#c49a48", stroke: "#6a4b1a", width: 1.3)
    let y0 = top + w * 0.5
    let y1 = top + len
    let half = w * 0.5
    let d = "M ${formatSvgNumber(cx - half * 0.8)} ${formatSvgNumber(y0)} " +
        "L ${formatSvgNumber(cx + half * 0.8)} ${formatSvgNumber(y0)} " +
        "C ${formatSvgNumber(cx + half)} ${formatSvgNumber(y0 + len * 0.35)} " +
        "${formatSvgNumber(cx + half)} ${formatSvgNumber(y1 - len * 0.12)} " +
        "${formatSvgNumber(cx + half * 0.82)} ${formatSvgNumber(y1)} " +
        "C ${formatSvgNumber(cx + half * 0.4)} ${formatSvgNumber(y1 + 6.0)} " +
        "${formatSvgNumber(cx - half * 0.4)} ${formatSvgNumber(y1 + 6.0)} " +
        "${formatSvgNumber(cx - half * 0.82)} ${formatSvgNumber(y1)} " +
        "C ${formatSvgNumber(cx - half)} ${formatSvgNumber(y1 - len * 0.12)} " +
        "${formatSvgNumber(cx - half)} ${formatSvgNumber(y0 + len * 0.35)} " +
        "${formatSvgNumber(cx - half * 0.8)} ${formatSvgNumber(y0)} Z"
    b.path(d: d).fill("url(#tasselG)").stroke("#6a4b1a").strokeWidth(1.5)
    for (k in 0..6) {
        let t = Float64(k) / 5.0
        let xs = cx - half * 0.62 + t * half * 1.24
        let xe = cx - half * 0.72 + t * half * 1.44
        whaleLine(
            b,
            "M ${formatSvgNumber(xs)} ${formatSvgNumber(y0 + 4.0)} L ${formatSvgNumber(xe)} ${formatSvgNumber(y1 - 2.0)}",
            "#f2dda0",
            width: 1.3,
            opacity: 0.75,
            cap: "butt"
        )
    }
    whaleLine(
        b,
        "M ${formatSvgNumber(cx - half * 0.6)} ${formatSvgNumber(y0 + 12.0)} " +
            "L ${formatSvgNumber(cx + half * 0.6)} ${formatSvgNumber(y0 + 12.0)}",
        "#8a6426",
        width: 2.0,
        opacity: 0.7
    )
}

/** 六角雪花：三条主射线与六条短分支。 */
private func whaleSnowflake(b: SvgBuilder, cx: Float64, cy: Float64, r: Float64): Unit {
    for (k in 0..3) {
        let angle = Float64(k) * 1.0471975511965976
        let dx = cos(angle) * r
        let dy = sin(angle) * r
        whaleLine(
            b,
            "M ${formatSvgNumber(cx - dx)} ${formatSvgNumber(cy - dy)} L ${formatSvgNumber(cx + dx)} ${formatSvgNumber(cy + dy)}",
            "#e9f1ff",
            width: 1.6,
            opacity: 0.95
        )
        let bx = cx + dx * 0.55
        let by = cy + dy * 0.55
        let leftAngle = angle + 0.9
        let rightAngle = angle - 0.9
        whaleLine(
            b,
            "M ${formatSvgNumber(bx)} ${formatSvgNumber(by)} " +
                "L ${formatSvgNumber(bx + cos(leftAngle) * r * 0.34)} ${formatSvgNumber(by + sin(leftAngle) * r * 0.34)}",
            "#e9f1ff",
            width: 1.3,
            opacity: 0.9
        )
        whaleLine(
            b,
            "M ${formatSvgNumber(bx)} ${formatSvgNumber(by)} " +
                "L ${formatSvgNumber(bx + cos(rightAngle) * r * 0.34)} ${formatSvgNumber(by + sin(rightAngle) * r * 0.34)}",
            "#e9f1ff",
            width: 1.3,
            opacity: 0.9
        )
    }
    whaleCircle(b, cx, cy, r * 0.16, "#f6f9ff", opacity: 0.95)
}

/** 三瓣云团状白毛饰边，`pts` 为中心点与半径。 */
private func whaleFluff(b: SvgBuilder, pts: Array<(Float64, Float64, Float64)>, fill: String): Unit {
    for ((x, y, r) in pts) {
        whaleCircle(b, x, y, r, fill)
    }
}

// ----------------------------------------------------------------------
// 背景：天空、城堡、集市摊位、花桶与石板街
// ----------------------------------------------------------------------

private func whaleDrawSky(b: SvgBuilder): Unit {
    b.rect(x: 0.0, y: 0.0, width: WHALE_W, height: WHALE_H).fill("url(#skyG)")
    whaleCircle(b, 600.0, 26.0, 350.0, "url(#sunG)")
    whaleEllipse(b, 520.0, 42.0, 74.0, 18.0, "#ffffff", opacity: 0.55)
    whaleEllipse(b, 576.0, 28.0, 52.0, 14.0, "#ffffff", opacity: 0.5)
    whaleEllipse(b, 652.0, 52.0, 82.0, 20.0, "#ffffff", opacity: 0.45)
    whaleEllipse(b, 468.0, 72.0, 56.0, 14.0, "#ffffff", opacity: 0.4)
    whaleEllipse(b, 704.0, 88.0, 60.0, 13.0, "#fff8ea", opacity: 0.4)
}

private func whaleDrawCastle(b: SvgBuilder): Unit {
    // 远处淡色城墙剪影
    whaleFill(
        b,
        "M 326 222 L 326 152 L 348 142 L 368 94 L 388 140 L 410 130 L 432 88 L 452 130 " +
            "L 472 120 L 502 150 L 522 138 L 550 170 L 582 160 L 612 190 L 642 184 L 662 222 Z",
        "#e9dfcf", opacity: 0.86)
    // 左侧小尖塔
    whaleFill(b, "M 358 212 L 358 150 L 366 150 L 374 88 L 382 150 L 392 150 L 392 212 Z", "#dcd0bd", opacity: 0.95)
    whaleFill(b, "M 374 88 L 374 150 L 382 150 Z", "#b6a58f", opacity: 0.8)
    // 主塔
    whaleRect(b, 394.0, 46.0, 34.0, 170.0, "#eae0cc")
    whaleRect(b, 416.0, 46.0, 12.0, 170.0, "#cfc1ab", opacity: 0.85)
    whaleFill(b, "M 390 46 L 411 6 L 432 46 Z", "#93a9bd")
    whaleFill(b, "M 411 6 L 411 46 L 432 46 Z", "#7b93ab", opacity: 0.9)
    for (k in 0..3) {
        whaleRect(b, 400.0, 68.0 + 30.0 * Float64(k), 7.0, 15.0, "#8195aa", rx: Some(3.5))
        whaleCircle(b, 403.5, 68.0 + 30.0 * Float64(k), 3.5, "#8195aa")
    }
    whaleLine(b, "M 394 92 L 428 92", "#c7b8a2", width: 2.0)
    whaleLine(b, "M 394 124 L 428 124", "#c7b8a2", width: 2.0)
    whaleLine(b, "M 394 156 L 428 156", "#c7b8a2", width: 2.0)
    // 第二座塔
    whaleRect(b, 442.0, 64.0, 36.0, 150.0, "#efe5d3")
    whaleRect(b, 464.0, 64.0, 14.0, 150.0, "#d5c7b2", opacity: 0.9)
    whaleFill(b, "M 438 64 L 460 22 L 482 64 Z", "#9db1c4")
    whaleFill(b, "M 460 22 L 460 64 L 482 64 Z", "#8398ad", opacity: 0.9)
    for (k in 0..3) {
        whaleRect(b, 449.0, 84.0 + 28.0 * Float64(k), 7.0, 14.0, "#879bb0", rx: Some(3.5))
        whaleCircle(b, 452.5, 84.0 + 28.0 * Float64(k), 3.5, "#879bb0")
    }
    whaleLine(b, "M 442 110 L 478 110", "#cbbca6", width: 2.0)
    whaleLine(b, "M 442 140 L 478 140", "#cbbca6", width: 2.0)
    // 右侧小塔
    whaleRect(b, 488.0, 82.0, 26.0, 134.0, "#e7dbc7")
    whaleRect(b, 504.0, 82.0, 10.0, 134.0, "#cdbfaa", opacity: 0.85)
    whaleFill(b, "M 485 82 L 501 48 L 517 82 Z", "#a8b8c8")
    whaleFill(b, "M 501 48 L 501 82 L 517 82 Z", "#8fa2b4", opacity: 0.9)
    for (k in 0..2) {
        whaleRect(b, 495.0, 102.0 + 30.0 * Float64(k), 5.0, 12.0, "#8b9db0", rx: Some(2.5))
    }
    // 低矮城墙与垛口
    whaleRect(b, 326.0, 190.0, 236.0, 42.0, "#e3d6c1")
    whaleRect(b, 326.0, 222.0, 236.0, 10.0, "#c4b39c", opacity: 0.75)
    for (k in 0..9) {
        whaleRect(b, 330.0 + 25.0 * Float64(k), 184.0, 12.0, 10.0, "#dccfba")
    }
    for (k in 0..4) {
        whaleRect(b, 344.0 + 40.0 * Float64(k), 202.0, 9.0, 16.0, "#b6a58e", rx: Some(4.5), opacity: 0.75)
    }
    // 右侧远处米色建筑
    whaleRect(b, 552.0, 152.0, 66.0, 100.0, "#eadcc5", opacity: 0.9)
    whaleRect(b, 552.0, 146.0, 66.0, 8.0, "#cbb99f", opacity: 0.8)
    whaleRect(b, 570.0, 172.0, 8.0, 16.0, "#9b8a72", rx: Some(4.0), opacity: 0.7)
    whaleRect(b, 592.0, 176.0, 8.0, 16.0, "#9b8a72", rx: Some(4.0), opacity: 0.7)
    // 远处蓝灰空气层
    b.rect(x: 320.0, y: 0.0, width: 440.0, height: 290.0).fill("#e7f0f6").opacity(0.14)
}

private func whaleDrawPennants(b: SvgBuilder): Unit {
    whaleLine(b, "M 326 24 C 360 40 400 52 454 66", "#8b7b68", width: 1.6)
    let flags: Array<(String, String)> = [
        ("337,31 350,46 331,42", "#5d93df"),
        ("360,40 372,55 353,50", "#7aa9ea"),
        ("381,47 393,62 374,57", "#4e84d2"),
        ("403,53 414,68 396,63", "#6c9fe6"),
        ("424,58 435,73 417,68", "#5b90da")
    ]
    for ((points, color) in flags) {
        b.polygon(points: points).fill(color).stroke("#eef4fb").strokeWidth(0.8).attr("stroke-opacity", "0.8")
    }
}

private func whaleDrawLantern(b: SvgBuilder): Unit {
    whaleLine(b, "M 444 56 L 444 112", "#5c4b3a", width: 1.4)
    whaleCircle(b, 444.0, 134.0, 28.0, "#ffe7a8", opacity: 0.16)
    whalePaint(b, "M 433 112 L 455 112 L 451 121 L 437 121 Z", "#3c332a")
    whalePaint(b, "M 437 145 L 451 145 L 454 152 L 434 152 Z", "#3c332a")
    whalePaint(
        b,
        "M 437 121 L 451 121 C 456 128 456 138 451 145 L 437 145 C 432 138 432 128 437 121 Z",
        "url(#lanternG)",
        stroke: "#3f3428",
        width: 1.6
    )
    whaleEllipse(b, 444.0, 133.0, 6.0, 9.0, "#fff6d6", opacity: 0.9)
    whaleLine(b, "M 440 122 L 440 144", "#6e5536", width: 1.2, opacity: 0.85)
    whaleLine(b, "M 448 122 L 448 144", "#6e5536", width: 1.2, opacity: 0.85)
    whaleLine(b, "M 444 122 L 444 144", "#6e5536", width: 1.0, opacity: 0.65)
    whaleCircle(b, 444.0, 156.0, 2.2, "#3c332a")
}

private func whaleDrawBanners(b: SvgBuilder): Unit {
    // 左侧白底鲸鱼旗
    whaleLine(b, "M 452 46 L 452 60", "#7a6a58", width: 1.2)
    whalePaint(
        b,
        "M 432 60 C 444 57 460 57 474 60 L 476 104 C 468 110 456 114 446 112 C 438 110 434 108 430 104 Z",
        "#f6f3ec",
        stroke: "#d6cfc2",
        width: 1.2
    )
    whaleLine(b, "M 446 62 C 450 78 448 94 442 108", "#e0d8ca", width: 3.0, opacity: 0.8)
    whaleEllipse(b, 452.0, 83.0, 9.0, 5.5, "#6f9fd8")
    whaleFill(b, "M 460 82 L 468 74 L 466 86 Z", "#6f9fd8")
    whaleEllipse(b, 451.0, 85.0, 5.5, 2.4, "#dce8f5", opacity: 0.8)
    whaleCircle(b, 449.0, 81.0, 1.0, "#f0f4fa")
    whaleLine(b, "M 452 78 C 450 74 454 71 457 73", "#8fb6e8", width: 1.4)
    whaleFill(b, "M 448 79 C 445 76 445 73 448 72 C 449 75 450 77 452 78 Z", "#8fb6e8")
    // 右侧白底飞鱼旗
    whaleLine(b, "M 601 46 L 601 60", "#7a6a58", width: 1.2)
    whalePaint(
        b,
        "M 580 60 C 592 57 608 57 620 60 L 622 102 C 614 110 602 113 592 110 C 586 108 582 106 580 102 Z",
        "#f7f4ed",
        stroke: "#d6cfc2",
        width: 1.2
    )
    whaleLine(b, "M 606 62 C 610 78 609 92 604 106", "#e0d8ca", width: 3.0, opacity: 0.8)
    whaleEllipse(b, 600.0, 84.0, 9.0, 5.5, "#6f9fd8")
    whaleFill(b, "M 608 84 L 617 77 L 616 91 Z", "#6f9fd8")
    whaleFill(b, "M 599 79 L 604 71 L 604 80 Z", "#6f9fd8")
    whaleEllipse(b, 599.0, 86.0, 5.0, 2.2, "#dce8f5", opacity: 0.8)
    whaleCircle(b, 606.0, 82.0, 1.0, "#f0f4fa")
    whaleLine(b, "M 590 95 C 594 93 598 97 602 95 C 606 93 610 97 613 95", "#8fb6e8", width: 1.5)
}

private func whaleDrawCanopy(b: SvgBuilder): Unit {
    // 木梁
    whaleFill(b, "M 520 44 L 744 62 L 744 72 L 520 54 Z", "#7b5535")
    whaleLine(b, "M 522 47 L 742 64", "#b08458", width: 2.0, opacity: 0.8)
    whaleRect(b, 512.0, 46.0, 12.0, 164.0, "#6c482b")
    whaleRect(b, 514.0, 46.0, 3.0, 164.0, "#9a6f45", opacity: 0.8)
    whaleRect(b, 716.0, 58.0, 13.0, 180.0, "#654227")
    whaleRect(b, 719.0, 58.0, 3.0, 180.0, "#93683f", opacity: 0.75)
    whaleFill(b, "M 660 58 L 700 86 L 700 94 L 654 64 Z", "#70502f")
    whaleRect(b, 524.0, 56.0, 192.0, 12.0, "#3a2616", opacity: 0.5)
    // 蓝色顶篷
    whalePaint(
        b,
        "M 506 4 L 622 4 C 612 20 592 32 568 36 C 544 40 520 36 500 28 Z",
        "#5b98da",
        stroke: "#33659f",
        width: 1.2
    )
    whaleLine(b, "M 540 6 C 545 18 542 30 532 36", "#3d75bd", width: 5.0, opacity: 0.8)
    whaleLine(b, "M 576 5 C 580 16 575 28 564 34", "#3d75bd", width: 5.0, opacity: 0.8)
    whaleLine(b, "M 602 5 C 604 14 600 24 590 30", "#3d75bd", width: 4.0, opacity: 0.7)
    whaleLine(b, "M 520 8 C 540 6 560 6 580 8", "#9cc7f4", width: 3.0, opacity: 0.8)
    // 垂下的蓝布条
    whalePaint(
        b,
        "M 487 28 L 513 30 C 517 62 514 104 505 142 C 500 150 492 144 488 130 C 482 100 482 62 487 28 Z",
        "#4e88cf",
        stroke: "#2e5f9f",
        width: 1.2
    )
    whaleLine(b, "M 498 32 C 502 66 500 104 496 138", "#356eb4", width: 4.0, opacity: 0.8)
    whaleLine(b, "M 490 34 C 487 66 488 102 493 130", "#7fb0e8", width: 2.0, opacity: 0.8)
    // 右侧受光白布顶篷
    whalePaint(b, "M 624 4 L 744 4 L 782 34 L 756 56 L 640 46 Z", "#f5efe3", stroke: "#d7cbb8", width: 1.2)
    whaleLine(b, "M 680 6 C 672 20 660 34 648 44", "#d9c9b2", width: 6.0, opacity: 0.7)
    whaleLine(b, "M 720 6 C 712 22 696 38 680 46", "#d9c9b2", width: 6.0, opacity: 0.7)
    whaleFill(b, "M 640 46 L 756 56 L 744 62 L 626 50 Z", "#a58f74", opacity: 0.75)
}

private func whaleDrawLeftStall(b: SvgBuilder): Unit {
    // 暖色墙面
    whaleRect(b, 334.0, 190.0, 146.0, 128.0, "#cdb190", opacity: 0.82)
    whaleRect(b, 334.0, 190.0, 146.0, 14.0, "#a98d6d", opacity: 0.6)
    // 遮阳棚
    whalePaint(
        b,
        "M 344 186 C 380 176 430 170 474 168 L 482 186 C 438 188 386 194 348 204 Z",
        "#efe1c8",
        stroke: "#cdb998",
        width: 1.0
    )
    whaleFill(b, "M 348 204 L 482 186 L 478 196 L 352 212 Z", "#bfa789", opacity: 0.8)
    whaleRect(b, 356.0, 200.0, 7.0, 72.0, "#6f4c30")
    whaleRect(b, 466.0, 190.0, 7.0, 94.0, "#664428")
    // 柜台与木板
    whaleRect(b, 340.0, 284.0, 154.0, 12.0, "#6f4b2c")
    whaleRect(b, 340.0, 284.0, 154.0, 3.0, "#a6784a")
    // 木桶
    whalePaint(
        b,
        "M 350 240 C 342 250 342 272 350 284 L 378 284 C 386 272 386 250 378 240 Z",
        "#8a6038",
        stroke: "#5b3c22",
        width: 1.2
    )
    for (x in [356.0, 363.0, 370.0]) {
        whaleLine(b, "M ${formatSvgNumber(x)} 241 L ${formatSvgNumber(x)} 283", "#6b4726", width: 1.4, opacity: 0.7)
    }
    whaleRect(b, 345.0, 248.0, 38.0, 4.0, "#4d3d2e", rx: Some(2.0))
    whaleRect(b, 347.0, 270.0, 36.0, 4.0, "#4d3d2e", rx: Some(2.0))
    whalePaint(
        b,
        "M 382 248 C 376 256 376 274 382 284 L 406 284 C 412 274 412 256 406 248 Z",
        "#7d5532",
        stroke: "#55371f",
        width: 1.2
    )
    whaleRect(b, 379.0, 256.0, 30.0, 3.5, "#493929", rx: Some(1.5))
    whaleRect(b, 380.0, 274.0, 28.0, 3.5, "#493929", rx: Some(1.5))
    // 水果筐
    whalePaint(b, "M 410 262 L 456 262 L 450 290 L 416 290 Z", "#b98c52", stroke: "#7d5a2e", width: 1.2)
    for (y in [270.0, 278.0, 286.0]) {
        whaleLine(b, "M 412 ${formatSvgNumber(y)} L 453 ${formatSvgNumber(y)}", "#8d693a", width: 1.2, opacity: 0.85)
    }
    let fruit: Array<(Float64, Float64, Float64, String)> = [
        (420.0, 256.0, 6.0, "#f0a24c"), (430.0, 252.0, 6.5, "#e07a3e"),
        (441.0, 255.0, 6.0, "#f2c35c"), (449.0, 258.0, 5.0, "#d95b43"),
        (425.0, 261.0, 5.5, "#e88e3d"), (436.0, 260.0, 5.0, "#f6d27a"),
        (416.0, 260.0, 4.5, "#c94c3c")
    ]
    for ((x, y, r, color) in fruit) {
        whaleCircle(b, x, y, r, color, stroke: "#8f4f24", width: 0.8)
        whaleCircle(b, x - r * 0.35, y - r * 0.35, r * 0.28, "#fff0d0", opacity: 0.8)
    }
    // 绿色蔬菜小筐
    whalePaint(b, "M 370 266 L 402 266 L 398 290 L 374 290 Z", "#aa7f49", stroke: "#74522a", width: 1.2)
    let greens: Array<(Float64, Float64, Float64, String)> = [
        (377.0, 261.0, 5.0, "#7a9a4e"), (387.0, 258.0, 5.5, "#93ad5a"),
        (396.0, 262.0, 4.5, "#6f8e45"), (382.0, 266.0, 4.5, "#86a352")
    ]
    for ((x, y, r, color) in greens) {
        whaleCircle(b, x, y, r, color, stroke: "#4f6a32", width: 0.7)
    }
    // 红布与白边
    whalePaint(
        b,
        "M 398 288 L 430 286 C 432 302 432 314 428 326 C 422 332 414 330 410 324 L 400 304 Z",
        "#b34a3f",
        stroke: "#7e2f28",
        width: 1.2
    )
    whaleLine(b, "M 407 290 C 410 302 412 314 416 326", "#d06a5a", width: 2.5, opacity: 0.8)
    whaleLine(b, "M 423 290 C 424 302 424 314 422 324", "#8f382f", width: 2.0, opacity: 0.8)
    whaleLine(b, "M 402 306 C 408 310 416 312 428 310", "#f1e4d6", width: 1.5, opacity: 0.85)
    whaleLine(b, "M 402 312 C 408 316 416 318 426 316", "#f1e4d6", width: 1.2, opacity: 0.7)
    // 摊底木箱
    whaleRect(b, 344.0, 306.0, 46.0, 18.0, "#73502f", rx: Some(2.0))
    whaleRect(b, 350.0, 300.0, 34.0, 8.0, "#8a623c", rx: Some(2.0))
    whaleLine(b, "M 348 312 L 388 312", "#553a21", width: 1.4, opacity: 0.8)
}

private func whaleDrawRightStall(b: SvgBuilder): Unit {
    // 摊位暗部
    whaleRect(b, 640.0, 96.0, 80.0, 208.0, "#4f3721", opacity: 0.88)
    whaleRect(b, 656.0, 112.0, 38.0, 52.0, "#6d4c2f", opacity: 0.9)
    whaleLine(b, "M 662 122 L 688 122 M 662 136 L 688 136 M 662 150 L 680 150", "#8f6a45", width: 2.0, opacity: 0.7)
    whaleRect(b, 648.0, 168.0, 64.0, 7.0, "#8a6038")
    // 木柱与支架
    whaleRect(b, 704.0, 60.0, 15.0, 198.0, "#6a4629")
    whaleRect(b, 706.0, 60.0, 4.0, 198.0, "#9a6c41", opacity: 0.8)
    whaleRect(b, 714.0, 60.0, 5.0, 198.0, "#4a2f1a", opacity: 0.75)
    whaleFill(b, "M 648 66 L 742 78 L 742 87 L 648 76 Z", "#7a5433")
    whaleFill(b, "M 668 72 L 704 94 L 704 102 L 660 82 Z", "#684528")
    // 挂着的干花串
    whaleLine(b, "M 720 66 C 728 84 738 102 748 124", "#5c4630", width: 1.5)
    let dried: Array<(Float64, Float64, Float64, String)> = [
        (724.0, 80.0, 4.2, "#d8944e"), (729.0, 93.0, 3.6, "#e6b368"),
        (734.0, 105.0, 4.2, "#c97f45"), (739.0, 116.0, 3.2, "#b8693c"),
        (745.0, 126.0, 3.6, "#d8944e")
    ]
    for ((x, y, r, color) in dried) {
        whaleCircle(b, x, y, r, color, stroke: "#8a532d", width: 0.7)
    }
    whaleEllipse(b, 720.0, 88.0, 6.0, 2.6, "#7c8b4a", rotate: -35.0)
    whaleEllipse(b, 738.0, 110.0, 6.0, 2.6, "#6d7f42", rotate: 25.0)
    // 花桶
    whalePaint(b, "M 656 232 L 702 230 L 696 292 L 664 292 Z", "#c3c9cf", stroke: "#7e8790", width: 1.3)
    whaleEllipse(b, 679.0, 231.0, 24.0, 6.0, "#e2e6ea", stroke: "#8a939c", width: 1.0)
    whaleFill(b, "M 662 238 C 660 258 660 274 665 288 L 672 288 C 668 272 668 254 670 238 Z", "#f1f4f7", opacity: 0.7)
    whaleFill(b, "M 686 238 C 690 258 690 276 685 290 L 678 290 C 684 274 684 254 680 238 Z", "#8d97a2", opacity: 0.45)
    whaleLine(b, "M 655 232 C 660 212 698 212 703 230", "#8a7a5c", width: 2.0, opacity: 0.85)
    // 花束枝叶
    let stems: Array<String> = [
        "M 679 230 L 650 182", "M 679 230 L 662 170", "M 679 230 L 678 162",
        "M 679 230 L 692 172", "M 679 230 L 704 184", "M 679 230 L 713 196"
    ]
    for (stem in stems) {
        whaleLine(b, stem, "#6f8f4a", width: 2.2)
    }
    whaleEllipse(b, 660.0, 204.0, 7.0, 3.0, "#7f9a54", rotate: -40.0)
    whaleEllipse(b, 693.0, 206.0, 8.0, 3.4, "#7f9a54", rotate: 35.0)
    whaleEllipse(b, 670.0, 192.0, 6.0, 3.0, "#607d3e", rotate: -20.0)
    whaleEllipse(b, 688.0, 190.0, 6.0, 3.0, "#607d3e", rotate: 20.0)
    whaleCircle(b, 668.0, 186.0, 7.0, "#5f7c3e", opacity: 0.85)
    whaleCircle(b, 696.0, 186.0, 6.5, "#5f7c3e", opacity: 0.85)
    whaleCircle(b, 710.0, 202.0, 6.0, "#6d8a48", opacity: 0.85)
    // 花朵
    let flowers: Array<(Float64, Float64, Float64, String)> = [
        (650.0, 178.0, 7.0, "#f7f2e3"), (657.0, 170.0, 6.0, "#fbf7ec"),
        (664.0, 176.0, 5.0, "#f2e6bd"), (658.0, 187.0, 5.0, "#f6d98c"),
        (674.0, 160.0, 7.0, "#faf5e8"), (682.0, 166.0, 6.0, "#f3d17e"),
        (691.0, 158.0, 5.0, "#fff6dc"), (686.0, 175.0, 5.0, "#eab35f"),
        (700.0, 176.0, 6.0, "#f7e7b4"), (707.0, 186.0, 6.0, "#f0c670"),
        (697.0, 192.0, 5.0, "#fbf3df"), (662.0, 197.0, 6.0, "#e9a85a"),
        (677.0, 187.0, 6.0, "#f7d78a"), (688.0, 201.0, 5.0, "#f2c366"),
        (650.0, 193.0, 5.0, "#e89d52"), (701.0, 205.0, 6.0, "#fff4d6"),
        (711.0, 213.0, 5.0, "#f1bd63"), (666.0, 210.0, 5.0, "#f4c97e")
    ]
    for ((x, y, r, color) in flowers) {
        whaleCircle(b, x, y, r, color, stroke: "#b99155", width: 0.7)
        whaleCircle(b, x, y, r * 0.32, "#dc9a44", opacity: 0.9)
        whaleCircle(b, x - r * 0.28, y - r * 0.3, r * 0.24, "#fffdf4", opacity: 0.9)
    }
    // 右侧小花盆
    whalePaint(b, "M 716 256 L 744 254 L 740 292 L 720 292 Z", "#b9824f", stroke: "#7a522c", width: 1.1)
    whaleCircle(b, 724.0, 250.0, 6.0, "#6f8e4a")
    whaleCircle(b, 734.0, 246.0, 6.5, "#7f9c52")
    whaleCircle(b, 739.0, 256.0, 5.5, "#66853f")
    whaleCircle(b, 726.0, 242.0, 4.2, "#f7df96", stroke: "#b99155", width: 0.7)
    whaleCircle(b, 736.0, 236.0, 4.2, "#fbf2d8", stroke: "#b99155", width: 0.7)
    whaleCircle(b, 744.0, 248.0, 4.0, "#f2c66c", stroke: "#b99155", width: 0.7)
    // 摊位台面
    whaleRect(b, 632.0, 298.0, 112.0, 12.0, "#6b4a2e")
    whaleRect(b, 632.0, 298.0, 112.0, 3.0, "#9c7148", opacity: 0.85)
}

private func whaleDrawStreet(b: SvgBuilder): Unit {
    b.rect(x: 300.0, y: 298.0, width: 540.0, height: 216.0).fill("url(#streetG)")
    whaleEllipse(b, 575.0, 306.0, 240.0, 16.0, "#fdf4e2", opacity: 0.75)
    whaleEllipse(b, 560.0, 402.0, 212.0, 68.0, "#fff7e2", opacity: 0.6)
    whaleEllipse(b, 612.0, 462.0, 160.0, 42.0, "#fffbf0", opacity: 0.42)
    // 地面暖色与冷色斑驳
    let warm: Array<(Float64, Float64, Float64, Float64)> = [
        (455.0, 372.0, 48.0, 8.0), (704.0, 394.0, 38.0, 7.0),
        (400.0, 450.0, 72.0, 10.0), (752.0, 462.0, 60.0, 9.0),
        (470.0, 488.0, 62.0, 8.0), (700.0, 500.0, 52.0, 7.0),
        (540.0, 422.0, 58.0, 8.0)
    ]
    for ((x, y, rx, ry) in warm) {
        whaleEllipse(b, x, y, rx, ry, "#a58f7c", opacity: 0.2)
    }
    let shadows: Array<(Float64, Float64, Float64, Float64)> = [
        (575.0, 438.0, 156.0, 14.0), (660.0, 453.0, 86.0, 9.0),
        (520.0, 462.0, 78.0, 9.0), (450.0, 432.0, 52.0, 7.0),
        (700.0, 420.0, 44.0, 7.0), (500.0, 476.0, 64.0, 8.0)
    ]
    for ((x, y, rx, ry) in shadows) {
        whaleEllipse(b, x, y, rx, ry, "#75697d", opacity: 0.32)
    }
    whaleEllipse(b, 575.0, 440.0, 150.0, 12.0, "#6f6478", opacity: 0.3)
    // 石板缝
    let joints: Array<(String, String)> = [
        ("M 350 352 C 420 348 500 350 570 354 C 630 357 700 352 762 356", "#c4a883"),
        ("M 342 378 C 420 372 500 376 580 380 C 642 382 702 378 770 384", "#c4a883"),
        ("M 338 406 C 420 399 500 402 582 408 C 648 411 708 406 778 412", "#c1a47f"),
        ("M 336 438 C 420 430 504 434 590 440 C 656 444 716 438 786 444", "#bd9f7a"),
        ("M 338 470 C 424 462 510 466 596 472 C 662 476 722 470 790 476", "#b89974"),
        ("M 342 500 C 430 492 518 496 604 502 C 670 506 730 500 796 506", "#b1916d")
    ]
    for ((d, color) in joints) {
        whaleLine(b, d, color, width: 1.6, opacity: 0.5, cap: "butt")
    }
    let breaks: Array<(String, String)> = [
        ("M 380 350 C 402 349 424 349 446 351", "#a88b68"),
        ("M 520 364 C 540 362 560 363 578 366", "#a88b68"),
        ("M 640 390 C 664 392 684 390 704 393", "#a88b68"),
        ("M 430 424 C 456 421 480 423 502 426", "#a88b68"),
        ("M 594 452 C 620 455 644 453 668 456", "#a88b68"),
        ("M 380 480 C 410 477 436 479 462 482", "#a88b68"),
        ("M 660 490 C 682 493 700 491 718 494", "#a88b68")
    ]
    for ((d, color) in breaks) {
        whaleLine(b, d, color, width: 1.8, opacity: 0.55, cap: "butt")
    }
    let glints: Array<String> = [
        "M 470 354 C 494 352 516 352 538 355",
        "M 560 384 C 584 386 606 385 628 388",
        "M 420 440 C 448 436 472 438 496 442",
        "M 610 466 C 634 468 656 466 678 469",
        "M 480 494 C 506 492 530 494 552 497",
        "M 690 414 C 706 416 720 414 734 416"
    ]
    for (d in glints) {
        whaleLine(b, d, "#fff7e6", width: 2.2, opacity: 0.6, cap: "butt")
    }
    let stones: Array<(Float64, Float64, Float64, Float64)> = [
        (392.0, 366.0, 6.0, 2.0), (438.0, 390.0, 5.0, 1.8), (506.0, 370.0, 7.0, 2.0),
        (554.0, 398.0, 5.0, 1.8), (604.0, 372.0, 6.0, 2.0), (478.0, 430.0, 8.0, 2.2),
        (536.0, 452.0, 6.0, 1.8), (628.0, 424.0, 7.0, 2.0), (684.0, 446.0, 5.0, 1.8),
        (446.0, 468.0, 7.0, 2.0), (566.0, 486.0, 8.0, 2.2), (632.0, 490.0, 6.0, 2.0),
        (720.0, 476.0, 5.0, 1.8), (408.0, 502.0, 7.0, 2.0), (748.0, 446.0, 6.0, 1.8)
    ]
    for ((x, y, rx, ry) in stones) {
        whaleEllipse(b, x, y, rx, ry, "#b49a78", opacity: 0.4)
    }
    // 斜射阳光
    whaleFill(b, "M 548 0 L 648 0 L 776 514 L 360 514 Z", "#fff3cd", opacity: 0.09)
    whaleFill(b, "M 590 0 L 636 0 L 704 514 L 470 514 Z", "#fff3cd", opacity: 0.08)
}

// ----------------------------------------------------------------------
// 角色：鲸鱼帽蓝发少女、冬装、米饭碗与跳跃姿态
// ----------------------------------------------------------------------

private func whaleDrawHairBack(b: SvgBuilder): Unit {
    whalePaint(
        b,
        "M 600 176 C 566 180 536 194 506 214 C 476 234 448 254 426 280 C 410 298 400 314 406 328 " +
            "C 414 342 436 338 450 324 C 444 340 452 354 472 356 C 464 366 474 378 496 372 " +
            "C 510 384 532 374 542 356 C 554 344 564 326 572 308 L 600 250 Z",
        "url(#hairG)",
        stroke: "#233a74",
        width: 1.8
    )
    // 高光发束
    whaleFill(b, "M 562 196 C 534 210 508 228 486 248 C 512 238 542 222 570 210 Z", "#8fb9f2", opacity: 0.7)
    whaleFill(b, "M 540 238 C 510 258 480 280 458 304 C 486 296 518 276 550 256 Z", "#6c9ae0", opacity: 0.75)
    whaleFill(b, "M 480 300 C 460 318 446 336 448 350 C 460 350 474 336 490 320 Z", "#9bc2f4", opacity: 0.7)
    whaleFill(b, "M 512 318 C 502 338 504 354 516 362 C 524 350 530 334 532 320 Z", "#86b0ea", opacity: 0.8)
    // 深色发束与分缝
    whaleFill(b, "M 566 214 C 536 232 506 254 484 278 C 510 266 542 246 574 230 Z", "#2c488f", opacity: 0.6)
    whaleFill(b, "M 454 286 C 438 302 426 318 424 332 C 436 330 450 314 464 298 Z", "#2c488f", opacity: 0.55)
    whaleLine(b, "M 596 178 C 560 184 528 200 498 222", "#a9cdf8", width: 2.2, opacity: 0.75)
    whaleLine(b, "M 448 262 C 430 278 416 298 412 314", "#b7d6fb", width: 2.0, opacity: 0.7)
    whaleLine(b, "M 556 200 C 520 226 492 250 470 276", "#243c78", width: 1.2, opacity: 0.75)
    whaleLine(b, "M 530 290 C 512 310 500 330 498 346", "#243c78", width: 1.2, opacity: 0.75)
    whaleLine(b, "M 520 204 C 486 228 458 252 438 278", "#2a458c", width: 1.6, opacity: 0.7)
    whaleLine(b, "M 498 314 C 478 332 458 344 440 348", "#2a458c", width: 1.6, opacity: 0.65)
    whaleLine(b, "M 412 318 C 408 326 414 336 428 338", "#b8d6fa", width: 2.2, opacity: 0.7)
    whaleFill(b, "M 520 340 C 512 354 514 366 526 372 C 530 358 534 344 536 334 Z", "#6f9ade", opacity: 0.75)
    // 右侧后发
    whalePaint(
        b,
        "M 650 188 C 664 200 676 222 674 248 C 672 266 660 282 646 290 " +
            "C 654 272 656 250 652 230 C 650 214 648 198 650 188 Z",
        "#3f5fa9",
        stroke: "#233a74",
        width: 1.5
    )
    whaleLine(b, "M 662 210 C 668 230 666 252 656 272", "#7ea8e8", width: 2.2, opacity: 0.6)
}

private func whaleDrawWhaleTail(b: SvgBuilder): Unit {
    whalePaint(
        b,
        "M 446 380 C 438 366 430 346 420 334 C 416 330 412 332 410 338 C 406 348 400 356 392 360 " +
            "C 382 364 378 370 384 374 C 392 378 404 378 414 376 C 420 375 424 375 426 378 " +
            "C 418 384 408 390 400 394 C 410 400 428 398 440 390 C 446 386 448 383 446 380 Z",
        "url(#tailG)",
        stroke: "#2a4a94",
        width: 1.6
    )
    whalePaint(
        b,
        "M 440 388 C 456 376 478 366 502 364 C 508 364 512 370 510 376 C 508 386 500 394 490 398 " +
            "C 474 402 456 402 442 398 Z",
        "url(#tailG)",
        stroke: "#2a4a94",
        width: 1.6
    )
    whaleLine(b, "M 424 342 C 420 348 414 356 404 362", "#c4ddfd", width: 3.0, opacity: 0.8)
    whaleLine(b, "M 400 392 C 410 394 424 390 436 382", "#7aa5e6", width: 2.0, opacity: 0.8)
    whaleLine(b, "M 452 384 C 468 374 486 368 502 368", "#b5d5fb", width: 3.5, opacity: 0.8)
    whaleLine(b, "M 444 394 C 462 398 482 396 496 388", "#3c60ae", width: 2.5, opacity: 0.6)
}

private func whaleDrawBoots(b: SvgBuilder): Unit {
    // 后腿：浅色小腿 + 深蓝小靴 + 白毛靴口
    whalePaint(
        b,
        "M 562 382 C 556 392 544 400 532 402 C 524 403 520 398 524 393 C 536 385 550 380 562 376 Z",
        "#f6d2b8",
        stroke: "#c08b70",
        width: 1.2
    )
    whalePaint(
        b,
        "M 512 388 C 502 388 494 396 492 406 C 490 414 496 418 504 416 C 514 412 524 406 528 398 " +
            "C 530 392 524 388 512 388 Z",
        "#233363",
        stroke: "#131d3a",
        width: 1.6
    )
    whaleLine(b, "M 502 396 C 498 402 498 408 502 412", "#4c6cb0", width: 2.5, opacity: 0.8)
    whaleCircle(b, 508.0, 394.0, 1.3, "#c2d4f2")
    whaleCircle(b, 513.0, 399.0, 1.0, "#c2d4f2")
    whaleEllipse(b, 521.0, 400.0, 12.0, 9.0, WHALE_FUR_SHADOW)
    let backFluff: Array<(Float64, Float64, Float64)> = [
        (514.0, 395.0, 6.0), (522.0, 392.0, 6.5), (530.0, 395.0, 6.0),
        (516.0, 403.0, 5.5), (526.0, 403.0, 6.0)
    ]
    whaleFluff(b, backFluff, "#f2f4fa")
    whaleCircle(b, 517.0, 393.0, 2.6, "#ffffff", opacity: 0.9)
    // 前腿：小腿 + 白色大毛靴口 + 深蓝靴
    whalePaint(
        b,
        "M 612 378 C 620 386 630 394 640 398 C 648 401 656 398 652 391 C 646 382 634 374 622 370 Z",
        "#f6d2b8",
        stroke: "#c08b70",
        width: 1.2
    )
    whaleEllipse(b, 651.0, 403.0, 19.0, 11.0, WHALE_FUR_SHADOW)
    let frontFluff: Array<(Float64, Float64, Float64)> = [
        (634.0, 396.0, 8.0), (643.0, 391.0, 8.5), (653.0, 389.0, 8.5), (662.0, 393.0, 8.0),
        (668.0, 399.0, 7.5), (641.0, 403.0, 7.5), (651.0, 405.0, 8.0), (661.0, 404.0, 7.5),
        (630.0, 402.0, 5.0)
    ]
    whaleFluff(b, frontFluff, "#f3f5fb")
    whaleCircle(b, 640.0, 390.0, 3.0, "#ffffff", opacity: 0.9)
    whaleCircle(b, 651.0, 387.0, 3.0, "#ffffff", opacity: 0.9)
    whaleCircle(b, 660.0, 392.0, 2.5, "#ffffff", opacity: 0.9)
    whalePaint(
        b,
        "M 636 404 C 628 412 624 424 630 434 C 636 442 648 444 658 438 C 668 430 676 416 676 406 " +
            "C 676 398 668 394 660 396 C 650 398 642 400 636 404 Z",
        "#263a72",
        stroke: "#13203f",
        width: 1.8
    )
    whaleFill(b, "M 632 430 C 638 440 650 442 658 436 C 650 440 640 438 634 428 Z", "#16264f", opacity: 0.7)
    whaleLine(b, "M 664 404 C 668 410 666 420 660 428", "#4d6db2", width: 3.0, opacity: 0.7)
    whaleLine(b, "M 646 402 C 654 398 664 398 670 402", "#3c5ca4", width: 2.5)
    whaleLine(b, "M 632 430 C 640 436 648 438 656 436", "#8ea3cc", width: 3.0, opacity: 0.85)
}

private func whaleDrawCoat(b: SvgBuilder): Unit {
    // 大衣/裙摆
    whalePaint(
        b,
        "M 556 280 C 538 286 524 300 512 316 C 496 334 482 350 474 362 C 468 372 478 382 496 387 " +
            "C 522 396 552 402 580 402 C 610 404 640 396 656 384 C 670 374 676 358 672 342 " +
            "C 668 322 654 304 638 292 C 620 278 582 272 556 280 Z",
        "url(#coatG)",
        stroke: "#13214c",
        width: 2.2
    )
    whaleFill(b, "M 558 290 C 540 300 522 322 506 342 C 524 332 546 318 566 306 Z", "#162a5e", opacity: 0.55)
    whaleLine(b, "M 530 316 C 510 336 492 356 484 368", "#4d70b8", width: 4.0, opacity: 0.6)
    whaleLine(b, "M 642 306 C 656 320 662 340 658 360", "#4a6cb2", width: 3.5, opacity: 0.55)
    whaleLine(b, "M 610 284 C 628 292 644 306 654 324", "#4a6cb2", width: 3.0, opacity: 0.5)
    // 裙边海浪纹
    whaleLine(
        b,
        "M 492 358 C 512 372 540 382 570 386 C 602 390 630 386 654 374",
        "#a6cdf8",
        width: 3.0,
        opacity: 0.9
    )
    let curls: Array<String> = [
        "M 512 364 C 508 358 516 354 520 359 C 523 364 517 368 513 366",
        "M 536 374 C 532 367 541 363 545 368 C 548 374 541 378 537 375",
        "M 562 382 C 558 375 568 371 572 376 C 575 382 567 386 563 383",
        "M 590 384 C 586 377 596 373 600 378 C 603 384 595 388 591 385",
        "M 618 381 C 614 374 624 370 628 375 C 631 381 623 385 619 382",
        "M 644 372 C 640 365 650 361 654 366 C 657 372 649 376 645 373"
    ]
    for (d in curls) {
        whaleLine(b, d, "#8fc0f4", width: 3.2, opacity: 0.9)
    }
    // 雪花纹
    let flakes: Array<(Float64, Float64, Float64)> = [
        (560.0, 310.0, 7.0), (538.0, 336.0, 6.0), (584.0, 330.0, 6.5), (610.0, 318.0, 6.0),
        (570.0, 354.0, 5.5), (624.0, 344.0, 5.5), (598.0, 360.0, 5.0), (630.0, 325.0, 5.0),
        (550.0, 292.0, 5.5), (520.0, 350.0, 5.0)
    ]
    for ((cx, cy, r) in flakes) {
        whaleSnowflake(b, cx, cy, r)
    }
    // 白毛口袋
    whaleEllipse(b, 552.0, 339.0, 18.0, 9.0, "#c6d2e6")
    let pocketFluff: Array<(Float64, Float64, Float64)> = [
        (540.0, 336.0, 6.0), (548.0, 332.0, 6.0), (557.0, 332.0, 6.0),
        (565.0, 336.0, 5.5), (544.0, 342.0, 5.0), (553.0, 344.0, 5.5), (561.0, 342.0, 5.0)
    ]
    whaleFluff(b, pocketFluff, "#f4f6fb")
    whaleLine(b, "M 540 339 C 548 345 560 345 567 339", "#cfdaeb", width: 1.6, opacity: 0.8)
    // 前襟白毛滚边
    whaleLine(b, "M 602 300 C 610 320 616 346 620 382", "#cbd8ee", width: 9.0)
    whaleLine(b, "M 602 300 C 610 320 616 346 620 382", "#eef3fb", width: 6.0)
    let buttons: Array<(Float64, Float64)> = [
        (606.0, 312.0), (609.0, 324.0), (612.0, 336.0), (615.0, 348.0), (617.0, 360.0), (619.0, 372.0)
    ]
    for ((x, y) in buttons) {
        whaleCircle(b, x, y, 1.8, "#6f9fe0")
    }
}

private func whaleDrawHemFur(b: SvgBuilder): Unit {
    whaleLine(
        b,
        "M 478 362 C 494 376 522 388 554 396 C 588 404 622 400 646 388 C 660 381 668 370 673 356",
        "#b6c4dc",
        width: 23.0
    )
    whaleLine(
        b,
        "M 476 360 C 492 374 520 386 554 393 C 588 400 620 397 644 386 C 658 380 667 369 672 356",
        "#f1f4fb",
        width: 18.0
    )
    let bumps: Array<(Float64, Float64, Float64)> = [
        (484.0, 365.0, 10.0), (498.0, 373.0, 10.5), (514.0, 380.0, 11.0), (532.0, 386.0, 11.5),
        (552.0, 391.0, 12.0), (573.0, 395.0, 12.0), (595.0, 396.0, 12.0), (617.0, 394.0, 11.5),
        (637.0, 388.0, 11.0), (653.0, 380.0, 10.5), (666.0, 369.0, 10.0), (673.0, 357.0, 9.5)
    ]
    whaleFluff(b, bumps, "#f4f6fc")
    let drops: Array<(Float64, Float64, Float64)> = [
        (500.0, 383.0, 6.0), (524.0, 393.0, 6.0), (550.0, 400.0, 6.0),
        (578.0, 404.0, 6.5), (606.0, 402.0, 6.0), (632.0, 396.0, 6.0),
        (652.0, 388.0, 5.5), (668.0, 376.0, 5.0)
    ]
    whaleFluff(b, drops, "#eef2fa")
    whaleLine(b, "M 520 380 C 546 390 574 394 602 392", "#ffffff", width: 3.0, opacity: 0.9)
    whaleLine(b, "M 626 386 C 644 380 658 368 665 356", "#ffffff", width: 2.5, opacity: 0.85)
    whaleLine(b, "M 498 376 C 520 386 546 394 574 398", "#c6d2e6", width: 2.0, opacity: 0.65)
    whaleLine(b, "M 612 399 C 632 394 648 386 660 374", "#c6d2e6", width: 2.0, opacity: 0.65)
    // 绒毛小弧线
    let ticks: Array<String> = [
        "M 508 379 C 510 384 514 386 518 386",
        "M 534 389 C 537 394 542 396 546 395",
        "M 566 399 C 570 403 574 404 578 403",
        "M 594 400 C 598 404 602 405 606 403",
        "M 624 394 C 628 397 632 397 636 395",
        "M 650 382 C 653 385 657 384 660 381"
    ]
    for (d in ticks) {
        whaleLine(b, d, "#c5d1e4", width: 1.5, opacity: 0.8)
    }
}

private func whaleDrawCollar(b: SvgBuilder): Unit {
    whaleFill(
        b,
        "M 538 266 C 554 258 584 254 610 256 C 630 258 646 264 654 272 C 664 282 662 292 650 298 " +
            "C 634 306 606 308 584 304 C 562 302 544 292 536 280 Z",
        "#c2cfe3"
    )
    let puffs: Array<(Float64, Float64, Float64)> = [
        (543.0, 272.0, 11.0), (554.0, 265.0, 11.0), (568.0, 261.0, 12.0), (584.0, 261.0, 12.0),
        (600.0, 264.0, 12.0), (615.0, 268.0, 11.0), (628.0, 273.0, 10.0), (640.0, 280.0, 9.0),
        (548.0, 282.0, 10.0), (562.0, 279.0, 10.0), (578.0, 280.0, 10.0), (594.0, 282.0, 10.0),
        (610.0, 286.0, 9.0), (624.0, 290.0, 8.0), (636.0, 293.0, 7.0)
    ]
    whaleFluff(b, puffs, "#f1f3fa")
    let soft: Array<(Float64, Float64, Float64)> = [
        (552.0, 260.0, 3.0), (570.0, 256.0, 3.5), (588.0, 255.0, 3.5),
        (605.0, 258.0, 3.0), (622.0, 264.0, 2.5)
    ]
    whaleFluff(b, soft, "#ffffff")
    let shades: Array<(Float64, Float64, Float64)> = [
        (560.0, 288.0, 5.0), (584.0, 290.0, 5.0), (608.0, 294.0, 5.0), (630.0, 298.0, 4.5)
    ]
    whaleFluff(b, shades, "#c8d4e7")
    // 领口蓝蝴蝶结与米色胸针
    whalePaint(b, "M 607 270 C 598 262 590 264 592 272 C 594 278 602 278 607 274 Z", "#35549c", stroke: "#1e3268", width: 1.2)
    whalePaint(b, "M 609 270 C 618 262 626 264 624 272 C 622 278 614 278 609 274 Z", "#2c488c", stroke: "#1e3268", width: 1.2)
    whaleCircle(b, 608.0, 272.0, 4.2, "#1f356e", stroke: "#13224a", width: 1.0)
    whaleCircle(b, 608.0, 271.0, 3.0, "#f0e2b6", stroke: "#b59a5c", width: 0.9)
    whaleCircle(b, 607.0, 270.0, 1.1, "#fff8e2")
}

private func whaleDrawSleeveAndBowl(b: SvgBuilder): Unit {
    // 袖子
    whalePaint(
        b,
        "M 568 286 C 584 292 598 300 610 306 C 618 310 624 318 626 328 C 620 336 606 340 594 336 " +
            "C 578 332 564 320 560 304 C 558 296 562 290 568 286 Z",
        "url(#coatG)",
        stroke: "#13214c",
        width: 2.0
    )
    whaleSnowflake(b, 585.0, 313.0, 5.0)
    whaleLine(b, "M 578 298 C 592 304 604 312 610 322", "#4d6eb5", width: 3.0, opacity: 0.55)
    // 白毛袖口
    whaleEllipse(b, 613.0, 323.0, 18.0, 16.0, "#c0cde2")
    whaleEllipse(b, 614.0, 321.0, 17.0, 15.0, "#f1f4fb")
    let cuffFluff: Array<(Float64, Float64, Float64)> = [
        (600.0, 314.0, 8.0), (608.0, 307.0, 8.5), (618.0, 305.0, 8.5), (627.0, 309.0, 8.0),
        (630.0, 318.0, 8.0), (626.0, 327.0, 7.5), (616.0, 332.0, 7.5), (605.0, 330.0, 7.5),
        (598.0, 323.0, 7.0)
    ]
    whaleFluff(b, cuffFluff, "#f5f7fc")
    whaleCircle(b, 610.0, 309.0, 3.2, "#ffffff", opacity: 0.9)
    whaleCircle(b, 621.0, 307.0, 2.8, "#ffffff", opacity: 0.9)
    whaleLine(b, "M 602 327 C 606 334 614 337 622 334", "#c6d2e6", width: 2.2, opacity: 0.75)
    // 米饭堆
    whalePaint(
        b,
        "M 610 288 C 608 280 614 272 624 270 C 624 262 634 256 644 258 C 650 250 662 246 672 250 " +
            "C 680 246 692 250 696 258 C 706 260 712 268 712 278 C 712 284 708 290 702 292 " +
            "C 686 298 660 300 638 296 C 624 294 614 292 610 288 Z",
        "url(#riceG)",
        stroke: "#cbd5e2",
        width: 1.3
    )
    let ricePuffs: Array<(Float64, Float64, Float64)> = [
        (632.0, 264.0, 7.0), (646.0, 254.0, 7.0), (662.0, 250.0, 7.0), (678.0, 252.0, 6.5),
        (692.0, 258.0, 6.5), (702.0, 268.0, 6.0), (628.0, 278.0, 6.0), (644.0, 272.0, 7.0),
        (660.0, 268.0, 7.0), (676.0, 266.0, 7.0), (690.0, 272.0, 6.5), (700.0, 280.0, 5.5),
        (636.0, 286.0, 5.5), (654.0, 282.0, 6.0), (672.0, 280.0, 6.0), (688.0, 286.0, 5.5)
    ]
    whaleFluff(b, ricePuffs, "#ffffff")
    whaleLine(b, "M 624 272 C 632 264 642 260 652 260", "#cdd8e6", width: 1.6, opacity: 0.75)
    whaleLine(b, "M 660 256 C 670 252 680 254 688 260", "#cdd8e6", width: 1.6, opacity: 0.7)
    whaleLine(b, "M 644 276 C 654 270 664 268 674 270", "#d6dfeb", width: 1.5, opacity: 0.7)
    whaleLine(b, "M 680 270 C 690 268 698 272 704 278", "#d6dfeb", width: 1.5, opacity: 0.7)
    whaleLine(b, "M 634 290 C 654 296 682 296 698 290", "#c7d2e1", width: 1.8, opacity: 0.7)
    // 米粒纹理
    let grains: Array<String> = [
        "M 628 272 C 632 270 635 271 637 273", "M 640 263 C 644 261 648 262 650 264",
        "M 654 256 C 658 254 662 255 664 257", "M 668 258 C 672 256 676 257 678 259",
        "M 684 262 C 688 260 692 262 694 265", "M 698 272 C 701 270 704 272 705 275",
        "M 634 281 C 638 279 642 280 644 282", "M 648 276 C 652 274 656 275 658 278",
        "M 662 272 C 666 270 670 271 672 274", "M 678 276 C 682 274 686 276 688 279",
        "M 692 283 C 695 281 698 283 699 286", "M 640 289 C 644 287 648 288 650 290",
        "M 658 286 C 662 284 666 285 668 288", "M 674 288 C 678 286 682 287 684 290",
        "M 688 291 C 691 289 694 290 696 292", "M 654 264 C 658 262 661 263 663 265"
    ]
    for (d in grains) {
        whaleLine(b, d, "#d5deea", width: 1.5, opacity: 0.9)
    }
    whaleLine(b, "M 622 276 C 630 268 642 264 654 262", "#dde5ef", width: 1.8, opacity: 0.7)
    whaleLine(b, "M 668 260 C 678 258 688 262 696 268", "#dde5ef", width: 1.8, opacity: 0.7)
    // 碗身
    whalePaint(
        b,
        "M 605 284 C 607 300 619 315 638 322 C 654 327 678 327 694 321 C 702 312 708 298 709 284 " +
            "C 692 292 622 292 605 284 Z",
        "url(#bowlG)",
        stroke: "#5f6875",
        width: 1.6
    )
    // 碗足
    whalePaint(
        b,
        "M 636 322 C 645 326 675 326 691 321 L 695 331 C 676 336 648 335 630 329 Z",
        "#a9b2c1",
        stroke: "#5c6472",
        width: 1.4
    )
    whaleLine(b, "M 645 325 C 655 327 670 327 682 324", "#f2f5fa", width: 2.0, opacity: 0.8)
    // 碗沿
    whaleEllipse(b, 657.0, 284.0, 52.0, 9.0, "#aeb7c5", stroke: "#5f6875", width: 1.5)
    whaleLine(b, "M 608 286 C 628 298 688 298 708 286", "#eef2f8", width: 3.2, opacity: 0.85)
    whaleLine(b, "M 610 283 C 620 287 634 290 648 291", "#ffffff", width: 2.2, opacity: 0.8)
    // 金属高光
    whaleLine(b, "M 616 292 C 622 304 632 314 642 319", "#ffffff", width: 4.5, opacity: 0.75)
    whaleLine(b, "M 640 296 C 643 308 647 318 652 323", "#f5f8fc", width: 3.5, opacity: 0.6)
    whaleLine(b, "M 664 296 C 666 310 667 320 668 326", "#5d6674", width: 5.0, opacity: 0.45)
    whaleLine(b, "M 686 294 C 684 306 680 318 674 325", "#eef2f8", width: 4.0, opacity: 0.6)
    whaleLine(b, "M 702 292 C 700 304 694 316 686 322", "#4e5664", width: 3.0, opacity: 0.5)
    whaleLine(b, "M 636 319 C 654 325 676 325 692 319", "#6d7684", width: 2.0, opacity: 0.5)
    // 持碗的手
    whalePaint(
        b,
        "M 628 310 C 634 304 644 303 650 307 C 655 312 655 320 650 325 C 644 330 634 330 627 326 " +
            "C 622 321 622 315 628 310 Z",
        "#f9d8bf",
        stroke: "#bd8568",
        width: 1.4
    )
    whaleEllipse(b, 634.0, 309.0, 5.5, 3.6, "#fbe0ca", stroke: "#bd8568", width: 1.1, rotate: -20.0)
    whaleLine(b, "M 630 314 C 626 316 624 319 625 322", "#bd8568", width: 1.2, opacity: 0.9)
    whaleLine(b, "M 633 320 C 629 322 627 326 629 329", "#bd8568", width: 1.2, opacity: 0.9)
    whaleLine(b, "M 639 326 C 637 328 636 331 638 333", "#bd8568", width: 1.2, opacity: 0.9)
    whaleLine(b, "M 626 322 C 632 328 642 331 650 326", "#e9b99a", width: 1.8, opacity: 0.5)
}

private func whaleDrawFaceAndHair(b: SvgBuilder): Unit {
    // 脸
    whalePaint(
        b,
        "M 587 206 C 582 222 588 240 600 252 C 611 261 628 261 640 252 C 652 242 657 222 653 204 " +
            "C 648 190 634 182 618 182 C 602 182 591 191 587 206 Z",
        "url(#faceG)",
        stroke: "#c98f76",
        width: 1.5
    )
    // 腮红
    whaleEllipse(b, 588.0, 242.0, 8.0, 4.5, "#ff93a3", opacity: 0.42)
    whaleEllipse(b, 647.0, 241.0, 7.0, 4.0, "#ff93a3", opacity: 0.42)
    // 左眼
    whaleEllipse(b, 596.0, 218.0, 10.5, 12.5, "#fffdfb", stroke: "#2b2a44", width: 1.4)
    whaleEllipse(b, 597.0, 220.0, 8.5, 10.5, "url(#irisG)", stroke: "#1c3d7a", width: 1.0)
    whaleEllipse(b, 597.0, 221.0, 3.6, 5.2, "#11204a")
    whaleEllipse(b, 597.0, 227.5, 5.5, 3.0, "#a9dcff", opacity: 0.75)
    whaleEllipse(b, 597.0, 212.0, 8.0, 3.5, "#17336e", opacity: 0.35)
    whaleCircle(b, 591.5, 212.5, 3.4, "#ffffff")
    whaleCircle(b, 600.5, 225.0, 1.7, "#ffffff", opacity: 0.9)
    whaleCircle(b, 594.0, 229.0, 1.2, "#cfe8ff")
    whaleLine(b, "M 584 214 C 588 204 603 202 609 213", "#24223a", width: 3.3)
    whaleLine(b, "M 585 209 L 581 204", "#24223a", width: 2.4)
    whaleLine(b, "M 588 205 L 585 201", "#24223a", width: 2.0)
    whaleLine(b, "M 588 230 C 593 233 600 233 606 230", "#8a5a62", width: 1.0, opacity: 0.55)
    // 右眼
    whaleEllipse(b, 635.0, 221.0, 10.0, 12.0, "#fffdfb", stroke: "#2b2a44", width: 1.4)
    whaleEllipse(b, 636.0, 223.0, 8.2, 10.0, "url(#irisG)", stroke: "#1c3d7a", width: 1.0)
    whaleEllipse(b, 636.0, 224.0, 3.5, 5.0, "#11204a")
    whaleEllipse(b, 636.0, 230.0, 5.2, 2.8, "#a9dcff", opacity: 0.75)
    whaleEllipse(b, 636.0, 215.0, 7.5, 3.2, "#17336e", opacity: 0.35)
    whaleCircle(b, 630.5, 215.5, 3.1, "#ffffff")
    whaleCircle(b, 639.0, 228.0, 1.6, "#ffffff", opacity: 0.9)
    whaleLine(b, "M 624 217 C 629 207 643 206 648 216", "#24223a", width: 3.1)
    whaleLine(b, "M 646 211 L 650 207", "#24223a", width: 2.2)
    whaleLine(b, "M 626 233 C 631 236 638 236 643 233", "#8a5a62", width: 1.0, opacity: 0.55)
    // 眉毛
    whaleLine(b, "M 586 200 C 593 196 603 196 609 200", "#3c4d88", width: 1.9, opacity: 0.85)
    whaleLine(b, "M 625 201 C 632 197 641 198 648 203", "#3c4d88", width: 1.9, opacity: 0.85)
    // 鼻子
    whaleLine(b, "M 614 226 C 616 228 616 229 614 230", "#d69b84", width: 1.4)
    // 张嘴笑
    whalePaint(
        b,
        "M 603 235 C 609 232 617 233 623 237 C 623 245 617 251 610 252 C 604 252 600 245 603 235 Z",
        "#9e3c48",
        stroke: "#6e2734",
        width: 1.5
    )
    whaleEllipse(b, 611.0, 248.0, 6.0, 3.8, "#f08a96")
    whaleFill(b, "M 604 236 C 609 234 617 235 622 238 L 621 240 C 616 237 609 237 605 239 Z", "#fff8f4")
    whaleLine(b, "M 605 250 C 608 253 614 253 617 250", "#e9a0a8", width: 1.2, opacity: 0.7)
    // 左鬓发
    whalePaint(
        b,
        "M 566 176 C 558 196 560 220 568 238 C 574 250 584 256 590 254 C 580 244 576 226 579 208 " +
            "C 581 196 586 186 592 180 Z",
        "#3d5aa8",
        stroke: "#22386f",
        width: 1.5
    )
    whaleLine(b, "M 570 190 C 567 204 570 220 576 232", "#7ea8e8", width: 2.5, opacity: 0.75)
    // 右鬓发与垂落在肩头的发尾
    whalePaint(
        b,
        "M 650 180 C 662 194 668 214 664 234 C 660 248 652 256 644 258 C 650 244 651 224 646 206 " +
            "C 644 196 640 188 636 184 Z",
        "#36529e",
        stroke: "#22386f",
        width: 1.5
    )
    whaleLine(b, "M 653 192 C 659 206 659 222 655 236", "#7ea8e8", width: 2.5, opacity: 0.75)
    whalePaint(
        b,
        "M 648 256 C 656 272 654 288 644 300 C 638 306 628 306 624 300 C 634 296 642 282 644 264 Z",
        "#3b59a6",
        stroke: "#22386f",
        width: 1.4
    )
    whaleLine(b, "M 646 268 C 648 280 644 292 636 299", "#6f9ade", width: 2.0, opacity: 0.7)
    // 刘海
    whalePaint(
        b,
        "M 566 174 C 582 164 604 160 626 162 C 646 164 660 172 668 186 C 664 198 658 206 650 210 " +
            "C 650 200 646 190 638 184 C 638 194 634 202 628 208 C 626 196 620 186 610 180 " +
            "C 612 190 608 200 602 206 C 600 194 594 184 584 180 C 586 188 582 198 576 204 " +
            "C 572 194 568 184 566 174 Z",
        "#3c5bac",
        stroke: "#243c78",
        width: 1.7
    )
    whaleLine(b, "M 586 172 C 600 166 622 166 638 172", "#84afe8", width: 4.0, opacity: 0.6)
    whaleLine(b, "M 570 180 C 574 188 578 196 576 204", "#84afe8", width: 2.4, opacity: 0.55)
    whaleLine(b, "M 600 178 C 604 188 604 196 602 204", "#2c468c", width: 2.4, opacity: 0.7)
    whaleLine(b, "M 626 180 C 630 188 630 196 628 206", "#2c468c", width: 2.4, opacity: 0.7)
    whaleLine(b, "M 650 184 C 655 194 652 202 650 208", "#84afe8", width: 2.2, opacity: 0.55)
    whaleLine(b, "M 612 170 C 622 170 634 172 644 178", "#9cc0f2", width: 2.2, opacity: 0.6)
    whaleLine(b, "M 614 180 C 612 186 612 190 614 194", "#2c468c", width: 1.5, opacity: 0.7)
}

private func whaleDrawHoodTrim(b: SvgBuilder): Unit {
    // 白毛滚边阴影层
    whaleLine(
        b,
        "M 479 196 C 500 183 522 167 548 157 C 576 147 604 143 630 151 C 648 157 661 171 665 191",
        "#b7c4dc",
        width: 19.0
    )
    whaleLine(
        b,
        "M 479 194 C 500 181 522 165 548 155 C 576 145 604 141 630 149 C 648 155 661 169 665 189",
        WHALE_FUR,
        width: 15.0
    )
    let trimPuffs: Array<(Float64, Float64, Float64)> = [
        (480.0, 194.0, 9.0), (492.0, 187.0, 9.0), (505.0, 179.0, 9.5), (520.0, 170.0, 9.5),
        (536.0, 162.0, 10.0), (553.0, 156.0, 10.0), (571.0, 151.0, 10.0), (589.0, 148.0, 10.0),
        (607.0, 147.0, 10.0), (624.0, 149.0, 10.0), (640.0, 154.0, 9.5), (653.0, 163.0, 9.5),
        (661.0, 176.0, 9.0), (665.0, 190.0, 8.5)
    ]
    whaleFluff(b, trimPuffs, "#f6f8fd")
    let trimDrops: Array<(Float64, Float64, Float64)> = [
        (470.0, 197.0, 8.0), (484.0, 204.0, 6.0), (497.0, 190.0, 5.5), (516.0, 181.0, 5.5),
        (538.0, 172.0, 5.5), (562.0, 165.0, 5.5), (588.0, 160.0, 5.5), (614.0, 159.0, 5.5),
        (638.0, 164.0, 5.5), (654.0, 175.0, 5.0), (663.0, 187.0, 4.5)
    ]
    whaleFluff(b, trimDrops, "#eef2fa")
    whaleLine(
        b,
        "M 500 172 C 530 158 570 146 606 146 C 632 146 650 156 660 170",
        "#d3ddee",
        width: 2.2,
        opacity: 0.7
    )
    whaleLine(b, "M 494 187 C 512 175 532 163 554 155", "#ffffff", width: 3.0, opacity: 0.9)
    whaleLine(b, "M 596 143 C 614 143 632 148 646 158", "#ffffff", width: 2.6, opacity: 0.85)
}

private func whaleDrawHoodAndFace(b: SvgBuilder): Unit {
    // 鲸鱼帽尾鳍
    whalePaint(
        b,
        "M 482 158 C 470 146 462 132 460 116 C 452 124 446 130 438 134 C 430 132 422 132 416 136 " +
            "C 418 146 428 152 442 154 C 438 162 428 168 420 170 C 430 178 448 178 464 172 " +
            "C 474 168 480 162 482 158 Z",
        "url(#tailG)",
        stroke: "#1f3a74",
        width: 1.8
    )
    whaleLine(b, "M 466 126 C 466 138 470 148 478 156", "#a9cef8", width: 3.0, opacity: 0.8)
    whaleLine(b, "M 424 170 C 436 170 450 166 462 160", "#2d4d99", width: 2.0, opacity: 0.6)
    // 鲸鱼帽主体
    whalePaint(
        b,
        "M 478 198 C 474 170 484 140 502 124 C 520 108 546 98 574 98 C 604 98 630 112 648 134 " +
            "C 660 150 662 170 654 186 C 646 198 630 202 612 198 L 540 198 C 512 202 490 204 478 198 Z",
        "url(#hoodG)",
        stroke: "#22417e",
        width: 2.2
    )
    whaleFill(b, "M 480 192 C 496 176 520 164 552 160 C 530 176 510 192 488 200 Z", "#24458c", opacity: 0.55)
    whaleFill(
        b,
        "M 506 122 C 524 106 550 98 576 100 C 598 102 618 110 634 124 C 614 114 592 110 570 112 " +
            "C 546 114 524 120 506 122 Z",
        "#b4d6fc", opacity: 0.6)
    whaleEllipse(b, 540.0, 116.0, 16.0, 6.0, "#d6eaff", opacity: 0.35, rotate: -20.0)
    // 鲸鱼眼睛与腮红
    whaleEllipse(b, 585.0, 124.0, 4.6, 6.6, "#1a2744", rotate: -10.0)
    whaleCircle(b, 583.4, 121.4, 1.3, "#e8f2ff")
    whaleEllipse(b, 570.0, 136.0, 6.0, 3.5, "#f5a3ad", opacity: 0.9, rotate: -15.0)
    whaleLine(b, "M 632 146 C 640 151 648 151 653 145", "#1d3a72", width: 2.0, opacity: 0.8)
    // 喷水小芽
    whalePaint(b, "M 547 106 C 544 96 545 86 550 78 C 554 86 555 96 553 106 Z", "#5e90d9", stroke: "#2c4f96", width: 1.3)
    whaleEllipse(b, 541.0, 81.0, 10.0, 9.0, "#7fb4ee", stroke: "#2c4f96", width: 1.3, rotate: -25.0)
    whaleEllipse(b, 538.0, 78.0, 4.2, 2.6, "#cfe5ff", opacity: 0.7, rotate: -25.0)
    whaleEllipse(b, 564.0, 77.0, 13.0, 11.0, "#6aa3e4", stroke: "#2c4f96", width: 1.3, rotate: -20.0)
    whaleEllipse(b, 561.0, 72.0, 5.0, 3.0, "#cfe5ff", opacity: 0.7, rotate: -20.0)
    // 脸与头发
    whaleDrawFaceAndHair(b)
    // 帽口白毛饰边
    whaleDrawHoodTrim(b)
    // 鲸鱼鳍（压在白毛边上）
    whalePaint(
        b,
        "M 568 158 C 556 152 540 156 528 168 C 520 178 520 190 528 194 C 540 198 558 190 568 178 " +
            "C 574 170 574 163 568 158 Z",
        "#3f6fc9",
        stroke: "#1f3d7a",
        width: 2.0
    )
    whaleLine(b, "M 560 162 C 552 162 542 168 535 176", "#9fc8f8", width: 3.0, opacity: 0.8)
    whaleLine(b, "M 522 180 C 524 191 536 197 548 191", "#f2f5fb", width: 4.0)
    let flipperFur: Array<(Float64, Float64, Float64)> = [
        (526.0, 189.0, 4.0), (535.0, 194.0, 4.5), (545.0, 191.0, 3.5)
    ]
    whaleFluff(b, flipperFur, "#f6f8fd")
    whaleLine(b, "M 570 160 C 560 154 546 156 534 166", "#a9cef8", width: 2.0, opacity: 0.7)
    // 蓝蝴蝶结与毛球
    whalePaint(b, "M 549 199 C 540 189 530 190 528 197 C 527 203 538 207 549 203 Z", "#5f8fe0", stroke: "#27478a", width: 1.5)
    whalePaint(b, "M 549 199 C 558 189 568 190 570 196 C 571 203 560 207 549 203 Z", "#4f7fd4", stroke: "#27478a", width: 1.5)
    whaleLine(b, "M 535 194 C 540 193 544 195 546 198", "#a9c8f8", width: 2.0, opacity: 0.75)
    whaleLine(b, "M 558 194 C 562 193 565 195 566 198", "#a9c8f8", width: 2.0, opacity: 0.75)
    whaleCircle(b, 549.0, 200.0, 4.6, "#8bb6f2", stroke: "#27478a", width: 1.3)
    whaleCircle(b, 549.0, 200.0, 2.1, "#f5e4b0", stroke: "#b99c5e", width: 0.8)
    whaleLine(b, "M 546 206 L 541 213", "#cfd9ea", width: 1.5)
    whaleEllipse(b, 541.0, 223.0, 11.0, 11.0, "#bccae0")
    whaleCircle(b, 540.0, 222.0, 11.0, "#eef1f8")
    let leftPom: Array<(Float64, Float64, Float64)> = [
        (533.0, 216.0, 4.5), (540.0, 213.0, 4.5), (547.0, 216.0, 4.5),
        (533.0, 226.0, 4.5), (540.0, 232.0, 4.5), (547.0, 227.0, 4.5)
    ]
    whaleFluff(b, leftPom, "#f7f9fd")
    whaleCircle(b, 536.0, 217.0, 2.5, "#ffffff", opacity: 0.9)
    whaleLine(b, "M 531 226 C 534 233 543 236 549 231", "#c4d1e6", width: 2.0, opacity: 0.7)
    whaleEllipse(b, 663.0, 213.0, 10.0, 10.0, "#bccae0")
    whaleCircle(b, 662.0, 212.0, 10.0, "#eef1f8")
    let rightPom: Array<(Float64, Float64, Float64)> = [
        (656.0, 207.0, 4.0), (662.0, 204.0, 4.0), (668.0, 207.0, 4.0),
        (656.0, 216.0, 4.0), (662.0, 221.0, 4.0), (668.0, 217.0, 4.0)
    ]
    whaleFluff(b, rightPom, "#f7f9fd")
    whaleCircle(b, 658.0, 207.0, 2.2, "#ffffff", opacity: 0.9)
}

// ----------------------------------------------------------------------
// 前景：黑幕、兜帽内侧、金十字/珠链/流苏
// ----------------------------------------------------------------------

private func whaleDrawLeftCurtain(b: SvgBuilder): Unit {
    whalePaint(
        b,
        "M 0 0 L 336 0 C 348 42 346 84 334 126 C 322 166 326 206 342 246 C 354 278 358 306 356 336 " +
            "C 360 374 378 412 398 446 C 410 470 420 492 426 514 L 0 514 Z",
        "url(#leftClothG)",
        stroke: "#050403",
        width: 2.0
    )
    // 布褶
    whaleLine(b, "M 36 0 C 60 90 80 190 70 300 C 62 380 86 450 120 514", "#211810", width: 26.0, opacity: 0.8)
    whaleLine(b, "M 150 0 C 170 80 166 170 148 250 C 132 320 150 410 190 514", "#1c140d", width: 30.0, opacity: 0.8)
    whaleLine(b, "M 270 0 C 280 80 270 170 250 250 C 234 320 250 400 286 514", "#1d150e", width: 34.0, opacity: 0.75)
    whaleLine(b, "M 58 30 C 74 110 86 190 78 280", "#3a2b1d", width: 5.0, opacity: 0.5)
    whaleLine(b, "M 176 60 C 184 140 178 220 166 300", "#38291b", width: 4.0, opacity: 0.45)
    // 开口边缘受暖光
    whaleLine(
        b,
        "M 336 0 C 348 42 346 84 334 126 C 322 166 326 206 342 246 C 354 278 358 306 356 336 " +
            "C 360 374 378 412 398 446 C 410 470 420 492 426 514",
        "#6b4a2b",
        width: 9.0,
        opacity: 0.55
    )
    whaleLine(
        b,
        "M 338 4 C 349 44 347 84 336 124 C 324 164 328 204 344 244 C 356 276 360 306 358 336 " +
            "C 362 374 380 412 400 446 C 412 470 422 492 428 514",
        "#9b7447",
        width: 3.0,
        opacity: 0.5
    )
}

private func whaleDrawLeftHood(b: SvgBuilder): Unit {
    whalePaint(
        b,
        "M 196 0 L 310 0 C 322 40 318 86 304 124 C 292 152 270 168 248 166 C 222 162 200 134 192 94 " +
            "C 186 62 188 28 196 0 Z",
        "#0d0a07",
        stroke: "#050403",
        width: 2.0
    )
    whalePaint(
        b,
        "M 228 16 C 252 8 280 12 296 30 C 308 50 306 82 298 108 C 288 136 264 150 244 142 " +
            "C 224 134 212 108 212 78 C 212 52 218 28 228 16 Z",
        "url(#hoodLiningG)",
        stroke: "#2c2118",
        width: 3.0
    )
    whaleFill(b, "M 272 18 C 286 30 292 54 288 82 C 284 110 268 130 250 136 C 264 122 274 98 276 72 C 278 50 276 32 272 18 Z", "#6f6257", opacity: 0.55)
    whaleLine(b, "M 232 26 C 244 18 260 16 272 20", "#e4dacd", width: 5.0, opacity: 0.45)
    whaleLine(b, "M 196 0 C 190 36 194 86 212 122 C 226 148 250 164 270 166", "#2f2419", width: 5.0, opacity: 0.8)
    whaleLine(b, "M 220 24 C 208 62 208 104 224 134", "#3a2c1f", width: 3.0, opacity: 0.7)
    // 兜帽内衬褶皱
    whaleLine(b, "M 230 44 C 250 60 268 82 276 108", "#7c6d5f", width: 4.0, opacity: 0.5)
    whaleLine(b, "M 226 78 C 240 96 256 112 274 122", "#5d5146", width: 3.5, opacity: 0.45)
    whaleLine(b, "M 236 24 C 252 22 268 28 280 40", "#efe6d9", width: 3.0, opacity: 0.4)
}

private func whaleDrawLeftGold(b: SvgBuilder): Unit {
    // 十字与珠链
    whaleCross(b, 200.0, 214.0, 1.0)
    whaleCross(b, 92.0, 74.0, 0.52)
    let chainA: Array<(Float64, Float64)> = [
        (36.0, 122.0), (52.0, 136.0), (68.0, 150.0), (86.0, 164.0),
        (104.0, 178.0), (124.0, 192.0), (144.0, 204.0), (160.0, 212.0),
        (172.0, 214.0), (184.0, 214.0)
    ]
    whaleBeadChain(b, chainA, r: 2.7)
    let chainB: Array<(Float64, Float64)> = [
        (200.0, 240.0), (210.0, 262.0), (222.0, 288.0), (236.0, 314.0),
        (249.0, 340.0), (256.0, 364.0), (257.0, 380.0)
    ]
    whaleBeadChain(b, chainB, r: 2.6)
    let chainC: Array<(Float64, Float64)> = [
        (44.0, 206.0), (62.0, 218.0), (84.0, 228.0), (108.0, 236.0),
        (134.0, 242.0), (158.0, 244.0), (178.0, 244.0)
    ]
    whaleBeadChain(b, chainC, r: 2.5)
    // 金色卷草纹
    let curls: Array<String> = [
        "M 46 246 C 58 258 60 274 50 286 C 44 292 34 288 36 280 C 38 274 46 276 46 282",
        "M 100 252 C 112 264 114 280 104 292 C 98 298 88 294 90 286 C 92 280 100 282 100 288",
        "M 122 286 C 134 298 136 314 126 326 C 120 332 110 328 112 320 C 114 314 122 316 122 322",
        "M 152 260 C 164 270 168 286 160 298 C 154 306 144 302 146 294 C 148 288 156 290 156 296",
        "M 252 264 C 264 276 268 292 260 304 C 254 312 244 308 246 300 C 248 294 256 296 256 302",
        "M 292 298 C 302 310 304 326 296 338 C 290 346 280 342 282 334 C 284 328 292 330 292 336"
    ]
    for (d in curls) {
        whaleLine(b, d, "#b68d40", width: 3.2, opacity: 0.9)
        whaleLine(b, d, "#ead08a", width: 1.2, opacity: 0.65)
    }
    let dots: Array<(Float64, Float64, Float64)> = [
        (64.0, 198.0, 2.4), (78.0, 210.0, 2.0), (128.0, 222.0, 2.4), (148.0, 234.0, 2.0),
        (230.0, 300.0, 2.2), (274.0, 284.0, 2.4), (310.0, 332.0, 2.0), (232.0, 346.0, 2.2),
        (52.0, 300.0, 2.0), (168.0, 276.0, 2.2)
    ]
    for ((x, y, r) in dots) {
        whaleCircle(b, x, y, r, WHALE_GOLD, stroke: "#6a4b1a", width: 0.7)
        whaleCircle(b, x - r * 0.3, y - r * 0.3, r * 0.32, "#fff3c9", opacity: 0.9)
    }
    // 流苏 1
    let cordTaps: Array<(Float64, Float64)> = [(58.0, 278.0), (64.0, 290.0), (72.0, 300.0), (80.0, 306.0)]
    whaleBeadChain(b, cordTaps, r: 2.3)
    whaleTassel(b, 82.0, 308.0, 96.0, 30.0)
    // 流苏 2
    whaleTassel(b, 255.0, 386.0, 84.0, 24.0)
}

private func whaleDrawRightCurtain(b: SvgBuilder): Unit {
    whalePaint(
        b,
        "M 792 0 L 1200 0 L 1200 514 L 760 514 C 750 486 740 456 732 420 C 724 382 720 344 722 302 " +
            "C 724 258 734 212 746 160 C 758 104 776 48 792 0 Z",
        "url(#rightClothG)",
        stroke: "#050403",
        width: 2.0
    )
    whaleLine(
        b,
        "M 792 0 C 776 48 758 104 746 160 C 734 212 724 258 722 302 C 720 344 724 382 732 420 " +
            "C 740 456 750 486 760 514",
        "#6b4a2b",
        width: 9.0,
        opacity: 0.55
    )
    whaleLine(
        b,
        "M 790 4 C 774 50 756 104 744 160 C 732 212 722 258 720 302 C 718 344 722 382 730 420 " +
            "C 738 456 748 486 758 514",
        "#a1784a",
        width: 3.0,
        opacity: 0.5
    )
    // 布褶
    whaleLine(b, "M 800 40 C 786 100 772 160 762 220 C 752 280 750 350 762 420 C 770 460 780 490 790 514", "#3a2a1a", width: 16.0, opacity: 0.55)
    whaleLine(b, "M 786 90 C 776 140 766 190 760 240", "#5a4128", width: 4.0, opacity: 0.4)
    whaleLine(b, "M 880 0 C 850 90 830 180 820 280 C 812 360 830 450 870 514", "#211811", width: 30.0, opacity: 0.5)
    whaleLine(b, "M 1000 0 C 970 100 950 200 950 300 C 950 380 980 460 1020 514", "#201710", width: 40.0, opacity: 0.45)
    whaleLine(b, "M 1120 0 C 1100 100 1090 220 1100 340 C 1108 420 1130 480 1160 514", "#201710", width: 34.0, opacity: 0.45)
    whaleLine(b, "M 840 60 C 820 150 806 230 804 310", "#33251a", width: 5.0, opacity: 0.5)
    whaleLine(b, "M 940 80 C 920 170 904 260 902 340", "#35271b", width: 4.0, opacity: 0.45)
}

private func whaleDrawRightGold(b: SvgBuilder): Unit {
    // 顶部十字与链
    whaleCross(b, 768.0, 92.0, 0.78)
    whaleCross(b, 876.0, 152.0, 1.05)
    whaleCross(b, 1063.0, 300.0, 1.25)
    whaleCross(b, 1146.0, 212.0, 0.72)
    whaleCross(b, 942.0, 62.0, 0.5)
    let chainD: Array<(Float64, Float64)> = [
        (800.0, 16.0), (812.0, 28.0), (826.0, 42.0), (842.0, 56.0),
        (858.0, 68.0), (868.0, 76.0), (872.0, 86.0)
    ]
    whaleBeadChain(b, chainD, r: 2.7)
    let chainE: Array<(Float64, Float64)> = [
        (876.0, 186.0), (864.0, 210.0), (850.0, 234.0), (836.0, 258.0),
        (820.0, 280.0), (806.0, 298.0), (796.0, 310.0)
    ]
    whaleBeadChain(b, chainE, r: 2.6)
    let chainF: Array<(Float64, Float64)> = [
        (930.0, 206.0), (952.0, 214.0), (976.0, 224.0), (1000.0, 236.0),
        (1022.0, 248.0), (1040.0, 260.0), (1052.0, 270.0)
    ]
    whaleBeadChain(b, chainF, r: 2.7)
    let chainG: Array<(Float64, Float64)> = [
        (832.0, 302.0), (860.0, 318.0), (892.0, 330.0), (926.0, 338.0),
        (960.0, 340.0), (994.0, 334.0), (1024.0, 322.0), (1046.0, 308.0)
    ]
    whaleBeadChain(b, chainG, r: 2.6)
    let chainH: Array<(Float64, Float64)> = [
        (1104.0, 44.0), (1116.0, 62.0), (1128.0, 82.0), (1138.0, 104.0),
        (1144.0, 128.0), (1148.0, 148.0)
    ]
    whaleBeadChain(b, chainH, r: 2.5)
    // 金色卷草与花丝带
    let curls: Array<String> = [
        "M 896 244 C 908 232 928 232 940 244 C 950 254 946 272 932 276 C 922 278 916 268 922 260 C 928 254 938 258 936 266",
        "M 946 264 C 960 252 980 254 990 268 C 998 280 990 296 976 298 C 966 298 962 288 968 282 C 974 276 984 280 982 288",
        "M 996 272 C 1010 262 1028 266 1036 280 C 1042 292 1034 306 1020 306 C 1010 306 1006 296 1012 290 C 1018 284 1028 288 1026 296",
        "M 848 322 C 864 330 884 336 904 338 C 920 340 934 338 944 332",
        "M 1044 332 C 1054 342 1052 358 1040 364 C 1032 368 1024 362 1026 354 C 1028 348 1036 350 1036 356",
        "M 1102 236 C 1114 224 1132 226 1142 240 C 1150 252 1144 268 1130 270 C 1120 272 1114 262 1120 254 C 1126 248 1136 252 1134 260"
    ]
    for (d in curls) {
        whaleLine(b, d, "#b68d40", width: 3.2, opacity: 0.9)
        whaleLine(b, d, "#ead08a", width: 1.2, opacity: 0.65)
    }
    let dots: Array<(Float64, Float64, Float64)> = [
        (854.0, 178.0, 2.4), (900.0, 198.0, 2.2), (916.0, 222.0, 2.4), (972.0, 236.0, 2.3),
        (1018.0, 258.0, 2.2), (1048.0, 238.0, 2.4), (1006.0, 302.0, 2.2), (1062.0, 348.0, 2.2),
        (1102.0, 188.0, 2.4), (1074.0, 76.0, 2.2), (1002.0, 96.0, 2.0), (952.0, 300.0, 2.2),
        (894.0, 288.0, 2.0), (806.0, 190.0, 2.2), (780.0, 44.0, 2.0)
    ]
    for ((x, y, r) in dots) {
        whaleCircle(b, x, y, r, WHALE_GOLD, stroke: "#6a4b1a", width: 0.7)
        whaleCircle(b, x - r * 0.3, y - r * 0.3, r * 0.32, "#fff3c9", opacity: 0.9)
    }
    // 大流苏（十字下）
    let bigCord: Array<(Float64, Float64)> = [(1063.0, 350.0), (1063.0, 356.0), (1063.0, 362.0), (1063.0, 368.0)]
    whaleBeadChain(b, bigCord, r: 2.6)
    whaleTassel(b, 1063.0, 372.0, 108.0, 36.0)
    // 右侧小流苏
    let smallCord: Array<(Float64, Float64)> = [(1146.0, 242.0), (1146.0, 250.0), (1146.0, 258.0)]
    whaleBeadChain(b, smallCord, r: 2.2)
    whaleTassel(b, 1146.0, 262.0, 82.0, 24.0)
}

private func whaleDrawDust(b: SvgBuilder): Unit {
    let specks: Array<(Float64, Float64, Float64, Float64)> = [
        (512.0, 96.0, 1.8, 0.55), (546.0, 132.0, 1.4, 0.5), (486.0, 154.0, 1.6, 0.45),
        (634.0, 88.0, 1.5, 0.5), (662.0, 118.0, 1.8, 0.45), (702.0, 150.0, 1.4, 0.5),
        (742.0, 236.0, 1.6, 0.55), (752.0, 286.0, 1.4, 0.5), (732.0, 338.0, 1.7, 0.5),
        (356.0, 264.0, 1.5, 0.5), (372.0, 312.0, 1.3, 0.45), (410.0, 356.0, 1.6, 0.45),
        (604.0, 188.0, 1.2, 0.5), (628.0, 196.0, 1.4, 0.45), (676.0, 142.0, 1.3, 0.5)
    ]
    for ((x, y, r, alpha) in specks) {
        whaleCircle(b, x, y, r, "#fff2c8", opacity: alpha)
    }
}

private func whaleGirlMarketDocument(): SvgDocument {
    let b = SvgBuilder(WHALE_W, WHALE_H, viewBox: WHALE_VIEWBOX)

    b.group(id: "background")
    whaleDrawSky(b)
    whaleDrawCastle(b)
    whaleDrawPennants(b)
    whaleDrawCanopy(b)
    whaleDrawLantern(b)
    whaleDrawBanners(b)
    whaleDrawLeftStall(b)
    whaleDrawRightStall(b)
    whaleDrawStreet(b)
    b.end()

    b.group(id: "character")
    whaleDrawHairBack(b)
    whaleDrawWhaleTail(b)
    whaleDrawBoots(b)
    whaleDrawHoodAndFace(b)
    whaleDrawCoat(b)
    whaleDrawHemFur(b)
    whaleDrawCollar(b)
    whaleDrawSleeveAndBowl(b)
    b.end()

    b.group(id: "foreground")
    whaleDrawLeftCurtain(b)
    whaleDrawLeftHood(b)
    whaleDrawLeftGold(b)
    whaleDrawRightCurtain(b)
    whaleDrawRightGold(b)
    whaleDrawDust(b)
    b.end()

    let document = b.document()
    let defs = SvgTag.create("defs").getOrThrow()
    whaleLinear(defs, "skyG", 0.0, 0.0, 0.0, 330.0, [
        (0.0, "#bcd6ee", 1.0), (0.45, "#dbe7f0", 1.0), (1.0, "#f7efe0", 1.0)
    ])
    whaleRadial(defs, "sunG", 600.0, 26.0, 350.0, [
        (0.0, "#fff9ea", 0.95), (0.4, "#fff2d2", 0.55), (1.0, "#fff2d2", 0.0)
    ])
    whaleLinear(defs, "streetG", 0.0, 298.0, 0.0, 514.0, [
        (0.0, "#f9efd9", 1.0), (0.4, "#f2e2c6", 1.0), (1.0, "#d6bd98", 1.0)
    ])
    whaleLinear(defs, "lanternG", 444.0, 121.0, 444.0, 145.0, [
        (0.0, "#ffe9ae", 1.0), (0.55, "#f6cf80", 1.0), (1.0, "#c48f49", 1.0)
    ])
    whaleLinear(defs, "hoodLiningG", 216.0, 20.0, 296.0, 146.0, [
        (0.0, "#d9cec1", 1.0), (0.55, "#a99886", 1.0), (1.0, "#6e5f52", 1.0)
    ])
    whaleLinear(defs, "leftClothG", 0.0, 0.0, 400.0, 514.0, [
        (0.0, "#1c140d", 1.0), (0.5, "#100c08", 1.0), (1.0, "#070504", 1.0)
    ])
    whaleLinear(defs, "rightClothG", 750.0, 0.0, 1200.0, 514.0, [
        (0.0, "#1d150e", 1.0), (0.5, "#120d09", 1.0), (1.0, "#070504", 1.0)
    ])
    whaleLinear(defs, "hoodG", 470.0, 110.0, 640.0, 200.0, [
        (0.0, "#9cc8f8", 1.0), (0.35, "#5f96e6", 1.0), (0.7, "#3d6cc8", 1.0), (1.0, "#2a4a9c", 1.0)
    ])
    whaleLinear(defs, "tailG", 390.0, 335.0, 500.0, 395.0, [
        (0.0, "#b1d4fc", 1.0), (0.45, "#6e9ee6", 1.0), (1.0, "#4168b8", 1.0)
    ])
    whaleLinear(defs, "hairG", 400.0, 320.0, 580.0, 190.0, [
        (0.0, "#93bdf3", 1.0), (0.4, "#638fdc", 1.0), (0.75, "#3f61b4", 1.0), (1.0, "#2c468f", 1.0)
    ])
    whaleLinear(defs, "coatG", 500.0, 300.0, 640.0, 400.0, [
        (0.0, "#3d5fae", 1.0), (0.5, "#284382", 1.0), (1.0, "#152657", 1.0)
    ])
    whaleLinear(defs, "faceG", 600.0, 185.0, 615.0, 262.0, [
        (0.0, "#fde8d7", 1.0), (1.0, "#f7d2b8", 1.0)
    ])
    whaleLinear(defs, "riceG", 640.0, 248.0, 680.0, 296.0, [
        (0.0, "#ffffff", 1.0), (0.65, "#f5f7fb", 1.0), (1.0, "#d9e1ec", 1.0)
    ])
    whaleLinear(defs, "bowlG", 606.0, 300.0, 708.0, 300.0, [
        (0.0, "#8f98a6", 1.0), (0.15, "#e8edf4", 1.0), (0.35, "#fbfcfe", 1.0),
        (0.5, "#aab3c1", 1.0), (0.68, "#6a7381", 1.0), (0.85, "#c7cfdb", 1.0), (1.0, "#7c8594", 1.0)
    ])
    whaleLinearBox(defs, "goldG", [
        (0.0, "#f5e0a2", 1.0), (0.5, "#d3ad5c", 1.0), (1.0, "#9e7630", 1.0)
    ])
    whaleLinearBox(defs, "tasselG", [
        (0.0, "#f3e0a4", 1.0), (0.55, "#cfa54f", 1.0), (1.0, "#9a7230", 1.0)
    ])
    whaleRadialBox(defs, "irisG", [
        (0.0, "#c4e4ff", 1.0), (0.45, "#6fa9ee", 1.0), (0.8, "#2f5db4", 1.0), (1.0, "#1b3a7e", 1.0)
    ])

    match (document.root.children[0]) {
        case ElementNode(first) => document.root.insertBefore(ElementNode(defs), Some(first))
        case _ => document.root.appendChild(ElementNode(defs))
    }
    document
}

@Test
public class SvgWhaleGirlMarket_test {
    /** 复刻鲸鱼帽少女端米饭碗穿过集市黑幕的插画：输出 SVG/PNG 并校验关键结构与像素。 */
    @TestCase
    public func renderWhaleGirlMarket(): Unit {
        let document = whaleGirlMarketDocument()
        @Assert(document.root.tag == "svg")
        @Assert(document.root.attr("viewBox") == Some("0 0 1200 514"))
        @Assert(document.root.attr("width") == Some("1200px"))
        @Assert(document.root.attr("height") == Some("514px"))
        @Assert(document.elementsByTag("linearGradient").size == 15)
        @Assert(document.elementsByTag("radialGradient").size == 2)
        @Assert(document.elementById("background").isSome())
        @Assert(document.elementById("character").isSome())
        @Assert(document.elementById("foreground").isSome())

        let svg = writeSvgString(document, options: SvgWriteOptions(indent: Some("  ")))
        @Assert(svg.contains("<linearGradient id=\"hoodG\""))
        @Assert(svg.contains("stroke=\"url(#bowlG)\"") == false)
        @Assert(svg.contains("fill=\"url(#bowlG)\""))
        @Assert(svg.contains("fill=\"url(#irisG)\""))
        @Assert(svg.contains("url(#goldG)"))
        @Assert(svg.contains("url(#tasselG)"))

        let bitmap = SvgRenderer(
            options: SvgRenderOptions(
                width: 1200,
                height: 514,
                background: Some(SvgColor.Black),
                antiAlias: SvgAntiAliasMode.Analytic
            )
        ).render(document)
        @Assert(bitmap.width == 1200 && bitmap.height == 514)

        let outDir = Path("target")
        if (!exists(outDir)) {
            Directory.create(outDir, recursive: true)
        }
        let svgPath = Path("target/svg-whale-girl-market.svg")
        let pngPath = Path("target/svg-whale-girl-market.png")
        File.writeTo(svgPath, svg.toArray())
        bitmap.savePng(pngPath)

        // 前景黑幕
        let leftCloth = bitmap.pixel(60, 300)
        @Assert(leftCloth.red < 45 && leftCloth.green < 40 && leftCloth.blue < 36)
        let rightCloth = bitmap.pixel(1000, 420)
        @Assert(rightCloth.red < 50 && rightCloth.green < 45 && rightCloth.blue < 40)
        // 金十字与流苏
        let goldCross = bitmap.pixel(1063, 322)
        @Assert(goldCross.red > 90 && goldCross.green > 65 && goldCross.red > goldCross.blue)
        let goldTassel = bitmap.pixel(1063, 440)
        @Assert(goldTassel.red > 80 && goldTassel.green > 55 && goldTassel.red > goldTassel.blue)
        // 帽身蓝与皮肤
        let hoodBlue = bitmap.pixel(540, 112)
        @Assert(hoodBlue.blue > hoodBlue.red + 25 && hoodBlue.blue > 140)
        let skin = bitmap.pixel(642, 244)
        @Assert(skin.red > 190 && skin.green > 150 && skin.blue > 120)
        // 大衣蓝、白毛边、米饭与金属碗
        let coat = bitmap.pixel(548, 356)
        @Assert(coat.blue > coat.red + 15 && coat.red < 110)
        let hemFur = bitmap.pixel(574, 392)
        @Assert(hemFur.red > 200 && hemFur.green > 200 && hemFur.blue > 200)
        let rice = bitmap.pixel(660, 264)
        @Assert(rice.red > 225 && rice.green > 225 && rice.blue > 225)
        let bowl = bitmap.pixel(674, 312)
        let bowlRed = Int64(bowl.red)
        let bowlGreen = Int64(bowl.green)
        let bowlBlue = Int64(bowl.blue)
        @Assert(bowlRed > 60 && bowlRed < 235 && abs(bowlRed - bowlGreen) < 40 && abs(bowlGreen - bowlBlue) < 45)
        // 鲸尾、前靴与地面
        let tail = bitmap.pixel(430, 370)
        @Assert(tail.blue > tail.red + 20 && tail.blue > 120)
        let boot = bitmap.pixel(650, 420)
        @Assert(boot.blue > boot.red + 15 && boot.blue < 170)
        let ground = bitmap.pixel(500, 480)
        @Assert(ground.red > 185 && ground.green > 160 && ground.blue > 125 && ground.red >= ground.blue)
        // 天空与背景摊位
        let sky = bitmap.pixel(366, 118)
        @Assert(sky.red > 160 && sky.green > 160 && sky.blue > 150)

        let reparsed = SvgParser.parse(svgPath)
        @Assert(reparsed.root.tag == "svg")
        @Assert(reparsed.elementById("character").isSome())
        @Assert(reparsed.elementsByTag("linearGradient").size == 15)
        @Assert(reparsed.elementsByTag("radialGradient").size == 2)
        @Assert(reparsed.elementsByTag("path").size > 150)
        @Assert(File.readFrom(pngPath).size > 0)
        println("WHALE_GIRL_MARKET_SVG=${svgPath}")
    }
}
