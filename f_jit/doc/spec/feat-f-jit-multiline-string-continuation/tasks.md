# Tasks

## 1. 红色用例（Red 先行）

- [x] 1.1 在 `f_jit/src/compiler/Lexer_test.cj` 先写多行串续行的失败用例：`'''` / `"""` 基本拼接（`'''\na\` 换行 `b'''` → `ab`）、连续多行、与 `>|` 锚定组合（`>|a\` / `>|b` → `ab`）、无锚定保留下一行前导空白、`\\` 后换行保留且解码为一个 `\`、`\n` 转义仍为换行、CRLF 先归一后同样续行、`${…}` 混写保留插值原文、单行串 `\`+换行仍 `BadEscape`、原始串逐字保留 `\` 与换行、多行串未闭合仍 `UnterminatedMultilineString`、开头三引号同行 `\` 仍 `MultilineHeadContent`
      验证：WSL Ubuntu-24.04 下先 `source /mnt/d/docs/work/cangjie/cangjie.sh >/dev/null 2>&1` 并应用 `cangjie_env 1.3.0 1.3.0`，进入 `f_jit` 跑 `cjpm test --filter Lexer_test`；新用例因当前实现报 `BAD_ESCAPE` 或文本不符而失败（不是测试编译错误）
- [x] 1.2 在 `f_jit/src/compiler/Acceptance_test.cj` T42 增补续行端到端用例：编译并执行 `{ => '''\na\` 换行 `b''' }`，断言返回值为 `ab` 且 `Interp` 与 `Native` 逐位一致
      验证：同一轮测试运行中该用例先失败（因词法阶段仍拒绝续行），失败原因符合预期

## 2. 词法实现与文档同步

- [x] 2.1 `Lexer.cj` 的 `escapeLen` 增加 `allowContinuation` 参数并在多行分支接受 `\`+LF 为长度 2；`findBodyEnd` 透传 `triple`；单行分支保持拒绝；同步更新 `BAD_ESCAPE` 文案并补 `Lexer.cj` 注释口径
      验证：`cjpm test --filter Lexer_test` 中续行正反两类用例通过，既有 `badEscapeIsRejected`（`"a\\qb"` 与多行 `\q`）仍通过
- [x] 2.2 `Lexer.cj` 的 `decodeEscapes` 增加 `lineContinuation` 参数并在多行解码中吞掉 `\`+LF（`\` 分支最前判 `0x0A`）；`scanString` 单行传 `false`、多行传 `true`；保留 `\\` 与 `${…}` 语义；同步 `Token.cj` 的 `StrLit` 文本注释
      验证：`Lexer_test` 全部通过（含既有单行/多行/原始串/锚定/插值用例）；`Acceptance_test` T42 续行用例转绿
- [x] 2.3 文档同步：`f_jit/doc/jit-bytecode-m1.md` §8.8 多行规则与处理顺序补「行尾 `\` 续行（本规格扩展）」条款；`f_jit/doc/design-m1.md` §4.4 步骤 ④ 更新；`f_jit/doc/plan-m1.md` S3.3 说明更新；`f_jit/README.md` / `README_en.md` §6.1 增补双语规则与示例（含 `>|` 配合、`\\` 边界、单行/原始串不适用）
      验证：中英 README 两小节结构对称、规则一致；`grep` 命中新条款且无残留「多行串内单独反斜杠亦非法」旧表述（历史文档快照除外）

## 3. 回归验收

- [x] 3.1 跑 `f_jit` 模块全量 `cjpm test`（`--parallel 1 --no-color --no-progress`）确认零失败/零错误，并记录用例总数与基线对比
      验证：输出 Summary 全绿（`TOTAL: 1271 PASSED: 1271, ERROR: 0, FAILED: 0`）；`.fbc` 格式与版本未改（无 Golden 指纹回归）
- [x] 3.2 基线阻塞修复（非本变更功能，仅为让测试可编译）：提交 `82ab8f209` 的 `add(all: xs)` 重构把 `f_jit/src/runtime/Helpers_test.cj:186` 的 `Array<Int64> → ArrayList<Any>` 逐元素装箱循环改为 `l.add(all: xs)`，当前 SDK 下 `cjpm test` 编译报 `expected 'Interface-Collection<Interface-Any>', found 'Struct-Array<Int64>'`；恢复 `for (x in xs) { l.add(x) }` 后测试编译通过
      验证：`cjpm test --filter Lexer_test` 能完成编译并跑出用例结果

## 4. 基线签名验签修复（用户确认扩围）

- [x] 4.1 确认 6 个既有失败用例为先红缺陷（`SignatureVerifier_test` 5 个 + `HostCallback_test.verifyThenCacheRoundTrip`）：当前 SDK 下 `SignatureVerifier.verify` 的函数类型 `is` 分步判定会误拒合法闭包（`is (Nothing)->Any`/`is ()->Any` 等对值返回/`Any` 位置返回 false）
      验证：修复前 `cjpm test` 全量 1265/1271、6 FAILED；WSL 独立探针复现 `is` 判定异常
- [x] 4.2 `SignatureVerifier.verify` 改为经 `FunctionTypeInfo.of` 取真实形参/返回类型名比对（形参逆变放行 `Any`、14 位置不校验具体类；返回协变放行 `Nothing`、拒绝 `Any`；保留 0–2 元限制），移除被替代的 `is` 分步私有表与未使用导入，并更新类注释口径
      验证：`cjpm test --filter SignatureVerifier_test` 12/12 通过
- [x] 4.3 全量回归 `f_jit` 全量 `cjpm test` 全绿（1271/1271，0 ERROR / 0 FAILED）；期间 `tPerfBaselineRecordsActualNumbers` 因 WSL 墙钟回拨出现一次负耗时抖动，重跑通过
      验证：`Summary: TOTAL: 1271 / PASSED: 1271`

## Workflow follow-up

- 用户评审 design.md / tasks.md 通过后再进入 `opsx:apply`（步骤 4 门禁）。
- 完成实现与全量回归后执行 `opsx:verify`（步骤 5）与 `opsx:archive` + 最终版落盘 `f_jit/doc/spec/feat-f-jit-multiline-string-continuation/`（步骤 6）。
- OpenSpec propose 完成后已先落盘 `f_jit/doc/spec/feat-f-jit-multiline-string-continuation/` 四件套副本。
