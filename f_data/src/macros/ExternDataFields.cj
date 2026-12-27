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
macro package fountain::f_data.macros

import std.ast.*
import std.collection.*
import std.fs.*
import std.env.*
import std.process.*
import fountain::f_macros.*
public import fountain::f_data.*
import fountain::f_toml.*
import fountain::f_cjrepo.base.*
import fountain::f_cjrepo.client.*

public import fountain::f_macros.*

private class DepSpec {
    public var kind: String = ""
    public var path: String = ""
    public var git: String = ""
    public var branch: String = ""
    public var tag: String = ""
    public var commitId: String = ""
    public var version: String = ""
}

private class ClassInfo {
    public ClassInfo(public let moduleKey: String, public let packageName: String, public let name: String,
        public let decl: ClassDecl, public let typeArgs: ArrayList<String>) {}
}

private class ModuleIndex {
    public ModuleIndex(public let moduleKey: String, public let root: Path, public let srcRoot: Path) {}
    public let classes = ArrayList<ClassInfo>()
    public let byName = HashMap<String, ArrayList<ClassInfo>>()
}

private class ProjectInfo {
    public ProjectInfo(public let root: Path, public let moduleKey: String, public let srcRoot: Path) {}
    public let deps = HashMap<String, DepSpec>()
    public let modules = HashMap<String, ModuleIndex>()
}

private class TargetPattern {
    public TargetPattern(public let moduleKey: String, public let packageName: String, public let className: String,
        public let typeArgs: ArrayList<String>) {}
}

private class TypeNameRef {
    public TypeNameRef(public let simple: String, public let moduleKey: ?String, public let packageName: ?String,
        public let typeArgs: ArrayList<String>) {}
}

private let BUILTIN_TYPES: HashSet<String> = HashSet<String>([
    "Int8", "Int16", "Int32", "Int64", "UInt8", "UInt16", "UInt32", "UInt64", "IntNative", "UIntNative",
    "Float16", "Float32", "Float64", "Bool", "Rune", "String", "Unit", "Nothing", "Any", "Object", "Byte",
    "Array", "ArrayList", "HashMap", "LinkedHashMap", "TreeMap", "ConcurrentHashMap", "HashSet", "TreeSet",
    "LinkedHashSet", "List", "Set", "Map", "Option", "DateTime", "Duration", "Decimal", "BigInt", "Box",
    "Data", "DataAny", "DataBool", "DataReal", "DataString", "DataNone", "DataUnit", "DataObject", "DataDict",
    "DataList", "DataJsonObject", "DataJsonArray", "DataFields", "ObjectData", "JsonValue", "JsonObject"
])

