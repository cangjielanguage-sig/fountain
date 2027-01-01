# 官方 nightly SDK / STDX / Android NDK 安装与 Android 编译记录

按用户要求，从 <https://gitcode.com/Cangjie/nightly_build/releases> 安装官方 SDK 与 STDX，用于测试 Android 相关代码。

## 安装

版本：`1.3.0-alpha.20270101001009`（`Cangjie/nightly_build` releases，资产 URL：`https://gitcode.com/Cangjie/nightly_build/releases/download/1.3.0-alpha.20270101001009/...`）。

| 资产 | 大小（字节） | WSL 解压目录 |
| --- | --- | --- |
| `cangjie-sdk-linux-x64-android-1.3.0-alpha.20270101001009.tar.gz` | 258484070 | `/home/running/cangjie-nightly/1.3.0-alpha.20270101001009/sdk/cangjie` |
| `cangjie-stdx-android-aarch64-1.3.0-alpha.20270101001009.1.zip` | 75598484 | `/home/running/cangjie-nightly/1.3.0-alpha.20270101001009/stdx/linux_android_aarch64_cjnative` |
| `android-ndk-r27d-linux.zip`（腾讯镜像 `mirrors.cloud.tencent.com/AndroidSDK/`） | 663956036 | `/home/running/android-ndk-r27d` |

版本检查：

- `cjc --version`：`Cangjie Compiler: 1.3.0-alpha.20270101001009 (cjnative)`
- `cjpm --version`：`Cangjie Project Manager: 1.3.0-alpha.17`
- SDK `modules/`：`linux_android_aarch64_cjnative`、`linux_android23_arm_cjnative`、`linux_x86_64_cjnative`
- STDX `linux_android_aarch64_cjnative/static/stdx` 含 `stdx.compress.zlib.cjo` 与 `libstdx.compress.zlib.a`（Android 依赖所需），`dynamic/stdx` 含 `.so`。
- 官方 SDK 的 `third_party/llvm/bin` 不在 `envsetup.sh` 的 PATH 中，需手动加入（否则报 `not found llvm-ar`）。

## Android 编译命令（WSL）

```bash
V=1.3.0-alpha.20270101001009
N=/home/running/cangjie-nightly/$V
source $N/sdk/cangjie/envsetup.sh
export PATH=$N/sdk/cangjie/third_party/llvm/bin:$PATH
export CANGJIE_STDX_STATIC_PATH=$N/stdx/linux_android_aarch64_cjnative/static/stdx
export CANGJIE_STDX_DYNAMIC_PATH=$N/stdx/linux_android_aarch64_cjnative/dynamic/stdx
export CANGJIE_STDX_PATH=$CANGJIE_STDX_DYNAMIC_PATH
export CANGJIE_ANDROID_NDK_ROOT=/home/running/android-ndk-r27d
cd /mnt/d/docs/work/cangjie/projects/fountain/.worktrees/gui/f_view
cjpm build --target aarch64-linux-android
cjpm test --target aarch64-linux-android --no-run   # 交叉编译测试，不在 WSL 运行
```

说明：

- `f_gfx` 的 `cjpm.toml` 增加 `[target.aarch64-linux-android.bin-dependencies] path-option=["${CANGJIE_STDX_STATIC_PATH}"]`，以解析 `stdx.compress.zlib`。
- `f_view`/`f_ui`/`f_font`/`f_view_core`/`f_gfx` 的 `cjpm.toml` 增加 `[target.aarch64-linux-android]` 的 `compile-option`/`override-compile-option`（含 `${CANGJIE_ANDROID_NDK_ROOT}` 的 `--sysroot`、`-L.../lib/clang/18/lib/linux`、`-B.../bin`），`f_view` 另加 `link-option = "-landroid"` 以解析 `ANativeWindow_*` 符号。
- 结果：`cjpm build --target aarch64-linux-android` **退出码 0**，产物 `target/aarch64-linux-android/release/f_view@fountain/libf_view@fountain.so`；`cjpm test --target aarch64-linux-android --no-run` **退出码 0**（测试用例编译通过，设备运行由用户执行）。
- OHOS 目标本次未安装官方 OHOS SDK/STDX，仍保留此前 cjcj 阻塞结论（缺 ohos stdx 与 sysroot）；Apple 三端仅代码与测试用例（目标机编译）。
