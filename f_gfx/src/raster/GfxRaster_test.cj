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

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*

func nearR(a: Float64, b: Float64, eps!: Float64 = 1e-6): Bool {
    absF(a - b) <= eps
}

func nearU8(a: UInt8, b: Int64, eps!: Int64 = 3): Bool {
    let d = Int64(a) - b
    (if (d < 0) { -d } else { d }) <= eps
}

@Test
public class GfxRasterTest {
    @TestCase
    public func sceneCowAndInspection(): Unit {
        let c = Canvas()
        let id = c.fillRect(Rect(1.0, 1.0, 4.0, 4.0), Brush.solid(Color.RED))
        let scene1 = c.build()
        @Assert(scene1.commands.size == 1)
        match (scene1.commands[0].kind) { case FillRect => @Assert(true); case _ => @Assert(false) }
        match (scene1.commands[0].brush) { case Some(_) => @Assert(true); case None => @Assert(false) }
        let cmd2 = DrawCommand(id, FillRect, rect: Some(Rect(2.0, 2.0, 4.0, 4.0)), brush: Some(Brush.solid(Color.BLUE)))
        let scene2 = scene1.replaceCommand(id, cmd2)
        @Assert(scene2.revision > scene1.revision)
        match (scene1.commands[0].rect) { case Some(_) => @Assert(true); case None => @Assert(false) }
        match (scene1.commands[0].rect) {
            case Some(r) => @Assert(nearR(r.x, 1.0))
            case None => @Assert(false)
        }
        match (scene2.commands[0].rect) {
            case Some(r) => @Assert(nearR(r.x, 2.0))
            case None => @Assert(false)
        }
        let empty = DrawScene.empty()
        let s3 = empty.withCommand(cmd2)
        @Assert(s3.revision == 1 && s3.commands.size == 1)
        match (s3.rootDirty) { case Some(_) => @Assert(true); case None => @Assert(false) }
    }

    @TestCase
    public func fillRectRoundedAndDegenerate(): Unit {
        let c = Canvas()
        c.fillRect(Rect(2.0, 2.0, 6.0, 6.0), Brush.solid(Color.RED))
        let bmp = Bitmap(10, 10)
        let stats = CpuRasterizer().render(c.build(), bmp)
        @Assert(bmp.pixel(3, 3).red == 255 && bmp.pixel(3, 3).alpha == 255)
        @Assert(bmp.pixel(0, 0).alpha == 0)
        @Assert(stats.commands == 1)

        let c2 = Canvas()
        c2.fillRoundedRect(Rect(1.0, 1.0, 8.0, 8.0), 3.0, Brush.solid(Color.GREEN))
        let b2 = Bitmap(10, 10)
        CpuRasterizer().render(c2.build(), b2)
        @Assert(b2.pixel(5, 5).green == 255 && b2.pixel(5, 5).alpha == 255)
        @Assert(b2.pixel(0, 0).alpha == 0)
        @Assert(b2.pixel(1, 1).alpha < 255)

        let c3 = Canvas()
        c3.fillPath(Path(), Brush.solid(Color.RED))
        let b3 = Bitmap(4, 4)
        CpuRasterizer().render(c3.build(), b3)
        @Assert(b3.countNonZeroPixels() == 0)

        let c4 = Canvas()
        c4.fillRect(Rect(2.0, 2.0, 0.0, 0.0), Brush.solid(Color.RED))
        let b4 = Bitmap(4, 4)
        CpuRasterizer().render(c4.build(), b4)
        @Assert(b4.countNonZeroPixels() == 0)
    }

    @TestCase
    public func fillAAAndStroke(): Unit {
        let c = Canvas()
        c.fillRect(Rect(2.5, 2.0, 4.0, 4.0), Brush.solid(Color.RED))
        let b = Bitmap(10, 10)
        CpuRasterizer().render(c.build(), b)
        let edge = b.pixel(2, 3)
        @Assert(edge.alpha > 90 && edge.alpha < 165)

        let c2 = Canvas()
        c2.strokePath(Path.builder().moveTo(2.0, 5.0).lineTo(12.0, 5.0).build(), Brush.solid(Color.RED), width: 2.0)
        let b2 = Bitmap(15, 10)
        CpuRasterizer().render(c2.build(), b2)
        @Assert(b2.pixel(5, 4).red > 200 && b2.pixel(5, 5).red > 200)
        @Assert(b2.pixel(5, 2).alpha == 0)

        let c3 = Canvas()
        c3.strokePath(Path.builder().moveTo(5.0, 5.0).lineTo(5.0, 5.0).build(), Brush.solid(Color.RED), width: 2.0, cap: RoundCap)
        let b3 = Bitmap(11, 11)
        CpuRasterizer().render(c3.build(), b3)
        @Assert(b3.pixel(5, 5).red > 200)
        @Assert(b3.pixel(5, 4).red > 100)
    }

