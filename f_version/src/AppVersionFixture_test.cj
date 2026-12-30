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
import std.collection.HashMap
import std.env.*
import std.fs.*
import std.process.*
import std.unittest.*
import std.unittest.testmacro.*

private class PathBox {
    public var value: ?Path = None<Path>
}

private class StringBox {
    public var value: String = ''
}

private class BoolBox {
    public var value: Bool = false
}

@Test
public class AppVersionFixture_test {
    private func withFixtureDir(test: (Path) -> Unit): Unit {
        let base = getWorkingDirectory().join('target')
        if (!exists(base)) {
            Directory.create(base, recursive: true)
        }
        let dir = Directory.createTemp(base)
        try {
            test(dir)
        } finally {
            try {
                removeIfExists(dir, recursive: true)
            } catch (_: Exception) {}
        }
    }

    private func writeText(path: Path, content: String): Unit {
        File.writeTo(path, unsafe { content.rawData() })
    }

    private func packageToml(name: String, version: String): String {
        '''
[dependencies]
  "fountain::f_version" = {path = "../.."}
  "fountain::f_verdef" = {path = "../../../f_verdef"}

[package]
  cjc-version = "1.2.0"
  name = "${name}"
  version = "${version}"
  output-type = "executable"
  compile-option = "--dy-std"
  override-compile-option = "--dy-std"
  link-option = ""
  package-configuration = {}

[profile.build]
  incremental = true
'''
    }

    private func findFile(root: Path, names: Array<String>): ?Path {
        let found = PathBox()
        func walk(dir: Path): Unit {
            Directory.walk(dir) { fi =>
                if (fi.isDirectory()) {
                    walk(fi.path)
                } else if (names.contains(fi.path.fileName)) {
                    found.value = fi.path
                }
                true
            }
        }
        walk(root)
        found.value
    }

    private func containsStaticModuleName(root: Path): Bool {
        let found = BoolBox()
        func walk(dir: Path): Unit {
            Directory.walk(dir) { fi =>
                if (fi.path.fileName.endsWith('_stAtIc__')) {
                    found.value = true
                }
                if (fi.isDirectory()) {
                    walk(fi.path)
                }
                true
            }
        }
        walk(root)
        found.value
    }

    private func librarySearchPath(root: Path): String {
        let path = StringBox()
        func walk(dir: Path): Unit {
            Directory.walk(dir) { fi =>
                if (fi.isDirectory()) {
                    if (!path.value.isEmpty()) {
                        path.value += ':'
                    }
                    path.value += fi.path.toString()
                    walk(fi.path)
                }
                true
            }
        }
        walk(root)
        path.value
    }

    private func buildAndRunFixture(fixtureDir: Path, exeNames: Array<String>): (Int64, Bool, Int64) {
        let buildTarget = fixtureDir.join('build_target')
        let buildCode = execute('cjpm', ['build', '--target-dir=${buildTarget}'], workingDirectory: fixtureDir)
        if (buildCode != 0) {
            return (buildCode, false, 0)
        }
        let exeOpt = findFile(buildTarget, exeNames)
        if (exeOpt.isNone()) {
            return (buildCode, false, 0)
        }
        let exe = exeOpt.getOrThrow()
        let env = HashMap<String, String>(getVariables())
        let libPath = librarySearchPath(buildTarget)
        let existing = env.get('LD_LIBRARY_PATH') ?? ''
        env['LD_LIBRARY_PATH'] = if (existing.isEmpty()) {
            libPath
        } else {
            '${libPath}:${existing}'
        }
        let runCode = execute(exe.toString(), [], workingDirectory: fixtureDir, environment: env)
        (buildCode, true, runCode)
    }

