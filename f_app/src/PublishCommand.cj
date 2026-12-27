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

import std.random.Random

public class PublishCommand <: SubCommand {
    static init(){
        SubCommandMediator.register(PublishCommand())
    }
    private init(){}
    /**
     * 子命令名，即fboot <subcommand> 
     */
    public prop command: String {
        get(){
            'pub'
        }
    }
    private var version = ''
    private var bundleArgs = Array<String>()

    private func entireFile(path: Path): String {
        if(exists(path)){
            path |> File.readFrom |> String.fromUtf8
        }else{
            ''
        }
    }
    private func lines(path: Path): Iterator<String> {
        println('reading file ${path}...')
        entireFile(path).lines().filter{line => if(let l <- line.trimAscii()){
            l.size > 0 && !l.startsWith('#')
        }else{
            false
        }}
    }
    private func replaceVersion(){
        let dir = getWorkingDirectory()
        if(dir.toString().endsWith('fountain') && let ver <- dir.join('f_version/src/FountainVersion.cj') && exists(ver)){
            let code = Regex(#'\d+\.\d+\.\d+'#).replaceAll(ver |> File.readFrom |> String.fromUtf8, this.version)
            File.writeTo(ver, code.unsafeBytes())
        }
    }
    /**
     * 执行
     */
    public func exec(args: Array<String>): Int64 {
        let start = MonoTime.now()
        if(args.size >= 1){
            let reg = Regex(#'^\d+.\d+.\d+$'#)
            if(reg.matches(args[0])){
                this.version = args[0]
            }else{
                throw Exception('version must be specified and version must be like x.y.z, command line must be like fboot pub <x.y.z> [--skip-lint] [--skip-test]')
            }
            bundleArgs = if(args.size > 1 && args[1].startsWith('--')){
                Array<String>(args.size){i => 
                    if(i == 0){
                        'bundle'
                    }else{
                        args[i]
                    }
                }
            }else{
                ['bundle']
            }
        }else{
            throw Exception('version must be specified and command line must be like fboot pub <x.y.z> [--skip-lint] [--skip-test]')
        }
        replaceVersion()
        let selection = parseModulesSelection(Path('./.modules'))
        println('including modules: ${selection.includes}')
        println('excluding modules: ${selection.excludes}')
        // [include] 与 [exclude] 同时出现时，exclude 优先：从 include 里剔除后再发布
        let all = allModules(canonicalize('./'))
        let includes = resolveModulesSelection(selection, all)
        publish(includes, all)
        println('publish completed in ${MonoTime.now() - start}')
        0
    }
    private func extractCjpm(includes: HashSet<String>, modules: HashMap<String, Path>): HashMap<String, ModuleInfo> {
        let moduleInfos = HashMap<String, ModuleInfo>()
        for(m in includes){
            let cjpmLines = modules[m].join('cjpm.toml') |> this.lines
            var afterPublishing = false
            for(line in cjpmLines){
                println('extracting ${line} ...')
                if(line == '[workspace]'){
                    break
                }else if(Regex(#'^\s*"?organization"?\s*=\s*".+"\s*$'#).matches(line)){
                    let info = if(let Some(info) <- moduleInfos.get(m)){
                        info
                    }else{
                        let info = ModuleInfo()
                        moduleInfos[m] = info
                        info
                    }
                    info.organization = line.split('=')[1].trimAscii().replace('"', '').trimAscii()
                    if(info.organization.isEmpty()){
                        info.organization = 'default'
                    }
                    println('organization: ${info.organization}')
                }else if(line == '[dependencies]'){
                    afterPublishing = true
                }else if (afterPublishing && line.startsWith('[')){
                    afterPublishing = false
                }else if(afterPublishing){
                    let kv = line.split('=')
                    var dep = kv[0].trimAscii()
                    if(dep.startsWith('"') && dep.endsWith('"')){
                        dep = dep[1 .. dep.size - 1]
                    }
                    if(let Some(index) <- dep.indexOf('::')){
                        dep = dep[index + 2 ..]
                    }
                    if(!modules.contains(dep)){
                        continue
                    }
                    if(!includes.contains(dep)){
                        throw Exception('module ${m} is to publish, but it dependences a module ${dep} which is not contained in [include]')
                    }
                    if(let Some(info) <- moduleInfos.get(dep)){
                        info.dependenced++
                    }else{
                        let info = ModuleInfo()
                        info.dependenced = 1
                        moduleInfos[dep] = info
                    }//被依赖模块的依赖数+1
                    if(m == dep){
                        throw Exception('module ${m} is to be published, but it depends on itself')
                    }
                    if(let Some(info) <- moduleInfos.get(m)){//添加当前模块依赖的模块列表
                        info
                    }else{
                        let info = ModuleInfo()
                        moduleInfos[m] = info
                        info
                    }.dependencing.add(dep)
                    println('dependency: ${m} depends on ${dep}')
                }
            }
        }
        moduleInfos
    }
    private func populateQueue(includes: HashSet<String>): ArrayQueue<String> {
        let q = ArrayQueue<String>(includes.size)
        for(m in includes){
            q.add(m)
        }
        q
    }
    
    private func replaceDependencies(path: Path, organization: String, all: HashMap<String, Path>, dependencyVersions: HashMap<String, String>, dry: Bool){
        let cjpmPath = path.join('cjpm.toml')
        var cjpmContent = String.fromUtf8(File.readFrom(cjpmPath))
        cjpmContent = Regex(#'\s+version\s*=\s*"(.+)"'#).replace(cjpmContent, '\n  version = "${version}"')
        println('cjpm.toml: ${cjpmPath}')
        println(cjpmContent)
        println('========================================')
        if(!dry){
            File.writeTo(cjpmPath, cjpmContent.unsafeBytes())
            if(let cjpmBak <- path.join('cjpm.toml.bak') && !exists(cjpmBak)){
                copy(cjpmPath, to: cjpmBak, overwrite: false)
            }
        }
        let regexGen = StringGenerator()
        for(m in all.keys()){
            if(regexGen.size > 0){
                regexGen.append('|')
            }
            regexGen.append(m)
        }
        let moduleRegex = Regex('^\\s*"?(${organization}::)?(${regexGen})"?\\s*=\\s*\\{.*(path|git)\\s*=\\s*".+".*\\}\\s*$')
        let depreg = Regex('\\{.*(path|git)\\s*=\\s*".+".*\\}')
        let replaced = StringGenerator()
        for(line in this.lines(cjpmPath)){
            let replacedLine = if(moduleRegex.matches(line)){
                let target = dependencyTargetVersion(line, dependencyVersions, this.version)
                depreg.replaceAll(line, '"${target}"')
            }else{
                line
            }
            println('dependencing_replaced: ${line} -> ${replacedLine}')
            replaced.appendUnixNewLine(replacedLine)
        }
        println('dependencing_replaced: ${cjpmPath}')
        println(replaced)
        println('=============================================')
        if(!dry){
            File.writeTo(cjpmPath, replaced.toString().unsafeBytes())
        }
    }
    private func checkLoop<T>(action: String, fn: () -> ?T): T {
        var a = 0
        var b = 1
        var waited = 0
        var result = None<T>
        while(result.isNone()){
            let next = Random().nextInt64(b) + 1
            println('waiting for ${action} waited ${Duration.second * waited}, to check again after ${Duration.second * next} from ${DateTime.now()}')
            sleep(Duration.second * next)
            waited += next
            let tmp = a + b
            a = b
            b = tmp
            result = fn()
        }
        result.getOrThrow()
    }
    private func checkPublished(organization: String, module: String, once: Bool): Bool {
        let url = 'https://pkg.cangjie-lang.cn/v1/artifact/getPackageMetadata?group=${organization}&moduleName=${module}&version=${version}'
        println('checking published ${organization}::${module} ...; url: ${url}; once: ${once}')
        checkLoop<Bool>('${organization}::${module} to be published...'){
            var tls = TlsClientConfig()
            tls.verifyMode = TrustAll
            let client = ClientBuilder().tlsConfig(tls).build()
            try{
                let resp = client.get(url)
                let body = StringReader(resp.body).readToEnd()
                let json = JsonValue.fromStr(body).asObject()
                let code = (json.get('code')?.asInt().toInt64()) ?? 0
                let msg = (json.get('msg')?.asString().value) ?? ''
                println('check url response - code: ${code}, msg: ${msg}')
                if(code == 200 && msg == 'success'){
                    launch('cjpm', ['install', '${organization}::${module}-${version}'])
                    return true
                }else if(once){
                    return false
                }
            }catch(e: Exception){
                e.printStackTrace()
            }finally{
                client.close()
            }
            None<Bool>
        }
    }
    /**
     * 查询中心仓中某模块的最新已发布版本；返回 None 表示中心仓尚无该模块。
     * 网络/解析异常按斐波那契退避重试。
     */
    private func latestPublishedVersion(organization: String, module: String): Option<String> {
        let url = 'https://pkg.cangjie-lang.cn/v1/artifact/getPackageMetadata?group=${organization}&moduleName=${module}'
        println('querying latest published version of ${organization}::${module} ...; url: ${url}')
        checkLoop<Option<String>>('querying ${organization}::${module} ...'){
            var tls = TlsClientConfig()
            tls.verifyMode = TrustAll
            let client = ClientBuilder().tlsConfig(tls).build()
            try{
                let resp = client.get(url)
                let body = StringReader(resp.body).readToEnd()
                let json = JsonValue.fromStr(body).asObject()
                let code = (json.get('code')?.asInt().toInt64()) ?? 0
                let msg = (json.get('msg')?.asString().value) ?? ''
                println('query url response - code: ${code}, msg: ${msg}')
                if(code == 200 && msg == 'success'){
                    let dataObj = json.get('data')?.asObject()
                    let latest = if (let Some(obj) <- dataObj) {
                        match (obj.get('version')) {
                            case Some(v) => v.asString().value
                            case None => ''
                        }
                    } else {
                        ''
                    }
                    return Some(if(latest.isEmpty()){ None<String> } else { Some(latest) })
                }else if(code == 600009){
                    return Some(None<String>)
                }
            }catch(e: Exception){
                e.printStackTrace()
            }finally{
                client.close()
            }
            None<Option<String>>
        }
    }
    /**
     * 产出本次发布计划：候选集按 `.modules` 选定（即 includes），其中中心仓已有且自上一发布版本
     * 未变更的模块跳过，其余打包发布。同时给出每个内部依赖在发布模块 cjpm.toml 中应写入的版本：
     * 本次发布的依赖写当前发布版本，跳过的依赖写它在中心仓的最新已发布版本。
     */
    private func planPublishModules(includes: HashSet<String>, moduleInfos: HashMap<String, ModuleInfo>): (PublishPlan, HashMap<String, String>) {
        let root = canonicalize('./')
        let rootModule = root.fileName
        let tags = gitTags(root)
        let changedCache = HashMap<String, Option<HashSet<String>>>()
        // 基准是该模块在中心仓的最新已发布版本（不是 git 上一个 release tag）：
        // 未变更而被跳过的模块在中心仓可能还停留在更早的版本，diff 要从那个版本算起。
        let changedSince = {module: String, centerVersion: String =>
            if (let Some(tag) <- findReleaseTag(tags, centerVersion)) {
                println('checking ${module} changed since center version ${centerVersion} (tag ${tag}) ...')
                let changed = if (let Some(cached) <- changedCache.get(tag)) {
                    cached
                } else {
                    let computed = gitChangedModules(root, tag, includes, rootModule)
                    changedCache[tag] = computed
                    computed
                }
                match (changed) {
                    case Some(modules) => modules.contains(module)
                    case None => true
                }
            } else {
                println('no release tag found for ${module} center version ${centerVersion}; treat as changed')
                true
            }
        }
        let centerCache = HashMap<String, Option<String>>()
        let latestPublished = {module: String =>
            if (let Some(cached) <- centerCache.get(module)) {
                cached
            } else {
                let organization = if (let Some(info) <- moduleInfos.get(module)) {
                    info.organization
                } else {
                    'default'
                }
                let version = latestPublishedVersion(organization, module)
                centerCache[module] = version
                version
            }
        }
        let dependencies = HashMap<String, ArrayList<String>>()
        for ((module, info) in moduleInfos) {
            dependencies[module] = info.dependencing
        }
        let plan = planPublish(includes, dependencies, latestPublished, changedSince)
        let dependencyVersions = resolveDependencyVersions(includes, plan.toPublish, latestPublished, this.version)
        (plan, dependencyVersions)
    }
    private func publish(includes: HashSet<String>, all: HashMap<String, Path>): Unit {
        let pout = getStdOut()
        let moduleInfos = extractCjpm(includes, all)
        let (plan, dependencyVersions) = planPublishModules(includes, moduleInfos)
        println('modules to publish (${plan.toPublish.size}): ${plan.toPublish}')
        println('modules skipped (${plan.skipped.size}): ${plan.skipped}')
        let q = populateQueue(includes)
        while(let Some(m) <- q.remove()){
            if(let Some(info) <- moduleInfos.get(m)) {
                if (!plan.toPublish.contains(m)) {
                    moduleInfos.remove(m)
                    continue
                }
                let path = all[m]
                let lastFail = Box<MonoTime>(MonoTime.now())
                func pub(dry: Bool){
                    for(d in info.dependencing where moduleInfos.contains(d)){
                        println('to publish ${info.organization}::${m} after ${d}')
                        q.add(m)
                        return
                    }
                    println('publishing ${info.organization}::${m} ...')
                    replaceDependencies(path, info.organization, all, dependencyVersions, dry)
                    try{
                        cjpm(path, 'cjpm clean success', ['clean'], dry)
                        removeIfExists(path.join('cjpm.lock'))
                        let nodep = Box<String>('')
                        var success = cjpm(path, 'cjpm bundle success', bundleArgs, dry)
                        if(success){
                            success = cjpm(path, 'cjpm publish success', ['publish'], dry)
                        }
                        if(nodep.value != '' && let now <- MonoTime.now() && now - lastFail.value >= Duration.minute){
                            lastFail.value = now
                            cjpm(path, '', ['install', nodep.value], dry)
                        }
                        if(!success){
                            throw Exception('to publish ${m} failed')
                        }
                    }finally{
                        if(!dry){
                            let cjpmBakPath = path.join('cjpm.toml.bak')
                            if(exists(cjpmBakPath)){
                                rename(cjpmBakPath, to: path.join('cjpm.toml'), overwrite: true)
                            }
                        }
                    }
                    if(info.dependenced > 0){
                        checkPublished(info.organization, m, dry)
                    }
                    moduleInfos.remove(m)
                }
                let published = checkPublished(info.organization, m, true)
                checkLoop<Unit>('doing pub ${info.organization}::${m} ...'){
                    try{
                        pub(published)
                        return ()
                    }catch(e: Exception){
                        e.printStackTrace()
                        return None<Unit>
                    }
                }
            }else{
                throw Exception('unreachable if no bug on module ${m}')
            }
        }
    }
    private func removeModule(line: String): Bool{
        if (line.startsWith('Error: ') && line.endsWith("cjpm.toml' does not exist")) {
            let start = line.indexOf("'").getOrThrow() + 1
            let end = line.indexOf('cjpm.toml').getOrThrow() - 1
            removeIfExists(Path(line[start..end]), recursive: true)
            return true
        }
        false
    }
    private func cjpm(path: Path, successLine: String, args: Array<String>, dry: Bool): Bool {
        println('running "cjpm ${String.join(args, delimiter: ' ')}" in ${path} ...')
        println('')
        if(dry){
            return true
        }
        let p = launch('cjpm', args, workingDirectory: path, stdOut: Pipe, stdErr: Pipe)
        let cmdout = StringReader(p.stdOutPipe)
        let cmderr = StringReader(p.stdErrPipe)
        let stdOutFuture = spawn{
            var success = false
            for(line in cmdout.lines()){
                println(line)
                if (line == successLine) {
                    success = true
                }
            }
            success
        }
        let stdErrFuture = spawn{
            var removed = false
            for(line in cmderr.lines()){
                println(line)
                if(removeModule(line)){
                    removed = true
                }
            }
            removed
        }
        try{
            if(stdOutFuture.get()){
                return true
            }
        }catch(e: Exception){
            e.printStackTrace()
        }
        try{
            if(stdErrFuture.get()){
                return cjpm(path, successLine, args, dry)
            }
        }catch(e: Exception){
            e.printStackTrace()
        }
        false
    }
}

public class ModuleInfo{
    public var dependenced: Int64 = 0//当前模块被依赖的次数
    public var organization: String = 'default'//当前模块的所属组织
    public let dependencing = ArrayList<String>()
}