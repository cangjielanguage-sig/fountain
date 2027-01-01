# f_view

Platform layer: `PlatformDriver` implementations for seven native targets (Linux X11, Windows Win32, Android, HarmonyOS, macOS, iOS, watchOS) that bind the `f_view_core` driver contract to real windows/surfaces and event sources. The wasm target lives in the separate `f_view_wasm` module.

## Organization

This is a regular single package (`fountain::f_view`, depending on `f_view_core`/`f_ui`/`f_font`/`f_gfx`) and does not use cjpm's experimental `[[source-set]]` multi-platform feature: the current `cjpm` has a path defect for the common source set in modules with an `organization` (minimal repro in `D:\docs\work\cangjie\study\cjpm-source-set-org-repro`). Platform selection therefore uses Cangjie conditional compilation `@When[...]`:

- Platform files live in `src/Platform<Platform>.cj` with these conditions:
  - Linux: `os == "Linux" && env == "gnu"`
  - Windows: `os == "Windows"`
  - Android: `os == "Linux" && env == "android"`
  - HarmonyOS: `os == "Linux" && env == "ohos"`
  - macOS: `os == "macOS"`
  - iOS: `os == "iOS" && fview_watchos == "0"`
  - watchOS: `fview_watchos == "1"` (custom condition; default supplied by `src/cfg.toml` as `fview_watchos = "0"`; watchOS builds must pass `--cfg "fview_watchos = 1"` or an equivalent target option)
- Shared declarations (`NativeOptions`, `EmbeddedFont`, `FontFile`, and the `createPlatformDriver` facade) live in `src/PlatformOptions.cj`; each platform file provides `createNativePlatformDriver(options)` and `NativePlatformDriver`.
- Link options are configured per cjpm `[target.*]`: Linux `-lX11`, Windows `-luser32 -lgdi32`.

## Toolchains and verification matrix

Toolchains follow the cjcj v0.0.9 release page (details in `doc/toolchain-0.0.9.md`):

- WSL Ubuntu-24.04: `/home/running/cjcj-0.0.9/{android,ohos,wasm,stdx-wasm}`; native Linux builds use the existing WSL `cjpm`/`cjc`.
- Windows: `D:\docs\work\cangjie\cjcj-0.0.9\windows-x64\cangjie` and `D:\docs\work\cangjie\cjcj-0.0.9\stdx-windows-x64` (Windows `f_view` builds/tests use this cjcj 0.0.9 toolchain with its bundled `libgdi32.a`).

| Platform | WSL Ubuntu-24.04 | Windows host | Target device/browser (user) |
| --- | --- | --- | --- |
| Linux X11 | develop + `cjpm test` (real window) + benchmarks | — | — |
| Windows Win32 | — | develop + `cjpm test` (real window) + benchmarks | — |
| Android | develop + tests + cjcj `linux-x64-android` compile | — | device/emulator run |
| HarmonyOS | develop + tests + `cjpm build`/`cjpm test --no-run` (nightly OHOS SDK/STDX + DevEco Native sysroot) | — | device run |
| wasm (`f_view_wasm`) | develop + in-memory host `cjpm test` + cjcj `linux-x64-wasm` (`wasm32-js` + `stdx-0.0.9-wasm`) compile | — | browser acceptance |
| macOS / iOS / watchOS | — | — | source + tests only; build/run on target machines |

Development order: Linux → Windows → Android → HarmonyOS → macOS → iOS → watchOS → wasm.

## Status

