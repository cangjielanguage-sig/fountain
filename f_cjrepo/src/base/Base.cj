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
package fountain::f_cjrepo.base

import std.collection.*
import std.fs.*
import std.env.*
import std.convert.*
import stdx.encoding.json.*
import stdx.crypto.digest.*
import stdx.encoding.hex.*
import stdx.compress.*
import fountain::f_base.*
import fountain::f_toml.*

public class CjRepoException <: Exception {
    public init(message: String) {
        super(message)
    }
}

public let META_DATA_VERSION_BYTE: UInt8 = 1
public let INDEX_VERSION_BYTE: UInt8 = 1
public let TARBALL_VERSION_BYTE: UInt8 = 1

public class RepositoryConfig {
    public var cachePath: String
    public var registry: String
    public var token: String

    public init(cachePath: String, registry!: String = '', token!: String = '') {
        this.cachePath = cachePath
        this.registry = registry
        this.token = token
    }

    public static func homeDir(): Path {
        if (let Some(h) <- getVariable('HOME')) {
            return Path(h)
        }
        if (let Some(h) <- getVariable('USERPROFILE')) {
            return Path(h)
        }
        Path('.')
    }

    public static func defaultConfig(): RepositoryConfig {
        RepositoryConfig(homeDir().join('.cjpm').toString())
    }

    public static func load(path: Path): RepositoryConfig {
        if (!exists(path)) {
            return defaultConfig()
        }
        let config = defaultConfig()
        let doc = TomlParser.parse(path)
        if (let Some(repo) <- doc.root.table('repository')) {
            if (let Some(cache) <- repo.table('cache')) {
                if (let Some(TomlValue.StringValue(p)) <- cache.get('path')) {
                    config.cachePath = resolvePath(p, path.parent)
                }
            }
            if (let Some(home) <- repo.table('home')) {
                if (let Some(TomlValue.StringValue(r)) <- home.get('registry')) {
                    config.registry = r
                }
                if (let Some(TomlValue.StringValue(t)) <- home.get('token')) {
                    config.token = t
                }
            }
        }
        config
    }

    public static func loadGlobal(): RepositoryConfig {
        load(homeDir().join('.cjpm').join('cangjie-repo.toml'))
    }

    private static func resolvePath(p: String, base: Path): String {
        if (p.isEmpty()) {
            return homeDir().join('.cjpm').toString()
        }
        let path = Path(p)
        if (path.isAbsolute()) {
            return p
        }
        base.join(p).toString()
    }
}

public func normalizedRegistry(registry: String): String {
    if (registry.endsWith('/')) {
        registry[0 .. registry.size - 1]
    } else {
        registry
    }
}

@OverflowWrapping
public func registryHash(registry: String): String {
    let baseUrl = normalizedRegistry(registry)
    UInt64(baseUrl.hashCode()).toString(radix: 16).padStart(16, padding: '0')
}

public func localRepoDir(cachePath: String, registry: String): Path {
    Path(cachePath).join('repository').join('home-${registryHash(registry)}')
}

public func gitStorageDir(cachePath: String): Path {
    Path(cachePath).join('git')
}

public func orgDirName(org: String): String {
    if (org.isEmpty()) {
        'default'
    } else {
        org
    }
}

public func indexPath(cachePath: String, registry: String, name: String, org: String): Path {
    let firstLevel = name[0 .. 2]
    let secondLevel = if (name.size > 3) {
        name[2 .. 4]
    } else {
        name[2 .. name.size]
    }
    localRepoDir(cachePath, registry).join('index').join(orgDirName(org))
        .join(firstLevel).join(secondLevel).join(name)
}

public func sourceRootDir(cachePath: String, registry: String, org: String): Path {
    localRepoDir(cachePath, registry).join('source').join(orgDirName(org))
}

public func artifactSourceDir(cachePath: String, registry: String, name: String, version: String,
    org: String): Path {
    sourceRootDir(cachePath, registry, org).join('${name}-${version}')
}

public func validateArtifactName(name: String, kind: String): Unit {
    if (name.size < 3 || name.size > 64) {
        throw CjRepoException('${kind} name length must be in [3, 64]: ${name}')
    }
}

