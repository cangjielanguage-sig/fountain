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
 * 增量发布判定（PublishPlan）：标签解析、版本号-only 变更过滤、git 变更模块映射、
 * 候选队列规划与 git 层集成。
 */
@Test
public class PublishPlan_test {
    @TestCase
    public func findsReleaseTagByVersion(): Unit {
        let tags = ['release-1.3.2030', 'release-1.3.2031.alpha', 'release-1.3.2029.beta', 'release-1.3.2028']
        @Assert(findReleaseTag(tags, '1.3.2030') == Some('release-1.3.2030'))
        @Assert(findReleaseTag(tags, '1.3.2031') == Some('release-1.3.2031.alpha'))
        @Assert(findReleaseTag(tags, '1.3.2029') == Some('release-1.3.2029.beta'))
        @Assert(findReleaseTag(tags, '1.3.2028') == Some('release-1.3.2028'))
        @Assert(findReleaseTag(tags, '1.3.2027').isNone())
        @Assert(findReleaseTag(Array<String>(), '1.3.2030').isNone())
    }

    @TestCase
    public func recognizesVersionOnlyLines(): Unit {
        @Assert(isVersionOnlyLine("  version = \"1.3.2031\""))
        @Assert(isVersionOnlyLine("  cjc-version = \"1.2.0\""))
        @Assert(isVersionOnlyLine("public const Version = \"1.3.2031\""))
        @Assert(isVersionOnlyLine("public const Version: String = \"1.3.2031\""))
        @Assert(!isVersionOnlyLine("  name = \"f_app\""))
        @Assert(!isVersionOnlyLine("  \"fountain::f_base\" = {path = \"../f_base\"}"))
        @Assert(!isVersionOnlyLine("  description = \"version = 1.3.2031\""))
        @Assert(!isVersionOnlyLine("  include = [\"src\"]"))
    }

    @TestCase
    public func recognizesVersionOnlyDiff(): Unit {
        let onlyVersion = '''
diff --git a/f_base/cjpm.toml b/f_base/cjpm.toml
index 111..222 100644
--- a/f_base/cjpm.toml
+++ b/f_base/cjpm.toml
@@ -5 +5 @@
-  version = "1.3.2030"
+  version = "1.3.2031"
'''
        @Assert(isVersionOnlyDiff(onlyVersion))
        @Assert(isVersionOnlyDiff(''))

        let withDepChange = '''
diff --git a/f_data/cjpm.toml b/f_data/cjpm.toml
--- a/f_data/cjpm.toml
+++ b/f_data/cjpm.toml
@@ -5 +5 @@
-  version = "1.3.2030"
+  version = "1.3.2031"
@@ -20,0 +21 @@
+  "fountain::f_new" = {path = "../f_new"}
'''
        @Assert(!isVersionOnlyDiff(withDepChange))

        let versionApiChange = '''
diff --git a/f_version/src/FountainVersion.cj b/f_version/src/FountainVersion.cj
--- a/f_version/src/FountainVersion.cj
+++ b/f_version/src/FountainVersion.cj
@@ -20 +20 @@
-public const Version = "1.3.2030"
+public const Version = "1.3.2031"
'''
        @Assert(isVersionOnlyDiff(versionApiChange))
    }

    @TestCase
    public func mapsChangedFilesToModules(): Unit {
        let modules = HashSet<String>(['f_data', 'f_app', 'f_version', 'fountain'])
        let files = [
            'f_data/src/DataJson.cj',
            'f_data/README.md',
            'f_data/cjpm.toml',
            'README.md',
            'CHANGELOG',
            'docs/LocalMode.md',
            'skills/fountain-tag/SKILL.md',
            'src/app/App.cj',
            'src/base/Foo.cj',
            'cjpm.toml',
            'fdemo/main/src/Main.cj',
            'f_unknown/src/X.cj'
        ]
        let changed = modulesOfChangedFiles(files, modules, 'fountain')
        @Assert(changed.size == 2)
        @Assert(changed.contains('f_data'))
        @Assert(changed.contains('fountain'))
        @Assert(!changed.contains('f_app'))
        @Assert(!changed.contains('f_version'))
    }

