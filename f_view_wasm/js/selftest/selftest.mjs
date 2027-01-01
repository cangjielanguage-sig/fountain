import { createWebGpuBackend, WEBGPU_WGSL } from "../webgpu_backend.js";
import {
  attachFViewWasm, attachImeInput, createClipboardHost, createAccessibilityBridge,
} from "../f_view_wasm.js";

const results = [];
function check(name, cond, detail = "") {
  results.push({ name, ok: !!cond, detail });
}
function near(a, b, tol) { return Math.abs(a - b) <= tol; }
function pixel(data, w, x, y) {
  const i = (y * w + x) * 4;
  return { r: data[i], g: data[i + 1], b: data[i + 2], a: data[i + 3] };
}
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

async function testGlue() {
  const container = document.getElementById("a11yContainer");
  const bridge = createAccessibilityBridge(container);
  bridge.update("n1|button|Run||1|0|1.0,2.0,30.0,12.0\nn2|text|Hi||1|1|5.0,6.0,20.0,10.0\n");
  const root = container.firstElementChild;
  check("a11y root role", root.getAttribute("role") === "application");
  const btn = root.children[0];
  check("a11y aria button", btn.getAttribute("role") === "button" && btn.getAttribute("aria-label") === "Run");
  check("a11y bounds attr", btn.getAttribute("data-bounds") === "1.0,2.0,30.0,12.0");
  bridge.announce("已点击");
  const live = container.children[1];
  check("a11y aria-live", live.getAttribute("aria-live") === "polite" && live.textContent === "已点击");
  bridge.update("n2|text|Hi2||1|1|5.0,6.0,20.0,10.0\n");
  check("a11y tree removal", bridge.tree().includes("Hi2") && root.children.length === 1 && bridge.lastAnnouncement() === "已点击");

  const imeEmit = [];
  const ime = attachImeInput(container, (kind, text, caret) => imeEmit.push([kind, text, caret]));
  const input = container.querySelector("input");
  check("ime hidden input", !!input && input.style.opacity === "0");
  input.dispatchEvent(new CompositionEvent("compositionstart"));
  input.dispatchEvent(new CompositionEvent("compositionupdate", { data: "ni" }));
  input.dispatchEvent(new CompositionEvent("compositionend", { data: "你好" }));
  check("ime events", imeEmit.length === 3 && imeEmit[0][0] === "imePreedit" && imeEmit[1][1] === "ni" &&
    imeEmit[2][0] === "imeCommit" && imeEmit[2][1] === "你好");
  ime.focus(); ime.blur(); ime.cancel();

  const clip = createClipboardHost();
  const written = await clip.writeBytes(new TextEncoder().encode("hi"));
  const readBack = await clip.readBytes();
  check("clipboard fallback", written === true && readBack && new TextDecoder().decode(readBack) === "hi");

  const canvas = document.getElementById("glueCanvas");
  const calls = [];
  const stub = {
    fview_frame: (id) => calls.push(["frame", id]),
    fview_pointer: (id, kind, x, y, button) => calls.push(["pointer", id, kind, x, y, button]),
    fview_key: (id, down, key, shift, ctrl, alt, meta) => calls.push(["key", id, down, key, shift, ctrl, alt, meta]),
    fview_wheel: (id, x, y, dx, dy) => calls.push(["wheel", id, x, y, dx, dy]),
    fview_resize: (id, w, h, dpr) => calls.push(["resize", id, w, h, dpr]),
    fview_focus: (id, focused) => calls.push(["focus", id, focused]),
    fview_close: (id) => calls.push(["close", id]),
  };
  const glue = attachFViewWasm(canvas, stub, 7);
  const rect = canvas.getBoundingClientRect();
  const dpr = window.devicePixelRatio || 1;
  canvas.dispatchEvent(new PointerEvent("pointerdown", { clientX: rect.left + 10, clientY: rect.top + 20, button: 0 }));
  canvas.dispatchEvent(new PointerEvent("pointermove", { clientX: rect.left + 12, clientY: rect.top + 22 }));
  canvas.dispatchEvent(new PointerEvent("pointerup", { clientX: rect.left + 14, clientY: rect.top + 24, button: 0 }));
  canvas.dispatchEvent(new WheelEvent("wheel", { clientX: rect.left + 5, clientY: rect.top + 6, deltaX: 1, deltaY: -2, cancelable: true }));
  window.dispatchEvent(new KeyboardEvent("keydown", { key: "a", ctrlKey: true }));
  window.dispatchEvent(new KeyboardEvent("keyup", { key: "a" }));
  window.dispatchEvent(new Event("blur"));
  window.dispatchEvent(new Event("focus"));
  await new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)));
  check("glue frame queued", calls.some((c) => c[0] === "frame" && c[1] === 7));
  const down = calls.find((c) => c[0] === "pointer" && c[2] === 1);
  check("glue pointer down", !!down && near(down[3], 10 * dpr, 0.01) && near(down[4], 20 * dpr, 0.01));
  const move = calls.find((c) => c[0] === "pointer" && c[2] === 0);
  check("glue pointer move coalesced", !!move && near(move[3], 12 * dpr, 0.01));
  const wheel = calls.find((c) => c[0] === "wheel");
  check("glue wheel", !!wheel && wheel[4] === 1 && wheel[5] === -2);
  const kd = calls.find((c) => c[0] === "key" && c[2] === 1);
  check("glue key ctrl", !!kd && kd[3] === "a" && kd[5] === 1);
  check("glue focus", calls.some((c) => c[0] === "focus" && c[2] === 0) && calls.some((c) => c[0] === "focus" && c[2] === 1));
  glue.present(2, 2, new Uint8ClampedArray([255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 255, 255]));
  const ctx2d = canvas.getContext("2d");
  const px = ctx2d.getImageData(0, 0, 1, 1).data;
  check("glue present", canvas.width === 2 && canvas.height === 2 && px[0] === 255 && px[1] === 0 && px[2] === 0);
  window.dispatchEvent(new Event("beforeunload"));
  check("glue close", calls.some((c) => c[0] === "close" && c[1] === 7));
}

