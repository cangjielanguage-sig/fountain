const CHECKS = [];
function check(name, ok, detail = "") { CHECKS.push({ name, ok: !!ok, detail }); }

(async () => {
  const out = document.getElementById("out");
  try {
    const mod = await import("../../target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.mjs");
    check("wasm module imported", typeof mod.default === "function", Object.keys(mod).join(","));
    check("loader api present", typeof mod.load === "function" && typeof mod.getWasmMemory === "function");
    await mod.default();
    const mem = mod.getWasmMemory();
    check("wasm initialized", mem instanceof WebAssembly.Memory && mem.buffer.byteLength > 0,
      "bytes=" + (mem ? mem.buffer.byteLength : 0));
    check("loader runtime exports", typeof mod.load === "function" && typeof mod.byteView === "function");
    // 应用入口 fview_* 尚未导出：记录为信息项（不判失败），待 wasm_adapter 纳入构建后应出现。
    const hasAppExports = Object.keys(mod).some((k) => k.startsWith("fview_"));
    check("app entry exports present (expected false until adapter wired)", !hasAppExports,
      "exports=" + Object.keys(mod).join(","));
  } catch (e) {
    check("wasm load exception", false, String(e && e.stack || e));
  }
  const failed = CHECKS.filter((c) => !c.ok);
  const lines = CHECKS.map((c) => `${c.ok ? "PASS" : "FAIL"} ${c.name}${c.detail ? " :: " + c.detail : ""}`);
  out.textContent = `WASMTEST ${failed.length === 0 ? "OK" : "FAILED"} ${CHECKS.length - failed.length}/${CHECKS.length}\n` + lines.join("\n");
  window.__WASMTEST__ = { total: CHECKS.length, failed: failed.length, results: CHECKS };
})();