public macro ExternDataFields(input: Tokens): Tokens {
    let patterns = parsePatterns(input)
    if (patterns.isEmpty()) {
        diagReport(ERROR, input, "ExternDataFields requires at least one type pattern", "")
        throw DataException("ExternDataFields requires at least one type pattern")
    }
    let project = loadProject(input)
    let q = ArrayQueue<ClassInfo>()
    let visited = HashSet<String>()
    let extensions = ArrayList<Tokens>()

    func keyOf(info: ClassInfo): String {
        if (info.typeArgs.isEmpty()) {
            return "${info.moduleKey}.${info.packageName}.${info.name}"
        }
        let sb = StringGenerator()
        sb.append("${info.moduleKey}.${info.packageName}.${info.name}<")
        for (i in 0 .. info.typeArgs.size) {
            if (i > 0) {
                sb.append(",")
            }
            sb.append(info.typeArgs[i])
        }
        sb.append(">")
        sb.toString()
    }

    func enqueue(cls: ClassInfo, typeArgs: ArrayList<String>): Unit {
        let info = ClassInfo(cls.moduleKey, cls.packageName, cls.name, cls.decl, typeArgs)
        let key = keyOf(info)
        if (!visited.contains(key)) {
            visited.add(key)
            q.add(info)
        }
    }

    for (pattern in patterns) {
        let moduleIndex = resolveModule(project, pattern.moduleKey, input)
        var found = false
        for (ci in moduleIndex.classes) {
            if (ci.packageName == pattern.packageName &&
                (pattern.className == "*" || ci.name == pattern.className)) {
                found = true
                if (pattern.className == "*") {
                    if (!ci.decl.isGenericDecl) {
                        enqueue(ci, ArrayList<String>())
                    }
                } else if (ci.decl.isGenericDecl && pattern.typeArgs.isEmpty()) {
                    diagReport(ERROR, input,
                        "generic class '${pattern.packageName}.${ci.name}' requires type arguments, e.g. ${ci.name}<Int64>", "")
                    throw DataException("generic class requires type arguments")
                } else if (!ci.decl.isGenericDecl && !pattern.typeArgs.isEmpty()) {
                    diagReport(ERROR, input,
                        "class '${pattern.packageName}.${ci.name}' is not generic and takes no type arguments", "")
                    throw DataException("non-generic class with type arguments")
                } else {
                    enqueue(ci, pattern.typeArgs)
                }
            }
        }
        if (!found) {
            if (pattern.className != "*") {
                diagReport(ERROR, input,
                    "class '${pattern.packageName}.${pattern.className}' not found in module '${pattern.moduleKey}'", "")
                throw DataException("class not found")
            }
        }
    }

    while (let Some(info) <- q.remove()) {
        let subst = buildSubstitution(info, input)
        let fields = collectFieldsWithParents(project, info, input, HashSet<String>(), subst)
        extensions.add(generateRegistration(info, fields))
        let moduleIndex = resolveModule(project, info.moduleKey, input)
        func processTypeRef(ref: TypeNameRef): Unit {
            if (!BUILTIN_TYPES.contains(ref.simple)) {
                var target: ?ClassInfo = None
                var depModule = info.moduleKey
                if (let Some(mk) <- ref.moduleKey) {
                    depModule = mk
                    let targetPackage = ref.packageName ?? ""
                    if (depModule == project.moduleKey) {
                        let idx = resolveProjectModule(project, project.moduleKey)
                        for (ci in idx.classes) {
                            if (ci.name == ref.simple && ci.packageName == targetPackage) {
                                target = ci
                                break
                            }
                        }
                    } else if (project.deps.contains(depModule)) {
                        let idx = resolveModule(project, depModule, input)
                        for (ci in idx.classes) {
                            if (ci.name == ref.simple && ci.packageName == targetPackage) {
                                target = ci
                                break
                            }
                        }
                    }
                } else {
                    for (ci in moduleIndex.byName.get(ref.simple) ?? ArrayList<ClassInfo>()) {
                        target = ci
                        depModule = ci.moduleKey
                        break
                    }
                    if (target.isNone()) {
                        for ((mk, midx) in project.modules) {
                            for (ci in midx.byName.get(ref.simple) ?? ArrayList<ClassInfo>()) {
                                target = ci
                                depModule = mk
                                break
                            }
                            if (target.isSome()) {
                                break
                            }
                        }
                    }
                    if (target.isNone()) {
                        for ((depKey, _) in project.deps) {
                            if (project.modules.contains(depKey)) {
                                continue
                            }
                            try {
                                let idx = resolveModule(project, depKey, input)
                                for (ci in idx.byName.get(ref.simple) ?? ArrayList<ClassInfo>()) {
                                    target = ci
                                    depModule = depKey
                                    break
                                }
                            } catch (_: Exception) {
                                continue
                            }
                            if (target.isSome()) {
                                break
                            }
                        }
                    }
                }
                if (let Some(ci) <- target) {
                    // 规则：org::mod 不是当前正在编译的项目，或与指定类型同模块，认为未实现 DataFields
                    if (depModule != project.moduleKey || depModule == info.moduleKey) {
                        if (ci.decl.isGenericDecl) {
                            if (!ref.typeArgs.isEmpty()) {
                                enqueue(ci, ref.typeArgs)
                            }
                        } else {
                            enqueue(ci, ArrayList<String>())
                        }
                    }
                }
            }
            // 集合/Option/泛型类的类型实参也要入队（如 ArrayList<Plain>、?Plain、Wrap<Option<Plain>>）
            for (arg in ref.typeArgs) {
                for (sub in scanTypeNames(arg)) {
                    processTypeRef(sub)
                }
            }
        }
        for (field in fields) {
            for (ref in scanTypeNames(field.typeTokens.toString())) {
                processTypeRef(ref)
            }
        }
    }

    if (extensions.isEmpty()) {
        diagReport(ERROR, input, "ExternDataFields did not match any class", "")
        throw DataException("ExternDataFields did not match any class")
    }
    var result = quote()
    for (i in 0 .. extensions.size) {
        if (i > 0) {
            result += `nl`
        }
        result += extensions[i]
    }
    result
}

