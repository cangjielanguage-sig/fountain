/*
Copyright (c) 2027 WuJingrun（吴京润）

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
package fountain::f_ui.text

/** 文本编辑基础操作：UTF-8 字节偏移且落在 rune 边界。 */
public class TextEditOps {
    public static func clampOffset(text: String, offset: Int64): Int64 {
        if (offset <= 0) { 0 } else if (offset >= text.size) { text.size } else { offset }
    }

    public static func prevRuneBoundary(text: String, offset: Int64): Int64 {
        var i = clampOffset(text, offset)
        if (i <= 0) { return 0 }
        i -= 1
        while (i > 0 && (Int64(text[i]) & 0xC0) == 0x80) {
            i -= 1
        }
        i
    }

    public static func nextRuneBoundary(text: String, offset: Int64): Int64 {
        let len = text.size
        if (offset >= len) { return len }
        if (offset < 0) { return 0 }
        var i = offset + 1
        while (i < len && (Int64(text[i]) & 0xC0) == 0x80) {
            i += 1
        }
        if (i > len) { len } else { i }
    }

    public static func selectionRange(anchor: Int64, caret: Int64): (Int64, Int64) {
        if (anchor <= caret) { (anchor, caret) } else { (caret, anchor) }
    }

    public static func replaceRange(text: String, start: Int64, end: Int64, insert: String): (String, Int64) {
        let s = clampOffset(text, start)
        let e = clampOffset(text, end)
        let lo = if (s <= e) { s } else { e }
        let hi = if (s <= e) { e } else { s }
        let out = if (lo == 0) {
            if (hi >= text.size) { insert } else { insert + text[hi..text.size] }
        } else {
            if (hi >= text.size) { text[0..lo] + insert } else { text[0..lo] + insert + text[hi..text.size] }
        }
        (out, lo + insert.size)
    }

    public static func deleteBackward(text: String, caret: Int64): (String, Int64) {
        let c = clampOffset(text, caret)
        if (c <= 0) { return (text, 0) }
        let p = prevRuneBoundary(text, c)
        replaceRange(text, p, c, "")
    }

    public static func deleteForward(text: String, caret: Int64): (String, Int64) {
        let c = clampOffset(text, caret)
        if (c >= text.size) { return (text, c) }
        let n = nextRuneBoundary(text, c)
        replaceRange(text, c, n, "")
    }
}
