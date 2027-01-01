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
import fountain::f_gfx.geom.Vp
import fountain::f_ui.style.Modifier
import fountain::f_ui.widgets.*
import fountain::f_ui.reactive.Signal
import fountain::f_view_core.platform.*
import fountain::f_view_core.session.*

@Test
public class AccessibilityCoreTest {
    @TestCase
    public func sessionSyncsSemanticsAndAnnouncements(): Unit {
        let driver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 320, heightPx: 200))
        let label = Signal<String>("A")
        let session = ViewSession({ =>
            Column([Button(label.value, modifier: Modifier.empty().size(Vp(80.0), Vp(30.0)))])
        }, driver)
        @Assert(driver.describe().supportsAccessibility)
        @Assert(!driver.supportsNativeAnnounce())
        @Assert(session.accessibilityService().isSome())
        session.frame()
        let updates1 = driver.accessibilityUpdates()
        @Assert(updates1 == 1)
        var found = false
        for (n in driver.lastSemantics()) {
            if (n.role == "button" && n.label == "A" && n.bounds.width > 0.0) { found = true }
        }
        @Assert(found)
        // 空闲帧不重复发送相同语义
        session.frame()
        @Assert(driver.accessibilityUpdates() == updates1)
        // 文案变化后同步新的语义快照
        label.value = "B"
        session.frame()
        @Assert(driver.accessibilityUpdates() == updates1 + 1)
        var foundB = false
        for (n in driver.lastSemantics()) {
            if (n.role == "button" && n.label == "B") { foundB = true }
        }
        @Assert(foundB)
        session.announce("hello")
        @Assert(driver.announcements().size == 1 && driver.announcements()[0] == "hello")
        session.dispose()
        // 旧式无无障碍驱动安全跳过
        let bare = BareDriver()
        let s2 = ViewSession({ => Column([]) }, bare)
        @Assert(s2.accessibilityService().isNone())
        @Assert(s2.frame().toString() == "Presented")
        s2.announce("ignored")
        s2.dispose()
    }
}
