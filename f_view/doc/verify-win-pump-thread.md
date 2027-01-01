# Windows 窗口失焦后无法切回（消息泵线程修复）验证记录

## 现象

Windows 端控件总览窗口不在最前（被其它窗口遮挡或失焦）时，点击任务栏按钮无法切回最前，只能先 Win+D 显示桌面再恢复；期间窗口标题带「(未响应)」。

## 根因

1. 仓颉采用 M:N 轻量线程模型，仓颉线程会在多个 native 线程之间迁移（独立探针：3 秒内 `GetCurrentThreadId()` 依次变为 12948 → 9472 → 2928 → 9472）。
2. Win32 的窗口消息队列绑定到调用 `CreateWindowExW` 的 native 线程；`PeekMessageW`/`GetMessageW`/`DispatchMessageW` 只服务调用线程自己的队列。
3. 旧实现把建窗、消息循环（`pollEvents` 中的 `PeekMessageW`/`MsgWaitForMultipleObjects`）都放在可能迁移的仓颉线程上。迁移后消息循环运行在别的 native 线程上，原建窗线程停在运行时调度器里，窗口消息无人泵送：`IsHungAppWindow == 1`，任务栏激活/点击全部失效，系统把窗口标为未响应。`GetDC(hwnd)+StretchDIBits` 跨线程可用，所以画面仍能刷出，看起来像正常窗口。

## 修复（`f_view/src/PlatformWindows.cj`）

- `NativePlatformDriver` 通过 `CreateThread` 启动专属 native 线程（入口 `@C windowsPumpThreadEntry` → `runMessagePump`），在该线程内 `CreateWindowExW` / `ShowWindow` / `GetMessageW` 消息循环，到收到 `WIN_WM_APP_STOP`（`PostQuitMessage`）后 `DestroyWindow` 退出。外来的 native 线程进入仓颉代码后固定在该线程执行（探针验证 4 秒含 sleep/文件 IO 未迁移）。
- `WndProc` 在泵线程内仍经 `WindowsDriverRegistry` 调用 `handleMessage`，事件写入已有的加锁队列；`pollEvents` 改为取队列、无事件时 `sleep(timeoutMs)` 后重取；`present`/`wakeup` 保留跨线程安全路径并加空句柄保护；`dispose` 发 `WIN_WM_APP_STOP`、等待泵线程退出（3s 超时）并 `UnregisterClassW`。
- 构造时用 `AtomicBool windowReady` 等待建窗完成（上限 5s）；`CreateThread`/`CreateWindowExW` 失败抛 `UiException`。
- `f_view/src/Windows_test.cj`：`win32WindowSmoke`、`win32SessionEndToEndSmoke` 改为有限轮询等待泵线程投递事件/点击（最多 80×5ms）。

## 实测（本机 Windows，cjcj 0.0.9）

- `cjpm test`（f_view，Windows）：9/9 通过（含更新后的两项）。
- 控件总览 `--dark`：启动后 `IsHungAppWindow=0`、`SendMessageTimeout(WM_NULL)` 有响应；点击「点击 +1」按钮 2 次，计数显示 `(2)`。
- 失焦切回：应用在前台 → 点击 WorkBuddy 窗口（焦点切走）→ 点击任务栏上应用图标 → 前台窗口恢复为「Fountain GUI 控件总览（深色）」，仍为 `hung=0`；另经任务栏溢出浮层（`...` → 应用图标）同样可切回（修复前该路径失败、前台变为空）。

## 已知边界

- 仅改 Windows 驱动；Linux X11 驱动同样在可能迁移的仓颉线程上调用 Xlib，若出现同类问题可采取同样的专属 native 线程消息循环方案。
- 泵线程内进入仓颉运行时的固定性依赖当前运行时对外来线程的行为，已实测稳定；若未来运行时改变该语义需回归此场景。
