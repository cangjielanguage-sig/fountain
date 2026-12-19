# f_qwensvg 模块审查报告

- **审查日期**：2026-12-19
- **模块路径**：`f_qwensvg`（24 个 `.cj` + 28 个 `.md`，共 52 个文件；由 4 个分部分报告串行审查后合并）
- **基线**：分支 feature/qwensvg（860dff026）→ master；`f_qwensvg` 相对 master 整目录新增（`git diff --stat master -- f_qwensvg`：54 files, 7672 insertions），全部发现来源为「本次改动」，无存量代码
- **审查重点**：正确性 / 设计合理性 / 仓颉语言特性 / 可读性 / 安全性 / 死代码 / 重复逻辑 / 空实现 / 栈溢出 / OOM / 热点瓶颈 / 大粒度锁与并发安全 / 低效算法与低效代码模式 / 存量 BUG / 降堆内存与降 CPU 可行性 / local mode 可行性 / §13 文档一致性 / §14 功能完备性与 README 覆盖
- **报告版本**：v1（由 `parts/f_qwensvg.part1..4.md` 合并，4 个子轮均已完成，文件覆盖 52/52）
- **说明**：只读审查，未修改源码/文档/测试，未运行构建与测试；性能类结论均无运行数据，只进入「优化可行性方案（无基线）」与「待验证假设」

## 发现

### [严重] #1 不可信 `<audio>` 长度属性和 builder 尺寸参数无上界，`decode()` / `toWav()` / `build()` 直接按该值分配数组或遍历，可致 OOM / 长时间占用
- **位置**：`f_qwensvg/src/CodeAudioParser.cj:215-221`、`f_qwensvg/src/CodeAudioParser.cj:223-229`（`parseAudioInt` 仅卡 `> 9007199254740992.0`，见 `CodeAudioParser.cj:35`）；`f_qwensvg/src/CodeAudio.cj:317-323`、`f_qwensvg/src/CodeAudioDct.cj:90-94`、`f_qwensvg/src/CodeAudioDct.cj:122`、`f_qwensvg/src/CodeAudioDct.cj:57-61`；`f_qwensvg/src/AudioCodeBuilder.cj:105-116`、`AudioCodeBuilder.cj:233`、`AudioCodeBuilder.cj:246`
- **来源**：本次改动
- **判据**：review-checklist §5（按不可信长度预分配 / 缺少拒绝路径）+ §11（越界与边界）
- **证据**：静态确定 —— `parseSingleAudio` 只校验 `sampleRate` / `windowN` 为正、`data-samples` 非负，`parseAudioInt` 上限是 2^53；`decode()` 经 `effectiveSamples()` 直接取 `declaredSamplesValue`，`Array<Float64>(bufferLength, repeat: 0.0)` 与 `Array<Float64>(length, repeat: 0.0)` 的尺度为 8×length 字节；`data-samples="9007199254740992"`（合法通过解析）单次分配约 7.2e16 字节；`data-n` 同样无上界：未声明 samples 时 `inferredSamples()` 按 `2N` 推断缓冲，且 `decodeCodeAudio` 的 `addFrameBasis` 每次按 `0..2*n` 循环（2^53 量级即不可完成）；`AudioCodeBuilder` 对 `windowN` 只判正数，`build()` 分配 `2*n*n` 基函数表，`samples`/`duration` 无上限地放大 `frameCount` 与 `allCoeffs`
- **描述**：解析不可信 SVG 后调用 `decode()` / `toWav()`，或由调用方把异常大的 `windowN` / `samples` / 时长传入 `AudioCodeBuilder`，会先触发超大数组分配（OOM）或超长循环（CPU 挂死），没有拒绝路径；文档（`f_qwensvg/docs/Qwen-SVG技术文档.md:139-140`、`:146`）也未声明上限
- **建议**：在 `parseSingleAudio` 与 `AudioCodeBuilder` 构造、`CodeAudio.encode` 入口对 `sampleRate` / `windowN` / `declaredSamples` / 时长引入显式上限常量（或可配置上限），超限抛 `QwenSvgException(InvalidAudio)` / `InvalidArgument`；`decodeCodeAudio` 分配前复核 `length` / `n` 上限；补上限边界用例

### [一般] #2 解析器未校验 `<band index>` 在 0..10 内：与文档和 `AudioCodeBuilder` 不一致，`decode()` 在极端值下抛算术异常或静默丢噪声
- **位置**：`f_qwensvg/src/CodeAudioParser.cj:265-276`（`autoIndex` 同样无上界，`CodeAudioParser.cj:262`）；`f_qwensvg/src/CodeAudioDct.cj:79-82`；对照 `f_qwensvg/src/AudioCodeBuilder.cj:169-171` 与 `f_qwensvg/docs/Qwen-SVG技术文档.md:149`
- **来源**：本次改动
- **判据**：review-checklist §11（边界校验缺失、契约与文档冲突）+ §13（规格与实现漂移）
- **证据**：静态确定 —— 解析只拒绝 `value < 0`；`index` 取 `Int64.MAX_VALUE` 可通过 `qwenParseInt`，`decodeCodeAudio → bandRange` 的 `band.index + 1`（`CodeAudioDct.cj:81`）默认溢出策略下抛 `ArithmeticException`，`Int64(floor(Float64(band.index) * N / 11.0))`（`CodeAudioDct.cj:80-81`）在大 index 下同样溢出；`index` 为 11.. 时 `low ≥ N`、`high` 被钳到 `N`，得到空区间，解码静默不产生噪声；文档明确写 index 0–10，builder 也按 0..10 校验，只有解析器放宽
- **描述**：同一属性在「解析—解码—构造—文档」四处口径不一致：非法 index 不被拒绝，普通越界值被静默忽略，极大值在 `decode()` 时以非 `QwenSvgException` 的形式抛出；省略 index 的第 12 个 `<band>` 也会拿到 autoIndex=11
- **建议**：在 `parseSingleAudio` 对显式与自增 `index` 统一做 `0 <= index <= 10` 校验并抛 `qwenInvalidAudio`；`bandRange` 入口对 index 做防御性裁剪/校验；补 index 上界与自增越界用例

### [一般] #3 `<audio>` 序列化—解析往返存在两处域不一致：`noiseSeed > Int64.MAX` 时 `toSvg()` 抛异常，`peakThreshold ∈ (0, 1e-6)` 被格式化成 `0` 后重解析失败
- **位置**：`f_qwensvg/src/CodeAudioParser.cj:420-422`、`f_qwensvg/src/CodeAudioParser.cj:72-85`；`f_qwensvg/src/CodeAudioParser.cj:417-419`、`f_qwensvg/src/CodeAudioParser.cj:236-239`；`f_qwensvg/src/QwenSvgUtil.cj:148-153`；`f_svg/src/SvgNumber.cj:22`、`:36`
- **来源**：本次改动
- **判据**：review-checklist §11（契约与实现不符 / 边界）
- **证据**：静态确定 —— `noiseSeed` 的公开类型是 `UInt64`（`CodeAudio.cj:163`、`:281`，`AudioCodeBuilder.cj:103`），但序列化写 `Int64(audio.noiseSeed())`：按 Cangjie 数值转换语义（`language.type_system.4-类型转换.4-2-数值转换`：可能溢出，运行时异常），大于 `Int64.MAX` 的 seed 在 `toSvg()` 即抛算术异常；解析侧 `parseAudioSeed` 用 `qwenParseInt`（`Int64`）并拒绝负值，也表达不了该范围。另一路：`qwenFormatNumber` 委托 `formatSvgNumber`，后者对 `|value| < 1e-6` 直接返回 `"0"`；合法构造的 `peakThreshold = 1e-7`（`AudioCodeBuilder.cj:117-119` 只要求正有限）在 `audioToSvg` 写出 `data-peak-threshold="0"`，重新解析在 `CodeAudioParser.cj:237` 命中 `<= 0.0` 抛 `InvalidAudio`。同一 `1e-6` 截断还会把很小的负 `gainOffsetDb`、频带结点时间写成 `0`
- **描述**：`CodeAudio` 承诺的 `toSvg()` 与 `CodeAudio.parse()` 语义不闭环：一类合法值序列化直接失败，另一类序列化后变成非法值；读回后数值与符号也可能丢失
- **建议**：schema 将 seed 定为无符号字符串（序列化 `audio.noiseSeed().toString()`，解析用无符号解析并拒绝超范围）或把公开 API 限定在 `Int64` 正范围并构造期校验；对 `peakThreshold` / 时间等正数输出采用不把 `(0,1e-6)` 折叠为 `0` 的格式化（或构造/解析期统一拒绝该区间并写进文档）；补 seed 边界与极小阈值往返用例

### [一般] #4 `qwenParseInt` 累加不判溢出，超长数字属性抛出 `OverflowException` 而非 `None` / `QwenSvgException`
- **位置**：`f_qwensvg/src/QwenSvgUtil.cj:54-62`（调用点：`CodeAudioParser.cj:147`、`:175`、`:267`、`:370`、`QwenSvgUtil.cj:75`）
- **来源**：本次改动
- **判据**：review-checklist §11（错误处理缺失、契约不符）
- **证据**：静态确定 —— `value = value * 10 + Int64(ch - b'0')` 无上限检查；Cangjie 默认 `@OverflowThrowing`（文档 `language.reflect_and_annotation.1-注解.1-1-整数溢出注解`：默认溢出抛 `ArithmeticException`，`OverflowException <: ArithmeticException`）。例如 `bins="99999999999999999999:1"`、`band index="99999999999999999999"` 在解析阶段抛 `OverflowException`；`-9223372036854775808` 因先按正数累加也在取负前溢出。调用方按契约只会捕获 `QwenSvgException`（`QwenSvgErrorKind.InvalidAudio`），异常类型逃逸
- **描述**：畸形大整数输入使解析 API 抛出未约定异常，既破坏错误分类，也让只捕获 `QwenSvgException` 的调用方崩溃
- **建议**：累加前做溢出判定（如 `if (value > (Int64.Max - digit) / 10) return None`，负号单独处理），或直接对子串用 `Int64.tryParse`；补超长整数与 `Int64.MIN` 边界用例

### [一般] #5 `parseSingleAudio` 未校验 `hopIndex ≥ 1` 与 `at` 上界：`at` 很小时帧起点为负、静默丢弃半帧；`at` 很大时 `Int64(round(...))` 转换溢出
- **位置**：`f_qwensvg/src/CodeAudioParser.cj:246-251`；`f_qwensvg/src/CodeAudioDct.cj:97`、`CodeAudioDct.cj:57-61`；`f_qwensvg/src/CodeAudio.cj:302-315`
- **来源**：本次改动
- **判据**：review-checklist §11（边界校验、越界）
- **证据**：静态确定 —— `at` 只要求非负有限，`hopIndex = Int64(round(at * fs / N))`；`0 <= at < N/(2·fs)` 时 `hopIndex = 0`，`decodeCodeAudio` 算出 `start = (0 - 1) * N = -N`，`addFrameBasis` 的 `index < 0` 分支跳过前半窗，只把 `r ∈ [N, 2N)` 写到输出 `[0, N)`，帧内容被无声平移/截断（`CodeAudioParser_test.cj:127-137` 构造了 `at="0s"` 的帧但只断言 `baseGainDb`，未解码）；`at` 极大时 `round(...)` 超出 `Int64` 范围，数值转换运行时抛异常（文档 `language.type_system.4-类型转换.4-2-数值转换`）；`inferredSamples()` 的 `(hopIndex - 1) * windowN` 同样可溢出
- **描述**：解析合法的 `at` 值区间两端都缺少约束：小值导致解码结果与预期帧位置不符且无提示，大值导致非契约异常
- **建议**：解析时校验 `hopIndex >= 1`（等价于 `at >= N/(2·fs)`，否则抛 `qwenInvalidAudio`）并给 `at` / `hopIndex` 设上限；`inferredSamples` 乘法前做溢出保护；补 `at="0s"` 与小 `at` 解码用例

### [一般] #6 重复逻辑：q9 分组增益、帧偏移与量化/选峰在 `AudioCodeBuilder.build` 与 `encodeCodeAudio` 各写一份，且已出现数值基准与选峰实现差异
- **位置**：`f_qwensvg/src/AudioCodeBuilder.cj:290-322`、`AudioCodeBuilder.cj:405-459`；`f_qwensvg/src/CodeAudioDct.cj:257-341`
- **来源**：本次改动
- **判据**：review-checklist §2（近似重复导致行为漂移）+ §10（可维护性）
- **证据**：静态确定 —— 两处逐段同构：组最大值 → `ceil(20·log10(groupMax))` → 每帧 `20·log10(frameMax)` 与 `offsetDb` → `round(9·sqrt(ratio))` 钳制 9、保留符号 → `maxBins` 选峰。差异点：① 量化分母：`quantizeBuilderFrame` 用 `magnitude / frameMax`（`AudioCodeBuilder.cj:422`），编码路径用 `gainLinear = pow(10, frameGainDb / 20)`（`CodeAudioDct.cj:281`、`:290`），后者是 `frameMax` 经 `log→ceil 前→pow` 往返的近似值，两路径对同一系数可能给出不同 `q`；② `maxBins` 选峰：builder 为选择排序式部分排序后清零（`AudioCodeBuilder.cj:432-452`），编码路径为带 `HashMap used` 的重复全扫描（`CodeAudioDct.cj:299-330`）；③ 分组大小 builder 固定 `BUILDER_GROUP_SIZE = 16`，编码取 `options.groupSize`；④ 阈值常量 builder 为 `BUILDER_EPSILON`，编码内联 `1.0e-12`。文档 `docs/Qwen-SVG技术文档.md:185` 声明 builder「沿用 6.5 节的 q9 量化、maxBins 选峰与 16 帧分组增益规则」
- **描述**：同一规则两套实现，修改一处极易漂移；当前已存在量化分母与选峰算法的可观察差异，documented「沿用同一规则」只在近似意义上成立
- **建议**：抽取共享 helper（如 `groupGainDbOf(frames)`、`quantizeFrame(coeffs, frameMax, maxBins): ArrayList<AudioBin>`），两条路径都用 `frameMax` 作分母；builder 复用 `CodeAudioEncodeOptions` 的 `groupSize` 语义；阈值提为单一常量；补同输入下 builder 与 encode 量化结果的对照用例

