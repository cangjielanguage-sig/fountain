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
package fountain::f_cjrepo.client

import std.collection.*
import std.fs.*
import std.io.*
import stdx.net.http.*
import stdx.encoding.json.*
import fountain::f_cjrepo.base.*

public class CentralRepoClient {
    public CentralRepoClient(public let config: RepositoryConfig) {}

    public static func fromGlobalConfig(): CentralRepoClient {
        CentralRepoClient(RepositoryConfig.loadGlobal())
    }

    private prop baseUrl: String {
        get() {
            normalizedRegistry(config.registry)
        }
    }

    private func makeClient(): Client {
        ClientBuilder().readTimeout(Duration.second * 60).build()
    }

    private static func readAll(body: InputStream): Array<UInt8> {
        let out = ArrayList<UInt8>()
        while (true) {
            let buf = Array<UInt8>(4096, repeat: 0)
            let n = body.read(buf)
            if (n <= 0) {
                break
            }
            out.add(all: buf[0 .. n])
        }
        out.toArray()
    }

    private static func errorText(resp: HttpResponse, bytes: Array<UInt8>): String {
        let text = String.fromUtf8(bytes)
        if (text.isEmpty()) {
            return 'status ${resp.status}'
        }
        'status ${resp.status}: ${text}'
    }

    private static func queryOf(org: String): String {
        if (org.isEmpty()) {
            ''
        } else {
            '?organization=${org}'
        }
    }

    /** 下载并保存模块索引，返回本地索引文件路径。 */
    public func updateIndex(name: String, org: String): Path {
        validateArtifactName(name, 'module')
        if (!config.registry.isEmpty()) {
            validateArtifactName('home', 'repository')
        }
        let firstLevel = name[0 .. 2]
        let secondLevel = if (name.size > 3) {
            name[2 .. 4]
        } else {
            name[2 .. name.size]
        }
        let url = '${baseUrl}/index/${firstLevel}/${secondLevel}/${name}${queryOf(org)}'
        let client = makeClient()
        try {
            let resp = client.get(url)
            let bytes = readAll(resp.body)
            if (resp.status != 200) {
                throw CjRepoException('index of ${name} load failed with ${errorText(resp, bytes)}')
            }
            let target = indexPath(config.cachePath, config.registry, name, org)
            Directory.create(target.parent, recursive: true)
            File.writeTo(target.toString(), bytes)
            target
        } finally {
            client.close()
        }
    }

    /** 读取索引文本（本地不存在时先从中心仓下载）。 */
    public func indexText(name: String, org: String): String {
        var path = indexPath(config.cachePath, config.registry, name, org)
        if (!exists(path)) {
            path = updateIndex(name, org)
        }
        String.fromUtf8(File.readFrom(path))
    }

    /** 下载制品包并按中心仓缓存布局解压到 source 目录，返回模块源码目录。 */
    public func download(name: String, org: String, version: String): Path {
        validateArtifactName(name, 'module')
        validateVersion(version)
        let target = artifactSourceDir(config.cachePath, config.registry, name, version, org)
        if (exists(target)) {
            return target
        }
        let index = indexText(name, org)
        var expected = ''
        for (line in index.split('\n')) {
            let trimmed = line.trimAscii()
            if (trimmed.isEmpty()) {
                continue
            }
            try {
                let entry = ArtifactIndex.fromJson(JsonValue.fromStr(trimmed))
                if (entry.version == version) {
                    expected = entry.sha256sum
                    break
                }
            } catch (_: Exception) {
                continue
            }
        }
        if (expected.isEmpty()) {
            throw CjRepoException('version ${version} of ${name} is not found in index')
        }
        let url = '${baseUrl}/pkg/${name}/${version}${queryOf(org)}'
        let client = makeClient()
        let bytes: Array<UInt8>
        try {
            let resp = client.get(url)
            bytes = readAll(resp.body)
            if (resp.status != 200) {
                throw CjRepoException('artifact ${name}-${version} load failed with ${errorText(resp, bytes)}')
            }
        } finally {
            client.close()
        }
        let actual = sha256Hex(bytes)
        if (actual.toAsciiLower() != expected.toAsciiLower()) {
            throw CjRepoException('artifact ${name}-${version} checksum mismatch: expected ${expected}, got ${actual}')
        }
        extractCjp(config.cachePath, config.registry, name, version, org, bytes)
    }

    /** 上传制品包与元数据（POST /pkg/<name>[?organization=org]）。 */
    public func publish(name: String, org: String, metaBytes: Array<UInt8>,
        tarballBytes: Array<UInt8>): Unit {
        validateArtifactName(name, 'module')
        let url = '${baseUrl}/pkg/${name}${queryOf(org)}'
        let body = encodePublishBody(metaBytes, tarballBytes)
        let request = HttpRequestBuilder().method('POST').url(url)
            .header('Authorization', config.token)
            .body(body)
            .build()
        let client = makeClient()
        try {
            let resp = client.send(request)
            let bytes = readAll(resp.body)
            if (resp.status != 200) {
                throw CjRepoException('publish ${name} failed with ${errorText(resp, bytes)}')
            }
        } finally {
            client.close()
        }
    }
}
