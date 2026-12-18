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
 * `unittest` 子命令与 `.modules` 共享解析逻辑。
 */
@Test
public class UnitTestCommand_test {
    @TestCase
    public func parsesSectionsCommentsAndDot(): Unit {
        let root = Path('target/unittest_cmd_test_tmp_parse')
        removeIfExists(root, recursive: true)
        try {
            writeUnitTestFile(root.join('.modules'), '''
# comment
[include]
modA
.
[exclude]
modB
[detention]
modC
''')
            let selection = parseModulesSelection(root.join('.modules'))
            @Assert(selection.includes.size == 2)
            @Assert(selection.includes.contains('modA'))
            @Assert(selection.includes.contains(root.fileName))
            @Assert(!selection.includes.contains('modC'))
            @Assert(selection.excludes.size == 1)
            @Assert(selection.excludes.contains('modB'))
            @Assert(!selection.excludes.contains('modC'))

            let missing = parseModulesSelection(root.join('missing.modules'))
            @Assert(missing.includes.isEmpty() && missing.excludes.isEmpty())
        } finally {
            removeIfExists(root, recursive: true)
        }
    }

    @TestCase
    public func resolvesIncludeExcludeAndAll(): Unit {
        let root = Path('target/unittest_cmd_test_tmp_resolve')
        removeIfExists(root, recursive: true)
        try {
            writeUnitTestFile(root.join('cjpm.toml'), "[package]\n  name = \"rootmod\"\n")
            writeUnitTestFile(root.join('modA/cjpm.toml'), "[package]\n  name = \"modA\"\n")
            writeUnitTestFile(root.join('modB/cjpm.toml'), "[package]\n  name = \"modB\"\n")
            writeUnitTestFile(root.join('.secret/cjpm.toml'), "[package]\n  name = \"secret\"\n")
            let all = allModules(root)
            @Assert(all.size == 3)
            @Assert(all.contains(root.fileName))
            @Assert(all.contains('modA') && all.contains('modB'))
            @Assert(!all.contains('.secret'))

            let onlyInclude = ModulesSelection()
            onlyInclude.includes.add('modA')
            let selected = resolveModulesSelection(onlyInclude, all)
            @Assert(selected.size == 1 && selected.contains('modA'))

            let includeAndExclude = ModulesSelection()
            includeAndExclude.includes.add('modA')
            includeAndExclude.includes.add('modB')
            includeAndExclude.excludes.add('modB')
            let selected2 = resolveModulesSelection(includeAndExclude, all)
            @Assert(selected2.size == 1 && selected2.contains('modA'))

            let onlyExclude = ModulesSelection()
            onlyExclude.excludes.add('modB')
            let selected3 = resolveModulesSelection(onlyExclude, all)
            @Assert(!selected3.contains('modB'))
            @Assert(selected3.contains('modA') && selected3.contains(root.fileName))

            let none = ModulesSelection()
            let selected4 = resolveModulesSelection(none, all)
            @Assert(selected4.size == 3)

            let missing = ModulesSelection()
            missing.includes.add('not_exists')
            var threw = false
            try {
                resolveModulesSelection(missing, all)
            } catch (e: Exception) {
                threw = e.message.contains('does not exists')
            }
            @Assert(threw)
        } finally {
            removeIfExists(root, recursive: true)
        }
    }

    @TestCase
    public func runsSelectedModulesAndAggregatesFailure(): Unit {
        let root = Path('target/unittest_cmd_test_tmp_run')
        removeIfExists(root, recursive: true)
        try {
            writeUnitTestFile(root.join('modA/cjpm.toml'), "[package]\n  name = \"modA\"\n")
            writeUnitTestFile(root.join('modB/cjpm.toml'), "[package]\n  name = \"modB\"\n")
            writeUnitTestFile(root.join('modC/cjpm.toml'), "[package]\n  name = \"modC\"\n")
            writeUnitTestFile(root.join('.modules'), '''
[include]
modC
modA
''')
            let calls = ArrayList<String>()
            let code = runModuleTests(root, {name: String, path: Path =>
                calls.add('${name}@${path.fileName}')
                if (name == 'modA') { 2 } else { 0 }
            })
            @Assert(code == 2)
            @Assert(calls.size == 2)
            @Assert(calls[0] == 'modA@modA')
            @Assert(calls[1] == 'modC@modC')
        } finally {
            removeIfExists(root, recursive: true)
        }
    }

    @TestCase
    public func withoutModulesFileRunsAllModules(): Unit {
        let root = Path('target/unittest_cmd_test_tmp_nofile')
        removeIfExists(root, recursive: true)
        try {
            writeUnitTestFile(root.join('modB/cjpm.toml'), "[package]\n  name = \"modB\"\n")
            writeUnitTestFile(root.join('modA/cjpm.toml'), "[package]\n  name = \"modA\"\n")
            let calls = ArrayList<String>()
            let code = runModuleTests(root, {name: String, path: Path =>
                calls.add('${name}@${path.fileName}')
                0
            })
            @Assert(code == 0)
            @Assert(calls.size == 2)
            @Assert(calls[0] == 'modA@modA')
            @Assert(calls[1] == 'modB@modB')
        } finally {
            removeIfExists(root, recursive: true)
        }
    }
}

private func writeUnitTestFile(path: Path, content: String): Unit {
    let parent = path.parent
    if (!exists(parent)) {
        Directory.create(parent, recursive: true)
    }
    File.writeTo(path, content.unsafeBytes())
}