    @TestCase
    public func gradients(): Unit {
        let c = Canvas()
        let lb = Brush.linear(Point2(0.0, 0.0), Point2(10.0, 0.0), [GradientStop(0.0, Color.RED), GradientStop(1.0, Color.BLUE)])
        c.fillRect(Rect(0.0, 0.0, 10.0, 1.0), lb)
        let b = Bitmap(10, 1)
        CpuRasterizer().render(c.build(), b)
        @Assert(b.pixel(0, 0).red > 220 && b.pixel(0, 0).blue < 60)
        @Assert(b.pixel(9, 0).blue > 200 && b.pixel(9, 0).red < 90)
        let mid = b.pixel(5, 0)
        @Assert(mid.red > 60 && mid.red < 200 && mid.blue > 60 && mid.blue < 200)

        let c2 = Canvas()
        let rb = Brush.radial(Point2(5.0, 5.0), 5.0, [GradientStop(0.0, Color.RED), GradientStop(1.0, Color.BLUE)])
        c2.fillRect(Rect(0.0, 0.0, 10.0, 10.0), rb)
        let b2 = Bitmap(10, 10)
        CpuRasterizer().render(c2.build(), b2)
        @Assert(b2.pixel(5, 5).red > 180 && b2.pixel(5, 5).red > b2.pixel(5, 5).blue)
        @Assert(b2.pixel(9, 5).blue > 120 && b2.pixel(9, 5).blue > b2.pixel(9, 5).red)

        let c3 = Canvas()
        let ab = Brush.linear(Point2(0.0, 0.0), Point2(10.0, 0.0), [GradientStop(0.0, Color(1.0, 0.0, 0.0, alpha: 1.0)), GradientStop(1.0, Color(1.0, 0.0, 0.0, alpha: 0.0))])
        c3.fillRect(Rect(0.0, 0.0, 10.0, 1.0), ab)
        let b3 = Bitmap(10, 1)
        b3.fill(Rgba8(0, 0, 255))
        CpuRasterizer().render(c3.build(), b3)
        @Assert(b3.pixel(0, 0).red > 220)
        @Assert(b3.pixel(9, 0).red < 80 && b3.pixel(9, 0).blue > 220)
    }

    @TestCase
    public func clipAndLayer(): Unit {
        let c = Canvas()
        c.pushClipRect(Rect(2.0, 2.0, 4.0, 4.0))
        c.fillRect(Rect(0.0, 0.0, 10.0, 10.0), Brush.solid(Color.RED))
        c.popClip()
        let b = Bitmap(10, 10)
        CpuRasterizer().render(c.build(), b)
        @Assert(b.pixel(3, 3).red == 255 && b.pixel(1, 1).alpha == 0)

        let c2 = Canvas()
        c2.pushClipRect(Rect(0.0, 0.0, 5.0, 5.0))
        c2.pushClipRect(Rect(3.0, 3.0, 5.0, 5.0))
        c2.fillRect(Rect(0.0, 0.0, 10.0, 10.0), Brush.solid(Color.RED))
        c2.popClip()
        c2.popClip()
        let b2 = Bitmap(10, 10)
        CpuRasterizer().render(c2.build(), b2)
        @Assert(b2.pixel(4, 4).red == 255 && b2.pixel(1, 1).alpha == 0 && b2.pixel(6, 6).alpha == 0)

        let c3 = Canvas()
        c3.pushLayer(opacity: 0.5)
        c3.fillRect(Rect(0.0, 0.0, 4.0, 4.0), Brush.solid(Color.RED))
        c3.fillRect(Rect(0.0, 0.0, 2.0, 2.0), Brush.solid(Color.BLUE))
        c3.popLayer()
        let b3 = Bitmap(4, 4)
        CpuRasterizer().render(c3.build(), b3)
        let p0 = b3.pixel(0, 0)
        let p3 = b3.pixel(3, 3)
        @Assert(p0.blue > 200 && nearU8(p0.alpha, 128, eps: 4))
        @Assert(p3.red > 200 && nearU8(p3.alpha, 128, eps: 4))

        let c4 = Canvas()
        c4.pushClipRect(Rect(0.0, 0.0, 6.0, 6.0))
        c4.pushClipPath(Path.builder().moveTo(0.0, 0.0).lineTo(10.0, 0.0).lineTo(10.0, 10.0).close().build())
        c4.fillRect(Rect(0.0, 0.0, 10.0, 10.0), Brush.solid(Color.RED))
        c4.popClip(); c4.popClip()
        let b4 = Bitmap(10, 10)
        CpuRasterizer().render(c4.build(), b4)
        @Assert(b4.pixel(1, 8).alpha == 0 && b4.pixel(2, 1).red == 255)
    }

