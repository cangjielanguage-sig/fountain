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

import std.math.*
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*

/** 非 Linux/Windows 目标的 OpenGL ES 后端占位：保留统一 API，渲染回退到批次光栅器并标记降级。 */
@When[os != "Linux" && os != "Windows"]
public class EglGlesRenderer <: Painter {
    public init() {}

    public static func isAvailable(): Bool {
        false
    }

    public func backendName(): String {
        "none"
    }

    public func versionString(): String {
        ""
    }

    public func failureText(): String {
        "egl-unavailable"
    }

    public func render(scene: DrawScene, target: Bitmap): RenderStats {
        let stats = GpuBatchRasterizer().render(scene, target)
        stats.markDegraded("egl-unavailable")
        stats
    }

    public func renderDirty(scene: DrawScene, target: Bitmap, dirty: Rect): RenderStats {
        let stats = this.render(scene, target)
        stats.dirtyArea = Int64(max(0.0, dirty.width) * max(0.0, dirty.height))
        stats
    }

    public func close(): Unit {}
}