### [轻微] #7 死代码与不可达兜底：`FrameCoefficientEntry.magnitude` 赋值后从未读取；若干恒真/恒假防御分支
- **位置**：`f_qwensvg/src/CodeAudioDct.cj:197`、`:202`、`:312`；`f_qwensvg/src/CodeAudio.cj:310-314`；`f_qwensvg/src/AudioCodeBuilder.cj:357`；`f_qwensvg/src/CodeAudioParser.cj:109`；`f_qwensvg/src/CodeAudio.cj:64-67`、`:87`
- **来源**：本次改动
- **判据**：review-checklist §1（读了不用 / 恒真恒假分支）
- **证据**：静态确定 —— 全模块 grep `magnitude` 仅命中 `CodeAudioDct.cj:197` 声明与 `:202` 赋值，`encodeCodeAudio` 选峰时反而在 `:312` 重新 `abs(coeffs[entry.bin])`；`inferredSamples` 的 `result` 初值 0、`end = (hopIndex+1)*N ≥ N > 0`，`result < 0` 分支不可达；`resolvedSamples` 中 `endSeconds > 0` 且 `ceil(x - 1e-9) ≥ 0`，`samples < 0` 不可达；`findGroupGainDb` 的 `while (true)` 内所有出口均为 `return` 或继续循环，末尾 `fallback`（`:109`）运行时不可达（保留用于满足编译器返回分析）；`BandEnvelope.dbAt` 的空表分支与末尾 `knotList[lastIndex].db` 在当前唯一构造路径（parser/builder 均拒绝空表）下不可达，属防御性兜底
- **描述**：`FrameCoefficientEntry.magnitude` 是真正的写入未读字段（同时使 `:312` 重复计算）；其余为防御性/编译器兜底代码，无行为风险，可保留但宜注释
- **建议**：`CodeAudioDct.cj:312` 改用 `entry.magnitude`（或删除该字段并删除 `:202` 的 `abs`）；防御性分支加简短注释或收掉不可达判断

### [轻微] #8 重复实现：三处插入排序、两处相同分隔符分词循环、多份 π 常量
- **位置**：`f_qwensvg/src/AudioCodeBuilder.cj:388-403`（`stableSortBuilderKnots`）、`f_qwensvg/src/CodeAudioParser.cj:196-211`（`sortAudioBins`）、`f_qwensvg/src/CodeAudioParser.cj:333-346`（`parseBandKnots` 内联）；`f_qwensvg/src/CodeAudioParser.cj:118-134` 与 `CodeAudioParser.cj:313-328`；`f_qwensvg/src/AudioCodeBuilder.cj:21`、`f_qwensvg/src/CodeAudioDct.cj:21`、`f_qwensvg/src/AudioCodeBuilder_test.cj:45`
- **来源**：本次改动
- **判据**：review-checklist §2（换类型名的重复逻辑 / 字面量复制）
- **证据**：静态确定 —— 三个插入排序逐行同构，仅元素类型与比较键不同（`time` / `bin`），均稳定排序；两处分词循环逐行同构，分隔符集同为空格、`\t`、`\n`、`\r`、`;`，一处 `runs.add`、一处 `addBandKnot`；π 常量在两处 private 定义并在测试里再写字面量
- **描述**：相同算法与分隔符规则维护多份，后续修正（如分隔符扩展、排序稳定性）容易遗漏
- **建议**：抽取模块内通用稳定插入排序（键函数/比较器参数化）与 `splitTokensByDelimiters(text)` 工具；π 统一引用一个常量（或 `std.math` 对应常量），测试复用同一常量

### [轻微] #9 低效代码模式：`StringBuilder.append` 实参使用插值串（序列化多处）
- **位置**：`f_qwensvg/src/CodeAudioParser.cj:395-396`、`:401`、`:411-465`（`audioToSvg`、`packBinsText` 多处）；`f_qwensvg/src/QwenSvgUtil.cj:156`（`qwenFormatTime`）
- **来源**：本次改动
- **判据**：review-checklist §6.5（`append` 吃插值串 / 非一行拼串）
- **证据**：静态确定 —— 例：`builder.append(" data-samples=\"${audio.declaredSamples()}\" data-n=\"${audio.windowN()}\"")`、`builder.append("${startBin}:")`、`builder.append("${qwenFormatNumber(seconds)}s")`；每次调用先构造插值临时串再 append，等价拆链无任何语义变化
- **描述**：音频帧数增加时序列化路径为每帧构造多次临时字符串；属于零语义差异的 API 用法问题（不需要性能数据即可改）
- **建议**：按 checklist 改为链式 `append`（或 `StringGenerator`），例如 `builder.append(" data-n=\"").append(audio.windowN()).append("\"")`；`qwenFormatTime` 用 `qwenFormatNumber(seconds) + "s"` 或直接链式构造；补既有往返测试验证输出逐字节不变

### [轻微] #10 可读性/冗余：`parseSingleAudio` 的 `declaredRaw` 双层 match 冗余；`findGroupGainDb` 尾随返回不可达
- **位置**：`f_qwensvg/src/CodeAudioParser.cj:223-229`；`f_qwensvg/src/CodeAudioParser.cj:87-110`
- **来源**：本次改动
- **判据**：review-checklist §1（读了不用）+ §10（可读性/可维护性）
- **证据**：静态确定 —— `declaredRaw` 的 `Some` 分支再次调用 `parseAudioInt(..., fallback = 0)` 并包 `Some`，`None` 分支随后又被 `?? 0` 合并，结果恒等于直接 `parseAudioInt(audio, ["data-samples", "samples"], 0, path)`；绑定名 `text` 未使用，且 `qwenAttrAny` 与 `parseAudioInt` 各扫一次属性；`findGroupGainDb` 末尾 `fallback` 在 `while (true)` 后不可达（见死代码条目）
- **描述**：多余的 Option 包装与重复属性查找增加阅读成本，也隐藏了“缺省为 0”的真实语义
- **建议**：简化为 `let declaredSamples = parseAudioInt(audio, ["data-samples", "samples"], 0, path)`；`findGroupGainDb` 改为基于 `var current: ?SvgElement` 的循环结构或给尾随返回加注释

### [轻微] #11 空白字符切分不完整：`qwenClassTokens` 只按单个空格切分，`qwenFirstNumber` 分隔符缺 `\r`
- **位置**：`f_qwensvg/src/QwenSvgUtil.cj:215-228`；`f_qwensvg/src/QwenSvgUtil.cj:118-136`
- **来源**：本次改动
- **判据**：review-checklist §11（边界/语义与注释不符）
- **证据**：静态确定 —— `value.split(" ")` 对 `class="ink\tmedian"` 或 `\n` 换行不拆分，`qwenHasClassToken` 会漏匹配（HTML class 属性以 ASCII 空白分隔）；`qwenFirstNumber` 注释写“逗号 / 空白分隔”，但只判 `' '`、`\t`、`\n`，不判 `\r`、`\f`，含 `\r` 的文本会把后续数字并入第一个 token
- **描述**：对非规范但合法的空白分隔输入，class token 与数值提取结果错误或回退 0
- **建议**：与 `parseBinsText` 一样按显式 ASCII 空白集合（空格、`\t`、`\n`、`\r`、`\f`）切分；补含 tab/CR 的用例

### [严重] #12 CSS `@keyframes` 解析按逗号偏移复制整份声明 HashMap，小输入放大为 O(选择器数×声明数) 内存与 O(n²) 耗时，可致 OOM
- **位置**：`f_qwensvg/src/CssAnimation.cj:442-453`（尤其 `:447-453` 每个偏移 clone 整份 `map`）；同块内 `:457-471` 的插入排序另贡献 O(k²) 时间
- **来源**：本次改动（`git blame -L 442,453 HEAD -- f_qwensvg/src/CssAnimation.cj` → `efeac3eae`）
- **判据**：review-checklist §5（平方级增长、无界容器、缺少拒绝路径）+ §6.4（O(n·m) 构造）
- **证据**：静态确定 —— `parseKeyframesBody` 先解析声明块得到 `map`，再对 `splitTopLevel(selectorText, b',')` 的**每一个**偏移创建并逐项填充一份新的 `HashMap<String, String>`（`:449-452`）。设块文本长度为 L（字节），最小语法为偏移 `0,` 2 字节/项、声明 `a:0;` 4 字节/项，则 k≈L_sel/2、d≈L_decl/4，k·d 最大约 L²/32 个 map 条目；100 KB 的 `<style>` 可放大到约 3×10⁸ 条目（约 10 GB 级堆，单条目按 map 桶/节点 30–50 B 估）。`SvgSecurityOptions` 只限 `maxElements` / `maxDepth` / `maxDecompressedBytes`（`f_svg/src/SvgOptions.cj:48-65`），整段 `<style>` 是单个 text 节点，不受 `maxElements` 限制；`CodeVideo` 构造时即 `CssAnimationSet.parse(collectCssText(document))`（`CodeVideo.cj:46`），输入无大小上限
- **描述**：不可信 SVG 的 `<style>` 内写一个 `@keyframes` 块即可在 `video()` / `summary()`（间接调用 `video()`）时触发巨量分配与超长排序；同时 `offset` 列表本身随后又做 O(k²) 插入排序，CPU 也会随 k 平方增长
- **建议**：同一 `@keyframes` 块的声明只在块级解析一次并以只读形式被所有 `CssKeyframeStop` 共享（不要按偏移克隆 map，或把 `CssKeyframeStop` 改为 `(offset, declIndex)` 引用块级声明数组）；把 k 方排序改为稳定 `sort`/归并；在解析入口对 `<style>` 文本长度、单块偏移数、声明数设上限，超限抛 `QwenSvgException(InvalidAnimation)`；补大偏移列表的拒绝路径用例

### [严重] #13 `CodeLanguage.strokeGuideSvg` 将 `d` 路径数据未经 XML 转义拼入属性，输出可被构造为非法 SVG 或注入元素
- **位置**：`f_qwensvg/src/CodeLanguage.cj:268-274`（`:271` 插值拼接）；来源数据 `CodeLanguage.cj:73`、`:74-77`
- **来源**：本次改动（`git blame -L 271,271 HEAD -- f_qwensvg/src/CodeLanguage.cj` → `efeac3eae`）
- **判据**：review-checklist §10（安全性：注入 / 外部输入未校验）+ §11（边界与格式错误）
- **证据**：静态确定 —— `stroke.path` 直接取自 `element.attr("d") ?? ""`；XML 解析会把 `&quot;`、`&#45;` 或单引号属性里的 `"`、`&`、`<` 解码进字符串（`SvgElement.attr` 不做二次清洗）。`strokeGuideSvg` 用 `builder.append("<path ... d=\"${stroke.path}\" .../>")` 原样写出。`f_svg` 提供的转义函数是 `internal`（`f_svg/src/SvgElement.cj:705-718`），本模块无法直接调用；`writeSvgString` 走 f_xml 转义但这里未使用。路径含 `"` 即闭合属性并写入任意标签/事件属性（如 `d="x&quot; /><script>..."` 经解析后再生成会还原为可注入文本），`&`/`<` 也会破坏 XML 良构性
- **描述**：公开 API 承诺“生成 SVG 文本”，但对文档来源数据未按 XML 属性规则转义：合法输入可得到非法输出；若输入 SVG 不可信，生成的指引片段被再次解析/嵌入时可注入元素
- **建议**：在 `strokeGuideSvg` 内对 `d`（及所有字符串值）做属性转义（`&`→`&amp;`、`<`→`&lt;`、`>`→`&gt;`、`"`→`&quot;`、`'`→`&apos;`），或构造 `SvgElement("path")` + `setAttr` 后用 `writeSvgString` 序列化（确保使用 f_svg 同一转义规则）；`stroke.order` 数值本身安全但同样建议用 `.append` 链而非整段插值；补 `d` 含引号/&/尖括号的往返用例

