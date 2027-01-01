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

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.geom.*
import fountain::f_ui.layout.*
import fountain::f_ui.style.Modifier
import fountain::f_ui.theme.*
import fountain::f_ui.widgets.*
import fountain::f_ui.runtime.*

func boxCanvas(wVp: Float64, hVp: Float64): Widget {
    Canvas({ ctx: DrawContext => () }, modifier: Modifier.empty().size(Vp(wVp), Vp(hVp)))
}

@Test
public class LayoutTest {
    @TestCase
    public func constraintsAndUnits(): Unit {
        let env = UiEnv(dpr: 2.0, fontScale: 1.5)
        @Assert(nearVal(env.vpToPx(100.0), 200.0))
        @Assert(nearVal(env.fpToPx(16.0), 48.0))
        let loose = Constraints.loose(400.0, 300.0)
        @Assert(loose.constrainWidth(120.0) == 120.0)
        @Assert(loose.constrainWidth(500.0) == 400.0)
        let tight = Constraints.tight(200.0, 100.0)
        @Assert(tight.constrainWidth(10.0) == 200.0)
        expectUiError({ => Constraints(100.0, 50.0, 0.0, 10.0) }, "InvalidArgument")
        expectUiError({ => Constraints(-1.0, 10.0, 0.0, 10.0) }, "InvalidArgument")
    }

    @TestCase
    public func flexRowColumnBasics(): Unit {
        let app = frameOnce({ =>
            Row([
                boxCanvas(100.0, 20.0),
                boxCanvas(100.0, 20.0)
            ], gap: Vp(8.0), padding: Vp(16.0))
        })
        let root = app.nodeBounds("root").getOrThrow()
        @Assert(nearVal(root.width, 240.0))
        let c0 = app.nodeBounds("root/Canvas[0]").getOrThrow()
        let c1 = app.nodeBounds("root/Canvas[1]").getOrThrow()
        @Assert(nearVal(c0.x, 16.0) && nearVal(c0.y, 16.0) && nearVal(c0.width, 100.0))
        @Assert(nearVal(c1.x, 124.0) && nearVal(c1.width, 100.0))

        let app2 = frameOnce({ =>
            Column([
                boxCanvas(40.0, 20.0),
                boxCanvas(60.0, 30.0)
            ], gap: Vp(10.0))
        })
        let r2 = app2.nodeBounds("root").getOrThrow()
        @Assert(nearVal(r2.width, 60.0) && nearVal(r2.height, 60.0))
        let col1 = app2.nodeBounds("root/Canvas[1]").getOrThrow()
        @Assert(nearVal(col1.y, 30.0) && nearVal(col1.x, 0.0))
    }

    @TestCase
    public func flexWeightJustifyStretchSpacer(): Unit {
        let weighted = frameOnce({ =>
            Row([
                boxCanvas(100.0, 20.0),
                Flex(1, boxCanvas(1.0, 20.0)),
                Flex(1, boxCanvas(1.0, 20.0))
            ], modifier: Modifier.empty().width(Vp(400.0)))
        })
        let f0 = weighted.nodeBounds("root/Canvas[0]").getOrThrow()
        let f1 = weighted.nodeBounds("root/Canvas[1]").getOrThrow()
        let f2 = weighted.nodeBounds("root/Canvas[2]").getOrThrow()
        @Assert(nearVal(f0.width, 100.0))
        @Assert(nearVal(f1.x, 100.0) && nearVal(f1.width, 150.0))
        @Assert(nearVal(f2.x, 250.0) && nearVal(f2.width, 150.0))

        let centered = frameOnce({ =>
            Row([
                boxCanvas(50.0, 20.0),
                boxCanvas(50.0, 20.0)
            ], modifier: Modifier.empty().width(Vp(300.0)), justify: Justify.Center)
        })
        let j0 = centered.nodeBounds("root/Canvas[0]").getOrThrow()
        let j1 = centered.nodeBounds("root/Canvas[1]").getOrThrow()
        @Assert(nearVal(j0.x, 100.0) && nearVal(j1.x, 150.0))

        let stretched = frameOnce({ =>
            Row([
                Canvas({ ctx: DrawContext => () }, modifier: Modifier.empty().width(Vp(40.0)))
            ], modifier: Modifier.empty().size(Vp(200.0), Vp(100.0)), align: CrossAlign.Stretch)
        })
        let s0 = stretched.nodeBounds("root/Canvas[0]").getOrThrow()
        @Assert(nearVal(s0.width, 40.0) && nearVal(s0.height, 100.0))

        let spacer = frameOnce({ =>
            Row([
                boxCanvas(100.0, 20.0),
                Spacer(),
                boxCanvas(100.0, 20.0)
            ], modifier: Modifier.empty().width(Vp(400.0)))
        })
        let sp = spacer.nodeBounds("root/Spacer[1]").getOrThrow()
        let after = spacer.nodeBounds("root/Canvas[2]").getOrThrow()
        @Assert(nearVal(sp.width, 200.0) && nearVal(after.x, 300.0))
    }

