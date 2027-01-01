import { loadFViewWasm } from "../js/fview_wasm_runtime.js";
import { attachImeInput } from "../js/f_view_wasm.js";
import { makeUiFont } from "../js/selftest/make_test_font.mjs";

const status = document.getElementById("status");
const log = (msg) => { status.textContent = msg + "\n" + status.textContent; };
const canvas = document.getElementById("view");
try {
  const app = await loadFViewWasm("../target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm", { canvas });
  await app.loadFontBytes(makeUiFont(), "Sans");
  app.init(240, 260, 1);
  app.frame();
  const ime = attachImeInput(document.getElementById("stage"), (kind, text, caret) => {
    if (kind === "imePreedit") app.imePreedit(text, caret || 0);
    else if (kind === "imeCommit") app.imeCommit(text);
    else app.imeCancel();
    app.frame();
  });
  document.getElementById("imeBtn").addEventListener("click", () => {
    ime.focus();
    log("IME 输入框已聚焦；请用输入法输入中文（例如“中文”），提交后会写入 TextField。");
  });
  document.getElementById("pasteBtn").addEventListener("click", async () => {
    const ok = await app.readClipboardFromNavigator();
    if (!ok) { log("剪贴板读取不可用或无权限：" + (app.state.lastClipboardError || "unknown")); return; }
    app.key(true, "v", { ctrl: true }); app.key(false, "v", { ctrl: true });
    app.frame();
    log("已从系统剪贴板读取并粘贴。");
  });
  document.getElementById("copyBtn").addEventListener("click", () => {
    app.key(true, "a", { ctrl: true }); app.key(false, "a", { ctrl: true });
    app.key(true, "c", { ctrl: true }); app.key(false, "c", { ctrl: true });
    app.frame();
    log("已全选并复制（若浏览器拒绝写剪贴板会回退到内存缓存）。");
  });
  canvas.addEventListener("wheel", () => app.frame(), { passive: true });
  const d = canvas.getContext("2d").getImageData(20, 20, 1, 1).data;
  window.__DEMO__ = { ready: true, fontCount: app.fontCount(), swatch: [d[0], d[1], d[2], d[3]], app };
  log("就绪：字体已加载，Canvas 已绘制。");
} catch (e) {
  window.__DEMO__ = { ready: false, error: String(e && e.stack || e) };
  log("加载失败：" + String(e));
}
