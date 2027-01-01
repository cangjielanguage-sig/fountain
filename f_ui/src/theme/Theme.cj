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
package fountain::f_ui.theme

import std.collection.{ArrayList, HashMap}
import fountain::f_gfx.geom.Color
import fountain::f_gfx.raster.GlassQuality
import fountain::f_ui.reactive.Signal
import fountain::f_ui.animation.{MotionTokens, TransitionSpec, EasingKind}

public enum DiagnosticKind {
    | Overflow
    | TextTruncated
    | MissingFont
    | GlassFallback
    | MissingToken

    public func toString(): String {
        match (this) {
            case Overflow => "Overflow"
            case TextTruncated => "TextTruncated"
            case MissingFont => "MissingFont"
            case GlassFallback => "GlassFallback"
            case MissingToken => "MissingToken"
        }
    }
}

public class LayoutDiagnostic {
    public let nodePath: String
    public let kind: DiagnosticKind
    public let axis: String

    public let desired: Float64
    public let available: Float64
    public let message: String

    public init(nodePath: String, kind: DiagnosticKind, axis: String, desired: Float64, available: Float64,
        message: String) {
        this.nodePath = nodePath
        this.kind = kind
        this.axis = axis
        this.desired = desired
        this.available = available
        this.message = message
    }
}

var nextTextStyleId: Int64 = 1

public class TextStyleToken {
    public let id: Int64
    public let family: String
    public let fontSizeFp: Float64
    public let weight: Int64
    public let letterSpacing: Float64
    public let lineHeight: Float64
    public let italic: Bool
    public let vertical: Bool

    public init(family: String, fontSizeFp: Float64, weight!: Int64 = 400, letterSpacing!: Float64 = 0.0,
        lineHeight!: Float64 = 1.2, italic!: Bool = false, vertical!: Bool = false) {
        this.id = nextTextStyleId
        nextTextStyleId += 1
        this.family = family
        this.fontSizeFp = fontSizeFp
        this.weight = weight
        this.letterSpacing = letterSpacing
        this.lineHeight = lineHeight
        this.italic = italic
        this.vertical = vertical
    }

    public func withFamily(family: String): TextStyleToken {
        TextStyleToken(family, this.fontSizeFp, weight: this.weight, letterSpacing: this.letterSpacing,
            lineHeight: this.lineHeight, italic: this.italic, vertical: this.vertical)
    }
}

public class ThemeColors {
    public let background: Color
    public let surface: Color
    public let surfaceAlt: Color
    public let text: Color
    public let textMuted: Color
    public let border: Color
    public let primary: Color
    public let onPrimary: Color
    public let accent: Color
    public let success: Color
    public let warning: Color
    public let danger: Color
    public let info: Color

    public init(background: Color, surface: Color, surfaceAlt: Color, text: Color, textMuted: Color,
        border: Color, primary: Color, onPrimary: Color, accent: Color, success: Color, warning: Color,
        danger: Color, info: Color) {
        this.background = background
        this.surface = surface
        this.surfaceAlt = surfaceAlt
        this.text = text
        this.textMuted = textMuted
        this.border = border
        this.primary = primary
        this.onPrimary = onPrimary
        this.accent = accent
        this.success = success
        this.warning = warning
        this.danger = danger
        this.info = info
    }
}

public class TypographyTokens {
    public let body: TextStyleToken
    public let label: TextStyleToken
    public let title: TextStyleToken

    public init(body: TextStyleToken, label: TextStyleToken, title: TextStyleToken) {
        this.body = body
        this.label = label
        this.title = title
    }

    public func withFamily(family: String): TypographyTokens {
        TypographyTokens(this.body.withFamily(family), this.label.withFamily(family), this.title.withFamily(family))
    }
}

public class SpacingTokens {
    public let xs: Float64
    public let sm: Float64
    public let md: Float64
    public let lg: Float64
    public let xl: Float64

    public init(xs!: Float64 = 4.0, sm!: Float64 = 8.0, md!: Float64 = 16.0, lg!: Float64 = 24.0,
        xl!: Float64 = 32.0) {
        this.xs = xs
        this.sm = sm
        this.md = md
        this.lg = lg
        this.xl = xl
    }
}

public class RadiusTokens {
    public let sm: Float64
    public let md: Float64
    public let lg: Float64
    public let full: Float64