### [一般] #14 `CodeVideo.duration()` 对无限 SMIL 动画返回有限值，与接口注释/规格不符
- **位置**：`f_qwensvg/src/CodeVideo.cj:42`、`:47`、`:75-78`；依赖 `f_svg/src/SvgTimeline.cj:178-186`、`:191-199`
- **来源**：本次改动（`git blame -L 75,78 HEAD -- f_qwensvg/src/CodeVideo.cj` → `efeac3eae`）
- **判据**：review-checklist §13（文档/注释承诺与实现不符）+ §11（契约不符）
- **证据**：静态确定 —— `CodeVideo` 注释写明“存在无限迭代或无限 SMIL 时为正无穷”，实现只返回 `maxFloat64(this.cssDuration, this.timeline.duration())`。`SvgTimeline` 对 `repeatCount="indefinite"` 的 `spec.end` 设为 `Float64.Inf`（`SvgTimeline.cj:178-186`），但 `SvgTimeline.duration()` 的循环条件 `if (!isInfSvg(spec.end) && spec.end > result)` 会跳过所有 `Inf`（`:193-197`），因此 `timeline.duration()` 永远返回有限值（对只含无限 SMIL 的文档为 `0.0`）。`CodeVideo_test.cj:104-116` 只测了 CSS `infinite`，未覆盖无限 SMIL；测试夹具 `CODE_VIDEO_SVG` 含 `repeatCount="indefinite"` 但被 CSS 无限时长掩盖
- **描述**：仅含 `<animateTransform ... repeatCount="indefinite"/>`（无 CSS 动画）的文档，`duration()` 返回 `0.0` 而非 `+Inf`；规格 `doc/spec/add-f-qwensvg/specs/code-video/spec.md:62` 要求所有动画（含 SMIL）最大值
- **建议**：在 `CodeVideo` 侧遍历 `this.timeline.animations()`，任一 `info.end.isInf()`（或 `begin`/结束行为无限）时返回 `Float64.Inf`；或在 `f_svg::SvgTimeline.duration()` 明确无限语义并同步修改（跨模块改动需另行决策）；补仅无限 SMIL 的 `duration()` 测试

### [一般] #15 CSS 数值插值判据含恒真表达式且不校验/保留单位，带单位属性插值结果丢失单位并可能跨单位混算
- **位置**：`f_qwensvg/src/CssAnimation.cj:992-1002`（`:996` 恒真）、`:1004-1014`（`hasNonNumericText`）；调用点 `:988-991`
- **来源**：本次改动（`git blame -L 996,996 HEAD -- f_qwensvg/src/CssAnimation.cj` → `efeac3eae`）
- **判据**：review-checklist §11（逻辑错误、边界/格式）+ §10（正确性）
- **证据**：静态确定 —— `if (from.trimAscii() == from.trimAscii() && !hasNonNumericText(from) && !hasNonNumericText(to))` 的第一项恒为 `true`；`qwenParseNumberStripUnit` 会把任意尾部非数字后缀（`px`/`em`/`%`/`deg`）剥掉，返回裸 `Float64`；`hasNonNumericText` 只检查首字节是否为数字/符号/`.`（`:1004-1014`），不校验完整数字语法与后缀。于是 `stroke-width: 2px` → `4px` 在中段输出 `"3"`（单位丢失，`stroke-width` 在 `applyCssProperty` 白名单内），`2em` → `4px` 也会按 2→4 数值插值；`0xff` 能通过首字符检查并被剥成 `0`
- **描述**：数值属性（opacity 之外的长度/角度等）插值结果缺单位或单位不匹配时静默产出错误 CSS 值；恒真判断说明原意（校验两端可比性）未实现
- **建议**：抽出「数值前缀 + 单位后缀」解析（严格完整数字语法），要求两端单位相同才走数值插值并在结果中保留该单位，单位不同或非数值按离散取值；删除恒真比较；补 `stroke-width: 2px/4px`、`2em/4px` 用例

### [一般] #16 CSS `animation` 简写分词误判合法名称与数字顺序：以 `s`/`ms` 结尾的名称被当时间拒绝；未出现时长前的纯数字覆盖已读名称
- **位置**：`f_qwensvg/src/CssAnimation.cj:710-725`（`hasTimeSuffix` 仅看后缀）、`:729-731`（纯数字覆盖 `parsed.name`）；相关 `QwenSvgUtil.cj:71-96`
- **来源**：本次改动（`git blame -L 710,731 HEAD -- f_qwensvg/src/CssAnimation.cj` → `efeac3eae`）
- **判据**：review-checklist §11（边界/语义不符）+ §13（与规格 `code-video/spec.md:7` 对时间/迭代的约定不符）
- **证据**：静态确定 ——
  1. `hasTimeSuffix = lower.endsWith("ms") || (lower.endsWith("s") && !lower.contains("("))` 对所有以 `s` 结尾的非关键字 token 成立；合法自定义名称如 `animation: moves 1s linear` 的 `moves` 会进入时间分支，`qwenParseTimeSeconds("moves")` 去掉末尾 `s` 后 `qwenParseFloat("move")` 返回 `None`（`QwenSvgUtil.cj:82-95`），从而 `:725` 抛 `InvalidAnimation("非法动画时间：moves")`
  2. `if (!durationSet && isAllDigits(lower)) { parsed.name = token; continue }`：合法 CSS 简写允许迭代次数出现在时长之前（`animation: spin 2 1s`），当前先记 `name="spin"`，读 `2` 时直接覆盖为 `name="2"`，随后 `1s` 记时长，最终 `name="2"`、`iterationCount=1`（应为 `spin`、迭代 2 次）
- **描述**：同一段简写对 token 顺序和名称词尾敏感：一类合法输入直接抛解析异常，另一类被静默解析成错误动画名/次数，最终 `sample()` 找不到规则或迭代次数错误
- **建议**：仅在 token 以数字/符号/`.` 开头且 `qwenParseTimeSeconds` 成功时按时间处理（不要只看后缀），解析失败再回落名称；纯数字在简写中按 `parseIterationValue` 处理而非覆盖已有名称（CSS 自定义标识不能以数字开头）；补 `moves`、`spin 2 1s` 解析用例

### [一般] #17 关键帧属性仅应用 10 个白名单属性，且未知选择器/属性从不记入 `warnings`，与文档与规格承诺不符
- **位置**：`f_qwensvg/src/CssAnimation.cj:1016-1023`（`applyCssProperty` 白名单）、`:851-858`（未命中选择器静默）、`:579-617`（`parseAnimationRules` 只处理已知长写）、`:941-986`（`evaluateKeyframes` 已算出全部属性）
- **来源**：本次改动（`git blame -L 1016,1023 HEAD -- f_qwensvg/src/CssAnimation.cj` → `efeac3eae`）
- **判据**：review-checklist §13（文档/规格与实现不符）+ §14（承诺能力缺失/只做了一半）
- **证据**：静态确定 —— `applyCssProperty` 只对 `transform/opacity/visibility/display/fill/stroke/stroke-width/fill-opacity/stroke-opacity/stop-opacity` 执行 `setAttr`，其余属性（如 `color`、`font-size`、`cx`、`r`、`stroke-dashoffset`）在 `evaluateKeyframes` 中虽然算出离散/插值结果，但应用阶段被静默丢弃且未产生任何 warning。文档 `docs/Qwen-SVG技术文档.md:65` 写“可插值属性：transform … opacity 等数值属性；其他属性按离散关键帧取值”；规格 `doc/spec/add-f-qwensvg/specs/code-video/spec.md:7` 写“无法识别的属性或选择器 MUST 忽略并记录警告”，设计 `doc/f_qwensvg模块设计.md:76` 写“未知属性 / 未知选择器忽略但记录到 warnings”。实际 `warnings` 只在长写关键字非法的 `parseLonghandKeywords`（`:829`）追加，未知属性/未匹配选择器均静默
- **描述**：使用者按文档写 `@keyframes` 修改 `font-size`/`color` 等属性时采样无效果且无诊断；无法定位是选择器写错还是属性未支持，接口承诺的 warnings 语义不成立
- **建议**：明确能力边界并二选一并同步文档：①对白名单外属性按离散值 `setAttr`（同时规定默认不覆写/安全属性范围）；②保持白名单，但把未支持属性/未匹配选择器（含无规则名）写入 `warnings` 并对文档改为“仅支持以下属性，其余忽略并告警”；补对应断言

### [一般] #18 CSS 动画采样对有限但较大的 `time` / `iteration-count` 直接做 `Int64` 转换，溢出抛 `ArithmeticException` 而非 `QwenSvgException`
- **位置**：`f_qwensvg/src/CssAnimation.cj:1039-1053`（`:1047` `Int64(ceil(iterationCount))`、`:1052` `Int64(floor(elapsed / duration))`）；输入入口 `CssAnimation.cj:564-577`（`parseIterationValue` 仅校验非负有限）、`CodeVideo.cj:82-84`（`sample` 仅校验有限）
- **来源**：本次改动（`git blame -L 1052,1052 HEAD -- f_qwensvg/src/CssAnimation.cj` → `efeac3eae`）
- **判据**：review-checklist §11（边界/溢出、错误类型契约）+ 语言文档 `basic_data_type/integer.md:135-137`（数值转换溢出按默认策略运行时抛异常）
- **证据**：静态确定 —— 默认整数溢出策略为 throwing（`reflect_and_annotation/anno.md:88`、`integer.md:135-137`）。例 1：`.x { animation: a 1s linear infinite; }` 调用 `video.sample(1e19)`，`time` 为有限通过 `CodeVideo.cj:82-84`，`iterationCount.isInf()` 为真跳过 `elapsed >= total` 分支，执行 `Int64(floor(1e19 / 1.0))` 超出 `Int64` 范围抛异常；例 2：`animation-iteration-count: 1e300` 通过 `qwenParseFloat`（有限），`sample` 到达终点附近时 `Int64(ceil(1e300)) - 1` 抛异常；`duration()` 同时返回 1e300 有限值，无上限约束
- **描述**：文档驱动的合法数值输入（有限大数）或公开 `sample` 的有限大时间会让采样抛出未约定的 `ArithmeticException`/`OverflowException`，绕过模块统一异常模型（`QwenSvgException`）；与 #4/#5 属同类根因在 CSS 路径的新位置
- **建议**：`parseIterationValue` 对 `Int64.Max` 以上值做明确上限/拒绝（抛 `InvalidAnimation`）；`computeEasedFraction` 在转换前用 `Float64` 判定范围并对极大 `elapsed` 取安全上限或抛 `qwenInvalidAnimation`；补 `sample(1e19)` 与超大迭代次数测试

### [一般] #19 `QwenSvgDocument.image()/video()/language()` 的惰性视图缓存是无同步 check-then-write；并发只读调用会重复构造并产生字段数据竞争
- **位置**：`f_qwensvg/src/QwenSvgDocument.cj:36-38`（三个可变缓存字段）、`:76-84`、`:86-94`、`:96-104`；`summary()` `:122-125` 也会触发这些写入
- **来源**：本次改动（`git blame -L 76,104 HEAD -- f_qwensvg/src/QwenSvgDocument.cj` → `efeac3eae`）
- **判据**：review-checklist §12.1（惰性初始化 check-then-write、共享可变状态无同步）
- **证据**：静态确定 —— 共享路径：同一个 `QwenSvgDocument` 实例被多线程调用 `image()`/`video()`/`language()` 或 `summary()`（公开类型未声明线程封闭，`parse()` 得到的文档常作为只读场景对象共享）；每个 getter 读 `this.xxxView` 为 `None` 后构造视图并写回，无锁/原子/发布同步。`CodeVideo` 构造还触发 CSS 解析与 `SvgTimeline` 构建，两线程会各构造一份并竞争同一字段
- **描述**：并发读取同一文档时产生数据竞争（可见性与竞态写），重复构造 `CodeVideo` 带来额外解析开销；另外 `svgDocument()` 返回的可变 DOM 与缓存视图也不保证一致（设计已知，但缓存写入隐藏在 getter 中易被误认为只读）
- **建议**：在私有构造/解析完成时预创建三个无状态视图（`CodeImage`/`CodeLanguage`/`CodeVideo` 构造成本可控），或去掉缓存由调用方持有；若必须惰性缓存，使用 `Mutex`/原子发布并在文档中声明线程安全边界；至少把 `summary()` 改为不写入视图缓存的纯读路径