    @TestCase
    public func shadowEffectAndImage(): Unit {
        let c = Canvas()
        let sh = Shadow(2.0, 2.0, 3.0, Color(0.0, 0.0, 0.0, alpha: 0.8))
        c.drawShadow(sh, rect: Some(Rect(2.0, 2.0, 4.0, 4.0)))
        let b = Bitmap(16, 16)
        CpuRasterizer().render(c.build(), b)
        @Assert(b.pixel(0, 0).alpha == 0)
        var shadowAlpha = 0
        for (x in 4..12) {
            if (b.pixel(x, 7).alpha > 0) { shadowAlpha += 1 }
        }
        @Assert(shadowAlpha > 0)

        // Multiply effect group
        let parent = Canvas()
        parent.fillRect(Rect(0.0, 0.0, 8.0, 8.0), Brush.solid(Color.WHITE))
        let child = Canvas()
        child.fillRect(Rect(0.0, 0.0, 4.0, 4.0), Brush.solid(Color.RED))
        parent.effectGroup(Rect(0.0, 0.0, 4.0, 4.0), child.commandsSnapshot(), mode: Multiply)
        let bm = Bitmap(8, 8)
        CpuRasterizer().render(parent.build(), bm)
        @Assert(bm.pixel(1, 1).red > 220 && bm.pixel(1, 1).green < 40)
        @Assert(bm.pixel(6, 6).red > 220 && bm.pixel(6, 6).green > 220 && bm.pixel(6, 6).blue > 220)

        // Linear mask
        let pm = Canvas()
        let cm = Canvas()
        cm.fillRect(Rect(0.0, 0.0, 10.0, 1.0), Brush.solid(Color.RED))
        pm.effectGroup(Rect(0.0, 0.0, 10.0, 1.0), cm.commandsSnapshot(), mask: Some(LinearMask(Point2(0.0, 0.0), Point2(10.0, 0.0), 1.0, 0.0)))
        let bmask = Bitmap(10, 1)
        CpuRasterizer().render(pm.build(), bmask)
        @Assert(bmask.pixel(1, 0).alpha > 200)
        @Assert(bmask.pixel(9, 0).alpha < 40)

        // Backdrop blur
        let pb = Canvas()
        let checker = Bitmap(10, 10)
        for (y in 0..8) {
            for (x in 0..8) {
                checker.setPixel(x, y, if ((x + y) % 2 == 0) { Rgba8(0, 0, 0) } else { Rgba8(255, 255, 255) })
            }
        }
        for (y in 8..10) { for (x in 0..10) { checker.setPixel(x, y, Rgba8(10, 20, 30)) } }
        for (y in 0..8) { for (x in 8..10) { checker.setPixel(x, y, Rgba8(10, 20, 30)) } }
        // 直接渲染到已有 checker 的位图
        pb.effectGroup(Rect(0.0, 0.0, 8.0, 8.0), Array<DrawCommand>(), backdropBlur: 2.0)
        let bb = checker
        CpuRasterizer().render(pb.build(), bb)
        let mid = bb.pixel(4, 4)
        @Assert(mid.red > 20 && mid.red < 235)
        let outside = bb.pixel(9, 9)
        @Assert(outside.red == 10 && outside.green == 20 && outside.blue == 30)

        // Image bilinear + nine-slice
        let img = Bitmap(2, 2)
        img.setPixel(0, 0, Rgba8(0, 0, 0))
        img.setPixel(1, 0, Rgba8(255, 255, 255))
        img.setPixel(0, 1, Rgba8(255, 255, 255))
        img.setPixel(1, 1, Rgba8(0, 0, 0))
        let ci = Canvas()
        ci.drawImage(img, Rect(0.0, 0.0, 4.0, 4.0))
        let bi = Bitmap(4, 4)
        CpuRasterizer().render(ci.build(), bi)
        let gray = bi.pixel(1, 1).red
        @Assert(gray > 40 && gray < 220)

        let img3 = Bitmap(3, 3)
        img3.fill(Rgba8(0, 255, 0))
        img3.setPixel(0, 0, Rgba8(255, 0, 0))
        img3.setPixel(2, 0, Rgba8(255, 0, 0))
        img3.setPixel(0, 2, Rgba8(255, 0, 0))
        img3.setPixel(2, 2, Rgba8(255, 0, 0))
        img3.setPixel(1, 1, Rgba8(0, 0, 255))
        let cn = Canvas()
        cn.drawImage(img3, Rect(0.0, 0.0, 9.0, 9.0), nineSlice: Some(1.0))
        let bn = Bitmap(9, 9)
        CpuRasterizer().render(cn.build(), bn)
        @Assert(bn.pixel(0, 0).red > 220 && bn.pixel(8, 8).red > 220)
        @Assert(bn.pixel(4, 4).blue > 200)
    }

