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
package fountain::f_gfx.raster

import std.collection.ArrayList
import std.math.*
import fountain::f_gfx.base.*
import std.math.*
import fountain::f_gfx.geom.*

public enum LineCap {
    | ButtCap
    | RoundCap
    | SquareCap
}

public enum LineJoin {
    | MiterJoin
    | RoundJoin
    | BevelJoin
}

public enum BrushKind {
    | Solid
    | Linear
    | Radial
}

public struct GradientStop {
    public let offset: Float64
    public let color: Color
    public init(offset: Float64, color: Color) {
        this.offset = offset
        this.color = color
    }
}

public class Brush {
    public let kind: BrushKind
    public let color: Color
    public let start: Point2
    public let end: Point2
    public let center: Point2
    public let radius: Float64
    public let stops: Array<GradientStop>

    public init(
        kind: BrushKind,
        color!: Color = Color.BLACK,
        start!: Point2 = Point2(0.0, 0.0),
        end!: Point2 = Point2(1.0, 0.0),
        center!: Point2 = Point2(0.0, 0.0),
        radius!: Float64 = 1.0,
        stops!: Array<GradientStop> = Array<GradientStop>()
    ) {
        this.kind = kind
        this.color = color
        this.start = start
        this.end = end
        this.center = center
        this.radius = radius
        this.stops = stops
    }

    public static func solid(color: Color): Brush {
        Brush(Solid, color: color)
    }

    public static func linear(start: Point2, end: Point2, stops: Array<GradientStop>): Brush {
        Brush(Linear, start: start, end: end, stops: stops)
    }

    public static func radial(center: Point2, radius: Float64, stops: Array<GradientStop>): Brush {
        Brush(Radial, center: center, radius: radius, stops: stops)
    }

    public func colorAt(p: Point2): Color {
        match (this.kind) {
            case Solid => return this.color
            case _ => ()
        }
        var t = 0.0
        let isLinear = match (this.kind) { case Linear => true; case _ => false }
        if (isLinear) {
            let dx = this.end.x - this.start.x
            let dy = this.end.y - this.start.y
            let len2 = dx * dx + dy * dy
            if (len2 <= 1e-18) {
                return this.color
            }
            t = ((p.x - this.start.x) * dx + (p.y - this.start.y) * dy) / len2
        } else {
            if (this.radius <= 1e-12) {
                return this.color
            }
            let dx = p.x - this.center.x
            let dy = p.y - this.center.y
            t = sqrt(dx * dx + dy * dy) / this.radius
        }
        if (t < 0.0) { t = 0.0 }
        if (t > 1.0) { t = 1.0 }
        this.sample(t)
    }

    func sample(t: Float64): Color {
        if (this.stops.size == 0) {
            return this.color
        }
        if (this.stops.size == 1 || t <= this.stops[0].offset) {
            return this.stops[0].color
        }
        for (i in 1..this.stops.size) {
            let a = this.stops[i - 1]
            let b = this.stops[i]
            if (t <= b.offset) {
                let span = b.offset - a.offset
                if (span <= 1e-12) {
                    return b.color
                }
                return a.color.lerp(b.color, (t - a.offset) / span)
            }
        }
        this.stops[this.stops.size - 1].color
    }
}

public class Shadow {
    public let offsetX: Float64
    public let offsetY: Float64
    public let blurRadius: Float64
    public let color: Color

    public init(offsetX: Float64, offsetY: Float64, blurRadius: Float64, color: Color) {
        if (blurRadius < 0.0) {
            throw GfxException(GfxErrorKind.InvalidArgument, "阴影模糊半径不能为负")
        }
        this.offsetX = offsetX
        this.offsetY = offsetY
        this.blurRadius = blurRadius
        this.color = color
    }
}

public class TextGlyph {
    public let bitmap: Option<Bitmap>
    public let x: Float64
    public let y: Float64
    public let advance: Float64

    public init(
        bitmap!: Option<Bitmap> = None,
        x!: Float64 = 0.0,
        y!: Float64 = 0.0,
        advance!: Float64 = 0.0
    ) {
        this.bitmap = bitmap
        this.x = x
        this.y = y
        this.advance = advance
    }
}

public class TextRun {
    public let glyphs: Array<TextGlyph>
    public let color: Color

    public init(glyphs: Array<TextGlyph>, color!: Color = Color.BLACK) {
        this.glyphs = glyphs
        this.color = color
    }
}

public class LinearMask {
    public let from: Point2
    public let to: Point2
    public let startAlpha: Float64
    public let endAlpha: Float64

    public init(from: Point2, to: Point2, startAlpha: Float64, endAlpha: Float64) {
        this.from = from
        this.to = to
        this.startAlpha = startAlpha
        this.endAlpha = endAlpha
    }

