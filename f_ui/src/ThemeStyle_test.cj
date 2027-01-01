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
package fountain::f_ui

import std.collection.ArrayList
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.geom.*
import fountain::f_gfx.base.{Bitmap, Rgba8}
import fountain::f_gfx.raster.*
import fountain::f_ui.reactive.*
import fountain::f_ui.layout.*
import fountain::f_ui.theme.*
import fountain::f_ui.style.*
import fountain::f_ui.animation.*
import fountain::f_ui.widgets.*
import fountain::f_ui.runtime.*

func sameCol(a: Color, b: Color): Bool {
    nearVal(a.red, b.red) && nearVal(a.green, b.green) && nearVal(a.blue, b.blue) && nearVal(a.alpha, b.alpha)
}

func optColEq(a: Option<Color>, b: Color): Bool {
    match (a) {
        case Some(c) => sameCol(c, b)
        case None => false
    }
}

@Test
public class ThemeStyleTest {
    @TestCase
    public func themeTokensAndContrast(): Unit {
        let light = Theme.light()
        let dark = Theme.dark()
        @Assert(contrastRatio(light.colors.background, light.colors.text) >= 4.5)
        @Assert(contrastRatio(light.colors.surface, light.colors.text) >= 4.5)
        @Assert(contrastRatio(light.colors.primary, light.colors.onPrimary) >= 4.5)
        @Assert(contrastRatio(dark.colors.background, dark.colors.text) >= 4.5)
        @Assert(contrastRatio(dark.colors.surface, dark.colors.text) >= 4.5)
        @Assert(contrastRatio(dark.colors.primary, dark.colors.onPrimary) >= 4.5)
        @Assert(light.typography.body.fontSizeFp > 0.0 && light.spacing.md > 0.0 && light.radii.md > 0.0)
        @Assert(light.glass.blurRadius > 0.0)
        @Assert(light.roles.button.background.isSome())
    }

    @TestCase
    public func themeScopeAndControllerSwitch(): Unit {
        let controller = ThemeController(initial: Theme.light().withFontFamily("Sans"))
        let dark = Theme.dark().withFontFamily("Sans")
        let app = UiApp({ =>
            ThemeScope(controller.theme(), Button("", modifier: Modifier.empty().size(Vp(40.0), Vp(40.0))))
        }, options: UiOptions(theme: Theme.light().withFontFamily("Sans"), viewportWidthVp: 60.0,
            viewportHeightVp: 60.0, textEngine: Some(newUiEngine())))
        app.frame()
        let bmp1 = app.renderToBitmap()
        let p1 = bmp1.pixel(20, 20)
        // 亮色主色 (0.11,0.31,0.85) -> (28,79,217)
        @Assert(Int64(p1.red) < 60 && Int64(p1.blue) > 180)

        controller.setTheme(dark)
        app.frame()
        let bmp2 = app.renderToBitmap()
        let p2 = bmp2.pixel(20, 20)
        // 暗色主色 (0.45,0.62,1.0) -> (115,158,255)
        @Assert(Int64(p2.red) > 90 && Int64(p2.blue) > 230)

        // 局部作用域：行内两个按钮分别属暗/亮
        let scoped = frameOnce({ =>
            Row([
                ThemeScope(Theme.dark().withFontFamily("Sans"),
                    Button("", modifier: Modifier.empty().size(Vp(40.0), Vp(40.0)))),
                Button("", modifier: Modifier.empty().size(Vp(40.0), Vp(40.0)))
            ])
        }, options: Some(UiOptions(theme: Theme.light().withFontFamily("Sans"), viewportWidthVp: 100.0,
            viewportHeightVp: 60.0, textEngine: Some(newUiEngine()))))
        let bmp3 = scoped.renderToBitmap()
        let darkPx = bmp3.pixel(20, 20)
        let lightPx = bmp3.pixel(60, 20)
        @Assert(Int64(darkPx.red) > 90 && Int64(lightPx.red) < 60)
    }

