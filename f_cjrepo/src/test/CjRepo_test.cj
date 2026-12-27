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
package fountain::f_cjrepo.test

import std.fs.*
import std.unittest.*
import std.unittest.testmacro.*
import stdx.compress.*
import stdx.encoding.json.*
import fountain::f_cjrepo.base.*
import fountain::f_cjrepo.client.*
import fountain::f_cjrepo.server.*

private func sameBytes(a: Array<UInt8>, b: Array<UInt8>): Bool {
    if (a.size != b.size) {
        return false
    }
    for (i in 0 .. a.size) {
        if (a[i] != b[i]) {
            return false
        }
    }
    true
}

@Test
public class CjRepoProtocolTest {
    @TestCase
    public func testFrameAndPublishBodyRoundTrip(): Unit {
        let meta = "{\"name\":\"demo\"}".toArray()
        let tar = Array<UInt8>(10, repeat: 7)
        let frame = encodeFrame(META_DATA_VERSION_BYTE, meta)
        let (ver, content, next) = decodeFrame(frame, 0)
        @Assert(ver == META_DATA_VERSION_BYTE)
        @Assert(next == Int64(frame.size))
        @Assert(sameBytes(content, meta))
        let body = encodePublishBody(meta, tar)
        let (mv, mb, offset) = decodeFrame(body, 0)
        let (tv, tb, end) = decodeFrame(body, offset)
        @Assert(mv == META_DATA_VERSION_BYTE)
        @Assert(tv == TARBALL_VERSION_BYTE)
        @Assert(sameBytes(mb, meta))
        @Assert(sameBytes(tb, tar))
        @Assert(end == Int64(body.size))
        @Assert(sha256Hex(tar).size == 64)
    }

    @TestCase
    public func testTarGzipRoundTrip(): Unit {
        let work = Path("target/cjrepo_test_tar")
        removeIfExists(work, recursive: true)
        try {
            let src = work.join("artifact").join("modx-1.0.0")
            Directory.create(src.join("src"), recursive: true)
            File.writeTo(src.join("cjpm.toml").toString(), "[package]\nname = \"modx\"\n".toArray())
            File.writeTo(src.join("src").join("main.cj").toString(), "package modx\n".toArray())
            let archive = work.join("modx-1.0.0.tar.gz")
            TarGzip.archive(fromDir: src.toString(), destFile: archive.toString(), includeBaseDirectory: true)
            let extracted = work.join("out")
            Directory.create(extracted, recursive: true)
            TarGzip.extract(fromTarGzip: archive.toString(), destDir: extracted.toString(), overwrite: true)
            let base = extracted.join("modx-1.0.0")
            @Assert(exists(base.join("cjpm.toml")))
            @Assert(String.fromUtf8(File.readFrom(base.join("src").join("main.cj"))) == "package modx\n")
        } finally {
            removeIfExists(work, recursive: true)
        }
    }

    @TestCase
    public func testHttpPublishDownloadRoundTrip(): Unit {
        let work = Path("target/cjrepo_test_http")
        removeIfExists(work, recursive: true)
        let storage = work.join("storage")
        let cache = work.join("cache")
        Directory.create(storage, recursive: true)
        Directory.create(cache, recursive: true)
        let srcRoot = work.join("pkg").join("modx-1.0.0")
        Directory.create(srcRoot.join("src"), recursive: true)
        File.writeTo(srcRoot.join("cjpm.toml").toString(),
            "[package]\nname = \"modx\"\norganization = \"acme\"\nversion = \"1.0.0\"\n".toArray())
        File.writeTo(srcRoot.join("src").join("modx.cj").toString(),
            "package acme::modx\npublic class Greeter {\n    public var msg: String = \"hi\"\n}\n".toArray())
        let tarball = work.join("modx-1.0.0.tar.gz")
        TarGzip.archive(fromDir: srcRoot.toString(), destFile: tarball.toString(), includeBaseDirectory: true)
        let tarBytes = File.readFrom(tarball)
        let meta = MetaData()
        meta.organization = "acme"
        meta.name = "modx"
        meta.version = "1.0.0"
        meta.cjcVersion = "1.2.0"
        let metaBytes = meta.toJson().toJsonString().toArray()
        let server = CentralRepoServer(storage.toString(), token: "secret-token")
        spawn {
            try {
                server.serve()
            } catch (_: Exception) {
            }
        }
        var port: UInt16 = 0
        for (_ in 0 .. 500) {
            port = server.port
            if (port > 0) {
                break
            }
            sleep(Duration.millisecond * 10)
        }
        @Assert(port > 0)
        let registry = "http://127.0.0.1:${port}"
        let client = CentralRepoClient(RepositoryConfig(cache.toString(), registry: registry, token: "secret-token"))
        try {
            client.publish("modx", "acme", metaBytes, tarBytes)
            let index = client.indexText("modx", "acme")
            var entry: ?ArtifactIndex = None
            for (line in index.split("\n")) {
                let trimmed = line.trimAscii()
                if (!trimmed.isEmpty()) {
                    entry = Some(ArtifactIndex.fromJson(JsonValue.fromStr(trimmed)))
                    break
                }
            }
            let parsed = entry.getOrThrow()
            @Assert(parsed.organization == "acme")
            @Assert(parsed.name == "modx")
            @Assert(parsed.version == "1.0.0")
            @Assert(parsed.sha256sum.toAsciiLower() == sha256Hex(tarBytes).toAsciiLower())

            var duplicateFailed = false
            try {
                client.publish("modx", "acme", metaBytes, tarBytes)
            } catch (_: CjRepoException) {
                duplicateFailed = true
            }
            @Assert(duplicateFailed)

            let wrong = CentralRepoClient(RepositoryConfig(cache.toString(), registry: registry, token: "wrong-token"))
            var authFailed = false
            try {
                wrong.publish("modx", "acme", metaBytes, tarBytes)
            } catch (_: CjRepoException) {
                authFailed = true
            }
            @Assert(authFailed)

            let extracted = client.download("modx", "acme", "1.0.0")
            @Assert(exists(extracted.join("cjpm.toml")))
            let source = String.fromUtf8(File.readFrom(extracted.join("src").join("modx.cj")))
            @Assert(source.contains("class Greeter"))
            @Assert(source.contains("msg: String"))
        } finally {
            server.close()
            removeIfExists(work, recursive: true)
        }
    }
}
