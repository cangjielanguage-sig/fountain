# 代码审查与渗透测试之外：工具库缺陷与安全问题的快速发现方法

## 摘要

真正"方便快速"的方法只有一类：**判据机器可判定**的检查——导出符号集合比对、依赖版本匹配、密钥格式匹配、属性违反。它们误报接近零、当天见效；而判据是"启发式预测缺陷"的方法（SAST、LLM 审查）必须先建基线，否则第一轮就会被噪音墙劝退。

针对 fountain 这种「dlopen 动态库 + 自研语言工具链 + 40 个模块 + 无 CI 配置」的形态，投入产出比从高到低依次是：二进制与供应链层（0.5 人日）> 属性测试与差分对拍（3–5 人日）> 池化对象代际校验与进程内故障注入（1 天）> 覆盖引导模糊测试（5–8 人日，且只能跑在 Linux）> SAST 深度语义 > 形式化验证。这个顺序与"先上 SAST、再上 fuzz"的通行建议不同，原因在第一节。

人工审查与渗透测试覆盖的是"人已经想到的攻击面"；其余方法的价值只有一句话：**把"想到"交给机器去穷举，把"没想到"变成可复现的反例**。

上面两段是按方法排的序。如果排期时习惯按问题类型取用，直接看第七节：并发安全、内存安全与 0day 三类各自的最有效手段、假阴性与最小动作，以及建议的精力分配（并发四成、0day 四成、内存两成）。

## 一、先分清两种判据，否则装什么工具都会被删掉

所有缺陷发现方法的差别，本质上不是工具强弱，而是**判据是什么**。

第一类是**机器可判定**的判据：两个集合是否相等（导出符号白名单）、版本号是否落在受影响区间（SCA）、字符串是否匹配密钥格式（secret scanning）、某个代数性质是否成立（属性测试）。这类判据的错误率是结构性的低，因为它们不"预测"缺陷，只"核对事实"。代价是它们只能发现**你明确写出规则的那一类**问题。

第二类是**启发式预测**：静态分析的数据流引擎、LLM 的代码理解、fuzz 的覆盖率探索。它们能发现规则外的东西，但输出的是"疑似"，必须人工分诊。

这个区分直接决定成败。Google Tricorder 的公开数据说明了第二类方法的正确用法：每天对约 3.1 万个变更快照运行分析、产出约 9.3 万条结果，但**大多数结果并不展示，因为它们落在未修改的行上**；同时每天约 5,000 次"请修复"点击、约 3,000 次自动修复被应用，而"无用"反馈只有约 250 次。他们的门禁标准不是"误报率"，而是**有效误报率**——告警技术上成立但开发者看完不采取行动——新检查要求开发者至少 90% 认为它指出了真问题，单个分析器一旦超过 10% 就下线。

对 fountain 的含义很直接：`cjlint` 现在有 `cjlintignore.cfg`，说明抑制机制已在用；但如果没有"基线冻结 + 只报新增"的差量门禁，任何新规则上线都会被几千条存量告警淹没。**先建基线，再谈规则**，这一步不做，后面所有工具都是白装。

## 二、半天出结果、几乎不产生噪音的四件事

### 1. 导出符号白名单：对 dlopen 库这是安全项，不只是卫生项

这是全清单里唯一"判据是集合相等、零误报、CI 十秒、当天出结论"的检查，也是与 fountain 形态最对症的一项。

具体做法是把 `.so` 的动态符号表导出来做 diff：`nm -D --defined-only libf_xxx.so | awk '{print $3}' | sort`，与受版本控制的 `expected_api.txt` 比对，非空即失败。泄漏信号包括内部辅助函数、泛型/模板实例、静态链接进来的第三方符号（`mbedtls_*`、`zlib*`、`protobuf_*`）。

为什么这对动态库尤其严重：`.dynsym` 里的符号会参与**宿主进程的全局符号解析**。fountain 是被应用 `dlopen` 加载的，一旦内部函数被导出，宿主程序（或先后加载的另一个库）就可以用同名符号**插入**你的内部调用——这既是功能 bug，也是真实的劫持面。收敛手段是 `-fvisibility=hidden` 加显式导出属性，再加 version script（`global: api; local: *;`）和 `--exclude-libs,ALL`。Android NDK 官方文档明确把 version script 当作"API 表面唯一出口清单"来推荐，副作用还能做死代码消除、减少重定位。

同一趟还能顺手做完三件事，成本几乎为零：`readelf -d` 查 `RPATH`/`RUNPATH`（`DT_RPATH` 优先级高于 `LD_LIBRARY_PATH` 且环境变量无法覆盖，指向用户可写目录就是库劫持）；`readelf -S` 查 `.debug_*` 是否残留（正解是 `objcopy --only-keep-debug` + `strip --strip-debug` + `--add-gnu-debuglink` 分离，而不是直接丢调试信息）；`checksec` 查 Full RELRO / NX / Canary / FORTIFY 基线。另外提醒一句：不要对不可信产物跑 `ldd`，它会触发加载器行为，用 `readelf -d` 纯静态解析。

### 2. 依赖与 SBOM：对象不是 lock 文件，而是工具链、镜像和 NEEDED 列表

通用建议会说"上 OSV-Scanner / Trivy / Dependabot"，但直接照搬会落空——fountain 的依赖形态是：`charset4cj` 这类仓颉中心仓模块、若干链接进入的 C 库、`cjpm.lock`、以及构建用的 SDK 与 Docker 镜像。所以 SBOM 的对象应该是**镜像 + 工具链版本 + `.so` 的 NEEDED 列表**三件套，而不是只有一个 `cjpm.lock`。

xz-utils（CVE-2024-3094）是这条线最该记住的案例，因为它精确划出了能力边界：恶意代码**不在 Git 仓库里**，只在发布 tarball 的 `build-to-host.m4` 中，从伪装的测试文件里解出预编译目标文件替换 `liblzma_la-crc64-fast.o`，运行时通过 IFUNC 钩住 `RSA_public_decrypt`，且只在 Linux + x86_64 + GCC + GNU ld + 编译 shared object 的组合下生效。SBOM 只能回答"我装了 5.6.0"，**回答不了"这个二进制是不是由声明的源码构建的"**。后一个问题需要可复现构建加 SLSA provenance。反过来说，如果你的流水线从上游 tarball 构建，你就处在 xz 的威胁模型里；对策不是再加一个扫描器，而是"从 tag/commit 构建 + 可复现 + 工具链 digest 固定"。