- Linux (X11) and Windows (Win32): implemented, real-window tests and benchmarks pass (WSL 13/13, Windows 9/9; see `doc/progress-add-f-view.md` and `doc/verify-add-gui-native-completion.md`).
- wasm (`f_view_wasm`): native tests 5/5 pass; cjcj `wasm32-js` build succeeds on WSL.
- Android: compiled with official nightly SDK `1.3.0-alpha.20270101001009` + STDX `android-aarch64` + NDK r27d: `cjpm build --target aarch64-linux-android` and `cjpm test --target aarch64-linux-android --no-run` both exit 0 (see `doc/toolchain-nightly-android.md`); device run is left to the user.
- HarmonyOS: with the official nightly OHOS SDK/STDX (`/home/running/cangjie-nightly/1.3.0-alpha.20270101001009/{ohos-sdk,ohos-stdx}`) and the OpenHarmony Native sysroot bundled with DevEco Studio (`D:\Applications\Huawei\DevEco Studio\sdk\default\openharmony\native\sysroot`), both `cjpm build --target aarch64-linux-ohos` and `cjpm test --target aarch64-linux-ohos --no-run` succeed (aarch64 ELF, interpreter `/lib/ld-musl-aarch64.so.1`); export `CANGJIE_OHOS_SYSROOT`, `DEVECO_OH_NATIVE_HOME` and `DEVECO_CANGJIE_HOME`; the `aarch64-linux-ohos` target uses `-B/-L <sysroot>/usr/lib/aarch64-linux-ohos --sysroot`, and `f_view` additionally links `-lnative_window -lnative_buffer`. **Real-device run on HarmonyOS PC is done**: test ELF and module `.so` files are stripped of `.codesign`, re-signed with `binary-sign-tool sign -selfSign 1`, then `unittest_bin/f_view@fountain` runs directly on the HarmonyOS PC with `LD_LIBRARY_PATH`; 4/4 pass (FactoryTest, HarmonyTest incl. `harmonyPresentRecordsFrame`, HarmonyServicesTest). The HarmonyOS driver now also loads `fontFiles` in `prepareText` (system font, e.g. `/system/fonts/FZHeiT-SC-Regular.ttf`) and records the latest presented frame in `present` (`lastPresentedFrame()`/`presentedFrameCount()`, for headless capture/diagnostics).
- Apple targets: macOS/iOS/watchOS drivers, `shim/MacosAppKit.m`, `shim/IosUIKit.m`, `shim/WatchHost.swift` and `Apple_test.cj` are in place (source + tests only; build/run on target machines).
- Progress and blockers: `doc/progress-add-f-view.md`.


## Platform services (clipboard / IME)

Drivers implement `PlatformClipboard` (`readBytes`/`writeBytes`) and `PlatformIme` (`startIme`/`updateImeCursor`/`stopIme`) when supported; `ViewSession` probes and injects them into `UiApp`, and `PlatformInfo` advertises the capability bits.

| Platform | Clipboard | IME | Verified scope |
| --- | --- | --- | --- |
| Linux X11 | X11 CLIPBOARD selection protocol (`CLIPBOARD`/`UTF8_STRING`/`TARGETS`, SelectionRequest response, ConvertSelection/Notify read, SelectionClear invalidation, in-process fast path) | Not implemented (`supportsIme=false`, characters via KeyEvent `text`) | WSL real window: two-driver cross-window clipboard roundtrip + TextField e2e |
| Windows Win32 | `FountainClipboard` custom format via `OpenClipboard`/`GlobalAlloc`/`SetClipboardData`/`GetClipboardData` | `WM_IME_*` + imm32 `ImmGetCompositionStringW` (links `-limm32`) | Local cjcj 0.0.9: real clipboard roundtrip, TextField e2e, IME capability/mapping |
| Android | In-process cache + `PlatformIme` cursor record (`supportsClipboard/Ime=true`; host can extend via JNI bridge) | same | WSL nightly SDK/NDK: `cjpm build` and `cjpm test --no-run` pass; device run left to user |
| HarmonyOS | In-process cache + `PlatformIme` cursor record (host NAPI bridge extension point) | same | HarmonyOS PC real device: clipboard/IME service tests, font-file loading and presented-frame recording pass |
| macOS / iOS | Thin shim `fv_macos_clipboard_*`/`fv_ios_clipboard_*` over NSPasteboard/UIPasteboard (custom type) | `PlatformIme` records cursor rect | Source + tests only (build on target machines) |
| watchOS | Services not implemented, `supportsClipboard=false` | `supportsIme=false` | Source + tests only |

