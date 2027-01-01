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
package fountain::f_gfx.base

public class GfxResourceStats {
    public static var liveCount: Int64 = 0
    public static var liveBytes: Int64 = 0

    public static func reset(): Unit {
        liveCount = 0
        liveBytes = 0
    }

    static func onCreated(bytes: Int64): Unit {
        liveCount += 1
        liveBytes += bytes
    }

    static func onReleased(bytes: Int64): Unit {
        liveCount -= 1
        liveBytes -= bytes
    }
}

public open class GfxResource <: Resource {
    protected let resourceLabel: String
    protected let resourceBytes: Int64
    protected var refCount: Int64 = 1
    protected var closed: Bool = false

    public init(label: String, bytes: Int64) {
        this.resourceLabel = label
        this.resourceBytes = bytes
        GfxResourceStats.onCreated(bytes)
    }

    public func label(): String {
        return this.resourceLabel
    }

    public func byteSize(): Int64 {
        return this.resourceBytes
    }

    public func refCountValue(): Int64 {
        return this.refCount
    }

    public func retain(): Unit {
        if (this.closed) {
            throw GfxException(InvalidArgument, "资源已释放，不能 retain：${this.resourceLabel}")
        }
        this.refCount += 1
    }

    public func release(): Unit {
        if (this.closed) {
            return
        }
        this.refCount -= 1
        if (this.refCount <= 0) {
            this.closed = true
            this.refCount = 0
            GfxResourceStats.onReleased(this.resourceBytes)
            this.dispose()
        }
    }

    public func isClosed(): Bool {
        return this.closed
    }

    public func close(): Unit {
        this.release()
    }

    public open func dispose(): Unit {
    }
}