Scorecard 的正确用法是当 **TODO 清单生成器**，尤其 `Fuzzing`、`SAST`、`Vulnerabilities`、`Pinned-Dependencies` 四项；不要当质量 KPI。Zahan 等（arXiv 2210.14884，2022）用 Scorecard 分数预测 npm/PyPI 包的漏洞数，模型 R² 只有 9%–12%，甚至观察到"总分越高、报告漏洞越多"。2025 年的另一项 npm 实证（arXiv 2504.14026）结论稍好（聚合分高对应未修复漏洞少），但单项相关最强的仍是 `Code-Review`、`Pinned-Dependencies` 这些流程项。

### 3. 密钥扫描：30 分钟接入，但有一个合规红线

gitleaks 进 pre-commit 加 CI，全历史扫一遍，半小时内能出第一条结果。要预期它的精度：arXiv 2307.00714（2023）测 5 个开源加 4 个商业工具，gitleaks 的 precision 约 46%、recall 约 88%——回顾率高、误报近半，根因是通用正则加熵阈值。trufflehog 的 `--only-verified` 反过来（会真去调厂商 API 验证 key 是否有效），但它意味着**主动把内部疑似凭据发往外部厂商 API**，这条必须由安全负责人书面同意，工程侧不能自行决定。

对库还有一类 gitleaks 抓不到但确实是漏洞的东西：硬编码的加密盐、默认 IV、示例 JWT 的签名密钥。这些不是"secret 格式"，必须自写规则。

### 4. 许可证：库的传染性让这项比对代码缺陷更要紧

这是"库"与"服务"差别最大的一项。服务用 GPL 组件只是自己承担义务；库静态链接 LGPL 可能触发对下游最终作品的 copyleft 要求。ScanCode 可离线跑，规则库准确率在开源工具里最好（ORT、FOSSology 内部都调它），半天接入。

它有三类结构性漏报必须补：从 Stack Overflow 或供应商复制进来的**代码片段**（不在任何依赖清单里）、**静态链接进二进制**的库（只在链接脚本和产物里可见）、运行时插件加载的组件。对 fountain，第二类要靠二进制侧补——在 `nm`/`strings` 里找第三方符号前缀和版本字符串。

## 三、让机器枚举输入：属性测试的性价比高于模糊测试

这一节是全文与主流建议分歧最大的地方，理由不是"fuzz 不好"，而是"在这个项目、这个语言上，fuzz 的前置成本被低估了"。

### 1. 属性测试：oracle 从"六类模板"来，不需要外部参考实现

属性测试（property-based testing）与 fuzz 的本质差别是：**不需要插桩、不需要覆盖率反馈**，只依赖"性质"作为判据。这让它在自研语言生态里成为唯一"今天就能开始"的方法。

性质有六类可复用模板：往返（`decode(encode(x)) == x`）、幂等（`f(f(x)) == f(x)`）、单调（`a ≤ b ⇒ f(a) ≤ f(b)`）、等价变换（加空白、重排键、改数字表示不改变语义）、不变量（`size ≤ capacity`、引用计数非负）、与参考实现对比。

能直接套到本仓库的三组：

JSON 模块——`parse(toString(v)) == v` 与 `toString(parse(toString(v))) == toString(v)`，以及负向性质"任意截断或畸形输入必须抛异常，而不是崩溃或挂起"。最后这条是抓栈溢出与死循环的主力，因为递归下降解析器在超深嵌套上的失败模式恰好是段错误而非异常。

JWT / URL 编解码——base64url 往返、签名验签往返、**篡改任意单字节必须验签失败**、`exp < now` 必须拒绝、百分号编码大小写等价。这一类"篡改必败"的负向性质极易写，且直接对应安全属性。

Duration / Version——`parse(toString(d)) == d`、`toString` 两次调用结果相同、比较运算满足自反/反对称/传递、版本排序与 semver 参考实现一致。这正是历史上出过问题的地方（Duration 解析与格式化对齐曾做过两轮改造）。

### 2. 仓颉的落地形态：把 Hypothesis 当离线用例生成器

仓颉没有属性测试框架。但有一条务实的通路：**Python 侧用 Hypothesis 生成加收缩，把最小反例落盘成 JSON，仓颉侧用 `stdx.unittest.data` 的 `json(filePath)` 参数化回放**。本地 1.3.0 的 stdx 文档里确有 `unittest/data` 包，即"从 JSON 文件加载测试数据并反序列化为仓颉对象"。

这等于绕开了"没有 PBT 框架"这个死结，还白拿一个好处：shrinking 直接给出最小反例，比 fuzz 的"崩溃转储加人工最小化"省一个数量级的人力。

### 3. fuzz 的真实约束：三个必须先知道的限制

第一个限制来自语言工具链，我已经在本机实测：`cjc` 的 1.3.0 版本 `--help` 里只有 `--sanitizer-coverage-inline-8bit-counters`、`-trace-pc-guard`、`-pc-table`、`-trace-compares`、`-stack-depth`、`--sanitizer-coverage-level` 这一组**覆盖率插桩**选项，**没有 `--sanitize=address|thread`**。也就是说，覆盖率引导 fuzz 可以做，但内存错误检测拿不到。

第二个限制是平台：`stdx.fuzz` 的官方文档在包总览里明确写着"不支持平台：Windows"。当前开发机是 Windows，fuzz 只能跑在 WSL 或容器里。另外本机 SDK 的 `modules/` 目录只有 `std`，`stdx` 需要单独安装。

第三个限制来自覆盖率本身：官方文档写明 `--coverage` **只能配 `-O0`，且用于编译可执行程序；如果用来生成静态库或动态库，最终使用该库时可能出现链接错误**。fountain 全部是库，所以做覆盖率统计时必须额外造一个测试可执行程序，而不是直接给 `.so` 加参数。