    public func alphaAt(p: Point2): Float64 {
        let dx = this.to.x - this.from.x
        let dy = this.to.y - this.from.y
        let len2 = dx * dx + dy * dy
        var t = if (len2 <= 1e-18) { 0.0 } else { ((p.x - this.from.x) * dx + (p.y - this.from.y) * dy) / len2 }
        if (t < 0.0) { t = 0.0 }
        if (t > 1.0) { t = 1.0 }
        this.startAlpha + (this.endAlpha - this.startAlpha) * t
    }
}

public enum BlendMode {
    | Normal
    | Multiply
}

public class EffectGroupSpec {
    public let rect: Rect
    public let mode: BlendMode
    public let mask: Option<LinearMask>
    public let backdropBlur: Float64
    public let children: Array<DrawCommand>

    public init(
        rect: Rect,
        mode!: BlendMode = Normal,
        mask!: Option<LinearMask> = None,
        backdropBlur!: Float64 = 0.0,
        children!: Array<DrawCommand> = Array<DrawCommand>()
    ) {
        if (backdropBlur < 0.0) {
            throw GfxException(GfxErrorKind.InvalidArgument, "backdropBlur 不能为负")
        }
        this.rect = rect
        this.mode = mode
        this.mask = mask
        this.backdropBlur = backdropBlur
        this.children = children
    }
}

/** 变换组：子命令在局部坐标系绘制到离屏位图，再按仿射变换双线性采样合成。 */
public class TransformGroupSpec {
    public let rect: Rect
    public let transform: Transform2D
    public let opacity: Float64
    public let children: Array<DrawCommand>

    public init(rect: Rect, transform: Transform2D, children!: Array<DrawCommand> = [],
        opacity!: Float64 = 1.0) {
        if (opacity < 0.0 || opacity > 1.0) {
            throw GfxException(GfxErrorKind.InvalidArgument, "opacity 必须在 [0,1]")
        }
        this.rect = rect
        this.transform = transform
        this.children = children
        this.opacity = opacity
    }
}

public enum CommandKind {
    | FillPath
    | StrokePath
    | FillRect
    | FillRoundedRect
    | DrawImage
    | DrawTextRun
    | PushClipRect
    | PushClipPath
    | PopClip
    | PushLayer
    | PopLayer
    | DrawShadow
    | DrawEffectGroup
    | DrawGlass
    | TransformGroup
}

public class DrawCommand {
    public let id: String
    public let kind: CommandKind
    public let path: Option<Path>
    public let rect: Option<Rect>
    public let radius: Float64
    public let brush: Option<Brush>
    public let strokeWidth: Float64
    public let cap: LineCap
    public let join: LineJoin
    public let opacity: Float64
    public let image: Option<Bitmap>
    public let srcRect: Option<Rect>
    public let dstRect: Option<Rect>
    public let nineSlice: Option<Float64>
    public let textRun: Option<TextRun>
    public let shadow: Option<Shadow>
    public let effect: Option<EffectGroupSpec>
    public let glass: Option<GlassStyle>
    public let clipRect: Option<Rect>
    public let clipPath: Option<Path>
    public let groupTransform: Option<TransformGroupSpec>

    public init(
        id: String,
        kind: CommandKind,
        path!: Option<Path> = None,
        rect!: Option<Rect> = None,
        radius!: Float64 = 0.0,
        brush!: Option<Brush> = None,
        strokeWidth!: Float64 = 1.0,
        cap!: LineCap = RoundCap,
        join!: LineJoin = RoundJoin,
        opacity!: Float64 = 1.0,
        image!: Option<Bitmap> = None,
        srcRect!: Option<Rect> = None,
        dstRect!: Option<Rect> = None,
        nineSlice!: Option<Float64> = None,
        textRun!: Option<TextRun> = None,
        shadow!: Option<Shadow> = None,
        effect!: Option<EffectGroupSpec> = None,
        glass!: Option<GlassStyle> = None,
        clipRect!: Option<Rect> = None,
        clipPath!: Option<Path> = None,
        groupTransform!: Option<TransformGroupSpec> = None
    ) {
        if (strokeWidth < 0.0) {
            throw GfxException(GfxErrorKind.InvalidArgument, "线宽不能为负")
        }
        this.id = id
        this.kind = kind
        this.path = path
        this.rect = rect
        this.radius = radius
        this.brush = brush
        this.strokeWidth = strokeWidth
        this.cap = cap
        this.join = join
        this.opacity = opacity
        this.image = image
        this.srcRect = srcRect
        this.dstRect = dstRect
        this.nineSlice = nineSlice
        this.textRun = textRun
        this.shadow = shadow
        this.effect = effect
        this.glass = glass
        this.clipRect = clipRect
        this.clipPath = clipPath
        this.groupTransform = groupTransform
    }

