# 验证记录：add-gui-final-boundaries（Linux AT-SPI 桥与跨平台回归）

日期：2027-01-01。

## 实现

- `src/AtspiBridge.cj`（`@When[os == "Linux" && env == "gnu"]`）：`libdbus-1.so.3` 经 `dlopen/dlsym` 动态绑定（会话总线 → `org.a11y.Bus.GetAddress` 无障碍总线 → `dbus_bus_register`，失败逐级回退；`org.a11y.atspi.Registry` 的 `Socket.Embed` 失败不致命）；`pump(timeoutMs)` 用 `dbus_connection_read_write` + `dbus_connection_pop_message` 拉取（不使用 C 回调），处理 `Properties.Get/GetAll/Set`、`Accessible.GetChildAtIndex/GetChildren/GetName/GetParent/GetRole/GetRoleName/GetState/GetInterfaces/GetAttributes/GetChildCount/GetDescription`、`Component.GetExtents`、`Peer.Ping`、`Introspect`；`announce` 发 `org.a11y.atspi.Event.Object.Announcement` 信号；`close` 对私有连接先 `dbus_connection_close` 再 unref。
- `src/PlatformLinux.cj`：驱动构造时尽力连接桥；`updateSemantics`/`announce` 同步到桥；`pollEvents` 开头 `pump(0)` 非阻塞分发；`dispose` 关闭；X11 属性桥保留为回退/兼容。
- `src/Atspi_test.cj`：`AtspiBridgeTest` 2 项，经 `gdbus`（与桥同总线：`connectionAddress()` 非空用 `--address`，否则 `--session`）协议级断言，`dbus-monitor` 捕获 `Announcement` 信号；测试用后台 `pump` 线程避免注册表主动调用（Properties.Set/Introspect）导致的等待竞争。

## 实测（WSL Ubuntu-24.04，`dbus-run-session -- cjpm test`）

- `f_view`：**13/13** 通过（新增 `atspiBridgeExportsTreeAndAnswersQueries`、`atspiBridgeAnnouncementSignal`；原有 Linux 11 项通过）。
- 验证项：根对象 `GetChildren`/`GetChildAtIndex` 返回 `(busName, /org/a11y/atspi/accessible/root/<i>)`；`Properties.Get(Name/ChildCount)` 与 `GetName`/`GetRoleName`/`GetChildCount`/`GetState`（含 FOCUSABLE|FOCUSED|SELECTABLE|SENSITIVE|SHOWING|VISIBLE 与文本 SELECTABLE_TEXT 位）/`GetExtents`（10,20,80,30）/`GetParent`/`GetInterfaces`/`GetAttributes`（toolkit=fountain、role、id）/`GetAll`/`Ping`/`Introspect`；`Announcement` 信号携带「保存成功」。
- 如无 `dbus-run-session`，测试在无会话总线时打印 SKIP；WSL 默认 `DBUS_SESSION_BUS_ADDRESS` 存在时也可直接运行。

## 其他平台的 f_view 回归

- Windows 本机 cjcj：`f_view` 9/9（AtspiBridge 以 `env == "gnu"` 条件排除）；WSL 复跑 13/13。
- 未验证：真实桌面会话下 orca/accerciser 等 AT-SPI 客户端联调、对无障碍总线实际注册表（at-spi2-registryd）的完整 `Embed` 流程验收仍留给用户实机确认。

## HarmonyOS（aarch64-linux-ohos）sysroot 接入复验（2027-01-01）

- sysroot：DevEco Studio 5.0.0.71（HarmonyOS NEXT API 12）自带 `sdk/default/openharmony/native/sysroot`（WSL 软链 `/home/running/ohos-sysroot`），含 `usr/lib/aarch64-linux-ohos/{Scrt1.o,crt1.o,crti.o,crtn.o,libc.so,libm.a,libdl.a,libnative_window.so,libnative_buffer.so,...}`（107 个文件）。
- `cjpm.toml`：`f_base`、`f_font`、`f_gfx`、`f_ui`、`f_view_core` 与 `f_view`（新增 ohos 目标）的 `[target.aarch64-linux-ohos]` 使用 `-B/-L "${CANGJIE_OHOS_SYSROOT}/usr/lib/aarch64-linux-ohos" --sysroot "${CANGJIE_OHOS_SYSROOT}"`；`f_view` 增加 `link-option = "-lnative_window -lnative_buffer"`（解析 `OH_NativeWindow_*`/`OH_NativeBuffer_*`）。`-B` 解决自带 `ld.lld` 不搜索 `-L` 中裸名 crt 的问题（无需在构建目录放软链）。
- 环境变量：`CANGJIE_OHOS_SYSROOT=/home/running/ohos-sysroot`、`DEVECO_OH_NATIVE_HOME=/mnt/d/Applications/Huawei/DevEco Studio/sdk/default/openharmony/native`、`DEVECO_CANGJIE_HOME=/home/running/cangjie-nightly/1.3.0-alpha.20270101001009/ohos-sdk/cangjie`（后两者供 `charset4cj` 依赖自身配置），并设 `CANGJIE_STDX_*` 指向 `ohos-stdx/linux_ohos_aarch64_cjnative/{static,dynamic}/stdx`。
- 实测（WSL，nightly `1.3.0-alpha.20270101001009`）：`cjpm build --target aarch64-linux-ohos` 成功，产出全部 GUI 模块 `.so`（`f_gfx`/`f_font`/`f_ui`/`f_view_core`/`f_view` 与 `charset4cj`，`file` 为 ARM aarch64 shared object）；`cjpm test --target aarch64-linux-ohos --no-run` 成功，生成 `target/aarch64-linux-ohos/release/unittest_bin/f_view@fountain`（aarch64 PIE，interpreter `/lib/ld-musl-aarch64.so.1`）。
- 未验证：HarmonyOS 设备/PC 实机运行与真机 UI 验收。
