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

import std.collection.HashMap
import std.math.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.geom.*
import fountain::f_ui.layout.*
import fountain::f_ui.theme.Theme
import fountain::f_ui.style.*

@Test
public class CssAdvancedTest {
    func near(a: Float64, b: Float64): Bool {
        abs(a - b) < 1e-6
    }

    func fgDebug(r: ResolvedStyle): String {
        match (r.foreground) { case Some(c) => c.red.toString() + "," + c.green.toString(); case None => "none" }
    }

    func env(): UiEnv {
        UiEnv(dpr: 1.0)
    }

    func resolved(mod: Modifier): ResolvedStyle {
        resolveStyle(RoleStyle(), mod, InteractionFlags(), Theme.light(), env())
    }

    @TestCase
    public func mediaSupportsAndLayers(): Unit {
        let css = """
        @layer base, theme;
        @supports (background: red) {
            .sup { background: #00ff00; }
        }
        @supports (unknown-prop: 1) {
            .nosup { background: #ff00ff; }
        }
        @layer base { .box { background: #112233; } }
        @layer theme { .box { background: #445566; } }
        @layer base { .box { color: #ff0000 !important; } }
        @layer theme { .box { color: #00ff00; } }
        @media (max-width: 500px) { .box { border-radius: 3px; } }
        @media (prefers-color-scheme: dark) { .box { opacity: 0.25; } }
        @media (prefers-reduced-motion: reduce) { .box { opacity: 0.5; } }
        """
        let sheet = StyleSheet.parse(css)
        let small = sheet.modifierFor("div", "", "box",
            media: CssMedia(widthPx: 400.0, heightPx: 800.0, prefersDark: false, reduceMotion: false))
        let rSmall = resolved(small)
        // @layer theme 覆盖 base；base 的 !important 又覆盖 theme 非重要声明
        let bg = rSmall.background.getOrThrow()
        @Assert(near(bg.red, 68.0 / 255.0) && near(bg.green, 85.0 / 255.0))
        let fg = rSmall.foreground.getOrThrow()
        @Assert(near(fg.red, 1.0) && near(fg.green, 0.0))
        @Assert(near(rSmall.radiusPx, 3.0))
        @Assert(near(rSmall.opacity, 1.0))
        // 宽屏不命中小屏媒体查询；暗色与减少动效分别命中
        let wide = sheet.modifierFor("div", "", "box",
            media: CssMedia(widthPx: 900.0, heightPx: 800.0, prefersDark: true, reduceMotion: false))
        let rWide = resolved(wide)
        @Assert(near(rWide.radiusPx, 0.0))
        @Assert(near(rWide.opacity, 0.25))
        let reduce = sheet.modifierFor("div", "", "box",
            media: CssMedia(widthPx: 400.0, prefersDark: false, reduceMotion: true))
        @Assert(near(resolved(reduce).opacity, 0.5))
        // @supports 命中/未命中
        let sup = resolved(sheet.modifierFor("div", "", "sup"))
        @Assert(near(sup.background.getOrThrow().green, 1.0))
        let nosup = resolved(sheet.modifierFor("div", "", "nosup"))
        @Assert(nosup.background.isNone())
    }

    @TestCase
    public func mathFunctionsAndColorFunctions(): Unit {
        let css = """
        .box {
            padding: calc(10px + 5px);
            width: clamp(50px, 120px, 100px);
            height: max(10px, 24px);
            border-radius: calc(2px * 3);
            color: rgb(255, 0, 0);
            background: rgba(0, 0, 255, 0.5);
            border: 2px solid hsl(120, 100%, 50%);
        }
        """
        let sheet = StyleSheet.parse(css)
        let r = resolved(sheet.modifierFor("div", "", "box"))
        @Assert(near(r.paddingTopPx, 15.0) && near(r.paddingLeftPx, 15.0))
        @Assert(r.widthVp.getOrThrow() == 100.0 && r.heightVp.getOrThrow() == 24.0)
        @Assert(near(r.radiusPx, 6.0))
        let fg = r.foreground.getOrThrow()
        @Assert(near(fg.red, 1.0) && near(fg.green, 0.0) && near(fg.blue, 0.0) && near(fg.alpha, 1.0))
        let bg = r.background.getOrThrow()
        @Assert(near(bg.red, 0.0) && near(bg.blue, 1.0) && near(bg.alpha, 0.5))
        let bc = r.borderColor.getOrThrow()
        @Assert(near(bc.red, 0.0) && near(bc.green, 1.0) && near(bc.blue, 0.0))
        @Assert(near(r.borderWidthPx, 2.0))
    }