    public func bounds(): Option<Rect> {
        match (this.kind) {
            case FillPath | StrokePath | PushClipPath =>
                match (this.path) {
                    case Some(p) => p.bounds()
                    case None => None
                }
            case FillRect | FillRoundedRect | DrawGlass =>
                this.rect
            case DrawImage =>
                match (this.dstRect) {
                    case Some(r) => Some(r)
                    case None =>
                        match (this.image) {
                            case Some(img) => Some(Rect(0.0, 0.0, Float64(img.width), Float64(img.height)))
                            case None => None
                        }
                }
            case DrawTextRun =>
                match (this.textRun) {
                    case Some(run) =>
                        var minX = 0.0; var minY = 0.0; var maxX = 0.0; var maxY = 0.0; var any = false
                        for (g in run.glyphs) {
                            match (g.bitmap) {
                                case Some(b) =>
                                    let x1 = g.x + Float64(b.width); let y1 = g.y + Float64(b.height)
                                    if (!any) { minX = g.x; minY = g.y; maxX = x1; maxY = y1; any = true }
                                    else {
                                        if (g.x < minX) { minX = g.x }
                                        if (g.y < minY) { minY = g.y }
                                        if (x1 > maxX) { maxX = x1 }
                                        if (y1 > maxY) { maxY = y1 }
                                    }
                                case None => ()
                            }
                        }
                        if (any) { Some(Rect(minX, minY, maxX - minX, maxY - minY)) } else { None }
                    case None => None
                }
            case DrawEffectGroup =>
                match (this.effect) {
                    case Some(e) => Some(e.rect)
                    case None => None
                }
            case TransformGroup =>
                match (this.groupTransform) {
                    case Some(g) => Some(g.transform.apply(g.rect))
                    case None => None
                }
            case DrawShadow =>
                match (this.rect) {
                    case Some(r) => Some(r)
                    case None =>
                        match (this.path) {
                            case Some(p) => p.bounds()
                            case None => None
                        }
                }
            case _ =>
                this.rect
        }
    }
}

public class DrawScene {
    public let commands: Array<DrawCommand>
    public let revision: Int64
    public let rootDirty: Option<Rect>

    public init(commands: Array<DrawCommand>, revision!: Int64 = 0, rootDirty!: Option<Rect> = None) {
        this.commands = commands
        this.revision = revision
        this.rootDirty = rootDirty
    }

    public static func empty(): DrawScene {
        DrawScene(Array<DrawCommand>(), revision: 0, rootDirty: None)
    }

    public func withCommand(cmd: DrawCommand): DrawScene {
        let next = Array<DrawCommand>(this.commands.size + 1, { i => if (i < this.commands.size) { this.commands[i] } else { cmd } })
        DrawScene(next, revision: this.revision + 1, rootDirty: cmd.bounds())
    }

    public func replaceCommand(id: String, cmd: DrawCommand): DrawScene {
        var oldBounds: Option<Rect> = None
        let arr = ArrayList<DrawCommand>()
        for (c in this.commands) {
            if (c.id == id) {
                oldBounds = c.bounds()
                arr.add(cmd)
            } else {
                arr.add(c)
            }
        }
        let next = arr.toArray()
        var dirty = cmd.bounds()
        match (oldBounds) {
            case Some(ob) =>
                match (dirty) {
                    case Some(nb) => dirty = Some(ob.union(nb))
                    case None => dirty = Some(ob)
                }
            case None => ()
        }
        DrawScene(next, revision: this.revision + 1, rootDirty: dirty)
    }

    public func indexOf(id: String): Int64 {
        for (i in 0..this.commands.size) {
            if (this.commands[i].id == id) { return i }
        }
        -1
    }

    public func commandById(id: String): Option<DrawCommand> {
        let idx = this.indexOf(id)
        if (idx >= 0) { Some(this.commands[idx]) } else { None }
    }
}

public class Canvas {
    let commands = ArrayList<DrawCommand>()
    var seq: Int64 = 0

    public init() {}

    func nextId(): String {
        this.seq += 1
        "_c${this.seq}"
    }

    public func addCommand(kind: CommandKind, path!: Option<Path> = None, rect!: Option<Rect> = None,
        radius!: Float64 = 0.0, brush!: Option<Brush> = None, strokeWidth!: Float64 = 1.0,
        cap!: LineCap = RoundCap, join!: LineJoin = RoundJoin, opacity!: Float64 = 1.0,
        image!: Option<Bitmap> = None, srcRect!: Option<Rect> = None, dstRect!: Option<Rect> = None,
        nineSlice!: Option<Float64> = None, textRun!: Option<TextRun> = None, shadow!: Option<Shadow> = None,
        effect!: Option<EffectGroupSpec> = None, glass!: Option<GlassStyle> = None,
        clipRect!: Option<Rect> = None, clipPath!: Option<Path> = None,
        groupTransform!: Option<TransformGroupSpec> = None): String {
        let id = this.nextId()
        this.commands.add(DrawCommand(id, kind, path: path, rect: rect, radius: radius, brush: brush,
            strokeWidth: strokeWidth, cap: cap, join: join, opacity: opacity, image: image, srcRect: srcRect,
            dstRect: dstRect, nineSlice: nineSlice, textRun: textRun, shadow: shadow, effect: effect,
            glass: glass, clipRect: clipRect, clipPath: clipPath, groupTransform: groupTransform))
        id
    }

