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

import std.fs.*

/** 解析 cjpm.toml 文本，返回 (version, name)；未找到时对应值为空串。 */
protected func parseCjpmInfo(toml: String): (String, String) {
    var version = ''
    var name = ''
    for (rawLine in toml.split('\n')) {
        let l = rawLine.trimAscii()
        if (l.isEmpty() || l.startsWith('#')) {
            continue
        }
        if (let Some(v) <- valueOf(l, 'version')) {
            version = v
        } else if (let Some(v) <- valueOf(l, 'name')) {
            name = v
        }
        if (!version.isEmpty() && !name.isEmpty()) {
            break
        }
    }
    (version, name)
}

private func valueOf(line: String, key: String): ?String {
    if (!line.startsWith(key)) {
        return None<String>
    }
    if (line.size <= key.size) {
        return None<String>
    }
    let rest = line[key.size ..].trimAscii()
    if (!rest.startsWith('=')) {
        return None<String>
    }
    let afterEq = rest[1 ..]
    if (let Some(start) <- afterEq.indexOf('"')) {
        let content = afterEq[start + 1 ..]
        if (let Some(end) <- content.indexOf('"')) {
            return Some(content[0 .. end])
        }
    }
    None<String>
}

/**
 * 从项目目录读取 cjpm.toml 并解析：
 * - 文件缺失/不可读/解析异常：version = ""，name = 目录名；
 * - name 缺失或为空：回退目录名；
 * - version 缺失或为空：保持 ""；
 * 任何情况下不抛异常。
 */
protected func extractAppInfo(projectDir: Path): (String, String) {
    let tomlPath = projectDir.join('cjpm.toml')
    var content = ''
    try {
        if (exists(tomlPath)) {
            content = String.fromUtf8(File.readFrom(tomlPath))
        }
    } catch (_: Exception) {
        content = ''
    }
    let (version, name) = parseCjpmInfo(content)
    let resolvedName = if (name.isEmpty()) {
        projectDir.fileName
    } else {
        name
    }
    (version, resolvedName)
}

/** 读取项目根 banner.txt：存在、可读且 trimAscii() 非空返回原文；否则返回默认 ASCII banner。 */
protected func readBannerOrDefault(projectDir: Path): String {
    let path = projectDir.join('banner.txt')
    try {
        if (exists(path)) {
            let banner = String.fromUtf8(File.readFrom(path))
            if (!banner.trimAscii().isEmpty()) {
                return banner
            }
        }
    } catch (_: Exception) {
        // 读取失败按缺失处理
    }
    defaultBanner()
}

/** 默认 ASCII banner（与旧 BuildCommand.banner() 逐字符一致）。 */
protected func defaultBanner(): String {
    #'
  _____                    __         .__
_/ ____\____  __ __  _____/  |______  |__| ____
\   __\/  _ \|  |  \/    \   __\__  \ |  |/    \
 |  | (  <_> )  |  /   |  \  |  / __ \|  |   |  \
 |__|  \____/|____/|___|  /__| (____  /__|___|  /
                        \/          \/        \/'#.removePrefix('\n')
}