private func parsePatterns(input: Tokens): ArrayList<TargetPattern> {
    let raw = ArrayList<String>()
    var cur = StringGenerator()
    var braceDepth = 0
    var angleDepth = 0
    for (token in input) {
        if (token.kind == COMMENT) {
            continue
        }
        if (token.kind == NL) {
            if (braceDepth == 0 && angleDepth == 0 && cur.size > 0) {
                raw.add(cur.toString())
                cur = StringGenerator()
            }
            continue
        }
        if (token.kind == COMMA && braceDepth == 0 && angleDepth == 0) {
            if (cur.size > 0) {
                raw.add(cur.toString())
                cur = StringGenerator()
            }
            continue
        }
        let v = token.value
        if (v == "{") {
            braceDepth++
        } else if (v == "}") {
            if (braceDepth > 0) {
                braceDepth--
            }
        } else if (v == "<") {
            angleDepth++
        } else if (v == ">") {
            if (angleDepth > 0) {
                angleDepth--
            }
        } else if (v == ">>") {
            angleDepth -= 2
            if (angleDepth < 0) {
                angleDepth = 0
            }
        }
        cur.append(v)
    }
    if (cur.size > 0) {
        raw.add(cur.toString())
    }
    let result = ArrayList<TargetPattern>()
    for (item in raw) {
        let entry = item.trimAscii()
        if (entry.isEmpty()) {
            continue
        }
        for (p in parsePatternEntry(entry, input)) {
            result.add(p)
        }
    }
    result
}

private func findTopLevelPair(s: String, first: UInt8, second: UInt8): Int64 {
    var depth = 0
    var i = 0
    let n = s.size
    while (i < n) {
        let c = s[i]
        if (c == b'<') {
            depth++
        } else if (c == b'>') {
            if (depth > 0) {
                depth--
            }
        } else if (c == first && i + 1 < n && s[i + 1] == second && depth == 0) {
            return i
        }
        i++
    }
    -1
}

private func findTopLevelChar(s: String, target: UInt8): Int64 {
    var depth = 0
    var i = 0
    let n = s.size
    while (i < n) {
        let c = s[i]
        if (c == b'<') {
            depth++
        } else if (c == b'>') {
            if (depth > 0) {
                depth--
            }
        } else if (c == target && depth == 0) {
            return i
        }
        i++
    }
    -1
}

private func findLastTopLevelChar(s: String, target: UInt8): Int64 {
    var depth = 0
    var i = 0
    var found: Int64 = -1
    let n = s.size
    while (i < n) {
        let c = s[i]
        if (c == b'<') {
            depth++
        } else if (c == b'>') {
            if (depth > 0) {
                depth--
            }
        } else if (c == target && depth == 0) {
            found = i
        }
        i++
    }
    found
}

private func splitTopLevel(s: String, sep: UInt8): ArrayList<String> {
    let result = ArrayList<String>()
    var start = 0
    var i = 0
    var angle = 0
    var paren = 0
    let n = s.size
    while (i < n) {
        let c = s[i]
        if (c == b'<') {
            angle++
        } else if (c == b'>') {
            if (angle > 0) {
                angle--
            }
        } else if (c == b'(') {
            paren++
        } else if (c == b')') {
            if (paren > 0) {
                paren--
            }
        } else if (c == sep && angle == 0 && paren == 0) {
            result.add(s[start .. i])
            start = i + 1
        }
        i++
    }
    result.add(s[start .. n])
    result
}

private func parseGenericSpec(spec: String, input: Tokens): (String, ArrayList<String>) {
    let args = ArrayList<String>()
    let lt = spec.indexOf("<") ?? -1
    if (lt < 0) {
        return (spec.trimAscii(), args)
    }
    let name = spec[0 .. lt].trimAscii()
    if (name.isEmpty() || !spec.endsWith(">")) {
        diagReport(ERROR, input, "invalid generic type '${spec}'", "")
        throw DataException("invalid generic type")
    }
    let inner = spec[lt + 1 .. spec.size - 1]
    for (arg in splitTopLevel(inner, b',')) {
        let trimmed = arg.trimAscii()
        if (trimmed.isEmpty()) {
            diagReport(ERROR, input, "invalid generic type '${spec}': empty type argument", "")
            throw DataException("invalid generic type")
        }
        args.add(trimmed)
    }
    (name, args)
}