    @TestCase
    public func publishesNewModuleWithoutUnchangedDependencies(): Unit {
        let deps = HashMap<String, Array<String>>()
        deps['f_data'] = ['f_base', 'f_io']
        deps['f_base'] = Array<String>()
        deps['f_io'] = ['f_base']
        let center = HashMap<String, String>()
        center['f_base'] = '1.3.2030'
        center['f_io'] = '1.3.2030'
        let plan = planFor(['f_data', 'f_base', 'f_io'], deps, center, Array<String>())
        @Assert(plan.toPublish.size == 1 && plan.toPublish.contains('f_data'))
        @Assert(plan.skipped.size == 2 && plan.skipped.contains('f_base') && plan.skipped.contains('f_io'))
    }

    @TestCase
    public func skipsUnchangedExistingModules(): Unit {
        let deps = HashMap<String, Array<String>>()
        deps['f_data'] = ['f_base']
        deps['f_base'] = Array<String>()
        let center = HashMap<String, String>()
        center['f_data'] = '1.3.2030'
        center['f_base'] = '1.3.2030'
        let plan = planFor(['f_data', 'f_base'], deps, center, Array<String>())
        @Assert(plan.toPublish.isEmpty())
        @Assert(plan.skipped.size == 2)
    }

    @TestCase
    public func publishesChangedModuleOnly(): Unit {
        let deps = HashMap<String, Array<String>>()
        deps['f_data'] = ['f_base']
        deps['f_base'] = Array<String>()
        deps['f_excel'] = ['f_base']
        let center = HashMap<String, String>()
        center['f_data'] = '1.3.2030'
        center['f_base'] = '1.3.2030'
        center['f_excel'] = '1.3.2030'
        let plan = planFor(['f_data', 'f_base', 'f_excel'], deps, center, ['f_data'])
        @Assert(plan.toPublish.size == 1 && plan.toPublish.contains('f_data'))
        @Assert(plan.skipped.size == 2 && plan.skipped.contains('f_base') && plan.skipped.contains('f_excel'))
    }

    @TestCase
    public func cascadesChangedModuleToAllTransitiveDependents(): Unit {
        // f_data 依赖 f_base，f_orm 依赖 f_data：f_base 变更后，依赖方也要以同一版本重新发布
        let deps = HashMap<String, Array<String>>()
        deps['f_base'] = Array<String>()
        deps['f_data'] = ['f_base']
        deps['f_orm'] = ['f_data']
        let center = HashMap<String, String>()
        center['f_base'] = '1.3.2030'
        center['f_data'] = '1.3.2030'
        center['f_orm'] = '1.3.2030'
        let (plan, visits) = planForWithVisits(['f_base', 'f_data', 'f_orm'], deps, center, ['f_base'])
        @Assert(plan.toPublish.size == 3)
        @Assert(plan.toPublish.contains('f_base'))
        @Assert(plan.toPublish.contains('f_data'))
        @Assert(plan.toPublish.contains('f_orm'))
        @Assert(plan.skipped.isEmpty())
        @Assert((visits.get('f_base') ?? 0) == 1)
        @Assert((visits.get('f_data') ?? 0) == 1)
        @Assert((visits.get('f_orm') ?? 0) == 1)
    }

    @TestCase
    public func cascadesUnchangedDependentAndKeepsUnchangedDependencyOnCenterLatest(): Unit {
        // b 依赖 a，c 依赖 b；b 变更、a 与 c 未变更：
        // c 随 b 一起改用同一发布版本；a 不发布，b 对 a 的依赖取中心仓 a 的最新版。
        let deps = HashMap<String, Array<String>>()
        deps['a'] = Array<String>()
        deps['b'] = ['a']
        deps['c'] = ['b']
        let center = HashMap<String, String>()
        center['a'] = '1.3.2030'
        center['b'] = '1.3.2030'
        center['c'] = '1.3.2030'
        let includes = HashSet<String>(['a', 'b', 'c'])
        let dependencies = HashMap<String, ArrayList<String>>()
        for ((m, ds) in deps) {
            let list = ArrayList<String>()
            for (d in ds) {
                list.add(d)
            }
            dependencies[m] = list
        }
        let changed = HashSet<String>(['b'])
        let plan = planPublish(
            includes,
            dependencies,
            {m: String => center.get(m)},
            {m: String, _: String => changed.contains(m)}
        )
        @Assert(plan.toPublish.size == 2)
        @Assert(plan.toPublish.contains('b'))
        @Assert(plan.toPublish.contains('c'))
        @Assert(plan.skipped.size == 1 && plan.skipped.contains('a'))
        let versions = resolveDependencyVersions(includes, plan.toPublish, {m: String => center.get(m)}, '1.3.2031')
        @Assert(versions['a'] == '1.3.2030')
        @Assert(versions['b'] == '1.3.2031')
        @Assert(versions['c'] == '1.3.2031')
    }

