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

import std.sort.*

public class CountCommand <: SubCommand {
    static init(){
        SubCommandMediator.register(CountCommand())
    }
    private init(){}
    /**
     * 子命令名，即fboot <subcommand>
     */
    public prop command: String {
        get(){
            'count'
        }
    }
    /**
     * 执行
     */
    public func exec(args: Array<String>): Int64 {
        let path = if (args.size == 0 || args[0].startsWith('--')) {
            getWorkingDirectory()
        } else {
            Path(args[0])
        }
        var ext = 'cj'
        var ignoreBrackets = false
        var ignoreComments = false
        var ignoreTests = false
        var ignoreDemos = false
        for (arg in args) {
            if (arg.startsWith('--ext=')) {
                ext = arg['--ext='.size ..]
            } else if (arg == '--ignoreBrackets') {
                ignoreBrackets = true
            } else if (arg == '--ignoreComments') {
                ignoreComments = true
            } else if (arg == '--ignoreTests') {
                ignoreTests = true
            } else if (arg == '--ignoreDemos') {
                ignoreDemos = true
            }
        }
        stdOut.writeln('''
path=${path};
ext=${ext};
ignoreBrackets=${ignoreBrackets};
ignoreComments=${ignoreComments};
ignoreTests=${ignoreTests};
ignoreDemos=${ignoreDemos}''')
        let start = MonoTime.now()
        let modules = countModules(path, ext, ignoreBrackets, ignoreComments, ignoreTests, ignoreDemos)
        var totalPackages = 0
        var totalFiles = 0
        var totalLines = 0
        for (m in modules) {
            stdOut.writeln('${m.name}: packages=${m.packages}, files=${m.files}, lines=${m.lines}')
            totalPackages += m.packages
            totalFiles += m.files
            totalLines += m.lines
        }
        stdOut.writeln('total: modules=${modules.size}, packages=${totalPackages}, files=${totalFiles}, lines=${totalLines}, consumes=${MonoTime.now() - start}')
        0
    }
}

internal class ModuleCount {
    let name: String
    let root: Path
    var packages = 0
    var files = 0
    var lines = 0
    init(name: String, root: Path) {
        this.name = name
        this.root = root
    }
}

/**
 * 按模块统计包数、文件数、行数，结果按行数升序排列（行数相同按模块名升序）。
 * 模块根 = 含 `[package]` 的 `cjpm.toml` 所在目录；嵌套模块单独计数，不重复计入父模块。
 * 给定目录下没有任何模块时，把该目录本身当作单个模块统计。
 */
internal func countModules(root: Path, ext: String, ignoreBrackets: Bool, ignoreComments: Bool, ignoreTests: Bool, ignoreDemos: Bool): ArrayList<ModuleCount> {
    let rootPath = canonicalize(root)
    let modules = ArrayList<ModuleCount>()
    walkModuleCount(rootPath, rootPath, None<ModuleCount>, modules, ext, ignoreBrackets, ignoreComments, ignoreTests, ignoreDemos)
    if (modules.size == 0) {
        let fallback = ModuleCount(rootPath.fileName, rootPath)
        walkModuleCount(rootPath, rootPath, Some(fallback), modules, ext, ignoreBrackets, ignoreComments, ignoreTests, ignoreDemos)
        modules.add(fallback)
    }
    sort<ModuleCount, String>(modules, key: {m: ModuleCount => m.name}, stable: true, descending: false)
    sort<ModuleCount, Int64>(modules, key: {m: ModuleCount => m.lines}, stable: true, descending: false)
    modules
}

private func walkModuleCount(rootPath: Path, dir: Path, current: ?ModuleCount, modules: ArrayList<ModuleCount>, ext: String, ignoreBrackets: Bool, ignoreComments: Bool, ignoreTests: Bool, ignoreDemos: Bool): Unit {
    var mod = current
    if (isModuleRoot(dir, ignoreDemos)) {
        let counter = ModuleCount(moduleName(rootPath, dir), dir)
        modules.add(counter)
        mod = Some(counter)
    }
    let active = mod
    if (let Some(counter) <- active) {
        if (isPackageDir(dir, counter.root) && !(ignoreDemos && dir.toString().contains('demo'))) {
            counter.packages++
        }
    }
    Directory.walk(dir) {fi =>
        let child = fi.path
        let path = child.toString()
        if (path.contains('/.worktrees/') || path.contains('/.autocode/')) {
            return true
        }
        if (fi.isDirectory()) {
            walkModuleCount(rootPath, child, active, modules, ext, ignoreBrackets, ignoreComments, ignoreTests, ignoreDemos)
        } else if (child.extensionName == ext && !((ignoreTests && (path.endsWith('_test.cj') || path.endsWith('_bench.cj'))) || (ignoreDemos && path.contains('demo')))) {
            if (let Some(counter) <- active) {
                counter.files++
                counter.lines += countFileLines(child, ignoreBrackets, ignoreComments)
            }
        }
        true
    }
}

private func isModuleRoot(dir: Path, ignoreDemos: Bool): Bool {
    let path = dir.toString()
    if (ignoreDemos && path.contains('demo')) {
        return false
    }
    let manifest = dir.join('cjpm.toml')
    if (!exists(manifest)) {
        return false
    }
    isPackageManifest(manifest)
}

private func isPackageManifest(path: Path): Bool {
    var found = false
    try {
        for (line in entireFileText(path).lines()) {
            if (line.trimAscii() == '[package]') {
                found = true
                break
            }
        }
    } catch (_: Exception) {
        found = false
    }
    found
}

private func moduleName(rootPath: Path, module: Path): String {
    let rootStr = rootPath.toString()
    let modStr = module.toString()
    if (modStr == rootStr) {
        return rootPath.fileName
    }
    if (modStr.startsWith(rootStr)) {
        var rest = modStr[rootStr.size ..]
        if (rest.startsWith('/') || rest.startsWith('\\')) {
            rest = rest[1 ..]
        }
        if (!rest.isEmpty()) {
            return rest
        }
    }
    module.fileName
}

private func isPackageDir(dir: Path, moduleRoot: Path): Bool {
    let dirStr = dir.toString()
    let srcStr = moduleRoot.join('src').toString()
    if (dirStr == srcStr) {
        return true
    }
    if (dirStr.startsWith(srcStr)) {
        let rest = dirStr[srcStr.size ..]
        return rest.startsWith('/') || rest.startsWith('\\')
    }
    false
}

private func countFileLines(path: Path, ignoreBrackets: Bool, ignoreComments: Bool): Int64 {
    var lines = 0
    try (input = File(path, Read)) {
        let r = StringReader(input)
        var inComment = 0
        for (line in r.lines()) {
            let l = line.trimAscii()
            if (ignoreComments) {
                if (l.endsWith('*/') && inComment > 0) {
                    inComment--
                    continue
                } else if (l.contains('*/') && inComment > 0) {
                    inComment--
                } else if (inComment > 0 || l.startsWith('//') || (l.startsWith('/*') && l.endsWith('*/'))) {
                    continue
                } else if (l.startsWith('/*')) {
                    inComment++
                    continue
                } else if (let Some(s) <- l.lastIndexOf('/*') && let Some(e) <- l.indexOf('*/') && s > e + 1 && l[e + 2 .. s].trimAscii() == '') {
                    continue
                } else if (l.contains('/*') && !l.contains('*/')) {
                    inComment++
                }
            }
            if (l.size > 0 && !(ignoreBrackets && ')]}{[('.contains(l))) {
                lines++
            }
        }
    }
    lines
}
