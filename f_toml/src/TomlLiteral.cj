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
package fountain::f_toml

import std.collection.ArrayList
import std.convert.*

internal func joinTexts(items: Array<String>, separator: String): String {
    var out = ""
    for (i in 0..items.size) {
        if (i > 0) {
            out += separator
        }
        out += items[i]
    }
    out
}

internal func hasFloatMarker(text: String): Bool {
    for (r in text.runes()) {
        let cp = r.position()
        if (cp == 46 || cp == 101 || cp == 69) {
            return true
        }
    }
    false
}

internal func literalFloat(value: Float64): String {
    if (value.isNaN()) {
        return "nan"
    }
    if (value.isInf()) {
        if (value < 0.0) {
            return "-inf"
        }
        return "inf"
    }
    if (value == 0.0) {
        if (1.0 / value < 0.0) {
            return "-0.0"
        }
        return "0.0"
    }
    var best = value.format(".17g")
    var precision: Int64 = 1
    while (precision <= 17) {
        let candidate = value.format(".${precision}g")
        match (Float64.tryParse(candidate)) {
            case Some(parsed) => if (parsed == value) {
                best = candidate
                break
            }
            case None => ()
        }
        precision++
    }
    if (hasFloatMarker(best)) {
        best
    } else {
        "${best}.0"
    }
}

internal func tomlLiteral(value: TomlValue): String {
    match (value) {
        case TomlValue.StringValue(text) => quoteBasicString(text)
        case TomlValue.IntegerValue(number) => number.toString()
        case TomlValue.FloatValue(number) => literalFloat(number)
        case TomlValue.BooleanValue(flag) => if (flag) {
            "true"
        } else {
            "false"
        }
        case TomlValue.OffsetDateTimeValue(value) => value.toString()
        case TomlValue.LocalDateTimeValue(value) => value.toString()
        case TomlValue.LocalDateValue(value) => value.toString()
        case TomlValue.LocalTimeValue(value) => value.toString()
        case TomlValue.ArrayValue(array) =>
            let parts = ArrayList<String>()
            for (item in array.items) {
                parts.add(tomlLiteral(item))
            }
            "[${joinTexts(parts.toArray(), ", ")}]"
        case TomlValue.TableValue(table) =>
            if (table.entries.size == 0) {
                "{}"
            } else {
                let parts = ArrayList<String>()
                for (entry in table.entries) {
                    parts.add("${formatKeySegment(entry.key)} = ${tomlLiteral(entry.value)}")
                }
                "{ ${joinTexts(parts.toArray(), ", ")} }"
            }
    }
}