    @TestCase
    public func skipsUnchangedTransitiveDependencies(): Unit {
        let deps = HashMap<String, Array<String>>()
        deps['a'] = ['b']
        deps['b'] = ['c']
        deps['c'] = Array<String>()
        let center = HashMap<String, String>()
        center['a'] = '1.3.2030'
        center['b'] = '1.3.2030'
        center['c'] = '1.3.2030'
        let plan = planFor(['a', 'b', 'c'], deps, center, ['a'])
        @Assert(plan.toPublish.size == 1 && plan.toPublish.contains('a'))
        @Assert(plan.skipped.size == 2 && plan.skipped.contains('b') && plan.skipped.contains('c'))
    }

    @TestCase
    public func resolvesDependencyVersionsForPublishedAndSkippedModules(): Unit {
        let includes = HashSet<String>(['f_data', 'f_base', 'f_io', 'f_excel'])
        let toPublish = HashSet<String>(['f_data'])
        let center = HashMap<String, String>()
        center['f_data'] = '1.3.2030'
        center['f_base'] = '1.3.2030'
        center['f_io'] = '1.3.2029'
        let versions = resolveDependencyVersions(includes, toPublish, {m: String => center.get(m)}, '1.3.2031')
        @Assert(versions['f_data'] == '1.3.2031')
        @Assert(versions['f_base'] == '1.3.2030')
        @Assert(versions['f_io'] == '1.3.2029')
        @Assert(versions['f_excel'] == '1.3.2031')
    }

    @TestCase
    public func parsesDependencyTargetVersionFromLine(): Unit {
        let versions = HashMap<String, String>()
        versions['f_base'] = '1.3.2030'
        versions['f_data'] = '1.3.2029'
        @Assert(dependencyTargetVersion('  "fountain::f_base" = {path = "../f_base"}', versions, '1.3.2031') == '1.3.2030')
        @Assert(dependencyTargetVersion('  f_data = {path = "../f_data"}', versions, '1.3.2031') == '1.3.2029')
        @Assert(dependencyTargetVersion('  "fountain::f_unknown" = {path = "../f_unknown"}', versions, '1.3.2031') == '1.3.2031')
    }

    @TestCase
    public func checksChangeSinceCenterLatestVersionNotLatestTag(): Unit {
        // 变更判定的基准版本来自中心仓（每个模块各自的最新已发布版本），
        // 而不是全局上一个 release tag：模拟 f_chart 停在 1.3.2029、f_data 停在 1.3.2030。
        let deps = HashMap<String, Array<String>>()
        deps['f_chart'] = Array<String>()
        deps['f_data'] = Array<String>()
        let includes = HashSet<String>(['f_chart', 'f_data'])
        let dependencies = HashMap<String, ArrayList<String>>()
        for ((m, ds) in deps) {
            let list = ArrayList<String>()
            for (d in ds) {
                list.add(d)
            }
            dependencies[m] = list
        }
        let center = HashMap<String, String>()
        center['f_chart'] = '1.3.2029'
        center['f_data'] = '1.3.2030'
        let baselines = HashMap<String, String>()
        let plan = planPublish(
            includes,
            dependencies,
            {m: String => center.get(m)},
            {m: String, centerVersion: String =>
                baselines[m] = centerVersion
                false
            }
        )
        @Assert(baselines['f_chart'] == '1.3.2029')
        @Assert(baselines['f_data'] == '1.3.2030')
        @Assert(plan.toPublish.isEmpty())
        @Assert(plan.skipped.size == 2)
    }