### [一般] #20 `CodeVideo` 持久缓存 `SvgTimeline`，`sample()` 每次向共享 `timeline.warnings` 追加告警（无同步、随调用次数增长）
- **位置**：`f_qwensvg/src/CodeVideo.cj:47`（构造并缓存 `SvgTimeline`）、`:81-88`（`sample` 委托 `timeline.sample`）；上游证据 `f_svg/src/SvgTimeline.cj:150`、`:229-232`、`:392`、`:430`、`:934-946`、`:1028-1036`
- **来源**：本次改动（`git blame -L 47,47 HEAD -- f_qwensvg/src/CodeVideo.cj` → `efeac3eae`）
- **判据**：review-checklist §12.1（共享可变状态无保护、可见性）+ §5（无界增长）
- **证据**：静态确定 —— `CodeVideo` 在 `init` 创建并保存 `timeline`，`sample(time)` 每次调用 `timeline.sample(time)`；`SvgTimeline.sample` 路径会经 `evaluateTransformValue`/`evaluateKeyframeValue`/`applyDiscards` 把参数 `this.warnings` 传给 `effectiveKeyTimes`/`interpolateAnimationValue`，在 `keyTimes` 或 `keySplines` 数量不匹配时**每次采样**都 `warnings.add(...)`（`:945`、`:1036`，以及嵌套 discard `:232`）。因此对含畸形 SMIL 关键帧的文档循环渲染帧，`timeline.warnings` 随帧数线性增长（只增不减，且 `CodeVideo.warnings()` 只暴露 CSS 告警、该列表不可见）；同一缓存 `CodeVideo` 并发 `sample()` 时多线程无同步写同一个 `ArrayList`
- **描述**：`CodeVideo.sample` 名义上是纯求值，实际上通过共享 `SvgTimeline` 累积副作用：长时间帧渲染无限增长内存；并发调用存在 `ArrayList.add` 数据竞争（可能丢告警/数组结构损坏）
- **建议**：`CodeVideo` 不跨调用复用带可变诊断状态的 `SvgTimeline`（按需构建或把告警在构造期一次性提取后冻结）；上游 `SvgTimeline` 应把构造期告警与采样期告警分离、去重或限制长度；`sample()` 的并发语义在文档中明确，必要时对共享 timeline 做最小同步；补重复采样 warning 不增长与并发采样测试

### [轻微] #21 死代码/不可达兜底：`CodeVideo.document` 只写不读；多处 `parts.isEmpty()` / `functions.isEmpty()` 在返回非空切分结果后不可达
- **位置**：`f_qwensvg/src/CodeVideo.cj:39`、`:45`（`private let document` 仅赋值，方法体只使用局部 `document`）；`f_qwensvg/src/CssAnimation.cj:514`、`:1077`（`splitTopLevel` 在 `:359` 恒至少返回 1 个元素）；`f_qwensvg/src/CssTransform.cj:84`（首轮若未 return 必已 add 至少一个函数）
- **来源**：本次改动（`git blame -L 39,45 HEAD -- f_qwensvg/src/CodeVideo.cj` → `efeac3eae`）
- **判据**：review-checklist §1（读了不用 / 恒真恒假分支、死字段）
- **证据**：静态确定 —— 全模块 grep `this.document` 在 `CodeVideo.cj` 仅 `:45` 赋值一处，`document` 参数实际只在构造器 `:46-47` 使用；`splitTopLevel` 无论输入是否为空都会 `parts.add(text[start..size].trimAscii())`（`:359`），因此 `parts.isEmpty()` 恒假；`parseCssTransform` 首轮 `trimmed` 非空且非 `none` 时，要么 `return None`，要么 `functions.add(...)`，所以 `:84` 恒假。另 `CodeLanguageGlyph.inkElementOrNone`（`CodeLanguage.cj:133-135`）为 public 类公开方法、仓内零引用，按硬原则一不算死代码，仅记为“对外 API、仓内无引用”
- **描述**：`CodeVideo.document` 是真正无作用的私有字段（增加引用与维护噪声）；其余为防御性不可达分支，无行为风险但需注释说明或删除
- **建议**：删除 `CodeVideo.document` 字段（或真正在方法中使用）；不可达分支加注释或改为直接逻辑；`inkElementOrNone` 若属稳定契约则补文档/测试

### [轻微] #22 重复逻辑：CSS 选择器收集重写了现成 DFS 遍历；`QwenSvgDocument.parse` 三个重载重复相同异常包装
- **位置**：`f_qwensvg/src/CssAnimation.cj:923-939`（`collectMatchingElements`）对照 `f_qwensvg/src/QwenSvgUtil.cj:185-213`（`qwenCollectDescendants`/`collectDescendantsDfs`）；`f_qwensvg/src/QwenSvgDocument.cj:45-69`（三个 `parse` 重载）
- **来源**：本次改动
- **判据**：review-checklist §2（仅类型/入口不同、语义相同的重复逻辑）
- **证据**：静态确定 —— `collectMatchingElements(element, selector, result, includeSelf)` 逻辑为：`includeSelf && cssElementMatches` 时 add 自身，再递归所有 `ElementNode` 子节点并对子节点做同样匹配；与 `qwenCollectDescendants(root, predicate, includeRoot)` 完全同构（后者先按 `includeRoot` 判定根，再 `collectDescendantsDfs` 对所有 `ElementNode` 子节点应用谓词）。`parse(text)` / `parse(bytes)` / `parse(path)` 三段 try/catch 仅调用的 `SvgParser.parse` 重载不同，错误包装文本、`kind`、`path` 全同
- **描述**：同一树遍历算法维护两份，后续修遍历逻辑（如跳过 defs/audio）容易漂移；三个解析重载的异常包装也重复展开
- **建议**：`apply` 内改用 `qwenCollectDescendants(document.root, {e => cssElementMatches(e, selector)}, includeRoot: true)` 后 `targets.add(all: matched)`；`QwenSvgDocument` 抽私有 `wrapParse(action: () -> SvgDocument): QwenSvgDocument` 统一 try/catch；注：插入排序新增两处（`CodeLanguage.cj:278-295`、`CssAnimation.cj:458-471`）沿用 #8 根因，不另计条目

### [轻微] #23 公开 `keyframes()` 暴露与缓存动画集共享的可变规则/停止点/声明集合，调用方修改会污染后续 `sample()`
- **位置**：`f_qwensvg/src/CodeVideo.cj:52-54`（仅浅拷贝外层 `ArrayList`）；`f_qwensvg/src/CssAnimation.cj:33-40`（`CssKeyframeStop.declarations` 为可变 `HashMap`）、`:49-56`（`CssKeyframesRule.stops` 为可变 `ArrayList`）、`:217-239`（`sample` 复用同一 `animationSet`）、`:941-986`（依赖 `stops` 已按偏移有序）
- **来源**：本次改动
- **判据**：review-checklist §10（设计合理性 / 封装防御）+ §11（契约）
- **证据**：静态确定 —— `CodeVideo.keyframes()` 返回 `ArrayList<CssKeyframesRule>(this.animationSet.keyframeRules)`，元素仍是 `animationSet` 内同一批对象；`stops` 与 `declarations` 是公开 `let` 的可变集合。调用方清空/重排 `stops` 或改 `declarations` 后，`animationSet.apply` 读取的同一对象被修改，后续 `sample()` 结果改变且排序不变量被破坏
- **描述**：缓存视图与返回值共享可变内部状态，公开 API 的“读取规则”可能意外变成“改缓存”；对调用方是不可见的跨方法耦合
- **建议**：在公开文档明确返回值为只读快照；或将 `stops`/`declarations` 暴露为拷贝/只读视图（内部私有字段+公开 getter 返回副本），`keyframes()` 深拷贝规则与停止点；补“修改返回值不影响 sample”的用例

### [轻微] #24 文档声称解析 `animation-play-state` 长写，实现未读取该属性
- **位置**：`f_qwensvg/docs/Qwen-SVG技术文档.md:62` 对照 `f_qwensvg/src/CssAnimation.cj:617-620`（`longKeys` 无 `animation-play-state`）、`:706-708`（简写中 `running`/`paused` 直接 `continue` 丢弃）；`CssAnimation.cj:60-88` 无对应字段
- **来源**：本次改动
- **判据**：review-checklist §13（文档承诺与实现不符）+ §14（承诺能力未实现）
- **证据**：静态确定 —— 文档 §4.2 列举长写包含 `animation-play-state`，规格 `doc/spec/add-f-qwensvg/specs/code-video/spec.md:7` 的长写清单不含该项；实现 `longKeys` 七项无 `animation-play-state`，解析时该声明被忽略且无 warning/字段，`CssAnimation` 也没有 `playState` 暴露；简写里的 `running`/`paused` 仅跳过，等价于永远 `running`
- **描述**：使用者按文档写 `animation-play-state: paused` 时不会暂停动画、无警告、也无法查询状态；文档与规格/实现三方不一致
- **建议**：要么实现 `playState` 字段并在 `computeEasedFraction` 对 `paused` 处理（明确时间冻结语义），要么从 `docs/Qwen-SVG技术文档.md` 删除该长写声明并在文档“已知限制”注明忽略 `animation-play-state`；同步规格与测试

### [一般] #25 README 快速开始调用 `CodeVideo.renderFramePng` 使用了不存在的命名参数，示例无法编译
- **位置**：`f_qwensvg/README.md:51`（`let png = scene.video().renderFramePng(0.4, width: 400, height: 300)`）；源码签名 `f_qwensvg/src/CodeVideo.cj:91`（`renderFramePng(time: Float64, options!: SvgRenderOptions = SvgRenderOptions())`）；同文档签名见 `f_qwensvg/doc/f_qwensvg模块设计.md:157`
- **来源**：本次改动（`git blame -L 51,51 -- f_qwensvg/README.md` → `efeac3eae`）
- **判据**：review-checklist §13（示例代码不能用：参数与源码签名不符）
- **证据**：静态确定 —— `CodeVideo` 只有 `renderFramePng(time, options!)` 一个公开重载，源码中不存在 `width` / `height` 形参；`width` / `height` 实际是 `f_svg::SvgRenderOptions` 的字段与命名构造参数（`f_svg/src/SvgBitmap.cj:199-200`、`:225-228`）。当前写法按 Cangjie 命名实参规则无法解析（未知命名参数）；同时 `f_qwensvg/doc/spec/add-f-qwensvg/tasks.md:45` 的 8.1 仍标记 `[x]` 并声称“中英文示例 API 均能在 `src/` 找到公开声明”，与源码不符
- **描述**：使用者直接复制 README 的帧渲染示例会编译失败；README 是模块安装后的首要入口，影响按文档上手 `CodeVideo.renderFramePng`
- **建议**：改为 `scene.video().renderFramePng(0.4, options: SvgRenderOptions(width: 400, height: 300))` 并补 `import fountain::f_svg.SvgRenderOptions`（或使用默认选项 `renderFramePng(0.4)`）；同时更新 tasks 8.1 的验证表述/验证记录

### [一般] #26 `README_en.md` 与 `README.md` 不同步：缺少整段 CodeLanguage 快速开始及 summary / setOpacity / renderFramePng / CodeAudio.encode 示例
- **位置**：`f_qwensvg/README_en.md:26-50`（仅一个 Quick start 代码块）对照 `f_qwensvg/README.md:28-88`（7 个分节示例）；`README_en.md:52-59` 能力表与中文能力表基本同步
- **来源**：本次改动（`git blame -L 26,50 -- f_qwensvg/README_en.md` → `efeac3eae`）
- **判据**：review-checklist §13（`README_en.md` 与 `README.md` 不同步：章节、参数、示例缺失）+ §14.2（中英不同步的缺失）
- **证据**：静态确定 —— `README.md` 含 7 个 `###` 示例节（统一解析/摘要 `:28-36`、CodeImage `:38-45`、CodeVideo `:47-52`、CodeLanguage `:54-61`、CodeAudio 解码 `:63-69`、CodeAudio 编码 `:71-76`、AudioCodeBuilder `:78-88`）；`README_en.md` 全文仅 59 行、只有 `## Quick start` 一个代码块，检索 `summary()`、`setOpacity`、`renderFramePng`、`setContent`、`glyphByCharacter`、`strokeGuideSvg`、`CodeAudio.encode`、`.strokes()` 均 **0 命中**；英文版只覆盖了 `texts()` 与 AudioCodeBuilder，未展示 `CodeLanguage.setContent` / `glyphByCharacter` / `strokes`、`CodeAudio.encode` 与摘要用法
- **描述**：英文使用者按 `README_en.md` 看不到 CodeLanguage 编辑与笔顺提取、CodeAudio 从 PCM 编码、摘要计数等核心能力的示例，两版文档承诺范围不一致；文档入口与中文版的章节结构已经漂移
- **建议**：将 `README_en.md` 的 Quick start 按中文版补齐为对应小节（unified parse/summary、CodeImage、CodeVideo、CodeLanguage、CodeAudio decode/encode、AudioCodeBuilder），并同步修正 #25 的 `renderFramePng` 示例；发布前核对中英标题与小节一一对应

