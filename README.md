![LICENSE](https://img.shields.io/badge/License-ApacheV2.0-orange.svg?style=flat-square&logo=opensourceinitiative&logoSize=14)
![stars](https://atomgit.com/Cangjie-TPC/fountain/star/badge.svg?style=flat-square&logoSize=14)
![star](https://atomgit.com/Cangjie-TPC/fountain/star/2025top.svg)

# fountain

## 介绍

<img src="https://raw.atomgit.com/Cangjie-TPC/fountain/raw/master/.assets/README/fountain-openai.png" height="52" alt="fountain logo" /> **fountain 是面向仓颉（Cangjie）的应用基础设施全家桶**：60+ 个模块，Apache-2.0 开源。从 HTTP 接口、IoC / AOP / MVC / ORM，到 RPC、消息队列、存储引擎、规则引擎、SVG 渲染和大模型接入，一套依赖、一种风格，让仓颉项目「装上就能写业务」。

按场景选模块：

| 场景 | 代表模块 |
| --- | --- |
| 写后端服务 | `f_bean`（IoC）、`f_aspect`（AOP）、`f_mvc`、`f_orm`、`f_security`、`f_ticktock`、`f_http`、`f_net` |
| 服务通信 | `f_rpc`、`f_mq` / `fmq`、`f_jsonrpc`、`f_mcp`、`f_a2a`、`f_httpclient`、`f_redis` |
| 存储与数据 | `f_store`（LSM-Tree）、`f_io`、`f_cache`、`f_pool` / `f_dbpool` / `f_dbd` / `fdbm`、`f_hydra`（向量存储）、`f_bloom`、`f_data`（对象复制与JSON和数据检查） |
| 文档与格式 | `f_xml`、`f_toml`、`f_svg`、`f_qwensvg`、`f_qrcode`、`f_chart`、`f_excel`、`f_zip`、`f_email` |
| 图形与界面 | `f_gfx`（渲染内核：2D/3D 光栅、液态玻璃、PNG）、`f_font`（字体解析、整形、断行、字形栅格化）、`f_ui`（声明式 UI 内核：响应式、RTL 布局、CSS 样式表解析、主题样式与每边圆角/百分比椭圆圆角/CSS 级装饰、输入视口滚动/字形文本选区、导航/集合/浮层栈/拖拽自动滚动、`Animated` 多类型与弹簧、`@Widget` 宏、IME 与剪贴板服务）、`f_view_core`（平台无关宿主核心：事件归一化、视图会话与按需呈现）、`f_view`（原生七端平台驱动：X11/Win32/Android/HarmonyOS/AppKit/UIKit/WatchKit，含 Linux AT-SPI D-Bus 桥与 Windows `NotifyWinEvent`）、`f_view_wasm`（wasm 平台驱动：WasmHost 宿主、Canvas 上屏与 DOM 事件桥） |
| 基础能力 | `f_base`、`f_collection`、`f_concurrent`、`f_util`、`f_log`、`f_config`、`f_jit`、`f_rule`、`f_llm` |

### 30 秒上手

```bash
# 1. 安装应用启动器 fboot（a.b.c 换成与所用模块一致的版本号，见「版本号」）
cjpm install "fountain::fboot-a.b.c" --root ~/fboot
export PATH=$PATH:~/fboot/bin
export LD_LIBRARY_PATH=$LD_LIBRARY_PATH:~/fboot/libs/fboot

# 2. 新建工作区与业务模块
fboot workspace myapp
cd myapp
fboot module admin

# 3. 编译并运行（完整命令见 fboot 文档，启动脚本写法见 fdemo/boot.sh）
fboot build .
fboot run . --dylibPattern='admin'
```

- 安装与子命令详解：[`fountain::fboot`](#fountainfboot) ｜ [fboot/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/fboot/README.md)
- 上手视频：[B 站合集](https://space.bilibili.com/52589854/upload/video)（26 期）｜ 开发者问卷：恳请提 ISSUE [「你在使用 fountain 吗？」](https://gitcode.com/Cangjie-TPC/fountain/issues/create?type=markdown&templateName=%22%E4%BD%A0%E5%9C%A8%E4%BD%BF%E7%94%A8+fountain+%E5%90%97%EF%BC%9F+%2F+How+are+you+using+fountain%3F%22&template=.atomgit%252FISSUE_TEMPLATE%252Fusing.md)
- 用 AI 编程助手开发或迁移项目：见 [`fountain-developer`](#fountain-developer)

## 版本号

a.b.c三位版本号，a.b 与仓颉SDK版本前两位严格一致，c的格式为x0yz，yz表示在SDK a.b版本上的发版次数。x表示重大功能变更，由于SDK发生变更而不得不升版时x升1。

比如SDK nightly 1.3.0在2026.11.09开始不再允许子类型实现或继承父类型已经实现或继承过的接口。从编译器报错看好像是local mode的原因。因此版本号改为1.3.1019。

1.3.10xx是最后的兼容无local mode 特性的SDK版本，也是最早的兼容有local model的sdk版本。

1.3.20xx是最早的使用local mode的版本。

## 运行视频

> 🎥 [查看完整演示视频](https://space.bilibili.com/52589854/upload/video)

## STDX依赖

配置环境变量：`export CANGJIE_STDX_DYNAMIC_PATH=/path/to/dynamic_stdx`

## `fountain::fboot`

依赖fountain的应用项目启动程序，应用项目只需要编译为动态链接库，fboot会调用`fountain::f_app`完成应用启动。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/fboot/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/fboot/README.md)

### 安装

```bash
cjpm install fountain::fboot-a.b.c --root /path/to/install # 把a.b.c换成具体的版本号
export PATH=$PATH:/path/to/install/bin
export LD_LIBRARY_PATH=$LD_LIBRARY_PATH:/path/to/install/libs/fboot
```

### 启动

```bash
fboot run --dylibPattern=<REGEX_OF_PROJECT_DYLIB_FILENAMES> # 具体查看项目的fdemo模块的boot.sh脚本
# dylibPattern也可以定义为环境变量，eg.
# export dylibPattern=<REGEX_OF_PROJECT_DYLIB_FILENAMES>
```

### 创建项目与添加依赖

安装`fboot`之后，可以执行`fboot workspace`将当前目录初始化为仓颉workspace项目，详细见`fboot`文档。
项目需要的任何模块都在项目根目录的cjpm.toml添加。以`f_base`为例：

```bash
fboot workspace <workspace_name> # 省略<workspace_name>，就是以当前工作路径创建workspace，此时工作路径必须是空的
# 自动添加版本号为1.0.0和fountain::f_base fountain::f_verdef fountain::f_version的依赖
# 自动添加的依赖与fboot版本一致
# 自动添加stdx依赖，请自行定义环境变量CAGNJIE_STDX_DYNAMIC_PATH
cd <workspace_name>
fboot module <module_name> # 创建动态链接库模块
fboot help # 显示fboot的其他功能
```

```toml
[dependencies]
# 把a.b.c与`fboot version`相同
"fountain::f_base" = "a.b.c" 
"fountain::f_verdef" = "a.b.c"
"fountain::f_version" = "a.b.c"
```

## 模块依赖关系

下图是 fountain 各模块之间的依赖关系（箭头 `A → B` 表示 A 依赖 B；基础层为不依赖任何模块的模块，蓝框为被依赖次数最多的模块；只画「`cjpm.toml` 声明了、且源码里真的 import 了对方 API」的依赖，每个模块**调用次数前三**的依赖画彩色实线、其余依赖画灰色虚线；图中不含 `fdemo`、`fcoder`、`frpcdemo` 等示例应用）：

![fountain 模块依赖关系](https://raw.atomgit.com/Cangjie-TPC/fountain/raw/master/.assets/README/module-dependencies.svg)

下面这张矩阵图是同一份数据的另一种读法，适合按模块查「它依赖了谁 / 谁依赖了它」（行 = 依赖方，列 = 被依赖方，两轴按同一顺序排列，格子颜色 = 依赖方的颜色、深浅 = 该模块对该依赖的 API 调用次数；每行调用次数前三的依赖为彩色格，其余为浅灰格）：

![fountain 模块依赖矩阵](https://raw.atomgit.com/Cangjie-TPC/fountain/raw/master/.assets/README/module-dependency-matrix.svg)

依赖图的生成脚本与重画方式见 [`docs/模块依赖图`](https://atomgit.com/Cangjie-TPC/fountain/blob/master/docs/%E6%A8%A1%E5%9D%97%E4%BE%9D%E8%B5%96%E5%9B%BE/README.md)。

## `fountain-developer`

`skills/fountain-developer` 是面向 AI 编程智能体的技能（标准 Agent Skills 布局，不绑定特定工具），把「用 fountain 做项目」的完整流程固化下来，覆盖从起步到交付的十一类工作流：

- **起步**：安装 `fboot`、初始化 workspace、用 `fboot module` 创建模块、为项目添加中心仓模块依赖；
- **问答**：回答关于 fountain 配置项与 API 用法的提问（答案标注出处，查不到会直说）；
- **开发**：按需求文档开发服务器应用（MVC / ORM / Bean / AOP / 认证 / 定时任务等）；把其他语言（Python / Java / Go / Node 等）的项目转换为仓颉项目；把非 fountain 的仓颉项目改造为 fountain 风格；在框架仓库内开发框架自身（加功能 / 修缺陷 / 新建模块）；
- **演进**：随功能演进为现有项目增改模块依赖与配置（三个平台脚本同步更新）；
- **交付**：开发类工作流按完整交付流程推进——初始化 → 配置 → 严格 TDD（Red-Green-Refactor，开工先加载 `test-driven-development` 技能）→ 回归测试 + 冒烟测试 → 提交 → 建 tag。

技能的 API 依据**始终来自本仓库的代码与 README**：内置的 `scripts/fountain_lookup.py` 会定位本仓库并提供模块清单、关键词检索（同时覆盖 README 与源码）与模块公开声明清单；本机没有本仓库源码时会自动克隆一份文档副本（仅用于查询）。遇到 fountain 尚未覆盖的能力时，技能会先与开发者确认方案（简化实现 / 提供第三方依赖 / 缩减范围 / 项目内自行实现）再继续，不会硬编假实现。它还会联动仓颉知识库技能（`cangjie-coding` / `cangjie-doc-lookup`）查证语法与 std/stdx API，并在创建项目时参考 `fdemo` / `frpcdemo` 生成三平台启动脚本（`boot.sh` / `boot-macos.sh` / `boot-win-gitbash.sh`）。按需求文档开发服务器应用（工作流 F）与在框架仓库内新建模块（工作流 J）还会走 OpenSpec 规格驱动流程：`opsx:propose` 生成变更五件套 → 开发者评审 `design.md` / `tasks.md` → `opsx:apply` 按任务 TDD 编码 → `opsx:verify` 校验 → `opsx:archive` 归档（规划阶段只出文档、不改代码；OpenSpec 的产物不替代 TDD / 回归 / 冒烟 / 提交 / 建 tag）。

使用方式：把 `skills/fountain-developer` 放进你所用编程智能体的技能目录（如 CodeBuddy 的 `~/.codebuddy/skills/`、Claude Code 的 `~/.claude/skills/`，或项目内的技能目录）；不支持技能机制的智能体，直接让它阅读 `skills/fountain-developer/SKILL.md` 即可。

## 各模块详细文档

### `fountain::f_a2a`

Agent-to-Agent（A2A）协议动态库：任务模型、状态机、服务端与客户端，传输与协议复用 `f_jsonrpc`（JSON-RPC 2.0 over HTTP，流式走 SSE）。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_a2a/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_a2a/README.md)

### `fountain::f_app`

应用进程管理模块，可以用本模块加载使用fountain开发的应用项目动态链接库。
也可以使用`fountain::fountain.app`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_app/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_app/README.md)

### `fountain::f_aspect`

AOP
也可以使用`fountain::fountain.aspect`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_aspect/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_aspect/README.md)

### `fountain::f_base`

一些Iterator扩展，enum OS, 不需要使用unsafe就能获得字符串原始字节数组的字符串扩展, 不需要使用unsafe就能得到ArrayList原始数组的ArrayList扩展, extend Option, extend Array, extend Range, extend Number, extend String, extend ThreadLocal, HashBuilder, StringGenerator，etc.
也可以使用`fountain::fountain.base`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_base/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_base/README.md)

### `fountain::f_bean`

IOC
也可以使用`fountain::fountain.base`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_bean/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_bean/README.md)

### `fountain::f_cache`

堆缓存
也可以使用`fountain::fountain.cache`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_cache/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_cache/README.md)

### `fountain::f_chart`

JSON 驱动的 SVG 图表：调用方用一份 JSON 描述数据与样式，运行期由 `f_svg` 生成 SVG；一个图一个源文件，统一实现 `Chart` 接口。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_chart/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_chart/README.md)

### `fountain::f_qrcode`

QR Code 家族编码与异形艺术化渲染：ISO/IEC 18004 Model 2（V1–40）与 Micro QR（M1–M4）、ISO/IEC 23941 rMQR（32 个尺寸）、汉字/日文/ECI/FNC1/结构化追加；基于 `f_svg` 输出经典与异形 SVG/PNG（模块形状、渐变、Logo、框架、圆形太阳码风格）。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_qrcode/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_qrcode/README.md)

### `fountain::f_cmd`

命令行工具
也可以使用`fountain::fountain.cmd`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_cmd/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_cmd/README.md)

