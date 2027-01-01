import { loadFViewWasm } from "../fview_wasm_runtime.js";

const CHECKS = [];
function check(name, ok, detail = "") { CHECKS.push({ name, ok: !!ok, detail }); }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
function canvasPixel(canvas, x, y) {
  const d = canvas.getContext("2d").getImageData(x, y, 1, 1).data;
  return { r: d[0], g: d[1], b: d[2], a: d[3] };
}

(async () => {
  const out = document.getElementById("out");
  try {
    const canvas = document.getElementById("view");
    const url = "../../target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm";
    const app = await loadFViewWasm(url, { canvas });
    check("runtime loaded", !!app && !!app.raw.fview_init && !!app.raw.malloc);
    const rc = app.init(200, 160, 1);
    check("fview_init", rc === 1, "rc=" + rc);
    if (rc !== 1) throw new Error("init failed");

    app.frame();
    const f1 = app.state.lastFrame;
    check("first frame presented", !!f1 && f1.widthPx === 200 && f1.heightPx === 160,
      f1 ? `${f1.widthPx}x${f1.heightPx} gen=${f1.generation}` : "none");
    if (f1) {
      const bg = canvasPixel(canvas, 4, 4);
      const sw = canvasPixel(canvas, 20, 20);
      check("canvas background drawn", bg.r < 60 && bg.g < 60 && bg.b < 70 && bg.a === 255, JSON.stringify(bg));
      check("swatch initially red", sw.r >= 180 && sw.g <= 80 && sw.a === 255, JSON.stringify(sw));
    }
    check("a11y tree updated by wasm host", app.state.a11yTree.includes("button") && app.state.a11yTree.includes("Count 0"),
      app.state.a11yTree.slice(0, 200));

    // 直接调用入口：点击按钮 (40, 76)
    app.pointer(1, 40, 76, 0);
    app.pointer(2, 40, 76, 0);
    app.frame();
    const sw2 = canvasPixel(canvas, 20, 20);
    check("click updates swatch to green", sw2.g >= 180 && sw2.r <= 80, JSON.stringify(sw2));
    check("a11y label increments", app.state.a11yTree.includes("Count 1"), app.state.a11yTree.slice(0, 200));

    // 聚焦 TextField (60, 112) 并测试 IME 提交和键盘输入
    app.pointer(1, 60, 112, 0);
    app.pointer(2, 60, 112, 0);
    app.frame();
    app.imeCommit("你好");
    app.frame();
    check("ime commit updates field", app.state.a11yTree.includes("你好"), app.state.a11yTree.slice(0, 300));
    app.key(true, "a");
    app.key(false, "a");
    app.frame();
    check("key input appends to field", app.state.a11yTree.includes("你好a"), app.state.a11yTree.slice(0, 300));

    // resize 后下一帧尺寸更新
    app.resize(240, 180, 1);
    app.frame();
    const f2 = app.state.lastFrame;
    check("resize presents new size", !!f2 && f2.widthPx === 240 && f2.heightPx === 180,
      f2 ? `${f2.widthPx}x${f2.heightPx}` : "none");

    // 经 attachFViewWasm 胶水事件路径点击按钮（原始坐标按 DPR 换算）
    const dpr = window.devicePixelRatio || 1;
    const rect = canvas.getBoundingClientRect();
    const before = app.state.frames.length;
    canvas.dispatchEvent(new PointerEvent("pointerdown", {
      clientX: rect.left + 40 / dpr, clientY: rect.top + 76 / dpr, button: 0,
    }));
    canvas.dispatchEvent(new PointerEvent("pointerup", {
      clientX: rect.left + 40 / dpr, clientY: rect.top + 76 / dpr, button: 0,
    }));
    await sleep(120);
    check("glue pointer events trigger frame", app.state.frames.length > before,
      `frames ${before} -> ${app.state.frames.length}`);
    check("glue click effects UI", app.state.a11yTree.includes("Count 2"), app.state.a11yTree.slice(0, 200));

    app.shutdown();
    check("frame after shutdown returns 0", app.frame() === 0);
  } catch (e) {
    check("uncaught", false, String(e && e.stack || e));
  }
  const failed = CHECKS.filter((c) => !c.ok);
  const lines = CHECKS.map((c) => `${c.ok ? "PASS" : "FAIL"} ${c.name}${c.detail ? " :: " + c.detail : ""}`);
  out.textContent = `APP ${failed.length === 0 ? "OK" : "FAILED"} ${CHECKS.length - failed.length}/${CHECKS.length}\n` + lines.join("\n");
  window.__APPTEST__ = { total: CHECKS.length, failed: failed.length, results: CHECKS };
})();