private func parsePatternEntry(entry: String, input: Tokens): ArrayList<TargetPattern> {
    let result = ArrayList<TargetPattern>()
    let scope = findTopLevelPair(entry, b':', b':')
    let moduleKey: String
    let tail: String
    if (scope >= 0) {
        let rest = entry[scope + 2 .. entry.size]
        let dot = findTopLevelChar(rest, b'.')
        if (dot <= 0) {
            diagReport(ERROR, input, "invalid type pattern '${entry}': missing package", "")
            throw DataException("invalid type pattern")
        }
        moduleKey = entry[0 .. scope + 2 + dot]
        tail = rest[dot + 1 .. rest.size]
    } else {
        let dot = findTopLevelChar(entry, b'.')
        if (dot <= 0) {
            diagReport(ERROR, input, "invalid type pattern '${entry}': expected org::mod.pkg.Class or mod.pkg.Class", "")
            throw DataException("invalid type pattern")
        }
        moduleKey = entry[0 .. dot]
        tail = entry[dot + 1 .. entry.size]
    }
    let brace = findTopLevelChar(tail, b'{')
    if (brace >= 0) {
        var prefix = tail[0 .. brace]
        if (prefix.endsWith(".")) {
            prefix = prefix[0 .. prefix.size - 1]
        }
        let close = tail.lastIndexOf("}") ?? tail.size
        let inner = tail[brace + 1 .. close]
        let packageName = if (prefix.isEmpty()) {
            moduleKey
        } else {
            "${moduleKey}.${prefix}"
        }
        for (nameSpec in splitTopLevel(inner, b',')) {
            let trimmed = nameSpec.trimAscii()
            if (trimmed.isEmpty()) {
                continue
            }
            let (className, typeArgs) = parseGenericSpec(trimmed, input)
            result.add(TargetPattern(moduleKey, packageName, className, typeArgs))
        }
    } else {
        let dot = findLastTopLevelChar(tail, b'.')
        var packageName = moduleKey
        var classSpec = tail.trimAscii()
        if (dot >= 0) {
            let prefix = tail[0 .. dot]
            if (!prefix.isEmpty()) {
                packageName = "${moduleKey}.${prefix}"
            }
            classSpec = tail[dot + 1 .. tail.size].trimAscii()
        }
        if (classSpec.isEmpty()) {
            diagReport(ERROR, input, "invalid type pattern '${entry}'", "")
            throw DataException("invalid type pattern")
        }
        let (className, typeArgs) = parseGenericSpec(classSpec, input)
        result.add(TargetPattern(moduleKey, packageName, className, typeArgs))
    }
    result
}

private func genericParamNames(decl: ClassDecl): ArrayList<String> {
    let result = ArrayList<String>()
    if (!decl.isGenericDecl) {
        return result
    }
    for (t in decl.genericParam.parameters) {
        if (t.kind == IDENTIFIER) {
            result.add(t.value)
        }
    }
    result
}

private func lexTypeArg(text: String): Tokens {
    let lexed = cangjieLex(text)
    var result = quote()
    for (t in lexed) {
        if (t.kind == NL || t.kind == COMMENT || t.kind == END) {
            continue
        }
        result = result + t
    }
    simplifyTypeTokens(result)
}

/** 生成代码中的类型只能使用简单名（调用方已导入），去掉 `org::mod.pkg.` 前缀。 */
private func simplifyTypeTokens(tokens: Tokens): Tokens {
    var result = quote()
    var i = 0
    while (i < tokens.size) {
        let t = tokens[i]
        if (t.kind == IDENTIFIER) {
            var last = t
            var j = i + 1
            while (j + 1 < tokens.size &&
                (tokens[j].kind == DOT || tokens[j].kind == DOUBLE_COLON) &&
                tokens[j + 1].kind == IDENTIFIER) {
                last = tokens[j + 1]
                j += 2
            }
            result = result + last
            i = j
        } else {
            result = result + t
            i++
        }
    }
    result
}

private func buildSubstitution(info: ClassInfo, input: Tokens): HashMap<String, Tokens> {
    let subst = HashMap<String, Tokens>()
    if (!info.decl.isGenericDecl) {
        return subst
    }
    let params = genericParamNames(info.decl)
    if (params.size != info.typeArgs.size) {
        diagReport(ERROR, input,
            "generic class '${info.name}' expects ${params.size} type argument(s), got ${info.typeArgs.size}", "")
        throw DataException("generic arity mismatch")
    }
    for (i in 0 .. params.size) {
        subst[params[i]] = lexTypeArg(info.typeArgs[i])
    }
    subst
}

private func classTypeTokensOf(info: ClassInfo): Tokens {
    if (info.typeArgs.isEmpty()) {
        return quote($(Token(IDENTIFIER, info.name)))
    }
    let sb = StringGenerator()
    sb.append(info.name)
    sb.append("<")
    for (i in 0 .. info.typeArgs.size) {
        if (i > 0) {
            sb.append(", ")
        }
        sb.append(info.typeArgs[i])
    }
    sb.append(">")
    lexTypeArg(sb.toString())
}

private func substituteTypeTokens(tokens: Tokens, subst: HashMap<String, Tokens>): Tokens {
    if (subst.isEmpty()) {
        return tokens
    }
    var result = quote()
    var prev = ""
    for (t in tokens) {
        if (t.kind == IDENTIFIER && subst.contains(t.value) && prev != "." && prev != "::") {
            result = result + subst.get(t.value).getOrThrow()
        } else {
            result = result + t
        }
        prev = t.value
    }
    result
}

private func findProjectToml(): Path {
    var dir = getWorkingDirectory()
    while (true) {
        let candidate = dir.join("cjpm.toml")
        if (exists(candidate)) {
            return candidate
        }
        let parent = dir.parent
        if (parent.toString() == dir.toString()) {
            break
        }
        dir = parent
    }
    throw DataException("cannot find cjpm.toml from current directory")
}

