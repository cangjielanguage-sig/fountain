# 研究计划：CJMP / CJGUI / 仓翠 / 仓绘是否零第三方依赖

- 日期：2026-12-23
- 研究类型：事实核查型（straightforward，多对象横向核对）
- 核心问题：四个仓颉 GUI 项目是否满足「零第三方依赖」——即运行时只依赖操作系统自带库/框架、仓颉标准库与项目自有模块。

## 信息检索策略

1. 一手来源优先：逐个读取官方仓库的 `cjpm.toml`、`cjpm.lock`、`ffi.c` 配置、`NOTICE`、README 与构建说明。
   - CJGUI：`aiulms/cjgui` 的 `runtime/cjgui/cjpm.toml`、`shared_operation_core/cjpm.toml`、`native/` 目录与 `NOTICE`。
   - 仓翠 CUI：`SunriseSummer/CangjieGUI` 的 `cjpm.toml`，以及其依赖 `SunriseSummer/CangjieSDL` 的 `cjpm.toml` 与 README。
   - 仓绘 CangHui：`CjKu/CangHui`（GitCode）与 `Celading/CangHui`（GitHub）的 `cjpm.toml`、`sdl/cjpm.toml`、`sdl/.sdl3/`、`sdl/NOTICE`、README。
   - CJMP：`CJMP/Engine`、`CJMP/CJFrontend`、`CJMP/Docs` 的 README 与构建说明，核查引擎来源、预编译依赖、图形后端与第三方许可声明。

2. 二手来源交叉验证：腾讯云开发者社区关于 CJGUI 的拆解文章，用于核对「零第三方依赖指哪一层」以及 `cjgui3d` 的依赖声明。

3. 微信公众号文章检索：使用 `wechat-article-search` 技能（搜狗微信搜索），以「CJGUI 仓颉 框架」「仓绘 CangHui 仓颉」为关键词，限定最近 30 天检索，未返回结果；因此本报告以官方仓库与开发者文档为准。

## 判定口径

- 第三方依赖 = 操作系统/平台官方框架与仓颉标准库之外，随项目引入或运行时必须存在的库、二进制或源码（包括以本地路径 vendored 的第三方代码）。
- 系统框架（AppKit / Metal / Win32 / X11 等）与官方 SDK 不计为第三方，但单独注明。
- 构建期工具（Xcode Command Line Tools、Python、NDK、Ninja）单独说明，不与运行时依赖混淆。

## 输出

逐项目给出「是/否 + 关键证据 + 边界说明」，并汇总为横向对照表，最后给出对零三方选型的含义。
