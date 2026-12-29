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

/** `fboot version x.y.z` 的版本号校验：必须是 `主.次.修订` 三段数字。 */
internal func isVersionText(v: String): Bool {
    Regex(#'^\d+\.\d+\.\d+$'#).matches(v)
}

/** `fboot version x.y.z [msg]` 生成的提交信息；`tag` 作为第二个参数时不算用户信息。 */
internal func versionCommitMessage(args: Array<String>, v: String): String {
    if (args.size > 1 && args[1] != 'tag') {
        "${args[1]}, version: ${v}"
    } else {
        "Some codes were changed, version: ${v}"
    }
}

public class VersionCommand <: SubCommand {
    static init(){
        SubCommandMediator.register(VersionCommand())
    }
    private init(){}
    /**
     * 子命令名，即fboot <subcommand>
     */
    public prop command: String {
        get(){
            'version'
        }
    }
    /**
     * 执行
     */
    public func exec(args: Array<String>): Int64 {
        if (args.size == 0) {
            stdOut.writeln(FountainVersion)
            return 0
        }
        stdOut.writeln('project is going to be committed, after editing version. Please confirm git has been installed and can be operated without password.')
        let v = args[0]
        if (v.isEmpty()) {
            stdOut.writeln('current version is ${FountainVersion}. To execute fboot version x.y.z, if you want to edit version.')
        } else if (isVersionText(v)) {
            var code = execute('git', ['pull'])
            if (code != 0) {
                return code
            }
            let versionRegex = Regex(#'^\s*version\s*=\s*"(\d+\.)+\d+"$'#)
            let cjcVersionRegex = Regex(#'^\s*cjc-version\s*=\s*"(\d+\.)+\d+"$'#)
            func walk(path: Path): Unit {
                Directory.walk(path){fi =>
                    if(fi.isDirectory()){
                        walk(fi.path)
                    }else if(fi.path.fileName == 'cjpm.toml'){
                        let tomlPath = fi.path
                        let reader = StringReader(ByteBuffer(File.readFrom(tomlPath)))
                        let toml = StringGenerator()
                        for (line in reader.lines()) {
                            func genLine(){
                                if (versionRegex.matches(line)) {
                                    return '  version = "${v}"'
                                }else if (cjcVersionRegex.matches(line)) {
                                    try{
                                        if(let (code, stdout, _) <- executeWithOutput('cjc', ['-v']) && code == 0){
                                            let cjcv = String.fromUtf8(stdout).split('\n')[0].replace('Cangjie Compiler: ', '').replace(' (cjnative)', '').replace('\r', '').trimAscii()
                                            return '  cjc-version = "${cjcv}"'
                                        }
                                    }catch(e: Exception){
                                        log.warn('error occurred on cjc -v', e)
                                    }
                                }
                                line
                            }
                            toml.appendUnixNewLine(genLine())
                        }
                        File.writeTo(tomlPath, toml.unsafeBytes())
                    }
                    true
                }
            }
            walk(getWorkingDirectory())
            replaceVersion(v)
            code = execute('git', ['add', '.'])
            if(code != 0){
                return code
            }
            var msg = versionCommitMessage(args, v)
            code = execute('git', ['commit', '-m', msg])
            if (code != 0) {
                return code
            }

            let tagmsg = if(args.size > 2 && args[2] == 'tag'){
                args[2 ..]
            } else if (args.size > 1 && args[1] == 'tag') {
                args[1 ..]
            } else {
                Array<String>()
            }
            if (tagmsg.size > 0) {
                msg += if (tagmsg.size > 1) {
                    '\n${v}'
                } else {
                    ''
                }
                code = if (msg.size == 0) {
                    execute('git', ['tag', 'release-${v}'])
                } else{
                    execute('git', ['tag', '-a', 'release-${v}', '-m', msg.toString()])
                }
                if (code != 0) {
                    if (msg.size == 0) {
                        stdOut.writeln('git tag release-${v} FAILED, git push is to be executed.')
                    } else {
                        stdOut.writeln('git tag -a release-${v} -m ${msg} FAILED, git push is to be executed.')
                    }
                    return code
                }
            }
            code = execute('git', ['push'])
            if (code != 0) {
                stdOut.writeln('git push FAILED')
                return code
            }
            execute('git', ['push', 'origin', 'release-${v}'])
        } else {
            stdOut.writeln('Format of version must be x.y.z, but ${v} was specified.')
        }
        0
    }
    private func replaceVersion(version: String) {
        let workingDir = getWorkingDirectory()
        stdOut.writeln('fboot replace version ${workingDir} ${version}')
        let fountainPath =
        match(workingDir.fileName) {
            case 'fountain' =>
            workingDir
            case 'fboot' =>
            workingDir.parent
            case _ =>
            stdOut.writeln('working directory ${workingDir} is not path of project fountain')
            return
        }
        if(!version.isEmpty()) {
            let appPath = fountainPath.join('f_version/src/FountainVersion.cj')
            var code = entireFileText(appPath)
            code = Regex(#'fountain\((\d+\.)+\d+\)'#).replaceAll(code, 'fountain(${version})')
            code = Regex(#'release-(\d+\.)+\d+'#).replaceAll(code, 'release-${version}')
            File.writeTo(appPath, code.unsafeBytes())
        }
    }
}
