# f_gui_showcase_ohos

鸿蒙 PC（HarmonyOS，`aarch64-linux-ohos`）原生窗口宿主：用 `XComponent` 提供 surface，通过 NAPI 桥把
`f_view.NativePlatformDriver` + `ViewSession` 渲染的 `f_gui_showcase` 控件总览直接提交到原生窗口（RGBA buffer），
不依赖 ArkUI 控件绘制。窗口内容默认自适应：`XComponent` 铺满窗口，尺寸变化时重建布局并按新分辨率重绘。

## 结构

| 路径 | 作用 |
| --- | --- |
| `src/f_gui_showcase_ohos.cj` | 仓颉宿主模块：`ShowcaseHost` 与 `fv_showcase_{init,bind,render,resize,tick,touch,key,stop}` 等 `@C` 导出 |
| `hap/entry/src/main/cpp/fountain_napi.cpp` | NAPI 桥：`libfountainview.so`，仅依赖 `libace_napi`、`libhilog_ndk`；`start()` 内用运行时 `LoadCJLibraryWithInit` 加载仓颉宿主库（执行包初始化），`FindCJSymbol` 解析符号 |
| `hap/entry/src/main/ets/pages/Index.ets` | ArkTS 页面：`XComponent` `100%×100%`，`onLoad` 启动、`onAreaChange` 调 `resize`、触摸/键盘事件转发 |
| `hap/entry/src/main/ets/entryability/EntryAbility.ets` | 入口 Ability，加载 `pages/Index` |
| `hap/entry/extra-libs/arm64-v8a/libc++.so` | 从设备 `/system/lib64/chipset-sdk-sp/libc++.so` 拷贝（应用命名空间不可见系统 `libc++.so`，不随仓库提交） |
| `tools/pack_ohos_hap.py` | 打包后处理：注入 `libc++.so`、对 HAP 内全部 `.so` 重新代码签名、重新签 HAP |

## 构建流程（融合环境交叉编译 + 本机 hvigor 打包）

1. 融合侧按 `aarch64-linux-ohos` 目标 `cjpm build`：`f_ui`、`f_view_core`、`f_view`、`f_gui_showcase`、`f_gui_showcase_ohos`。
2. 把 `f_gui_showcase_ohos/target/aarch64-linux-ohos/release/**/*.so` 复制到 `hap/entry/libs/arm64-v8a/`。
3. 用 NDK clang++ 编译 `fountain_napi.cpp` 为 `hap/entry/libs/arm64-v8a/libfountainview.so`。
4. `hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon`。
5. `python3 tools/pack_ohos_hap.py entry/build/default/outputs/default/entry-default-unsigned.hap /tmp/fountain_showcase.hap`
   （hvigor 打包会 strip 掉 `.codesign`，导致鸿蒙加载器 `EACCES` 拒绝加载；必须对每个 `.so` 重新 `binary-sign-tool sign -selfSign 1` 后再签 HAP）。
6. `hdc install -r /tmp/fountain_showcase.hap && hdc shell aa start -a EntryAbility -b com.fountain.showcase -m entry`。

## 自适应

- ArkTS：`XComponent` 尺寸为 `100% × 100%`；`onAreaChange` 把当前区域（vp）换算成物理像素后调用 `resize(pw, ph, dpr)`。
- 仓颉：`fv_showcase_resize` 更新 `ViewSize` 逻辑视口 → `NativePlatformDriver.setSurfaceMetrics`（更新缓冲几何并入队 `MetricsChanged`）→
  `ViewSession.frame` 触发 `UiApp.setViewport`，视图闭包以新尺寸重新求值并重绘；`f_gui_showcase.buildShowcase` 随视口宽度伸展两列与卡片。
- `f_ui.UiApp.setViewport` 会置 `needsFrame`，保证按窗口尺寸构建的视图在视口变化后重建（由 `f_view_core` 的 `SessionResizeTest` 覆盖）。

## 诊断

`fountain_napi.cpp` 通过 hilog（tag `Fountain`，domain `0xD001`）输出 `bridge constructor`、`module init`、`load` 阶段、
`Start:` 与 `Resize:` 等日志，附带仓颉侧诊断串 `diag`（`I1model;...;B2bound=1;R2done;`）。异常时界面同时显示 `lastMessage()` 文本。