三条叠起来，结论是：fuzz 不是"半小时能上"的方法。一个 target 从零到稳定进 CI 大约 5–8 人日（首个），每个 target 持续跑夜间 30 分钟约 60 CPU·小时/月。

### 4. 什么模块值得写 harness：六问打分

库没有 `main`，fuzz 的产出高度依赖"输入是否来自不可信字节"。有解析，fuzz 是放大器；没有解析，fuzz 退化成随机调 API，产出接近零。

判据是六个问题，至少三个为"是"才值得写：是否接受外部字节或字符串；是否有手写循环加索引/长度运算；是否是递归下降或状态机式解析；是否调用 FFI；是否存在资源上限风险（ReDoS、zip bomb、无界队列、深递归）；近 12 个月是否修过两个以上解析或边界 bug。

按这个尺子，本仓库值得优先做的是 JSON 解析、HTTP 报文解析（请求行、头、`Content-Length`、chunked）、URL 与版本/Duration 解析、base64/hex/字符集转换、JWT 验签、协议帧编解码、正则封装。不值得做的是对象池、缓存、并发原语、日志——它们的风险是状态机错误与竞态，用后面的方法更对症、更便宜。

这里要引用一个容易让人误判的数据：OSS-Fuzz 官方到 2025 年 5 月的累计成绩是 1,000+ 项目、13,000+ 安全漏洞、50,000+ 缺陷。但独立研究（arXiv 2305.11433，分析 44,102 个 issue）给出的分布更值得看：缺陷从引入到被发现中位 324 天，从发现到修复提交中位 2 天、74.5% 在 7 天内修完，**只有 9.2% 对应 CVE**，且 **47% 的缺陷在项目接入 fuzz 之前就已存在**。这说明 fuzz 是"持续运行的筛子"，不是"一周突击的扫描器"。

### 5. 变异测试：只在 diff 上跑，别想进 PR 全量

变异测试回答的是覆盖率回答不了的问题——"这行被执行过"和"这行被改坏后测试会发现"是两件事。但它的代价必须量化。唯一可引用的工业实测（Betka & Wagner 2021，11,424 个单测、基线 12 秒）：只做方法体替换（extreme mutation）是 13 分钟、约 65 倍；PIT 默认 7 个算子是 37 分钟、约 185 倍；全算子是 4 小时 1 分、约 1,205 倍。同一研究还测出 2,041 个方法里 291 个（14%）是 pseudo-tested——行覆盖 100% 但没有有效断言。

Google 的规模化实践（IEEE TSE 2021）给了另一条口径：6 年、1,000+ 项目、1,700 万变异体，但**每个 changelist 中位只跑 7 个变异体**（传统全量是 820 个），87.5% 被初始测试套件杀死，开发者认为"有用"的比例从 15% 提升到 89%。注意 87.5% 是概率采样加 diff-based 的产物，**不等于**传统 mutation score。

结论：对仓颉没有现成工具，自建脚本的等价变异体率高、要人工筛，不建议在小团队推广。真想做，就只对 diff 行跑，并且用它生成"该补哪个断言的待办清单"，而不是当门禁。

### 6. 状态机测试与组合测试：零依赖，当天可写

连接池、缓存、限流器、会话状态机这类组件，最好的测试不是 fuzz 而是显式状态机加随机游走：定义状态与命令，生成合法序列与非法序列，断言"非法转移必须被拒绝"以及不变量（借出数加空闲数等于容量、淘汰后不可读）。仓颉里 100–200 行就能写完，不需要任何工具。

配置项矩阵则用 pairwise（PICT 是单文件可执行程序，与语言无关）。NIST 在 9 个真实系统上的经典数据是：单参数值触发 29%–82% 的故障，两两组合累计 47%–97%，三三组合 89%–99%，且作者明确声明不可泛化成单一曲线、关键系统仍需 3-way 以上。fountain 大量模块有配置项，`超时 × 重试 × 池大小 × 缓冲 × 编码 × 压缩 × 日志级别` 的笛卡尔积是数千，pairwise 能压到几十个用例，成本几乎为零。

## 四、只在运行期才现形的那一半

### 1. 整数溢出：仓颉默认就是 throwing，但要分清它同时是检测器和 DoS 面

本地实测确认 `cjc --int-overflow=[throwing|wrapping|saturating]`，官方 1.3.0 编译选项文档写明**默认为 throwing**。这意味着单测里跑一遍就等价于开了"溢出即报错"的检测器，属于零成本收益。

但反过来看，这也意味着任何未捕获的溢出会变成异常——对库而言，一个由外部长度字段驱动的乘法溢出会从"算错结果"变成"抛异常炸掉调用方线程"。所以 `--int-overflow=wrapping` 不能作为"规避崩溃"的手段随意使用，它只是把可检测的错误变成了不可检测的错误。正确的做法是：测试与调试构建保持 throwing，发布构建也保持 throwing，并在解析入口处显式做上限校验。

同理，`cjlint` 不是缺陷分析器，它是**编程规范检查器**：无数据流、无跨函数、无污点追踪，规则由 config 目录下的规则清单控制，抑制分规则级、注释级（`// cjlint-ignore !规则号 原因`，`-start`/`-end` 配对）和文件级（`-e` 正则 or `cjlintignore.cfg`）三层。与安全直接相关的只有少数几条（`G.SEC.01`、`G.FIO.01`、`FFI.C.7`、`G.ERR.01~04`、`G.CHK.01~04`），这几条应当单独提级。还要注意：`cjlint-ignore` 不会抑制 `cjc` 的编译告警，`-Woff` 也不影响 cjlint 结果，两套机制不可混用。

### 2. sanitizer：本机工具链没有，但官方有专门的 sanitizer 变体 SDK

