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
package fountain::fprobe.collect.hw

import std.collection.ArrayList
import std.convert.*

/** 按空白切分一行；空字段丢弃，供硬件命令输出解析共用。 */
func splitTokens(line: String @ local?): Array<String> {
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

/** 把 `tokens[start..]` 用单空格拼回，用于恢复带空格的单位或描述。 */
func joinTokens(tokens: Array<String> @ local?, start: Int64): String {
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

func tryFloat(token: String): ?Float64 {
    Float64.tryParse(token)
}

/** 参数中任何空白都会破坏「参数数组直传」的边界。 */
func hasWhitespace(value: String @ local?): Bool {
    let localValue: String @ local! = String(value) @ local!
    localValue.contains(' ') || localValue.contains('\t') || localValue.contains('\n') ||
        localValue.contains('\r')
}

/** 拒绝会改变 shell 语义的字符，即使当前实现从不经过 shell。 */
func hasShellMeta(value: String @ local?): Bool {
    let localValue: String @ local! = String(value) @ local!
    localValue.contains('`') || localValue.contains('$') || localValue.contains(';') ||
        localValue.contains('&') || localValue.contains('|') || localValue.contains('<') ||
        localValue.contains('>') || localValue.contains('\\') || localValue.contains('\'') ||
        localValue.contains('"') || localValue.contains('(') || localValue.contains(')')
}

func stripQuotes(value: String @ local?): String {
    let localValue: String @ local! = String(value) @ local!
    let text: String @ local! = localValue.trimAscii()
    if (text.size >= 2 && text.startsWith("\"") && text.endsWith("\"")) {
        return String(text[1..text.size - 1])
    }
    if (text.size >= 2 && text.startsWith("'") && text.endsWith("'")) {
        return String(text[1..text.size - 1])
    }
    String(text)
}
