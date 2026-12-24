# 有没有真正的「零 STW」GC：JVM、.NET、Mojo 与主流语言横向调查

## 摘要

如果「零 STW」严格定义为「垃圾回收期间从不暂停所有应用线程」，那么在当今生产级、使用 tracing GC 的主流运行时里**没有真正的零 STW GC**。最接近这一目标的是采用读屏障（load barrier / LVB）与并发搬移的收集器：HotSpot 分代 ZGC 把暂停压到微秒级、官方目标是不超过 1 毫秒，但每个周期仍有 Mark Start、Mark End、Relocate Start 等短暂停顿；Shenandoah 也仍需暂停应用线程扫描和更新根；Azul C4 官方称「pauseless」，但其自家文档也承认「消灭了几乎所有 STW 停顿」，仍会短暂停线程扫描根。.NET 的 GC 明确存在 STW：前台 GC（Gen0/Gen1）会挂起所有托管线程，Background GC 只对 Gen2 并发。Mojo 根本没有 tracing GC，采用所有权/借用与编译器插入的 ASAP 销毁，所以不存在「GC STW」，但也不属于「零 STW GC」。其他语言中，Rust、Swift 同样不使用 tracing GC；Go、V8、Python、Dart、OCaml 5 等仍存在 safepoint/STW 阶段；Erlang/BEAM 因每进程独立堆而没有全局 STW，但单个进程回收时自身仍暂停。学术界（Stopless、Schism 等）证明过无 STW 算法在原理上可行，但依赖强同步与读屏障，吞吐/碎片代价大，未成为生产主流。

## 一、判定标准：什么才算「零 STW」

讨论这个问题前必须区分几种常见口径。第一，**整轮 STW**：一次 GC 从头到尾冻结所有应用线程，停顿随堆大小和存活对象数增长，这是 CMS、G1、传统 .NET GC、MRI Ruby 等收集器的模型。第二，**无长 STW / 并发 GC**：标记、清扫、对象搬移大部分与 mutator 并发，只在阶段切换、根快照、再标记等极短窗口暂停所有线程；ZGC、Shenandoah、Azul C4、仓颉 WGC 都属于这一档。第三，**pauseless / stopless**：厂商或论文宣称收集过程没有全局暂停，但需要审视其说的是「没有长暂停」「几乎消灭暂停」还是「严格零暂停」。第四，**没有 tracing GC**：通过所有权/借用（Rust、Mojo）或引用计数（Swift ARC）管理内存，不存在 GC 的全局停顿，但这不等于拥有一个「零 STW GC」。第五，**不回收内存**：例如 JVM 的 Epsilon GC（no-op）不做任何回收，自然没有 GC 停顿，但这只是性能测试用的空实现，不是通用 GC 方案。

业界几乎不用「zero STW」作为正式指标；更常见的正式承诺是「停顿与堆大小无关」「停顿不超过 X 毫秒」。一旦看到「无 STW」的宣传，必须追问它是否仍存在根扫描 safepoint、再标记或压缩阶段的短暂全局暂停。

## 二、JVM 生态：最接近零 STW，但仍不是零

HotSpot 的 G1 是默认收集器，它的并发标记可以后台执行，但 Young/Mixed GC 的存活对象复制（Evacuation）、Remark、Cleanup 以及 Full GC 都是 STW，停顿通常从毫秒级到数百毫秒，随堆和存活对象数增长。CMS 的年轻代复制和 old 代碎片问题也类似；这两者是低停顿改造前的基线。

ZGC 是低停顿路线的代表。其 JEP 333/439 明确设计目标是「Pause times should not exceed 1 millisecond」，JEP 439 进一步说明 ZGC「把大部分工作放在应用线程运行时完成，只短暂暂停它们」「暂停时间以微秒计」。JDK 21 推出分代 ZGC（JEP 439），JDK 23 起默认启用（JEP 474），JDK 24 移除了非分代模式（JEP 490），JDK 25 为当前 LTS。实现上，ZGC 用染色指针 + 读屏障 + 并发重定位，JEP 376（JDK 16）把线程栈处理也并发化，所以常规暂停仅剩 Mark Start、Mark End、Relocate Start 等握手动作；按 JDK 25 分代实现，Minor 周期有 3 处 STW、Major 有 5 处，单次常见为数十微秒到零点几毫秒，取决于根数量而非堆大小（第三方 JDK 25 实测日志中典型 0.001–0.03 ms，个别离群值约 1.8 ms）。但「ZGC 完全没有 STW」是常见误解：官方 JEP 从未这样宣传，它仍然需要暂停应用线程做根快照与阶段同步；另外当分配速率超过回收速率时还会出现 Allocation Stall（分配线程被挂起等待），这不算 GC 停顿却同样影响尾延迟。

