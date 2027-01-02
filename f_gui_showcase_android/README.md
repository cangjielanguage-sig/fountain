# f_gui_showcase_android

`f_gui_showcase` 控件总览界面的 Android 原生启动器（`aarch64-linux-android`）：

- 纯仓颉实现 `android.app.NativeActivity` 入口（无 Java/Kotlin、无 classes.dex）：`shim.c` 编译成 `libmain.so` 提供 `ANativeActivity_onCreate`，负责初始化仓颉运行时（`CJ_MRT_CjRuntimeInit` → `CJ_MRT_CjRuntimeStart`）并调用本模块导出的 `fountain_showcase_on_create`；仓颉侧需在 CJ 主线程依次调用根包的 `_CGP…ifHv` / `_CGP…ilHv` / `_CGP…iiHv` 完成包级全局变量初始化（`ii` 完成前全局常量如 `FONT_DEFAULT_LIMITS` 为空，会在构造文本引擎时崩溃）。回调驱动 `f_view` 的 Android `NativePlatformDriver`（`ANativeWindow` 上屏、`AInputQueue` 触摸/按键事件）。
- 界面：深色版 `buildShowcase(model, vpW, vpH, dark: true)`；中文字体来自 APK `assets/simhei.ttf`（以 `EmbeddedFont` 注入，族名 `Sans`）。
- 有效 DPR：`min(设备 densityDpr, 宽/1040, 高/760)`，保证 1040×760 的总览布局至少完整可见；方向在清单中锁定为横屏。
- 返回键结束 Activity。

## 构建（WSL + 官方 nightly Android SDK + NDK r27d）

```bash
V=1.3.0-alpha.20270101001009
N=/home/running/cangjie-nightly/$V
source $N/sdk/cangjie/envsetup.sh
export PATH=$N/sdk/cangjie/third_party/llvm/bin:$PATH
export CANGJIE_STDX_STATIC_PATH=$N/stdx/linux_android_aarch64_cjnative/static/stdx
export CANGJIE_STDX_DYNAMIC_PATH=$N/stdx/linux_android_aarch64_cjnative/dynamic/stdx
export CANGJIE_STDX_PATH=$CANGJIE_STDX_DYNAMIC_PATH
export CANGJIE_ANDROID_NDK_ROOT=/home/running/android-ndk-r27d
cd f_gui_showcase_android
cjpm build --target aarch64-linux-android
```

产物：`target/aarch64-linux-android/release/f_gui_showcase_android@fountain/libf_gui_showcase_android@fountain.so`（导出 `fountain_showcase_on_create`）。打包 APK 时需同时打入：
- Android 运行时/标准库：`$N/sdk/cangjie/runtime/lib/linux_android_aarch64_cjnative/*.so` 与 NDK `libc++_shared.so`；
- 本模块与依赖 `.so`，文件名及二进制中 `@fountain.so` / `@cangjie_tpc.so` 需替换为 `_fountain.so` / `_cangjie_tpc.so`（Android 链接器不接受 `@`）；
- `shim.c` 用 NDK clang 编译为 `libmain.so`：`clang --target=aarch64-linux-android24 -shared -fPIC -O2 -o lib/arm64-v8a/libmain.so shim.c -llog -ldl`；
- `assets/simhei.ttf`。

首次（或更新）启动时华为平板会弹出应用市场安装确认，需在设备上确认（`adb install -r` 配合点击「继续安装」）。
