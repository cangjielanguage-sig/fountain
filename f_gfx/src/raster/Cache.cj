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
package fountain::f_gfx.raster

import std.collection.{ArrayList, HashMap}
import fountain::f_gfx.base.*

public class ContentCache {
    let entries = HashMap<String, Bitmap>()
    let order = ArrayList<String>()
    public let maxBytes: Int64
    public var hits: Int64 = 0
    public var misses: Int64 = 0
    public var usedBytes: Int64 = 0

    public init(maxBytes!: Int64 = 32 * 1024 * 1024) {
        this.maxBytes = if (maxBytes < 1) { 1 } else { maxBytes }
    }

    public func get(key: String): Option<Bitmap> {
        match (this.entries.get(key)) {
            case Some(b) =>
                this.hits += 1
                Some(b)
            case None =>
                this.misses += 1
                None
        }
    }

    public func put(key: String, bitmap: Bitmap): Unit {
        let bytes = Int64(bitmap.width * bitmap.height) * 4
        if (bytes > this.maxBytes) {
            return
        }
        match (this.entries.get(key)) {
            case Some(old) =>
                this.usedBytes -= Int64(old.width * old.height) * 4
            case None =>
                this.order.add(key)
        }
        this.entries.add(key, bitmap)
        this.usedBytes += bytes
        while (this.usedBytes > this.maxBytes && this.order.size > 0) {
            let evict = this.order.remove(at: 0)
            match (this.entries.get(evict)) {
                case Some(old) =>
                    this.usedBytes -= Int64(old.width * old.height) * 4
                    this.entries.remove(evict)
                case None => ()
            }
        }
    }

    public func clear(): Unit {
        this.entries.clear()
        this.order.clear()
        this.usedBytes = 0
    }

    public func size(): Int64 { this.entries.size }
}
