# Design

- `webgpu_canvas.html/.mjs` 通过 `createWebGpuBackend.render` 在真实 WebGPU Canvas 上绘制红底、scissor 绿角、2×2 蓝色纹理与 0.5 白色 alpha 块；`cdp_screenshot.py` 通过 CDP 截图（`--force-device-scale-factor=1`）并按 clip 取像素；`verify_screenshots.py`（PIL）校验 RGBA 期望值。
- demo 页截图：整页截图记录尺寸/哈希；Canvas 内容区 clip `(25,25,240,260)` 做 SHA-256 像素回归（WSL `57eba874…`、Windows `3003794c…`；两平台圆角边缘存在 ±1 舍入差异，各自作为平台基线）。
- 稳定性：`browser_app` 在首轮 shutdown 后重复 3 轮 init/frame(120×120)/shutdown，检查每次呈现与 wasm 内存增长 ≤2 MiB（实测前后 5,767,168 B 不变）。
