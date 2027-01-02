# fountain::f_app API 参考

> 本文档基于 `f_app` 模块当前源码整理：版本以 `f_app/cjpm.toml` 为准（当前 `1.3.7`，与 `f_verdef/src/FountainVersion.cj` 同步），输出类型 `dynamic`。
> 依赖包：`f_base`、`f_concurrent`、`f_data`、`f_log`、`f_random`、`f_verdef`，以及 `std.env` / `std.fs` / `std.process` / `std.regex` / `std.random` / `stdx.net.http` / `stdx.net.tls`（`pub` 查询制品仓库与随机串使用）。
> 全部类型都在唯一包 `fountain::f_app` 下（没有 `f_app.SubCommand` 这样的子包）。

## 目录

1. [快速开始](#1-快速开始)
2. [`App`：应用启动器](#2-app应用启动器)
3. [内置子命令参考](#3-内置子命令参考)
4. [自定义子命令](#4-自定义子命令)
5. [应用初始化](#5-应用初始化)
6. [`pub`：批量发布模块](#6-pub批量发布模块)
7. [其它公开类型](#7-其它公开类型)
8. [内部实现](#8-内部实现)

---

## 1. 快速开始

```cangjie
import fountain::f_app.*

main(args: Array<String>): Int64 {
    App(args, dynamic: true).boot()
}
```

`fboot` 自身的入口（`fboot/src/main.cj`）就是这么写的。

## 2. `App`：应用启动器

```cangjie
public struct App {
    public App(
        private let args: Array<String>,                 // 命令行实参，args[0] 是子命令名
        private let appHomeIsWorkingPath!: Bool = true,  // 当前源码中尚未参与任何逻辑
        private let dynamic!: Bool = true,               // 是否扫描目录并加载其中的动态库（见第 4 节）
        private let name!: String = ''                   // 覆盖启动横幅与应用名
    ) {}

    public func boot(): Int64                            // 按 args[0] 分发
    public static func start(args: Array<String>): Int64 // 等价于 App(['run', ...args]).boot()
}
```

分发规则：先匹配内置子命令（`run` / `shutdown` / `restart` / `module` / `workspace` / `cleanUpdate` / `build` / `test` / `count` / `version` / `help`），未匹配则交给 `SubCommandMediator.exec(args[0], args[1..])`（见第 4 节）。

**只有 `run` / `restart` / `test` 与「未命中任何命令」这条路径才会走 `load()`**（扫描并加载动态库 →
`InitializerCollection.initialize()` → 注册退出回调）；`shutdown` / `version` / `help` / `count` / `build` 等
既不扫描也不初始化。`InitializerCollection.initialize()` 是一次性的（结束时会把自己置空）。

```cangjie
// 使用自己的 main 函数启动应用（会自动补上 run 子命令）
main(args: Array<String>): Int64 {
    App.start(args)
}
```

`App.start(args)` 传入的实参形如 `--dylibPattern='<dylib_name_regex_to_load>'`（即以 `run` 子命令的口径给出）。

应用名与横幅：

* 应用名取 `name` 参数；未指定时按加载路径（`confirmTargetPath(args)` 的结果）推断——路径以 `/target/release` 结尾取项目目录名、以 `/release` 结尾取上一级目录名、否则取路径自身的目录名。
* `run` 启动时打印 `AppVersion.banner` + `'<应用名>(<版本>) started by <fountain 版本> in <耗时>'`；若项目根存在非空的 `banner.txt`，`f_version` 模块的保护宏 `@ExtractAppVersion` 会在编译期把它作为 `AppVersion` 的横幅（见 3.6）。

## 3. 内置子命令参考

| 子命令 | 形式 | 行为 |
| --- | --- | --- |
| `run` | `fboot run [PATH] --dylibPattern=<正则>` | 加载 `PATH`（缺省当前目录）下匹配的动态库 → 初始化全部 `Initializer` → 打印启动横幅 → 各 `start()` 在新线程中 `spawn` → **永久阻塞**（`while(true){ sleep(Duration.Max) }`），所以该命令不会返回 |
| `shutdown` | `fboot shutdown <PID>` | `findProcess(pid).terminate()` 并轮询等待进程退出；被终止进程的 `atExit` 回调（各模块注册的收尾逻辑）随进程退出执行 |
| `restart` | `fboot restart <PID> [PATH] --dylibPattern=<正则>` | 先 `shutdown` 再 `run` |
| `module` | `fboot module [name]` | 在 `name` 目录（缺省当前目录）执行 `cjpm init --type=dynamic`；若目标目录是当前目录或当前目录的一层子目录，会把模块名加入**上一层目录**的 `cjpm.toml` `members`（该 `cjpm.toml` 必须已存在）；随后写入 `src/<模块名>.cj`（内容 `package <模块名>`） |
| `workspace` | `fboot workspace [dir]` | 在 `dir`（缺省当前目录）执行 `cjpm init --workspace`，并重写其 `cjpm.toml`：`[workspace] version = "1.0.0"`（固定值）、`f_base` / `f_verdef` 依赖分别取它们在仓颉中心仓的**最新已发布版本**（查 `getPackageMetadata` 的 `data.version`；中心仓查不到——模块无制品 `code 600009` 或网络失败重试 3 次后——打印 warning 并回退到当前 fboot 自身版本）、把空的 `compile-option` 换成 `--dy-std -Woff all --experimental --enable-local-mode --mock=off`，并补齐各平台 target 与 `path-option` 配置 |
| `cleanUpdate` | `fboot cleanUpdate [PATH]` | 打印命令后依次执行 `cjpm clean --target-dir=<...>`、删除 `cjpm.lock`、`cjpm update` |
| `build` | `fboot build [PATH] [args...]` | 见 3.6 |
| `test` | `fboot test [PATH] [args...] --dylibPattern=<正则>` | 用 `PATH/test/cjpm.toml` 覆盖 `PATH/cjpm.toml`，先 `build` 再用 `run` 启动；缺少 `--dylibPattern` 时抛 `BootException("arg --dylibPattern='...' in command line is required")` |
| `unittest` | `fboot unittest` | 对工作目录下每个模块逐个执行 `cjpm test`：若存在 `.modules`，按 `[include]`（剔除 `[exclude]`）选择；无 `[include]` 时取全部模块排除 `[exclude]`；都未指定或没有 `.modules` 时执行全部模块。模块按名称升序执行；某模块失败后继续执行其余模块，最终返回首个非 0 退出码 |
| `count` | `fboot count [PATH] [--ext=cj] [--ignoreBrackets] [--ignoreComments] [--ignoreTests] [--ignoreDemos]` | 按模块统计：模块根是含 `[package]` 的 `cjpm.toml` 所在目录（workspace 清单不计为模块；嵌套模块单独统计，不重复计入父模块）；每个模块统计 packages（模块 `src` 及其子目录）、files、lines（默认按 `--ext=cj`，可忽略纯括号行、注释、测试/demo），按 lines 升序输出（同数按模块名升序），最后输出所有模块的 packages/files/lines 总和、模块数与耗时；遍历时跳过路径含 `/.worktrees/` 或 `/.autocode/` 的目录；给定路径下没有模块时，把该路径本身当作单个模块统计 |
| `version` | `fboot version [x.y.z] [msg] [tag [tagmsg]]` | 见 3.7（用于管理 fountain 自身） |
| `help` | `fboot help` | 打印帮助文本（内置命令的说明文本硬编码在 `HelpCommand.cj`，与本节略有出入：不含 `test`，`module` 一条写的是"当前目录"而实际改的是上一层目录；已含 `unittest`） |
| `pub` | `fboot pub <x.y.z> [--skip-lint] [--skip-test]` | 由 `PublishCommand` 注册的子命令，见第 6 节 |
| `randhex` | `fboot randhex <n>` | 由 `RandHexCommand` 注册：打印 `n` 位随机小写 16 进制串（`RandomString().randomLowerHex(n)`） |

### 3.6 `build` 细节

* `[PATH]` 必须是 `build` 后的第一个参数且只能是路径本身；缺省为当前目录。
* 其余参数分两类：`--key=value` 形式会被转成传给 `cjpm build` 子进程的**环境变量**（与当前进程环境合并后传入），其它参数原样作为 `cjpm build` 的命令行参数。
* 构建过程不再生成临时版本模块、不改写 `cjpm.toml`、不执行 `cjpm init`，也不注册临时目录清理：应用依赖的 `fountain::f_version` 模块在编译期由保护宏 `@ExtractAppVersion` 读取项目根 `cjpm.toml` 的 `name`/`version` 与 `banner.txt`，展开为 `AppVersion.set(...)` 初始化调用（见 `f_version` 模块 README）。
* 最终执行的是 `cjpm build --target-dir=<targetDir> <其它参数>`（`targetDir` 由 `PATH` 与工作目录推导）。

### 3.7 `version` 细节

仅用于管理 fountain 自身（要求可免密操作 git）：

* `fboot version`：打印 `FountainVersion`（`f_verdef` 模块）。
* `fboot version x.y.z [msg] [tag [tagmsg]]`：`git pull` → 递归改写工作目录下所有 `cjpm.toml` 的 `version` 为 `x.y.z`，同时把 `cjc-version` 更新为 `cjc -v` 报出的版本 → 若工作目录属于 `fountain` / `fboot` 项目，替换 `f_verdef/src/FountainVersion.cj` 中的 `fountain(x.y.z)` 与 `release-x.y.z` → `git add .` → `git commit`（`msg` 缺省时为 `Some codes were changed, version: x.y.z`）→ 只要出现 `tag` 参数就执行 `git tag -a release-x.y.z -m <提交信息>`（额外的 `tagmsg` 只会被拼成附加行，用户给的 `tagmsg` 实际未被直接使用）→ `git push` 与 `git push origin release-x.y.z`。
* 版本号必须是三段数字（正则 `^\d+\.\d+\.\d+$`），不匹配时只打印提示，不执行任何操作。

## 4. 自定义子命令

```cangjie
package fountain::f_app

public interface SubCommand {
    /**
     * 子命令名，即 fboot <subcommand>
     */
    prop command: String
    /**
     * 执行；args 是去掉子命令名之后的命令行实参
     */
    func exec(args: Array<String>): Int64
}

public struct SubCommandMediator {
    /**
     * 注册子命令（建议在实现类型的 static init() 中调用）
     */
    public static func register(command: SubCommand): Unit
    public static func exec(command: String, args: Array<String>): Int64
}
```

`SubCommandMediator.exec` 的执行链路：

1. 命中已注册命令 → 直接执行；
2. 未命中 → 调用 `load(args, true)`：扫描目录、加载匹配的动态库（匹配规则见第 8 节），动态库的 `static init` 会完成 `SubCommandMediator.register`，然后**重试**一次；
3. 仍未命中 → 抛 `BootException`，消息中列出内置命令与已注册的命令名。

### 参考实现

把子命令编译成动态链接库，把库放到某个目录，然后在该目录执行：

```
fboot <子命令名> [PATH] --dylibPattern='<dylib_name_regex_to_load>'
```

```cangjie
package org::module.pkg

import fountain::f_app.{SubCommand, SubCommandMediator}

public struct NewSubCommand <: SubCommand {
    static init() {
        SubCommandMediator.register(NewSubCommand())
    }
    public prop command: String {
        get() {
            'newcmd'
        }
    }
    public func exec(args: Array<String>): Int64 {
        // do something
        0
    }
}
```

`dynamic` 为 `false`（`App(..., dynamic: false)`）时不进行动态库扫描，此时只有内置命令与随进程静态链接进来的子命令可用。

## 5. 应用初始化

```cangjie
/**
 * 应用初始化API。应用代码通常不需要实现本接口。
 */
public interface Initializer {
    /**
     * 待初始化的功能名称
     * 有些功能只能显式地调用函数完成初始化，fountain::f_bean fountain::f_mvc fountain::f_orm fountain::f_ticktock都是这类
     */
    prop name: String
    /**
     * 依赖项，必须在这些功能初始化后才能初始化当前功能
     */
    prop dependencies: Array<String> {
        get() {
            []
        }
    }
    /**
     * 调用本函数实现完成初始化
     */
    func initialize(): Unit
    /**
     * 返回启动函数，调用返回的函数是否阻塞取决于具体实现，比如调用mvc的启动函数会启动http服务并一直阻塞。
     * 因此不同模块或功能的启动函数不应有依赖关系，否则如果有两个start实现是阻塞的，就无法顺利完成初始化了。
     */
    func start(): Unit {}
}
```

```cangjie
public struct InitializerCollection {
    /**
     * 注册模块的初始化函数。通常应用APP不需要调用它。
     */
    public static func register(initializer: Initializer): Unit
    /**
     * 执行全部 Initializer 的 initialize()，返回实例提供器；调用 provider() 可取得实例。
     * 由 App 在加载阶段调用；需要自定义扩展的宿主也可以直接调用后做模式匹配。
     */
    public static func initialize(): ArrayList<() -> Initializer>
}
```

行为说明：

* `register` 线程安全（内部 `Mutex`）；登记时会记录 `dependencies` 的“被依赖”关系。
* 初始化顺序：只要某个 `Initializer` 的 `dependencies` 里**还存在未完成初始化的模块**，就把它放回队列等待，因此依赖链会自动拓扑排序；`initialize()` 完成后返回各实例的提供器。
* `App.run()` 对每个提供器调用 `provider()` 取得实例，再 `spawn` 其 `start()`；主线程随后进入永久阻塞。`start()` 是否阻塞由各模块自行决定。
* 需要自定义扩展的宿主（如 fdbm）可以自行调用 `initialize()`，遍历返回的 `ArrayList<() -> Initializer>`，用模式匹配收集需要的接口实现；fdbm 不调用 `start()`。
* 其它模块的惯用做法：定义 `<模块名>Initializer <: Initializer`，在 `static init()` 中调用 `InitializerCollection.register(...)`（例如 `f_bean` 的 `BeanInitializer`、`f_mvc` 的 `MVCInitializer`、`f_orm` 的 `ORMInitializer`）。动态库在 `run` 阶段被加载时，这些 `static init()` 会自动执行完成注册，应用代码通常无需手工调用。
* `f_verdef` 模块的 `AppVersion`（由 `f_version` 模块的 `@ExtractAppVersion` 保护宏在其包初始化时调用 `AppVersion.set` 写入）提供启动横幅与应用版本，属于同一套“加载即生效”的机制。

## 6. `pub`：批量发布模块

```
fboot pub <x.y.z> [--skip-test] [--skip-lint]
```

* 由 `PublishCommand` 实现（`f_app` 自身的 `SubCommand`，因为 `fboot` 依赖 `f_app`，执行它不需要额外加载动态库）。
* 第一个位置必须是版本号且形如 `x.y.z`，否则抛异常；紧随其后的参数若以 `--` 开头（如 `--skip-test`、`--skip-lint`），会原样作为 `cjpm bundle` 的参数（即执行 `cjpm bundle --skip-test --skip-lint`），否则只执行 `cjpm bundle`。
* 一次连续发布多个模块时，可在项目根目录放 `.modules` 文件选择范围：

```
[include]
# 后面一个模块名一行，
# 如果当前目录也是一个要发布的模块，用.指代
# 开头的行是注释

[exclude]
# 这是忽略的模块，会从 include 中剔除

[detention]
# 这里的模块不发布，只是临时保留，未开发完成的模块名可放在此处，以免将来开发完成了忘记添加到include或exclude
```

* `[include]` 与 `[exclude]` 同时存在时 exclude 优先（从 include 中剔除）；也可以两者都不写（发布遍历到的全部模块）。空行与 `#` 开头的行会被忽略；没有 `.modules` 文件时等同于两者都不写。`.modules` 的解析与模块选择逻辑由 `PublishCommand` 与 `UnitTestCommand` 共用（`f_app/src/ModuleSelection.cj`）。
* 校验：`[include]` 中的模块必须存在于工作目录的模块树中；若待发布模块依赖了同项目内**未包含在发布范围内**的模块，会抛异常提示；模块自依赖也会抛异常。
* 发布顺序：按模块间依赖自动排序——只要还有“同项目内、且尚未发布完成”的被依赖模块，就把当前模块放回队列等待。
* 增量发布规划（`planPublish`）：候选集（`.modules` 选出的 `includes`）入队后逐个判定（判定过的模块记入集合，队列里再次出现即忽略）：
  * 先查中心仓该模块的最新已发布版本（`getPackageMetadata?group=<org>&moduleName=<模块>`，不带 `version`；`600009` 表示中心仓尚无该模块）：
    * 中心仓没有该模块 → 打包发布；
    * 中心仓已有 → 以该模块在中心仓的最新已发布版本号为基准（**不是**全局上一个 release tag；未变更被跳过的模块在中心仓可能仍停留在更早的版本），定位对应 `release-<版本>`（或 `.alpha` / `.beta`）tag，以 `git diff` 判断自该版本到当前工作区是否有实质变更（只改 `cjpm.toml` 的 `version` / `cjc-version`、`FountainVersion.cj` 的 `Version` 常量不算变更）：未变更就跳过，有变更才打包发布；
  * 级联发布：发布某模块时，依赖它的模块必须以同一发布版本重新发布（即使它们未变更也强制发布，并继续级联到它们的依赖方；例如 c 依赖 b、b 依赖 a，b 有变更时 c 也随当前发布版本发布，a 未变更则跳过）；
  * 依赖版本改写：发布某模块时，其 `cjpm.toml` 中同项目模块依赖的版本号取该依赖模块的**最新已发布版本**——本次发布的依赖写当前发布版本，本次跳过的依赖写它在中心仓的最新已发布版本（未变更的依赖本次不会产生新版本，不能写成当前发布版本）；
  * 找不到对应 tag、git 不可用或不在 git 仓库时，保守地视为「有变更」按原流程全部发布；
  * 被跳过的模块不执行任何 `cjpm` 命令，直接移出待发布队列（依赖方也不必再等它）。
* 每个模块的发布步骤：
  1. `checkPublished(..., once: true)` 先探测制品仓库是否已存在该版本，存在则跳过实际发布（`https://pkg.cangjie-lang.cn/v1/artifact/getPackageMetadata?...`）；
     注意探测失败（响应解析异常、body 为空）会被**吞掉并返回「未发布」**、按退避无限重试；`once=true` 也不会因失败而返回 false；
  2. 改写其 `cjpm.toml` 的 `version` 为发布版本、把同项目的 `path` / `git` 依赖改写成该依赖模块的最新已发布版本（本次发布的依赖写成发布版本，跳过的依赖写成其中心仓最新版本），
     然后才把当前内容备份为 `cjpm.toml.bak`（发布结束在 `finally` 中还原 ⇒ **还原回来的 `version` 仍是发布版本**）；
  3. `cjpm clean` → 删除 `cjpm.lock` → `cjpm bundle ...` → `cjpm publish`；
  4. 若该模块被其它模块依赖，则以斐波那契退避轮询仓库，直到该版本可被安装，
     再由 `checkPublished` 内部执行 `cjpm install <organization>::<module>-<version>`；
  5. 各步骤的成败靠抓子进程 stdout 的固定行（如 `cjpm clean success`）判断，**不看退出码**；任一步失败会打印堆栈并重试整段流程。
* 子进程的 stdout 与 stderr 各由一个 `spawn` 任务**并发读取**（任一条管道写满都不会憋住对方），成功行只在 stdout 里找；stderr 出现 `Error: ... '<路径>/cjpm.toml' does not exist`（制品仓库缓存中的模块源码缺 `cjpm.toml`）时，直接取该行第一个单引号之后、`cjpm.toml` 之前的路径（即缺文件的那个模块目录）递归删除，删除成功后重跑同一条 `cjpm` 命令——不再按模块名拼 `<仓库缓存>/repository/source/<模块>`，也不再读 `~/.cjpm/cangjie-repo.toml` 的 `[repository.cache].path`。
* 结束时打印 `publish completed in <耗时>`。

## 7. 其它公开类型

| 类型 | 说明 |
| --- | --- |
| `BootException <: Exception` | `init(message: String)`；用于子命令未知、`test` 缺少 `--dylibPattern` 等场景 |
| `ModuleInfo` | `pub` 的模块元信息：`public var dependenced: Int64`（被依赖次数）、`public var organization: String = 'default'`、`public let dependencing = ArrayList<String>()`（依赖的模块列表） |
| `PublishCommand <: SubCommand` | `pub` 子命令实现，`command = 'pub'`，由 `static init()` 注册 |
| `UnitTestCommand <: SubCommand` | `unittest` 子命令实现，`command = 'unittest'`，由 `static init()` 注册；按 `.modules` 选择模块并逐个执行 `cjpm test` |
| `RandHexCommand <: SubCommand` | `randhex` 子命令实现，`command = 'randhex'`，由 `static init()` 注册 |

## 8. 内部实现

以下符号为包内可见（internal），列在这里便于排查问题：

| 符号 | 说明 |
| --- | --- |
| `internal func load(args: Array<String>, dynamic: Bool): (Path, ArrayList<() -> Initializer>)` | 确定目标路径（`confirmTargetPath`）→ 按平台选扩展名（Windows `.dll` / macOS `.dylib` / 其它 `.so`；库搜索路径变量并未实际设置）→ `dynamic` 为真时递归扫描并 `PackageInfo.load` 文件名匹配 `^lib.*(<--dylibPattern 的值>).*$` 的库 → 调用 `InitializerCollection.initialize()` → 注册 `ExitCallbacks.toExitGracefully()`。注意 `--dylibPattern` 的提取（`extractPattern`）是「取首个非 `--dylibPattern=` 参数的下一个下标」再切片 ⇒ 只有「正则紧跟第一个位置参数」这种写法可用，缺省 `PATH` 或不带位置参数时会下标越界 |
| `internal func confirmTargetPath(args: Array<String>): Path` | 传入的 `args` 已去掉子命令名，`args[0]` 不以 `-` 开头时视为路径（不存在则创建），否则用当前工作目录；返回规范化后的绝对路径 |
| `internal let log` | `LoggerFactory.getLogger<App>()` |
| `internal func parseModulesSelection / resolveModulesSelection / allModules` | `.modules` 解析（include/exclude/detention、`.` 映射、缺失文件返回空选择）、include 存在校验与模块选择、工作目录顶层模块发现（含 `cjpm.toml` 的目录；跳过隐藏目录），由 `PublishCommand` 与 `UnitTestCommand` 共用 |
| `internal func planPublish / findReleaseTag / isVersionOnlyLine / isVersionOnlyDiff / modulesOfChangedFiles / resolveDependencyVersions / dependencyTargetVersion / gitOutput / gitTags / gitChangedModules`（`f_app/src/PublishPlan.cj`） | 增量发布规划：候选队列判定（中心仓缺失/有变更才发布，依赖方强制随当前版本级联发布）、按版本号定位 release tag、仅版本号改动的 diff 识别、git 变更文件到模块名的映射、依赖版本号解析（发布模块→当前发布版本，跳过模块→中心仓最新已发布版本）与 git 子进程查询 |

> 本文档未覆盖的行为以 `f_app/src/**/*.cj` 为准（原 `f_app/doc/*.md` 的按主题摘录已删除，本 README 是唯一出处）。

---

## 其他公开 API

以下声明未在上文展开，按「模块级 / 类型」分组列出（`extend` 里的成员归到被扩展的类型）；完整语义见 `src/` 下对应文件。

- 模块级：`BuildCommand`（class）、`CleanUpdateCommand`（class）、`CountCommand`（class）、`HelpCommand`（class）、`ModuleCommand`（class）、`RestartCommand`（class）、`RunCommand`（class）、`ShutdownCommand`（class）、`TestCommand`（class）、`VersionCommand`（class）、`WorkspaceCommand`（class）
