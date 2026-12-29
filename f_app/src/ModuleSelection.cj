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

/**
 * `.modules` 文件解析结果：`[include]` 与 `[exclude]` 段中的模块名集合。
 */
internal class ModulesSelection {
    let includes = HashSet<String>()
    let excludes = HashSet<String>()
}

/**
 * 解析 `.modules`：支持 `[include]` / `[exclude]` / `[detention]` 段，
 * 忽略空行与 `#` 开头的注释；`.` 映射为 `.modules` 所在目录名。
 * 文件不存在时返回空选择（表示不限定模块）。
 */
internal func parseModulesSelection(path: Path): ModulesSelection {
    let selection = ModulesSelection()
    if (!exists(path)) {
        return selection
    }
    let currentModule = canonicalize(path).parent.fileName
    const INCLUDING = 1
    const EXCLUDING = 2
    const DETENTION = 3
    var section = 0
    for (rawLine in entireFileText(path).lines()) {
        let line = rawLine.trimAscii()
        if (line.size == 0 || line.startsWith('#')) {
            continue
        }
        if (line == '[include]') {
            section = INCLUDING
            continue
        } else if (line == '[exclude]') {
            section = EXCLUDING
            continue
        } else if (line == '[detention]') {
            section = DETENTION
            continue
        }
        let module = if (line == '.') {
            currentModule
        } else {
            line
        }
        if (section == INCLUDING) {
            selection.includes.add(module)
        } else if (section == EXCLUDING) {
            selection.excludes.add(module)
        }
    }
    selection
}

/**
 * 扫描 root 下的顶层模块（含 `cjpm.toml` 的目录；root 自身有 `cjpm.toml` 也计入），
 * 跳过路径段以 `.` 开头的隐藏目录。
 */
internal func allModules(root: Path): HashMap<String, Path> {
    let modules = HashMap<String, Path>()
    let path = canonicalize(root)
    if (exists(path.join('cjpm.toml'))) {
        modules[path.fileName] = path
    }
    collectModules(path, modules)
    modules
}

private func collectModules(path: Path, modules: HashMap<String, Path>): Unit {
    Directory.walk(path) { fi =>
        if (fi.isDirectory()) {
            var hidden = false
            for (seg in fi.path.toString().split('/')) {
                if (seg.startsWith('.')) {
                    hidden = true
                }
            }
            if (!hidden && exists(fi.path.join('cjpm.toml'))) {
                modules[fi.path.fileName] = canonicalize(fi.path)
            }
        }
        true
    }
}

/**
 * 按 `.modules` 选择模块：
 * - `[include]` 非空：取 include 中存在的模块，并剔除 `[exclude]` 中的模块（exclude 优先）；
 * - 否则 `[exclude]` 非空：取除 exclude 之外的全部模块；
 * - 两者都为空：取全部模块。
 * include 中不存在的模块会抛异常（与 PublishCommand 原有校验一致）。
 */
internal func resolveModulesSelection(selection: ModulesSelection, all: HashMap<String, Path>): HashSet<String> {
    let modules = HashSet<String>()
    if (selection.includes.size > 0) {
        for (m in selection.includes) {
            if (!selection.excludes.contains(m)) {
                modules.add(m)
            }
        }
        for (m in modules) {
            if (!all.contains(m)) {
                throw Exception('module ${m} which is in [include] does not exists')
            }
        }
        return modules
    }
    for (m in all.keys()) {
        if (!selection.excludes.contains(m)) {
            modules.add(m)
        }
    }
    modules
}
