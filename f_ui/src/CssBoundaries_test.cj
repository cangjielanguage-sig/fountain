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
import fountain::f_ui.layout.*
import fountain::f_ui.theme.Theme
import fountain::f_ui.style.*

@Test
public class CssBoundariesTest {
    func near(a: Float64, b: Float64): Bool {
        abs(a - b) < 1e-6
    }

    func env(): UiEnv {
        UiEnv(dpr: 1.0)
    }

    func resolved(mod: Modifier): ResolvedStyle {
        resolveStyle(RoleStyle(), mod, InteractionFlags(), Theme.light(), env())
    }

    func vpMedia(): CssMedia {
        CssMedia(widthPx: 800.0, heightPx: 600.0)
    }

    @TestCase
    public func keyframesAndAnimationSampling(): Unit {
        let css = """
        @keyframes pulse {
            from { opacity: 0; transform: translateX(0px); background-color: #ff0000; border-radius: 0px; }
            50% { opacity: 1; transform: translateX(10px); background-color: #00ff00; border-radius: 8px; }
            to { opacity: 0; transform: translateX(0px); background-color: #0000ff; border-radius: 0px; }
        }
        @keyframes fade {
            from { opacity: 0; }
            to { opacity: 1; }
        }
        .box { animation: pulse 1000ms linear infinite; }
        .alt { animation: fade 1000ms linear infinite alternate; }
        .ease { animation: fade 1000ms ease-in 1; }
        .delayed { animation-name: fade; animation-duration: 1000ms; animation-delay: 500ms; animation-timing-function: linear; }
        .once { animation: fade 500ms linear 2; }
        """
        let sheet = StyleSheet.parse(css)
        let kf = sheet.keyframes("pulse").getOrThrow()
        @Assert(kf.frames.size == 3)
        @Assert(near(kf.frames[0].percent, 0.0) && near(kf.frames[1].percent, 50.0) &&
            near(kf.frames[2].percent, 100.0))
        // 采样 0、0.25、0.5、0.75、1.0
        let r0 = resolved(sheet.sampleKeyframes("pulse", 0.0).getOrThrow())
        @Assert(near(r0.opacity, 0.0) && near(r0.transform.getOrThrow().translateX, 0.0))
        @Assert(near(r0.background.getOrThrow().red, 1.0) && near(r0.background.getOrThrow().green, 0.0))
        @Assert(near(r0.radiusPx, 0.0))
        let r25 = resolved(sheet.sampleKeyframes("pulse", 0.25).getOrThrow())
        @Assert(near(r25.opacity, 0.5))
        @Assert(near(r25.transform.getOrThrow().translateX, 5.0))
        let bg25 = r25.background.getOrThrow()
        @Assert(near(bg25.red, 0.5) && near(bg25.green, 0.5) && near(bg25.blue, 0.0))
        @Assert(near(r25.radiusPx, 4.0))
        let r50 = resolved(sheet.sampleKeyframes("pulse", 0.5).getOrThrow())
        @Assert(near(r50.opacity, 1.0) && near(r50.transform.getOrThrow().translateX, 10.0))
        @Assert(near(r50.background.getOrThrow().green, 1.0) && near(r50.radiusPx, 8.0))
        let r75 = resolved(sheet.sampleKeyframes("pulse", 0.75).getOrThrow())
        let bg75 = r75.background.getOrThrow()
        @Assert(near(bg75.red, 0.0) && near(bg75.green, 0.5) && near(bg75.blue, 0.5))
        let r100 = resolved(sheet.sampleKeyframes("pulse", 1.0).getOrThrow())
        @Assert(near(r100.background.getOrThrow().blue, 1.0) && near(r100.opacity, 0.0))
        @Assert(sheet.sampleKeyframes("missing", 0.5).isNone())
        // animation shorthand
        let anim = sheet.animationFor("div", "", "box", media: vpMedia()).getOrThrow()
        @Assert(anim.name == "pulse" && anim.durationMs == 1000 && anim.iterationCount == -1)
        @Assert(anim.direction.toString() == "Normal")
        // 0ms、250ms、500ms 与第二轮 1250ms
        @Assert(near(resolved(sheet.sampleAnimation(anim, 0.0, media: vpMedia()).getOrThrow()).opacity, 0.0))
        @Assert(near(resolved(sheet.sampleAnimation(anim, 250.0, media: vpMedia()).getOrThrow()).opacity, 0.5))
        @Assert(near(resolved(sheet.sampleAnimation(anim, 500.0, media: vpMedia()).getOrThrow()).opacity, 1.0))
        @Assert(near(resolved(sheet.sampleAnimation(anim, 1250.0, media: vpMedia()).getOrThrow()).opacity, 0.5))
    }