    @TestCase
    public func missingTokenFallback(): Unit {
        let t = Theme.light().withExtra("brand", "fountain")
        @Assert(t.customToken("brand") == "fountain")
        let diags = ArrayList<LayoutDiagnostic>()
        let v = t.customToken("unknown-token", diagnostics: Some(diags), nodePath: "root/Text[0]")
        @Assert(v == "" && diags.size == 1)
        @Assert(diags[0].kind.toString() == "MissingToken")
    }

    @TestCase
    public func modifierOrderPhasesAndLayoutSpec(): Unit {
        let red = Color(1.0, 0.0, 0.0)
        let blue = Color(0.0, 0.0, 1.0)
        let theme = Theme.light()
        let env = UiEnv()
        let m = Modifier.empty().background(red).background(blue)
        @Assert(!m.requiresLayout())
        let r = resolveStyle(RoleStyle(), m, InteractionFlags(), theme, env)
        @Assert(optColEq(r.background, blue))

        let pad = Modifier.empty().padding(Vp(8.0)).width(Vp(100.0)).height(Vp(40.0)).align(Alignment.Center)
        @Assert(pad.requiresLayout())
        let ml = modifierLayout(pad)
        @Assert(ml.paddingVp == Some(8.0) && ml.widthVp == Some(100.0) && ml.heightVp == Some(40.0))
        @Assert(match (ml.align) {
            case Some(a) => a.toString() == "Center"
            case None => false
        })
        let r2 = resolveStyle(RoleStyle(), pad, InteractionFlags(), theme, env)
        @Assert(nearVal(r2.paddingPx, 8.0) && r2.widthVp == Some(100.0))

        // then 顺序与覆盖
        let first = Modifier.empty().background(red).then(Modifier.empty().background(blue))
        let r3 = resolveStyle(RoleStyle(), first, InteractionFlags(), theme, env)
        @Assert(optColEq(r3.background, blue))

        // 各修饰器阶段
        let ops = Modifier.empty().background(red).padding(Vp(4.0)).opacity(0.5).opsSnapshot()
        @Assert(ops.size == 3)
        @Assert(ops[0].phase.toString() == "Paint")
        @Assert(ops[1].phase.toString() == "Layout")
        @Assert(ops[2].phase.toString() == "Paint")
    }

    @TestCase
    public func stylePriorityAndStateOverlay(): Unit {
        let red = Color(1.0, 0.0, 0.0)
        let green = Color(0.0, 1.0, 0.0)
        let blue = Color(0.0, 0.0, 1.0)
        let gray = Color(0.5, 0.5, 0.5)
        let gold = Color(1.0, 0.8, 0.0)
        let yellow = Color(1.0, 1.0, 0.0)
        let role = RoleStyle(
            background: Some(red),
            hover: Some(StateStyle(background: Some(green))),
            press: Some(StateStyle(background: Some(blue))),
            focus: Some(StateStyle(borderColor: Some(gold), borderWidth: Some(2.0))),
            disabled: Some(StateStyle(background: Some(gray)))
        )
        let theme = Theme.light()
        let env = UiEnv()
        let local = Modifier.empty().background(yellow)
        // 局部修饰器覆盖角色基础
        let r0 = resolveStyle(role, local, InteractionFlags(), theme, env)
        @Assert(optColEq(r0.background, yellow))
        // 局部 Modifier 覆盖状态样式（主题→角色→状态→局部）
        let r1 = resolveStyle(role, local, InteractionFlags(hovered: true), theme, env)
        @Assert(optColEq(r1.background, yellow))
        // focus 与 hover 同时：焦点描边生效，但局部背景仍保留
        let r2 = resolveStyle(role, local, InteractionFlags(hovered: true, focused: true), theme, env)
        @Assert(optColEq(r2.background, yellow) && optColEq(r2.borderColor, gold) && nearVal(r2.borderWidthPx, 2.0))
        // 局部覆盖优先于 press/disabled 状态
        let r3 = resolveStyle(role, local, InteractionFlags(hovered: true, pressed: true), theme, env)
        @Assert(optColEq(r3.background, yellow))
        let r4 = resolveStyle(role, local, InteractionFlags(hovered: true, pressed: true, focused: true, disabled: true), theme, env)
        @Assert(optColEq(r4.background, yellow) && optColEq(r4.borderColor, gold))
    }