### [轻微] #27 模块设计「公开 API 草案」漏列多个对外可达的 public 成员，且选项结构体构造签名未文档化
- **位置**：`f_qwensvg/doc/f_qwensvg模块设计.md:148`（`CssKeyframeStop` 缺 `valueOf`）、`:162-163`（`CodeLanguageText` / `CodeLanguageStroke` 缺 `element` 字段）、`:179-180`（`AudioDecodeOptions` / `CodeAudioEncodeOptions` 缺公开 `init` 签名与默认值）、`:111`（`QwenSvgException` 缺公开 `init`）；对应源码 `f_qwensvg/src/CssAnimation.cj:43`、`f_qwensvg/src/CodeLanguage.cj:30`、`:68`、`f_qwensvg/src/CodeAudio.cj:165`、`:181`、`f_qwensvg/src/QwenSvgException.cj:64`
- **来源**：本次改动（`git blame -L 148,148 -- f_qwensvg/doc/f_qwensvg模块设计.md` → `efeac3eae`）
- **判据**：review-checklist §14.2（公开 API 未文档化，点名符号）+ §13（文档/API 清单与实现不同步）
- **证据**：静态确定 —— 源码公开声明中 `CssKeyframeStop.valueOf(property: String): ?String`、`CodeLanguageText.element: SvgElement`、`CodeLanguageStroke.element: SvgElement` 均为 `public`；`AudioDecodeOptions(peakLimit!: Bool = true, peakThreshold!: Float64 = 0.98, noiseSeed!: UInt64 = 0)` 与 `CodeAudioEncodeOptions(maxBins!: Int64 = 0, windowN!: Int64 = 512, groupSize!: Int64 = 16)` 为公开带默认值的构造器。`README.md`/`README_en.md`/`docs/Qwen-SVG技术文档.md`/`doc/f_qwensvg模块设计.md` 中检索 `valueOf`、`AudioDecodeOptions(`、`CodeAudioEncodeOptions(`（仅在 `:183` 作为默认值出现一次）均无 API 条目；设计文档仅列了 `element` on `CodeImageShape:134` 而漏列上述两处
- **描述**：模块唯一 API 参考（设计文档 §5）与实现不完全对应，使用者无法从文档得知如何取原始 DOM 元素（`element`）或按自定义限幅阈值 / 噪声种子 / `maxBins` / `groupSize` 构造选项与异常
- **建议**：补全 §5 草案中上述 public 字段/方法与三个 `init` 的完整签名与默认值（`AudioDecodeOptions`、`CodeAudioEncodeOptions`、`QwenSvgException`），或在 `docs/Qwen-SVG技术文档.md` 增加对应 API 段落；补一条类型/API 清单与源码公开声明逐项对照的校验

### [轻微] #28 `verification.md` 的需求数量自相矛盾且与 delta 规格实际条目不符
- **位置**：`f_qwensvg/doc/spec/add-f-qwensvg/verification.md:12`（写“共 19 条 ADDED 需求”）、`:16-20`（表格 5+3+4+3+7=22，且 `code-audio` 行写“7（拆分后 9 条需求头，含场景）”）；实际 `f_qwensvg/doc/spec/add-f-qwensvg/specs/*/spec.md` 共 23 条 `### Requirement:`（`qwensvg-document` 5、`code-image` 3、`code-video` 4、`code-language` 3、`code-audio` 8，后者含 16 条 Scenario）
- **来源**：本次改动（`git blame -L 12,12 -- f_qwensvg/doc/spec/add-f-qwensvg/verification.md` → `efeac3eae`）
- **判据**：review-checklist §13（文档记录与规格内容不一致）
- **证据**：静态确定 —— 逐文件统计 `### Requirement:`（副本 `specs/code-audio/spec.md` 8 条，`openspec/specs/code-audio/spec.md` 后来经 `add-audio-code-builder` 增补为 14 条）；`doc/spec/add-f-qwensvg` 副本的 5 份文件合计 23 条，与正文“19”及表格合计“22”均不一致
- **描述**：作为归档校验记录的 `verification.md` 自身计数不可追溯，后续再审计时难以判断哪些需求已核验；属记录失真而非实现缺陷
- **建议**：按 `doc/spec/add-f-qwensvg/specs/` 当前副本重新统计并统一正文/表格（23 条；`code-audio` 8 条需求头、16 个场景），或明确标注该记录对应某一历史版本并给出快照版本号

### [轻微] #29 `docs/README.md` 官方博客存档大小标注与实际文件不符
- **位置**：`f_qwensvg/docs/README.md:15`（“约 11 KB”）；实际文件 `f_qwensvg/docs/official/Qwen-SVG-blog.md` 为 14,088 字节（`wc -c`）
- **来源**：本次改动（`git blame -L 15,15 -- f_qwensvg/docs/README.md` → `41f325b39`）
- **判据**：review-checklist §13（文档记录的元数据与文件不符）
- **证据**：静态确定 —— 同表其余三行分别为精确字节数 14,847 / 15,729 / 37,459,476，均与实际文件一致；博客行写“约 11 KB”，实际 14,088 字节（约 13.8 KiB），偏差约 28%
- **描述**：存档索引的大小信息不准确，影响核对存档完整性；不影响正文
- **建议**：改为实际字节数 `14,088 字节`（或按统一口径写 `约 14 KB`），与其它三行口径一致

### [轻微] #30 技术文档解码流程称背景噪声权重“乘以对应 `gainDb`”，实现仅乘频带包络线性幅度
- **位置**：`f_qwensvg/docs/Qwen-SVG技术文档.md:159`；实现 `f_qwensvg/src/CodeAudioDct.cj:112-118`；对照 `f_qwensvg/doc/spec/add-f-qwensvg/design.md:61`
- **来源**：本次改动（`git blame -L 159,159 -- f_qwensvg/docs/Qwen-SVG技术文档.md` → `efeac3eae`）
- **判据**：review-checklist §13（文档描述与实现不一致）
- **证据**：静态确定 —— 实现仅写 `amplitude = pow(10.0, band.dbAt(frame.at) / 20.0)` 并 `addFrameBasis(buffer, start, n, bin, random * amplitude)`；`decodeCodeAudio` 未把 `frame.gainDb()`（`baseGainDb + gainOffsetDb`）或 `baseGainDb` 乘到噪声上；`design.md:61` 也只写“生成 [-1,1] 权重，乘以 10^(db/20)”。技术文档表述中的 `gainDb` 是独立属性名（`<audio>`/`<g>` 的组增益），与实现的纯频带包络幅度不同
- **描述**：按文档实现/核对 `<band>` 噪声会误以为背景噪声随组 `gainDb` 缩放，掩盖了实际语义（仅由包络 dB 换算幅度）
- **建议**：将技术文档 §6.4 第 4 步改为“按包络插值 dB 换算线性幅度 `10^(dB/20)` 后乘以确定性权重”，或若原意确实应乘帧增益则在实现中补齐并同步设计/测试；补一条“改变 `<g gainDb>` 不改变噪声电平”或相反语义的用例

### [轻微] #31 `add-audio-code-builder/verification.md` 的场景计数与测试映射和规格实际内容不符
- **位置**：`f_qwensvg/doc/spec/add-audio-code-builder/verification.md:11`、`:34`、`:19`；对照 `f_qwensvg/doc/spec/add-audio-code-builder/specs/code-audio/spec.md:5-87`、`f_qwensvg/src/AudioCodeBuilder_test.cj:243-277`
- **来源**：本次改动（`git blame -L 11,11 -- f_qwensvg/doc/spec/add-audio-code-builder/verification.md` → `51d56e667`）
- **判据**：review-checklist §13（文档记录与规格/产物内容不一致）+ §14.1（验收覆盖记录口径）
- **证据**：静态确定 ——
  1. `specs/code-audio/spec.md` 含 6 条 `### Requirement:` 与 **11** 条 `#### Scenario:`（2+2+3+1+2+1），`verification.md:11` 写“共 6 条 ADDED 需求、9 个场景”，`:34` 写“delta 的 9 个场景全部由上表用例执行”；`9` 实际是本变更新增的测试方法数（`AudioCodeBuilder_test.cj` 当时 9 个 `@TestCase`，见 `verification.md:9` 的 55+9=64），与场景数混用；
  2. `verification.md:19` 把“显式 samples”记在 `bandBoundsRoundTrip（含显式 samples）` 名下，但 `bandBoundsRoundTrip`（`AudioCodeBuilder_test.cj:243-255`）没有任何显式 `samples` 断言；对应的 `AudioCodeBuilder(samples: 1000)` 断言位于 `combinedSerializationRoundTrip`（`:274-275`）；
  3. `specs/code-audio/spec.md:73-78`“频带边界与显式 samples”一个场景含两个 WHEN，实际由 `bandBoundsRoundTrip`（频带边界）与 `combinedSerializationRoundTrip`（显式 samples）两个用例共同覆盖，表中未体现
- **描述**：归档校验记录对自身覆盖范围的计数与落点不可追溯：按表核对会误以为场景只有 9 个，且无法按表定位“显式 samples”的断言位置；属于记录失真，不影响实现行为
- **建议**：`verification.md:11/:34` 改为 11 个场景，并注明 9 个测试方法与场景的合并关系（`rejectsInvalidArguments` 合并覆盖 2 个非法参数场景；`bandBoundsRoundTrip` + `combinedSerializationRoundTrip` 共同覆盖“频带边界与显式 samples”）；表格将“显式 samples”改注到 `combinedSerializationRoundTrip`，或按场景逐行列出对应测试方法

### [轻微] #32 `fix-qwensvg-verify-warnings/verification.md` 任务数与 `tasks.md` 不符，且 WARNING-3 关闭结论与设计文档现状不符
- **位置**：`f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/verification.md:7`、`:24`；`f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/tasks.md:5-19`、`:12`；对照 `f_qwensvg/doc/spec/add-audio-code-builder/tasks.md:5-24` 与 `f_qwensvg/doc/f_qwensvg模块设计.md:111`、`:148`、`:162-163`、`:179-180`
- **来源**：本次改动（`git blame -L 7,7 -- f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/verification.md` → `860dff026`，全部文件新增于该提交）
- **判据**：review-checklist §13（记录与产物不一致）+ §14.1（验收口径）
- **证据**：静态确定 ——
  1. `fix-qwensvg-verify-warnings/tasks.md` 只有 **9** 个勾选任务（1.1–1.3、2.1–2.3、3.1–3.3），`verification.md:7` 写“**11** 项任务全部完成（见 `tasks.md`）”；11 项恰为 `add-audio-code-builder/tasks.md` 的任务数（11/11），疑为沿用上一变更模板未更新；
  2. `verification.md:24` 写“WARNING-3（设计文档 API 草案漂移）已消除：按源码公开声明校准……”，`tasks.md:12` 的验证口径是“逐项核对 `grep "public "` 输出”；但 #27 已确认 `doc/f_qwensvg模块设计.md` 第 5 节仍漏列 `CssKeyframeStop.valueOf`、`CodeLanguageText.element`、`CodeLanguageStroke.element` 及 `AudioDecodeOptions` / `CodeAudioEncodeOptions` / `QwenSvgException` 的公开构造签名（`doc/f_qwensvg模块设计.md:148`、`:162-163`、`:179-180`、`:111`），说明“逐项核对”未覆盖全部公开声明，关闭结论过强（与 #27 同一根因，本部分不重复计缺陷，仅记验收记录失真）
- **描述**：验收记录与产物互相对不上：任务完成数可被直接证伪；WARNING-3 的“逐项一致”表述无法由现有设计文档支撑，后续审计会误以为 API 草案已完整校准
- **建议**：`verification.md:7` 改为 9 项（或与 `openspec instructions apply --change fix-qwensvg-verify-warnings --json` 输出对齐后填写）；`verification.md:24` 将结论限定为“已修正本次列出的漂移项（`AudioDecodeOptions`/`CodeAudioEncodeOptions` 字段与 struct、移除 `CosineFrame.audio`、`BandEnvelope.knots()`、`strokeGuideSvg` 签名、`CodeAudio` 访问器、`inkElementOrNone`）”，其余 public 成员/构造签名补齐后再宣称消除；`tasks.md:2.2` 的验证手段改为将文档声明与 `grep "public "` 输出逐条 diff（而不是只确认“不再出现旧占位文本”）

### [轻微] #33 `fix-qwensvg-verify-warnings` 分组增益场景的设计声明与测试断言不一致，且“跨 16 帧分组”只校验了首个分组
- **位置**：`f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/design.md:44`；`f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/specs/code-audio/spec.md:31-35`；`f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/verification.md:23`；对照 `f_qwensvg/src/AudioCodeBuilder_test.cj:300-316`、`f_qwensvg/src/CodeAudio.cj:95`
- **来源**：本次改动（`git blame -L 300,316 -- f_qwensvg/src/AudioCodeBuilder_test.cj` → `860dff026`）
- **判据**：review-checklist §13（文档/验收口径与测试产物不一致）+ §14.1（遗漏验收项）
- **证据**：静态确定 ——
  1. `design.md:44` 的风险缓解写“断言 `gainOffsetDb <= 1e-9` 与 `baseGainDb == ceil(baseGainDb)`，并只要求跨 16 帧边界后分组独立”；`specs/code-audio/spec.md:34` 写“`gainOffsetDb <= 0`”与“同一 16 帧分组内的帧共享相同的 `baseGainDb()`”；实际用例 `groupGainOffsetNonPositive`（`AudioCodeBuilder_test.cj:302-316`）断言的是 `frame.gainOffsetDb <= 0.0`（`:310`）和 `frames[0..16)` 的 `baseGainDb` 相等（`:312-315`），**没有任何跨第 16 帧边界的断言**——“只要求跨 16 帧边界后分组独立”并未落地；
  2. 规格场景的 WHEN 特意用 `duration: 0.4`（400 帧，跨 25 个分组）强调“跨越 16 帧分组边界”，但测试若遇到“全 400 帧共用同一个全局 `groupGainDb`”的回归仍会通过（前 16 帧相等依然成立）；`verification.md:23` 的“同 16 帧分组共享 `baseGainDb`”也没有限定“仅首组”；
  3. 规格写 `baseGainDb()`（方法调用），实际 `CosineFrame.baseGainDb` 是公开字段（`CodeAudio.cj:95`），同句中的 `gainOffsetDb` 又按字段写法，且测试按字段访问（`:309`、`:310`）
