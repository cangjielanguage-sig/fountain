# Proposal: add-f-view-wasm-screenshot-verify

补齐 wasm 产品化的截图/像素验收：用 CDP `Page.captureScreenshot` 截取真实 WebGPU Canvas 页面并按坐标校验红/绿 scissor/蓝纹理/半透明混合；给 `demo/index.html` 加整页与 Canvas 裁剪截图、像素哈希回归与 WSL/Windows 双端实跑；`browser_app` 新增重复 init/frame/shutdown 稳定性与内存有界检查（34→36 项）。