    @TestCase
    public func stackGridAspect(): Unit {
        let stack = frameOnce({ =>
            Stack([
                boxCanvas(40.0, 20.0)
            ], alignment: Alignment.BottomEnd, modifier: Modifier.empty().size(Vp(200.0), Vp(100.0)))
        })
        let sb = stack.nodeBounds("root/Canvas[0]").getOrThrow()
        @Assert(nearVal(sb.x, 160.0) && nearVal(sb.y, 80.0) && nearVal(sb.width, 40.0))
        @Assert(nearVal(stack.nodeBounds("root").getOrThrow().width, 200.0))

        let grid = frameOnce({ =>
            Grid([
                boxCanvas(10.0, 10.0),
                boxCanvas(10.0, 20.0),
                boxCanvas(10.0, 30.0),
                boxCanvas(10.0, 10.0)
            ], 3, gap: Vp(10.0), modifier: Modifier.empty().width(Vp(320.0)))
        })
        let gr = grid.nodeBounds("root").getOrThrow()
        @Assert(nearVal(gr.width, 320.0) && nearVal(gr.height, 50.0))
        let g1 = grid.nodeBounds("root/Canvas[1]").getOrThrow()
        let g2 = grid.nodeBounds("root/Canvas[2]").getOrThrow()
        let g3 = grid.nodeBounds("root/Canvas[3]").getOrThrow()
        @Assert(nearVal(g1.x, 110.0) && nearVal(g1.y, 0.0))
        @Assert(nearVal(g2.x, 220.0) && nearVal(g2.y, 0.0))
        @Assert(nearVal(g3.x, 0.0) && nearVal(g3.y, 40.0) && nearVal(g3.width, 100.0) && nearVal(g3.height, 10.0))
        expectUiError({ => Grid([], 0) }, "InvalidArgument")

        let aspect = frameOnce({ =>
            AspectRatio(2.0, Canvas({ ctx: DrawContext => () }),
                modifier: Modifier.empty().width(Vp(200.0)))
        })
        let ar = aspect.nodeBounds("root").getOrThrow()
        @Assert(nearVal(ar.width, 200.0) && nearVal(ar.height, 100.0))
        expectUiError({ => AspectRatio(0.0, boxCanvas(10.0, 10.0)) }, "InvalidArgument")
    }

    @TestCase
    public func breakpointsSafeAreaAndFontScale(): Unit {
        let apps = [frameOnce({ => boxCanvas(10.0, 10.0) }, options: Some(UiOptions(textEngine: Some(newUiEngine()), viewportWidthVp: 320.0))),
            frameOnce({ => boxCanvas(10.0, 10.0) }, options: Some(UiOptions(textEngine: Some(newUiEngine()), viewportWidthVp: 768.0))),
            frameOnce({ => boxCanvas(10.0, 10.0) }, options: Some(UiOptions(textEngine: Some(newUiEngine()), viewportWidthVp: 1024.0)))]
        @Assert(apps[0].breakpoint().toString() == "compact")
        @Assert(apps[1].breakpoint().toString() == "medium")
        @Assert(apps[2].breakpoint().toString() == "expanded")

        let safe = frameOnce({ =>
            Canvas({ ctx: DrawContext => () }, modifier: Modifier.empty().size(Vp(400.0), Vp(800.0)))
        }, options: Some(UiOptions(textEngine: Some(newUiEngine()), viewportWidthVp: 400.0,
            viewportHeightVp: 800.0, safeArea: Insets(top: 40.0, bottom: 20.0))))
        let safeRoot = safe.nodeBounds("root").getOrThrow()
        @Assert(nearVal(safeRoot.x, 0.0) && nearVal(safeRoot.y, 40.0))
        @Assert(nearVal(safeRoot.width, 400.0) && nearVal(safeRoot.height, 740.0))

        let scaled = frameOnce({ =>
            Column([
                Text("AAAAAAAAAA", modifier: Modifier.empty().width(Vp(100.0)))
            ])
        }, options: Some(UiOptions(textEngine: Some(newUiEngine()), fontScale: 2.0)))
        let tb = scaled.nodeBounds("root/Text[0]").getOrThrow()
        @Assert(tb.width <= 100.0 + 1e-6 && tb.height > 60.0)
    }