### `fountain::f_codec`

编解码器

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_codec/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_codec/README.md)

### `fountain::f_collection`

标准库尚不支持的集合以及一些标准库集合扩展
也可以使用`fountain::fountain.collection`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_collection/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_collection/README.md)

### `fountain::f_concurrent`

负载均衡、限流算法、标准库尚不支持的并发集合和标准库并发集合扩展
也可以使用`fountain::fountain.concurrent`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_concurrent/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_concurrent/README.md)

### `fountain::f_config`

配置模块
也可以使用`fountain::fountain.config`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_config/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_config/README.md)

### `fountain::f_crypto`

加密模块
也可以使用`fountain::fountain.crypto`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_crypto/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_crypto/README.md)

### `fountain::f_data`

数据复制模块，可以实现任意类实例之间同名公共成员变量、公共成员属性之间的复制。
可以随时得到指定名称的公共成员变量或属性的的值。
有各种数据验证注解，这些注解可以修饰公共成员变量或属性，也可以修饰函数参数，实现了复制时数据验证，MVC传参时也可以验证controller函数实参。
也可以使用`fountain::fountain.data`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_data/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_data/README.md)

### `fountain::f_dbpool`

数据库连接池，基于f_pool实现Datasource连接池（`DatabasePool` 从 f_orm 迁出，由 f_orm 重导出）

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_dbpool/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_dbpool/README.md)