这一条值得单独说，因为它改变可行性判断。我在本机 1.3.0 SDK 上跑 `cjc --help`，19 处含 "sanitiz" 的输出全部是 `--sanitizer-coverage-*`（覆盖率插桩），没有 `--sanitize=address`。但翻本仓库的 `skills/installing-cangjie-sdk/scripts/install.sh` 第 147 行可以看到，官方 GitHub release 的资产里**存在 `cangjie-sdk-linux-<arch>-...-sanitizer.tar.gz` 这种变体包**，而脚本用 `('-sanitizer', '-android', '-ohos')` 把它显式排除了——因为它要的是常规 SDK。

也就是说，ASan/TSan 能力大概率是通过"另装一个 sanitizer 版 SDK"获得，而不是靠常规 SDK 的编译开关。这条要用 `cjc --help` 加一个最小 demo 实测确认后才能写进方案，不要直接照搬网上的 `--sanitize=address`。

另外两条官方通道是确认存在的：GWP-Asan（`cjEnableGwpAsan` / `cjGwpAsanSampleRate`，默认每 5000 次 `acquireArrayRawData` 采样一次，仅 Linux/HarmonyOS），专门检测"仓颉堆 ↔ C 互操作"的堆问题，打开就能重跑全量单测，是零代码改动的第一条发现来源。

### 3. 池化对象代际校验：半天，命中率最高

这是我在所有"一天内可做"的手段里最推荐的一件，因为它直击本仓库已经暴露过的缺陷类型（对象池、缓存的状态残留与重复归还）。

做法：给池化对象加一个 `generation: UInt64`，归还时递增并覆写标记值（毒化），借出时断言 generation 匹配；再用现有的 `cjpm test` 跑一遍。这等价于在应用层实现了一个 ASan 的 use-after-free 检测器，但不需要任何编译器支持。历史上双归还、借出后仍持有引用这类问题，几乎必然被这组断言打出来。

配套的是 **LD_PRELOAD 观测器加两小时 mini-soak**：拦截 `malloc/free/open/close/pthread_create`，记录配对情况并按调用点聚合，每 10 秒采样 RSS、FD 数、线程数、池计数到 CSV，脚本对后半程做线性回归看斜率是否显著不为零。仓颉 GC 若走自有分配器，堆内部分看不到，但 **C 侧 malloc 与文件描述符全能看**。

### 4. 并发：把协议抽出来，用别人的穷举器验证

仓颉没有 loom/shuttle 这类调度器枚举工具，但并发协议的正确性可以借壳验证：把 MPMC 队列、LRU 淘汰、连接池借还、双检锁单例这些协议，用 Rust 写 100–300 行等价模型，跑 `loom`（按 C11 内存模型做前缀树搜索加状态削减）与 `shuttle`（随机加 PCT 概率调度）。

这能抓到的是**双检锁缺 acquire 导致读到半初始化对象、丢失唤醒、check-then-act 窗口里两次 borrow 拿到同一对象、ABA** 这类"概率性 bug 变成可复现 bug"。

必须写清这个方法的边界：loom 只覆盖**被建模的原语**，用了 FFI 的 pthread 锁或运行时内部锁就完全测不到；`max_branches` 截断后会静默通过。因此它产出的是"**协议对**"的证据，不是"**实现对**"的证据。这个 gap 不能含糊。

### 5. 确定性模拟：一个月内值得建的一件事

确定性模拟测试（DST）是小团队最高杠杆的单一方法，因为它是唯一能把"偶发"变成"可逐字节回放"的机制。FoundationDB 的做法是全部代码确定性、每核一个逻辑节点避免多线程、网络与磁盘与时钟与 PRNG 全部抽象、workload 内置断言加 `BUGGIFY`（在代码里埋"随机变坏"点）。

最小可行版必须抽象掉六件东西：时钟（单调加墙钟加定时器优先队列，支持回拨与跳跃）、随机数（单一 seeded PRNG，禁止直连 OS）、网络/RPC 客户端（延迟、重置、分区、半包）、文件系统（内存 FS 加 ENOSPC/EIO/部分写）、执行器（单线程、FIRO 乱序、显式 yield 点）、组件生命周期与故障注入表。第七件可选：日志与指标出口，否则不确定性会从 I/O 泄漏回来。

范围只包住 cron/ticktock、连接池、缓存三个组件，配三到五条不变量断言，验收标准是"同一个 seed 两次运行产生完全相同的日志序列，且能复现一个真实历史 bug（例如时钟回拨导致定时任务重复触发）"。这正好对应本仓库历史上出过判断分歧的地方（定时器回调返回值的重排语义曾被误判为"只触发一次"）。

### 6. 故障注入：库没有部署环境，只能用可替换边界

ChaosBlade、Litmus 这些工具面向进程与容器，对库几乎无用。库的正确形态是把边界做成接口加可替换实现：`Clock`（注入回拨、跳变、停止）、`FileSystem`（ENOSPC、EIO、慢 IO、部分写）、`NetClient/Dns`（RST 与 FIN 的区别、DNS 超时、连接重置、半包）、`Executor`（延迟、乱序）。再叠一张**进程内 failpoint 表**（`map<string, term>` 加环境变量解析），语义可以照抄 pingcap/failpoint 的那套 `return()/sleep()/panic()/50%`。

能抓的缺陷很具体：磁盘满时日志或快照写入失败导致池状态不一致、连接重置后连接未归还、DNS 超时下重试线程堆积、时钟回拨导致租约与定时任务重复执行。

### 7. 假阴性：跑过不等于安全

这一点必须单独写，因为它是所有"我们已经在做了"的误判来源。ASan 看不到 GC/池/slab 内部越界；TSan 只报真实执行到的交错；loom 只覆盖被建模的原语；DST 只要有一个真实 syscall 逃出抽象层就退化成普通测试；故障注入覆盖不到"本来就没写的错误分支"；soak 抓不到只在错误路径发生的泄漏；性能门禁的阈值噪声会吃掉小回归。**每一项方法都要标注"它抓不到什么"，否则清单会变成安全感而不是安全。**

## 五、机制而不是活动：闸门、逃逸分析与 AI 的真实位置

### 1. 三道闸和"零新增告警"

仓库当前没有 CI 配置（根目录无 `.github`/`.gitlab` 等），所以这一层要先用 `scripts/` 加 pre-commit 落地，再考虑托管。

