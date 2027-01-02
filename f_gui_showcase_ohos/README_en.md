# f_gui_showcase_ohos

Native window host for HarmonyOS PC (`aarch64-linux-ohos`): an ArkTS `XComponent` provides the surface, and a thin NAPI
bridge submits the frames rendered by `f_view.NativePlatformDriver` + `ViewSession` (`f_gui_showcase` widget gallery)
directly into the native window as RGBA buffers (no ArkUI widgets are used for the gallery). The content is adaptive by
default: the `XComponent` fills the window, and window resizes rebuild the layout and repaint at the new resolution.

## Layout

| Path | Role |
| --- | --- |
| `src/f_gui_showcase_ohos.cj` | Cangjie host: `ShowcaseHost` and `@C` exports `fv_showcase_{init,bind,render,resize,tick,touch,key,stop}` |
| `hap/entry/src/main/cpp/fountain_napi.cpp` | NAPI bridge (`libfountainview.so`), linked only against `libace_napi` and `libhilog_ndk`; `start()` loads the Cangjie host with runtime `LoadCJLibraryWithInit` (runs package initialization) and resolves symbols via `FindCJSymbol` |
| `hap/entry/src/main/ets/pages/Index.ets` | ArkTS page: full-window `XComponent`, starts on `onLoad`, calls `resize` on `onAreaChange`, forwards touch/key events |
| `hap/entry/src/main/ets/entryability/EntryAbility.ets` | Entry ability loading `pages/Index` |
| `hap/entry/extra-libs/arm64-v8a/libc++.so` | Copied from device `/system/lib64/chipset-sdk-sp/libc++.so` (apps cannot see the system `libc++.so` from their linker namespace; not committed) |
| `tools/pack_ohos_hap.py` | Post-packaging: injects `libc++.so`, re-signs every `.so` in the HAP, re-signs the HAP |

## Build (cross-compile on the fusion host, package locally)

1. On the fusion host run `cjpm build --target aarch64-linux-ohos` for `f_ui`, `f_view_core`, `f_view`, `f_gui_showcase`, `f_gui_showcase_ohos`.
2. Copy `f_gui_showcase_ohos/target/aarch64-linux-ohos/release/**/*.so` into `hap/entry/libs/arm64-v8a/`.
3. Compile `fountain_napi.cpp` with the NDK clang++ into `hap/entry/libs/arm64-v8a/libfountainview.so`.
4. `hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon`.
5. `python3 tools/pack_ohos_hap.py entry/build/default/outputs/default/entry-default-unsigned.hap /tmp/fountain_showcase.hap`
   (hvigor strips `.codesign` while packaging, which makes the HarmonyOS loader reject libraries with `EACCES`; each `.so` must be
   re-signed with `binary-sign-tool sign -selfSign 1` before signing the HAP).
6. `hdc install -r /tmp/fountain_showcase.hap && hdc shell aa start -a EntryAbility -b com.fountain.showcase -m entry`.

## Adaptive layout

- ArkTS: `XComponent` is `100% × 100%`; `onAreaChange` converts the area (vp) to physical pixels and calls `resize(pw, ph, dpr)`.
- Cangjie: `fv_showcase_resize` updates the logical viewport, calls `NativePlatformDriver.setSurfaceMetrics` (buffer geometry +
  `MetricsChanged` event), and `ViewSession.frame` lets `UiApp.setViewport` re-evaluate the view closure at the new size;
  `f_gui_showcase.buildShowcase` stretches columns/cards with the viewport width.
- `f_ui.UiApp.setViewport` marks `needsFrame`, so size-dependent views rebuild when the viewport changes (covered by
  `SessionResizeTest` in `f_view_core`).

## Diagnostics

`fountain_napi.cpp` logs to hilog (tag `Fountain`, domain `0xD001`) stages such as `bridge constructor`, `module init`, host loading,
`Start:` and `Resize:`, together with the Cangjie `diag` string (`I1model;...;B2bound=1;R2done;`). Failures are also shown on screen
via `lastMessage()`.