Shenandoah 走的是另一条并发压缩路线：每个对象增加转发指针（Brooks pointer 类间接层），标记与压缩并发进行。JEP 189 原文写明「我们只需要暂停 Java 线程足够久以扫描线程栈、找到并更新对象图的根」，停顿与堆大小无关但并非为零；后续分代 Shenandoah 同样保留初始标记、最终标记与撤离阶段的 safepoint。

Azul Platform Prime 的 C4（Continuously Concurrent Compacting Collector）是最接近「pauseless」宣称的生产收集器。它使用 Loaded Value Barrier（LVB）自愈读屏障，支持并发标记、并发重定位/压缩和并发重映射，官方文档称其为「唯一经过长期验证的、生产级的分代 pauseless 垃圾收集器」，并说四阶段并发执行「消除了几乎所有 stop-the-world 停顿（eliminates almost all stop-the-world pauses）」，同一页面又说「通过 LVB，Zing 的 C4 收集器实现了 pauseless 运行（achieves pauseless operation）」。但 Azul 自己的技术资料保留了限定：其对比文章写道「这些收集器仍会短暂停止你的线程，主要是在扫描线程栈等根时（These collectors still stop your threads briefly, mostly to scan roots like thread stacks）」；Azul 支持文档说明 Zing 存在与堆大小无关的短暂「阶段切换同步步骤（short synchronization steps for phase transitions）」，通常不超过个位数毫秒，给出的监控样例为 50% 停顿 <0.2 ms、95% <3.4 ms、99% <3.5 ms、最大 <16 ms；Azul 的 GC 日志文档也写明，并发模式下每种 GC 类型有四个 pause（`NewGC_pause1` 到 `pause4`）。可见 C4 的「pauseless」指没有随堆/存活集增长的整轮暂停、不会退化为全局停止压缩，而不是物理意义上的零暂停：它仍保留极短的根扫描/阶段同步停顿，且 JVM 层面的 safepoint（去优化、类重定义等）也会短暂停止线程。因此 C4 属于「无长暂停、极短同步停顿」，是生产界最接近零 STW 的实现，但严格说不是零 STW。

Epsilon 是 JVM 的 no-op 收集器：它只分配内存、不做回收，因此没有 GC 暂停；一旦堆用完就 OOM。它常用于性能基准隔离 GC 影响，不能算「零 STW GC」。

## 三、.NET：明确存在 STW，Background GC 不等于零停顿

.NET（CoreCLR）的 GC 是分代、追踪、压缩式收集器，通过挂起（suspension）让托管线程到达安全点。微软官方文档写明：**临时代（Gen0/Gen1）的收集不能并发**，发生前台 GC（foreground GC）时「所有托管线程都被挂起（all managed threads are suspended）」；Background GC 只是在 Gen2 并发收集期间允许并发的临时代收集穿插执行，它是默认开启的 Gen2 并发模式，但一旦触发前台 GC，后台收集会暂停自己、等所有用户线程被挂起后再做 Gen0/Gen1 回收。Server GC 与 Workstation GC 只是线程/堆组织不同；.NET 10 引入的 DATAS（Dynamic Adaptation to Application Sizes）根据负载动态调整堆数量以降低内存占用，并不改变 STW 模型。NativeAOT 也运行在同一套 .NET GC 实现之上。因此 .NET 不存在「零 STW GC」；它的优化方向是降低后台 GC 占比、缩短 Gen0/Gen1 和阻塞式 Gen2 压缩的停顿。

## 四、Mojo：没有 GC，所以谈不上「零 STW GC」