合理的分层是：PR 闸（编译、单测、格式与 lint、**警告零新增**、静态分析只扫 diff、公共 API 签名 diff、一个消费方构建）预算 10 分钟内；nightly（全量测试、sanitizer 构建、定向 fuzz 30–60 分钟、覆盖率趋势、全模块 dogfood 集成）预算 2 小时内；release（符号导出 diff、文档示例编译、可复现构建校验、制品签名、在上一版消费方上做升级演练）预算 4 小时内。

"零告警"的实操不是把历史债务一次清零，而是**基线快照 + 新增归零（ratchet）**：先把当前告警数存档，门禁只判"新增数是否为 0"，存量单独立 issue 分批偿还。NASA JPL 的 Power of 10 规则 10 就是这个思路——从第一天起在最严格警告级别下编译并保持零告警。它的价值不在修掉的那几条，而在于保住剩余告警的信噪比；一旦上千条，团队就进入全面忽视。

编译器告警的真实效力要有预期。ICPC 2024 对 127 个开源 C++ 项目的实证是：`-Wall` 单独几乎不比不开好（bugs/kLOC 从 0.97 到 0.94），而 `-Wall -Wextra -Wpedantic` 加 `-Werror` 明显更好（0.37–0.42），但作者明确说这是相关性不是因果。Trail of Bits 2025 年对 OpenVPN2 的案例更能说明"告警是发现工具不是分诊工具"：`-Wconversion` 系列在 GCC 上报 2,698 条、Clang 报 2,422 条，用 CodeQL 逐层收敛到 20 条用户可控输入，人工复核后**没有一个是可利用漏洞**。

### 2. 缺陷逃逸分析：边际成本近零，三个月后才知道该加码哪一项

每次缺陷关闭时强制填四个字段：发现阶段（编译/PR/nightly/dogfood/消费方/线上）、ODC 缺陷类型（赋值/检验/算法/时序/接口/功能/依赖/文档）、触发条件（常规覆盖/边界变体/顺序交互/并发）、以及最关键的一条——**"哪类方法本来能更早发现它"**，取值从"警告、类型、单测、属性测试、fuzz、下游构建、审查清单"里选。

这条机制不抓 bug，它抓的是"我们的方法有盲区"这件事。如果连续五个缺陷的答案都是"属性测试"，那就是明确的投资信号；如果都是"下游构建"，说明 dogfood 覆盖不足。每个缺陷 3–5 分钟，是所有机制里 ROI 最高的之一。

### 3. AI 辅助：2026 年的真实位置是"初筛器"，不是"替代品"

必须用一手数字而不是媒体标题。

DARPA AIxCC 决赛（2025-08-08）的官方结果是：7 支全自主系统在 5,400 万行代码、53 个项目、63 个注入漏洞上，发现 54 个（86%）、修补 43 个（68%），半决赛是 37%/25%；额外发现 18 个真实 0-day，提交 11 个有效补丁；平均每个竞赛任务成本约 152 美元。要标注口径：这是"给定项目 + 测试套件 + 已知存在注入 bug"的受控条件，不是冷启动发现率，152 美元是边际算力与 API 成本，不含两年研发。

Google Project Zero 的 Big Sleep（2024-11-01 博文）在 SQLite 发现可利用的栈缓冲区下溢，值得记住的是他们自己做的对照实验：按官方文档搭 target、语料含相关关键字，**AFL 跑 150 CPU·小时仍未发现**，而 agent 靠"给一个已修的同类 bug 做变体分析"找到了。官方自我限定原话是"这些是高度实验性的结果，目前针对特定目标的 fuzzer 可能至少同样有效"。

最能指导决策的是 2026 年的对照：Project Zero 的《Fuzzers vs. AI》在 V8 上比较 BigSleep 与 Fuzzilli，可行动漏洞是 45 比 37（大致打平），但**重叠率只有约 25%**。含义很直接：**AI 与 fuzzer 各自能发现对方 75% 发现不了的问题，不能用 AI 替换 fuzz，要两条都跑。**

另一头是能力天花板的证据：SEC-bench（arXiv 2506.11791，200 个真实 CVE）上，主流 agent 的 PoC 生成成功率上限 18%、修补成功率上限 34%，而同类模型在 SWE-bench 上超过 60%——通用编码 benchmark 的高分不能外推到安全任务。工业侧的合理形态是 Meta 的 TestGen-LLM 那套：LLM 只生成候选，必须通过一串与模型无关的确定性过滤器（能编译、能稳定通过、确实提升覆盖率）才进人工审查，最终 73% 的建议被接受上线。

### 4. 不推荐清单

对 1–3 人的库团队，以下做法是负收益：自建公开漏洞赏金（HackerOne 的 Internet Bug Bounty 在 2026-05-18 把关键漏洞赏金从 9,250 美元砍到 2,257 美元、降幅 75.6%，并暂停收新提交；AI 生成报告还在淹没 triage）、把 Scorecard 分数当质量 KPI、追求 100% 覆盖率、自建 fuzz 集群（ClusterFuzzLite 免费且更成熟）、为 40 个模块画完整 DFD（库没有网络边界，产出的威胁清单八成是"调用方传了坏参数"）、以及"AI 全自动 review 并合并"（ICSE 2025 的生产实测显示自动审查意见处理率 73.8%，但 PR 平均关闭时间从 5 小时 52 分拉长到 8 小时 20 分）。

## 六、横向对比