private func tomlString(table: TomlTable, key: String): String {
    match (table.get(key)) {
        case Some(TomlValue.StringValue(v)) => v
        case _ => ""
    }
}

private func compileDepSpec(value: TomlValue): DepSpec {
    let spec = DepSpec()
    match (value) {
        case TomlValue.StringValue(v) =>
            spec.kind = "repo"
            spec.version = v
        case TomlValue.TableValue(t) =>
            if (let Some(TomlValue.StringValue(p)) <- t.get("path")) {
                spec.kind = "path"
                spec.path = p
            } else if (let Some(TomlValue.StringValue(g)) <- t.get("git")) {
                spec.kind = "git"
                spec.git = g
                spec.branch = tomlString(t, "branch")
                spec.tag = tomlString(t, "tag")
                spec.commitId = tomlString(t, "commitId")
            } else {
                spec.kind = "repo"
                spec.version = tomlString(t, "version")
            }
        case _ => ()
    }
    spec
}

private func loadProject(input: Tokens): ProjectInfo {
    let tomlPath = findProjectToml()
    let root = tomlPath.parent
    let doc = TomlParser.parse(tomlPath)
    let pkg = doc.root.table("package") ?? throw DataException("missing [package] in cjpm.toml")
    let org = tomlString(pkg, "organization")
    let name = tomlString(pkg, "name")
    let moduleKey = if (org.isEmpty()) {
        name
    } else {
        "${org}::${name}"
    }
    let srcDir = tomlString(pkg, "src-dir")
    let srcRoot = root.join(if (srcDir.isEmpty()) {
        "src"
    } else {
        srcDir
    })
    let project = ProjectInfo(root, moduleKey, srcRoot)
    if (let Some(deps) <- doc.root.table("dependencies")) {
        for (entry in deps.entries) {
            let depKey = entry.key.trimAscii()
            project.deps[depKey] = compileDepSpec(entry.value)
            // 兼容无组织写法：dep = "1.0.0" / dep = { path = ... }
            if (!depKey.contains("::")) {
                let modKey = if (org.isEmpty()) {
                    depKey
                } else {
                    "${org}::${depKey}"
                }
                if (!project.deps.contains(modKey)) {
                    project.deps[modKey] = compileDepSpec(entry.value)
                }
            }
        }
    }
    // 提前注册当前模块索引
    let localIndex = ModuleIndex(moduleKey, root, srcRoot)
    scanModuleFiles(localIndex)
    project.modules[moduleKey] = localIndex
    project
}

private func resolveProjectModule(project: ProjectInfo, moduleKey: String): ModuleIndex {
    if (let Some(idx) <- project.modules.get(moduleKey)) {
        return idx
    }
    let idx = ModuleIndex(moduleKey, project.root, project.srcRoot)
    scanModuleFiles(idx)
    project.modules[moduleKey] = idx
    idx
}

