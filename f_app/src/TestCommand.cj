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

import fountain::f_config.Config

public class TestCommand <: SubCommand {
    static init(){
        SubCommandMediator.register(TestCommand())
    }
    private init(){}
    /**
     * 子命令名，即fboot <subcommand>
     */
    public prop command: String {
        get(){
            'test'
        }
    }
    /**
     * 执行
     */
    public func exec(args: Array<String>): Int64 {
        let (path, buildArgs) = confirmBuildArgs(args)
        copyToml('test', path)
        let code = doBuild(path, buildArgs)
        if(code != 0){
            return code
        }
        let dylibPattern = Config.getDylibPattern()
        if(dylibPattern.isEmpty()){
            throw BootException("arg --dylibPattern='...' in command line is required")
        }
        doRun([path.toString()])
    }
    private func copyToml(source: String, path: Path){
        copy(path.join('${source}/cjpm.toml'), to: path.join('cjpm.toml'), overwrite: true)
    }
}
