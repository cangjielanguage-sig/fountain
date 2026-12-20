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
package fountain::f_redis.resp

import std.collection.ArrayList

/**
 * 命令上下文归一：RESP2 里 map / set / 带分值序列都是"扁平数组"，单看字节无法区分。
 *
 * 这里是全模块**唯一**允许"同一命令两种形状"的地方：按命令名与参数把 RESP2 的扁平形状
 * 折成与 RESP3 一致的规范帧（map / set / 成对序列），上层（命令层）拿到的就是统一形状。
 *
 * 已存在同形状时（RESP3）为幂等；形状不符（长度非偶数、非数组）时原样返回，绝不抛错。
 */
internal func normalizeReply(command: String, args: Array<String>, reply: Reply): Reply {
    if (reply.isNull()) {
        return reply
    }
    let name = command.toAsciiUpper()
    match (name) {
        case "HGETALL" => return asMap(reply)
        case "CONFIG GET" => return asMap(reply)
        case "SMEMBERS" | "SINTER" | "SUNION" | "SDIFF" => return asSet(reply)
        case "ZPOPMIN" | "ZPOPMAX" => return asPairs(reply)
        case "ZRANGE" | "ZREVRANGE" | "ZRANGEBYSCORE" | "ZREVRANGEBYSCORE" =>
            if (hasWithScores(args)) {
                return asPairs(reply)
            }
            return reply
        case "ZSCAN" => return asZScan(reply)
        case _ => return reply
    }
}

/** 只扫描选项区（前 3 个参数是 key + 区间/起止，key 本身即便叫 WITHSCORES 也不计）。 */
private func hasWithScores(args: Array<String>): Bool {
    if (args.size <= 3) {
        return false
    }
    for (i in 3..args.size) {
        if (args[i].toAsciiUpper() == "WITHSCORES") {
            return true
        }
    }
    return false
}

/** `ZSCAN`：`[cursor, [member, score, ...]]` → `[cursor, [[member, score]...]]`。 */
private func asZScan(reply: Reply): Reply {
    if (let a: ReplyArray <- reply) {
        if (a.items.size == 2) {
            let second = asPairs(a.items[1])
            let out = ArrayList<Reply>()
            out.add(a.items[0])
            out.add(second)
            return ReplyArray(out)
        }
    }
    return reply
}

private func asMap(reply: Reply): Reply {
    if (let m: ReplyMap <- reply) {
        return m
    }
    if (let a: ReplyArray <- reply) {
        if (a.items.size % 2 != 0) {
            return a
        }
        let pairs = ArrayList<(Reply, Reply)>()
        var i = 0
        while (i + 1 < a.items.size) {
            pairs.add((a.items[i], a.items[i + 1]))
            i += 2
        }
        return ReplyMap(pairs)
    }
    return reply
}

private func asSet(reply: Reply): Reply {
    if (let s: ReplySet <- reply) {
        return s
    }
    if (let a: ReplyArray <- reply) {
        return ReplySet(a.items)
    }
    return reply
}

private func asPairs(reply: Reply): Reply {
    if (let a: ReplyArray <- reply) {
        // 已经是嵌套成对形状（RESP3 或已归一）时保持原样
        if (a.items.size == 0 || isPair(a.items[0])) {
            return a
        }
        if (a.items.size % 2 != 0) {
            return a
        }
        let out = ArrayList<Reply>()
        var i = 0
        while (i + 1 < a.items.size) {
            let pair = ArrayList<Reply>()
            pair.add(a.items[i])
            pair.add(a.items[i + 1])
            out.add(ReplyArray(pair))
            i += 2
        }
        return ReplyArray(out)
    }
    return reply
}

private func isPair(item: Reply): Bool {
    match (item) {
        case r: ReplyArray => return r.items.size == 2
        case _ => return false
    }
}
