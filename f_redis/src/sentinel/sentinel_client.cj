/*
Copyright (c) 2026 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0
 */
package fountain::f_redis.sentinel

import std.collection.ArrayList
import std.convert.*
import std.time.*
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.convert.{asString, itemsOf}
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.resp.{Reply, Resp}

/**
 * Sentinel 控制面客户端：**只做拓扑发现**，不承载业务命令。
 *
 * 与主从池的分工（design §14）：`SentinelClient` 探测到主变化后调用
 * `MasterSlavePool.switchActive`；池自身不探测、不择主。
 *
 * 本类只实现发现用的三条命令；`SENTINEL FAILOVER` 等运维动作不在业务代码里做。
 */
public class SentinelClient {
    private let resp: Resp

    public init(config: EndpointConfig, timeout!: ?Duration = None) {
        this.resp = Resp(config)
    }

    /** `SENTINEL GET-MASTER-ADDR-BY-NAME <name>` → `(host, port)`。 */
    public func masterAddr(name: String): (String, UInt16) {
        let reply = resp.execute("SENTINEL", ["GET-MASTER-ADDR-BY-NAME", name])
        let parts = itemsOf(reply)
        if (parts.size != 2) {
            throw RedisErrorException("sentinel master address must be [host, port], got ${parts.size} elements")
        }
        let host = asString(parts[0]) ?? ""
        let port = parsePort(asString(parts[1]) ?? "")
        return (host, port)
    }

    /** `SENTINEL REPLICAS <name>` → 从节点列表（取 `ip`/`port` 两字段）。 */
    public func replicas(name: String): ArrayList<(String, UInt16)> {
        return parseNodeList(resp.execute("SENTINEL", ["REPLICAS", name]))
    }

    /** `SENTINEL SENTINELS <name>` → 其他 Sentinel 列表。 */
    public func sentinels(name: String): ArrayList<(String, UInt16)> {
        return parseNodeList(resp.execute("SENTINEL", ["SENTINELS", name]))
    }

    public func close(): Unit {
        resp.close()
    }

    private func parsePort(text: String): UInt16 {
        match (Int64.tryParse(text)) {
            case Some(v) => return UInt16(v)
            case None => throw RedisErrorException("invalid port in sentinel reply: " + text)
        }
    }

    /** 每个元素是 `[字段名, 值, ...]` 的扁平键值对；只关心 `ip` 与 `port`。 */
    private func parseNodeList(reply: Reply): ArrayList<(String, UInt16)> {
        let out = ArrayList<(String, UInt16)>()
        for (item in itemsOf(reply)) {
            let flat = itemsOf(item)
            var host = ""
            var port: UInt16 = 0
            var i = 0
            while (i + 1 < flat.size) {
                let key = asString(flat[i]) ?? ""
                let value = asString(flat[i + 1]) ?? ""
                if (key == "ip") {
                    host = value
                } else if (key == "port") {
                    port = parsePort(value)
                }
                i += 2
            }
            if (host.size > 0 && port > 0) {
                out.add((host, port))
            }
        }
        return out
    }
}
