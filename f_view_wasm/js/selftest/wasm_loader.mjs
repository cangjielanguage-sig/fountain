const CHECKS = [];
function check(name, ok, detail = "") { CHECKS.push({ name, ok: !!ok, detail }); }

(async () => {
  const out = document.getElementById("out");
  try {
    const mod = await import("../../target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.mjs");
    check("wasm module imported", typeof mod.default === "function", Object.keys(mod).join(","));
    check("loader api present", typeof mod.load === "function" && typeof mod.getWasmMemory === "function");
    // 生成的 cjcj loader 仅内置 WASI 垫片；适配层的 env 导入需由调用方补齐。
    await mod.default({ imports: { env: {
      fview_js_present() {}, fview_js_wakeup() {}, fview_js_now_ms() { return 0n; },
      fview_js_load_font() { return 0; }, fview_js_clip_read() { return 0; },
      fview_js_clip_write() { return 0; }, fview_js_a11y_update() {}, fview_js_a11y_announce() {},
    } } });
    const mem = mod.getWasmMemory();
    check("wasm initialized", mem instanceof WebAssembly.Memory && mem.buffer.byteLength > 0,
      "bytes=" + (mem ? mem.buffer.byteLength : 0));
    check("loader runtime exports", typeof mod.load === "function" && typeof mod.byteView === "function");
    // 生成的 .mjs 仅暴露 loader API；原始 wasm 的 fview_* 入口由 fview_wasm_runtime.js 直接调用。
    const hasAppExports = Object.keys(mod).some((k) => k.startsWith("fview_"));
    check("generated loader keeps raw fview_* exports hidden", !hasAppExports,
      "exports=" + Object.keys(mod).join(","));
  } catch (e) {
    check("wasm load exception", false, String(e && e.stack || e));
  }
  const failed = CHECKS.filter((c) => !c.ok);
  const lines = CHECKS.map((c) => `${c.ok ? "PASS" : "FAIL"} ${c.name}${c.detail ? " :: " + c.detail : ""}`);
  out.textContent = `WASMTEST ${failed.length === 0 ? "OK" : "FAILED"} ${CHECKS.length - failed.length}/${CHECKS.length}\n` + lines.join("\n");
  window.__WASMTEST__ = { total: CHECKS.length, failed: failed.length, results: CHECKS };
})();
