# 研究计划：代码审查与渗透测试之外，快速发现工具库 BUG 与安全问题的方法

## 一、问题界定

用户已具备两类手段的成果：
- `docs/review/` —— 人工代码审查（f_base / f_cache / f_pool / f_orm 等逐模块审查）
- `docs/penetration_testing/` —— 渗透测试（定义、流程、边界、合规）

本次要回答的是**第三类及以后**的手段：在「不依赖人肉逐行读代码」「不依赖部署一个可攻击的服务」的前提下，如何**低成本、可自动化、可重复**地发现库级缺陷（正确性 BUG 与安全弱点）。

被测对象的特殊性（决定了方法取舍）：
1. 它是**库**不是服务：没有 `main`、没有 HTTP 入口，攻击面是**公共 API + FFI 边界 + 反序列化入口 + 依赖链**。
2. 它是**多模块工作区**（40+ 个 `f_*` 模块），单模块修复成本低，但横向铺开成本高 → 需要「一次接入、全仓复用」的方法。
3. 语言生态是**仓颉**：主流工具（CodeQL / AFL++ / sanitizers / cargo-mutants）大多不直接支持，必须回答「哪些能借壳用、哪些要自己写薄壳、哪些只能等价替代」。
4. 团队已有 `cjpm test` / `cjlint` / benchmark 基础设施，方法应尽量叠加在既有流水线上，而不是另起一套。

## 二、查询类型判定

**Depth-first 为主 + 局部 breadth**：核心问题只有一个（「还有哪些方法」），但需要从四个互相独立的学科视角切入，且每个视角都要给出「成本—收益」判断才能回答「方便快速」这个限定词。因此按 4 条并行研究流拆分，最后做统一的 ROI 排序与落地路线图。

## 三、四条研究流

### 流 A：静态与供应链（不写用例就能发现）
覆盖：SAST（CodeQL / Semgrep / Infer / Clang Static Analyzer / Coverity / SonarQube / PVS-Studio / cppcheck）、规则集（CWE Top 25、OWASP ASVS）、符号执行与有界模型检验（KLEE / angr / CBMC / Kani / MIRAI）、抽象解释、类型与契约（refinement types、DbC）、编译器告警治理（`-Wall -Wextra`、`/analyze`、clippy、go vet、cjlint）、依赖与供应链（OSV-Scanner / Trivy / Dependabot / Renovate / SBOM / OpenSSF Scorecard / SLSA / 依赖混淆与 typosquatting）、密钥扫描（gitleaks / trufflehog）、许可证合规。
关键问题：哪些能在「零测试代码」前提下产出真实缺陷？误报率量级？CI 耗时？

### 流 B：动态测试的自动化形态
覆盖：覆盖引导模糊测试（AFL++ / libFuzzer / honggfuzz / OSS-Fuzz / ClusterFuzzLite / cargo-fuzz / `go test -fuzz` / Jazzer / Atheris）、结构感知与文法 fuzzing、API/协议 fuzzing（RESTler / Schemathesis / boofuzz）、属性测试与 shrinking（QuickCheck / Hypothesis / proptest / fast-check）、变异测试（PIT / Stryker / mutmut / cargo-mutants）、差分与蜕变测试、模型/状态机测试、组合测试（pairwise / PICT）、覆盖率盲区与测试增强。
关键问题：库没有入口，fuzz harness 怎么写才不亏？属性测试的 oracle 从哪来？变异测试能不能当「测试质量度量」用在 CI？

### 流 C：运行期检测、并发与故障注入
覆盖：sanitizers（ASan / UBSan / MSan / TSan / LSan）、Valgrind、Miri、Go race detector、loom / shuttle / relacy、Jepsen、确定性模拟测试（FoundationDB 式、Antithesis、madsim、turmoil）、压力与长稳（soak）、故障注入（failpoint / ChaosBlade / Toxiproxy / Pumba）、资源泄漏与句柄耗尽、以性能回归作为缺陷信号、形式化验证（TLA+ / Kani / CBMC / Frama-C）的真实成本。
关键问题：库没有部署环境，如何做「故障注入」？（依赖抽象 + 可替换时钟/文件系统/网络）

### 流 D：工程流程与外部力量
覆盖：dogfooding（自己先用）、真实项目集成测试、OSS-Fuzz 式社区托管、众测与漏洞赏金、威胁建模（STRIDE / 攻击树 / 数据流图）、攻击面分析、依赖版本与 CVE 订阅、发布门禁与可复现构建、OpenSSF Scorecard / CII Best Practices、事件复盘反哺、AI 辅助缺陷发现（LLM 静态扫描、OSS-Fuzz-gen、Google Big Sleep、DARPA AIxCC 2025）。
关键问题：哪些是「一次性投入、长期收益」？哪些只是活动而非机制？

## 四、检索策略

1. 英文一手来源优先：工具官方文档、论文（USENIX Security / ICSE / FSE / NDSS）、CVE/NVD 记录、Google/Microsoft/Meta 工程博客、OSS-Fuzz 统计页、OpenSSF 项目页。
2. 中文来源补充工程实践与成本口径：必须调用 `wechat-article-search` 技能（`sogou_search.py`），关键词组合如下，并**带时间参数**（`--days 365`，重要主题用 `--days 180` 复核时效）：
   - `模糊测试 实践`
   - `变异测试 覆盖率`
   - `静态代码分析 SAST 落地`
   - `供应链安全 SBOM`
   - `并发 死锁 检测`
   - `LLM 挖漏洞`
   时间范围：2024-01-01 至今（工具生态变化快，2 年以上文章仅作背景）。
3. 中文结果与英文结果交叉验证：工具能力以官方文档为准，成本/收益口径以中文实践文与厂商 benchmark 互为校验；冲突时以「可复现的实验数据 > 厂商宣称 > 博客体感」排序。
4. 每条方法必须落到「对仓颉库的可行形态」：直接可用 / 需薄壳（如 C ABI 导出后跑 AFL）/ 仅等价替代（如用 `cjlint` + 自写规则替代 CodeQL 查询）。

## 五、交付物

1. 一份中文研究报告（`docs/library_bug_discovery/research_report_library_bug_discovery.md`），结构：
   - 摘要（3-5 句，直接给结论：先上哪三样）
   - 方法全景与分类（按「投入成本 × 发现能力」二维定位）
   - 四类方法逐一展开，每类给：原理、能抓的缺陷类型（举本仓库可能的真实形态）、接入成本、误报/噪声、代表工具与数据
   - 横向对比表（成本 / 首次见效时间 / 发现缺陷类型 / 仓颉可行性）
   - 针对 fountain 的 30/60/90 天落地路线（含 `cjlint`、`cjpm test`、FFI 边界的具体接法）
   - 局限说明与不推荐的做法
   - 参考文献（可点击链接）
2. 不重复渗透测试报告已覆盖的内容（攻击流程、合规边界），只在「与渗透测试如何互补」处一句话带过。

## 六、约束

- 拒绝「多写测试」「加强培训」这类无法验证的空话，每条建议必须可落到命令、配置或流水线步骤。
- 数字必须带口径（哪一年、哪个项目、样本量），无法核实的不写。
- 明确标注哪些结论是厂商宣称、哪些是第三方复现。
