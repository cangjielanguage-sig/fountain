# cjcj 0.0.9 工具链安装记录

安装目标：发布页 <https://github.com/cjcj-dev/cjcj/releases/tag/v0.0.9>。本机直连 `github.com` 超时，下载经 `https://gh-proxy.com/` 镜像完成，并用发布页提供的 `.sha256` 资产逐一校验通过。

## WSL Ubuntu-24.04

安装根目录：`/home/running/cjcj-0.0.9/`（独立目录，不覆盖既有 `/mnt/d/docs/work/cangjie/cangjie-linux-bin` 原生 SDK）。

| 资产 | 解压目录 | 大小（字节） | sha256 |
| --- | --- | --- | --- |
| `cjcj-0.0.9-linux-x64-android.tar.gz` | `/home/running/cjcj-0.0.9/android/cangjie` | 487317652 | `848f334aa32093780a83aecc15f108d97430cd0fbe90b907f05bdcfe88ff483b` |
| `cjcj-0.0.9-linux-x64-ohos.tar.gz` | `/home/running/cjcj-0.0.9/ohos/cangjie` | 622670883 | `def6bfd02cf42b93b8c35942a6fcc60d6fdaeeff86d36304266a2da6748902b5` |
| `cjcj-0.0.9-linux-x64-wasm.tar.gz` | `/home/running/cjcj-0.0.9/wasm/cangjie` | 511982326 | `0d7be0531416d0dbfd44ae1d31742e6109bd72d8c86aaf8c9b88634624eece9e` |
| `cjcj-stdx-0.0.9-wasm.zip` | `/home/running/cjcj-0.0.9/stdx-wasm` | 7377053 | `def022ec6d008ad00ccf8ccb99e807920fddc75523be9b9ee1f7aa506b56967e` |

环境与版本（`source <解压目录>/cangjie/envsetup.sh` 后）：

- `cjc --version`：`Cangjie Compiler: 0.0.9 (cjcj)`，宿主目标 `x86_64-unknown-linux-gnu`（三个包一致）。
- `cjpm --version`：`Cangjie Project Manager: 1.3.0-alpha.08`（三个包一致）。
- `android/cangjie/modules`：`linux_android_aarch64_cjnative`、`linux_x86_64_cjnative`。
- `ohos/cangjie/modules`：`linux_ohos_aarch64_cjnative`、`linux_ohos_x86_64_cjnative`、`linux_x86_64_cjnative`、`windows_x86_64_cjnative`。
- `wasm/cangjie/modules`：`linux_x86_64_cjnative`、`wasm32_js_cjnative`、`wasm32_wasi_cjnative`、`wasm32_wasip2_cjnative`、`wasm32_wasip3_cjnative`。
- `stdx-wasm` 解压出 `wasm32_js_cjnative/static/stdx`、`wasm32_wasi_cjnative/static/stdx`、`wasm32_wasip2_cjnative/static/stdx`、`wasm32_wasip3_cjnative/static/stdx`。

备注：`/mnt/d/docs/work/cangjie/cangjie-linux-bin/sdk/cjcj/cangjie` 是另一份已存在的 cjcj 0.0.9 Linux 宿主（`cjc --version` 同为 `0.0.9 (cjcj)`），本次安装不修改它。

## Windows

解压目录：

- `D:\docs\work\cangjie\cjcj-0.0.9\windows-x64\cangjie`（`cjcj-0.0.9-windows-x64.zip`，sha256 `e2297be80a6933cd50db99f66cabd19ca78fcbe794517a28111b2b79a49ca79e`）
- `D:\docs\work\cangjie\cjcj-0.0.9\stdx-windows-x64`（`cjcj-stdx-0.0.9-windows-x64.zip`，sha256 `3515e684e9e8486e3d65ad3a75ac59362bcc92a6eedadd567a9c81deb24c1638`）

环境：使用解压目录下的 `envsetup.ps1` / `envsetup.bat`（`CANGJIE_HOME` 指向 `...\windows-x64\cangjie`）。

- `bin\cjc.exe --version`：`Cangjie Compiler: 0.0.9 (cjcj)`，`Target: x86_64-w64-mingw32`。
- `tools\bin\cjpm.exe` 初始无法启动：`0xC0000139`（ENTRYPOINT_NOT_FOUND）。`llvm-objdump -p` 显示其导入 `libwinpthread-1.dll!clock_gettime64`，发布包未携带该 DLL，既有 SDK 各版本的 `libwinpthread-1.dll` 仅导出 `clock_gettime`。从 MSYS2 UCRT64 安装 `libwinpthread-1.dll`（包 `mingw-w64-ucrt-x86_64-libwinpthread-12.0.0.r747.g1a99f8514-1-any`，导出 `clock_gettime`/`clock_gettime32`/`clock_gettime64`）到 `tools\bin\` 后 `cjpm --version` 输出 `Cangjie Project Manager: 1.3.0-alpha.08` 并可正常构建。
- `cjpm build/test` 需配置：`CANGJIE_STDX_DYNAMIC_PATH=D:\docs\work\cangjie\cjcj-0.0.9\stdx-windows-x64\windows_x86_64_cjnative\dynamic\stdx`（对应 `cjcj-stdx-0.0.9-windows-x64.zip` 解压内容），以及 `CANGJIE_HOME`/`PATH` 指向本工具链目录。
- 补充发现：既有 `cangjie-win-bin\sdk\current\third_party\mingw\lib` 缺少 `libgdi32.a`（含 `libuser32.a`、`libcrypt32.a`，无 `gdi32`），链接 Win32 GDI 符号会报 `unable to find library -lgdi32`；cjcj 0.0.9 Windows 包的 `third_party\mingw\lib` 包含完整的 `libgdi32.a`，因此 Windows 版 `f_view` 使用 cjcj 0.0.9 工具链构建与测试。