private func resolveModule(project: ProjectInfo, moduleKey: String, input: Tokens): ModuleIndex {
    if (let Some(idx) <- project.modules.get(moduleKey)) {
        return idx
    }
    if (moduleKey == project.moduleKey) {
        return resolveProjectModule(project, moduleKey)
    }
    let spec = match (project.deps.get(moduleKey)) {
        case Some(s) => s
        case None =>
            diagReport(ERROR, input, "dependency '${moduleKey}' not found in cjpm.toml [dependencies]", "")
            throw DataException("dependency not found")
    }
    let moduleRoot: Path
    if (spec.kind == "path") {
        let p = Path(spec.path)
        moduleRoot = if (p.isAbsolute()) {
            p
        } else {
            project.root.join(spec.path)
        }
        if (!exists(moduleRoot)) {
            diagReport(ERROR, input, "path dependency '${moduleKey}' not found at ${moduleRoot}", "")
            throw DataException("path dependency not found")
        }
    } else if (spec.kind == "git") {
        let config = RepositoryConfig.loadGlobal()
        let gitRoot = gitStorageDir(config.cachePath)
        let parts = moduleKey.split("::")
        let dirName = if (parts.size > 1) {
            "${parts[1]}@${parts[0]}"
        } else {
            moduleKey
        }
        let target = gitRoot.join(dirName)
        var checkout = findGitCheckout(target)
        if (checkout.isNone()) {
            if (exists(target)) {
                removeIfExists(target, recursive: true)
            }
            if (!exists(gitRoot)) {
                Directory.create(gitRoot, recursive: true)
            }
            let args = ArrayList<String>()
            args.add("clone")
            if (!spec.branch.isEmpty()) {
                args.add("--branch")
                args.add(spec.branch)
            } else if (!spec.tag.isEmpty()) {
                args.add("--branch")
                args.add(spec.tag)
            }
            args.add(spec.git)
            args.add(target.toString())
            let (code, out, err) = executeWithOutput("git", args.toArray())
            if (code != 0) {
                diagReport(ERROR, input,
                    "git clone '${spec.git}' failed: ${String.fromUtf8(err)}${String.fromUtf8(out)}", "")
                throw DataException("git clone failed")
            }
            checkout = Some(target)
        }
        let resolvedRoot = checkout.getOrThrow()
        if (!spec.commitId.isEmpty()) {
            let (code, out, err) = executeWithOutput("git", ["-C", resolvedRoot.toString(), "checkout", spec.commitId])
            if (code != 0) {
                diagReport(ERROR, input,
                    "git checkout '${spec.commitId}' failed: ${String.fromUtf8(err)}${String.fromUtf8(out)}", "")
                throw DataException("git checkout failed")
            }
        }
        moduleRoot = resolvedRoot
    } else if (spec.kind == "repo") {
        let config = RepositoryConfig.loadGlobal()
        if (config.registry.isEmpty()) {
            config.registry = "https://pkg.cangjie-lang.cn/registry"
        }
        let parts = moduleKey.split("::")
        let org = if (parts.size > 1) {
            parts[0]
        } else {
            ""
        }
        let name = if (parts.size > 1) {
            parts[1]
        } else {
            parts[0]
        }
        let version = spec.version
        let source = artifactSourceDir(config.cachePath, config.registry, name, version, org)
        if (exists(source)) {
            moduleRoot = source
        } else {
            let client = CentralRepoClient(config)
            moduleRoot = client.download(name, org, version)
        }
    } else {
        diagReport(ERROR, input, "unsupported dependency kind for '${moduleKey}'", "")
        throw DataException("unsupported dependency")
    }
    let moduleToml = moduleRoot.join("cjpm.toml")
    var srcDir = "src"
    if (exists(moduleToml)) {
        let doc = TomlParser.parse(moduleToml)
        let pkg = doc.root.table("package")
        if (let Some(t) <- pkg) {
            let s = tomlString(t, "src-dir")
            if (!s.isEmpty()) {
                srcDir = s
            }
        }
    }
    let srcRoot = moduleRoot.join(srcDir)
    let idx = ModuleIndex(moduleKey, moduleRoot, srcRoot)
    scanModuleFiles(idx)
    project.modules[moduleKey] = idx
    idx
}

private func findGitCheckout(dir: Path): ?Path {
    if (exists(dir.join("cjpm.toml"))) {
        return Some(dir)
    }
    if (!exists(dir)) {
        return None
    }
    let found = ArrayList<Path>()
    func walkDir(d: Path): Unit {
        if (!found.isEmpty()) {
            return
        }
        Directory.walk(d) {fi =>
            if (found.isEmpty() && fi.isDirectory()) {
                walkDir(fi.path)
            } else if (found.isEmpty() && fi.isRegular() && fi.path.toString().endsWith("cjpm.toml")) {
                found.add(fi.path.parent)
            }
            true
        }
    }
    walkDir(dir)
    if (found.isEmpty()) {
        None
    } else {
        Some(found[0])
    }
}

private func scanModuleFiles(index: ModuleIndex): Unit {
    if (!exists(index.srcRoot)) {
        return
    }
    let files = ArrayList<Path>()
    func collect(dir: Path): Unit {
        Directory.walk(dir) {fi =>
            let p = fi.path
            if (fi.isDirectory()) {
                collect(p)
            } else if (fi.isRegular() && p.toString().endsWith(".cj")) {
                files.add(p)
            }
            true
        }
    }
    collect(index.srcRoot)
    for (file in files) {
        let text = String.fromUtf8(File.readFrom(file))
        let program = try {
            parseProgram(cangjieLex(text))
        } catch (_: Exception) {
            continue
        }
        let rel = file.toString().removePrefix(index.srcRoot.toString())
        let pkgSuffix = packageSuffixOf(rel)
        let packageName = if (pkgSuffix.isEmpty()) {
            index.moduleKey
        } else {
            '${index.moduleKey}.${pkgSuffix}'
        }
        for (decl in program.decls) {
            let d = unwrapDecl(decl)
            if (let cls: ClassDecl <- d) {
                let info = ClassInfo(index.moduleKey, packageName, cls.identifier.value, cls, ArrayList<String>())
                index.classes.add(info)
                let list = index.byName.get(cls.identifier.value) ?? ArrayList<ClassInfo>()
                if (!index.byName.contains(cls.identifier.value)) {
                    index.byName[cls.identifier.value] = list
                }
                list.add(info)
            }
        }
    }
}