    public init(sm!: Float64 = 4.0, md!: Float64 = 8.0, lg!: Float64 = 12.0, full!: Float64 = 9999.0) {
        this.sm = sm
        this.md = md
        this.lg = lg
        this.full = full
    }
}

public class ShadowSpec {
    public let offsetX: Float64
    public let offsetY: Float64
    public let blurRadius: Float64
    public let color: Color

    public init(offsetX: Float64, offsetY: Float64, blurRadius: Float64, color: Color) {
        this.offsetX = offsetX
        this.offsetY = offsetY
        this.blurRadius = blurRadius
        this.color = color
    }
}

public class ShadowTokens {
    public let sm: ShadowSpec
    public let md: ShadowSpec
    public let lg: ShadowSpec

    public init(sm: ShadowSpec, md: ShadowSpec, lg: ShadowSpec) {
        this.sm = sm
        this.md = md
        this.lg = lg
    }
}

public class GlassTokens {
    public let blurRadius: Float64
    public let tint: Color
    public let vibrancy: Float64
    public let refraction: Float64
    public let highlight: Float64
    public let quality: GlassQuality
    public let opaqueFallback: Bool

    public init(blurRadius!: Float64 = 12.0, tint!: Color = Color(0.9, 0.95, 1.0, alpha: 0.35),
        vibrancy!: Float64 = 0.2, refraction!: Float64 = 0.0, highlight!: Float64 = 0.5,
        quality!: GlassQuality = GlassQuality.Low, opaqueFallback!: Bool = false) {
        this.blurRadius = blurRadius
        this.tint = tint
        this.vibrancy = vibrancy
        this.refraction = refraction
        this.highlight = highlight
        this.quality = quality
        this.opaqueFallback = opaqueFallback
    }
}

public class StateStyle {
    public let background: Option<Color>
    public let foreground: Option<Color>
    public let borderColor: Option<Color>
    public let borderWidth: Option<Float64>
    public let radius: Option<Float64>
    public let opacity: Option<Float64>
    public let shadow: Option<ShadowSpec>

    public init(background!: Option<Color> = None, foreground!: Option<Color> = None,
        borderColor!: Option<Color> = None, borderWidth!: Option<Float64> = None,
        radius!: Option<Float64> = None, opacity!: Option<Float64> = None,
        shadow!: Option<ShadowSpec> = None) {
        this.background = background
        this.foreground = foreground
        this.borderColor = borderColor
        this.borderWidth = borderWidth
        this.radius = radius
        this.opacity = opacity
        this.shadow = shadow
    }
}

public class RoleStyle {
    public let background: Option<Color>
    public let foreground: Option<Color>
    public let borderColor: Option<Color>
    public let borderWidth: Option<Float64>
    public let radius: Option<Float64>
    public let padding: Option<Float64>
    public let font: Option<TextStyleToken>
    public let shadow: Option<ShadowSpec>
    public let glass: Option<GlassTokens>
    public let hover: Option<StateStyle>
    public let press: Option<StateStyle>
    public let focus: Option<StateStyle>
    public let disabled: Option<StateStyle>

    public init(background!: Option<Color> = None, foreground!: Option<Color> = None,
        borderColor!: Option<Color> = None, borderWidth!: Option<Float64> = None,
        radius!: Option<Float64> = None, padding!: Option<Float64> = None,
        font!: Option<TextStyleToken> = None, shadow!: Option<ShadowSpec> = None,
        glass!: Option<GlassTokens> = None, hover!: Option<StateStyle> = None,
        press!: Option<StateStyle> = None, focus!: Option<StateStyle> = None,
        disabled!: Option<StateStyle> = None) {
        this.background = background
        this.foreground = foreground
        this.borderColor = borderColor
        this.borderWidth = borderWidth
        this.radius = radius
        this.padding = padding
        this.font = font
        this.shadow = shadow
        this.glass = glass
        this.hover = hover
        this.press = press
        this.focus = focus
        this.disabled = disabled
    }
}

public class RoleStyles {
    public let text: RoleStyle
    public let label: RoleStyle
    public let button: RoleStyle
    public let surface: RoleStyle

    public init(text: RoleStyle, label: RoleStyle, button: RoleStyle, surface: RoleStyle) {
        this.text = text
        this.label = label
        this.button = button
        this.surface = surface
    }
}

/** 主题：token + 语义角色样式 + 自定义 token 回退。 */
var nextThemeId: Int64 = 1

