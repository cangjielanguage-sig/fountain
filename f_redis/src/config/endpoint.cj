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
package fountain::f_redis.config

import std.time.*
import std.convert.*
import fountain::f_redis.exception.RedisErrorException

/**
 * 单个节点的连接配置。
 *
 * 超时参数（连接/命令）在池层构建时注入，这里只承载"一条连接需要知道的信息"。
 * 不支持 TLS：只有明文 redis://。
 */
public class EndpointConfig {
    public let host: String
    public let port: UInt16
    public let user: ?String
    public let password: ?String
    public let db: Int64
    public let clientName: ?String
    public let connectTimeout: Duration

    public init(host: String, port: UInt16, user!: ?String = None, password!: ?String = None,
                db!: Int64 = 0, clientName!: ?String = None,
                connectTimeout!: Duration = 3 * Duration.second) {
        this.host = host
        this.port = port
        this.user = user
        this.password = password
        this.db = db
        this.clientName = clientName
        this.connectTimeout = connectTimeout
    }

    /** `host:port`，用于异常消息、日志与节点标识。 */
    public func peer(): String {
        return host + ":" + port.toString()
    }
}


/** 解析端口文本并校验 1..65535，非法抛 `RedisErrorException`。 */
public func parsePort(text: String): UInt16 {
    let value = match (Int64.tryParse(text)) {
        case Some(v) => v
        case None => throw RedisErrorException("invalid port: " + text)
    }
    if (value < 1 || value > 65535) {
        throw RedisErrorException("port out of range: " + text)
    }
    return UInt16(value)
}

/** 解析 `host:port` 或 `[IPv6]:port`，返回 host 与校验后的端口。 */
public func parseNodeAddress(text: String): (String, UInt16) {
    let bytes = text.toArray()
    if (bytes.size > 0 && bytes[0] == 91) { // '['
        var close = -1
        for (i in 1..bytes.size) {
            if (bytes[i] == 93) {
                close = i
                break
            }
        }
        if (close <= 1 || close + 1 >= bytes.size || bytes[close + 1] != 58) {
            throw RedisErrorException("invalid node address: " + text)
        }
        let host = String.fromUtf8(bytes[1..close])
        let portText = String.fromUtf8(bytes[(close + 2)..bytes.size])
        return (host, parsePort(portText))
    }
    var colon = -1
    for (i in 0..bytes.size) {
        if (bytes[i] == 58) {
            colon = i
        }
    }
    if (colon <= 0 || colon + 1 >= bytes.size) {
        throw RedisErrorException("invalid node address: " + text)
    }
    let host = String.fromUtf8(bytes[0..colon])
    let portText = String.fromUtf8(bytes[(colon + 1)..bytes.size])
    return (host, parsePort(portText))
}