private func packageSuffixOf(rel: String): String {
    var s = rel.replace("\\", "/")
    if (s.startsWith("/")) {
        s = s[1 .. s.size]
    }
    let slash = s.lastIndexOf("/") ?? -1
    if (slash < 0) {
        return ""
    }
    let dir = s[0 .. slash]
    if (dir.isEmpty()) {
        return ""
    }
    dir.replace("/", ".")
}

private func unwrapDecl(decl: Decl): Decl {
    var current = decl
    while (let m: MacroExpandDecl <- current) {
        try {
            current = extract(m)
        } catch (_: Exception) {
            break
        }
    }
    current
}

private class FieldInfo {
    public FieldInfo(public let name: String, public let nameToken: Token, public let mutable: Bool,
        public let typeTokens: Tokens) {}
}

private func collectFields(info: ClassInfo, input: Tokens, subst: HashMap<String, Tokens>): ArrayList<FieldInfo> {
    let result = ArrayList<FieldInfo>()
    for (decl in info.decl.body.decls) {
        let d = unwrapDecl(decl)
        match (d) {
            case v: VarDecl where !v.isStatic() && v.isPublic() =>
                let name = v.identifier.value
                result.add(FieldInfo(stripBacktick(name), v.identifier, v.isVar(),
                    substituteTypeTokens(fieldTypeTokens(v, input), subst)))
            case p: PropDecl where !p.isStatic() && p.isPublic() =>
                let name = p.identifier.value
                result.add(FieldInfo(stripBacktick(name), p.identifier, p.isMut(),
                    substituteTypeTokens(p.declType.toTokens(), subst)))
            case _ => ()
        }
    }
    result
}

private func stripBacktick(name: String): String {
    if (name.startsWith("`") && name.endsWith("`") && name.size >= 2) {
        name[1 .. name.size - 1]
    } else {
        name
    }
}

private func fieldTypeTokens(v: VarDecl, input: Tokens): Tokens {
    if (v.colon.kind == COLON) {
        return v.declType.toTokens()
    }
    let expr = v.expr.toTokens()
    let s = expr.toString().trimAscii()
    if (s.isEmpty()) {
        diagReport(ERROR, input, "field '${v.identifier.value}' must have an explicit type", "")
        throw DataException("field without type")
    }
    if (s == "true" || s == "false") {
        return quote(Bool)
    }
    let first = s[0]
    if (first == 34 || first == 39) {
        return quote(String)
    }
    if (first >= 48 && first <= 57 || first == 45) {
        if (s.contains(".")) {
            return quote(Float64)
        }
        return quote(Int64)
    }
    diagReport(ERROR, input, "field '${v.identifier.value}' must have an explicit type", "")
    throw DataException("field without type")
}

private func collectFieldsWithParents(project: ProjectInfo, info: ClassInfo, input: Tokens,
    seen: HashSet<String>, subst: HashMap<String, Tokens>): ArrayList<FieldInfo> {
    let result = ArrayList<FieldInfo>()
    let key = "${info.moduleKey}.${info.packageName}.${info.name}"
    if (seen.contains(key)) {
        return result
    }
    seen.add(key)
    let names = HashSet<String>()
    for (field in collectFields(info, input, subst)) {
        names.add(field.name)
        result.add(field)
    }
    let moduleIndex = if (let Some(idx) <- project.modules.get(info.moduleKey)) {
        idx
    } else {
        resolveModule(project, info.moduleKey, input)
    }
    for (superType in info.decl.superTypes) {
        let refs = scanTypeNames(superType.toTokens().toString())
        if (refs.size == 0) {
            continue
        }
        let parentName = refs[0].simple
        if (parentName == "Object" || parentName == "Any") {
            continue
        }
        var parents = moduleIndex.byName.get(parentName) ?? ArrayList<ClassInfo>()
        if (parents.isEmpty() && refs[0].moduleKey.isNone()) {
            for ((mk, midx) in project.modules) {
                let list = midx.byName.get(parentName) ?? ArrayList<ClassInfo>()
                if (!list.isEmpty()) {
                    parents = list
                    break
                }
            }
        }
        for (parent in parents) {
            for (field in collectFieldsWithParents(project, parent, input, seen, subst)) {
                if (!names.contains(field.name)) {
                    names.add(field.name)
                    result.add(field)
                }
            }
            break
        }
    }
    result
}

private func castTypeTokens(typeTokens: Tokens): Tokens {
    if (typeTokens.size > 0 && typeTokens[0].kind == QUEST) {
        quote(Option<$(typeTokens[1 .. typeTokens.size])>)
    } else {
        typeTokens
    }
}