public func validateVersion(version: String): Unit {
    let parts = version.split('.')
    if (parts.size != 3) {
        throw CjRepoException('invalid version: ${version}')
    }
    for (part in parts) {
        if (part.size == 0) {
            throw CjRepoException('invalid version: ${version}')
        }
        for (r in part.runes()) {
            if (r < r'0' || r > r'9') {
                throw CjRepoException('invalid version: ${version}')
            }
        }
    }
}

/**
 * 将 JSON 文本压缩为单行：移除字符串字面量之外的空白。
 * 中心仓索引文件按行记录制品索引（每行一个 JSON 对象）。
 */
public func compactJson(text: String): String {
    let out = StringGenerator()
    var inString = false
    var escaped = false
    for (r in text.runes()) {
        if (inString) {
            out.append(r.toString())
            if (escaped) {
                escaped = false
            } else if (r == r'\\') {
                escaped = true
            } else if (r == r'"') {
                inString = false
            }
        } else if (r == r'"') {
            inString = true
            out.append(r.toString())
        } else if (r == r' ' || r == r'\n' || r == r'\r' || r == r'\t') {
            // 丢弃字符串外的空白
        } else {
            out.append(r.toString())
        }
    }
    out.toString()
}

public func sha256Hex(bytes: Array<UInt8>): String {
    let digest = SHA256()
    digest.write(bytes)
    toHexString(digest.finish())
}

public func encodeFrame(version: UInt8, content: Array<UInt8>): Array<UInt8> {
    let size = content.size
    let result = Array<UInt8>(5 + size, repeat: 0)
    result[0] = version
    result[1] = UInt8((size >> 24) & 0xFF)
    result[2] = UInt8((size >> 16) & 0xFF)
    result[3] = UInt8((size >> 8) & 0xFF)
    result[4] = UInt8(size & 0xFF)
    for (i in 0 .. size) {
        result[5 + i] = content[i]
    }
    result
}

public func decodeFrame(data: Array<UInt8>, offset: Int64): (UInt8, Array<UInt8>, Int64) {
    if (data.size - offset < 5) {
        throw CjRepoException('truncated artifact frame')
    }
    let version = data[offset]
    let size = (Int64(data[offset + 1]) << 24) | (Int64(data[offset + 2]) << 16) |
        (Int64(data[offset + 3]) << 8) | Int64(data[offset + 4])
    if (data.size - offset - 5 < size) {
        throw CjRepoException('truncated artifact frame body')
    }
    let content = Array<UInt8>(size, repeat: 0)
    for (i in 0 .. size) {
        content[i] = data[offset + 5 + i]
    }
    (version, content, offset + 5 + size)
}

public func encodePublishBody(metaBytes: Array<UInt8>, tarballBytes: Array<UInt8>): Array<UInt8> {
    let metaFrame = encodeFrame(META_DATA_VERSION_BYTE, metaBytes)
    let tarFrame = encodeFrame(TARBALL_VERSION_BYTE, tarballBytes)
    let out = Array<UInt8>(metaFrame.size + tarFrame.size, repeat: 0)
    for (i in 0 .. metaFrame.size) {
        out[i] = metaFrame[i]
    }
    for (i in 0 .. tarFrame.size) {
        out[metaFrame.size + i] = tarFrame[i]
    }
    out
}

public func extractCjp(cachePath: String, registry: String, name: String, version: String,
    org: String, cjpBytes: Array<UInt8>): Path {
    let finalName = '${name}-${version}'
    let orgRoot = sourceRootDir(cachePath, registry, org)
    let tempDir = orgRoot.join('temp-${finalName}')
    let finalDir = orgRoot.join(finalName)
    removeIfExists(tempDir, recursive: true)
    Directory.create(tempDir, recursive: true)
    let cjpFile = tempDir.join('${finalName}.cjp')
    File.writeTo(cjpFile.toString(), cjpBytes)
    try {
        TarGzip.extract(fromTarGzip: cjpFile.toString(), destDir: tempDir.toString(), overwrite: true)
        let inner = tempDir.join(finalName)
        if (!exists(inner)) {
            throw CjRepoException('invalid artifact package ${finalName}')
        }
        removeIfExists(finalDir, recursive: true)
        rename(inner, to: finalDir, overwrite: true)
    } finally {
        removeIfExists(tempDir, recursive: true)
    }
    finalDir
}