    @TestCase
    public func animationDirectionDelayEasingAndIteration(): Unit {
        let css = """
        @keyframes fade { from { opacity: 0; } to { opacity: 1; } }
        .alt { animation: fade 1000ms linear infinite alternate; }
        .reverse { animation: fade 1000ms linear infinite reverse; }
        .ease { animation: fade 1000ms ease-in 1; }
        .delayed { animation-name: fade; animation-duration: 1000ms; animation-delay: 500ms; animation-timing-function: linear; }
        .once { animation: fade 500ms linear 2; }
        .plain { color: #00ff00; }
        """
        let sheet = StyleSheet.parse(css)
        let alt = sheet.animationFor("div", "", "alt").getOrThrow()
        @Assert(alt.direction.toString() == "Alternate" && alt.iterationCount == -1)
        // alternate：1000ms 处于第 2 轮起点，反向 → 1.0；1500ms 反向中点 → 0.5
        @Assert(near(resolved(sheet.sampleAnimation(alt, 1000.0).getOrThrow()).opacity, 1.0))
        @Assert(near(resolved(sheet.sampleAnimation(alt, 1500.0).getOrThrow()).opacity, 0.5))
        let rev = sheet.animationFor("div", "", "reverse").getOrThrow()
        @Assert(rev.direction.toString() == "Reverse")
        @Assert(near(resolved(sheet.sampleAnimation(rev, 250.0).getOrThrow()).opacity, 0.75))
        let ease = sheet.animationFor("div", "", "ease").getOrThrow()
        @Assert(near(resolved(sheet.sampleAnimation(ease, 500.0).getOrThrow()).opacity, 0.25))
        let del = sheet.animationFor("div", "", "delayed").getOrThrow()
        @Assert(del.delayMs == 500 && del.durationMs == 1000)
        @Assert(near(resolved(sheet.sampleAnimation(del, 250.0).getOrThrow()).opacity, 0.0))
        @Assert(near(resolved(sheet.sampleAnimation(del, 500.0).getOrThrow()).opacity, 0.0))
        @Assert(near(resolved(sheet.sampleAnimation(del, 1000.0).getOrThrow()).opacity, 0.5))
        let once = sheet.animationFor("div", "", "once").getOrThrow()
        @Assert(once.iterationCount == 2 && once.durationMs == 500)
        @Assert(near(resolved(sheet.sampleAnimation(once, 1200.0).getOrThrow()).opacity, 1.0))
        @Assert(sheet.animationFor("div", "", "plain").isNone())
    }

    @TestCase
    public func hasAndExtendedSelectors(): Unit {
        let css = """
        .card:has(.badge) { color: #ff0000; }
        .card { color: #00ff00; }
        .card:has(> .header) { background: #0000ff; }
        .card:empty { opacity: 0.5; }
        .only:only-child { border-radius: 3px; }
        .row:nth-last-child(1) { padding: 0 0 0 9px; }
        [data-tags*=hot] { border-radius: 2px; }
        [lang|=zh] { margin-left: 7px; }
        """
        let sheet = StyleSheet.parse(css)
        let root = CssElement("div", id: "app")
        let c1 = root.child("div", classes: ["card"])
        let _ = c1.child("span", classes: ["badge"])
        let c2 = root.child("div", classes: ["card"])
        let _ = c2.child("span", classes: ["header"])
        let c3 = root.child("div", classes: ["card"])
        let wrap = c3.child("div", classes: ["wrap"])
        let _ = wrap.child("span", classes: ["header"])
        let c4 = root.child("div", classes: ["card"])

        let r1 = resolved(sheet.modifierForElement(c1))
        // :has(.badge) 特异性高于后置 .card，命中红色
        @Assert(near(r1.foreground.getOrThrow().red, 1.0) && near(r1.foreground.getOrThrow().green, 0.0))
        @Assert(r1.background.isNone() && near(r1.opacity, 1.0))
        let r2 = resolved(sheet.modifierForElement(c2))
        @Assert(r2.background.isSome() && near(r2.background.getOrThrow().blue, 1.0))
        @Assert(near(r2.foreground.getOrThrow().green, 1.0))
        // 非直接子元素不命中 :has(> .header)
        let r3 = resolved(sheet.modifierForElement(c3))
        @Assert(r3.background.isNone())
        // 空元素命中 :empty
        let r4 = resolved(sheet.modifierForElement(c4))
        @Assert(near(r4.opacity, 0.5))
        // :only-child 与 :nth-last-child
        let soloParent = CssElement("div")
        let only = soloParent.child("div", classes: ["only"])
        @Assert(near(resolved(sheet.modifierForElement(only)).radiusPx, 3.0))
        let multiParent = CssElement("div")
        let m1 = multiParent.child("div", classes: ["only"])
        let _ = multiParent.child("div")
        @Assert(near(resolved(sheet.modifierForElement(m1)).radiusPx, 0.0))
        let list = CssElement("div")
        let row1 = list.child("div", classes: ["row"])
        let row2 = list.child("div", classes: ["row"])
        @Assert(near(resolved(sheet.modifierForElement(row1)).paddingLeftPx, 0.0))
        @Assert(near(resolved(sheet.modifierForElement(row2)).paddingLeftPx, 9.0))
        // [attr*=] 与 [attr|=]
        let a1 = HashMap<String, String>()
        a1.add("data-tags", "a hot b")
        a1.add("lang", "zh-CN")
        let e1 = CssElement("div", attrs: a1)
        let re1 = resolved(sheet.modifierForElement(e1))
        @Assert(near(re1.radiusPx, 2.0) && near(re1.paddingLeftPx, 0.0))
        let a2 = HashMap<String, String>()
        a2.add("data-tags", "cold")
        a2.add("lang", "zhx")
        let e2 = CssElement("div", attrs: a2)
        let re2 = resolved(sheet.modifierForElement(e2))
        @Assert(near(re2.radiusPx, 0.0))
    }

