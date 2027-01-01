import { loadFViewWasm } from "../fview_wasm_runtime.js";
import { attachImeInput } from "../f_view_wasm.js";
import { makeUiFont } from "./make_test_font.mjs";

const CHECKS = [];
function check(name, ok, detail = "") { CHECKS.push({ name, ok: !!ok, detail }); }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
function canvasPixel(canvas, x, y) {
  const d = canvas.getContext("2d").getImageData(x, y, 1, 1).data;
  return { r: d[0], g: d[1], b: d[2], a: d[3] };
}
function countLightPixels(canvas, x, y, w, h, threshold = 200) {
  const d = canvas.getContext("2d").getImageData(x, y, w, h).data;
  let n = 0;
  for (let i = 0; i < d.length; i += 4) {
    if (d[i] >= threshold && d[i + 1] >= threshold && d[i + 2] >= threshold) n++;
  }
  return n;
}
function textOf(tree) { return tree || ""; }
const EXPECTED_SNAPSHOT_HASH = "ad0484f5c4de1b0810901f9b814e8765391b31b9d88cb2adfc3075f68aa930bb";

(async () => {
  const out = document.getElementById("out");
  const bench = {};
  try {
    const canvas = document.getElementById("view");
    const url = "../../target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm";
    const font = makeUiFont();
    let navClip = "NAV";
    let navDeny = false;
    const navWrites = [];
    const clipboardBridge = {
      async readText() { if (navDeny) throw new Error("permission denied"); return navClip; },
      async writeText(text) { if (navDeny) throw new Error("permission denied"); navWrites.push(text); },
    };
    const app = await loadFViewWasm(url, { canvas, clipboardBridge });
    check("runtime loaded", !!app && !!app.raw.fview_init && !!app.raw.malloc);
    check("fontCount initially 0", app.fontCount() === 0, "count=" + app.fontCount());
    const rc = app.init(240, 260, 1);
    check("fview_init", rc === 1, "rc=" + rc);
    if (rc !== 1) throw new Error("init failed");

    const tFirst0 = performance.now();
    app.frame();
    bench.firstFrameMs = performance.now() - tFirst0;
    const f1 = app.state.lastFrame;
    check("first frame presented", !!f1 && f1.widthPx === 240 && f1.heightPx === 260,
      f1 ? `${f1.widthPx}x${f1.heightPx} gen=${f1.generation}` : "none");
    if (f1) {
      const bg = canvasPixel(canvas, 4, 4);
      const sw = canvasPixel(canvas, 20, 20);
      check("canvas background drawn", bg.r < 60 && bg.g < 60 && bg.b < 70 && bg.a === 255, JSON.stringify(bg));
      check("swatch initially red", sw.r >= 180 && sw.g <= 80 && sw.a === 255, JSON.stringify(sw));
      check("no glyph pixels before font", countLightPixels(canvas, 8, 56, 160, 40) === 0,
        "light=" + countLightPixels(canvas, 8, 56, 160, 40));
    }
    check("a11y tree updated by wasm host", textOf(app.state.a11yTree).includes("button") &&
      textOf(app.state.a11yTree).includes("Count 0"), textOf(app.state.a11yTree).slice(0, 200));

    // 运行时 loadFontBytes（字节）+ fview_js_load_font 宿主回调：init 之后加载并立即重排
    const fontRc = await app.loadFontBytes(font, "Sans");
    check("loadFontBytes after init", fontRc === 1 && app.fontCount() === 1, `rc=${fontRc} count=${app.fontCount()}`);
    app.frame();
    const lights = countLightPixels(canvas, 8, 56, 160, 40);
    check("font glyphs rendered after live load", lights > 10, "lightPixels=" + lights);
    {
      // 像素回归：字体加载后、固定初始态的 Canvas 快照 SHA-256
      const pixels = canvas.getContext("2d").getImageData(0, 0, canvas.width, canvas.height).data;
      const dg = await crypto.subtle.digest("SHA-256", pixels);
      bench.snapshotHash = Array.from(new Uint8Array(dg)).map((b) => b.toString(16).padStart(2, "0")).join("");
      check("pixel snapshot matches regression", bench.snapshotHash === EXPECTED_SNAPSHOT_HASH, bench.snapshotHash);
    }
    const reRc = app.registerFont("Sans", font);
    check("registerFont re-register after init", reRc === 1 && app.fontCount() === 1,
      `rc=${reRc} count=${app.fontCount()}`);
    let binary = "";
    for (let i = 0; i < font.length; i++) binary += String.fromCharCode(font[i]);
    const urlRc = await app.loadFontBytes("data:font/ttf;base64," + btoa(binary), "AltSans");
    check("loadFontBytes url form", urlRc === 1 && app.fontCount() === 2,
      `rc=${urlRc} count=${app.fontCount()}`);

    // 直接调用入口：点击按钮 (40, 76)
    app.pointer(1, 40, 76, 0);
    app.pointer(2, 40, 76, 0);
    app.frame();
    const sw2 = canvasPixel(canvas, 20, 20);
    check("click updates swatch to green", sw2.g >= 180 && sw2.r <= 80, JSON.stringify(sw2));
    check("a11y label increments", textOf(app.state.a11yTree).includes("Count 1"), textOf(app.state.a11yTree).slice(0, 200));

    // 聚焦 TextField (60, 112) 并测试 IME 提交和键盘输入
    app.pointer(1, 60, 112, 0);
    app.pointer(2, 60, 112, 0);
    app.frame();
    app.imeCommit("你好");
    app.frame();
    check("ime commit updates field", textOf(app.state.a11yTree).includes("你好"), textOf(app.state.a11yTree).slice(0, 300));
    app.key(true, "a");
    app.key(false, "a");
    app.frame();
    check("key input appends to field", textOf(app.state.a11yTree).includes("你好a"), textOf(app.state.a11yTree).slice(0, 300));

    // 剪贴板本地预置 + Ctrl+V 读取
    app.setClipboard("AB");
    app.key(true, "v", { ctrl: true });
    app.key(false, "v", { ctrl: true });
    app.frame();
    check("clipboard read via Ctrl+V", textOf(app.state.a11yTree).includes("你好aAB"), textOf(app.state.a11yTree).slice(0, 300));

    // 异步桥：navigator.clipboard.readText -> 缓存 -> Ctrl+V
    navClip = "NAV";
    const readOk = await app.readClipboardFromNavigator();
    check("navigator read bridge", readOk === true && new TextDecoder().decode(app.getClipboard()) === "NAV",
      `ok=${readOk}`);
    app.key(true, "v", { ctrl: true });
    app.key(false, "v", { ctrl: true });
    app.frame();
    check("pasted navigator clipboard", textOf(app.state.a11yTree).includes("你好aABNAV"), textOf(app.state.a11yTree).slice(0, 300));

    // Ctrl+C 写回 navigator.clipboard.writeText
    app.key(true, "a", { ctrl: true });
    app.key(false, "a", { ctrl: true });
    app.key(true, "c", { ctrl: true });
    app.key(false, "c", { ctrl: true });
    app.frame();
    await sleep(30);
    check("Ctrl+C writes navigator clipboard", navWrites.length === 1 && navWrites[0] === "你好aABNAV",
      "writes=" + JSON.stringify(navWrites));

    // Ctrl+X 剪切写回，再粘贴恢复
    app.key(true, "a", { ctrl: true });
    app.key(false, "a", { ctrl: true });
    app.key(true, "x", { ctrl: true });
    app.key(false, "x", { ctrl: true });
    app.frame();
    await sleep(30);
    check("Ctrl+X clears field", !textOf(app.state.a11yTree).includes("你好aABNAV"), textOf(app.state.a11yTree).slice(0, 300));
    check("Ctrl+X writes navigator clipboard", navWrites.length === 2 && navWrites[1] === "你好aABNAV",
      "writes=" + JSON.stringify(navWrites));
    app.key(true, "v", { ctrl: true });
    app.key(false, "v", { ctrl: true });
    app.frame();
    check("paste restores cut text", textOf(app.state.a11yTree).includes("你好aABNAV"), textOf(app.state.a11yTree).slice(0, 300));

    // 无权限回退：readText/writeText 抛错时保留本地缓存、粘贴仍可用
    navDeny = true;
    const deniedRead = await app.readClipboardFromNavigator();
    check("denied read falls back", deniedRead === false && app.getClipboard() !== null &&
      new TextDecoder().decode(app.getClipboard()) === "你好aABNAV" && app.state.lastClipboardError !== null,
      `denied=${deniedRead} err=${app.state.lastClipboardError}`);
    app.key(true, "v", { ctrl: true });
    app.key(false, "v", { ctrl: true });
    app.frame();
    check("fallback paste still works", textOf(app.state.a11yTree).includes("你好aABNAV你好aABNAV"),
      textOf(app.state.a11yTree).slice(0, 300));
    app.key(true, "a", { ctrl: true });
    app.key(false, "a", { ctrl: true });
    app.key(true, "c", { ctrl: true });
    app.key(false, "c", { ctrl: true });
    app.frame();
    await sleep(30);
    check("denied write keeps local clipboard", new TextDecoder().decode(app.getClipboard()) === "你好aABNAV你好aABNAV",
      app.state.lastClipboardError || "");
    navDeny = false;

    // 列表滚动：滚轮后列表区域像素变化
    const listBefore = canvasPixel(canvas, 20, 140);
    app.wheel(60, 160, 0, 120);
    app.frame();
    const listAfter = canvasPixel(canvas, 20, 140);
    check("scroll list changes pixels", listBefore.r !== listAfter.r || listBefore.g !== listAfter.g ||
      listBefore.b !== listAfter.b, JSON.stringify(listBefore) + " -> " + JSON.stringify(listAfter));

    // resize 后下一帧尺寸更新
    app.resize(260, 280, 1);
    app.frame();
    const f2 = app.state.lastFrame;
    check("resize presents new size", !!f2 && f2.widthPx === 260 && f2.heightPx === 280,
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
    check("glue click effects UI", textOf(app.state.a11yTree).includes("Count 2"), textOf(app.state.a11yTree).slice(0, 200));

    // 真实 DOM IME 输入：attachImeInput 隐藏 input 的 composition 事件 -> wasm 入口
    {
      const imeContainer = document.createElement("div");
      document.body.appendChild(imeContainer);
      const imeLog = [];
      const ime = attachImeInput(imeContainer, (kind, text, caret) => {
        imeLog.push([kind, text]);
        if (kind === "imePreedit") app.imePreedit(text, caret || 0);
        else if (kind === "imeCommit") app.imeCommit(text);
        else app.imeCancel();
      });
      const imeInput = imeContainer.querySelector("input");
      imeInput.dispatchEvent(new CompositionEvent("compositionstart"));
      imeInput.dispatchEvent(new CompositionEvent("compositionupdate", { data: "文" }));
      imeInput.dispatchEvent(new CompositionEvent("compositionend", { data: "文" }));
      app.frame();
      check("DOM composition events drive IME", imeLog.length >= 2 && imeLog.some((e) => e[0] === "imeCommit" && e[1] === "文") &&
        textOf(app.state.a11yTree).includes("文"), JSON.stringify(imeLog));
      ime.focus(); ime.blur(); ime.cancel();
    }

    // 性能基准：连续 16 个点击帧（每次重绘并 present）
    const clickMs = [];
    for (let i = 0; i < 16; i++) {
      app.pointer(1, 40, 76, 0);
      app.pointer(2, 40, 76, 0);
      const t0 = performance.now();
      app.frame();
      clickMs.push(performance.now() - t0);
    }
    const sorted = clickMs.slice().sort((a, b) => a - b);
    bench.clickMedianMs = sorted[Math.floor(sorted.length / 2)];
    bench.clickP95Ms = sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * 0.95))];
    bench.clickMinMs = sorted[0];
    bench.clickMaxMs = sorted[sorted.length - 1];
    bench.frames = 16;
    check("benchmark recorded", bench.firstFrameMs > 0 && bench.clickMedianMs > 0 && bench.clickP95Ms < 2000,
      `first=${bench.firstFrameMs.toFixed(2)}ms clickMedian=${bench.clickMedianMs.toFixed(2)}ms p95=${bench.clickP95Ms.toFixed(2)}ms`);

    app.shutdown();
    check("frame after shutdown returns 0", app.frame() === 0);

    // 稳定性：重复 init -> frame -> shutdown 3 轮，检查状态复位与内存增长有界
    const memBefore = app.memory().buffer.byteLength;
    let repeatFrames = 0;
    for (let i = 0; i < 3; i++) {
      const rc2 = app.init(120, 120, 1);
      const fr = app.frame();
      const last = app.state.lastFrame;
      if (rc2 === 1 && fr === 1 && last && last.widthPx === 120) repeatFrames++;
      app.shutdown();
    }
    const memAfter = app.memory().buffer.byteLength;
    bench.memoryBefore = memBefore;
    bench.memoryAfter = memAfter;
    check("repeated init/frame/shutdown", repeatFrames === 3 && app.frame() === 0, `frames=${repeatFrames}`);
    check("repeat cycles keep memory bounded", memAfter - memBefore <= 2 * 1024 * 1024,
      `${memBefore} -> ${memAfter}`);
  } catch (e) {
    check("uncaught", false, String(e && e.stack || e));
  }
  const failed = CHECKS.filter((c) => !c.ok);
  const lines = CHECKS.map((c) => `${c.ok ? "PASS" : "FAIL"} ${c.name}${c.detail ? " :: " + c.detail : ""}`);
  out.textContent = `APP ${failed.length === 0 ? "OK" : "FAILED"} ${CHECKS.length - failed.length}/${CHECKS.length}\n` + lines.join("\n");
  window.__APPTEST__ = { total: CHECKS.length, failed: failed.length, results: CHECKS, bench };
})();