Mojo 的官方文档（Introduction to ownership / lifetimes）给出的内存模型是**所有权与借用**：每个值在任一时刻只有一个所有者，编译器通过生命周期检查器（lifetime checker）与 origin 分析插入销毁调用，值的生命周期在最后一次使用时结束（ASAP destruction）；引用如果仍然存活会延长被引用值的生命周期。参数约定区分为借用（默认不可变引用）、可变引用、按值拥有/转移（`var` + `^`）等，值默认是值语义，`String` 采用写时复制（COW），`Pointer`/`OwnedPointer`/`Span` 等非拥有或手动管理类型用于底层操作。官方文档中没有「运行时 tracing GC」或「GC 停顿」的概念，只有编译期所有权检查与确定性析构。

因此 Mojo 更接近 Rust 的路线：不是「实现了一个零 STW 的 GC」，而是「不靠 tracing GC 管理内存」。它避免 GC 的全局暂停，但代价是显式的所有权注解、生命周期与复制/转移语义；并且确定性析构（如递归释放大对象图）或引用计数类共享指针仍可能造成同步开销。把它归入「零 STW GC」是范畴错误。

## 五、其他主流语言横向对比

| 语言/运行时 | 内存管理/GC 模型 | 是否存在全局 STW | 关键事实与来源 |
| --- | --- | --- | --- |
| Go | 并发标记-清除 + 混合写屏障，分代化未改变全局停顿模型 | 有短暂 STW | 官方 GC 指南：Go GC「并非完全 STW」，但存在「mark/sweep 阶段切换时的短暂 STW 暂停」，且「运行中的 goroutine 必须被挂起以扫描根」；停顿主要取决于停止 goroutine 的时间，不随堆大小线性增长 |
| Rust | 所有权/借用，无 tracing GC；Rc/Arc 引用计数可选 | 无 GC STW | 确定性 drop；循环引用需 Weak 打破；析构成本可能集中出现，但不是 GC 停顿 |
| Swift | ARC（引用计数）+ 弱引用/无主引用 | 无 tracing GC STW | 编译器插入 retain/release；循环引用需手动打破；析构/deinit 可能同步执行 |
| Python | 引用计数 + 分代循环 GC；3.14 起支持 free-threaded 构建 | 有 STW | 循环 GC 仍需暂停线程；free-threaded CPython 的 `gc_free_threading.c` 明确包含「stop-the-world tracing phase」；3.14 的增量 GC 因内存压力在 3.14.5 回退为分代实现 |
| JavaScript / V8 | 分代；Orinoco 并行/并发标记、清扫与增量回退 | 有短暂 STW | V8 官方博客：Orinoco 把顺序 STW GC 改造成「大部分并行与并发，带增量回退」；年轻代 Scavenge 与老年代最终化/压缩仍会暂停主线程 |
| Dart | 分代；新生代并行 STW Scavenge，老年代并发标记/清扫、可选压缩 | 有 STW | Dart SDK 文档：scavenge 是 safepoint operation（所有 mutator 停止访问堆）；并发标记开始时的根扫描也是 safepoint operation |
| Ruby (MRI) | 标记-清除/分代/增量标记，带压缩 | 有 STW | MRI 的标记、清除与 `GC.compact` 压缩是全局停顿式；增量标记只缩短而非消除停顿 |
| Erlang / BEAM | 每进程独立小堆，分代半空间复制（Cheney）；大二进制单独引用计数堆 | 无全局 STW，但单进程 GC 时该进程暂停 | 官方 ERTS GC 文档：每进程自己的栈和堆，独立回收；一个进程回收不影响其他进程。调度器在进程 GC 期间执行回收，但不存在全 VM 停顿 |
| OCaml 5 | Domain 并行；每域本地 minor 堆，major 堆并发标记-清除 | 有 STW | OCaml 5 手册：某 domain 耗尽 minor 区域时触发 stop-the-world，所有 domain 并行收集各自 minor 区域；major 循环「每次仍有几次短暂的 stop-the-world 暂停」 |
| Haskell / GHC | 并行复制/分代 GC，非移动 GC 等演进 | 有 STW | GHC 默认 GC 在回收时暂停所有 Haskell 线程（并行执行复制）；并发/非移动实验不改变生产默认模型的 STW 性质 |
| Kotlin/JVM | 同 JVM 收集器 | 取决于 JVM 收集器 | 使用 ZGC 时为微秒级短暂停，使用 G1 时为毫秒级停顿 |
| Kotlin/Native | 非分代追踪式 GC；默认 CMS（并发标记清除），可切回 PMCS | 有 STW 阶段 | 官方文档：标记阶段默认与应用程序线程并发运行（实验性 CMS），但弱引用/根处理与内存分配激增时仍会强制进入 stop-the-world 阶段 |
| C/C++ | 无标准 GC；Boehm 等保守式 GC 可选 | 使用保守 GC 时有 STW | 手动/RAII 管理无 GC 停顿；Boehm GC 为 STW 标记-清除 |