    @TestCase
    public func glassMappingFallbackAndForegroundOrder(): Unit {
        let glassTheme = Theme.light().withFontFamily("Sans").withGlass(GlassTokens(blurRadius: 20.0,
            tint: Color(0.5, 0.6, 0.9, alpha: 0.4), vibrancy: 0.3, highlight: 0.5, quality: GlassQuality.Low))
        let view = { =>
            Stack([
                Text("A")
            ], modifier: Modifier.empty().glass().size(Vp(100.0), Vp(60.0)))
        }
        let app = frameOnce(view, options: Some(UiOptions(theme: glassTheme, viewportWidthVp: 100.0,
            viewportHeightVp: 60.0, textEngine: Some(newUiEngine()))))
        let scene = app.paintScene()
        var glassIdx = -1
        var textIdx = -1
        var glassBlur = -1.0
        for (i in 0..scene.commands.size) {
            let c = scene.commands[i]
            match (c.kind) {
                case DrawGlass =>
                    glassIdx = i
                    match (c.glass) {
                        case Some(gs) => glassBlur = gs.blurRadius
                        case None => ()
                    }
                case DrawTextRun =>
                    textIdx = i
                case _ => ()
            }
        }
        @Assert(glassIdx >= 0 && textIdx > glassIdx)
        @Assert(nearVal(glassBlur, 20.0))
        @Assert(app.stats().glassFallbacks == 0)

        // 减少透明效果 → 不透明回退且不产生 DrawGlass
        let reduced = frameOnce(view, options: Some(UiOptions(theme: glassTheme, viewportWidthVp: 100.0,
            viewportHeightVp: 60.0, reduceTransparency: true, textEngine: Some(newUiEngine()))))
        var hasGlass = false
        var hasOpaque = false
        for (c in reduced.paintScene().commands) {
            match (c.kind) {
                case DrawGlass => hasGlass = true
                case FillRoundedRect | FillRect => hasOpaque = true
                case _ => ()
            }
        }
        @Assert(!hasGlass && hasOpaque)
        @Assert(reduced.stats().glassFallbacks >= 1)
        var hasDiag = false
        for (d in reduced.stats().diagnostics) {
            if (d.kind.toString() == "GlassFallback") { hasDiag = true }
        }
        @Assert(hasDiag)
    }
}

@Test
public class StyleColorFontTest {
    @TestCase
    public func hexNamedAndForegroundFontOverride(): Unit {
        let c1 = ColorCodec.parse("#336699")
        @Assert(nearVal(c1.red, Float64(0x33) / 255.0) && nearVal(c1.blue, Float64(0x99) / 255.0) && nearVal(c1.alpha, 1.0))
        let c2 = ColorCodec.parse("#f00")
        @Assert(nearVal(c2.red, 1.0) && nearVal(c2.green, 0.0))
        let c3 = ColorCodec.parse("#11223380")
        @Assert(nearVal(c3.alpha, Float64(0x80) / 255.0))
        let red = ColorCodec.parse("red")
        @Assert(nearVal(red.red, 1.0) && nearVal(red.green, 0.0))
        var bad = false
        try { ColorCodec.parse("#xyz") } catch (e: UiException) { bad = true }
        @Assert(bad)
        let env = UiEnv(dpr: 1.0)
        let theme = Theme.light()
        let m = Modifier.empty().foreground(red).font(family: "Mono", size: 24.0, weight: 700, italic: true,
            lineHeight: 32.0, letterSpacing: 1.5)
        let r = resolveStyle(RoleStyle(), m, InteractionFlags(), theme, env)
        @Assert(optColEq(r.foreground, red))
        let f = r.font.getOrThrow()
        @Assert(f.family == "Mono" && f.fontSizeFp == 24.0 && f.weight == 700 && f.italic && f.lineHeight == 32.0 &&
            f.letterSpacing == 1.5)
    }
}