public class IndexDep {
    public var name: String
    public var requirement: String
    public var target: ?String
    public var depType: ?String
    public var outputType: ?String

    public init(name: String, requirement: String, target!: ?String = None,
        depType!: ?String = None, outputType!: ?String = None) {
        this.name = name
        this.requirement = requirement
        this.target = target
        this.depType = depType
        this.outputType = outputType
    }

    public func toJson(): JsonObject {
        let obj = JsonObject()
        obj.put('name', JsonString(name))
        obj.put('require', JsonString(requirement))
        match (target) {
            case Some(v) => obj.put('target', JsonString(v))
            case None => obj.put('target', JsonNull())
        }
        match (depType) {
            case Some(v) => obj.put('type', JsonString(v))
            case None => obj.put('type', JsonNull())
        }
        match (outputType) {
            case Some(v) => obj.put('output-type', JsonString(v))
            case None => obj.put('output-type', JsonNull())
        }
        obj
    }

    public static func fromJson(value: JsonValue): IndexDep {
        let obj = value.asObject()
        let dep = IndexDep(jsonString(obj, 'name'), jsonString(obj, 'require'))
        dep.target = jsonOptionalString(obj, 'target')
        dep.depType = jsonOptionalString(obj, 'type')
        dep.outputType = jsonOptionalString(obj, 'output-type')
        dep
    }
}

public class ArtifactIndex {
    public var organization: String = ''
    public var name: String = ''
    public var version: String = ''
    public var dependencies: ArrayList<IndexDep> = ArrayList<IndexDep>()
    public var testDependencies: ArrayList<IndexDep> = ArrayList<IndexDep>()
    public var scriptDependencies: ArrayList<IndexDep> = ArrayList<IndexDep>()
    public var sha256sum: String = ''
    public var yanked: Bool = false
    public var cjcVersion: String = ''
    public var indexVersion: UInt8 = INDEX_VERSION_BYTE

    public init() {}

    public init(organization: String, name: String, version: String, dependencies: ArrayList<IndexDep>,
        testDependencies: ArrayList<IndexDep>, scriptDependencies: ArrayList<IndexDep>, sha256sum: String,
        yanked: Bool, cjcVersion: String, indexVersion!: UInt8 = INDEX_VERSION_BYTE) {
        this.organization = organization
        this.name = name
        this.version = version
        this.dependencies = dependencies
        this.testDependencies = testDependencies
        this.scriptDependencies = scriptDependencies
        this.sha256sum = sha256sum
        this.yanked = yanked
        this.cjcVersion = cjcVersion
        this.indexVersion = indexVersion
    }

    public func toJson(): JsonObject {
        let obj = JsonObject()
        obj.put('organization', JsonString(organization))
        obj.put('name', JsonString(name))
        obj.put('version', JsonString(version))
        obj.put('dependencies', depsToJson(dependencies))
        obj.put('test-dependencies', depsToJson(testDependencies))
        obj.put('script-dependencies', depsToJson(scriptDependencies))
        obj.put('sha256sum', JsonString(sha256sum))
        obj.put('yanked', JsonBool(yanked))
        obj.put('cjc-version', JsonString(cjcVersion))
        obj.put('index-version', JsonInt(Int64(indexVersion)))
        obj
    }

    public static func fromJson(value: JsonValue): ArtifactIndex {
        let obj = value.asObject()
        let index = ArtifactIndex()
        index.organization = jsonString(obj, 'organization')
        index.name = jsonString(obj, 'name')
        index.version = jsonString(obj, 'version')
        index.dependencies = depsFromJson(obj, 'dependencies')
        index.testDependencies = depsFromJson(obj, 'test-dependencies')
        index.scriptDependencies = depsFromJson(obj, 'script-dependencies')
        index.sha256sum = jsonString(obj, 'sha256sum')
        index.yanked = jsonBool(obj, 'yanked')
        index.cjcVersion = jsonString(obj, 'cjc-version')
        index.indexVersion = UInt8(jsonInt(obj, 'index-version', default: 1))
        index
    }
}