| 方法 | 首次见效 | 误报/噪音 | 主要抓什么 | 仓颉可行性 | 形态 |
|---|---|---|---|---|---|
| 导出符号白名单 + 加固基线 | 当天（0.5 人日） | 近零 | 意外导出、符号插入面、RPATH 劫持、调试信息泄漏 | 直接可用（产物是 ELF） | 常态化门禁 |
| 依赖/SBOM/SCA | 当天（0.5 人日） | 低（可加 VEX 降噪） | 已知 CVE、许可证冲突、工具链漂移 | 直接可用（对象换成镜像+工具链+NEEDED） | 常态化 |
| 密钥扫描 | 30 分钟 | 中（precision 约 46%） | 误提交凭据、示例里的真 key | 直接可用 | 常态化 |
| 许可证扫描 | 当天 | 低（风险在漏报） | GPL/AGPL 传染、LGPL 静态链接 | 直接可用（需自定义头部规则） | 发布前 |
| 属性测试 + 外部生成回放 | 3–5 人日 | 极低（性质违反即真） | 往返、幂等、篡改必败、栈溢出、挂起 | 需薄壳（Python 生成 → JSON → `stdx.unittest.data`） | 常态化 |
| 状态机 + pairwise | 1–2 人日 | 极低 | 池借还、缓存淘汰、非法转移、配置交互 | 直接可用（手写 100–200 行） | 常态化 |
| 池代际校验 + LD_PRELOAD + mini-soak | 半天 | 低 | 重复归还、借出后使用、FD/malloc 泄漏 | 直接可用 | 常态化 |
| 覆盖引导 fuzz | 5–8 人日 | 低（崩溃即真） | 解析器越界、深递归、超时、未捕获异常 | 受限（仅 Linux/macOS、无 ASan、覆盖率只对可执行程序） | nightly |
| 并发模型验证（loom/shuttle） | 2–3 人日 | 中（只覆盖建模原语） | 双检锁、丢失唤醒、check-then-act | 需薄壳（Rust 等价模型） | 一次性+回归 |
| 确定性模拟（mini-DST） | 2–4 周 | 低 | 时钟回拨、定时器重入、关闭顺序竞态 | 需自建（六件抽象） | 一次性建设 |
| 故障注入（可替换边界 + failpoint） | 1 人日 | 低 | 磁盘满、连接重置、DNS 超时 | 直接可用 | 常态化 |
| SAST（CodeQL/Semgrep） | 1–2 人日 | 高（需基线+分诊） | 污点流、危险 API 误用、硬编码密钥 | 薄壳或等价替代（Semgrep generic 扫 `.cj` 原文） | 差量门禁 |
| 变异测试 | 3–5 人日 | 高（等价变异体） | 断言盲区（pseudo-tested） | 无工具，不建议 | 仅 nightly/diff |
| LLM 审查 | 半天 | 中高（机械类可用） | 机械类缺陷、遗漏的资源释放 | 可直接用 | 初筛 + 人审 |
| 形式化验证（TLA+/Kani） | 2–4 周 | 极低（但规格写错则全绿） | 并发协议、纯函数边界 | 需重写等价模型 | 单点试点 |

## 七、按缺陷类别重排：并发安全、内存安全与 0day

第六节的排序是按"方法"排的，排期时更常用的是按"问题类型"排。这一节把同一批手段重新切一遍，但先要说清一件事：**这三项不在同一个维度上**。并发安全与内存安全是按根因划分的缺陷类别；0day 是按披露状态划分的标签——一个 0day 完全可能同时是并发安全缺陷或内存安全缺陷，也可能什么都不是（纯逻辑漏洞）。把三者并列的直接后果是"上 fuzz 防 0day"这类错误配方：fuzz 提高的是单位时间覆盖的输入空间，而 0day 描述的是"外界尚不知晓"这一时间属性。

### 并发安全：人眼最不可靠，机器最有效

竞态的成立条件是"某个特定交错"，而读代码时人脑默认串行执行。审查能看出的是模式化的东西（双检锁没加屏障、锁外修改共享状态），对 check-then-act 窗口、丢失唤醒、组合原子性几乎无能为力。机器有效的路径只有一条：让交错可控。

三条具体路径按成本排：不变量断言加并发压力（半天，专治 race detector 抓不到的逻辑原子性违反）；调度枚举 loom/shuttle（2–3 人日，把偶发变必现）；确定性模拟（2–4 周，同 seed 逐字节回放）。

必须记住三条假阴性：TSan 只报实际执行到的交错；loom 只覆盖被建模的原语，用了 FFI 的 pthread 锁就测不到；压力测试只覆盖"跑到的"交错。所以把协议抽成 Rust 等价模型跑 loom，得到的是"协议对"而不是"实现对"的证据。

对 fountain 的落点：连接池借还、缓存淘汰、定时器重入这三处，加一只代际计数器加三条不变量，比上任何检测工具都便宜。

### 内存安全：GC 把它压缩到 FFI 边界那 1%

仓颉有 GC，越界访问按语言规范抛异常而不是踩内存，传统 C 库的堆溢出、UAF、双重释放基本被语言层消掉。残余风险只出现在主动放弃这层保护的地方：`acquireArrayRawData`/`releaseArrayRawData` 这类原生内存窗口、`LibC.malloc/free`、C 结构体布局与生命周期、以及 C 侧回调持有仓颉对象却不在 GC 根集里。

所以资源要极度倾斜：先用 grep 把 FFI 边界点清全（半天），只对这几处上手段。GWP-Asan 是官方现成的，`cjEnableGwpAsan` 默认每 5000 次 `acquireArrayRawData` 采样一次，打开就能重跑全量单测，零代码改动；再往外是 sanitizer 变体 SDK 与"C 宿主 + dlopen + Valgrind"。

还有一类会被误分类的：池化对象的逻辑生命周期。对象归还后又被使用，内存本身合法（GC 尚未回收），语义上等价于 use-after-free，ASan 抓不到，只有代际校验加毒化能抓。

顺带一个容易走反的方向：整数溢出在仓颉默认 throwing，长度乘法溢出不会静默变成小 buffer 分配（那才是堆溢出的前奏），而是抛异常。所以不要用 `--int-overflow=wrapping` 去"规避崩溃"——那只是把可检测的错误变成不可检测的错误，同时把溢出变成拒绝服务面。

### 0day：不是方法，是三个可测量量的乘积

没有工具"发现 0day"，工具只发现缺陷，缺陷恰好未被披露时才被叫 0day。可控制的只有三个量：缺陷引入率、缺陷驻留时间、单位时间能覆盖的输入与状态空间。

