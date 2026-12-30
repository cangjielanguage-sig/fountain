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
protected macro package fountain::f_version.ProtectedMacros

import std.ast.*
import std.env.*
import fountain::f_version.extract.*

public macro ExtractAppVersion(_: Tokens): Tokens {
    let projectDir = getWorkingDirectory()
    let (version, name) = extractAppInfo(projectDir)
    let banner = readBannerOrDefault(projectDir)
    let bannerTok = stringLiteralToken(banner)
    let nameTok = stringLiteralToken(name)
    let versionTok = stringLiteralToken(version)
    quote(
        private let _ = {=>
            AppVersion.set($bannerTok, $nameTok, $versionTok)
        }()
    )
}

/** 将任意字符串转义为合法 Cangjie 字符串字面量 Token（quote 的 String 插值不会自动转义）。 */
private func stringLiteralToken(s: String): Token {
    let escaped = s.replace('\\', '\\\\')
        .replace('"', '\\"')
        .replace('\n', '\\n')
        .replace('\r', '\\r')
        .replace('\t', '\\t')
        .replace('\0', '\\0')
        .replace('$', '\\$')
    Token(TokenKind.STRING_LITERAL, escaped)
}
