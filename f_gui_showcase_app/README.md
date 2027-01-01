# f_gui_showcase_app

原生启动器（Linux X11 / Windows Win32 / HarmonyOS PC）：创建 `NativePlatformDriver`，注册字体（族名 `Sans`），并用 `ViewSession` 运行 `f_gui_showcase.buildShowcase` 定义的控件总览界面。

- Linux（WSL）：`cjpm build` 后运行 `target/release/bin/main`（需 `DISPLAY` 与包含各模块 `.so` 的 `LD_LIBRARY_PATH`）。
- Windows：使用 cjcj Windows SDK 构建 `target/release/bin/main.exe`，运行时 `PATH` 包含各模块 `.dll` 目录与 cjcj 运行时库。
- HarmonyOS PC：交叉构建 `cjpm build --target aarch64-linux-ohos`，产物为 `target/aarch64-linux-ohos/release/bin/main` 与同目录各模块 `.so`；在鸿蒙 PC 上对 ELF 去掉 `.codesign` 段并用 `binary-sign-tool sign -selfSign 1` 重签后，带 `LD_LIBRARY_PATH`（各模块 `.so` 目录 + 运行时库 + stdx）直接执行。鸿蒙无原生窗口，启动器以无头截图模式运行：分别渲染总览主界面、Dialog 遮罩态、Menu 弹出态三帧，用 `NativePlatformDriver.onTouch` 向「点击 +1」按钮注入真实触摸 DOWN/UP 验证事件闭环，将呈现帧经 `PngEncoder` 写出 PNG，并打印 `HARMONY_SHOWCASE states=3/3`。
  - 命令：`./bin/main --out-dir <目录>`（`--dark` 切深色）；输出 `fountain-showcase-ohos-{main,dialog,menu}.png`。
  - 字体路径见 `src/main.cj`：鸿蒙用系统字体 `/system/fonts/FZHeiT-SC-Regular.ttf`（由 `f_view` 鸿蒙驱动按 `FontFile` 读取注册），Windows 用 `C:/Windows/Fonts/simhei.ttf`，其余非 Windows 用 `/mnt/c/Windows/Fonts/simhei.ttf`。
  - 实测截图（鸿蒙 PC，1040×760，61 个语义节点）：见 `doc/harmony-pc/`（`fountain-showcase-ohos-main.png`、`-dialog.png`、`-menu.png`）。
- 界面尺寸 1040×760。
- 深色版：运行时加 `--dark`（或环境变量 `FOUNTAIN_SHOWCASE_THEME=dark`），窗口标题变为「Fountain GUI 控件总览（深色）」，同时使用 `Theme.dark()` 与 `buildShowcase(..., dark: true)`。
