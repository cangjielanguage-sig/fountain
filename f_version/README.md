# f_version

## 使用

只需要在应用项目添加本模块的依赖，即可自动从项目 workspace 的 `cjpm.toml` 提取应用版本和名称，并把它们注册到工具库。

## STDX依赖

配置环境变量：`export CANGJIE_STDX_DYNAMIC_PATH=/path/to/dynamic_stdx`

本模块是应用版本信息的编译期注入模块，依赖 `f_verdef`。应用项目的根 `cjpm.toml` 依赖 `fountain::f_version` 后，本模块在编译期通过 `@ExtractAppVersion` 保护宏读取当前项目根目录的 `cjpm.toml` 与 `banner.txt`，展开为顶层初始化闭包并在模块加载时调用 `f_verdef.AppVersion.set(banner, name, version)`。

## 编译期提取

* 名称与版本：读取项目根 `cjpm.toml` 的 `name` 与 `version`（同时兼容 `[package]` 与 `[workspace]` 根配置；忽略注释、空行与 `cjc-version` 等前缀相近的键）。
* 名称缺省：`name` 缺失或为空串时回退为项目目录名；`version` 缺失时为空串。`cjpm.toml` 缺失、不可读或格式不完整时不抛异常，编译继续。
* 启动 banner：项目根存在、可读且非空白（`trimAscii()` 非空）的 `banner.txt` 按原文使用；否则使用内置默认 ASCII banner。

## 保护宏

```cj
protected macro package fountain::f_version.ProtectedMacros

public macro ExtractAppVersion(_: Tokens): Tokens
```

宏在编译期读取项目信息并构造多行原始字符串（`MULTILINE_RAW_STRING`）Token，展开结果为：

```cj
private let _ = {=>
    AppVersion.set(banner, name, version)
}()
```

运行期不再读取任何文件；`banner.txt` 按原文嵌入，引号、反斜杠、换行、制表符、空字符、`$` 以及 `'#` 序列都由 `std.ast` 的原始字符串渲染自动选取足够的 `#` 定界符保持逐字符一致。

## 根包

```cj
package fountain::f_version

import fountain::f_verdef.AppVersion
import fountain::f_version.ProtectedMacros.*

@ExtractAppVersion()
```

根包不提供其他公开运行期 API；`AppVersion`、`FountainVersion` 与 `AppStarts` 仍在 `f_verdef` 模块。应用项目（含 `fboot workspace` 生成的项目与仓库示例应用）需要依赖 `fountain::f_version`，以触发上述初始化；模块的 `cjpm.toml` 使用 `--dy-std --debug-macro` 编译。

## 不使用临时模块

本模块方案不在构建时创建 `<应用名>_stAtIc__` 模块，不改写项目 `cjpm.toml`，不调用 `cjpm init`，也不需要在 `atExit` 中清理临时目录。