private func sanitizeIdent(text: String): String {
    let sb = StringGenerator()
    for (r in text.runes()) {
        if ((r >= r'A' && r <= r'Z') || (r >= r'a' && r <= r'z') || (r >= r'0' && r <= r'9') || r == r'_') {
            sb.append(r.toString())
        } else {
            sb.append("_")
        }
    }
    sb.toString()
}

private func generateRegistration(info: ClassInfo, fields: ArrayList<FieldInfo>): Tokens {
    let classTokens = classTypeTokensOf(info)
    var accArray = `lsquare`
    for (i in 0 .. fields.size) {
        if (i > 0) {
            accArray += `comma`
        }
        let f = fields[i]
        let nameTok = Token(STRING_LITERAL, f.name)
        let typeTok = castTypeTokens(f.typeTokens)
        let mutableTok = Token(BOOL_LITERAL, if (f.mutable) {
            "true"
        } else {
            "false"
        })
        let getter = quote(
            { instance: Any => match (instance as $(classTokens)) {
                case Some(o) => o.$(f.nameToken)
                case None => throw DataException("type mismatch for ExternDataFields")
            } }
        )
        let setter = if (f.mutable) {
            quote(Some({ instance: Any, value: Any => match (instance as $(classTokens)) {
                case Some(o) => o.$(f.nameToken) = (value as $(typeTok)).getOrThrow()
                case None => throw DataException("type mismatch for ExternDataFields")
            } }))
        } else {
            quote(None)
        }
        accArray += quote(
            ExternFieldAccessor($(nameTok), TypeInfo.of<$(typeTok)>(), $(mutableTok), $(getter), $(setter))
        )
    }
    accArray += `rsquare`
    var suffix = info.name
    for (arg in info.typeArgs) {
        suffix += "_" + sanitizeIdent(arg)
    }
    let regName = Token(IDENTIFIER, "__externDataFields_${suffix}")
    quote(
        private let $(regName) = ExternDataRegistry.register(TypeInfo.of<$(classTokens)>(), $(accArray))
    )
}

private func captureAngleGroup(text: String, start: Int64): (String, Int64) {
    var i = start
    var depth = 0
    let n = text.size
    while (i < n) {
        let c = text[i]
        if (c == b'<') {
            depth++
        } else if (c == b'>') {
            if (i > 0 && text[i - 1] == b'-') {
                // 函数类型箭头 "->" 的 '>' 不是泛型右括号
            } else {
                depth--
                if (depth == 0) {
                    return (text[start + 1 .. i], i + 1)
                }
            }
        }
        i++
    }
    (text[start + 1 .. n], n)
}

private func scanTypeNames(typeText: String): ArrayList<TypeNameRef> {
    let result = ArrayList<TypeNameRef>()
    let text = typeText.replace(" ", "").replace("\t", "").replace("\n", "").replace("\r", "")
    let chars = text.toArray()
    var i = 0
    while (i < chars.size) {
        let c = chars[i]
        if (isIdentStart(c)) {
            let start = i
            i++
            while (i < chars.size && isIdentPart(chars[i])) {
                i++
            }
            let chain = ArrayList<String>()
            chain.add(text[start .. i])
            var hasScope = false
            while (i < chars.size) {
                if (i + 1 < chars.size && chars[i] == b':' && chars[i + 1] == b':') {
                    hasScope = true
                    i += 2
                } else if (chars[i] == b'.') {
                    i++
                } else {
                    break
                }
                if (i < chars.size && isIdentStart(chars[i])) {
                    let s2 = i
                    i++
                    while (i < chars.size && isIdentPart(chars[i])) {
                        i++
                    }
                    chain.add(text[s2 .. i])
                } else {
                    break
                }
            }
            let args = ArrayList<String>()
            if (i < chars.size && chars[i] == b'<') {
                let (argText, next) = captureAngleGroup(text, i)
                i = next
                for (part in splitTopLevel(argText, b',')) {
                    let trimmed = part.trimAscii()
                    if (!trimmed.isEmpty()) {
                        args.add(trimmed)
                    }
                }
            }
            let simple = chain[chain.size - 1]
            if (hasScope && chain.size >= 3) {
                let moduleKey = "${chain[0]}::${chain[1]}"
                var packageName = moduleKey
                for (k in 2 .. chain.size - 1) {
                    packageName = "${packageName}.${chain[k]}"
                }
                result.add(TypeNameRef(simple, moduleKey, packageName, args))
            } else {
                // pkg.Type 形式：当作简单类型在当前模块中查找
                result.add(TypeNameRef(simple, None, None, args))
            }
        } else {
            i++
        }
    }
    result
}

private func isIdentStart(c: UInt8): Bool {
    (c >= b'A' && c <= b'Z') || (c >= b'a' && c <= b'z') || c == b'_'
}

private func isIdentPart(c: UInt8): Bool {
    isIdentStart(c) || (c >= b'0' && c <= b'9')
}