public class Theme <: Equatable<Theme> {
    public let id: Int64
    public let colors: ThemeColors
    public let typography: TypographyTokens
    public let spacing: SpacingTokens
    public let radii: RadiusTokens
    public let shadows: ShadowTokens
    public let glass: GlassTokens
    public let roles: RoleStyles
    public let motion: MotionTokens
    let extras: HashMap<String, String>

    public init(colors: ThemeColors, typography: TypographyTokens, spacing: SpacingTokens, radii: RadiusTokens,
        shadows: ShadowTokens, glass: GlassTokens, roles: RoleStyles,
        extras!: HashMap<String, String> = HashMap<String, String>(), motion!: MotionTokens = MotionTokens()) {
        this.id = nextThemeId
        nextThemeId += 1
        this.colors = colors
        this.typography = typography
        this.spacing = spacing
        this.radii = radii
        this.shadows = shadows
        this.glass = glass
        this.roles = roles
        this.motion = motion
        this.extras = extras
    }

    public operator func ==(other: Theme): Bool {
        this.id == other.id
    }

    public static func light(): Theme {
        let colors = ThemeColors(
            Color(1.0, 1.0, 1.0), Color(0.965, 0.97, 0.98), Color(0.90, 0.91, 0.93),
            Color(0.07, 0.09, 0.15), Color(0.35, 0.38, 0.45), Color(0.80, 0.82, 0.86),
            Color(0.11, 0.31, 0.85), Color(1.0, 1.0, 1.0), Color(0.55, 0.25, 0.85),
            Color(0.08, 0.50, 0.22), Color(0.72, 0.42, 0.0), Color(0.78, 0.14, 0.14),
            Color(0.08, 0.42, 0.72))
        return buildDefault(colors, "Sans")
    }

    public static func dark(): Theme {
        let colors = ThemeColors(
            Color(0.05, 0.07, 0.10), Color(0.09, 0.11, 0.15), Color(0.14, 0.17, 0.22),
            Color(0.94, 0.95, 0.97), Color(0.68, 0.72, 0.78), Color(0.24, 0.28, 0.34),
            Color(0.45, 0.62, 1.0), Color(0.02, 0.04, 0.10), Color(0.75, 0.55, 1.0),
            Color(0.25, 0.75, 0.45), Color(0.95, 0.65, 0.15), Color(0.95, 0.35, 0.35),
            Color(0.35, 0.68, 0.95))
        return buildDefault(colors, "Sans")
    }

    static func buildDefault(colors: ThemeColors, family: String): Theme {
        let typography = TypographyTokens(
            TextStyleToken(family, 16.0, weight: 400, lineHeight: 1.4),
            TextStyleToken(family, 14.0, weight: 600, lineHeight: 1.3),
            TextStyleToken(family, 24.0, weight: 700, lineHeight: 1.2))
        let spacing = SpacingTokens()
        let radii = RadiusTokens()
        let shadows = ShadowTokens(
            ShadowSpec(0.0, 1.0, 2.0, Color(0.0, 0.0, 0.0, alpha: 0.12)),
            ShadowSpec(0.0, 2.0, 6.0, Color(0.0, 0.0, 0.0, alpha: 0.18)),
            ShadowSpec(0.0, 6.0, 16.0, Color(0.0, 0.0, 0.0, alpha: 0.24)))
        let glass = GlassTokens()
        let buttonHover = StateStyle(background: Some(surfaceMix(colors.primary, 220.0)))
        let buttonPress = StateStyle(background: Some(surfaceMix(colors.primary, 180.0)))
        let buttonFocus = StateStyle(borderColor: Some(colors.accent), borderWidth: Some(2.0))
        let buttonDisabled = StateStyle(background: Some(colors.surfaceAlt), foreground: Some(colors.textMuted))
        let roles = RoleStyles(
            RoleStyle(foreground: Some(colors.text), font: Some(typography.body), padding: Some(0.0)),
            RoleStyle(foreground: Some(colors.text), font: Some(typography.label), padding: Some(0.0)),
            RoleStyle(background: Some(colors.primary), foreground: Some(colors.onPrimary),
                radius: Some(radii.md), padding: Some(12.0), font: Some(typography.label),
                hover: Some(buttonHover), press: Some(buttonPress), focus: Some(buttonFocus),
                disabled: Some(buttonDisabled)),
            RoleStyle(background: Some(colors.surface), borderColor: Some(colors.border), borderWidth: Some(1.0),
                radius: Some(radii.lg), padding: Some(spacing.md), shadow: Some(shadows.sm)))
        Theme(colors, typography, spacing, radii, shadows, glass, roles)
    }

