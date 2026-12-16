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
package fountain::fprobe.collect.proc

import std.collection.ArrayList
import std.convert.*

/**
 * 按空白切分一行文本。
 *
 * `/proc` 与 `df -P` 都可能有连续空格；空字段直接丢弃，保持列序号稳定。
 */
func splitWhitespace(line: String @ local?): Array<String> {
    let localLine: String @ local! = String(line) @ local!
    let result: ArrayList<String> @ local! = ArrayList<String>() @ local!
    for (part in localLine.split(" ")) {
        let partLocal: String @ local! = String(part) @ local!
        let trimmed: String @ local! = partLocal.trimAscii()
        if (!trimmed.isEmpty()) {
            result.add(trimmed)
        }
    }
    let out: Array<String> = Array<String>(result.size, repeat: "")
    for (i in 0..result.size) {
        out[i] = String(result[i])
    }
    out
}

/** 把 `tokens[start..]` 重新用单空格拼接，用于恢复带空格的挂载点。 */
func joinFrom(tokens: Array<String> @ local?, start: Int64): String {
    if (start >= tokens.size) {
        return ""
    }
    let builder: StringBuilder @ local! = StringBuilder() @ local!
    let sep: String @ local! = " "
    var first = true
    for (i in start..tokens.size) {
        let token: String @ local! = String(tokens[i]) @ local!
        if (!first) {
            builder.append(sep)
        }
        builder.append(token)
        first = false
    }
    let joined: String @ local! = builder.toString()
    "${joined}"
}

/** 解析成功返回 Some；供各探针把「格式错误」统一收敛为 COLLECT 错误。 */
func tryInt64(token: String): ?Int64 {
    Int64.tryParse(token)
}

func tryFloat64(token: String): ?Float64 {
    Float64.tryParse(token)
}

/** 把百分比裁剪到 0..100，避免内核计数回绕或时钟回退产生越界值。 */
func clampPercent(value: Float64): Float64 {
    if (value < 0.0) {
        0.0
    } else if (value > 100.0) {
        100.0
    } else {
        value
    }
}

func nonNegativeDelta(current: Int64, previous: Int64): Int64 {
    let delta = current - previous
    if (delta < 0) {
        0
    } else {
        delta
    }
}
