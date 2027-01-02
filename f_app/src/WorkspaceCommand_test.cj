/*
Copyright (c) 2026 WuJingrun（吴京润）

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
package fountain::f_app

import std.unittest.*
import std.unittest.testmacro.*

/**
 * workspace 根 cjpm.toml 的 [dependencies] 段：f_base / f_verdef 各自取中心仓最新已发布版本，
 * 查不到（模块未发布或网络失败）时回退到 fboot 自身版本。
 */
@Test
public class WorkspaceCommand_test {
    @TestCase
    public func usesLatestPublishedVersionPerModule(): Unit {
        let text = workspaceDependencies({module: String =>
            if (module == 'f_base') {
                Some('1.3.2035')
            } else {
                Some('1.3.2034')
            }
        }, '9.9.9')
        @Assert(text.contains('"fountain::f_base" = "1.3.2035"'))
        @Assert(text.contains('"fountain::f_verdef" = "1.3.2034"'))
        @Assert(!text.contains('9.9.9'))
    }

    @TestCase
    public func fallsBackToFbootVersionWhenNotPublished(): Unit {
        let text = workspaceDependencies({_: String => None<String>}, '1.3.2036')
        @Assert(text.contains('"fountain::f_base" = "1.3.2036"'))
        @Assert(text.contains('"fountain::f_verdef" = "1.3.2036"'))
    }

    @TestCase
    public func fallsBackPerModule(): Unit {
        let text = workspaceDependencies({module: String =>
            if (module == 'f_base') {
                Some('1.3.2035')
            } else {
                None<String>
            }
        }, '1.3.2036')
        @Assert(text.contains('"fountain::f_base" = "1.3.2035"'))
        @Assert(text.contains('"fountain::f_verdef" = "1.3.2036"'))
    }
}
