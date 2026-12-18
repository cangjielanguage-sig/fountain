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

public class ModuleCommand <: SubCommand {
    static init(){
        SubCommandMediator.register(ModuleCommand())
    }
    private init(){}
    /**
     * 子命令名，即fboot <subcommand>
     */
    public prop command: String {
        get(){
            'module'
        }
    }
    /**
     * 执行
     */
    public func exec(args: Array<String>): Int64 {
        let (code, dir) = doInit(args, '--type=dynamic')
        if(code != 0){
            return code
        }
        if(dir == getWorkingDirectory() || dir.parent == getWorkingDirectory()){
            addModule(dir.parent, dir.fileName)
        }
        try (file = File.create(dir.join('src/${dir.fileName}.cj'))) {
            file.write('package ${dir.fileName}\n\n'.unsafeBytes())
        }
        code
    }
}