    @TestCase
    public func selectorsCombinatorsAndInheritance(): Unit {
        let css = """
        ul > li.item { color: rgb(255, 0, 0); }
        li[data-theme=dark] { background: rgba(0, 0, 255, 0.5); }
        li:first-child { border-radius: 2px; }
        li:nth-child(2) { padding: 0 0 0 8px; }
        li:not(.active) { opacity: 0.4; }
        li:is(.active, .missing) { border: 2px solid hsl(120, 100%, 50%); }
        li + li { margin-top: 3px; }
        li ~ li { margin-left: 6px; }
        .parent { color: #ff0000; font-family: Sans; font-size: 14px; }
        .child { font-size: 12px; }
        """
        let sheet = StyleSheet.parse(css)
        let root = CssElement("div", id: "app", classes: ["parent"])
        let list = root.child("ul", classes: ["list"])
        let li1 = list.child("li", classes: ["item"])
        let attrs = HashMap<String, String>()
        attrs.add("data-theme", "dark")
        let li2 = list.child("li", classes: ["item", "active"], attrs: attrs)
        let li3 = list.child("li", classes: ["item"])
        // 三个条目都命中 ul > li.item 与 *:not/.active 等规则
        let r1 = resolved(sheet.modifierForElement(li1))
        @Assert(near(r1.foreground.getOrThrow().red, 1.0))
        @Assert(near(r1.radiusPx, 2.0))
        @Assert(near(r1.paddingLeftPx, 0.0))
        @Assert(near(r1.opacity, 0.4))

        let r2 = resolved(sheet.modifierForElement(li2))
        @Assert(near(r2.background.getOrThrow().blue, 1.0) && near(r2.background.getOrThrow().alpha, 0.5))
        @Assert(near(r2.paddingLeftPx, 8.0))
        // li2 是 .active：不命中 not(.active)，命中 is(.active)
        @Assert(near(r2.opacity, 1.0))
        @Assert(near(r2.borderWidthPx, 2.0) && near(r2.borderColor.getOrThrow().green, 1.0))

        let r3 = resolved(sheet.modifierForElement(li3))

        @Assert(near(r3.opacity, 0.4))
        // 继承：父元素 color/font 传递给未声明 color/font 的子元素
        let parentEl = CssElement("div", id: "p", classes: ["parent"])
        let parentMod = sheet.modifierForElement(parentEl)
        let parentResolved = resolved(parentMod)
        let childEl = parentEl.child("span", classes: ["child"])
        let childMod = sheet.modifierForElement(childEl, parent: Some(parentResolved))
        let childResolved = resolved(childMod)
        @Assert(near(childResolved.foreground.getOrThrow().red, 1.0))
        let cf = childResolved.font.getOrThrow()
        @Assert(cf.family == "Sans" && near(cf.fontSizeFp, 12.0))
        // 子元素自带 color 时不继承父级 color
        let css2 = StyleSheet.parse(".parent { color: #ff0000; } .child { color: #00ff00; }")
        let p2 = CssElement("div", id: "p", classes: ["parent"])
        let p2r = resolved(css2.modifierForElement(p2))
        let c2 = p2.child("span", classes: ["child"])
        let c2r = resolved(css2.modifierForElement(c2, parent: Some(p2r)))
        @Assert(near(c2r.foreground.getOrThrow().green, 1.0) && near(c2r.foreground.getOrThrow().red, 0.0))
    }
}
