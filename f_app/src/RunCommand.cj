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

public class RunCommand <: SubCommand {
    static init(){
        SubCommandMediator.register(RunCommand())
    }
    private init(){}
    /**
     * 子命令名，即fboot <subcommand>
     */
    public prop command: String {
        get(){
            'run'
        }
    }
    /**
     * 执行
     */
    public func exec(args: Array<String>): Int64 {
        doRun(args)
    }
}

internal func doRun(args: Array<String>): Int64 {
    //orm 会在初始化第一个DAO时初始化orm包，此时会从配置获得数据库连接配置从而完成orm初始化
    //执行load函数时一定会加载初始化orm的动态链接库从而完成初始化
    //其它模块是工具API没有专门的初始化API
    let (path, providers) = load(args, App.dynamicLibraries)
    let app = appName(path, App.applicationName)
    let appver = if(AppVersion.version.isEmpty()){
        ''
    }else{
        '(${AppVersion.version})'
    }
    stdOut.writeln(
        AppVersion.banner + OS.current.nextLine +
        '${app}${appver} started by ${FountainVersion} in ${MonoTime.now() - AppStarts}')
    for(provider in providers){
        let current = provider
        spawn{
            current().start()
        }
    }
    while(true){
        sleep(Duration.Max)
    }
    0
}

private func appName(path: Path, name: String): String {
    if (name.size > 0) {
        name
    } else if (path.toString().endsWith('/target/release')) {
        path.parent.parent.fileName
    } else if (path.toString().endsWith('/release')) {
        path.parent.fileName
    } else {
        path.fileName
    }
}