    @TestCase
    public func testFixtureCustomMetadataAndSpecialBanner(): Unit {
        withFixtureDir { dir =>
            let name = 'fixture_custom'
            let version = '9.8.7'
            let banner = "  first 'single' \"double\" \\ backslash $dollar '#hash\nsecond line  \n"
            let toml = packageToml(name, version)
            writeText(dir.join('cjpm.toml'), toml)
            writeText(dir.join('banner.txt'), banner)
            Directory.create(dir.join('src'), recursive: true)
            writeText(dir.join('src').join('main.cj'), '''
package ${name}

import fountain::f_verdef.AppVersion
import fountain::f_version.*
import std.fs.*

main(args: Array<String>): Int64 {
    if (AppVersion.name != '${name}') {
        return 11
    }
    if (AppVersion.version != '${version}') {
        return 12
    }
    let expected = String.fromUtf8(File.readFrom(Path('banner.txt')))
    if (AppVersion.banner != expected) {
        return 13
    }
    0
}
''')
            let (buildCode, found, runCode) = buildAndRunFixture(dir, ['main', '${name}'])
            @Assert(buildCode, 0)
            @Assert(found)
            @Assert(runCode, 0)
            @Assert(String.fromUtf8(File.readFrom(dir.join('cjpm.toml'))), toml)
            @Assert(!containsStaticModuleName(dir))
        }
    }

    @TestCase
    public func testFixtureMissingBannerUsesDefault(): Unit {
        withFixtureDir { dir =>
            let name = 'fixture_nobanner'
            let version = '4.5.6'
            let expectedBanner = defaultBanner()
            let toml = packageToml(name, version)
            writeText(dir.join('cjpm.toml'), toml)
            Directory.create(dir.join('src'), recursive: true)
            writeText(dir.join('src').join('main.cj'), '''
package ${name}

import fountain::f_verdef.AppVersion
import fountain::f_version.*

main(args: Array<String>): Int64 {
    if (AppVersion.name != '${name}') {
        return 11
    }
    if (AppVersion.version != '${version}') {
        return 12
    }
    if (AppVersion.banner != #'${expectedBanner}'#) {
        return 13
    }
    0
}
''')
            let (buildCode, found, runCode) = buildAndRunFixture(dir, ['main', '${name}'])
            @Assert(buildCode, 0)
            @Assert(found)
            @Assert(runCode, 0)
            @Assert(String.fromUtf8(File.readFrom(dir.join('cjpm.toml'))), toml)
            @Assert(!containsStaticModuleName(dir))
        }
    }

    @TestCase
    public func testFixtureWorkspaceMissingNameFallsBackToDirName(): Unit {
        withFixtureDir { dir =>
            let version = '2.5.0'
            let expectedName = dir.fileName
            let expectedBanner = defaultBanner()
            let toml = '''
[dependencies]
  "fountain::f_version" = {path = "../.."}
  "fountain::f_verdef" = {path = "../../../f_verdef"}

[workspace]
  version = "${version}"
  members = ["./hello"]
  compile-option = "--dy-std"
  override-compile-option = "--dy-std"

[profile.build]
  incremental = true
'''
            writeText(dir.join('cjpm.toml'), toml)
            let appDir = dir.join('hello')
            Directory.create(appDir.join('src'), recursive: true)
            writeText(appDir.join('cjpm.toml'), '''
[package]
  cjc-version = "1.2.0"
  name = "hello"
  version = "${version}"
  output-type = "executable"
  compile-option = "--dy-std"
  override-compile-option = "--dy-std"
  link-option = ""
  package-configuration = {}
''')
            writeText(appDir.join('src').join('main.cj'), '''
package hello

import fountain::f_verdef.AppVersion
import fountain::f_version.*

main(args: Array<String>): Int64 {
    if (AppVersion.name != '${expectedName}') {
        return 11
    }
    if (AppVersion.version != '${version}') {
        return 12
    }
    if (AppVersion.banner != #'${expectedBanner}'#) {
        return 13
    }
    0
}
''')
            let (buildCode, found, runCode) = buildAndRunFixture(dir, ['main', 'hello'])
            @Assert(buildCode, 0)
            @Assert(found)
            @Assert(runCode, 0)
            @Assert(String.fromUtf8(File.readFrom(dir.join('cjpm.toml'))), toml)
            @Assert(!containsStaticModuleName(dir))
        }
    }
}