### `fountain::f_excel`

Excel（xlsx / OOXML）读写：流式解析、流式生成、日期识别、合并单元格。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_excel/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_excel/README.md)

### `fountain::f_exception`

异常模块
也可以使用`fountain::fountain.exception`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_exception/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_exception/README.md)

### `fountain::f_http`

HTTP，目前实现了HTTP数据格式MediaType的定义和json、multipart/form-data的实现。
也可以使用`fountain::fountain.http`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_http/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_http/README.md)

### `fountain::f_httpclient`

HTTP客户端
也可以使用`fountain::fountain.httpclient`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_httpclient/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_httpclient/README.md)

### `fountain::f_hydra`

进程内向量存储：`collection → record → 三路向量`，基于 `f_store` 落盘，不依赖任何数据库。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_hydra/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_hydra/README.md)

### `fountain::f_io`

IO
也可以使用`fountain::fountain.io`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_io/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_io/README.md)

### `fountain::f_jsonrpc`

在 `f_mvc` 之上提供 JSON-RPC 2.0 over HTTP 的服务端与客户端：JSON-RPC 消息模型、运行期方法表与错误码。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_jsonrpc/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_jsonrpc/README.md)

### `fountain::f_jwt`

JWT
也可以使用`fountain::fountain.jwt`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_jwt/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_jwt/README.md)

