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
package fountain::f_version

import fountain::f_version.extract.*
import fountain::f_verdef.AppVersion
import std.env.*
import std.fs.File
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class AppVersionMacro_test {
    @TestCase
    public func testPackageMetadataExpanded(): Unit {
        let tomlPath = getWorkingDirectory().join('cjpm.toml')
        let (version, _) = parseCjpmInfo(String.fromUtf8(File.readFrom(tomlPath)))
        @Assert(AppVersion.version, version)
        @Assert(AppVersion.name, 'f_version')
        @Assert(AppVersion.banner, defaultBanner())
    }
}
