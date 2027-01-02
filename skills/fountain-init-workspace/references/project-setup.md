# workspace / 模块 / 依赖：产物样例与校验

本文所有样例来自 `fboot workspace`、`fboot module` 的实际行为（实现见 `f_app/src/App.cj` 的
`appendToml` / `initWorkspace` / `initModule` / `addModule`）。如果实际产物与本文件不一致，以仓库代码与现场产物为准。

## 1. `fboot workspace <name>` 之后的 cjpm.toml

> 本节与第 2 节的产物样例只用于**校验 fboot 的结果**，不要照着手工造：workspace 与模块一律用
> `fboot workspace` / `fboot module` 创建（依赖注入、`[target]` 段补齐、`members` 追加都只有 fboot 会做，
> 见 SKILL.md 工作流 B / C）。

fboot 先执行 `cjpm init --workspace`，再对生成的 cjpm.toml 做四次替换并追加 `[profile.build]` 与 `[target]`。
**然后由 `scripts/sync_workspace_deps.py` 把 `f_base` / `f_verdef` 的版本改为中心仓最新已发布版本**
（fboot 写进去的是它自身携带的版本号 `${FVersion}`，只是占位值，不代表中心仓已有制品）。
等价产物形态（依赖版本为改后的中心仓最新已发布版本，如 `1.3.2035`）：

```toml
[package]
  cjc-version = "1.3.0"
  name = "demo"
  description = "..."
  version = "1.0.0"
  ...

[dependencies]
  "fountain::f_base" = "1.3.2035"
  "fountain::f_verdef" = "1.3.2035"

[workspace]
  version = "1.0.0"
  members = []
  compile-option = "--dy-std -Woff all --experimental --enable-local-mode --mock=off"
  override-compile-option = "--dy-std -Woff all --experimental --enable-local-mode --mock=off"

[profile.build]
  incremental = true

[target]
[target.x86_64-unknown-linux-gnu]
  compile-option = "--dy-std -Woff all -ldl"
  override-compile-option = "--dy-std -Woff all -ldl"
[target.x86_64-unknown-linux-gnu.bin-dependencies]
  path-option = ["${CANGJIE_STDX_DYNAMIC_PATH}", "${CANGJIE_STDX_PATH}"]
# …其余平台（aarch64-linux / x86_64-w64-mingw32 / darwin / ohos）同构
```

要点：

- `[workspace] version = "1.0.0"` 是 fboot 写死的固定值，与依赖版本无关。
- `f_base` / `f_verdef` 的版本**取中心仓最新已发布版本**（由 `scripts/sync_workspace_deps.py` 分别查询后写入，两模块各自取最新，不必相同）；fboot 最初写入的只是它自身版本号，**不要当作依赖版本**。
- 若某模块在中心仓尚无制品（`code 600009`，如新模块刚改名未发布），脚本返回 `2` 并保留 fboot 写入的值：告知用户，等发布后重跑脚本，或按本节第 3 部分改 path 依赖。
- `[target]` 的 `path-option` 引用 `${CANGJIE_STDX_DYNAMIC_PATH}` 与 `${CANGJIE_STDX_PATH}`，所以编译前这两个变量必须已设置。
- 若目标目录已有非空内容，`fboot workspace` 无参形式不可用（`cjpm init --workspace` 只对空目录干净），改用 `fboot workspace <name>` 建子目录。

校验命令：

```bash
grep -n "fountain::f_base" cjpm.toml          # 依赖已注入且版本 = 中心仓最新已发布版本
python <skill-root>/scripts/sync_workspace_deps.py . --dry-run   # 复核版本（退出码 0 表示已对齐）
grep -n "\[target.x86_64-unknown-linux-gnu\]" cjpm.toml   # target 段已补齐
fboot build                                    # 能解析依赖并开始构建
```

## 2. `fboot module <module_name>` 之后的模块

```text
<workspace>/
├── cjpm.toml          # members 里出现 "./<module_name>"
└── <module_name>/
    ├── cjpm.toml      # cjpm init --type=dynamic 生成（含 output-type = "dynamic"）
    └── src/
        └── <module_name>.cj   # 占位内容：package <module_name>
```