### `fountain::f_log`

日志
也可以使用`fountain::fountain.log`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_log/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_log/README.md)

### `fountain::f_macros`

宏工具API
也可以使用`fountain::fountain.macros`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_macros/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_macros/README.md)

### `fountain::f_mcp`

MCP（Model Context Protocol）客户端 / 服务端 SDK：消息层复用 `f_jsonrpc`，实现版本与能力、工具、资源、提示词、订阅与限流。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_mcp/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_mcp/README.md)

### `fountain::f_mockdb`

mock database
也可以使用`fountain::fountain.mockdb`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_mockdb/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_mockdb/README.md)

### `fountain::f_mvc`

MVC
也可以使用`fountain::fountain.mvc`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_mvc/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_mvc/README.md)

### `fountain::f_net`

事件驱动的网络通讯模块
也可以使用`fountain::fountain.net`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_net/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_net/README.md)

### `fountain::f_orm`

ORM
也可以使用`fountain::fountain.orm`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_orm/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_orm/README.md)

### `fountain::f_pool`

一个池的实现，提供了对象池、数组池、ArrayList池
也可以使用`fountain::fountain.pool`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_pool/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_pool/README.md)

### `fountain::f_process`

进展扩展模块
也可以使用`fountain::fountain.process`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_process/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_process/README.md)

