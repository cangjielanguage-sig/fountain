// 控件总览界面（wasm）：同一份 f_gui_showcase 定义通过 fview_use_showcase 进入。
// 字体通过 ./fonts/simhei.ttf（中文字体）加载；若缺失则页面显示错误。
import { loadFViewWasm, describeEnvironment } from "../js/fview_wasm_runtime.js";

const canvas = document.getElementById("view");
const status = document.getElementById("status");
const dark = new URLSearchParams(location.search).get("theme") === "dark";
if (dark) { document.documentElement.style.background = "#0f141d"; }
try {
  const app = await loadFViewWasm("../target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm", { canvas });
  if (dark) { app.raw.fview_use_showcase_dark(); } else { app.raw.fview_use_showcase(); }
  const fontRc = await app.loadFontBytes("./fonts/simhei.ttf", "Sans");
  app.init(1040, 760, 1);
  app.frame();
  app.frame();
  app.frame();
  window.__SHOWCASE__ = {
    ready: true,
    theme: dark ? "dark" : "light",
    app,
    fontCount: app.fontCount(),
    fontLoaded: fontRc > 0,
    env: describeEnvironment(),
  };
  status.textContent = `ready: fonts=${app.fontCount()} frame=${!!app.state.lastFrame}`;
  status.style.display = "none";
} catch (e) {
  window.__SHOWCASE__ = { ready: false, error: String((e && e.stack) || e) };
  status.textContent = "error: " + String((e && e.message) || e);
  status.style.display = "block";
}