    @TestCase
    public func textRunsAndDegradedLimits(): Unit {
        let glyph = Bitmap(2, 2)
        glyph.fill(Rgba8(0, 0, 0, alpha: 255))
        let run = TextRun([
            TextGlyph(bitmap: Some(glyph), x: 0.0, y: 2.0, advance: 5.0),
            TextGlyph(bitmap: Some(glyph), x: 5.0, y: 2.0, advance: 5.0),
            TextGlyph(bitmap: None, x: 10.0, y: 2.0, advance: 5.0)
        ], color: Color.RED)
        let c = Canvas()
        c.drawText(run)
        let b = Bitmap(16, 8)
        let stats = CpuRasterizer().render(c.build(), b)
        @Assert(b.pixel(0, 2).red > 220 && b.pixel(6, 3).red > 220)
        @Assert(stats.skippedGlyphs == 1)

        // 离屏上限降级
        let tiny = GfxLimits(maxOffscreenBytes: 4)
        let c2 = Canvas()
        c2.effectGroup(Rect(0.0, 0.0, 4.0, 4.0), Array<DrawCommand>())
        let b2 = Bitmap(4, 4)
        let st2 = CpuRasterizer(limits: tiny).render(c2.build(), b2)
        @Assert(st2.degraded)
        @Assert(st2.degradedReasons.size > 0)
    }

    @TestCase
    public func incrementalDirtyRendering(): Unit {
        let c = Canvas()
        let _ = c.fillRect(Rect(0.0, 0.0, 8.0, 8.0), Brush.solid(Color.BLUE))
        let id = c.fillRect(Rect(1.0, 1.0, 2.0, 2.0), Brush.solid(Color.GREEN))
        let scene1 = c.build()
        let a = Bitmap(8, 8)
        CpuRasterizer().render(scene1, a)
        @Assert(a.pixel(3, 3).blue > 220)

        let newCmd = DrawCommand(id, FillRect, rect: Some(Rect(3.0, 3.0, 4.0, 4.0)), brush: Some(Brush.solid(Color.RED)))
        let scene2 = scene1.replaceCommand(id, newCmd)
        let full = Bitmap(8, 8)
        CpuRasterizer().render(scene2, full)
        let inc = a.clone()
        CpuRasterizer().renderDirty(scene2, inc, Rect(1.0, 1.0, 6.0, 6.0))
        @Assert(inc.equalsBitmap(full))
        @Assert(inc.pixel(0, 0).blue > 220)

        let zero = CpuRasterizer().renderDirty(scene2, inc.clone(), Rect(1.0, 1.0, 0.0, 0.0))
        @Assert(zero.commands == 0)
        let det1 = Bitmap(8, 8)
        let det2 = Bitmap(8, 8)
        CpuRasterizer().render(scene2, det1)
        CpuRasterizer().render(scene2, det2)
        @Assert(det1.equalsBitmap(det2))
    }

