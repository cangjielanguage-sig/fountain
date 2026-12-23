# CJMP、CJGUI、仓翠、仓绘的零第三方依赖核查

## 执行摘要

在这四个仓颉 GUI 项目中，只有 **CJGUI** 符合「运行时只依赖操作系统框架、仓颉标准库与项目自有模块」的零第三方依赖口径；其核心 `cjpm.toml` 没有远程包依赖，原生渲染器源码也在本仓库内，只链接 macOS 系统框架。**仓翠 CUI、仓绘 CangHui、CJMP 都不是零第三方依赖**：仓翠显式依赖 CangjieSDL 与 SDL3 系列动态库；仓绘只是把 SDL3/SDL3_ttf 的绑定与 Windows DLL 以本地路径放进仓库；CJMP 的引擎是 fork 自 arkui-x 的 C++ 引擎，需要下载预编译依赖并包含第三方开源软件。

## 背景与口径

用户所在项目的设计稿将「零第三方依赖」定义为：运行时只依赖操作系统自带库/框架与仓颉标准库，项目内模块除外，不依赖 SDL / Skia / FreeType / HarfBuzz / WebView。按此口径，需要区分三类东西：仓颉包依赖（`cjpm.toml` 中的 `[dependencies]`）、原生动态库依赖（`[ffi.c]`、`link-option`、README 的运行库要求）、以及操作系统框架和构建工具。以下核查以官方仓库的一手配置为准。

## 分项目核查

### CJGUI：是（按上述口径）

`runtime/cjgui/cjpm.toml` 只有两项外部声明，且都指向仓库内部：

```toml
[dependencies]
cjgui_shared_operation_core = { path = "./shared_operation_core" }

[ffi.c]
cjgui_internal_renderer = { path = "./native/lib" }
```

其 `link-option` 为 `-framework AppKit -framework Metal -framework MetalKit -framework QuartzCore -lobjc`，链接的都是 macOS 系统框架与系统 Objective-C 运行库。`shared_operation_core/cjpm.toml` 同样没有任何依赖项；`runtime/cjgui/native/` 下是项目自有的 Objective-C/C 源码（`cjgui_*` 前缀），未发现 `third_party`、`vendor` 或 Pods 目录；仓库根目录的 `NOTICE` 也没有列举第三方组件。官方 README 明确声明主渲染链「零 SDL / Qt / Flutter / Skia / GPUI / WebView 依赖」，并说明 macOS 直连 AppKit + Metal；关于 `cjgui3d` 的开发者文章也明确其三维核心只用 `std.collection` 与 `std.math`，原生后端仍使用操作系统图形能力。

边界说明：CJGUI 的「零三方」不等于「零外部要求」。其 macOS 首版构建需要仓颉 1.1.3、Xcode Command Line Tools、Python 3.11+，运行时依赖 macOS 系统框架；这些属于平台 SDK/系统框架与构建工具，不是第三方运行库。公共 API 目前仍为 experimental，且不提供预编译二进制安装包。

### 仓翠 CUI（CangjieGUI）：否

`SunriseSummer/CangjieGUI` 的 `cjpm.toml` 显式声明了远程 Git 依赖：

```toml
[dependencies]
sdl = { git = "https://github.com/SunriseSummer/CangjieSDL.git" }
```

CangjieSDL 是对 SDL3 的仓颉封装，其 `cjpm.toml` 通过 `[ffi.c]` 声明了 `SDL3`、`SDL3_ttf`、`SDL3_image`，官方 README 要求准备 SDL 3.4.12、SDL_ttf 3.2.2、SDL_image 3.4.6 的动态库；CUI 的 README 也要求发布或部署时确保 SDL / SDL_ttf / SDL_image 动态库可被加载。因此仓翠在仓颉包层和运行库层都存在第三方依赖，与零三方硬约束直接冲突。

### 仓绘 CangHui：否（第三方被 vendored 进仓库）

仓绘的 `cjpm.toml` 看起来只有本地依赖：GitHub `Celading/CangHui` 当前为 `sdl = { path = "./sdl" }`；GitCode `CjKu/CangHui` 的旧版镜像同样为 `sdl = { path = "./sdl" }`。但 `sdl/` 不是项目自研模块，而是随仓库分发的 CangjieSDL 类绑定：`sdl/cjpm.toml` 的 `[ffi.c]` 为 `SDL3` 与 `SDL3_ttf`，路径指向 `./.sdl3`；仓库中实际提交了 `SDL3.dll`、`SDL3_ttf.dll` 等 Windows 动态库；`sdl/NOTICE` 明确列出 SDL3 与 SDL3_ttf 为第三方软件（zlib 许可）。README 也说明底层依赖仓颉 SDL 图形库，当前母体分支保留仓库内 `sdl` 模块，并要求部署时提供 SDL 和 SDL_ttf 动态库。仓绘从 CangjieGUI 演进而来，同样不是零第三方；只是依赖形态从 Git 依赖变成了「本地路径 + vendored 二进制」。

### CJMP：否