口径要准：OSS-Fuzz 独立研究（44,102 个 issue）显示缺陷从引入到被发现中位 324 天，47% 在项目接入 fuzz 之前就存在，只有 9.2% 最终对应 CVE——能被叫 0day 的是极小子集，长期驻留的低危缺陷才是常态。AIxCC 2025 决赛的 86% 发现率建立在"给定项目 + 测试套件 + 已知存在注入漏洞"之上，不能外推为冷启动能力；Big Sleep 在 SQLite 找到那个下溢，靠的是拿一个已修的同类 bug 做变体分析。

因此缩短驻留时间的组合是四件：收敛攻击面（导出白名单、砍掉不用的功能，减少入口比增加检测更有效且是一次性收益）；持续 fuzz（时间维度，不是一次性扫描）；变体分析（每修一个缺陷回头搜同类模式，人工能做、工具做不了）；依赖治理（别人的 0day 到你这儿是 1day，SBOM 加版本订阅能压到小时级）。

### 三类问题的资源分配

| 类别 | 最有效手段 | 关键假阴性 | 本仓库最小动作 | 不值得投入的 |
|---|---|---|---|---|
| 并发安全 | 不变量断言 + 调度枚举 + 确定性模拟 | TSan 不报未走到的交错；loom 不覆盖未建模原语 | 池代际 + 三条不变量（1 天）→ mini-DST（1 月） | 逐行读并发代码找竞态 |
| 内存安全 | GWP-Asan / sanitizer / 代际毒化 | GC 堆内部与逻辑泄漏看不到；池复用不算内存错误 | FFI 边界清点（0.5 天）+ GWP-Asan 重跑（1 小时）+ sanitizer SDK 实测（1 天） | 全库扫内存错误 |
| 0day | 攻击面收敛 + 持续 fuzz + 变体分析 + 依赖治理 | 受控条件命中率不等于冷启动能力 | 导出收敛（0.5 天）+ SBOM（0.5 天）+ nightly fuzz（1 周接入） | 买"0day 检测"工具、自建赏金 |

建议的精力分配约为并发四成、0day 四成、内存两成。理由不是三类问题数量相等，而是：并发安全的机器手段对人工审查是碾压式优势；0day 的收益主要来自减少暴露面与拉长时间窗，这两件恰好便宜；内存安全因为 GC 的语言级保障，投入上限被 FFI 边界的规模卡死，多投是浪费。

## 八、fountain 的 30/60/90 天

下面这条路线已按上一节的精力分配排过序：第一周全是零误报类，第二个月才碰并发与 fuzz。

第一周（约 3 人日，全部零误报类）：建 `expected_api.txt` 白名单并对每个 `.so` 做 `nm -D` diff，同时把 `readelf -d` 的 RPATH、`readelf -S` 的 `.debug_*`、`checksec` 四项并进同一个脚本；gitleaks 接 pre-commit 并全历史扫一遍；`cjlint` 与 `cjc` 告警各存一份基线快照，门禁改成"新增为 0"；确认 `--int-overflow` 在所有构建配置里都是 `throwing`；用 `cjGwAsan`（Linux 环境）重跑一次全量 `cjpm test`。这一周的目标不是"修 bug"，而是**拿到四条可信的基线数字**。

第二到四周（约 5 人日）：把 `cjlint` 里 `G.SEC.01`、`G.FIO.01`、`FFI.C.7`、`G.ERR.*`、`G.CHK.*` 单独提级并逐条看存量；写 Semgrep generic 规则扫 `.cj` 原文（危险 FFI 调用模式、长度计算、日志打印敏感字段）；做属性测试三件套（JSON 往返加畸形输入、JWT 篡改必败、Duration/Version 对称），Python 侧生成、JSON 落盘、仓颉侧回放；在 WSL 里装 stdx 与 sanitizer 变体 SDK，实测 `--sanitize` 是否存在。

第二个月（约 8 人日）：池化对象代际校验加毒化，跑现有单测；LD_PRELOAD 观测器加两小时 mini-soak，看三条曲线斜率；`stdx.fuzz` 在 WSL 里做两个 target（JSON、URL/JWT），夜间跑 30 分钟；dogfood 闸门——每个 PR 用新库源码构建 fdemo 与一个真实消费方；把 `docs/review` 的审查清单里"可机器化"的条目逐条转成检查脚本。

第三个月（约 10 人日）：mini-DST 只包 cron/ticktock、连接池、缓存三件，验收标准是"同 seed 日志逐字节相同 + 复现一个真实历史 bug"；并发协议用 Rust 模型跑 loom；接上缺陷逃逸分析的四字段；按逃逸分析的统计结果决定第四季度加码哪一项。

## 九、局限

本次研究有三处证据缺口，需要在使用结论时打折。第一，微信公众号检索通道失效：`sogou_search.py` 对"模糊测试""AI"等关键词在多个时间窗口下均返回"未找到结果"，因此中文来源改用网络检索的社区文章替代，未能取得公众号一手实践。第二，`--sanitize=address|thread` 的可用性存在文档冲突：本机 1.3.0 的 `cjc --help` 未列出，但 release 资产里确有 `-sanitizer` 变体包，需实测后才能确认，本报告按"可能存在、需验证"处理。第三，部分数字属于厂商口径而非独立复现，包括 OSS-Fuzz 的累计统计（官方只公布发现量，未公布修复率）、Antithesis 的效果宣称、以及各家 AI 代码审查的解决率（指标定义是"评论是否在合并前被处理"，且用 LLM 当裁判）。所有 FPR 数字不可跨基准比较——OWASP Benchmark 的诱饵设计会推高误报、Juliet 的单一 CWE 设计会推高精度，把两类数字放进一张排名表是方法论错误。

## 参考文献

