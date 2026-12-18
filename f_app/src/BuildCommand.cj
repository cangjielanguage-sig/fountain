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
    let (version, name) = extract(workingDir)
    let n = name.replace('.', '_').replace('-', '_')
    let versionModuleName = appVersionModuleName(n)
    let versionModuleDir = workingDir.join(versionModuleName)
    let (toml, versionModuleMember, tomlPath) = addModule(workingDir, versionModuleName)
    atExit{
        if (toml.size > 0) {
            File.writeTo(tomlPath, toml.replace(versionModuleMember, ']').unsafeBytes())
        }
        removeIfExists(versionModuleDir, recursive: true)
    }
    removeIfExists(versionModuleDir, recursive: true)
    Directory.create(versionModuleDir, recursive: true)
    let execode = execute('cjpm', ['init', '--type=dynamic'], workingDirectory: versionModuleDir)
    if (execode != 0) {
        return execode
    }
    let appVersionPath = versionModuleDir.join('src/${n}_AppVersion.cj')
    File.writeTo(appVersionPath, genCode(n, version).unsafeBytes())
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

private func extract(dir: Path): (String, String) {
    var version = ''
    var name = ''
    try(file = File(dir.join('cjpm.toml'), Read)){
        let reader = StringReader(file)
        for (line in reader.lines()) {
            let l = line.trimAscii()
            if (l.startsWith('version') && let Some(idx) <- l.indexOf('"')) {
                version = l[idx + 1 .. l.size - 1]
            } else if (l.startsWith('name') && let Some(idx) <- l.indexOf('"')) {
                name = l[idx + 1 .. l.size - 1]
            }
            if (!(version.isEmpty() || name.isEmpty())) {
                break
            }
        }
    }
    (version, if (name.isEmpty()) {
        dir.fileName
    } else {
        name
    })
}

private func banner(): String {
    let path = getWorkingDirectory().join('banner.txt')
    if(exists(path) && let banner <- entireFileText(path) && !banner.trimAscii().isEmpty()) {
        return banner
    }
#'
  _____                    __         .__
_/ ____\____  __ __  _____/  |______  |__| ____
\   __\/  _ \|  |  \/    \   __\__  \ |  |/    \
 |  | (  <_> )  |  /   |  \  |  / __ \|  |   |  \
 |__|  \____/|____/|___|  /__| (____  /__|___|  /
                        \/          \/        \/'#.removePrefix('\n')
}

private func appVersionModuleName(name: String): String {
    '${name}${APP_STATIC_RESOURCE_SUFFIX}'
}

private func genCode(name: String, version: String): String {
'''
package ${appVersionModuleName(name)}
import fountain::f_version.AppVersion
private let _ = AppVersion.set(#'${banner()}'#, '${name}', '${version}')
'''
}
