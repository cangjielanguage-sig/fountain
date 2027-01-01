import { createWebGpuBackend, WEBGPU_WGSL } from "../webgpu_backend.js";

function quad(x, y, w, h, c, opts = {}) {
  const verts = new Float32Array([
    x, y, 0, 0, c[0], c[1], c[2], c[3],
    x + w, y, 1, 0, c[0], c[1], c[2], c[3],
    x + w, y + h, 1, 1, c[0], c[1], c[2], c[3],
    x, y + h, 0, 1, c[0], c[1], c[2], c[3],
  ]);
  return {
    kind: "rect", vertices: verts, indices: new Uint32Array([0, 1, 2, 2, 3, 0]),
    texture: opts.texture ?? null, clip: opts.clip ?? null,
    bounds: { x, y, width: w, height: h },
  };
}

(async () => {
  const out = document.getElementById("out");
  try {
    const canvas = document.getElementById("c");
    const backend = await createWebGpuBackend(canvas, WEBGPU_WGSL);
    if (!backend) throw new Error("no WebGPU adapter");
    const blue = new Uint8Array(2 * 2 * 4);
    for (let i = 0; i < 16; i += 4) { blue[i] = 0; blue[i + 1] = 0; blue[i + 2] = 255; blue[i + 3] = 255; }
    const frame = { draws: [
      quad(0, 0, 96, 64, [1, 0, 0, 1]),
      quad(0, 0, 96, 64, [0, 1, 0, 1], { clip: { x: 0, y: 0, width: 16, height: 16 } }),
      quad(50, 8, 20, 20, [1, 1, 1, 1], { texture: { width: 2, height: 2, pixels: blue } }),
      quad(20, 40, 20, 16, [1, 1, 1, 0.5]),
    ] };
    backend.device.pushErrorScope("validation");
    await backend.render(frame, 96, 64);
    await backend.device.queue.onSubmittedWorkDone();
    const err = await backend.device.popErrorScope();
    await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));
    window.__WG_CANVAS__ = { ready: true, error: err || null };
    out.textContent = "READY " + (err || "");
  } catch (e) {
    window.__WG_CANVAS__ = { ready: false, error: String(e && e.stack || e) };
    out.textContent = "ERR " + e;
  }
})();