@Test
public class GradientStyleTest {
    @TestCase
    public func backgroundGradientResolveAndRender(): Unit {
        let m = Modifier.empty().backgroundGradient([Color(1.0, 0.0, 0.0), Color(0.0, 0.0, 1.0)])
        let r = resolveStyle(RoleStyle(), m, InteractionFlags(), Theme.light(), UiEnv(dpr: 1.0))
        @Assert(r.gradient.isSome() && r.gradient.getOrThrow().size == 2)
        // 局部纯色 background 覆盖渐变
        let r2 = resolveStyle(RoleStyle(), m.background(Color(0.0, 1.0, 0.0)), InteractionFlags(), Theme.light(), UiEnv(dpr: 1.0))
        @Assert(r2.gradient.isNone() && r2.background.isSome())
        var bad = false
        try { Modifier.empty().backgroundGradient([Color.RED]) } catch (e: UiException) { bad = true }
        @Assert(bad)
        let app = UiApp({ => Column([], modifier: Modifier.empty().backgroundGradient(
            [Color(1.0, 0.0, 0.0), Color(0.0, 0.0, 1.0)]).size(Vp(40.0), Vp(20.0))) },
            options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 40.0, viewportHeightVp: 20.0))
        let bmp = app.renderToBitmap()
        let left = bmp.pixel(1, 10)
        let right = bmp.pixel(38, 10)
        @Assert(left.red > right.red && right.blue > left.blue)
    }
}

@Test
public class BoxStyleTest {
    @TestCase
    public func backgroundImageAndClip(): Unit {
        let bmp = Bitmap(4, 4)
        bmp.fill(Rgba8(0, 255, 0, alpha: 255))
        let m = Modifier.empty().backgroundImage(bmp).clip()
        let r = resolveStyle(RoleStyle(), m, InteractionFlags(), Theme.light(), UiEnv(dpr: 1.0))
        @Assert(r.backgroundImage.isSome() && r.clip)
        let app = UiApp({ => Column([], modifier: m.size(Vp(40.0), Vp(20.0))) },
            options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 40.0, viewportHeightVp: 20.0))
        let out = app.renderToBitmap()
        let px = out.pixel(2, 2)
        @Assert(px.green > px.red && px.alpha > 0)
    }
}

@Test
public class ThemeMotionTest {
    @TestCase
    public func motionTokensDefaultAndWithMotion(): Unit {
        let t = Theme.light()
        @Assert(t.motion.normal.durationMs == 200 && t.motion.fast.durationMs == 120)
        let custom = MotionTokens(fast: TransitionSpec(durationMs: 80),
            normal: TransitionSpec(durationMs: 150), slow: TransitionSpec(durationMs: 300))
        let t2 = t.withMotion(custom)
        @Assert(t2.motion.normal.durationMs == 150 && t2.motion.fast.durationMs == 80)
    }
}

@Test
public class TextAlignStyleTest {
    @TestCase
    public func textAlignResolveAndRender(): Unit {
        let m = Modifier.empty().foreground(ColorCodec.parse("#00ff00")).textAlign(TextAlign.Center)
        let r = resolveStyle(RoleStyle(), m, InteractionFlags(), Theme.light(), UiEnv(dpr: 1.0))
        @Assert(r.textAlign.toString() == "Center")
        let app = UiApp({ => Text("Hi", modifier: m.size(Vp(100.0), Vp(30.0))) },
            options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 100.0, viewportHeightVp: 30.0))
        let bmp = app.renderToBitmap()
        @Assert(bmp.width == 100 && bmp.height == 30)
    }
}

@Test
public class StateStyleExtTest {
    @TestCase
    public func stateRadiusOpacityShadow(): Unit {
        let role = RoleStyle(background: Some(Color(0.5, 0.5, 0.5)),
            hover: Some(StateStyle(radius: Some(12.0), opacity: Some(0.5),
                shadow: Some(ShadowSpec(1.0, 2.0, 3.0, Color(0.0, 0.0, 0.0, alpha: 0.2))))))
        let r = resolveStyle(role, Modifier.empty(), InteractionFlags(hovered: true), Theme.light(), UiEnv(dpr: 2.0))
        @Assert(nearVal(r.radiusPx, 24.0) && nearVal(r.opacity, 0.5) && r.shadow.isSome())
    }
}
