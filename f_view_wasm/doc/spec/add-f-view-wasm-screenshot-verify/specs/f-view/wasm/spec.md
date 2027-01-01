# Spec Delta: f-view/wasm

## ADDED Requirements

### Requirement: WebGPU 与 demo 截图验收
系统 SHALL 提供 `cdp_screenshot.py`/`verify_screenshots.py` 以 CDP `Page.captureScreenshot` 验证真实 WebGPU Canvas 呈现（红底、scissor 绿、蓝色纹理、alpha 0.5 混合）及 `demo/index.html` 整页/Canvas 裁剪截图哈希；`run_selftest.sh` MUST 集成并输出 10 项截图断言。

#### Scenario: 双平台截图一致性与回归
- **WHEN** WSL Chromium（SwiftShader）与 Windows Chrome 分别截图并校验
- **THEN** WebGPU 四个区域像素符合期望（红 255,0,0；绿 0,255,0；蓝 0,0,255；alpha 255,128,128），demo Canvas 哈希命中平台基线，整页 PNG 尺寸/哈希记录

### Requirement: 重复生命周期内存稳定性
系统 SHALL 在 `browser_app` 中验证重复 init/frame/shutdown 三轮的状态复位与内存增长上限。

#### Scenario: 3 轮重复生命周期
- **WHEN** 首轮关闭后连续 3 次 `init(120,120)/frame/shutdown`
- **THEN** 每次帧呈现成功、最终 frame 返回 0、wasm 内存增长 ≤2 MiB