    @TestCase
    public func glassFrostedSubsetAndDegrade(): Unit {
        // 棋盘格背景 + 玻璃 + 前景文本
        let bg = Canvas()
        bg.fillRect(Rect(0.0, 0.0, 16.0, 16.0), Brush.solid(Color.WHITE))
        let checker = Bitmap(16, 16)
        for (y in 0..16) {
            for (x in 0..16) {
                checker.setPixel(x, y, if (((x / 2) + (y / 2)) % 2 == 0) { Rgba8(0, 0, 0) } else { Rgba8(255, 255, 255) })
            }
        }
        let style = GlassStyle(blurRadius: 4.0, tint: Color(0.5, 0.7, 1.0, alpha: 0.5), quality: Low, highlight: 0.0)
        let gc = Canvas()
        gc.drawGlass(Rect(2.0, 2.0, 12.0, 12.0), 2.0, style)
        let out = checker.clone()
        let st = CpuRasterizer().render(gc.build(), out)
        let center = out.pixel(8, 8)
        @Assert(center.alpha > 200)
        @Assert(center.blue > center.red)
        @Assert(out.pixel(0, 0) == checker.pixel(0, 0))
        @Assert(!st.degraded)

        // 前景文本保持清晰
        let glyph = Bitmap(2, 2)
        glyph.fill(Rgba8(0, 0, 0, alpha: 255))
        let gcanvas = Canvas()
        gcanvas.drawGlass(Rect(2.0, 2.0, 12.0, 12.0), 2.0, style)
        gcanvas.drawText(TextRun([TextGlyph(bitmap: Some(glyph), x: 7.0, y: 7.0)], color: Color.RED))
        let out2 = checker.clone()
        CpuRasterizer().render(gcanvas.build(), out2)
        @Assert(out2.pixel(7, 7).red == 255 && out2.pixel(7, 7).green == 0)

        // 圆角与高光
        let hiStyle = GlassStyle(blurRadius: 2.0, tint: Color(0.4, 0.4, 0.4, alpha: 0.5), quality: Medium, highlight: 1.0)
        let hc = Canvas()
        hc.drawGlass(Rect(2.0, 2.0, 12.0, 12.0), 4.0, hiStyle)
        let hb = Bitmap(16, 16)
        hb.fill(Rgba8(128, 128, 128))
        CpuRasterizer().render(hc.build(), hb)
        @Assert(hb.pixel(0, 0).red == 128)
        @Assert(hb.pixel(8, 8).alpha == 255)
        // 靠近边缘处应比中心更亮（高光）
        let edge = hb.pixel(2, 8)
        let mid = hb.pixel(8, 8)
        @Assert(edge.red >= mid.red)

        // 高质量 / 折射在 CPU 下降级且输出与磨砂一致
        let hi = GlassStyle(blurRadius: 4.0, tint: Color(0.5, 0.7, 1.0, alpha: 0.5), quality: High, refraction: 0.5)
        let hc2 = Canvas()
        hc2.drawGlass(Rect(2.0, 2.0, 12.0, 12.0), 2.0, hi)
        let o1 = checker.clone()
        let stHi = CpuRasterizer().render(hc2.build(), o1)
        let o2 = checker.clone()
        let stLow = CpuRasterizer().render(gc.build(), o2)
        @Assert(stHi.degraded && stHi.glassDegraded)
        @Assert(o1.equalsBitmap(o2))

        // Off / opaqueFallback 不抓背景
        let off = GlassStyle(tint: Color(0.2, 0.3, 0.4, alpha: 0.5), quality: Off)
        let oc = Canvas()
        oc.drawGlass(Rect(2.0, 2.0, 12.0, 12.0), 2.0, off)
        let oo = checker.clone()
        CpuRasterizer().render(oc.build(), oo)
        let op = oo.pixel(8, 8)
        @Assert(op.alpha == 255 && op.red == quantize(0.2) && op.green == quantize(0.3))
        @Assert(stLow.commands >= 1)

        // 模糊半径上限降级
        let lim = GfxLimits(maxBlurRadius: 2)
        let big = GlassStyle(blurRadius: 10.0, tint: Color(0.5, 0.7, 1.0, alpha: 0.5), quality: Low)
        let bc = Canvas()
        bc.drawGlass(Rect(2.0, 2.0, 12.0, 12.0), 2.0, big)
        let bo = checker.clone()
        let stLim = CpuRasterizer(limits: lim).render(bc.build(), bo)
        @Assert(stLim.glassDegraded)

        // 玻璃缓存命中
        let cache = ContentCache(maxBytes: 1024 * 1024)
        let raster = CpuRasterizer(glassCache: cache)
        let t1 = checker.clone()
        let t2 = checker.clone()
        let c1 = Canvas()
        c1.drawGlass(Rect(2.0, 2.0, 12.0, 12.0), 2.0, style)
        let s1 = raster.render(c1.build(), t1)
        let s2 = raster.render(c1.build(), t2)
        @Assert(s1.glassCacheMisses == 1)
        @Assert(s2.glassCacheHits == 1)
    }

    @TestCase
    public func contentCacheEvictionAndGlassCacheEdge(): Unit {
        let cache = ContentCache(maxBytes: 20)
        let b = Bitmap(2, 2)
        cache.put("a", b)
        match (cache.get("a")) { case Some(_) => @Assert(true); case None => @Assert(false) }
        cache.put("b", b)
        @Assert(cache.usedBytes <= 20)
        @Assert(cache.size() == 1)
        var threw = false
        try {
            GlassStyle(blurRadius: -1.0)
        } catch (e: GfxException) {
            threw = e.kind.toString() == "InvalidArgument"
        }
        @Assert(threw)
        @Assert(GlassStyle().quality.toString() == "Low")
    }
}
