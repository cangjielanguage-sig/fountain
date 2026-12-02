#!/usr/bin/env python3
"""gen_cases.py — 生成属性测试语料（仓颉源码形式，零依赖）

用法:
    python3 gen_cases.py [--count 200] [--seed 20261130] [--max-len 4096] > cases_gen.cj

产物是可直接被 cjpm test 编译的仓颉源文件，内含:

    func genCases(): Array<String>

设计要点:
  * 长度阶梯（1,2,3,5,8,13,...）保证"短输入"天然存在，失败后可在同语料内先粗定位；
  * 边界样本优先（空、单字符、全分隔符、深嵌套、超长重复），随机样本补充；
  * 只使用可打印 ASCII 与 \\n \\t \\r \\" \\\\ 转义，避免仓颉字符串字面量语法差异。
"""

import argparse
import random

ALPHABET = list("abz019 \t\n\r")
DELIMS = list('{}[]()<>:,"\'/\\|;=+*&^%#@!~`?')
ASCII = [chr(c) for c in range(0x20, 0x7F) if chr(c) != "$"]


def esc(s):
    return (s.replace("\\", "\\\\").replace('"', '\\"')
             .replace("\n", "\\n").replace("\t", "\\t").replace("\r", "\\r"))


def ladder(n):
    out, a, b = [], 1, 2
    while a <= n:
        out.append(a)
        a, b = b, a + b
    return out


def build(count, seed, max_len):
    rng = random.Random(seed)
    cases = ["", "a", "0", "-", "+", ".", " ", "\t", "\n", "null"]

    # 长度阶梯：同一单元重复，覆盖线性扫描与截断
    for n in ladder(max_len):
        cases.append("a" * n)
        cases.append("1" * n)
        cases.append("." * n)

    # 结构边界：成对符号、深嵌套、悬空分隔符
    for n in (1, 2, 4, 8, 16, 32, 64):
        cases.append("[" * n + "]" * n)
        cases.append("{" * n + "}" * n)
        cases.append('"' * n)
        cases.append("[" * n)
        cases.append("]" * n)

    # 分隔符噪声
    for _ in range(max(0, count // 4)):
        k = rng.randint(1, 24)
        cases.append("".join(rng.choice(DELIMS) for _ in range(k)))

    # 随机可打印串
    for _ in range(max(0, count - len(cases))):
        k = rng.randint(0, 64)
        cases.append("".join(rng.choice(ASCII + ALPHABET) for _ in range(k)))

    seen, uniq = set(), []
    for c in cases:
        if c not in seen:
            seen.add(c)
            uniq.append(c)
    return uniq


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--count", type=int, default=200)
    ap.add_argument("--seed", type=int, default=20261130)
    ap.add_argument("--max-len", type=int, default=4096)
    a = ap.parse_args()

    cases = build(a.count, a.seed, a.max_len)
    print("// 由 skills/fountain-property-test/scripts/gen_cases.py 生成，勿手改")
    print(f"// seed={a.seed} count={len(cases)}")
    print("func genCases(): Array<String> {")
    print("    [")
    for i, c in enumerate(cases):
        tail = "," if i < len(cases) - 1 else ""
        print(f'        "{esc(c)}"{tail}')
    print("    ]")
    print("}")


if __name__ == "__main__":
    main()