    public func fillRect(rect: Rect, brush: Brush, opacity!: Float64 = 1.0): String {
        this.addCommand(FillRect, rect: Some(rect), brush: Some(brush), opacity: opacity)
    }

    public func fillRoundedRect(rect: Rect, radius: Float64, brush: Brush, opacity!: Float64 = 1.0): String {
        this.addCommand(FillRoundedRect, rect: Some(rect), radius: radius, brush: Some(brush), opacity: opacity)
    }

    public func fillPath(path: Path, brush: Brush, opacity!: Float64 = 1.0): String {
        this.addCommand(FillPath, path: Some(path), brush: Some(brush), opacity: opacity)
    }

    public func strokePath(path: Path, brush: Brush, width!: Float64 = 1.0, cap!: LineCap = RoundCap, join!: LineJoin = RoundJoin, opacity!: Float64 = 1.0): String {
        this.addCommand(StrokePath, path: Some(path), brush: Some(brush), strokeWidth: width, cap: cap, join: join, opacity: opacity)
    }

    public func circle(center: Point2, radius: Float64, brush: Brush, stroke!: Bool = false, strokeWidth!: Float64 = 1.0): String {
        let p = Path.builder().arcTo(center.x, center.y, radius, radius, 0.0, 2.0 * Float64.getPI()).close().build()
        if (stroke) {
            this.strokePath(p, brush, width: strokeWidth)
        } else {
            this.fillPath(p, brush)
        }
    }

    public func line(x0: Float64, y0: Float64, x1: Float64, y1: Float64, brush: Brush, width!: Float64 = 1.0): String {
        let p = Path.builder().moveTo(x0, y0).lineTo(x1, y1).build()
        this.strokePath(p, brush, width: width)
    }

    public func drawImage(image: Bitmap, dstRect: Rect, srcRect!: Option<Rect> = None, nineSlice!: Option<Float64> = None): String {
        this.addCommand(DrawImage, image: Some(image), dstRect: Some(dstRect), srcRect: srcRect, nineSlice: nineSlice)
    }

    public func drawText(run: TextRun): String {
        this.addCommand(DrawTextRun, textRun: Some(run))
    }

    public func pushClipRect(rect: Rect): String {
        this.addCommand(PushClipRect, rect: Some(rect), clipRect: Some(rect))
    }

    public func pushClipPath(path: Path): String {
        this.addCommand(PushClipPath, path: Some(path), clipPath: Some(path))
    }

    public func popClip(): String {
        this.addCommand(PopClip)
    }

    public func pushLayer(opacity!: Float64 = 1.0): String {
        this.addCommand(PushLayer, opacity: opacity)
    }

    public func popLayer(): String {
        this.addCommand(PopLayer)
    }

    public func drawShadow(shadow: Shadow, path!: Option<Path> = None, rect!: Option<Rect> = None, brush!: Option<Brush> = None): String {
        this.addCommand(DrawShadow, path: path, rect: rect, shadow: Some(shadow), brush: brush)
    }

    public func effectGroup(rect: Rect, children: Array<DrawCommand>, mode!: BlendMode = Normal, mask!: Option<LinearMask> = None, backdropBlur!: Float64 = 0.0): String {
        let spec = EffectGroupSpec(rect, mode: mode, mask: mask, backdropBlur: backdropBlur, children: children)
        this.addCommand(DrawEffectGroup, rect: Some(rect), effect: Some(spec))
    }

    /** 仿射变换组：children 在局部坐标（rect 内）绘制后按 transform 变换合成。 */
    public func transformGroup(rect: Rect, transform: Transform2D, children: Array<DrawCommand>,
        opacity!: Float64 = 1.0): String {
        let spec = TransformGroupSpec(rect, transform, children: children, opacity: opacity)
        this.addCommand(TransformGroup, rect: Some(rect), groupTransform: Some(spec))
    }

    public func drawGlass(rect: Rect, radius: Float64, style: GlassStyle): String {
        this.addCommand(DrawGlass, rect: Some(rect), radius: radius, glass: Some(style))
    }

    public func build(): DrawScene {
        DrawScene(this.commands.toArray(), revision: this.commands.size, rootDirty: None)
    }

    public func commandsSnapshot(): Array<DrawCommand> {
        this.commands.toArray()
    }

    public func clear(): Unit {
        this.commands.clear()
    }
}
