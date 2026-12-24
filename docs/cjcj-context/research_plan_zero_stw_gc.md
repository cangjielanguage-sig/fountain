# 研究计划：跨语言是否存在「真正零 STW」的 GC

## 问题拆解
用户问：综合考虑各种编程语言（包括 Mojo、.NET、JVM），有没有真正的零 STW GC？
需要区分三层：
1. 定义层：什么是「STW」？「零 STW」是指「从未暂停所有 mutator 线程」，还是「无长时间全局停顿」「无整轮回收 STW」「pauseless / wait-free」？
2. 语言/运行时层：
   - JVM：HotSpot G1/ZGC（含分代 ZGC）/Shenandoah、Azul C4、GraalVM、Epsilon；各收集器的 STW 阶段与停顿上限/实测数据。
   - .NET：CoreCLR GC（workstation/server、Background GC、.NET 8/9/10 新特性，如 DATAS、regions）、NativeAOT；STW 阶段。
   - Mojo：是否有 tracing GC？其内存模型是 ownership/borrowing + 值语义/引用计数还是运行时 GC？
   - 其他语言：Go（含 Green Tea GC）、Rust（无 GC/所有权，可选 rc/GC crate）、Swift（ARC）、Python（引用计数 + 循环 GC，free-threaded）、JavaScript/V8（Orinoco）、Dart、Ruby、Erlang/BEAM、OCaml 5、Haskell/GHC、Kotlin/Native、C/C++（Boehm 等）。
3. 理论/实践层：是否存在真正零全局暂停的 tracing GC（如 Azul C4 "pauseless"、Schism、Stopless、wait-free/real-time GC）；业界宣称与实现的差距；「零 STW」在 GC 领域是否是可达到的工程属性，或只能做到「亚毫秒级/有界/无整轮 STW」。

## 查询类型
Breadth-first（跨多个生态横向对比）+ 每个生态内的 depth 核查。最终需要给出清晰结论：严格意义上有没有？接近零 STW 的方案有哪些？各自代价是什么？

## 信息检索策略
- WebSearch/WebFetch：各官方文档、JEP、.NET 官方博客/文档、Mojo 文档、Go GC 指南、Azul 官方资料、学术论文（Stopless/Schism/C4/ZGC 论文）、2025-2026 最新版本信息。
- 必须使用 `wechat-article-search` 技能检索微信公众号文章（带时间参数：--time-range 2025-01-01 2026-12-23 或 --days 730），关键词「ZGC 停顿」「零 STW GC」「Azul C4」「可暂停 GC / pauseless GC」「Mojo 内存管理」；若搜狗无结果如实记录。
- 交叉核对：官方声明 vs 文档中的「pause」数值 vs 学术/第三方分析；以可验证的一手资料优先。

## 子任务分配（4 个并行 subagent + 主研究员自查）
1. `jvm-gc`：JVM 生态各收集器 STW 阶段与停顿数据，是否零 STW。
2. `dotnet-gc`：.NET CoreCLR 各 GC 模式的 STW 行为与最新进展。
3. `mojo-other`：Mojo 内存模型（有无 GC）与其他主流语言 GC/暂停模型。
4. `theory-claims`：零 STW 的理论可行性、Azul C4/Stopless/Schism 等「pauseless/stopless」方案、宣称与实现差距。
5. 主研究员：本地已有结论（仓颉）作为对照；执行微信公众号检索；汇总与最终报告。

## 交付物
- 研究计划：`research_plan_zero_stw_gc.md`
- 最终报告：`research_report_zero_stw_gc.md`（写入当前工作目录，含可点击 References）