从表中可以看出三种不同答案：Rust、Swift、Mojo 属于「没有 tracing GC」，因此没有 GC 的 STW，但不能称为零 STW GC；Erlang/BEAM 属于「无全局 STW，但每个进程 GC 自身会暂停」；JVM、.NET、Go、V8、Python、Dart、OCaml、GHC、MRI 都属于「有短暂或较长 STW，只是时长和频率不同」。

## 六、理论前沿：无 STW 算法存在，但生产落地有限

学术上确实存在无 STW 的并发实时 GC 设计。代表性工作是 Filip Pizlo 等人的 **Stopless**（ISMM 2007，面向多处理器的并发实时 GC）以及后续的 **Schism** 等；它们通过读屏障、写屏障、细粒度原子同步与并发复制，使 mutator 无需全局停止即可持续运行。Azul 的 C4 则是把「读屏障 + 自愈 + 并发压缩/重映射」工程化到生产 JVM 的典型：LVB 让对象引用在被访问时自愈，理论上不需要为更新所有引用而做全局暂停。但这类方案有共同代价：读屏障给每次引用访问增加开销、并发复制/重映射需要复杂同步与额外内存/转发结构，Stopless/Schism 还面临碎片与吞吐问题，未成为主流运行时默认选择。实时 JVM（如 Metronome、JamaicaVM、RTSJ 体系）提供的是**有界停顿**（按时间片预算执行 GC），而不是零停顿。

从原理上看，只要收集器需要枚举线程栈与寄存器中的根、处理弱引用/类卸载/终结器，并且允许对象移动，就必须在某个时刻让 mutator 与收集器就「对象图快照」达成一致。读屏障和并发栈扫描可以把这种一致性做成细粒度、无需停止线程，但工程复杂度与运行时开销极高；因此生产的「低延迟 GC」普遍选择保留极短的全局 safepoint 窗口，而不是追求字面上的零暂停。Meta 等公司的并发/并行 GC 实践也说明，「与堆大小无关的亚毫秒级停顿」是当前可工程化的上限，而非零。

## 七、结合仓颉：它处在哪一档

回到前面已经核查过的仓颉运行时：默认 WGC 是全并发标记 + 并发搬移收集器，正常主循环注释掉了整轮的 `ScopedStopTheWorld`，这与 ZGC/Shenandoah 属于同一设计档位；但仓颉每轮仍有 6~7 次覆盖全部 mutator 的全局 safepoint 阶段切换、`Preforward` 的 `ScopedLightSync` 全量 futex 挂起（并要求各 mutator 同步修正栈根）、SATB 再标记超时（>10 轮且 >100 ms）触发的完整 STW、堆校验与转储路径的 STW。它在「全并发、无整轮 STW、低停顿」这一档是合格的，但和 ZGC/C4 一样，官方 README 的「消除 STW」若被解读为「从不停顿所有线程」，就不准确。

## 结论

综合 JVM、.NET、Mojo 及其他主流语言：**生产环境中不存在严格意义上「零 STW」的通用 tracing GC。** 最接近的是「停顿与堆大小无关、压缩到微秒/亚毫秒级且只有短暂 safepoint」的全并发收集器，代表是 Azul C4（官方称 pauseless，但其文档明确仍会短暂停线程扫描根）、HotSpot 分代 ZGC（官方目标 <1 ms，实际微秒级但有 3~5 个 STW 阶段）和 Shenandoah（仍需暂停扫描根）；.NET 则有明确的 Gen0/Gen1 全局挂起与 Background GC 的同步点。Mojo、Rust、Swift 通过所有权/借用或引用计数避开了 tracing GC，因而没有 GC STW，但这不是「零 STW GC」，各有自己的代价。Go、V8、Python、Dart、OCaml 5、GHC、MRI 等都保留了短或长的 STW 阶段；Erlang/BEAM 是唯一以隔离堆实现「无全局 STW」的主流运行时，但单进程回收仍会暂停该进程；JVM 的 Epsilon 只是不回收，不是可用的零停顿 GC。因此对「有没有真正的零 STW GC」的严谨回答是：**没有；能做到的是「无整轮 STW + 与堆大小无关的极短有界暂停」，以及「不使用 tracing GC」这两条工程路径。**