    public func withTypography(typography: TypographyTokens): Theme {
        Theme(this.colors, typography, this.spacing, this.radii, this.shadows, this.glass, this.roles, extras: this.extras)
    }

    public func withFontFamily(family: String): Theme {
        let oldRoles = this.roles
        let newRoles = RoleStyles(
            withRoleFont(oldRoles.text, optionOr(oldRoles.text.font, this.typography.body).withFamily(family)),
            withRoleFont(oldRoles.label, optionOr(oldRoles.label.font, this.typography.label).withFamily(family)),
            withRoleFont(oldRoles.button, optionOr(oldRoles.button.font, this.typography.label).withFamily(family)),
            oldRoles.surface)
        Theme(this.colors, this.typography.withFamily(family), this.spacing, this.radii, this.shadows, this.glass,
            newRoles, extras: this.extras)
    }

    public func withMotion(motion: MotionTokens): Theme {
        Theme(this.colors, this.typography, this.spacing, this.radii, this.shadows, this.glass, this.roles,
            extras: this.extras, motion: motion)
    }

    public func withGlass(glass: GlassTokens): Theme {
        Theme(this.colors, this.typography, this.spacing, this.radii, this.shadows, glass, this.roles,
            extras: this.extras)
    }

    public func withRoles(roles: RoleStyles): Theme {
        Theme(this.colors, this.typography, this.spacing, this.radii, this.shadows, this.glass, roles,
            extras: this.extras)
    }

    public func withExtra(key: String, value: String): Theme {
        let copy = HashMap<String, String>()
        for ((k, v) in this.extras) {
            copy.add(k, v)
        }
        copy.add(key, value)
        Theme(this.colors, this.typography, this.spacing, this.radii, this.shadows, this.glass, this.roles,
            extras: copy)
    }

    /** 读取扩展 token；未定义时回退基础主题默认值并记录 MissingToken 诊断。 */
    public func customToken(key: String, diagnostics!: Option<ArrayList<LayoutDiagnostic>> = None,
        nodePath!: String = ""): String {
        match (this.extras.get(key)) {
            case Some(v) => v
            case None =>
                let base = Theme.light().extras
                match (base.get(key)) {
                    case Some(v) => v
                    case None =>
                        match (diagnostics) {
                            case Some(list) =>
                                list.add(LayoutDiagnostic(nodePath, DiagnosticKind.MissingToken, "",
                                    0.0, 0.0, "未定义扩展 token：${key}，回退为空默认值"))
                            case None => ()
                        }
                        ""
                }
        }
    }
}

func withRoleFont(role: RoleStyle, font: TextStyleToken): RoleStyle {
    RoleStyle(background: role.background, foreground: role.foreground, borderColor: role.borderColor,
        borderWidth: role.borderWidth, radius: role.radius, padding: role.padding, font: Some(font),
        shadow: role.shadow, glass: role.glass, hover: role.hover, press: role.press, focus: role.focus,
        disabled: role.disabled)
}

/** 调整亮度（factor < 255 变暗，> 255 变亮）。 */
func surfaceMix(color: Color, factor: Float64): Color {
    let s = factor / 255.0
    let r = if (s <= 1.0) { color.red * s } else { color.red + (1.0 - color.red) * (s - 1.0) }
    let g = if (s <= 1.0) { color.green * s } else { color.green + (1.0 - color.green) * (s - 1.0) }
    let b = if (s <= 1.0) { color.blue * s } else { color.blue + (1.0 - color.blue) * (s - 1.0) }
    Color(r, g, b, alpha: color.alpha)
}

/** 主题控制器：通过信号切换主题，视图读取当前主题形成依赖。 */
public class ThemeController {
    public let signal: Signal<Theme>

    public init(initial!: Theme = Theme.light()) {
        this.signal = Signal<Theme>(initial)
    }

    public func theme(): Theme {
        this.signal.value
    }

    public func setTheme(theme: Theme): Unit {
        this.signal.value = theme
    }

    public func toggle(light: Theme, dark: Theme): Unit {
        if (this.signal.value.colors.background.red > 0.5) {
            this.signal.value = dark
        } else {
            this.signal.value = light
        }
    }
}

func optionOr(opt: Option<TextStyleToken>, fallback: TextStyleToken): TextStyleToken {
    match (opt) {
        case Some(v) => v
        case None => fallback
    }
}
