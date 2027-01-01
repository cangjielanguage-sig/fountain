// f_view_wasm WebGPU 后端：把 WebGpuEncoder 产出的帧（draws: 顶点/索引/纹理/裁剪）提交到浏览器 WebGPU 上下文。
// 与 f_gfx/src/raster/WebGpuEncoder.cj 的 WGSL 与交错顶点布局（pos.xy, uv, rgba = 8×f32）保持一致。
// 用法：const backend = await createWebGpuBackend(canvas, frame.shaderSource);
//       backend.render(frame, width, height);

export const WEBGPU_WGSL = `struct Uniforms {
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
`;

export async function createWebGpuBackend(canvas, shaderSource = WEBGPU_WGSL) {
  if (typeof navigator === "undefined" || !navigator.gpu) return null;
  const adapter = await navigator.gpu.requestAdapter();
  if (!adapter) return null;
  const device = await adapter.requestDevice();
  const context = canvas.getContext("webgpu");
  const format = navigator.gpu.getPreferredCanvasFormat();
  context.configure({ device, format, alphaMode: "premultiplied" });

  const module = device.createShaderModule({ code: shaderSource });
  const bindGroupLayout = device.createBindGroupLayout({
    entries: [
      { binding: 0, visibility: GPUShaderStage.VERTEX, buffer: { type: "uniform" } },
      { binding: 1, visibility: GPUShaderStage.FRAGMENT, texture: { sampleType: "float" } },
      { binding: 2, visibility: GPUShaderStage.FRAGMENT, sampler: { type: "filtering" } },
    ],
  });
  const pipelineLayout = device.createPipelineLayout({ bindGroupLayouts: [bindGroupLayout] });
  function makePipeline(targetFormat) {
    return device.createRenderPipeline({
      layout: pipelineLayout,
      vertex: {
        module,
        entryPoint: "vs",
        buffers: [{
          arrayStride: 32,
          attributes: [
            { shaderLocation: 0, offset: 0, format: "float32x2" },
            { shaderLocation: 1, offset: 8, format: "float32x2" },
            { shaderLocation: 2, offset: 16, format: "float32x4" },
          ],
        }],
      },
      fragment: {
        module,
        entryPoint: "fs",
        targets: [{
          format: targetFormat,
          blend: {
            color: { srcFactor: "one", dstFactor: "one-minus-src-alpha", operation: "add" },
            alpha: { srcFactor: "one", dstFactor: "one-minus-src-alpha", operation: "add" },
          },
        }],
      },
      primitive: { topology: "triangle-list" },
    });
  }
  const pipeline = makePipeline(format);
  const offscreenPipeline = format === "rgba8unorm" ? pipeline : makePipeline("rgba8unorm");
  const sampler = device.createSampler({ magFilter: "linear", minFilter: "linear" });
  const uniformBuffer = device.createBuffer({
    size: 16,
    usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
  });
  const white = device.createTexture({
    size: [1, 1, 1],
    format: "rgba8unorm",
    usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
  });
  device.queue.writeTexture({ texture: white }, new Uint8Array([255, 255, 255, 255]),
    { bytesPerRow: 4 }, [1, 1, 1]);
  const whiteView = white.createView();

  function uploadBuffer(data, usage) {
    const bytes = new Uint8Array(data.buffer, data.byteOffset, data.byteLength);
    const size = Math.max(4, Math.ceil(bytes.byteLength / 4) * 4);
    const buffer = device.createBuffer({ size, usage: usage | GPUBufferUsage.COPY_DST });
    device.queue.writeBuffer(buffer, 0, bytes);
    return buffer;
  }

  function uploadTexture(tex) {
    const texture = device.createTexture({
      size: [tex.width, tex.height, 1],
      format: "rgba8unorm",
      usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
    });
    device.queue.writeTexture({ texture }, new Uint8Array(tex.pixels),
      { bytesPerRow: tex.width * 4 }, [tex.width, tex.height, 1]);
    return texture;
  }

  function writeViewport(width, height) {
    device.queue.writeBuffer(uniformBuffer, 0, new Float32Array([width, height, 0, 0]));
  }

  function runDraws(pass, pipelineToUse, frame, width, height) {
    pass.setPipeline(pipelineToUse);
    for (const draw of frame.draws) {
      const vbuf = uploadBuffer(new Float32Array(draw.vertices), GPUBufferUsage.VERTEX);
      const ibuf = uploadBuffer(new Uint32Array(draw.indices), GPUBufferUsage.INDEX);
      const texture = draw.texture ? uploadTexture(draw.texture) : white;
      const view = draw.texture ? texture.createView() : whiteView;
      const bindGroup = device.createBindGroup({
        layout: bindGroupLayout,
        entries: [
          { binding: 0, resource: { buffer: uniformBuffer } },
          { binding: 1, resource: view },
          { binding: 2, resource: sampler },
        ],
      });
      pass.setBindGroup(0, bindGroup);
      if (draw.clip) {
        const x = Math.max(0, Math.floor(draw.clip.x));
        const y = Math.max(0, Math.floor(draw.clip.y));
        const w = Math.max(0, Math.min(width, Math.ceil(draw.clip.x + draw.clip.width)) - x);
        const h = Math.max(0, Math.min(height, Math.ceil(draw.clip.y + draw.clip.height)) - y);
        pass.setScissorRect(x, y, w, h);
      } else {
        pass.setScissorRect(0, 0, width, height);
      }
      pass.setVertexBuffer(0, vbuf);
      pass.setIndexBuffer(ibuf, "uint32");
      pass.drawIndexed(draw.indices.length, 1, 0, 0, 0);
    }
  }

  async function render(frame, width, height) {
    if (canvas.width !== width) canvas.width = width;
    if (canvas.height !== height) canvas.height = height;
    writeViewport(width, height);
    const encoder = device.createCommandEncoder();
    const pass = encoder.beginRenderPass({
      colorAttachments: [{
        view: context.getCurrentTexture().createView(),
        clearValue: { r: 0, g: 0, b: 0, a: 0 },
        loadOp: "clear",
        storeOp: "store",
      }],
    });
    runDraws(pass, pipeline, frame, width, height);
    pass.end();
    device.queue.submit([encoder.finish()]);
  }

  // 离屏纹理渲染并回读 RGBA8（测试/像素验收/截帧；不依赖 Canvas 呈现）。
  async function renderToTexture(frame, width, height) {
    writeViewport(width, height);
    const target = device.createTexture({
      size: [width, height, 1],
      format: "rgba8unorm",
      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC,
    });
    const encoder = device.createCommandEncoder();
    const pass = encoder.beginRenderPass({
      colorAttachments: [{
        view: target.createView(),
        clearValue: { r: 0, g: 0, b: 0, a: 0 },
        loadOp: "clear",
        storeOp: "store",
      }],
    });
    runDraws(pass, offscreenPipeline, frame, width, height);
    pass.end();
    const bytesPerRow = Math.ceil(width * 4 / 256) * 256;
    const read = device.createBuffer({
      size: bytesPerRow * height,
      usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ,
    });
    encoder.copyTextureToBuffer({ texture: target },
      { buffer: read, bytesPerRow, rowsPerImage: height }, [width, height, 1]);
    device.queue.submit([encoder.finish()]);
    await read.mapAsync(GPUMapMode.READ);
    const mapped = new Uint8Array(read.getMappedRange());
    const out = new Uint8Array(width * height * 4);
    for (let y = 0; y < height; y++) {
      const src = y * bytesPerRow;
      const dst = y * width * 4;
      out.set(mapped.subarray(src, src + width * 4), dst);
      // 反预乘，返回与 Bitmap/Canvas 一致的直通 RGBA
      for (let x = 0; x < width; x++) {
        const i = dst + x * 4;
        const a = out[i + 3];
        if (a > 0 && a < 255) {
          out[i] = Math.min(255, Math.round(out[i] * 255 / a));
          out[i + 1] = Math.min(255, Math.round(out[i + 1] * 255 / a));
          out[i + 2] = Math.min(255, Math.round(out[i + 2] * 255 / a));
        }
      }
    }
    read.unmap();
    read.destroy();
    target.destroy();
    return out;
  }

  return { device, pipeline, offscreenPipeline, render, renderToTexture, whiteTexture: white };
}
