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
package fountain::f_view_core

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.geom.{Color, Vp}
import fountain::f_ui.style.Modifier
import fountain::f_ui.widgets.*
import fountain::f_view_core.platform.*
import fountain::f_view_core.session.*

@Test
public class GpuSessionTest {
    @TestCase
    public func preferGpuSessionPresents(): Unit {
        let driver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 120, heightPx: 80))
        let session = ViewSession({ =>
            Column([Button("GPU", modifier: Modifier.empty().size(Vp(100.0), Vp(40.0))
                .background(Color(1.0, 0.0, 0.0)))],
                modifier: Modifier.empty().size(Vp(120.0), Vp(80.0)).background(Color(0.0, 0.0, 0.0)))
        }, driver, options: SessionOptions(preferGpu: true))
        @Assert(session.frame().toString() == "Presented")
        let frame = driver.lastPresented().getOrThrow()
        @Assert(frame.bitmap.width == 120 && frame.bitmap.height == 80)
        @Assert(frame.bitmap.countNonZeroPixels() > 0)
        session.dispose()
        driver.dispose()
    }
}
