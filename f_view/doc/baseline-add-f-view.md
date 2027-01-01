# add-f-view 骨架基线记录

## 工具链

- WSL Ubuntu-24.04：`source /mnt/d/docs/work/cangjie/cangjie.sh`，`cjc` = `1.3.0-alpha.20261231001009 (cjnative)`，`cjpm` = `1.3.0-alpha.17`。
- Windows：cjcj 0.0.9 工具链（`D:\docs\work\cangjie\cjcj-0.0.9\windows-x64\cangjie`）与 `cjcj-stdx-0.0.9-windows-x64`，`cjc` = `0.0.9 (cjcj)` / `x86_64-w64-mingw32`，`cjpm` = `1.3.0-alpha.08`（补齐 MSYS2 UCRT `libwinpthread-1.dll` 后可运行）。

## 失败记录（设计调整依据）

- 原计划用 cjpm 实验性 `[[feature]]` + `[[source-set]]` + `common`/`specific`。在 `organization = "fountain"` 下：
  - 自定义 feature 声明被要求以 `user.fountain::f_view.` 开头，但 feature qname 不允许 `::`，无法声明。
  - 去掉 `[[feature]]` 后，common 源集 `cjpm build` 失败：`--common-part-cjo` 指向不存在的 `.../common/nonproduct/fountain::f_view.cjo`，实际生成 `f_view@fountain.cjo`（cjpm `build_parallel.cj` 对 cjo 未使用 `swapOrgName`）。
- 最小复现与说明：`D:\docs\work\cangjie\study\cjpm-source-set-org-repro\README.md`。
- 决策：保留 `fountain::f_view` 与 `organization = "fountain"`，改用普通单包 + 条件编译 `@When[...]`；watchOS 用自定义条件 `fview_watchos`（`src/cfg.toml` 默认 `"0"`，watchOS 用 `--cfg "fview_watchos = 1"`）。

## 骨架验证结果

- WSL Linux：`f_view` `cjpm build` 退出码 0；`cjpm test` 退出码 0（`FactoryTest.createDriverFromFactory` PASSED，TOTAL 1 / PASSED 1）。
- Windows（cjcj 0.0.9）：`f_view` `cjpm build` 退出码 0；`cjpm test` 退出码 0（`FactoryTest.createDriverFromFactory` PASSED，TOTAL 1 / PASSED 1）。
- 既有 `cangjie-win-bin` SDK 链接 `-lgdi32` 失败（缺 `libgdi32.a`），故 Windows 改用 cjcj 0.0.9 的完整 mingw 库。