- 模块 cjpm.toml 由 `fboot module`（内部执行 `cjpm init --type=dynamic`）生成，保持默认即可：`output-type = "dynamic"`、`compile-option = "--dy-std"`。不要手写、不要直接用 `cjpm init` 建模块、不要改成 executable。
- fboot 只会自动写一个占位 `.cj`；包结构（`controller/`、`service/impl/` 等）由开发者自己建，包名与目录一致。
- 目标目录是「当前目录或当前目录的一层子目录」时自动追加 members；其它位置不会（`App.cj` 的 `addModule`）。
- workspace 根声明的依赖对所有成员可见，成员自己的 cjpm.toml 不需要 `[dependencies]`（`fdemo/boot`、`fdemo/user` 即是如此）。

包名由源码的 `package` 声明决定，与模块目录名不必相同：fboot module 生成的占位文件是 `package <module_name>`；
fdemo 则统一用 `fountain::` 前缀（模块目录 `user` 里是 `fountain::user.controller`、`fountain::user.service` 等）。
模块之间、以及引用 fountain 库模块时都用**包名** import（如 `import fountain::user.service.HelloworldService`），
包名一旦定下，其它模块的 import 必须跟着它写。

## 3. 依赖的三种写法

在 **workspace 根** cjpm.toml 的 `[dependencies]` 声明（版本号用中心仓最新已发布版本，与 `f_base`/`f_verdef` 相同）：

```toml
[dependencies]
  # 1) 中心仓版本依赖（默认选择）
  "fountain::f_mvc" = "1.3.17"
  # 2) 本地路径依赖（fountain 源码在本地、或模块未发布时）
  "fountain::f_mvc" = {path = "../fountain/f_mvc"}
  # 3) git 依赖（引用仓库）
  fountain = {git = "https://atomgit.com/Cangjie-TPC/fountain.git", branch = "master"}
  # 4) 带属性的第三方依赖（output-type 等）
  "postgres_driver" = {version = "0.0.3", output-type="dynamic"}
```

规则：

- 只声明**直接使用**的模块；传递依赖由 cjpm 自动解析。
- 版本依赖用中心仓最新已发布版本（workspace 里 `f_base`/`f_verdef` 写入的那个版本号）；混用不同版本的 `fountain::f_*` 可能符号不匹配。
- 版本依赖要求**中心仓已发布该版本**：目标版本未发布（或只发布了部分模块）时 `cjpm update`/`fboot build` 会失败——
  改用 path 依赖指向本地 fountain 源码（`"fountain::f_xxx" = {path = "<fountain>/f_xxx"}`），
  或等中心仓发布后重跑 `sync_workspace_deps.py`。发布状态以中心仓查询与 `.modules` 为准。
- `.modules` 的 `[detention]` 段（当前为 `fleet`）不发布中心仓，不能用版本依赖；需要时用 path/git 依赖并与用户确认。
- 依赖变更后用 `fboot build`（或 `cjpm update`）验证解析；`fboot cleanUpdate` 可清掉旧缓存重来。

## 4. fdemo 参考结构（应用范式的完整样本）

```text
fdemo/
├── cjpm.toml            # workspace 根：本地 path 依赖 + members=["./boot","./user"] + target 段
├── boot.sh              # build/run 脚本：环境变量、dylibPattern、LD_LIBRARY_PATH 兜底
└── boot/  user/         # 两个模块
    boot/src/boot.cj     # 初始化：ORM 驱动注册等（包级 `private let _ = {=> ...}()` 静态初始化）
    user/src/
    ├── controller/      # @Controller + @GetMapping 等（HTTP 入口）
    ├── service/  service/impl/   # @Bean 实现 + lookup<T>() 注入
    ├── dao/             # @DAO 接口 + SQL
    ├── model/           # 数据模型（PO/DTO）
    ├── util/            # 定时任务（f_ticktock）、认证等工具
    └── user.cj          # 模块占位文件
```

运行入口（`fdemo/boot.sh:92`）：

```bash
fboot run $target_path --dylibPattern='(boot|user\.util\.(auth|cron)|\.(controller|service\.impl))'
```

即：`--dylibPattern` 必须覆盖 **controller 包、service.impl 包、初始化包、cron 所在包** 的动态库文件名
（fountain 按库文件名正则匹配加载；详见 `fdemo/README.md` 与 `f_app/README.md`）。

## 5. 初始化完成的检查清单

1. workspace 根 cjpm.toml：`[dependencies]` 含 `f_base`/`f_verdef`（版本=中心仓最新已发布版本）+ 本次要用的模块。
2. `members` 含全部模块目录。
3. 每个模块 `output-type = "dynamic"`。
4. `fboot build` 成功，`target/release/` 下出现对应 `*.so`。
5. `fboot run --dylibPattern='...'` 能启动（长驻进程按 SKILL.md 的约定执行）。
