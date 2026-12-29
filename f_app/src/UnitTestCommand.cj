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

public class UnitTestCommand <: SubCommand {
    static init(){
        SubCommandMediator.register(UnitTestCommand())
    }
    private init(){}
    /**
     * 子命令名，即fboot <subcommand>
     */
    public prop command: String {
        get(){
            'unittest'
        }
    }
    /**
     * 执行
     */
    public func exec(_: Array<String>): Int64 {
        let start = MonoTime.now()
        let code = runModuleTests(getWorkingDirectory(), {name: String, path: Path =>
            stdOut.writeln('fboot unittest ${name} ...')
            execute('cjpm', ['test'], workingDirectory: path)
        })
        stdOut.writeln('unittest completed in ${MonoTime.now() - start}')
        code
    }
}

/**
 * 按 `.modules`（若存在）选择工作目录下的模块，按模块名升序逐个执行 runTest；
 * 某个模块失败后继续执行其余模块，最终返回首个非 0 退出码（全部成功返回 0）。
 */
internal func runModuleTests(root: Path, runTest: (String, Path) -> Int64): Int64 {
    let all = allModules(root)
    let selection = parseModulesSelection(root.join('.modules'))
    let selected = resolveModulesSelection(selection, all)
    let names = ArrayList<String>()
    for (name in selected) {
        names.add(name)
    }
    sort<String, String>(names, key: {name: String => name}, stable: true, descending: false)
    var exitCode = 0
    for (name in names) {
        let code = runTest(name, all[name])
        if (code != 0) {
            stdOut.writeln('unittest ${name} failed with exit code ${code}')
            if (exitCode == 0) {
                exitCode = code
            }
        }
    }
    exitCode
}