    @TestCase
    public func fontFaceParsing(): Unit {
        let css = """
        @font-face {
            font-family: "Ui Sans";
            src: url("ui.woff2") format("woff2"), url("ui.ttf") format("truetype");
            font-weight: 600;
            font-style: italic;
        }
        """
        let sheet = StyleSheet.parse(css)
        let faces = sheet.fontFaces()
        @Assert(faces.size == 1)
        let ff = faces[0]
        @Assert(ff.family == "Ui Sans" && ff.src == "ui.woff2" && ff.format == "woff2")
        @Assert(ff.weight == 600 && ff.italic)
        @Assert(sheet.fontFaceFor("Ui Sans").isSome())
        @Assert(sheet.fontFaceFor("Missing").isNone())
    }

    @TestCase
    public func viewportUnitsPercentagesAndRootFont(): Unit {
        let sheet = StyleSheet.parse("""
        :root { font-size: 20px; }
        .box {
            width: 50vw;
            height: 25vh;
            padding: 10vh 2rem;
            font-size: 1.5em;
            margin: 10%;
            border-radius: 5vmin;
        }
        .full { width: 100%; height: 50%; border: 2vmax solid #ff0000; }
        .calc { width: calc(50vw - 10vw); height: clamp(10vh, 5vh, 20vh); }
        """)
        let r = resolved(sheet.modifierFor("div", "", "box", media: vpMedia()))
        @Assert(r.widthVp.getOrThrow() == 400.0 && r.heightVp.getOrThrow() == 150.0)
        @Assert(near(r.paddingTopPx, 60.0) && near(r.paddingLeftPx, 40.0))
        @Assert(near(r.radiusPx, 30.0))
        // 默认无父级：em 以 16 为基（1.5em = 24），并作为元素自身字号影响 em 单位属性
        @Assert(near(r.font.getOrThrow().fontSizeFp, 24.0))
        let rf = resolved(sheet.modifierFor("div", "", "full", media: vpMedia()))
        @Assert(rf.widthVp.getOrThrow() == 800.0 && rf.heightVp.getOrThrow() == 300.0)
        // vmax = max(800, 600) = 800 → 2vmax = 16
        @Assert(near(rf.borderWidthPx, 16.0))
        let rc = resolved(sheet.modifierFor("div", "", "calc", media: vpMedia()))
        @Assert(rc.widthVp.getOrThrow() == 320.0 && rc.heightVp.getOrThrow() == 60.0)
        // em 相对父级字号
        let sheet2 = StyleSheet.parse("""
        .parent { font-size: 20px; }
        .child { font-size: 1.5em; padding: 2em; }
        """)
        let pEl = CssElement("div", classes: ["parent"])
        let pRes = resolved(sheet2.modifierForElement(pEl))
        @Assert(near(pRes.font.getOrThrow().fontSizeFp, 20.0))
        let cEl = pEl.child("span", classes: ["child"])
        let cRes = resolved(sheet2.modifierForElement(cEl, parent: Some(pRes)))
        @Assert(near(cRes.font.getOrThrow().fontSizeFp, 30.0))
        // padding 的 em 以子元素自身字号 30 为基 → 60
        @Assert(near(cRes.paddingLeftPx, 60.0))
    }

    @TestCase
    public func pseudoElements(): Unit {
        let css = """
        .note { color: #00ff00; }
        .note::before { content: "★ "; color: #ff0000; }
        .note::after { content: "!"; background: #0000ff; }
        """
        let sheet = StyleSheet.parse(css)
        let el = CssElement("span", classes: ["note"])
        let before = sheet.pseudoElementForElement(el, "before").getOrThrow()
        @Assert(before.content == "★ ")
        let rb = resolved(before.modifier)
        @Assert(near(rb.foreground.getOrThrow().red, 1.0) && near(rb.foreground.getOrThrow().green, 0.0))
        @Assert(rb.background.isNone())
        let after = sheet.pseudoElementForElement(el, "::after").getOrThrow()
        @Assert(after.content == "!")
        let ra = resolved(after.modifier)
        @Assert(near(ra.background.getOrThrow().blue, 1.0))
        @Assert(ra.foreground.isNone())
        let self = resolved(sheet.modifierForElement(el))
        @Assert(near(self.foreground.getOrThrow().green, 1.0))
        @Assert(self.background.isNone())
        @Assert(sheet.pseudoElementForElement(el, "before").isSome())
        @Assert(sheet.pseudoElement("span", "", "other", "before").isNone())
    }
}
