# Design

## Context

动机与范围见 `proposal.md`；需求契约见 `specs/f-jit-compiler-frontend/spec.md`。当前实现的相关事实：

- `Lexer` 构造时先对整串做换行规范化（CRLF/CR → LF，`Lexer.cj:56-59`、`:123-140`）。
- 多行串扫描顺序（冻结，`design-m1.md` §4.4）：
  `定界扫描取原始串体（findBodyEnd）→ >| 锚定截取（dedentAnchored）→ 转义解码（decodeEscapes）→ 插值切分（Parser.buildStringExpr，S3.12）`。
- 单行与多行串的转义校验都在 `findBodyEnd` 中经 `escapeLen` 完成（`Lexer.cj:501-572`）；转义解码统一走 `decodeEscapes`（`Lexer.cj:639-694`），解码结果直接成为 `Token.StrLit.text`；`${…}` 段由 `skipInterp` 原样跳过并在 `decodeEscapes` 中整段拷贝。
- `scanRawString`（`Lexer.cj:460-495`）不调用 `escapeLen` / `decodeEscapes`，原始串逐字返回。
- `dedentAnchored` 在转义解码之前逐行处理 `>|`；续行 `\` 仍是行尾字符，随后由转义解码阶段消费。
- f_jit 已有同类方言扩展先例：`>|` 行首锚定（仓颉无；纯编译期、`.fbc` 零变更、`kind 3` 常量字节不同）。

## Goals / Non-Goals

**Goals:**

- 在词法层把多行串文本段内的「`\` + 换行」两字符删除，得到等价单行串值；支持 `'''` 与 `"""`、多次/多行、与 `>|`、`${…}`、CRLF 组合。
- 保持处理顺序与既有 `>|`/转义/插值语义不变；不新增 AST/opcode/helper/错误码/`.fbc` 变化；不升版本号。
- 错误面仅收紧文案：单行串 `\`+换行仍 `BadEscape`，多行串其他非法转义仍 `BadEscape`，未闭合仍原有错误 kind。

**Non-Goals:**

- 不支持单行串跨行，不支持原始串续行。
- 不吞续行后下一行的前导空白或空行（缩进只由 `>|` 处理）；不做 TOML 式空白裁剪。
- 不允许开头三引号同行写 `\`（`MultilineHeadContent` 规则不变）；不改 `>|`、插值切分、运行期、字节码格式。
- 不追求与仓颉宿主编译器兼容（这是 f_jit 方言扩展，文档标注同 `>|`）。

## Decisions

### 决策 1：在词法分析阶段完成（词法层语法糖），不放 Parser / 语义分析

`\`+换行只存在于字符串字面量拼写中，且在 `Lexer` 转义校验/解码时被消费为最终 `StrLit.text`。若放到 Parser：合法转义 `\n` 此时已解码成真实换行字节 `0x0A`，无法区分「源码续行」与「转义出来的换行」，会误删后者；且 `\`+换行早已在词法阶段被 `BadEscape` 拒绝。若放到语义/降低阶段，只剩常量值、原始拼写完全丢失。故落点在 `Lexer.cj` 的转义校验与转义解码两步，下游零改动。

*备选*：全源码级预处理（C 风格行拼接）——会错误影响单行串、原始串、注释与代码主体，且破坏冻结的字符串保护顺序，否决。

### 决策 2：规则精确化——仅多行串、只删 `\` 与 `\n` 两字节

- 在 `scanString` 多行分支传 `lineContinuation = true`，单行分支传 `false`；`scanRawString` 不经过这两个函数。
- `findBodyEnd` 对 `\`+`\n` 的校验：`escapeLen` 增加 `allowContinuation` 参数；当 `allowContinuation && c == 0x0A` 返回 2。单行分支 `false`，`\`+换行继续抛 `BadEscape`。其余转义校验不变。
- `decodeEscapes` 增加 `lineContinuation` 参数；在顺序扫描到 `\` 时，若 `lineContinuation && 下一字节 == 0x0A` 则 `p += 2` 跳过，不输出；其余分支不变。`${…}` 段在遇到 `$` 时整段拷贝（`skipInterp`），不受影响。
- 顺序扫描天然处理奇偶：`\\` 先作为一个单字符转义消费输出 `\`，其后的 `\n` 按普通内容输出；三连 `\\\`+换行则是 `\\` 输出 `\`、第三个 `\`+换行被吞。无需额外奇偶判断。

*备选*：在 `decodeEscapes` 之前写独立 `stripContinuations` 纯函数——需自行处理 `${…}` 保护与 `\\` 奇偶，易与解码逻辑漂移；并入 `decodeEscapes` 顺序扫描更小且无重复逻辑。注意不能在 `findBodyEnd` 之外省掉 `escapeLen` 校验，否则非法转义会延迟到解码后暴露。

### 决策 3：保持冻结处理顺序

`换行规范化（构造时整串一次）→ findBodyEnd 定界+转义校验 → dedentAnchored 锚定截取 → decodeEscapes（含续行吞除）→ Parser 插值切分`。

- `>|` 锚定仍发生在续行之前：`>|a\` 行先剥掉 `>|`，剩下 `a\` + 换行；续行删除后得 `ab`。
- 无锚定行前导空白不归续行管，逐字保留。
- 被续行删除的换行不参与插值切分；`${…}` 原文由词法保留、Parser 切分，行为不变。
- 开头三引号后的强制换行仍由 `MULTILINE_HEAD_CONTENT` 校验，属语法而非内容，不接受续行。

### 决策 4：内部实现改动面

`Lexer.cj` 内部函数：
- `escapeLen(bs, p, src, sx, sy, sc, allowContinuation: Bool)`（私有）；新增 `allowContinuation && c == 0x0A → return 2`。
- `decodeEscapes(s, src, sx, sy, sc, lineContinuation: Bool)`（internal，仅 `Lexer` 两处调用，无外部公开 API）；`\` 分支先判 `lineContinuation && c == 0x0A` 跳过两字节。
- `scanString` 两处调用传 `false`（单行）/ `true`（多行）。
- `BAD_ESCAPE` 提示文案去掉「多行串内单独反斜杠亦非法」的绝对说法，改为说明合法转义及「多行串仅反斜杠+换行可续行」。
- 同步注释：`Lexer.cj` 文件头、`Token.cj` 的 `StrLit` 文本口径注释。

*备选*：给 `decodeEscapes` 加默认参数保持旧签名——仓颉 default 参数语法可用但内部函数仅两处调用，显式传参更清晰、避免默认值语义歧义。

### 决策 5：测试落点与验收

- 语义归属词法层：`f_jit/src/compiler/Lexer_test.cj` 新增用例（Red 先行），覆盖正反两面与边界：`'''`/`"""` 基本拼接、连续多行、与 `>|` 组合、无锚定保留缩进、`\\` 奇偶、`\n` 区分、CRLF、`${…}` 混写、单行串 `BadEscape`、原始串 verbatim、未闭合 `UnterminatedMultilineString`、开头三引号同行 `\` 仍 `MultilineHeadContent`。
- 端到端行为：`f_jit/src/compiler/Acceptance_test.cj` T42 增补续行源码的编译/执行断言（值为 `ab`，Interp 与 Native 一致）。
- 回归：受影响模块 `f_jit` 全量 `cjpm test` 全绿（WSL Ubuntu-24.04 + `source /mnt/d/docs/work/cangjie/cangjie.sh`）。
- 文档：`jit-bytecode-m1.md` §8.8、`design-m1.md` §4.4、`plan-m1.md` S3.3、`README.md` / `README_en.md` §6.1 同步为扩展规则。

## 基线修复（用户确认扩围）

全量回归时发现当前 SDK（`1.3.0-alpha.20261226001009`）下 6 个既有用例失败（`SignatureVerifier_test` 5 个 + `HostCallback_test.verifyThenCacheRoundTrip`），用户确认在本变更内修复：

- **根因**：`SignatureVerifier.verify` 用 `value is (Nothing) -> Any` / `is (Nothing) -> Int64` 等静态函数类型判定；该 SDK 的函数类型 `is` 对值返回与 `Any` 位置行为异常（独立探针：`{ x: Int64 => x > 0 }` 满足 `is (Nothing) -> Bool` 却不满足 `is (Nothing) -> Any`），导致合法闭包被拒。
- **修复**：`verify` 改经 `FunctionTypeInfo.of` 取真实形参/返回类型名，按既有契约判定：形参逆变（`Any` 形参放行任意声明、14 位置不校验具体类、其余按 `TypeNames.codeOf` 比对）；返回协变（`Nothing` 放行、`Any` 拒绝、其余比对）；保留元数 0–2 与 `validate()`。删除被替代的 `is` 分步私有判定表与未使用导入。公开签名与 `verifyReflective` 行为不变。
- **另**：`f_jit/src/runtime/Helpers_test.cj:186` 因提交 `82ab8f209` 的 `l.add(all: xs)` 在当前 SDK 编译失败（`Array<Int64>` 不能传给 `ArrayList<Any>.add(all:)`），恢复逐元素 `l.add(x)`。

## Risks / Trade-offs

- [与仓颉宿主行为分叉] → 与 `>|` 同样在 §8.8 标明「本规格扩展（仓颉无）」并在 README 双语文档说明；不影响既有合法程序。
- [与 `\\` 结尾行歧义] → 奇偶用例钉死：`\\` 后换行保留，三连 `\\\` 尾部一个触发续行。
- [单行串误放行] → `allowContinuation` 仅由 `scanString` 多行分支置 `true`，单行用例断言仍 `BadEscape`；原始串不经过解码函数。
- [锚定与续行顺序写反] → 已有冻结顺序不变，用 `>|a\`/`>|b` 黄金值用例钉住。
- [错误文案变更影响外部断言] → 仅测试断言 `DiagKind`（已核对 `Lexer_test.cj` 不比较整句文案）；文档同步新口径。

## Migration Plan

无需数据/格式迁移。回退只需还原 `Lexer.cj` 的两处参数与逻辑、新增测试及文档段落；对既有产物和调用方无影响。