- **描述**：作为验收证据的用例比规格/设计承诺弱：缺少分组边界另一侧的断言，无法证明“每 16 帧一组”的划分逻辑；同时设计风险项、规格场景与测试三处对容差（`1e-9` vs `0`）和访问形式（`baseGainDb()` vs 字段）表述不一致。生产实现本身按 `frameIndex..groupEnd` 正确分组（`AudioCodeBuilder.cj:290-322`），属验收记录/测试覆盖问题而非行为缺陷
- **建议**：在 `groupGainOffsetNonPositive` 中补充遍历所有分组（`for (start in 0..400 step 16)`）断言组内 `baseGainDb` 相同，并至少断言第 17 帧与第 1 帧的组归属/增益按预期变化（如组 0 与组 1 增益各自等于组内最大值上取整，避免单一全局增益误判）；统一 `design.md:44` 与规格/测试的容差（`<= 0`）和 `baseGainDb` 字段写法

## 优化可行性方案

> 不是缺陷，是"还能更好"。本模块未提供任何基准 / profile 数据，以下均为「无基线（待验证）」，不计入修复清单、不进 `tasks.md`。

### [堆内存] `AudioCodeBuilder.build` / `encodeCodeAudio` 全量驻留每帧系数数组，可按分组流式计算

- **现状**：`AudioCodeBuilder.cj:253-289` 把整段音频每帧的 `Array<Float64>(n)` 存入 `allCoeffs`（以及 `frameMaxima`），量化与分组增益在 `:290-322` 才统一消费；`encodeCodeAudio` 同样在 `CodeAudioDct.cj:231-256` 全量收集 `allCoeffs`。总驻留元素数 ≈ `frameCount · N ≈ totalSamples`，即一份与 PCM 等大的 Float64 缓冲（文档 `docs/Qwen-SVG技术文档.md:185` 称 builder“不分配整段 PCM 缓冲”，但系数缓冲规模与 PCM 同阶），长时长/大 `windowN` 时峰值随总时长线性增长
- **方案**：分组大小远小于总帧数（builder 16 帧；编码为 `options.groupSize`），只需先算组内 16 帧的 `frameMax` 求组增益，再逐帧量化并写入 `frames`，随后丢弃该组系数；把 `allCoeffs` 改为每组 `ArrayList<Array<Float64>>`（长度 ≤ groupSize），或两遍扫描（第一遍仅保留 `frameMaxiam` 并即时建帧？需保留系数，故按组保留）
- **方案（具体落点）**：`AudioCodeBuilder.cj:252-322` 外层按 `frameIndex..groupEnd` 计算 `coeffs` + `frameMax` → 求 `groupGainDb` → `quantizeBuilderFrame` → 丢弃；`CodeAudioDct.cj:231-341` 同构改造
- **预期**：峰值系数缓冲由 O(totalSamples×8B) 降到 O(groupSize×N×8B)（ builder 约降为 1/16 量级，取决于总帧数），`decode()` 不受影响
- **代价**：代码结构改动（两处循环重排），不改变数值结果；组内需保存 ≤ groupSize 帧系数
- **验证**：同输入（如 10s / 60s、`N=512`、含多音调）对 `getAllocatedHeapSize()` / `getUsedHeapSize()` 与 RSS 采样多轮，比较改前改后峰值与序列化输出一致性
- **证据状态**：`无基线（待验证，不进 tasks）`

### [堆内存] `CosineFrame` 每帧同时持有 `entryList` 与 `coefficientMap` 两份表示

- **现状**：`CodeAudio.cj:97-98`、`:118-122` 构造时为每帧建立 `HashMap<Int64, Int64>`，与 `entryList` 内容重复；每帧对象额外一个 HashMap 头与桶数组，帧数多（如 1000+ 帧）时对象数与分配量线性放大，且构建时逐项 `add`
- **方案**：`qOf(bin)` 改为在有序 `entryList` 上二分（`entryList` 已保证按 bin 升序，见 `CodeAudio.cj:125` 与构造路径 `parseBinsText` / `sortAudioBins` 约束），或首次 `qOf` 时惰性建表；去掉构造期 HashMap 构建
- **预期**：每帧少一份 O(entries) 的哈希表存储与一次构建；峰值堆与对象计数下降（需基线实测）
- **代价**：`qOf` 由 O(1) 期望变为 O(log entries)（entries ≤ maxBins 常为小集合；O(log k) 对 k≤512 可接受）；需在 `CosineFrame` 构造处确保/校验有序不变量（或对未排序输入兜底）
- **验证**：`decode()` 同输入耗时与 `getAllocatedHeapSize()` 对照；测试 `weight` / 噪声跳过路径结果不变
- **证据状态**：`无基线（待验证，不进 tasks）`

### [CPU] `decodeCodeAudio` / `encodeCodeAudio` 在样本级重算三角函数基函数，可复用预计算表

- **现状**：`decodeCodeAudio` 的 `addFrameBasis`（`CodeAudioDct.cj:57-63`）对每个 `(帧, 频点, r)` 调 `codeAudioBasis`（每次 1 次 `sin` + 1 次 `cos`）；`encodeCodeAudio`（`CodeAudioDct.cj:237-246`）对每个 `(帧, k, r)` 内联算 `sin`（窗口表已预计算）与 `cos(phase)`；而 `AudioCodeBuilder.build`（`AudioCodeBuilder.cj:246-251`）已预计算 `2N×N` 基函数表。相同 `N` 下编码/解码的三角函数调用量与 `frames × 2N × N` 成正比
- **方案**：解码按 `(N)` 预计算 `basis[2N][N]`（或按需 `(k, r)` 缓存）并在同一 `decode` 调用内复用；编码复用 `codeAudioBasis` 预计算表（或至少按帧缓存 `window[r]·cos(phase)` 表）以与 builder 对齐；或按实际用到的 bin 子集提前构建
- **预期**：减少每次编解码的 `sin`/`cos` 调用（幅度需实测；可能改善长音频/多频点帧的延迟）
- **代价**：`2N×N` 表内存（`N=512` 约 2MB Float64，按 `decode` 生命周期释放）；内存换 CPU，大 `N` 时需权衡（见 OOM 上限）
- **验证**：`cjpm bench -O2` 同环境对照，分别跑 builder 脚本与 `CodeAudio.encode` / `decode` 固定输入（如 73,168 采样、`N=512`），记录中位数与离散度；`cjprof record/report` 看 `sin`/`cos`/`codeAudioBasis` 自耗时占比
- **证据状态**：`无基线（待验证，不进 tasks）`

### [CPU] `audioToSvg` / `packBinsText` / `decodeCodeAudio` 经公开 getter 复制容器并重复排序

- **现状**：`CodeAudio.frames()` / `bands()` / `CosineFrame.entries()` / `BandEnvelope.knots()` 都返回 `ArrayList` 拷贝（`CodeAudio.cj:59-61`、`:126-128`、`:293-299`）；内部高频路径也走这些拷贝：`audioToSvg` 取 `audio.frames()`/`bands()`/`frame.entries()`，`decodeCodeAudio` 每帧 `frame.entries()` 新建列表，`packBinsText` 又复制一次并再次 `sortAudioBins`（对已经有序的 `frame.entries()` 结果重复 O(k²) 插入排序）
- **方案**：为同包内部调用提供只读内部字段访问（`frameList` / `entryList` 已是 internal 可直接用），`audioToSvg` / `packBinsText` 增加“假定已排序”的内部变体或直接迭代 `entryList`；公开 getter 保留拷贝语义不变；内部路径避免每帧复制与重复排序
- **预期**：每帧减少 1-2 个 `ArrayList` 副本与一次排序（帧数多、bins 大时收益更明显）
- **代价**：内部/公开访问边界需注意不暴露可变引用（`internal` 仅包内可见）；排序不变量需在内部构造路径保持或加断言
- **验证**：同输入对照 `toSvg()` / `decode()` 多轮耗时与分配量；已有往返测试保证输出不变
- **证据状态**：`无基线（待验证，不进 tasks）`

### [堆内存] `summary()` 为取计数物化全部形状/文本/字形视图，并复制每字形的笔顺列表

- **现状**：`QwenSvgDocument.summary()`（`QwenSvgDocument.cj:122-152`）通过 `image.shapes()` / `groups()` / `gradients()`、`language.texts()` / `glyphs()` 取 `.size`：`shapes()` 为每个形状构造 `CodeImageShape` 并解析 `id/fill/stroke/opacity`（`CodeImage.cj:74-85`），`texts()` 构造每个 `CodeLanguageText`，`glyphs()` 为每个字形 `stableSortStrokeEntries` 排序并复制到新的 `ArrayList<CodeLanguageStroke>`（`CodeLanguage.cj:147-211`、`:128-130`），`audios()` 完整解析每个 `<audio>` 的帧/频带（`QwenSvgDocument.cj:126-132`）后只看 `frameCount()` / `bandCount()`；这些对象随元素数线性分配且用完即弃
- **方案**：在 `QwenSvgDocument` 增加只计数的单遍遍历路径（谓词直接计数，不构造视图对象、不复制笔顺序列表、不解析音频帧体）；或至少在 `summary()` 中复用同一棵遍历结果；`<audio>` 计数只数元素/直接子节点而不走 `CodeAudio.fromDocument`
- **预期**：`summary()` 的分配量从 ~每形状/文本/字形/笔顺一个对象降为常数级附加，元素数越多收益越明显；需与当前实现对照
- **代价**：计数逻辑与视图提取可能漂移，需要共享谓词定义或测试锁定两者一致；DOM 可编辑，不能跨编辑缓存
- **验证**：同文档（如 1,000 形状 + 200 文本 + 1,000 字形/5,000 笔顺）循环调用 `summary()`，读取 `getAllocatedHeapSize()` 与 `getUsedHeapSize()`、记录耗时中位数；与改前 `summary()` 结果逐项相等
- **证据状态**：`无基线（待验证，不进 tasks）`

### [CPU] `summary()` 与 `glyphByCharacter`/`glyphById` 每次调用重复整树遍历

- **现状**：`summary()` 依次触发 `shapes()`/`groups()`/`gradients()`（3 次 `qwenCollectDescendants`）、`texts()`/`glyphs()`（2 次全树 + 每组再遍历）、`audios()` 与 SMIL 标签收集，单次至少 6 次 O(N) 遍历（`QwenSvgDocument.cj:122-152`、`CodeImage.cj:74-108`、`CodeLanguage.cj:147-171`）；`glyphByCharacter`（`CodeLanguage.cj:214-221`）与 `glyphById`（`:224-235`）每次都调用 `this.glyphs()`（重新整树遍历、构造全部字形并排序），`strokeGuideSvg` 再调 `glyphById` 一次（`:260-263`）
- **方案**：为只读查询提供单遍收集/索引（如一次遍历同时生成需要计数的指标；`CodeLanguage` 对字形按 character/id 建临时或按代次失效的索引）；编辑 API（`setContent` 等）使文档变化时标记失效或直接不缓存
- **预期**：元素数 N 与查询次数 k 下，从 O(k·N log n) 降到 O(N + k)（量级推断，需实测）
- **代价**：引入失效管理或 API 生命周期约定；缓存命中低时可能不划算，需先测调用分布
- **验证**：1000 元素/100 字形文档上 1000 次 `glyphByCharacter`/`glyphById` 与 `summary()`，`cjpm bench -O2` 记录中位数/离散度，`cjprof record/report` 看 `qwenCollectDescendants`/`glyphs` 自耗时占比；同时确认编辑后结果一致
- **证据状态**：`无基线（待验证，不进 tasks）`

### [CPU] 多帧渲染时每帧重建关键帧属性表与重复解析 transform 两端

- **现状**：`CodeVideo.sample(time)` 每次经 `CssAnimationSet.apply`（`CssAnimation.cj:217-239`）对每个动画扫描整棵 DOM 匹配选择器（`collectMatchingElements`），再 `evaluateKeyframes` 每个属性重建 `offsets`/`values` 列表并按属性扫描 `rule.stops`（`:941-986`）；`interpolateCssValue` 对 `transform` 调用 `CssTransform.interpolateCssTransform`（`CssTransform.cj:113-116`），每次都对 `from`/`to` 两端重新 `parseCssTransform`（`:36-88`），随后 `StringBuilder` 格式化输出；帧数×动画数×属性数×目标元素数放大这些重复工作
- **方案**：`CssKeyframesRule` 解析后预计算不可变的「属性序列 + 每属性 offsets/values」结构，采样只做插值；`CssTransform` 为规则内固定 `from`/`to` 字符串缓存解析后的 `CssTransformFunction`（随规则对象生命周期，注意与发现 #23 的封装改造一起设计）
- **预期**：多帧场景减少每帧的集合分配与 transform 字符串重复解析；具体幅度依赖帧数/规则数/目标数
- **代价**：增加缓存结构与失效/生命周期管理；若单帧一次性调用，预计算收益可能被成本抵消
- **验证**：固定文档（20 条动画 × 20 个目标 × 64 姿态关键帧）渲染 100/300 帧，`cjpm bench -O2` 对比总耗时、`cjprof` 看 `parseCssTransform`/`evaluateKeyframes` 自耗时占比与 `getAllocatedHeapSize()`
- **证据状态**：`无基线（待验证，不进 tasks）`