    @TestCase
    public func detectsChangedModulesFromGitRepository(): Unit {
        let root = Path('target/publish_plan_test_tmp_git_repo')
        removeIfExists(root, recursive: true)
        Directory.create(root.join('mod_a/src'), recursive: true)
        Directory.create(root.join('mod_b/src'), recursive: true)
        try {
            writeText(root.join('cjpm.toml'), "[package]\n  version = \"1.0.0\"\n")
            writeText(root.join('mod_a/cjpm.toml'), "[package]\n  name = \"mod_a\"\n  version = \"1.0.0\"\n")
            writeText(root.join('mod_a/src/A.cj'), "package mod_a\n")
            writeText(root.join('mod_b/cjpm.toml'), "[package]\n  name = \"mod_b\"\n  version = \"1.0.0\"\n")
            writeText(root.join('mod_b/src/B.cj'), "package mod_b\n")
            git(root, ['init', '-q'])
            git(root, ['add', '.'])
            git(root, ['-c', 'user.name=tester', '-c', 'user.email=tester@example.com', 'commit', '-q', '-m', 'init'])
            git(root, ['tag', 'release-1.0.0'])
            // 只改 mod_a 的源码；mod_b 只做版本号升级
            writeText(root.join('mod_a/src/A.cj'), "package mod_a\nfunc a(): Int64 { 1 }\n")
            writeText(root.join('mod_b/cjpm.toml'), "[package]\n  name = \"mod_b\"\n  version = \"1.0.1\"\n")
            git(root, ['add', '.'])
            git(root, ['-c', 'user.name=tester', '-c', 'user.email=tester@example.com', 'commit', '-q', '-m', 'change'])

            let modules = HashSet<String>(['mod_a', 'mod_b', 'fountain'])
            let changed = gitChangedModules(root, 'release-1.0.0', modules, root.fileName)
            @Assert(changed.isSome())
            let set = changed.getOrThrow()
            @Assert(set.contains('mod_a'))
            @Assert(!set.contains('mod_b'))

            let missingBase = gitChangedModules(root, 'release-no-such-tag', modules, root.fileName)
            @Assert(missingBase.isNone())
        } finally {
            removeIfExists(root, recursive: true)
        }
    }
}

private func writeText(path: Path, content: String): Unit {
    let parent = path.parent
    if (!exists(parent)) {
        Directory.create(parent, recursive: true)
    }
    File.writeTo(path, content.unsafeBytes())
}

private func git(root: Path, args: Array<String>): Unit {
    let (code, _, err) = executeWithOutput('git', args, workingDirectory: root)
    if (code != 0) {
        throw Exception('git ${args} failed: ${String.fromUtf8(err)}')
    }
}

private func planFor(
    modules: Array<String>,
    deps: HashMap<String, Array<String>>,
    center: HashMap<String, String>,
    changed: Array<String>
): PublishPlan {
    planForWithVisits(modules, deps, center, changed)[0]
}

private func planForWithVisits(
    modules: Array<String>,
    deps: HashMap<String, Array<String>>,
    center: HashMap<String, String>,
    changed: Array<String>
): (PublishPlan, HashMap<String, Int64>) {
    let includes = HashSet<String>()
    for (m in modules) {
        includes.add(m)
    }
    let dependencies = HashMap<String, ArrayList<String>>()
    for ((m, ds) in deps) {
        let list = ArrayList<String>()
        for (d in ds) {
            list.add(d)
        }
        dependencies[m] = list
    }
    let changedSet = HashSet<String>()
    for (m in changed) {
        changedSet.add(m)
    }
    let visits = HashMap<String, Int64>()
    let plan = planPublish(
        includes,
        dependencies,
        {m: String =>
            visits[m] = ((visits.get(m) ?? 0) + 1)
            center.get(m)
        },
        {m: String, _: String => changedSet.contains(m)}
    )
    (plan, visits)
}
