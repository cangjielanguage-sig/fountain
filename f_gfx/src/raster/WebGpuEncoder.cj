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

import std.collection.ArrayList
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*

/** WebGPU 单批次上传数据：交错顶点（pos.xy, uv, rgba 共 8 个 float32）、uint32 索引、可选纹理与裁剪。 */
public class WebGpuUpload {
    public let kind: String
    public let vertices: Array<Float32>
    public let indices: Array<UInt32>
    public let texture: Option<Bitmap>
    public let clip: Option<Rect>
    public let bounds: Rect

    public init(kind: String, vertices: Array<Float32>, indices: Array<UInt32>,
        texture!: Option<Bitmap> = None, clip!: Option<Rect> = None,
        bounds!: Rect = Rect(0.0, 0.0, 0.0, 0.0)) {
        this.kind = kind
        this.vertices = vertices
        this.indices = indices
        this.texture = texture
        this.clip = clip
        this.bounds = bounds
    }

    public func vertexCount(): Int64 {
        this.vertices.size / 8
    }
}

/** WebGPU 帧：WGSL 着色器源码 + 每批次上传数据（由 JS 宿主绑定 navigator.gpu 管线执行）。 */
public class WebGpuFrame {
    public let shaderSource: String
    public let draws: Array<WebGpuUpload>
    public let bounds: Option<Rect>
    public let stats: GpuBatchStats

    public init(shaderSource: String, draws: Array<WebGpuUpload>, bounds: Option<Rect>, stats: GpuBatchStats) {
        this.shaderSource = shaderSource
        this.draws = draws
        this.bounds = bounds
        this.stats = stats
    }
}

/** WebGPU/WGSL 批次编码器：把 GL 批次转换为 WebGPU 顶点/索引缓冲与 scissor 描述，供 wasm 宿主在 GPUDevice 上执行。 */
public class WebGpuEncoder {
    public init() {}

    public static func shaderWgsl(): String {
        """
struct Uniforms {
    viewport: vec2<f32>,
    _pad: vec2<f32>,
};
@group(0) @binding(0) var<uniform> u: Uniforms;
@group(0) @binding(1) var uTex: texture_2d<f32>;
@group(0) @binding(2) var uSamp: sampler;

struct VIn {
    @location(0) pos: vec2<f32>,
    @location(1) uv: vec2<f32>,
    @location(2) color: vec4<f32>,
};
struct VOut {
    @builtin(position) clip: vec4<f32>,
    @location(0) uv: vec2<f32>,
    @location(1) color: vec4<f32>,
};
@vertex
fn vs(in: VIn) -> VOut {
    var o: VOut;
    let p = in.pos / u.viewport;
    o.clip = vec4<f32>(p.x * 2.0 - 1.0, 1.0 - p.y * 2.0, 0.0, 1.0);
    o.uv = in.uv;
    o.color = in.color;
    return o;
}
@fragment
fn fs(in: VOut) -> @location(0) vec4<f32> {
    let c = in.color * textureSample(uTex, uSamp, in.uv);
    return vec4<f32>(c.rgb * c.a, c.a);
}
"""
    }

    public func encode(scene: DrawScene): WebGpuFrame {
        let gl = GpuCommandEncoder().encode(scene)
        let draws = ArrayList<WebGpuUpload>()
        for (b in gl.batches) {
            if (b.vertices.size == 0 || b.indices.size == 0) { continue }
            let verts = Array<Float32>(b.vertices.size * 8, repeat: Float32(0.0))
            for (i in 0..b.vertices.size) {
                let v = b.vertices[i]
                verts[i * 8] = Float32(v.x)
                verts[i * 8 + 1] = Float32(v.y)
                verts[i * 8 + 2] = Float32(v.u)
                verts[i * 8 + 3] = Float32(v.v)
                verts[i * 8 + 4] = Float32(v.r)
                verts[i * 8 + 5] = Float32(v.g)
                verts[i * 8 + 6] = Float32(v.b)
                verts[i * 8 + 7] = Float32(v.a * b.opacity)
            }
            let idx = Array<UInt32>(b.indices.size, { i => UInt32(b.indices[i]) })
            draws.add(WebGpuUpload(b.kind, verts, idx, texture: b.texture, clip: b.clip, bounds: b.bounds))
        }
        WebGpuFrame(shaderWgsl(), draws.toArray(), gl.bounds, gl.stats)
    }
}