Test counts: Linux 13/13, Windows 9/9 (including service and accessibility cases; the Linux count includes 2 `AtspiBridgeTest` cases requiring `dbus-run-session` or a session bus).

Dark title bar: `NativeOptions(darkTitleBar: true)` switches the Windows system title bar to dark via `DwmSetWindowAttribute` (immersive dark mode + Win11 caption/text/border colors), and sets `_GTK_THEME_VARIANT=dark` on Linux/X11; the showcase app enables it with `--dark`.

Windows message-pump thread: Cangjie uses an M:N thread model, so Cangjie threads can migrate across native threads, while a Win32 window message queue is bound to the native thread that created the window. `NativePlatformDriver` therefore creates the window and runs the `GetMessageW` loop on a dedicated native thread (`CreateThread` + `windowsPumpThreadEntry` → `runMessagePump`); `WndProc` only pushes events into a locked queue, `pollEvents` drains the queue and waits up to the timeout, and `present` draws cross-thread via `GetDC(hwnd)`. This fixes the window becoming unresponsive / impossible to bring back to the foreground from the taskbar after losing focus (see `doc/verify-win-pump-thread.md`).


## Build and test commands

- Linux (WSL Ubuntu-24.04): `source /mnt/d/docs/work/cangjie/cangjie.sh && export CJPM_CONFIG=/mnt/d/docs/work/cangjie/repository && cd f_view && cjpm test` -> 13/13 (real window on `DISPLAY=:0` + X11 clipboard protocol + X11 accessibility properties + AT-SPI bridge; run under `dbus-run-session -- cjpm test`).
- Windows (host, cjcj 0.0.9 with `CANGJIE_HOME`/`PATH` pointing to `D:\docs\work\cangjie\cjcj-0.0.9\windows-x64\cangjie` and `CANGJIE_STDX_*` to `stdx-windows-x64`): `cd f_view; cjpm test` -> 9/9 (including `NotifyWinEvent` accessibility).
- Android (WSL nightly SDK/STDX + NDK r27d, see `doc/toolchain-nightly-android.md`): `cjpm build --target aarch64-linux-android` and `cjpm test --target aarch64-linux-android --no-run`.
- HarmonyOS (WSL nightly OHOS SDK/STDX + DevEco Studio Native sysroot):
  ```bash
  ln -sfn "/mnt/d/Applications/Huawei/DevEco Studio/sdk/default/openharmony/native/sysroot" /home/running/ohos-sysroot
  source /home/running/cangjie-nightly/1.3.0-alpha.20270101001009/ohos-sdk/cangjie/envsetup.sh
  N=/home/running/cangjie-nightly/1.3.0-alpha.20270101001009
  export CANGJIE_STDX_STATIC_PATH=$N/ohos-stdx/linux_ohos_aarch64_cjnative/static/stdx
  export CANGJIE_STDX_DYNAMIC_PATH=$N/ohos-stdx/linux_ohos_aarch64_cjnative/dynamic/stdx
  export CANGJIE_OHOS_SYSROOT=/home/running/ohos-sysroot
  export DEVECO_OH_NATIVE_HOME="/mnt/d/Applications/Huawei/DevEco Studio/sdk/default/openharmony/native"
  export DEVECO_CANGJIE_HOME=$N/ohos-sdk/cangjie
  cd f_view
  cjpm build --target aarch64-linux-ohos
  cjpm test --target aarch64-linux-ohos --no-run
  ```
  All modules use `-B/-L "${CANGJIE_OHOS_SYSROOT}/usr/lib/aarch64-linux-ohos" --sysroot "${CANGJIE_OHOS_SYSROOT}"` under `[target.aarch64-linux-ohos]`; `-B` is required because the bundled `ld.lld` does not search `-L` for bare `Scrt1.o/crti.o/crtn.o`. The `charset4cj` dependency reads `DEVECO_OH_NATIVE_HOME`/`DEVECO_CANGJIE_HOME` from its own manifest.