CJMP 是跨平台整体框架，不是单一纯仓颉包。其 `Engine` 是 C++ UI 引擎，README 注明「fork from arkui-x」，采用 GN/Ninja 构建，首次构建要执行 `build/prebuilts_download.sh` 联网下载依赖；架构文档列出的图形引擎适配器包括 Skia、Impeller、DDGR，并包含 JS 执行引擎与系统能力库。`CJFrontend` 的构建说明要求在 `third_party` 下准备 Android NDK 27.2.12479018、Android/iOS 的仓颉工具链，以及预编译的 Engine 产物 `libkeels_android.so` / `libkeels_ios`。CJMP 的 Docs 仓库还专列「第三方开源软件及许可说明」（3rd-Party-License）。因此无论从引擎、预编译产物还是许可声明看，CJMP 都不符合零第三方依赖。

## 横向对照

| 项目 | 是否零第三方 | 关键依据 | 主要外部依赖 |
|---|---|---|---|
| CJGUI | 是（OS 框架 + 标准库口径） | `cjpm.toml` 仅项目内路径依赖；`native` 为自有源码；NOTICE 无第三方 | AppKit / Metal 等系统框架；Xcode CLT、Python（构建期） |
| 仓翠 CUI | 否 | `sdl = { git = ".../CangjieSDL.git" }` | CangjieSDL、SDL3、SDL3_ttf、SDL3_image |
| 仓绘 CangHui | 否 | `sdl = { path = "./sdl" }`，`.sdl3` 内置 DLL，NOTICE 列 SDL3/SDL3_ttf | SDL3、SDL3_ttf（vendored）、CangjieSDL 绑定 |
| CJMP | 否 | C++ Engine fork 自 arkui-x；预编译下载；Skia/Impeller/DDGR；3rd-Party-License | 引擎及其预编译依赖、图形后端、平台 SDK 等 |

## 结论

若目标是「运行时只依赖操作系统框架与仓颉标准库」，四者中只有 **CJGUI** 可以称为零第三方依赖，且这个结论成立的前提是把 AppKit/Metal 等系统框架和 Xcode/Python 等构建工具排除在「第三方」之外。**仓翠、仓绘、CJMP 都不满足**：仓翠依赖 Git 引入的 CangjieSDL 与 SDL3 系列；仓绘把 SDL3/SDL3_ttf 绑定和 DLL 直接放进仓库，依赖并未消失；CJMP 是带 C++ 引擎与多图形后端预编译依赖的完整跨平台方案。对于设计稿中的零三方硬约束，这三者只能作为设计/API 形态参考，不能作为运行库复用；CJGUI 的架构与实现方式可作为同口径的直接参照。

## 局限与待核实

- 仓绘在 GitCode 与 GitHub 存在版本差异（GitCode 显示 `cui` 0.9.2，GitHub 显示 `chui` 0.18.0），本报告对仓绘依赖的判断以两端一致的 `sdl` 本地路径及 `sdl/.sdl3` 的 SDL3/SDL3_ttf 为据；更细的组件差异需拉取具体发布版本再核对。
- CJMP 生态仓库较多，本报告核查了 Engine、CJFrontend 与 Docs 的公开说明，未逐一审计全部子仓库的第三方清单；如需精确到许可证清单，应进一步读取 CJMP Docs 的 3rd-Party-License 全文与 Engine 的预编译依赖清单。
- 微信公众号检索限定最近 30 天时未找到相关文章，故未采用公众号来源。

## References

1. [CJGUI 官方仓库 README](https://github.com/aiulms/cjgui)
2. [CJGUI runtime/cjgui/cjpm.toml](https://raw.githubusercontent.com/aiulms/cjgui/main/runtime/cjgui/cjpm.toml)
3. [CJGUI shared_operation_core/cjpm.toml](https://raw.githubusercontent.com/aiulms/cjgui/main/runtime/cjgui/shared_operation_core/cjpm.toml)
4. [CJGUI NOTICE](https://raw.githubusercontent.com/aiulms/cjgui/main/NOTICE)
5. [CJGUI 开发者文章：安卓也跑通了（含零第三方依赖层次说明）](https://cloud.tencent.com/developer/article/2814558)
6. [仓翠 CUI（CangjieGUI）官方仓库](https://github.com/SunriseSummer/CangjieGUI)
7. [CangjieGUI cjpm.toml](https://raw.githubusercontent.com/SunriseSummer/CangjieGUI/main/cjpm.toml)
8. [CangjieSDL 官方仓库](https://github.com/SunriseSummer/CangjieSDL)
9. [CangjieSDL cjpm.toml](https://raw.githubusercontent.com/SunriseSummer/CangjieSDL/main/cjpm.toml)
10. [仓绘 CangHui（Celading/CangHui README）](https://github.com/Celading/CangHui)
11. [仓绘 CangHui cjpm.toml](https://raw.githubusercontent.com/Celading/CangHui/main/cjpm.toml)
12. [仓绘 sdl/cjpm.toml](https://raw.githubusercontent.com/Celading/CangHui/main/sdl/cjpm.toml)
13. [仓绘 sdl/NOTICE](https://raw.githubusercontent.com/Celading/CangHui/main/sdl/NOTICE)
14. [仓绘 CangHui（GitCode CjKu/CangHui）](https://gitcode.com/CjKu/CangHui)
15. [CJMP Engine 仓库](https://gitcode.com/CJMP/Engine)
16. [CJMP CJFrontend 仓库](https://gitcode.com/CJMP/CJFrontend)
17. [CJMP 组织与仓库总览](https://gitcode.com/CJMP)
18. [CJMP Docs 仓库](https://gitcode.com/CJMP/Docs)
