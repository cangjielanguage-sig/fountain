// CSP 阻断页：响应头不含 'wasm-unsafe-eval'，WebAssembly 编译应被浏览器拒绝。
// 校验运行时给出可读提示，并在页面状态文本中显示。
import { loadFViewWasm, describeEnvironment } from "../fview_wasm_runtime.js";

const status = document.getElementById("status");
const env = describeEnvironment();
try {
  const app = await loadFViewWasm("../../target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm",
    { canvas: document.getElementById("view") });
  app.init(120, 120, 1);
  app.frame();
  status.textContent = "unexpected: load succeeded without wasm-unsafe-eval";
  window.__CSPTEST__ = { blocked: false, error: "", hint: false, env };
} catch (e) {
  const msg = String((e && e.message) || e);
  status.textContent = "加载失败：" + msg;
  window.__CSPTEST__ = { blocked: true, error: msg, hint: msg.includes("wasm-unsafe-eval"), env };
}