async function testWebGpu() {
  const canvas = document.getElementById("gpuCanvas");
  if (!navigator.gpu) {
    check("webgpu navigator.gpu", false, "navigator.gpu missing");
    return;
  }
  const adapter = await navigator.gpu.requestAdapter();
  check("webgpu adapter", !!adapter);
  if (!adapter) return;
  const backend = await createWebGpuBackend(canvas, WEBGPU_WGSL);
  check("webgpu backend created", !!backend && !!backend.pipeline && !!backend.offscreenPipeline);
  if (!backend) return;
  const device = backend.device;

  // 1) 纯色矩形（离屏纹理回读，避免依赖 Canvas 合成时序）
  device.pushErrorScope("validation");
  let data = await backend.renderToTexture({ draws: [quad(0, 0, 32, 32, [1, 0, 0, 1])] }, 32, 32);
  let err = await device.popErrorScope();
  let c = pixel(data, 32, 16, 16);
  check("webgpu solid red", !err && c.r >= 250 && c.g <= 5 && c.b <= 5 && c.a === 255, JSON.stringify(c) + " err=" + err);

  // 2) 纹理 + 裁剪 + 多绘制批次
  const blue = new Uint8Array(2 * 2 * 4);
  for (let i = 0; i < 16; i += 4) { blue[i] = 0; blue[i + 1] = 0; blue[i + 2] = 255; blue[i + 3] = 255; }
  const tex = { width: 2, height: 2, pixels: blue };
  device.pushErrorScope("validation");
  data = await backend.renderToTexture({
    draws: [
      quad(0, 0, 32, 32, [1, 0, 0, 1]),
      quad(8, 8, 8, 8, [1, 1, 1, 1], { texture: tex }),
      quad(0, 0, 32, 32, [0, 1, 0, 1], { clip: { x: 0, y: 0, width: 8, height: 8 } }),
    ],
  }, 32, 32);
  err = await device.popErrorScope();
  const bluePx = pixel(data, 32, 12, 12);
  const clippedPx = pixel(data, 32, 4, 4);
  const outsidePx = pixel(data, 32, 24, 24);
  check("webgpu texture quad", !err && bluePx.b >= 250 && bluePx.r <= 5 && bluePx.g <= 5, JSON.stringify(bluePx) + " err=" + err);
  check("webgpu scissor green", clippedPx.g >= 250 && clippedPx.r <= 5 && clippedPx.b <= 5, JSON.stringify(clippedPx));
  check("webgpu scissor cleared", outsidePx.r >= 250 && outsidePx.g <= 5, JSON.stringify(outsidePx));

  // 3) 半透明 alpha（rgba8unorm 离屏目标保留 alpha 通道）
  device.pushErrorScope("validation");
  data = await backend.renderToTexture({ draws: [quad(0, 0, 32, 32, [1, 1, 1, 0.5])] }, 32, 32);
  err = await device.popErrorScope();
  const alphaPx = pixel(data, 32, 16, 16);
  check("webgpu alpha blend", !err && alphaPx.a >= 120 && alphaPx.a <= 136 && alphaPx.r >= 240, JSON.stringify(alphaPx) + " err=" + err);

  // 4) Canvas 呈现路径：无验证错误（像素呈现由带 GPU 的真机/浏览器截图验收）
  device.pushErrorScope("validation");
  await backend.render({ draws: [quad(0, 0, 32, 32, [0.2, 0.4, 0.6, 1])] }, 32, 32);
  await device.queue.onSubmittedWorkDone();
  err = await device.popErrorScope();
  check("webgpu canvas render no error", !err, "err=" + err);
}

(async () => {
  const out = document.getElementById("out");
  try {
    await testGlue();
    await testWebGpu();
  } catch (e) {
    check("uncaught", false, String(e && e.stack || e));
  }
  const failed = results.filter((r) => !r.ok);
  const lines = results.map((r) => `${r.ok ? "PASS" : "FAIL"} ${r.name}${r.detail ? " :: " + r.detail : ""}`);
  out.textContent = `SELFTEST ${failed.length === 0 ? "OK" : "FAILED"} ${results.length - failed.length}/${results.length}\n` + lines.join("\n");
  window.__SELFTEST__ = { total: results.length, failed: failed.length, results };
})();
