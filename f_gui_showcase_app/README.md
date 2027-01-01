# f_gui_showcase_app

原生启动器（Linux X11 / Windows Win32）：创建 `NativePlatformDriver` 窗口，注册 `simhei.ttf` 字体（族名 `Sans`），并用 `ViewSession` 运行 `f_gui_showcase.buildShowcase` 定义的控件总览界面。

- Linux（WSL）：`cjpm build` 后运行 `target/release/bin/main`（需 `DISPLAY` 与包含各模块 `.so` 的 `LD_LIBRARY_PATH`）。
- Windows：使用 cjcj Windows SDK 构建 `target/release/bin/main.exe`，运行时 `PATH` 包含各模块 `.dll` 目录与 cjcj 运行时库。
- 界面尺寸 1040×760；字体路径见 `src/main.cj`（`C:/Windows/Fonts/simhei.ttf` 或 WSL `/mnt/c/Windows/Fonts/simhei.ttf`）。
- 深色版：运行时加 `--dark`（或环境变量 `FOUNTAIN_SHOWCASE_THEME=dark`），窗口标题变为「Fountain GUI 控件总览（深色）」，同时使用 `Theme.dark()` 与 `buildShowcase(..., dark: true)`。
