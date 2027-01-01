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
package fountain::f_view

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_view_core.platform.PlatformDriver

@Test
public class FactoryTest {
    @TestCase
    public func createDriverFromFactory(): Unit {
        let options = NativeOptions(title: "Demo", widthPx: 320, heightPx: 200)
        let driver: PlatformDriver = createPlatformDriver(options: options)
        @Assert(!driver.describe().name.isEmpty())
        let m = driver.initialMetrics()
        @Assert(m.widthPx == 320 && m.heightPx == 200 && m.dpr > 0.0 && m.fontScale == 1.0)
        @Assert(driver.nowMs() >= 0)
        driver.dispose()
    }
}