    @TestCase
    public func textMeasurementCacheAndFallbacks(): Unit {
        let eng = newUiEngine()
        let measurer = TextMeasurer(eng)
        let style = TextStyleToken("Sans", 16.0, lineHeight: 1.4)
        let env = UiEnv(dpr: 1.0, fontScale: 1.0)
        let r1 = measurer.measure("AB", style, env, None, true)
        @Assert(r1.lineCount == 1 && !r1.missingFont && r1.width > 0.0)
        @Assert(measurer.cacheMisses() == 1 && measurer.cacheHits() == 0)
        let r2 = measurer.measure("AB", style, env, None, true)
        @Assert(measurer.cacheMisses() == 1 && measurer.cacheHits() == 1)
        let r3 = measurer.measure("ABC", style, env, None, true)
        @Assert(measurer.cacheMisses() == 2 && r3.width > r1.width)

        // 缺失字体回退占位 + 诊断
        let missingTheme = Theme.light().withFontFamily("Missing")
        let missing = frameOnce({ => Text("A") },
            options: Some(UiOptions(theme: missingTheme, textEngine: Some(newUiEngine()))))
        let mb = missing.nodeBounds("root").getOrThrow()
        @Assert(nearVal(mb.width, 0.0) && nearVal(mb.height, 16.0 * 1.4))
        var hasMissing = false
        for (d in missing.stats().diagnostics) {
            if (d.kind.toString() == "MissingFont") { hasMissing = true }
        }
        @Assert(hasMissing)

        // 禁用换行的文本截断诊断
        let truncated = frameOnce({ =>
            Text("AAAAAAAAAA", wrap: false, modifier: Modifier.empty().width(Vp(50.0)))
        })
        let trb = truncated.nodeBounds("root").getOrThrow()
        @Assert(nearVal(trb.width, 50.0))
        var hasTrunc = false
        for (d in truncated.stats().diagnostics) {
            if (d.kind.toString() == "TextTruncated") { hasTrunc = true }
        }
        @Assert(hasTrunc)
    }

    @TestCase
    public func overflowDiagnosticsAndLimits(): Unit {
        let over = frameOnce({ =>
            Row([
                boxCanvas(80.0, 20.0),
                boxCanvas(80.0, 20.0)
            ], modifier: Modifier.empty().width(Vp(100.0)))
        })
        var seenOverflow = false
        for (d in over.stats().diagnostics) {
            if (d.kind.toString() == "Overflow" && d.axis == "horizontal") {
                seenOverflow = true
            }
        }
        @Assert(seenOverflow)

        let limited = UiApp({ => Column([boxCanvas(10.0, 10.0), boxCanvas(10.0, 10.0), boxCanvas(10.0, 10.0)]) },
            options: UiOptions(textEngine: Some(newUiEngine()), limits: UiLimits(maxNodes: 2)))
        var nodeErr = false
        try {
            limited.frame()
        } catch (e: UiException) {
            nodeErr = e.kind.toString() == "LimitExceeded"
        }
        @Assert(nodeErr)

        let nested = UiApp({ =>
            Column([Column([Column([Column([boxCanvas(10.0, 10.0)])])])])
        }, options: UiOptions(textEngine: Some(newUiEngine()), limits: UiLimits(maxTreeDepth: 2)))
        var depthErr = false
        try {
            nested.frame()
        } catch (e: UiException) {
            depthErr = e.kind.toString() == "LimitExceeded"
        }
        @Assert(depthErr)
    }
}