public class MetaData {
    public var organization: String = ''
    public var name: String = ''
    public var version: String = ''
    public var description: String = ''
    public var artifactType: String = 'src'
    public var executable: Bool = false
    public var authors: ArrayList<String> = ArrayList<String>()
    public var repository: String = ''
    public var homepage: String = ''
    public var documentation: String = ''
    public var tag: ArrayList<String> = ArrayList<String>()
    public var category: ArrayList<String> = ArrayList<String>()
    public var license: ArrayList<String> = ArrayList<String>()
    public var cjcVersion: String = ''
    public var index: ArtifactIndex = ArtifactIndex()
    public var metaVersion: UInt8 = META_DATA_VERSION_BYTE

    public init() {}

    public func toJson(): JsonObject {
        let obj = JsonObject()
        obj.put('organization', JsonString(organization))
        obj.put('name', JsonString(name))
        obj.put('version', JsonString(version))
        obj.put('description', JsonString(description))
        obj.put('artifact-type', JsonString(artifactType))
        obj.put('executable', JsonBool(executable))
        obj.put('authors', stringsToJson(authors))
        obj.put('repository', JsonString(repository))
        obj.put('homepage', JsonString(homepage))
        obj.put('documentation', JsonString(documentation))
        obj.put('tag', stringsToJson(tag))
        obj.put('category', stringsToJson(category))
        obj.put('license', stringsToJson(license))
        obj.put('cjc-version', JsonString(cjcVersion))
        obj.put('index', index.toJson())
        obj.put('meta-version', JsonInt(Int64(metaVersion)))
        obj
    }

    public static func fromJson(value: JsonValue): MetaData {
        let obj = value.asObject()
        let meta = MetaData()
        meta.organization = jsonString(obj, 'organization')
        meta.name = jsonString(obj, 'name')
        meta.version = jsonString(obj, 'version')
        meta.description = jsonString(obj, 'description')
        meta.artifactType = jsonString(obj, 'artifact-type', default: 'src')
        meta.executable = jsonBool(obj, 'executable')
        meta.authors = stringsFromJson(obj, 'authors')
        meta.repository = jsonString(obj, 'repository')
        meta.homepage = jsonString(obj, 'homepage')
        meta.documentation = jsonString(obj, 'documentation')
        meta.tag = stringsFromJson(obj, 'tag')
        meta.category = stringsFromJson(obj, 'category')
        meta.license = stringsFromJson(obj, 'license')
        meta.cjcVersion = jsonString(obj, 'cjc-version')
        if (let Some(v) <- obj.get('index')) {
            meta.index = ArtifactIndex.fromJson(v)
        }
        meta.metaVersion = UInt8(jsonInt(obj, 'meta-version', default: 1))
        meta
    }
}

private func depsToJson(deps: ArrayList<IndexDep>): JsonArray {
    let arr = JsonArray()
    for (d in deps) {
        arr.add(d.toJson())
    }
    arr
}

private func depsFromJson(obj: JsonObject, key: String): ArrayList<IndexDep> {
    let result = ArrayList<IndexDep>()
    if (let Some(v) <- obj.get(key)) {
        for (item in v.asArray().getItems()) {
            result.add(IndexDep.fromJson(item))
        }
    }
    result
}

private func stringsToJson(items: ArrayList<String>): JsonArray {
    let arr = JsonArray()
    for (s in items) {
        arr.add(JsonString(s))
    }
    arr
}

private func stringsFromJson(obj: JsonObject, key: String): ArrayList<String> {
    let result = ArrayList<String>()
    if (let Some(v) <- obj.get(key)) {
        for (item in v.asArray().getItems()) {
            if (let Some(s: JsonString) <- Some(item)) {
                result.add(s.getValue())
            }
        }
    }
    result
}

private func jsonString(obj: JsonObject, key: String, default!: String = ''): String {
    match (obj.get(key)) {
        case Some(v: JsonString) => v.getValue()
        case _ => default
    }
}

private func jsonOptionalString(obj: JsonObject, key: String): ?String {
    match (obj.get(key)) {
        case Some(v: JsonString) => Some(v.getValue())
        case _ => None
    }
}

private func jsonBool(obj: JsonObject, key: String, default!: Bool = false): Bool {
    match (obj.get(key)) {
        case Some(v: JsonBool) => v.getValue()
        case _ => default
    }
}

private func jsonInt(obj: JsonObject, key: String, default!: Int64 = 0): Int64 {
    match (obj.get(key)) {
        case Some(v: JsonInt) => v.getValue()
        case _ => default
    }
}