1. [Google Tricorder 论文（每日 3.1 万快照/9.3 万结果、多数不展示）](https://storage.googleapis.com/pub-tools-public-publication-data/pdf/3198e114c4b70702b27e6d88de2c92734c9ac4c0.pdf)
2. [Google 静态分析工具的经验教训（10% 有效误报率阈值与 kill switch）](https://www.plagym.com/news/715.html)
3. [控制符号可见性（Android NDK 官方，version script 作为 API 出口清单）](https://developer.android.com/ndk/guides/symbol-visibility?hl=zh-cn)
4. [ELF 中 RPATH 与 RUNPATH 的优先级与库劫持风险](https://huc0day.blog.csdn.net/article/details/151018464)
5. [xz-utils 后门 CVE-2024-3094 分析（tarball ≠ Git 的关键结论）](https://blog.nsfocus.net/?p=31754)
6. [360 漏洞研究院：CVE-2024-3094 深度分析（IFUNC 劫持与生效条件）](https://cn-sec.com/archives/2623827.html)
7. [OSV.dev 官方（commit/版本精确匹配与 OSV schema）](https://osv.dev/)
8. [OpenSSF Scorecard 检查清单与权重](https://blog.gitcode.com/57ed98996f410a5d7bf0928f2fe747d1.html)
9. [Scorecard 预测力实证（arXiv 2210.14884，R² 9%–12%）](https://arxiv.deeppaper.ai/papers/2502.07395v2/similar?locale=zh-CN)
10. [Scorecard 与漏洞数的因果分析（arXiv 2504.14026）](https://arxiv.deeppaper.ai/papers/2504.14026v1?locale=zh-CN)
11. [Secret detection 工具横向实证（arXiv 2307.00714，gitleaks precision 46%/recall 88%）](https://arxiv.org/abs/2307.00714)
12. [gitleaks / trufflehog / detect-secrets 横评（2026）](https://www.freebuf.com/articles/others-articles/489209.html)
13. [ScanCode Toolkit 官方仓库](https://github.com/nexB/scancode-toolkit)
14. [许可证合规的三类结构性漏报（代码片段/静态链接/运行时加载）](https://www.in-com.com/zh-TW/blog/license-compliance-auditing-via-dependency-analysis)
15. [OSS-Fuzz 官方统计（1,000+ 项目 / 13,000+ 漏洞 / 50,000+ 缺陷，截至 2025-05）](https://google.github.io/oss-fuzz/)
16. [OSS-Fuzz 缺陷历史实证（arXiv 2305.11433，中位 324 天、9.2% 有 CVE、47% 早于接入）](https://arxiv.org/pdf/2305.11433)
17. [仓颉 stdx fuzz 包总览（不支持 Windows）](https://docs.cangjie-lang.cn/docs/0.53.18/libs/fuzz/fuzz/fuzz_package_overview.html)
18. [仓颉 cjc 编译选项（`--coverage` 仅 -O0 且仅可执行程序、`--int-overflow` 默认 throwing）](https://docs.cangjie-lang.cn/docs/1.3.0/dev-guide/source_zh_cn/Appendix/compile_options.html)
19. [仓颉 cjlint 官方手册（规则清单与三层抑制）](https://docs.cangjie-lang.cn/docs/1.0.1/tools/source_zh_cn/tools/cjlint_manual.html)
20. [仓颉 runtime 环境变量（GWP-Asan）](https://docs.cangjie-lang.cn/docs/1.0.5/dev-guide/source_zh_cn/Appendix/runtime_env.html)
21. [变异测试工业实测（12 秒基线 → 13min/37min/4h01m，14% pseudo-tested）](https://quashbugs.com/blog/mutation-testing-what-it-is-and-why-it-matters)
22. [Google 变异测试规模化实践（IEEE TSE 2021，中位 7 个变异体/87.5% killed）](https://web.eecs.umich.edu/~weimerw/2021-481F/readings/mutation-google.pdf)
23. [NIST 组合测试（9 系统 29–82%/47–97%/89–99%）](https://ws680.nist.gov/publication/get_pdf.cfm?pub_id=152162)
24. [FoundationDB 确定性模拟（SIGMOD'21，BUGGIFY 与 swarm testing）](https://www.foundationdb.org/files/fdb-paper.pdf)
25. [pingcap/failpoint 源码分析（AST 重写、零开销、不进发布二进制）](https://wqvoon.github.io/2023/02/10/failpoint)
26. [ICPC 2024 编译器告警实证（127 个项目，`-Wall` 单独几乎无益）](https://research.chalmers.se/publication/541819/file/541819_Fulltext.pdf)
27. [Trail of Bits：用 CodeQL 收敛 OpenVPN2 的 2,500 条告警（2,698/2,422 → 20 → 0 可利用）](https://blog.trailofbits.com/2025/09/25/taming-2500-compiler-warnings-with-codeql-an-openvpn2-case-study)
28. [DARPA AIxCC 官方结果（2025-08-08，54/63 发现、43 修补、18 个真实 0-day、$152/任务）](https://www.darpa.mil/news/2025/aixcc-results)
29. [Project Zero：From Naptime to Big Sleep（2024-11-01，SQLite 与 150 CPU·小时 AFL 对照）](https://googleprojectzero.blogspot.com/2024/10/from-naptime-to-big-sleep.html)
30. [Project Zero：Fuzzers vs. AI 转述（2026-10-27，45 vs 37、重叠 25%）](https://news.lavx.hu/zh-Hans/article/gu-ge-de-ai-lou-dong-lie-shou-zai-chrome-javascript-yin-qing-shang-de-fa-xian-shu-liang-xian-yi-yu-mo-hu-ce-shi-gong-ju-chi-ping)
31. [SEC-bench（arXiv 2506.11791，PoC 18%、patch 34%）](https://arxiv.deeppaper.ai/papers/2506.11791v1?locale=zh-CN)
32. [Meta TestGen-LLM（arXiv 2402.09171，75%/57%/25% 三级过滤）](https://arxiv.deeppaper.ai/papers/2402.09171v1?locale=zh-CN)
33. [ICSE 2025《Automated Code Review In Practice》（73.8% resolved、PR 关闭时间 +2.5h）](https://sheng.page/posts/ai-code-review-cost-benefit)
34. [HackerOne IBB 赏金下调 75–88% 并暂停（2026-05-18）](https://www.cioage.com/article/844272.html)
35. [NASA JPL Power of 10 规则 10（最严格告警级别 + 零告警）](https://news.qq.com/rain/a/20250319A07QYO00)