## 文件覆盖

> 与 `reviews/202612191545_f_qwensvg/files/f_qwensvg.txt` 的 52 个文件一一对应，全部读完；按原清单顺序排列（原 part1 13 个 `.cj`、part2 11 个 `.cj`、part3 13 个 `.md`、part4 15 个 `.md`）。

| # | 文件 | 类型 | 已读 | 说明 |
| --- | --- | --- | --- | --- |
| 1 | `f_qwensvg/README.md` | .md | ✅ | 见发现 #25（`renderFramePng` 示例不可编译）；依赖/安装/版本 `1.3.2029`、链接、其余示例签名与能力表核对一致 |
| 2 | `f_qwensvg/README_en.md` | .md | ✅ | 见发现 #26（缺少 CodeLanguage 等整节示例，与 README.md 不同步）；链接与版本一致，示例本身其余 API 均存在 |
| 3 | `f_qwensvg/doc/f_qwensvg模块设计.md` | .md | ✅ | 见发现 #27（API 草案漏列公开成员/构造签名）；D1–D9、依赖/目录/编译选项、§6 验收点与源码核对，除已记录项外一致；未运行测试 |
| 4 | `f_qwensvg/doc/spec/add-audio-code-builder/design.md` | .md | ✅ | D1–D8 与 proposal/spec/源码逐项核对：帧范围、5 ms 淡入淡出、`2N×N` 基函数表（N=512 约 4 MiB）计算正确，D4 量化公式与 add-f 规格 `g_m` 口径一致，D7 路径 `builder.*` 与 `AudioCodeBuilder.cj:105-208` 一致；无内部矛盾 |
| 5 | `f_qwensvg/doc/spec/add-audio-code-builder/proposal.md` | .md | ✅ | 公开签名（`AudioCodeBuilder` init/addTone/addChord/addBandNoise/build/toSvg）与 `AudioCodeBuilder.cj:96-211`、`:330-332` 一致；变更范围、文档更新与 tasks/verification 对应；无失效路径 |
| 6 | `f_qwensvg/doc/spec/add-audio-code-builder/specs/code-audio/spec.md` | .md | ✅ | 6 条 ADDED 需求、11 条场景；默认值、校验区间（含 `[0, windowN]` 与 `bandRange` 半开区间一致）、时长推断（1280/640）、往返断言与实现/测试核对一致；场景计数问题见发现 #31（verification 一侧） |
| 7 | `f_qwensvg/doc/spec/add-audio-code-builder/tasks.md` | .md | ✅ | 11 个任务全部勾选，与 `verification.md:7` 的 11/11 对齐；4.4 复用的 1242/1242 与 `add-f-qwensvg/verification.md:10` 一致；4.1 的“文档中出现的公开符号均能在 `src/` 找到声明”对新增 builder 示例成立（README 既有 CodeVideo 示例问题归 #25，不重复） |
| 8 | `f_qwensvg/doc/spec/add-audio-code-builder/verification.md` | .md | ✅ | 见发现 #31（场景数 9 vs 11、表格把显式 samples 归到 `bandBoundsRoundTrip`）；Red/Green 数字 55+9=64 自洽；副本与 `openspec/changes/archive/2026-12-19-add-audio-code-builder/` 内容一致 |
| 9 | `f_qwensvg/doc/spec/add-f-qwensvg/design.md` | .md | ✅ | D1–D8 与 `src/` 及当前规格核对，未发现新增矛盾；D3/D5 与实现语义一致；无 TODO/占位 |
| 10 | `f_qwensvg/doc/spec/add-f-qwensvg/proposal.md` | .md | ✅ | 能力清单与改动范围核对；根 `cjpm.toml` 依赖、根 `.modules` 登记、根 `README.md` / `README_en.md` 模块表均存在 |
| 11 | `f_qwensvg/doc/spec/add-f-qwensvg/specs/code-audio/spec.md` | .md | ✅ | 8 条 ADDED 需求；别名清单与 `CodeAudioParser.cj:215-290` 及技术文档 §6.3 表一致；`bins`、公式、包络插值、WAV 偏移（22/24/40）与实现/测试核对一致；`:88`“采样率与 `decode()` 一致的采样点数”措辞略歧义（场景已澄清），未单列问题 |
| 12 | `f_qwensvg/doc/spec/add-f-qwensvg/specs/code-image/spec.md` | .md | ✅ | 3 条需求；形状标签、`usesGradient`、`opacity` 提取、按 id 编辑与越界 `InvalidAttribute` 均与 `CodeImage.cj`/`CodeImage_test.cj` 一致；无内部矛盾 |
| 13 | `f_qwensvg/doc/spec/add-f-qwensvg/specs/code-language/spec.md` | .md | ✅ | 3 条需求；文本字段与缺省值、字形 `data-glyph`/`data-text`、`ink`/`median` 与 `data-order` 排序、`inkPath()`、`glyphByCharacter`/`glyphById`、`strokeGuideSvg` 签名（`glyphId: String`，无 `options`）与 `CodeLanguage.cj:98-262` 一致 |
| 14 | `f_qwensvg/doc/spec/add-f-qwensvg/specs/code-video/spec.md` | .md | ✅ | 4 条需求；steps/缓动/transform 插值、delay/iteration/direction/fill、选择器与 SMIL 叠加、时长/帧渲染场景数值做推演核对（7.0 s、0.5、-27 等）自洽；与实现不一致处的根因已由 #14/#17 记录（无限 SMIL、warnings/属性白名单），不重复计数 |
| 15 | `f_qwensvg/doc/spec/add-f-qwensvg/specs/qwensvg-document/spec.md` | .md | ✅ | 5 条需求；混合文档摘要计数（shapes 5 / groups 2 / gradients 1 / animations 1 / keyframeRules 1 / texts 1 / glyphs 1 / audioElements 1 / cosineFrames 2 / bands 1）与 `QwenSvgDocument_test.cj:56-75` 一致；异常模型与 `QwenSvgException.cj:21-72` 一致（6 种 kind、path 拼入消息） |
| 16 | `f_qwensvg/doc/spec/add-f-qwensvg/tasks.md` | .md | ✅ | 23/23 任务勾选；8.1 “中英文示例 API 均能在 src 找到公开声明”与发现 #25 矛盾；8.2/8.3 记录为历史声明，只读未复跑 |
| 17 | `f_qwensvg/doc/spec/add-f-qwensvg/verification.md` | .md | ✅ | 见发现 #28（需求数量 19/22/23 不一致）；测试总数等为历史记录未复跑（当前测试标注数与后续变更记录见 part4 范围） |
| 18 | `f_qwensvg/doc/spec/capability-purposes.md` | .md | ✅ | 与 `openspec/specs/{qwensvg-document,code-image,code-video,code-language,code-audio}/spec.md` 的 `## Purpose` 逐字核对一致 |
| 19 | `f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/design.md` | .md | ✅ | D1–D4 与 proposal 一致，D4 声明不触碰 `add-f-qwensvg/` 与 `add-audio-code-builder/` 副本（与现状一致）；D2 临时改动点 `quantizeBuilderFrame` 的 `maxBins` 与 `offsetDb` 在 `AudioCodeBuilder.cj:315`、`:432` 存在；风险项口径与规格/测试不一致见发现 #33 |
| 20 | `f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/proposal.md` | .md | ✅ | 3 个 WARNING 的范围与 `verification.md` 对应；不改变生产行为与 `git show --stat 860dff026`（仅测试、设计文档、spec 副本、Purpose）一致；`capability-purposes.md` 存在（part3 已核对） |
| 21 | `f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/specs/code-audio/spec.md` | .md | ✅ | MODIFIED 需求正文与 `add-audio-code-builder/specs/code-audio/spec.md:35` 逐字一致（未改变既有契约），追加的 2 个场景（maxBins 截断、分组增益）与 `maxBinsTruncatesEntries`/`groupGainOffsetNonPositive` 对应，无规格冲突；场景断言口径问题见发现 #33 |
| 22 | `f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/tasks.md` | .md | ✅ | 9 个勾选任务（1.1–1.3、2.1–2.3、3.1–3.3）；`verification.md:7` 的“11 项”与 2.2 验证口径问题见发现 #32；1.2/1.3 的 Red→Green 步骤与 verification 数字（64+2=66）一致 |
| 23 | `f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/verification.md` | .md | ✅ | 见发现 #32（任务数 11 vs 9、WARNING-3 关闭结论过强）与发现 #33（分组增益验收描述）；`openspec --archived` 7/7→8/8 与 `openspec/changes/archive/` 现有 8 个归档目录数量一致；副本与归档内容一致 |
| 24 | `f_qwensvg/docs/Qwen-SVG技术文档.md` | .md | ✅ | 见发现 #30（背景噪声 `gainDb` 表述）；§6.3 别名表/默认值/序列化规范、§6.4–6.6 公式与流程、§7 统一文档逐项对照源码一致；`<band index>`/属性插值/无限时长/`animation-play-state` 等已由 part1/part2 记录，不重复计数 |
| 25 | `f_qwensvg/docs/README.md` | .md | ✅ | 见发现 #29（博客存档大小标注）；存档索引、相对链接、来源/版权说明与目录结构核对，链接均可解析 |
| 26 | `f_qwensvg/docs/official/Qwen-SVG-README.md` | .md | ✅ | 官方英文 README 原文件存档完整（129 行，Overview→Citation→Star History）；来源与存档说明见 `docs/README.md:12-13`；原始相对链接 `README.zh-CN.md`/`README.md` 在改名存档下不指本地文件，属原样存档提示 |
| 27 | `f_qwensvg/docs/official/Qwen-SVG-README.zh-CN.md` | .md | ✅ | 官方中文 README 原文件存档完整（134 行，概要→引用）；来源见 `docs/README.md:12`；无内容截断 |
| 28 | `f_qwensvg/docs/official/Qwen-SVG-blog.md` | .md | ✅ | 博客正文存档含来源/发布时间/存档日期头（`:3-5`），正文完整（114 行，Overview→Citation）；大小元数据问题见发现 #29 |
| 29 | `f_qwensvg/src/AudioCodeBuilder.cj` | .cj | ✅ | 见发现 #1、#2、#3、#6、#7、#8、#9、#11；优化方案 1、3 |
| 30 | `f_qwensvg/src/AudioCodeBuilder_test.cj` | .cj | ✅ | 测试覆盖默认/非法参数/单音调/和弦/增益/确定性/频带/边界/截断/分组；未发现失效断言 |
| 31 | `f_qwensvg/src/CodeAudio.cj` | .cj | ✅ | 见发现 #1、#3、#5、#7、#11；`weight`/`qOf`/`inferredSamples` 逻辑核对 |
| 32 | `f_qwensvg/src/CodeAudioDct.cj` | .cj | ✅ | 见发现 #1、#2、#5、#6、#7；优化方案 1、2、3、4 |
| 33 | `f_qwensvg/src/CodeAudioDct_test.cj` | .cj | ✅ | 单帧/双帧重叠、权重、频点、噪声、限幅、WAV 头与样本测试；未发现失效断言 |
| 34 | `f_qwensvg/src/CodeAudioEncode_test.cj` | .cj | ✅ | 编解码往返、maxBins、打包、序列化、空/非法输入；未发现失效断言 |
| 35 | `f_qwensvg/src/CodeAudioParser.cj` | .cj | ✅ | 见发现 #1、#2、#3、#4、#5、#7、#9、#10；优化方案 4 |
| 36 | `f_qwensvg/src/CodeAudioParser_test.cj` | .cj | ✅ | 别名/默认/多段 bins/非法配置/组增益/包络插值/序列化往返；未发现失效断言（`at="0s"` 未解码，见发现 #5） |
| 37 | `f_qwensvg/src/CodeImage.cj` | .cj | ✅ | 形状/分组/渐变/路径索引、按 id 编辑、PNG 渲染与规格逐项核对一致；`renderPng` 正数校验并由 `SvgRenderOptions` 默认 `maxPixels`（64M）兜底；未发现缺陷（公开类型/方法对外可达） |
| 38 | `f_qwensvg/src/CodeImage_test.cj` | .cj | ✅ | 索引、编辑、越界/NaN、PNG 确定性断言有效；未覆盖 `renderPng` 非正宽高与 `setFill` 空串抛出（轻微测试缺口） |
| 39 | `f_qwensvg/src/CodeLanguage.cj` | .cj | ✅ | 见发现 #13（未转义 `d`）、#21（`inkElementOrNone` public 仓内无引用说明）；笔顺排序延续 #8；`strokeGuideSvg` 插值 `append` 延续 #9；文本/字形提取与规格一致 |
| 40 | `f_qwensvg/src/CodeLanguage_test.cj` | .cj | ✅ | 多语种文本、改写越界、笔顺排序/缺省、查找、指引 SVG 断言有效；未覆盖路径含引号转义 |
| 41 | `f_qwensvg/src/CodeVideo.cj` | .cj | ✅ | 见发现 #14（无限 SMIL `duration`）、#20（持久 `SvgTimeline` 告警副作用）、#21（死字段 `document`）、#23（`keyframes()` 共享可变集合）；`sample` 不修改原文档已核对 |
| 42 | `f_qwensvg/src/CodeVideo_test.cj` | .cj | ✅ | 插值、steps、不修改原文档、SMIL 叠加、时长、迭代/方向/fill、选择器、帧渲染覆盖；未覆盖无限 SMIL 时长、超大 `time`/迭代数、简写顺序用例 |
| 43 | `f_qwensvg/src/CssAnimation.cj` | .cj | ✅ | 见发现 #12、#15、#16、#17、#18、#21、#22、#23、#24；`@keyframes`/长写/缓动/贝塞尔、选择和放大括号、`normalizeTimingFunction` 逐段核对；测试辅助与公开 DTO 均被引用 |
| 44 | `f_qwensvg/src/CssAnimation_test.cj` | .cj | ✅ | 解析、长写、非法偏移/时长、未知关键字告警、steps 归一化/求值断言有效；未覆盖简写边界与属性白名单 |
| 45 | `f_qwensvg/src/CssTransform.cj` | .cj | ✅ | `parseCssTransform`/`splitCssTransformArgs`/`interpolateCssTransform` 语义与注释（同构插值否则离散）一致；见发现 #21（不可达 `functions.isEmpty()`）；未见独立缺陷 |
| 46 | `f_qwensvg/src/QwenSvgDocument.cj` | .cj | ✅ | 见发现 #19（视图惰性缓存竞态）、#22（三份 parse 包装重复）；解析异常包装、摘要计数、序列化、帧渲染与规格逐项核对；`summary()` 性能候选见优化方案 1/2 |
| 47 | `f_qwensvg/src/QwenSvgDocument_test.cj` | .cj | ✅ | 摘要计数、四视图、无音频 None、畸形 XML ParseError、往返、帧渲染、字节入口断言有效；未覆盖文件路径入口 |
| 48 | `f_qwensvg/src/QwenSvgException.cj` | .cj | ✅ | 异常类别与路径拼接、工厂函数；工厂均被全模块引用 |
| 49 | `f_qwensvg/src/QwenSvgException_test.cj` | .cj | ✅ | kind/path/message 与枚举名测试；断言有效 |
| 50 | `f_qwensvg/src/QwenSvgSummary.cj` | .cj | ✅ | 10 个计数字段与 internal 构造；字段由 `QwenSvgDocument.summary` 使用，public 字段对外可达 |
| 51 | `f_qwensvg/src/QwenSvgTestSupport_test.cj` | .cj | ✅ | `qwenTestNear`/`qwenTestPNG`/`qwenTestExpectKind` 均为测试辅助，已被多处测试引用 |
| 52 | `f_qwensvg/src/QwenSvgUtil.cj` | .cj | ✅ | 见发现 #3、#4、#9、#11；其余 internal 工具（解析/格式化/属性/类名/收集）逐项核对引用，均被本模块或测试使用 |

