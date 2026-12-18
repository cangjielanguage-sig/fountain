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
 * CountCommand 按模块分别统计包数、文件数、行数，并按行数降序返回。
 */
@Test
public class CountCommand_test {
    @TestCase
    public func countsModulesSeparatelyAndSortsByLines(): Unit {
        let root = Path('target/count_cmd_test_tmp_modules')
        removeIfExists(root, recursive: true)
        try {
            writeCountTestFile(root.join('modA/cjpm.toml'), "[package]\n  name = \"modA\"\n")
            writeCountTestFile(root.join('modA/src/a.cj'), "line1\nline2\n")
            writeCountTestFile(root.join('modA/src/sub/b.cj'), "line1\n")
            writeCountTestFile(root.join('modB/cjpm.toml'), "[package]\n  name = \"modB\"\n")
            writeCountTestFile(root.join('modB/src/b.cj'), "1\n2\n3\n4\n5\n6\n")

            let modules = countModules(root, 'cj', false, false, false, false)
            @Assert(modules.size == 2)
            @Assert(modules[0].name == 'modB')
            @Assert(modules[0].packages == 1)
            @Assert(modules[0].files == 1)
            @Assert(modules[0].lines == 6)
            @Assert(modules[1].name == 'modA')
            @Assert(modules[1].packages == 2)
            @Assert(modules[1].files == 2)
            @Assert(modules[1].lines == 3)
        } finally {
            removeIfExists(root, recursive: true)
        }
    }

    @TestCase
    public func nestedModuleIsCountedSeparately(): Unit {
        let root = Path('target/count_cmd_test_tmp_nested')
        removeIfExists(root, recursive: true)
        try {
            writeCountTestFile(root.join('cjpm.toml'), "[package]\n  name = \"rootmod\"\n")
            writeCountTestFile(root.join('src/root.cj'), "1\n2\n")
            writeCountTestFile(root.join('child/cjpm.toml'), "[package]\n  name = \"child\"\n")
            writeCountTestFile(root.join('child/src/child.cj'), "1\n2\n3\n4\n")

            let modules = countModules(root, 'cj', false, false, false, false)
            @Assert(modules.size == 2)
            @Assert(modules[0].name == 'child')
            @Assert(modules[0].packages == 1)
            @Assert(modules[0].files == 1)
            @Assert(modules[0].lines == 4)
            @Assert(modules[1].name == 'count_cmd_test_tmp_nested')
            @Assert(modules[1].packages == 1)
            @Assert(modules[1].files == 1)
            @Assert(modules[1].lines == 2)
        } finally {
            removeIfExists(root, recursive: true)
        }
    }

    @TestCase
    public func workspaceManifestIsNotCountedAsModule(): Unit {
        let root = Path('target/count_cmd_test_tmp_workspace')
        removeIfExists(root, recursive: true)
        try {
            writeCountTestFile(root.join('cjpm.toml'), "[workspace]\n  members = [\"./child\"]\n")
            writeCountTestFile(root.join('child/cjpm.toml'), "[package]\n  name = \"child\"\n")
            writeCountTestFile(root.join('child/src/a.cj'), "1\n")

            let modules = countModules(root, 'cj', false, false, false, false)
            @Assert(modules.size == 1)
            @Assert(modules[0].name == 'child')
            @Assert(modules[0].lines == 1)
        } finally {
            removeIfExists(root, recursive: true)
        }
    }

    @TestCase
    public func filtersApplyToPerModuleCounts(): Unit {
        let root = Path('target/count_cmd_test_tmp_filters')
        removeIfExists(root, recursive: true)
        try {
            writeCountTestFile(root.join('cjpm.toml'), "[package]\n  name = \"filters\"\n")
            writeCountTestFile(root.join('src/a.cj'), "// comment\n/* block */\n{\nx\n")
            writeCountTestFile(root.join('src/a_test.cj'), "test\n")

            let modules = countModules(root, 'cj', true, true, true, false)
            @Assert(modules.size == 1)
            @Assert(modules[0].packages == 1)
            @Assert(modules[0].files == 1)
            @Assert(modules[0].lines == 1)
        } finally {
            removeIfExists(root, recursive: true)
        }
    }

    @TestCase
    public func nonModuleDirectoryIsCountedAsSingleModule(): Unit {
        let root = Path('target/count_cmd_test_tmp_plain')
        removeIfExists(root, recursive: true)
        try {
            writeCountTestFile(root.join('src/a.cj'), "1\n2\n")

            let modules = countModules(root, 'cj', false, false, false, false)
            @Assert(modules.size == 1)
            @Assert(modules[0].name == 'count_cmd_test_tmp_plain')
            @Assert(modules[0].packages == 1)
            @Assert(modules[0].files == 1)
            @Assert(modules[0].lines == 2)
        } finally {
            removeIfExists(root, recursive: true)
        }
    }
}

private func writeCountTestFile(path: Path, content: String): Unit {
    let parent = path.parent
    if (!exists(parent)) {
        Directory.create(parent, recursive: true)
    }
    File.writeTo(path, content.unsafeBytes())
}
