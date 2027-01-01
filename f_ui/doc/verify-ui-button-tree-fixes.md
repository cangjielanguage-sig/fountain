# 按钮文字居中/深色文字色与 Tree 展开标记修复验证

## 问题

1. 深色总览界面中「打开对话框 / 打开菜单 / 点击 +1」等按钮文字为深色（`Theme.dark()` 的 `onPrimary`），在自定义蓝色背景上显得怪异；且按钮标签未居中（默认从左侧 + 角色 `padding=12` 起绘制，垂直偏下）。
2. `Tree` 展开标记显示为 `v ` / `> `，折叠时不是 `+`，不符合常见树控件语义。

## 修改

- `f_ui/src/runtime/UiApp.cj`
  - 文本绘制：`Button` 标签默认在控件内水平、垂直居中（`textAlign=End` 仍右对齐）；其它控件保持原 `padding` + `textAlign` 行为。
  - `Tree` 绘制：有子节点展开显示 `- `，折叠显示 `+ `；叶子节点用两个空格与 `+`/`-` 对齐。
- `f_gui_showcase/src/Showcase.cj`
  - `ShowcasePalette` 增加 `onPrimary`（白），三个按钮显式 `.foreground(pal.onPrimary)`；深浅主题按钮文字均为白色居中。
- 基线更新：`f_view_wasm/js/selftest/browser_app.mjs`（`EXPECTED_SNAPSHOT_HASH` → `ad0484f5…`）、`verify_screenshots.py`（demo Canvas 哈希 WSL `b3feb507…` / Windows `c811b87f…`），因按钮文字位置改变导致像素变化；`demo` 整页哈希现为 WSL `05f19ca2…` / 754×480 `657a72e2…`（仅记录不断言）。

## 实测

- WSL `cjpm test`（f_ui）：118/118 通过。
- wasm 自测：WSL Chromium：JS/WebGPU 24/24、loader 5/5、app 36/36、截图 10/10、CSP 6/6；Windows Chrome（`--enable-unsafe-webgpu`）：24/24、5/5、36/36，截图经 WSL Pillow 校验 10/10。
- 截图重生成：`docs/gui-showcase-dark-wasm.png`（按钮白字居中、树根 `- Fountain GUI`）、`docs/gui-showcase-dark-wasm-dialog.png`、Light 对应两张。
- 原生：Linux 与 Windows `f_gui_showcase_app` 重新构建；Windows 深色窗口截图确认按钮白字居中、树形根节点显示 `-`，窗口 `hung=0`。
