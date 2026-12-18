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
        let counter = CodeCounter()
        let start = MonoTime.now()
        count(path, counter, ext, ignoreBrackets, ignoreComments, ignoreTests, ignoreDemos)
        stdOut.writeln('modules: ${counter.modules}, packages: ${counter.packages}, files: ${counter.files}, lines: ${counter.lines}, consumes: ${MonoTime.now() - start}')
        0
    }
    private func count(dir: Path, counter: CodeCounter, ext: String, ignoreBrackets: Bool, ignoreComments: Bool, ignoreTests: Bool, ignoreDemos: Bool): Unit {
        Directory.walk(dir){fi =>
            let path = fi.path.toString()
            if(path.contains('/.worktrees/') || path.contains('/.autocode/')){
                    return true
            }else if (fi.isDirectory()) {
                if(path.contains('/src/') && !(ignoreDemos && path.contains('demo'))){
                    counter.packages++
                }
                count(fi.path, counter, ext, ignoreBrackets, ignoreComments, ignoreTests, ignoreDemos)
            } else if (fi.path.extensionName == ext && !((ignoreTests && (fi.path.toString().endsWith('_test.cj') || fi.path.toString().endsWith('_bench.cj'))) || (ignoreDemos && fi.path.toString().contains('demo')))){
                println('reading: ${fi.path}')
                counter.files++
                try(input = File(fi.path, Read)){
                    let r = StringReader(input)
                    var inComment = 0
                    for(line in r.lines()){
                        let l = line.trimAscii()
                        if(ignoreComments){
                            if(l.endsWith('*/') && inComment > 0){
                                inComment--
                                continue
                            }else if(l.contains('*/') && inComment > 0){
                                inComment--
                            }else if(inComment > 0 || l.startsWith('//') || (l.startsWith('/*') && l.endsWith('*/'))){
                                continue
                            }else if(l.startsWith('/*')){
                                inComment++
                                continue
                            }else if (let Some(s) <- l.lastIndexOf('/*') && let Some(e) <- l.indexOf('*/') && s > e + 1 && l[e + 2 .. s].trimAscii() == ''){
                                continue
                            }else if (l.contains('/*') && !l.contains('*/')) {
                                inComment++
                            }
                        }
                        if(l.size > 0 && !(ignoreBrackets && ')]}{[('.contains(l))){
                            counter.lines++
                        }
                    }
                }
            } else if (fi.path.extensionName == 'toml' && !(ignoreDemos && fi.path.toString().contains('demo'))) {
                counter.modules++
            }
            true
        }
    }
}

private class CodeCounter{
    var modules = 0
    var packages = 0
    var files = 0
    var lines = 0
}
