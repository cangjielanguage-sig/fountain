# Proposal：f_jit 多行串行尾反斜杠续行

## Why

有些场景需要一段很长的**单行**字符串值（如长 JSON/模板/单行文本），但不能改写成多行串——多行串会逐字节保留换行与缩进，从而改变串值。源码里把长单行串折成多行编辑、编译后值仍是单行，是常见的书写诉求。

仓颉官方不支持这一写法：单行串字面量不得跨行；多行串内容只允许「除单独 `\` 之外的任意字符」，`\` 后紧跟换行属于非法转义。f_jit 已有一项多行串方言扩展——`>|` 行首锚定标记（`jit-bytecode-m1.md` §8.8、`design-m1.md` §4.4）。本变更以同一层级新增第二项多行串扩展：**多行串中行尾 `\` 紧邻换行时删除 `\` 与换行**，使源码可分行编辑而值为单行串。

目标写法：

```text
let a = '''
a\
b'''
let b = 'ab'
let c = a == b      // true
```

## What Changes

- **多行串行尾 `\` 续行**：在 `'''…'''` / `"""…"""` 串体内，`\` 后紧跟换行（换行先按既有规则规范化为 `\n`，即 CRLF/CR 均先归一）时，`\` 与该换行一并删除、不进入串值。可多次出现，跨多行拼接。
- **仅多行串适用**：
  - 单行串（`'…'` / `"…"`）不变：仍不得跨行，`\` 后换行仍为词法错误 `BadEscape`；
  - 原始串（`#`×n 定界）不变：逐字保留，不识别续行，`\` 与换行都是字面内容。
- **不吞前导空白**：续行只删除 `\` 和换行；下一行开头空白仍是字面内容。缩进仍交给已有的 `>|` 行首锚定处理（处理顺序保持：锚定截取 → 转义解码 → 插值切分）。
- **反斜杠奇偶**：`\\` 先按既有转义消费为字面 `\`，其后的换行是普通内容（不触发续行）；只有紧邻换行的单个末尾反斜杠（含三个反斜杠中的第三个）触发续行。
- **插值不变**：`${…}` 内原文原样保留、后续照常切分求值；续行只作用于插值之外的文本片段。
- **纯编译期字面量归一化**：不新增 AST 节点、opcode、helper、错误码或 `.fbc` 格式/版本变更；`Token` 仍是普通 `StrLit`，产物与等价单行写法逐字节一致，解释器/JIT 后端零改动。
- **文档与错误文案同步**：更新 `BadEscape` 文案中「多行串内单独反斜杠亦非法」的绝对表述；更新 `jit-bytecode-m1.md` §8.8、`design-m1.md` §4.4、`README.md` / `README_en.md` §6.1、`plan-m1.md` S3.3 的规则描述。

## Capabilities

### New Capabilities

（无。）

### Modified Capabilities

- `f-jit-compiler-frontend`：字符串字面量词法需求新增「多行串行尾反斜杠续行」规则（转义面扩展，仅多行串）。

## Impact

- **代码**：`f_jit/src/compiler/Lexer.cj`（`escapeLen` / `findBodyEnd` / `decodeEscapes` 的内部签名与逻辑、错误文案）；不新增公开 API，不改其他包。
- **测试**：`f_jit/src/compiler/Lexer_test.cj` 新增词法用例；`f_jit/src/compiler/Acceptance_test.cj` T42 增补端到端续行用例。
- **文档**：`f_jit/doc/jit-bytecode-m1.md` §8.8、`f_jit/doc/design-m1.md` §4.4、`f_jit/doc/plan-m1.md` S3.3、`f_jit/README.md`、`f_jit/README_en.md`。
- **兼容性**：方言扩展（仓颉本身不支持），与 `>|` 同级；既有合法程序行为不变，仅原先报 `BadEscape` 的「多行串 `\`+换行」写法改为合法；`.fbc` 格式/版本、运行期错误码、三引擎行为零变化。
- **风险**：语言分叉需在文档中显式标注为 f_jit 扩展；与 `\\`+换行的歧义由奇偶用例钉住。
- **流程产物**：OpenSpec 变更 `feat-f-jit-multiline-string-continuation`，并落盘 `f_jit/doc/spec/feat-f-jit-multiline-string-continuation/` 四件套。
