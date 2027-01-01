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
package fountain::f_view_wasm

import std.collection.{ArrayList, HashMap}

/** 宿主呈现记录。 */
public class WasmPresentedFrame {
    public let widthPx: Int64
    public let heightPx: Int64
    public let rgba: Array<Byte>
    public let generation: Int64

    public init(widthPx: Int64, heightPx: Int64, rgba: Array<Byte>, generation: Int64) {
        this.widthPx = widthPx
        this.heightPx = heightPx
        this.rgba = rgba
        this.generation = generation
    }
}

/** wasm 宿主（JS 胶水）必须提供的能力；不依赖文件/网络/线程。 */
public interface WasmHost {
    func present(widthPx: Int64, heightPx: Int64, rgba: Array<Byte>, generation: Int64): Unit
    func wakeup(): Unit
    func nowMs(): Int64
    func loadFont(family: String): Option<Array<Byte>>
    func readClipboardBytes(): Option<Array<Byte>>
    func writeClipboardBytes(bytes: Array<Byte>): Bool
    /** 把语义树（每行 id|role|label|value|enabled|focused|x,y,w,h）同步为宿主 ARIA 树。 */
    func updateAccessibility(tree: String): Unit
    /** 通过宿主 aria-live 区播报。 */
    func announceAccessibility(text: String): Unit
}

/** 内存宿主替身：记录呈现帧/唤醒/字体，可控时钟。 */
public class MemoryWasmHost <: WasmHost {
    let frames = ArrayList<WasmPresentedFrame>()
    let fonts = HashMap<String, Array<Byte>>()
    var clipBytes: Option<Array<Byte>> = None
    var wakes: Int64 = 0
    var clock: Int64 = 0
    var a11yTree: String = ""
    var a11yAnnouncements: ArrayList<String> = ArrayList<String>()
    var a11yUpdates: Int64 = 0

    public init() {}

    public func present(widthPx: Int64, heightPx: Int64, rgba: Array<Byte>, generation: Int64): Unit {
        this.frames.add(WasmPresentedFrame(widthPx, heightPx, rgba, generation))
    }

    public func wakeup(): Unit {
        this.wakes += 1
    }

    public func nowMs(): Int64 {
        this.clock
    }

    public func loadFont(family: String): Option<Array<Byte>> {
        this.fonts.get(family)
    }

    public func putFont(family: String, bytes: Array<Byte>): Unit {
        this.fonts.add(family, bytes)
    }

    public func readClipboardBytes(): Option<Array<Byte>> {
        match (this.clipBytes) {
            case Some(b) => Some(b.clone())
            case None => None
        }
    }

    public func writeClipboardBytes(bytes: Array<Byte>): Bool {
        this.clipBytes = Some(bytes.clone())
        true
    }

    public func clipboardData(): Option<Array<Byte>> {
        this.readClipboardBytes()
    }

    public func updateAccessibility(tree: String): Unit {
        this.a11yTree = tree
        this.a11yUpdates += 1
    }

    public func announceAccessibility(text: String): Unit {
        this.a11yAnnouncements.add(text)
    }

    public func accessibilityTree(): String {
        this.a11yTree
    }

    public func accessibilityAnnouncements(): Array<String> {
        this.a11yAnnouncements.toArray()
    }

    public func accessibilityUpdateCount(): Int64 {
        this.a11yUpdates
    }

    public func setNow(ms: Int64): Unit {
        this.clock = ms
    }

    public func advance(ms: Int64): Unit {
        this.clock += ms
    }

    public func presented(): Array<WasmPresentedFrame> {
        this.frames.toArray()
    }

    public func presentCount(): Int64 {
        this.frames.size
    }

    public func lastPresented(): Option<WasmPresentedFrame> {
        if (this.frames.size == 0) { None } else { Some(this.frames[this.frames.size - 1]) }
    }

    public func wakeupCount(): Int64 {
        this.wakes
    }
}
