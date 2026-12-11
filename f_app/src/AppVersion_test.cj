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
 * `fboot version` 的可测部分。
 *
 * `App.version()` 本身带 stdout 输出与 git/文件系统调用，需要注入执行器才能整段跑；
 * 这里覆盖它真正做判断的两块：版本号文本校验、提交信息生成。
 */
@Test
public class AppVersion_test {
    @TestCase
    public func acceptsThreePartVersion(): Unit {
        @Assert(isVersionText("1.2.3"))
        @Assert(isVersionText("10.20.30"))
        @Assert(isVersionText("0.0.1"))
    }

    @TestCase
    public func rejectsMalformedVersion(): Unit {
        @Assert(!isVersionText(""))
        @Assert(!isVersionText("1.2"))
        @Assert(!isVersionText("1.2.3.4"))
        @Assert(!isVersionText("v1.2.3"))
        @Assert(!isVersionText("1.2.3-beta"))
        // 中间是任意字符（未转义的 `.`）不应该被接受
        @Assert(!isVersionText("1.2x3"))
        @Assert(!isVersionText("1.2.3 "))
    }

    @TestCase
    public func commitMessageCarriesUserText(): Unit {
        @Assert(versionCommitMessage(["version", "1.2.3", "fix bug"], "1.2.3"), "fix bug, version: 1.2.3")
    }

    @TestCase
    public func commitMessageDefaultsWithoutUserText(): Unit {
        @Assert(versionCommitMessage(["version", "1.2.3"], "1.2.3"), "Some codes were changed, version: 1.2.3")
        // 第三段是 `tag` 时，它是打标签开关，不是提交信息
        @Assert(versionCommitMessage(["version", "1.2.3", "tag"], "1.2.3"),
            "Some codes were changed, version: 1.2.3")
    }
}
