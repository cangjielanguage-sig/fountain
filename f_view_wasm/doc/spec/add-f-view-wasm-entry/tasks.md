# Tasks: add-f-view-wasm-entry

- [x] 1. `cjpm.toml` wasm32-js `--import-undefined` 与 `build_wasm.sh` 临时并入适配层
- [x] 2. `WasmEntry.cj` `@C` 导出 `fview_*` 入口与演示界面
- [x] 3. `fview_wasm_runtime.js` 自定义加载器（WASI 垫片 + env 回调 + 字符串包装 + 胶水）
- [x] 4. `browser_app` 自测并接入 `run_selftest.sh`（WSL/Windows 均通过）
- [x] 5. README/verify/技能更新与归档
