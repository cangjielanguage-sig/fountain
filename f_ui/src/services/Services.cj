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
package fountain::f_ui.services

import fountain::f_gfx.geom.Rect
import fountain::f_ui.text.TextCodec

/** 系统剪贴板服务：字节为通用载体，文本编解码由控件字符集决定（默认 UTF-8）。 */
public interface ClipboardService {
    func readBytes(): Option<Array<Byte>>
    func writeBytes(bytes: Array<Byte>): Bool
}

/** 剪贴板文本便捷读写（UTF-8，默认字符集）。 */
public class ClipboardText {
    public static func readText(cb: ClipboardService): Option<String> {
        match (cb.readBytes()) {
            case Some(bytes) =>
                try {
                    Some(TextCodec.decodeText(bytes))
                } catch (e: Exception) {
                    None
                }
            case None => None
        }
    }

    public static func writeText(cb: ClipboardService, text: String): Bool {
        cb.writeBytes(TextCodec.encodeText(text))
    }
}

/** 输入法服务：编辑控件聚焦时启动/更新光标矩形（物理像素），失焦时停止。 */
public interface ImeService {
    func startIme(cursorRect: Rect): Unit
    func updateImeCursor(cursorRect: Rect): Unit
    func stopIme(): Unit
}