### `fountain::f_protocol`

一个网络通讯协议实现

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_protocol/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_protocol/README.md)

### `fountain::f_random`

随机数扩展, ThreadLocalRandom, 蓄水池算法, 随机字符串
也可以使用`fountain::fountain.random`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_random/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_random/README.md)

### `fountain::f_regex`

正则表达式扩展、正则缓存、正则DSL
也可以使用`fountain::fountain.regex`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_regex/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_regex/README.md)

### `fountain::f_rule`

规则引擎：事实库、Rete 网络、议程、决策表与决策流，建立在 `f_egraph` 与 `f_jit` 之上。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_rule/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_rule/README.md)

### `fountain::f_rx`

反应式编程API
也可以使用`fountain::fountain.rx`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_rx/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_rx/README.md)

### `fountain::f_security`

配合MVC使用的安全模块
也可以使用`fountain::fountain.security`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_security/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_security/README.md)

### `fountain::f_ticktock`

CRON定时器模块
也可以使用`fountain::fountain.ticktock`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_ticktock/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_ticktock/README.md)

### `fountain::f_time`

标准库的时间API扩展
也可以使用`fountain::fountain.time`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_time/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_time/README.md)

### `fountain::f_util`

crc16/密钥交换协议/命名风格转换/常用设计模式/geohash/snowflake/UUID/murmur_hash/路径匹配/文本模板/树结构转换
也可以使用`fountain::fountain.util`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_util/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_util/README.md)

### `fountain::f_verdef`

应用与fountain的版本信息和应用BANNER
也可以使用`fountain::fountain.version`包使用本模块的同名API。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_verdef/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_verdef/README.md)

### `fountain::f_version`

编译期提取应用项目名称、版本号与启动 banner，并通过保护宏 `@ExtractAppVersion` 在模块初始化时写入 `f_verdef.AppVersion`（依赖 `f_verdef`）

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_version/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_version/README.md)

### `fountain::f_email`

邮件客户端：SMTP / POP3 / IMAP4rev1 + MIME 解析与生成，统一 `Email` 门面（发信/列信/读正文/取附件/删信），流式附件、TLS 与凭据脱敏

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_email/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_email/README.md)

### `fountain::f_xml`

通用 XML 1.0 解析与生成：流式事件（推 / 拉）、DOM、命名空间、DTD 内部实体、安全上限

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_xml/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_xml/README.md)

### `fountain::f_toml`

通用 TOML 1.0 解析与生成：事件流（推 / 拉）、DOM、表/表数组/点分键语义与安全上限

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_toml/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_toml/README.md)

### `fountain::f_svg`

SVG 1.1 静态文档：值类型、类型化 DOM、解析与生成、未知内容无损保留、安全过滤与规模上限

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_svg/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_svg/README.md)

### `fountain::f_qwensvg`

Qwen-SVG 纯代码多模态表征：CodeImage / CodeVideo / CodeLanguage / CodeAudio 的统一解析、检查、编辑、CSS 关键帧求值与 C-DCT 音频编解码

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_qwensvg/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_qwensvg/README.md)

### `fountain::f_zip`

ZIP 容器读写：ZIP64 双向、流式写入（24 字节 ZIP64 descriptor）、大条目落盘、Zip Slip / 符号链接 / 炸弹防护

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_zip/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_zip/README.md)

### `fountain::f_egraph`

事件驱动的流程库

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_egraph/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_egraph/README.md)

### `fountain::f_llm`

基于`fountain::f_egraph`的大模型开发库

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_llm/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_llm/README.md)

### `fountain::f_store`

基于`fountain::f_collection.ConcurrentSkipListMap`和`fountain::f_io.SegmentedLog`的LSM-TREE键值存储。
确保增删改查每一个操作都是原子的。还支持KEY前缀遍历的迭代器。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_store/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_store/README.md)

### `fountain::fleet`

基于`fountain::f_store`、`fountain::f_codec`、`fountain::f_net`、`fountain::f_protocol`的数据同步服务。
可以用于服务注册、配置中心、元数据注册等。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/fleet/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/fleet/README.md)

### `fountain::f_rpc`