- wasm (`f_view_wasm`, WSL cjcj 0.0.9): `source /home/running/cjcj-0.0.9/wasm/cangjie/envsetup.sh`, `CANGJIE_STDX_STATIC_PATH=/home/running/cjcj-0.0.9/stdx-wasm/wasm32_js_cjnative/static/stdx`, `cd f_view_wasm && cjpm build --target wasm32-js` -> `target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm`.
- Apple (macOS/iOS/watchOS): shims `shim/*.m`/`WatchHost.swift` and `Platform{MacOS,IOS,WatchOS}.cj` are source + tests only (build on target machines; watchOS uses `--cfg "fview_watchos = 1"`).

## Limitations

- Linux has no XIM IME; X11 clipboard handles UTF8_STRING/TARGETS only (non-UTF-8 text is transcoded by the app via `charset4cj`).
- HarmonyOS cross-compilation and test compilation pass; on-device runs and Android/wasm/Apple runtime acceptance are left to the user.
- Accessibility bridge: Linux writes `_FOUNTAIN_A11Y_TREE` / `_FOUNTAIN_A11Y_ANNOUNCE` X11 properties and best-effort connects an AT-SPI D-Bus bridge exporting objects and announcement signals (see below); Windows calls `NotifyWinEvent` (`EVENT_OBJECT_REORDER` / `EVENT_OBJECT_NAMECHANGE`); Apple shims call NSAccessibility/UIAccessibility (not compiled on target machines); Android/Harmony stay memory-recorded; `supportsNativeAnnounce()` reports whether a native bridge is wired.


### Linux AT-SPI D-Bus bridge (add-gui-final-boundaries)

- `AtspiBridge` (Linux/gnu): dynamically binds `libdbus-1.so.3`; after connecting to the session bus it calls `org.a11y.Bus.GetAddress` to reach the accessibility bus and calls `dbus_bus_register` (falls back to the session bus when the service is absent or fails); sends `org.a11y.atspi.Socket.Embed` to `org.a11y.atspi.Registry` (failure is non-fatal; see `embeddedToRegistry()`/`usingAccessibilityBus()`).
- Exports root object `/org/a11y/atspi/accessible/root` and node paths `/org/a11y/atspi/accessible/root/<index>`; `updateSemantics(nodes)` rebuilds the snapshot. `pump(timeoutMs)` pulls and dispatches calls via `dbus_connection_read_write` + `dbus_connection_pop_message` (no C callbacks): `org.freedesktop.DBus.Properties.Get/GetAll/Set` (Name/Description/ChildCount/Role/Interfaces/States), `org.a11y.atspi.Accessible` (GetChildAtIndex/GetChildren/GetName/GetParent/GetRole/GetRoleName/GetState/GetInterfaces/GetAttributes/GetChildCount/GetDescription), `org.a11y.atspi.Component.GetExtents`, `org.freedesktop.DBus.Peer.Ping` and `org.freedesktop.DBus.Introspectable.Introspect`.
- `announce(text)` emits the `org.a11y.atspi.Event.Object` `Announcement` signal with the text payload when connected; `supportsNativeAnnounce()` remains true on Linux.
- `NativePlatformDriver` best-effort creates and connects the bridge after X11 init: `updateSemantics` syncs nodes, `announce` forwards, `pollEvents` pumps non-blockingly (`pump(0)`), `dispose` closes it; on failure the X11 property bridge remains as fallback.
- `AtspiBridgeTest` (WSL, `dbus-run-session -- cjpm test`) verifies the methods/properties over `gdbus` on the bridge's bus and captures the `Announcement` signal with `dbus-monitor`; Linux suite passes 13/13. Real desktop AT-SPI clients (orca/accerciser) still need end-to-end acceptance on a desktop session.
