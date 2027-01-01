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

import cangjie_tpc::charset4cj.charset.Charsets
import cangjie_tpc::charset4cj.charset.encoding.Charset
import fountain::f_ui.layout.*

/** 基于 charset4cj 的文本字节编解码封装；默认 UTF-8。 */
public class TextCodec {
    public static let DEFAULT_CHARSET: Charset = Charsets.UTF8

    public static func encodeText(text: String, charset!: Charset = Charsets.UTF8): Array<Byte> {
        try {
            let out = charset.newEncoder().encode(text)
            let bytes = Array<Byte>(Int64(out.size), repeat: 0)
            for (i in 0..out.size) {
                bytes[Int64(i)] = out[i]
            }
            bytes
        } catch (e: Exception) {
            throw UiException(InvalidArgument, "字符集编码失败：${charset.toString()}")
        }
    }

    public static func decodeText(bytes: Array<Byte>, charset!: Charset = Charsets.UTF8): String {
        try {
            let src = Array<UInt8>(bytes.size, repeat: 0u8)
            for (i in 0..bytes.size) {
                src[i] = UInt8(bytes[i])
            }
            charset.newDecoder().decode(src)
        } catch (e: Exception) {
            throw UiException(InvalidArgument, "字符集解码失败：${charset.toString()}")
        }
    }

    public static func charsetForName(name: String): Option<Charset> {
        Charsets.forName(name)
    }
}
