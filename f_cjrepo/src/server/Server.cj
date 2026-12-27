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
package fountain::f_cjrepo.server

import std.collection.*
import std.fs.*
import std.io.*
import std.net.*
import stdx.net.http.*
import stdx.encoding.json.*
import fountain::f_cjrepo.base.*

private class CjRepoHandler <: HttpRequestHandler {
    private let fn: (HttpContext) -> Unit

    public init(fn: (HttpContext) -> Unit) {
        this.fn = fn
    }

    public func handle(ctx: HttpContext): Unit {
        fn(ctx)
    }
}

private class CjRepoNotFound <: HttpRequestHandler {
    public func handle(ctx: HttpContext): Unit {
        ctx.responseBuilder.status(404).body("not found".toArray())
    }
}

private class CjRepoDistributor <: HttpRequestDistributor {
    private let handlers = HashMap<String, HttpRequestHandler>()

    public func register(path: String, handler: HttpRequestHandler): Unit {
        handlers.add(path, handler)
    }

    public func distribute(path: String): HttpRequestHandler {
        if (path.startsWith("/pkg/")) {
            let segs = path.split("/")
            if (segs.size == 4) {
                if (let Some(h) <- handlers.get("/pkg/{name}/{version}")) {
                    return h
                }
            } else if (segs.size == 3) {
                if (let Some(h) <- handlers.get("/pkg/{name}")) {
                    return h
                }
            }
        } else if (path.startsWith("/index/")) {
            let segs = path.split("/")
            if (segs.size == 5) {
                if (let Some(h) <- handlers.get("/index/{first}/{second}/{name}")) {
                    return h
                }
            }
        }
        CjRepoNotFound()
    }
}

private class CjRepoRoutes {
    private let storageRoot: Path
    private let token: String

    init(storageRoot: Path, token: String) {
        this.storageRoot = storageRoot
        this.token = token
    }

    private func artifactDir(org: String, name: String): Path {
        storageRoot.join("artifacts").join(orgDirName(org)).join(name)
    }

    private func artifactFile(org: String, name: String, version: String): Path {
        artifactDir(org, name).join("${name}-${version}.cjp")
    }

    private func serverIndexPath(org: String, name: String): Path {
        let firstLevel = name[0 .. 2]
        let secondLevel = if (name.size > 3) {
            name[2 .. 4]
        } else {
            name[2 .. name.size]
        }
        storageRoot.join("index").join(orgDirName(org)).join(firstLevel).join(secondLevel).join(name)
    }

    private static func queryParam(ctx: HttpContext, key: String): String {
        if (let Some(query) <- ctx.request.url.query) {
            for (item in query.split("&")) {
                let pair = item.split("=")
                if (pair.size == 2 && pair[0] == key) {
                    return pair[1]
                }
            }
        }
        ""
    }

    private static func writeBytes(ctx: HttpContext, status: UInt16, bytes: Array<UInt8>): Unit {
        if (status != 200) {
            ctx.responseBuilder.status(status)
        }
        ctx.responseBuilder.body(bytes)
    }

    private static func writeError(ctx: HttpContext, status: UInt16, message: String): Unit {
        let err = JsonObject()
        let errors = JsonArray()
        let item = JsonObject()
        item.put("message", JsonString(message))
        errors.add(item)
        err.put("errors", errors)
        writeBytes(ctx, status, compactJson(err.toJsonString()).toArray())
    }

    private static func readAll(input: InputStream): Array<UInt8> {
        let out = ArrayList<UInt8>()
        while (true) {
            let buf = Array<UInt8>(4096, repeat: 0)
            let n = input.read(buf)
            if (n <= 0) {
                break
            }
            out.add(all: buf[0 .. n])
        }
        out.toArray()
    }

    public func handleIndex(ctx: HttpContext): Unit {
        let path = ctx.request.url.path
        let segs = path.split("/")
        var name = ""
        if (segs.size > 0) {
            name = segs[segs.size - 1]
        }
        let org = queryParam(ctx, "organization")
        if (name.size < 3) {
            writeError(ctx, 400, "invalid module name")
            return
        }
        let index = serverIndexPath(org, name)
        if (!exists(index)) {
            writeError(ctx, 404, "index not found")
            return
        }
        writeBytes(ctx, 200, File.readFrom(index))
    }

