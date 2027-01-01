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
| HarmonyOS | develop + tests + cjcj `linux-x64-ohos` compile | — | device run |
| wasm (`f_view_wasm`) | develop + in-memory host `cjpm test` + cjcj `linux-x64-wasm` (`wasm32-js` + `stdx-0.0.9-wasm`) compile | — | browser acceptance |
| macOS / iOS / watchOS | — | — | source + tests only; build/run on target machines |

Development order: Linux → Windows → Android → HarmonyOS → macOS → iOS → watchOS → wasm.

## Status

- Linux (X11) and Windows (Win32): implemented, real-window tests and benchmarks pass (WSL 8/8, Windows 6/6; see `doc/progress-add-f-view.md`).
- wasm (`f_view_wasm`): native tests 3/3 pass; cjcj `wasm32-js` build succeeds on WSL.
- Android: compiled with official nightly SDK `1.3.0-alpha.20270101001009` + STDX `android-aarch64` + NDK r27d: `cjpm build --target aarch64-linux-android` and `cjpm test --target aarch64-linux-android --no-run` both exit 0 (see `doc/toolchain-nightly-android.md`); device run is left to the user.
- HarmonyOS: source and tests written; compilation still blocked by missing official OHOS SDK/STDX/sysroot.
- Apple targets: macOS/iOS/watchOS drivers, `shim/MacosAppKit.m`, `shim/IosUIKit.m`, `shim/WatchHost.swift` and `Apple_test.cj` are in place (source + tests only; build/run on target machines).
- Progress and blockers: `doc/progress-add-f-view.md`.


## Platform services (clipboard / IME)

Drivers implement `PlatformClipboard` (`readBytes`/`writeBytes`) and `PlatformIme` (`startIme`/`updateImeCursor`/`stopIme`) when supported; `ViewSession` probes and injects them into `UiApp`, and `PlatformInfo` advertises the capability bits.

| Platform | Clipboard | IME | Verified scope |
| --- | --- | --- | --- |
| Linux X11 | In-process byte cache (`supportsClipboard=true`; cross-app X11 CLIPBOARD selection protocol not implemented) | Not implemented (`supportsIme=false`, characters via KeyEvent `text`) | WSL real window: cache roundtrip + TextField copy/paste e2e |
| Windows Win32 | `FountainClipboard` custom format via `OpenClipboard`/`GlobalAlloc`/`SetClipboardData`/`GetClipboardData` | `WM_IME_*` + imm32 `ImmGetCompositionStringW` (links `-limm32`) | Local cjcj 0.0.9: real clipboard roundtrip, TextField e2e, IME capability/mapping |
| Android | In-process cache + `PlatformIme` cursor record (`supportsClipboard/Ime=true`; host can extend via JNI bridge) | same | WSL nightly SDK/NDK: `cjpm build` and `cjpm test --no-run` pass; device run left to user |
| HarmonyOS | In-process cache + `PlatformIme` cursor record (host NAPI bridge extension point) | same | Source + tests written; not compiled (missing official OHOS SDK/STDX) |
| macOS / iOS | Thin shim `fv_macos_clipboard_*`/`fv_ios_clipboard_*` over NSPasteboard/UIPasteboard (custom type) | `PlatformIme` records cursor rect | Source + tests only (build on target machines) |
| watchOS | Services not implemented, `supportsClipboard=false` | `supportsIme=false` | Source + tests only |

Test counts: Linux 9/9, Windows 8/8 (including service cases).