## 局限

本报告以公开官方文档、JEP、运行时文档与权威技术文章为主；不同版本的停顿数据会随硬件、堆大小、负载和 JDK/.NET 版本变化，第三方测得的微秒/毫秒数字只作量级参考。微信公众号检索在指定时间范围内未返回结果，故未纳入公众号来源。部分语言（如 Kotlin/Native、GHC）的细节来自其公开运行时文档与长期演进结论，未逐一实机验证。

## References

1. [JEP 439: Generational ZGC](https://openjdk.org/jeps/439)
2. [JEP 333: ZGC: A Scalable Low-Latency Garbage Collector](https://openjdk.org/jeps/333)
3. [JEP 376: ZGC: Concurrent Thread-Stack Processing](https://openjdk.org/jeps/376)
4. [JEP 474: ZGC: Generational Mode by Default](https://openjdk.org/jeps/474)
5. [JEP 490: ZGC: Remove the Non-Generational Mode](https://openjdk.org/jeps/490)
6. [JEP 189: Shenandoah: A Low-Pause-Time Garbage Collector](https://openjdk.org/jeps/189)
7. [Azul Docs: Garbage Collection in Zing (C4)](https://docs.azul.com/prime/c4-garbage-collection)
8. [Azul: 5 Best JVM Runtimes for Eliminating GC Pause Times](https://www.azul.com/articles/best-jvm-runtimes-for-eliminating-gc-pause-times)
9. [Azul Support: Monitoring Zing（停顿样例与阶段同步说明）](https://support.azul.com/hc/en-us/articles/360034061692-Monitoring-Zing)
10. [Azul Docs: Garbage Collector Log File（并发模式下的四个 pause）](https://docs.azul.com/prime/Appendix-GC-Log-File)
11. [Microsoft Learn: Background garbage collection](https://learn.microsoft.com/en-us/dotnet/standard/garbage-collection/background-gc)
12. [Microsoft Learn: Garbage collection in .NET](https://learn.microsoft.com/en-us/dotnet/standard/garbage-collection/)
13. [.NET Blog: Preparing for the .NET 10 GC (DATAS)](https://devblogs.microsoft.com/dotnet/preparing-for-dotnet-10-gc/)
14. [Mojo Docs: Introduction to ownership](https://docs.modular.com/mojo/manual/values/ownership/)
15. [Mojo Docs: Lifetimes and references](https://docs.modular.com/mojo/manual/values/lifetimes/)
16. [The Go Blog / Go GC Guide](https://go.dev/doc/gc-guide)
17. [V8 Blog: Trash talk: the Orinoco garbage collector](https://v8.dev/blog/trash-talk)
18. [V8 Blog: Concurrent marking in V8](https://v8.dev/blog/concurrent-marking)
19. [Dart SDK Runtime Docs: Garbage Collection](https://github.com/dart-lang/sdk/blob/main/runtime/docs/gc.md)
20. [Erlang/OTP Documentation: Erlang Garbage Collector](https://www.erlang.org/doc/apps/erts/garbagecollection.html)
21. [OCaml 5 Manual: Parallelism and the parallel GC](https://ocaml.org/manual/5.2/parallelism.html)
22. [Python 3.14 What's New (free-threading, incremental GC)](https://docs.python.org/3.14/whatsnew/3.14.html)
23. [CPython 3.14: gc_free_threading.c](https://github.com/python/cpython/blob/3.14/Python/gc_free_threading.c)
24. [The Rust Programming Language: Understanding Ownership](https://doc.rust-lang.org/book/ch04-00-understanding-ownership.html)
25. [The Swift Programming Language: Automatic Reference Counting](https://docs.swift.org/swift-book/documentation/the-swift-programming-language/automaticreferencecounting/)
26. [Kotlin/Native memory management](https://kotlinlang.org/docs/native-memory-manager.html)
27. [Stopless: A Real-Time Garbage Collector for Multiprocessors (Pizlo et al., ISMM 2007)](https://www.filpizlo.com/resources/pizlo-ismm2007-stopless.pdf)