RPC实现，服务自注册与发现，实现负载均衡、服务节点权重、心跳保活等

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_rpc/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_rpc/README.md)

### `fountain::f_bloom`

布隆过滤器（Bloom Filter）实现

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_bloom/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_bloom/README.md)

### `fountain::f_health`

进程健康检查

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_health/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_health/README.md)

### `fountain::f_uring`

liburing 的 FFI 封装，所有 API 仅 Linux 可用

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_uring/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_uring/README.md)

### `fountain::f_mq`

消息队列客户端与客户端/服务端共用 API：记录编解码、协议载荷、过滤器、主题校验与 `MQClient`。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_mq/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_mq/README.md)

### `fountain::fmq`

消息队列服务端（`fmq server` / `fmq manager`）：多节点队列、消费组游标、超时重投与死信、
元数据全量复制与备份副本。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/fmq/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/fmq/README.md)

### `fountain::f_dbd`

`std.database.sql` 驱动实现：把 SQL 与参数发给 `fountain::fdbm` 中间件，按需把结果集拉回。
本身不依赖任何物理数据库驱动，注册名由配置项 `dbd_driverName` 指定（多节点形态为 `multidbd`）。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_dbd/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_dbd/README.md)

### `fountain::f_dbm`

数据库中间件的扩展接口库：分库算法 `PartitionAlgorithm` 与 ID 生成器 `IdGenerator` 的契约。
第三方扩展只需依赖本模块，编译成动态库放进 fdbm 的 `custom/` 目录即可被发现。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_dbm/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_dbm/README.md)

### `fountain::fdbm`

数据库中间件（可执行模块）：对应用暴露一个逻辑库，对内提供分库路由、读写分离、全局表广播、
ID 生成与分库缓存。应用通过 `fountain::f_dbd` 驱动连接，物理数据库驱动只从部署目录的 `driver/` 加载。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/fdbm/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/fdbm/README.md)

### `fountain::f_jit`

仓颉方言的字节码编译器与 JIT：把方言源码编译为与架构无关的字节码（`.fbc`），由解释器与
x86_64 / aarch64 机器码后端执行，并以 `JitFunction.call<T>` 与宿主侧类、函数、闭包互通。
语义以解释器为准，机器码仅支持 Linux，其余平台自动走解释器。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_jit/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_jit/README.md)

### `fountain::f_probe`

服务器监控扩展契约：监控项 `ProbeAgent`、告警渠道 `AlarmMessageChannel`、线程安全注册表与
稳定错误码。第三方扩展只需依赖本模块即可编译动态库，无需引入 RPC、邮件或 TUI 依赖。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_probe/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_probe/README.md)

### `fountain::f_gfx`

图形界面库的渲染内核：几何与路径、2D/3D 图元与网格、写时复制的绘制场景、纯仓颉 CPU 光栅器（脏区增量与内容缓存）、液态玻璃原语（CPU 磨砂子集与降级契约）、3D 管线与 PNG 编解码。纯仓颉实现，不写 C/C++，当前只依赖标准库。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_gfx/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_gfx/README.md)

### `fountain::f_font`

字体与文本内核：从内存字节解析 TrueType（`glyf`、`cmap` 4/12、`hmtx`、`kern`）、字体注册与回退链、基础水平整形（`TextShaper` 可替换）、贪心断行与简化 CJK 禁则、解析覆盖率字形栅格化与字节上限缓存，并组装为 `f_gfx` 的 `TextRun` / `TextGlyph`。纯仓颉，只依赖标准库与 `f_gfx`，不读文件系统。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_font/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_font/README.md)

### `fountain::f_font`

字体与文本内核：从内存字节解析 TrueType（`glyf`、`cmap` 4/12、`hmtx`、`kern`）、字体注册与回退链、基础水平整形（`TextShaper` 可替换）、贪心断行与简化 CJK 禁则、解析覆盖率字形栅格化与字节上限缓存，并组装为 `f_gfx` 的 `TextRun` / `TextGlyph`。纯仓颉，只依赖标准库与 `f_gfx`，不读文件系统。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_font/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_font/README.md)

### `fountain::f_ui`

