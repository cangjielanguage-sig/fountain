// CSP 放行页：响应头含 'wasm-unsafe-eval'，wasm 应用应正常加载、加载字体并渲染一帧。
import { loadFViewWasm, describeEnvironment } from "../fview_wasm_runtime.js";
import { makeUiFont } from "./make_test_font.mjs";

const status = document.getElementById("status");
const env = describeEnvironment();
try {
  const app = await loadFViewWasm("../../target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm",
    { canvas: document.getElementById("view") });
  await app.loadFontBytes(makeUiFont(), "Sans");
  app.init(120, 120, 1);
  app.frame();
  const frame = app.state.lastFrame;
  const fontCount = app.fontCount();
  const ok = !!frame && fontCount >= 1;
  status.textContent = ok ? "loaded" : "loaded but missing frame/font";
  window.__CSPTEST__ = {
    ok,
    fontCount,
    frameWidth: frame ? frame.widthPx : 0,
    secureContext: env.secureContext,
    hasClipboard: env.hasClipboard,
    hasFetch: env.hasFetch,
    env,
  };
  app.shutdown();
} catch (e) {
  status.textContent = "加载失败：" + String((e && e.message) || e);
  window.__CSPTEST__ = { ok: false, error: String((e && e.stack) || e), env };
}
