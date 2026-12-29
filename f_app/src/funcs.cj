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

internal func confirmTargetPath(args: Array<String>): Path {
    let path = if(args.size > 0 && !args[0].startsWith('-')){
        Path(args[0])
    }else{
        getWorkingDirectory()
    }
    if(!exists(path)){
        Directory.create(path)
    }
    canonicalize(path)
}
internal func directories(path: Path): (Path, Path) {
    if(path == getWorkingDirectory()){
        let p = Path('${path}/${path.fileName}')
        if(!exists(p)){
            Directory.create(p, recursive: true)
        }
        (path, p)
    }else{
        (getWorkingDirectory(), path)
    }
}
internal func entireFileText(path: Path): String {
    String.fromUtf8(File.readFrom(path))
}
internal func doInit(args: Array<String>, arg: String): (Int64, Path) {
    let workingDir = if(args.size > 0){
        var sub = ''
        for(arg in args where !isVersionText(arg)){
            sub = arg
            break
        }
        func pathReplace(){
            if(OS.current.isWindows){
                sub.replace('/', '\\')
            }else{
                sub.replace('\\', '/')
            }
        }
        let dir = if (sub.startsWith('/')){
            Path(pathReplace())
        }else if(sub.size > 0){
            getWorkingDirectory().join(pathReplace())
        }else{
            getWorkingDirectory()
        }
        dir
    }else{
        getWorkingDirectory()
    }
    if(!exists(workingDir)){
        Directory.create(workingDir, recursive: true)
    }
    let code = execute('cjpm', ['init', arg], workingDirectory: workingDir)
    (code, workingDir)
}
internal func addModule(dir: Path, module: String): (String, String, Path) {
    let tomlPath = dir.join('cjpm.toml')
    let moduleMember = ', "./${module}"]'
    let toml = entireFileText(tomlPath)
    if(!toml.contains(moduleMember) && let Some(membersIdx) <- toml.indexOf('members') && let Some(idx) <- toml.indexOf(']', membersIdx)) {
        let members = toml[membersIdx ..= idx]
        let newMembers = members.replaceLast(']', moduleMember).replace('[, ', '[')
        let newtoml = toml.replaceFirst(members, newMembers)
        File.writeTo(tomlPath, newtoml.unsafeBytes())
    }
    (toml, moduleMember, tomlPath)
}
internal func load(args: Array<String>, dynamic: Bool): (Path, ArrayList<() -> Initializer>) {
    let path = confirmTargetPath(args)
    let (ext, libPathName, delim) = match (OS.current) {
        case Windows => (".dll", 'Path', ';')
        case macOS => (".dylib", 'DYLD_FALLBACK_LIBRARY_PATH', ':')
        case _ => (".so", 'LD_LIBRARY_PATH', ':')
    }
    func extractPattern() {
        let p = Config.getDylibPattern()
        if ((p.startsWith("'") && p.endsWith("'")) || (p.startsWith('"') && p.endsWith('"'))) {
            return p[1..p.size - 1]
        }
        p
    }
    let toLoad = ArrayList<String>()
    func load(path: Path, pattern: Regex): Unit {
        Directory.walk(path) {
            fi =>
            log.debug{'scanning: ${fi.path}'}
            if (fi.isDirectory()) {
                load(fi.path, pattern)
            } else if (fi.path.fileName.endsWith(ext) && pattern.matches(fi.path.fileNameWithoutExtension)) {
                log.debug{"loading: ${fi.path}"}
                let dylibPath = fi.path.toString().replace(ext, '')
                if(dylibPath.endsWith(APP_STATIC_RESOURCE_SUFFIX)){
                    PackageInfo.load(dylibPath)
                }else{
                    toLoad.add(dylibPath)
                }
            }
            true
        }
    }
    if(dynamic){
        load(path, Regex('^lib.*(${extractPattern()}|.+${APP_STATIC_RESOURCE_SUFFIX}).*$'))
    }
    for(dylibPath in toLoad){
        PackageInfo.load(dylibPath)
    }
    let providers = InitializerCollection.initialize()
    ExitCallbacks.toExitGracefully()
    (path, providers)
}
