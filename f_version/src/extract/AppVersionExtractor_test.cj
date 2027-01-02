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
package fountain::f_version.extract

import std.env.*
import std.fs.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class AppVersionExtractor_test {
    private func withTempProject(test: (Path) -> Unit): Unit {
        let work = Directory.createTemp(getTempDirectory())
        try {
            test(work)
        } finally {
            try {
                removeIfExists(work, recursive: true)
            } catch (_: Exception) {}
        }
    }

    private func writeText(path: Path, content: String): Unit {
        File.writeTo(path, unsafe { content.rawData() })
    }

    @TestCase
    public func testParsePackageVersionAndName(): Unit {
        let (version, name) = parseCjpmInfo('[package]\n name = "my_app"\n version = "1.2.3"\n')
        @Assert(version, '1.2.3')
        @Assert(name, 'my_app')
    }

    @TestCase
    public func testParseWorkspaceVersionOnly(): Unit {
        let (version, name) = parseCjpmInfo('[workspace]\n  version = "1.3.2034"\n')
        @Assert(version, '1.3.2034')
        @Assert(name, '')
    }

    @TestCase
    public func testParseIgnoresCjcVersionAndComments(): Unit {
        let (version, name) = parseCjpmInfo('[package]\n  cjc-version = "1.3.0"\n  # version = "9.9.9"\n  # name = "fake"\n')
        @Assert(version, '')
        @Assert(name, '')
    }

    @TestCase
    public func testParseWhitespaceAndQuotes(): Unit {
        let (version, name) = parseCjpmInfo('  [package]  \n\t name = " spaced_app " \t\n  version = "1.0.0"\n')
        @Assert(version, '1.0.0')
        @Assert(name, ' spaced_app ')
    }

    @TestCase
    public func testParseInlineCommentAndUnclosedQuote(): Unit {
        let (version, name) = parseCjpmInfo('[package]\n  version = "1.0.1" # comment\n  name = "app" # comment\n')
        @Assert(version, '1.0.1')
        @Assert(name, 'app')
        let (badVersion, badName) = parseCjpmInfo('[package]\n  version = "1.2\n  name = "unclosed\n')
        @Assert(badVersion, '')
        @Assert(badName, '')
    }

    @TestCase
    public func testNameFallbacksToDirName(): Unit {
        withTempProject { dir =>
            writeText(dir.join('cjpm.toml'), '[package]\n  version = "2.3.4"\n')
            let (version, name) = extractAppInfo(dir)
            @Assert(version, '2.3.4')
            @Assert(name, dir.fileName)
        }
    }

    @TestCase
    public func testEmptyNameFallsBackToDirName(): Unit {
        withTempProject { dir =>
            writeText(dir.join('cjpm.toml'), '[package]\n  name = ""\n  version = "2.3.4"\n')
            let (version, name) = extractAppInfo(dir)
            @Assert(version, '2.3.4')
            @Assert(name, dir.fileName)
        }
    }

    @TestCase
    public func testMissingCjpmTomlTolerated(): Unit {
        withTempProject { dir =>
            let (version, name) = extractAppInfo(dir)
            @Assert(version, '')
            @Assert(name, dir.fileName)
        }
    }

    @TestCase
    public func testUnreadableCjpmTomlTolerated(): Unit {
        withTempProject { dir =>
            Directory.create(dir.join('cjpm.toml'))
            let (version, name) = extractAppInfo(dir)
            @Assert(version, '')
            @Assert(name, dir.fileName)
        }
    }

    @TestCase
    public func testReadCustomBannerPreservesContent(): Unit {
        withTempProject { dir =>
            let banner = '  first line\n"quoted" and \\ slash\nlast line  \n'
            writeText(dir.join('banner.txt'), banner)
            @Assert(readBannerOrDefault(dir), banner)
        }
    }

    @TestCase
    public func testReadBlankBannerFallsBackDefault(): Unit {
        withTempProject { dir =>
            writeText(dir.join('banner.txt'), '  \n\t\n')
            @Assert(readBannerOrDefault(dir), defaultBanner())
        }
    }

    @TestCase
    public func testReadMissingBannerFallsBackDefault(): Unit {
        withTempProject { dir =>
            @Assert(readBannerOrDefault(dir), defaultBanner())
        }
    }

    @TestCase
    public func testUnreadableBannerFallsBackDefault(): Unit {
        withTempProject { dir =>
            Directory.create(dir.join('banner.txt'))
            @Assert(readBannerOrDefault(dir), defaultBanner())
        }
    }

    @TestCase
    public func testDefaultBannerMatchesLegacyText(): Unit {
        let expected = #'
  _____                    __         .__
_/ ____\____  __ __  _____/  |______  |__| ____
\   __\/  _ \|  |  \/    \   __\__  \ |  |/    \
 |  | (  <_> )  |  /   |  \  |  / __ \|  |   |  \
 |__|  \____/|____/|___|  /__| (____  /__|___|  /
                        \/          \/        \/'#.removePrefix('\n')
        @Assert(defaultBanner(), expected)
    }
}
