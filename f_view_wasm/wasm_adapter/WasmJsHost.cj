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
// wasm_adapter：cjcj wasm32-js 适配层（独立于常规 cjpm 扫描，编译时按 cjcj 发布说明加入源目录）
package fountain::f_view_wasm

import fountain::f_view_wasm.*

foreign func fview_js_present(ptr: CPointer<Byte>, widthPx: Int64, heightPx: Int64, generation: Int64): Unit
foreign func fview_js_wakeup(): Unit
foreign func fview_js_now_ms(): Int64
foreign func fview_js_load_font(familyPtr: CPointer<Byte>, familyLen: Int64): CPointer<Byte>
foreign func fview_js_clip_read(): CPointer<Byte>
foreign func fview_js_clip_write(ptr: CPointer<Byte>, len: Int64): Int32
foreign func fview_js_a11y_update(ptr: CPointer<Byte>, len: Int64): Unit
foreign func fview_js_a11y_announce(ptr: CPointer<Byte>, len: Int64): Unit

/** 浏览器 JS 宿主：把 WasmHost 能力桥接到 JS 导入函数。 */
public class JsWasmHost <: WasmHost {
    public init() {}

    public func present(widthPx: Int64, heightPx: Int64, rgba: Array<Byte>, generation: Int64): Unit {
        unsafe {
            let h = acquireArrayRawData<Byte>(rgba)
            fview_js_present(h.pointer, widthPx, heightPx, generation)
            releaseArrayRawData(h)
        }
    }

    public func wakeup(): Unit {
        unsafe { fview_js_wakeup() }
    }

    public func nowMs(): Int64 {
        unsafe { fview_js_now_ms() }
    }

    func readHostBytes(ptr: CPointer<Byte>): Option<Array<Byte>> {
        if (ptr.isNull()) { return None }
        unsafe {
            var len: Int64 = 0
            for (i in 0..4) {
                len = len | (Int64(CPointer<Byte>(ptr + i).read()) << (i * 8))
            }
            if (len <= 0 || len > 16 * 1024 * 1024) { return None }
            let out = Array<Byte>(len, repeat: 0)
            for (i in 0..len) {
                out[i] = CPointer<Byte>(ptr + 4 + i).read()
            }
            Some(out)
        }
    }

    public func loadFont(family: String): Option<Array<Byte>> {
        let famBytes = family.toArray()
        unsafe {
            let h = acquireArrayRawData<Byte>(famBytes)
            let ptr = fview_js_load_font(h.pointer, Int64(famBytes.size))
            releaseArrayRawData(h)
            this.readHostBytes(ptr)
        }
    }

    public func readClipboardBytes(): Option<Array<Byte>> {
        unsafe {
            this.readHostBytes(fview_js_clip_read())
        }
    }

    public func writeClipboardBytes(bytes: Array<Byte>): Bool {
        unsafe {
            let h = acquireArrayRawData<Byte>(bytes)
            let ok = fview_js_clip_write(h.pointer, Int64(bytes.size)) != 0
            releaseArrayRawData(h)
            ok
        }
    }

    public func updateAccessibility(tree: String): Unit {
        let bytes = tree.toArray()
        unsafe {
            let h = acquireArrayRawData<Byte>(bytes)
            fview_js_a11y_update(h.pointer, Int64(bytes.size))
            releaseArrayRawData(h)
        }
    }

    public func announceAccessibility(text: String): Unit {
        let bytes = text.toArray()
        unsafe {
            let h = acquireArrayRawData<Byte>(bytes)
            fview_js_a11y_announce(h.pointer, Int64(bytes.size))
            releaseArrayRawData(h)
        }
    }
}