    public func handleDownload(ctx: HttpContext): Unit {
        let path = ctx.request.url.path
        let segs = path.split("/")
        if (segs.size < 4) {
            writeError(ctx, 400, "invalid path")
            return
        }
        let version = segs[segs.size - 1]
        let name = segs[segs.size - 2]
        let org = queryParam(ctx, "organization")
        if (name.size < 3) {
            writeError(ctx, 400, "invalid module name")
            return
        }
        let file = artifactFile(org, name, version)
        if (!exists(file)) {
            writeError(ctx, 404, "artifact not found")
            return
        }
        writeBytes(ctx, 200, File.readFrom(file))
    }

    public func handleUpload(ctx: HttpContext): Unit {
        let path = ctx.request.url.path
        let segs = path.split("/")
        var name = ""
        if (segs.size > 0) {
            name = segs[segs.size - 1]
        }
        let org = queryParam(ctx, "organization")
        if (name.size < 3 || name.size > 64) {
            writeError(ctx, 400, "invalid module name")
            return
        }
        if (!token.isEmpty() && ctx.request.headers.getFirst("authorization") != Some(token)) {
            writeError(ctx, 401, "authentication failed")
            return
        }
        let body = readAll(ctx.request.body)
        let (metaVersion, metaBytes, offset) = try {
            decodeFrame(body, 0)
        } catch (_: Exception) {
            writeError(ctx, 400, "invalid metadata frame")
            return
        }
        let (tarVersion, tarBytes, _) = try {
            decodeFrame(body, offset)
        } catch (_: Exception) {
            writeError(ctx, 400, "invalid tarball frame")
            return
        }
        if (metaVersion != META_DATA_VERSION_BYTE || tarVersion != TARBALL_VERSION_BYTE) {
            writeError(ctx, 400, "unsupported frame version")
            return
        }
        let meta = try {
            MetaData.fromJson(JsonValue.fromStr(String.fromUtf8(metaBytes)))
        } catch (_: Exception) {
            writeError(ctx, 400, "invalid metadata json")
            return
        }
        if (meta.name != name || meta.organization != org) {
            writeError(ctx, 400, "metadata does not match request")
            return
        }
        validateVersion(meta.version)
        let target = artifactFile(org, name, meta.version)
        if (exists(target)) {
            writeError(ctx, 409, "artifact already exists")
            return
        }
        let checksum = sha256Hex(tarBytes)
        Directory.create(target.parent, recursive: true)
        File.writeTo(target.toString(), tarBytes)
        meta.index.organization = org
        meta.index.name = name
        meta.index.version = meta.version
        meta.index.sha256sum = checksum
        let index = serverIndexPath(org, name)
        Directory.create(index.parent, recursive: true)
        let line = compactJson(meta.index.toJson().toJsonString()) + "\n"
        let old = if (exists(index)) {
            String.fromUtf8(File.readFrom(index))
        } else {
            ""
        }
        File.writeTo(index.toString(), (old + line).toArray())
        writeBytes(ctx, 200, "ok".toArray())
    }
}

/** 中心仓服务端：按中心仓文档实现 /pkg 与 /index 接口，数据落盘到 storageRoot。 */
public class CentralRepoServer {
    private let server: Server

    public prop port: UInt16 {
        get() {
            match (server.listener.localAddress) {
                case addr: IPSocketAddress => addr.port
                case _ => 0
            }
        }
    }

    public init(storageRoot: String, token!: String = "", host!: String = "127.0.0.1", port!: UInt16 = 0) {
        let routes = CjRepoRoutes(Path(storageRoot), token)
        let distributor = CjRepoDistributor()
        distributor.register("/pkg/{name}/{version}", CjRepoHandler({ ctx => routes.handleDownload(ctx) }))
        distributor.register("/pkg/{name}", CjRepoHandler({ ctx => routes.handleUpload(ctx) }))
        distributor.register("/index/{first}/{second}/{name}", CjRepoHandler({ ctx => routes.handleIndex(ctx) }))
        let built = ServerBuilder().addr(host).port(port).distributor(distributor).build()
        this.server = built
    }

    public func serve(): Unit {
        server.serve()
    }

    public func close(): Unit {
        server.closeGracefully()
    }
}
