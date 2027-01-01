# 验证记录：add-f-view-wasm-screenshot-verify

- WSL Chromium 159 + SwiftShader：`run_selftest.sh` → JS/WebGPU 24/24、wasm loader 5/5、wasm app 36/36、截图 10/10；bench 首帧 ~120ms、点击帧 median ~7ms / p95 ~8ms。
- Windows Chrome 158：browser_app 36/36，首帧 20.9ms、点击 median 6.2ms / p95 7.2ms；内存 5,767,168 B 不变；截图 10/10（demo Canvas 平台基线 `3003794c…`）。
- WebGPU Canvas CDP 截图（WSL/Windows）像素：红 (255,0,0,255)、scissor 绿 (0,255,0,255)、蓝纹理 (0,0,255,255)、alpha (255,128,128,255)。
- demo 整页截图：WSL 780×493 sha256 `49ade79b…`；Windows 754×480 sha256 `54265809…`；Canvas 裁剪 WSL `57eba874…`、Windows `3003794c…`。
- 未完成：CSS @keyframes/:has/@font-face、GPOS/ScriptList/UAX#9 括号/vert、Windows WGL 后端、CSP 自动检查页面、Android/wasm 改动后跨端复跑。