合计：`.cj` 24 个 / `.md` 28 个 / 共 52 个，全部读完。

## 覆盖自检

| 维度 | 命中 | 未命中时的说明 |
| --- | --- | --- |
| 正确性 / 设计 / 语言特性 / 可读性 / 安全性 | 20 | 正确性与边界见 #1-#5、#10-#11、#14-#20、#25-#26；设计/封装见 #23、#27；安全性见 #13（XML 转义/注入）；语言特性上 `Option` 显式匹配、值类型/引用语义、`Int64` 溢出策略均按文档核对，未发现其他误用；无凭据/越权/SQL 路径 |
| §1 死代码 | 2 | 已逐个 private/internal 符号全模块 grep 引用；public 顶层对外可达不判；命中 #7（`FrameCoefficientEntry.magnitude` 写入未读、不可达防御分支）、#21（`CodeVideo.document` 只写不读、`parts.isEmpty()`/`functions.isEmpty()` 不可达）；`CodeLanguageGlyph.inkElementOrNone` 为对外 API 零引用仅记信息；无未使用 import |
| §2 重复逻辑 | 3 | 命中 #6（builder 与 encode 的 q9 分组增益/量化/选峰重复且已出现基准与选峰差异）、#8（插入排序三处、分词循环两处、π 常量三处）、#22（CSS 选择器 DFS 重写 `qwenCollectDescendants`、`QwenSvgDocument.parse` 三重载包装重复）；其余按要求逐对比较后保留 |
| §3 空实现 | 0 | 全模块检索 `TODO`/`FIXME`/`UnsupportedException`/空函数体/空 `catch` 均无命中；`case None => ()` 均为可选属性缺省分支；`parse` 的 `catch (SvgException)` 均重新抛出 `QwenSvgException(ParseError)` |
| §4 栈溢出 | 0 | 递归仅 `qwenInsideTag`、`collectDescendantsDfs`/`qwenCollectDescendants`、`collectMatchingElements`，沿 SVG DOM 深度且受 `f_svg` 解析默认 `maxDepth=512` 约束；无自引用结构、无按输入长度的递归 |
| §5 OOM | 3 | #1（`data-samples`/`data-n` 与 builder 尺寸无上界导致巨量分配/OOM 或超长循环）、#12（`@keyframes` 逗号偏移逐份克隆声明 map 的 O(L²) 内存放大）、#20（畸形 SMIL 重复采样向共享 `timeline.warnings` 无界追加）；其余无全局无界容器/无全量任务提交 |
| §6.1 热点瓶颈 | 0 | 未提供任何 profile / bench 数据，热点结论不成立；疑似热点（decode/encode 三角函数、序列化复制排序、`summary`/`glyphBy*` 重复遍历、每帧重建关键帧表、`setContent` O(n²)）全部列入「优化可行性方案」与「待验证假设」 |
| §6.2 大粒度锁 | 0 | 全模块无 `synchronized`/互斥锁/原子操作，无临界区 |
| §6.3 并发串行 | 0 | 无 `spawn`/`Future`/线程池/队列/批处理配置 |
| §6.4 低效算法 | 0 | 无实测耗时占比不判缺陷；候选已列入「待验证假设」#1-#10 |
| §6.5 低效代码模式 | 1 | #9（`StringBuilder.append` 吃插值串，序列化多处）；已核对无循环 `+` 拼串、无逐元素 `Array(n){i =>}` 复制、无 `toArray()` 只读转数组误用、无 `String.fromUtf8(s.toArray())`/`String(other)`、无 SQL 拼接、无 `@local!` 拷贝 |
| §7 降堆内存方案 | 3 | 优化方案：按分组流式保留帧系数、`CosineFrame` 去掉每帧 HashMap 重复表示、`summary()` 按计数遍历避免物化视图；均为无基线待验证，不进 tasks |
| §8 降 CPU 方案 | 4 | 优化方案：编解码预计算基函数表、内部路径避免容器复制与重复排序、`summary()`/`glyphBy*` 单遍遍历索引、多帧渲染缓存关键帧表与 transform 解析；均为无基线待验证，不进 tasks |
| §9 local mode 可行性 | 0 | 模块 `output-type = "dynamic"`，不适用 §9.1 可执行项目 `@local!`/`exclave` 硬约定；无 `String.fromUtf8(toArray())`/`String(other)`/为凑模式复制容器；local mode 峰值收益无数据，仅作待验证假设 #10 |
| §11 现有代码的 BUG（存量） | 0 | `git ls-tree master -- f_qwensvg` 为空，52 个文件均为本分支新增（`efeac3eae` / `41f325b39` / `51d56e667` / `860dff026`），无存量代码/文档；所有发现均标「本次改动」 |
| §12 并发安全与锁粒度 | 2 | #19（`QwenSvgDocument` 惰性视图缓存 check-then-write 无同步，`summary()` 也触发写入）、#20（`CodeVideo` 持久缓存 `SvgTimeline`，`sample()` 并发/重复写共享 `warnings`）；其余公开 DTO 字段只读，编辑 API 显式修改 DOM 属调用方所有权语义；未为去锁牺牲正确性 |
| §13 文档一致性 | 12 | #2（`<band index>` 文档 0–10 与解析器放宽）、#17（关键帧属性白名单/warnings 与文档/规格/设计不符）、#24（`animation-play-state` 文档声明未实现）、#25（README `renderFramePng` 示例签名错误）、#26（`README_en` 缺整节示例）、#27（设计 API 草案漏列公开成员/构造签名）、#28（`add-f-qwensvg/verification.md` 需求计数矛盾）、#29（`docs/README` 博客存档大小标注）、#30（技术文档背景噪声 `gainDb` 表述不精确）、#31（`add-audio-code-builder/verification.md` 场景计数与映射不符）、#32（`fix-qwensvg-verify-warnings/verification.md` 任务数与关闭结论失真）、#33（分组增益 design/spec/测试口径不一致）；其余逐项核对一致项见文件覆盖表 |
| §14 功能完备性与 README 覆盖 | 4 | #17（关键帧离散属性未落地、未知选择器/属性告警缺失）、#25（README 核心帧渲染示例不可编译）、#26（`README_en` 缺少 CodeLanguage/摘要/`CodeAudio.encode` 示例）、#27（public 成员/选项构造未进设计 API 文档）；能力清单与源码入口逐项对应，无 TODO/半成品/接线缺失；`CodeLanguageGlyph.inkElementOrNone` 为对外 API 仓内零引用只记信息 |
| 文件覆盖（§13 等） | 52/52 | 24 个 `.cj` + 28 个 `.md` 全部逐个读完；与 `files/f_qwensvg.txt` 逐行对应，无漏读；分部分报告 `parts/f_qwensvg.part1..4.md` 保留在过程目录 |


## 模块统计

| 严重程度 | 数量 |
| --- | --- |
| 严重 | 3 |
| 一般 | 14 |
| 轻微 | 16 |
| 优化方案（堆内存 / CPU） | 3 / 4 |

- 存量缺陷：0 条（全模块相对 master 新增；无需存量修复决策）
- 待验证假设：10 条（不计入统计，不进 `todo.md` / `tasks.md`）


## 总评

`f_qwensvg` 是一个结构清晰、分层合理的纯代码多模态表征模块：`f_qwensvg` 源码 24 个 `.cj`、测试 64 个用例全绿，CodeImage / CodeVideo / CodeLanguage / CodeAudio / AudioCodeBuilder 与统一文档视图围绕 `f_svg` 文档模型组织，测试针对性强；技术文档、设计文档、能力 Purpose 与官方资料存档较完整，未发现存量代码（全部为本次改动）。

**阻塞项（严重，3 条，建议修复后再发布）**：
1. #1 解析得到的不可信 `<audio>` 长度/窗长属性与 `AudioCodeBuilder` 尺寸参数无上界，`decode()` / `toWav()` / `build()` 直接按值分配数组或遍历，可被单个属性触发 OOM 或 CPU 挂死。
2. #12 CSS `@keyframes` 解析对每个逗号偏移克隆整份声明 `HashMap`，小 `<style>` 即可造成 O(L²) 内存放大与 O(k²) 排序耗时（OOM 风险）。
3. #13 `CodeLanguage.strokeGuideSvg` 将 `d` 路径数据未转义拼入 XML 属性，输出可能非法或可注入标签/事件。

**发布前建议修复（一般，14 条）**：解析/解码边界与错误分类（#2 `<band index>` 0–10 不校验、#3 `noiseSeed`/极小 `peakThreshold` 往返不闭环、#4 `qwenParseInt` 溢出抛非契约异常、#5 `hopIndex`/`at` 两端缺校验、#18 CSS 超大 time/迭代数转换溢出）、语义与文档一致性（#14 无限 SMIL `duration()`、#15 CSS 数值插值单位丢失/恒真判断、#16 `animation` 简写分词误判、#17 属性白名单/warnings、#24 `animation-play-state`、#25/#26 README 示例与英文版不同步）、并发与资源生命周期（#19 视图惰性缓存竞态、#20 共享 `timeline.warnings` 无界增长与并发写）、以及重复实现已出现差异的 q9 规则（#6）。

**轻微（16 条）与优化/待验证项**：死代码、重复遍历/分词/排序、`append` 插值串、`keyframes()` 可变集合外泄、设计 API 草案漏列成员、验收记录计数与口径偏差等，可排期清理；7 项性能/内存优化方案与 10 条待验证假设均无实测数据支撑，不计入缺陷修复范围。

本轮只读审查未运行构建/测试；上一轮验收记录为 `cjpm test` 64/64 通过（本次未复跑）。

## 修复记录

- **修复变更**：`fix-f-qwensvg-review-findings`（OpenSpec 归档 `2026-12-19-fix-f-qwensvg-review-findings`）
- **修复提交**：`688e870a1 fix(f_qwensvg): 修复审查发现的严重与一般问题`
- **范围**：报告严重 3 项（#1、#12、#13）+ 一般 14 项（#2–#6、#14–#20、#25–#26），共 17 项；轻微项、优化可行性与待验证假设未纳入。
- **验证**：`cjpm build` 成功、`cjpm test` 81/81 通过、`f_qwensvg/src` warning 0、`openspec validate --specs --strict` 10/10；详见 `f_qwensvg/doc/spec/fix-f-qwensvg-review-findings/verification.md`。
