// f_view_wasm WebGPU 后端：把 WebGpuEncoder 产出的帧（draws: 顶点/索引/纹理/裁剪）提交到浏览器 WebGPU 上下文。
// 与 f_gfx/src/raster/WebGpuEncoder.cj 的 WGSL 与交错顶点布局（pos.xy, uv, rgba = 8×f32）保持一致。
// 用法：const backend = await createWebGpuBackend(canvas, frame.shaderSource);
//       backend.render(frame, width, height);

export async function createWebGpuBackend(canvas, shaderSource) {
  if (typeof navigator === "undefined" || !navigator.gpu) return null;
  const adapter = await navigator.gpu.requestAdapter();
  if (!adapter) return null;
  const device = await adapter.requestDevice();
  const context = canvas.getContext("webgpu");
  const format = navigator.gpu.getPreferredCanvasFormat();
  context.configure({ device, format, alphaMode: "premultiplied" });

  const module = device.createShaderModule({ code: shaderSource });
  const pipeline = device.createRenderPipeline({
    layout: "auto",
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
        format,
        blend: {
          color: { srcFactor: "one", dstFactor: "one-minus-src-alpha", operation: "add" },
          alpha: { srcFactor: "one", dstFactor: "one-minus-src-alpha", operation: "add" },
        },
      }],
    },
    primitive: { topology: "triangle-list" },
  });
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
  const bindGroupLayout = pipeline.getBindGroupLayout(0);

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

  async function render(frame, width, height) {
    if (canvas.width !== width) canvas.width = width;
    if (canvas.height !== height) canvas.height = height;
    device.queue.writeBuffer(uniformBuffer, 0,
      new Float32Array([width, height, 0, 0]));

    const encoder = device.createCommandEncoder();
    const pass = encoder.beginRenderPass({
      colorAttachments: [{
        view: context.getCurrentTexture().createView(),
        clearValue: { r: 0, g: 0, b: 0, a: 0 },
        loadOp: "clear",
        storeOp: "store",
      }],
    });
    pass.setPipeline(pipeline);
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
    pass.end();
    device.queue.submit([encoder.finish()]);
  }

  return { device, pipeline, render, whiteTexture: white };
}