声明式 UI 内核：细粒度响应式（`Signal` / `Computed` / `Effect` / `Scope`）、绑定、约束与 Flex/Stack/Grid 布局、主题 token 与 CSS 级 Modifier 样式（任意颜色/字体、每边盒模型、渐变/背景图/裁剪/文本对齐与省略、状态样式）、不可变控件描述与保留式协调器、输入控件（TextField/TextArea/Checkbox/Switch/Slider）、图片/滚动/集合（Image/ScrollView/List/TableView）、导航（Tabs/Tree/Accordion/BladeView）、浮层（Dialog/Menu/Tooltip）与拖拽（Draggable/DropTarget）、节点过渡与 `Animated` 声明式插值、按需帧调度（`reduceMotion`）、每边圆角与变换后命中、拖拽自动滚动、字形精确文本选区、Tooltip hover 自动探测、IME 与剪贴板服务接入（`charset4cj` 多字符集）、事件派发/命中/焦点、语义树与 `UiStats` 诊断；`UiApp` headless 输出 `f_gfx` 绘制场景与位图。依赖 `f_gfx`、`f_font` 与 `charset4cj`，不读写平台接口。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_ui/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_ui/README.md)

### `fountain::f_view_core`

平台无关视图核心：`PlatformDriver` 切口（度量、事件轮询、文本准备、呈现、唤醒、时钟）、平台事件归一化与指针移动合并队列、`ViewSession` 帧循环（事件→`UiApp`→按需渲染→呈现节流）与 `FakePlatformDriver` 测试替身。原生 `f_view` 与 `f_view_wasm` 实现同一驱动契约；不读文件、不依赖线程，保持 wasm 可编译子集。`f_gfx` 的 GPU 后端在 Linux 走 EGL/GLES3、Windows 走 WGL/OpenGL（`EglGlesRenderer`），其余目标回退 CPU 批次渲染。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_view_core/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_view_core/README.md)

### `fountain::f_view`

平台层：原生七端（Linux X11、Windows Win32、Android、HarmonyOS、macOS、iOS、watchOS）的 `PlatformDriver` 实现，把 `f_view_core` 的驱动契约落到真实窗口/表面与事件源；支持平台剪贴板与 IME 可选服务（Linux X11 CLIPBOARD 选择协议缓存与双向读取、Windows 剪贴板与 `WM_IME_*`、Android/HarmonyOS 桥接缓存、Apple 垫片 NSPasteboard/UIPasteboard、watchOS 降级）。平台区分使用条件编译 `@When[...]`（普通单包 `fountain::f_view`）。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_view/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_view/README.md)

### `fountain::f_view_wasm`

wasm 端独立模块：`WasmPlatformDriver` 实现 `f_view_core` 驱动契约与剪贴板/IME 服务，宿主能力经 `WasmHost` 注入（`MemoryWasmHost` 测试替身 / JS 胶水 Canvas `putImageData`、DOM 事件、IME composition）；`WasmEventCodec`/`WasmEventCoalescer`/`WasmHandlerRegistry` 负责事件桥。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_view_wasm/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_view_wasm/README.md)

### `fountain::f_tui`

Unix 终端后端：POSIX `termios` raw mode、终端尺寸、按键解码、ANSI 差分渲染，以及
`ratatui_buffer.Buffer → ANSI` 渲染器。只依赖 `f_base` 与 ratatui 基础包，
不引入 `crossterm` / `ratatui_backend` / `ratatui_terminal` / `ratatui_widgets`。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_tui/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_tui/README.md)

### `fountain::fprobe`

服务器监控可执行程序（`fprobe agent` / `fprobe supervisor`）：节点侧周期采集主机指标并通过 RPC
暴露；监督端汇聚多节点数据，提供 TUI 与 resident 两种运行模式、告警、终端图表、SVG 内联的
周期报告、可选 LLM 智能体与 `custom/` 动态库扩展。

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/fprobe/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/fprobe/README.md)

### `fountain::fboot`

依赖fountain的应用项目启动程序

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/fboot/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/fboot/README.md)

### `fountain::f_redis`

仓颉实现的redis客户端

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_redis/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_redis/README.md)

### `fountain::f_cjrepo`

仓颉中心仓协议实现：制品索引与元数据模型、中心仓缓存布局、`/pkg` 与 `/index` HTTP 客户端与服务端

**详情请见：**[https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_cjrepo/README.md](https://atomgit.com/Cangjie-TPC/fountain/blob/master/f_cjrepo/README.md)

## Stargazers over time

![Stargazers over time](https://atomgit.com/Cangjie-TPC/fountain/starcharts.svg?variant=adaptive)
