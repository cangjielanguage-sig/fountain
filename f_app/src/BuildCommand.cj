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

public class BuildCommand <: SubCommand {
    static init(){
        SubCommandMediator.register(BuildCommand())
    }
    private init(){}
    /**
     * 子命令名，即fboot <subcommand>
     */
    public prop command: String {
        get(){
            'build'
        }
    }
    /**
     * 执行
     */
    public func exec(args: Array<String>): Int64 {
        let (path, buildArgs) = confirmBuildArgs(args)
        doBuild(path, buildArgs)
    }
}

internal func confirmBuildArgs(args: Array<String>): (Path, Array<String>) {
    let (path, rest) = if(args.size > 0 && !args[0].startsWith('-')){
        (Path(args[0]), args[1 ..])
    }else{
        (getWorkingDirectory(), args)
    }
    if(!exists(path)){
        Directory.create(path)
    }
    (canonicalize(path), rest)
}

internal func doBuild(path: Path, args: Array<String>): Int64 {
    stdOut.writeln('fboot build is used to compile the project which depends fountain.')
    let (workingDir, targetDir) = directories(path)
    stdOut.writeln('fboot build ${workingDir} --target-dir=${targetDir}')
    let buildArgs = ArrayList<String>()
    let envvars = HashMap<String, String>(getVariables())
    for(arg in args){
        if(arg.startsWith('--') && let Some(idx) <- arg.indexOf('=')){
            envvars[arg[2 .. idx]] = arg[idx + 1 ..]
        }else{
            buildArgs.add(arg)
        }
    }
    let argArray = Array<String>(2 + buildArgs.size){i =>
        match(i){
            case 0 => 'build'
            case 1 => '--target-dir=${targetDir}'
            case _ => buildArgs[i - 2]
        }
    }
    stdOut.writeln('BUILD ARGS: ${argArray}')
    execute('cjpm', argArray, workingDirectory: workingDir, environment: envvars)
}
