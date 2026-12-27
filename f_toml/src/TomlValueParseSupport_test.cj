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

internal func readTomlValue(text: String, options!: TomlParserOptions = TomlParserOptions()): TomlValue {
    TomlScanner(text, options: options).readValue()
}

internal func expectInt(text: String): Int64 {
    match (readTomlValue(text)) {
        case TomlValue.IntegerValue(value) => return value
        case _ => ()
    }
    fail("期望整数值：${text}")
    throw TomlException("unreachable")
}

internal func expectFloat(text: String): Float64 {
    match (readTomlValue(text)) {
        case TomlValue.FloatValue(value) => return value
        case _ => ()
    }
    fail("期望浮点值：${text}")
    throw TomlException("unreachable")
}

internal func expectBool(text: String): Bool {
    match (readTomlValue(text)) {
        case TomlValue.BooleanValue(value) => return value
        case _ => ()
    }
    fail("期望布尔值：${text}")
    throw TomlException("unreachable")
}

internal func expectString(text: String): String {
    match (readTomlValue(text)) {
        case TomlValue.StringValue(value) => return value
        case _ => ()
    }
    fail("期望字符串值：${text}")
    throw TomlException("unreachable")
}

internal func expectArrayValue(text: String, options!: TomlParserOptions = TomlParserOptions()): TomlArray {
    match (readTomlValue(text, options: options)) {
        case TomlValue.ArrayValue(value) => return value
        case _ => ()
    }
    fail("期望数组值：${text}")
    throw TomlException("unreachable")
}

internal func expectTableValue(text: String, options!: TomlParserOptions = TomlParserOptions()): TomlTable {
    match (readTomlValue(text, options: options)) {
        case TomlValue.TableValue(value) => return value
        case _ => ()
    }
    fail("期望内联表值：${text}")
    throw TomlException("unreachable")
}

internal func expectOffsetDateTime(text: String): TomlOffsetDateTime {
    match (readTomlValue(text)) {
        case TomlValue.OffsetDateTimeValue(value) => return value
        case _ => ()
    }
    fail("期望偏移日期时间：${text}")
    throw TomlException("unreachable")
}

internal func expectLocalDateTime(text: String): TomlLocalDateTime {
    match (readTomlValue(text)) {
        case TomlValue.LocalDateTimeValue(value) => return value
        case _ => ()
    }
    fail("期望本地日期时间：${text}")
    throw TomlException("unreachable")
}

internal func expectLocalDate(text: String): TomlLocalDate {
    match (readTomlValue(text)) {
        case TomlValue.LocalDateValue(value) => return value
        case _ => ()
    }
    fail("期望本地日期：${text}")
    throw TomlException("unreachable")
}

internal func expectLocalTime(text: String): TomlLocalTime {
    match (readTomlValue(text)) {
        case TomlValue.LocalTimeValue(value) => return value
        case _ => ()
    }
    fail("期望本地时间：${text}")
    throw TomlException("unreachable")
}
