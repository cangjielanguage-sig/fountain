#!/usr/bin/env python3
"""dep_inventory.py — 生成依赖取证清单（只列事实，不猜 CVE）

用法:
    python3 dep_inventory.py <module_dir> [--lib <lib.so>]

输出 Markdown 表：组件 / 来源 / 声明版本 / 取证状态。取证状态恒为"待查"，
必须由人或后续命令填入真实查询结果与链接，脚本本身不产生任何 CVE 编号。
"""

import argparse
import os
import re
import sys

DEP_RE = re.compile(r'^\s*"(?P<name>[^"]+)"\s*=\s*(?P<rest>.+)$')
VER_RE = re.compile(r'version\s*=\s*"(?P<v>[^"]+)"')


def parse_cjpm(path):
    out = []
    if not os.path.isfile(path):
        return out
    in_deps = False
    for line in open(path, encoding="utf-8", errors="ignore"):
        s = line.strip()
        if s.startswith("["):
            in_deps = s == "[dependencies]"
            continue
        if not in_deps or not s or s.startswith("#"):
            continue
        m = DEP_RE.match(line)
        if not m:
            continue
        name, rest = m.group("name"), m.group("rest")
        if "path" in rest:
            out.append((name, "path", "-"))
            continue
        vm = VER_RE.search(rest)
        if vm:
            out.append((name, "center", vm.group("v")))
        else:
            out.append((name, "center", rest.strip().strip(",}").strip('"')))
    return out


def parse_lock(path):
    vers = {}
    if not os.path.isfile(path):
        return vers
    cur = None
    for line in open(path, encoding="utf-8", errors="ignore"):
        m = re.match(r'\s*name\s*=\s*"([^"]+)"', line)
        if m:
            cur = m.group(1)
            continue
        m = re.match(r'\s*version\s*=\s*"([^"]+)"', line)
        if m and cur:
            vers[cur] = m.group(1)
            cur = None
    return vers


def collect(root, max_depth=3):
    """递归收集 path 依赖，返回 [(name, kind, ver, origin)]。

    只看声明不够：charset4cj 这类中心仓依赖是通过 f_base 间接进来的，
    必须顺着 path 依赖往下走，否则取证表会漏掉真正带第三方代码的模块。
    """
    out, seen = [], set()

    def walk(d, depth):
        if depth > max_depth:
            return
        key = os.path.realpath(d)
        if key in seen:
            return
        seen.add(key)
        origin = os.path.basename(os.path.abspath(d))
        for name, kind, ver in parse_cjpm(os.path.join(d, "cjpm.toml")):
            out.append((name, kind, ver, origin))
            if kind == "path":
                sub = os.path.join(d, "..", name.split("::")[-1])
                if os.path.isdir(sub):
                    walk(sub, depth + 1)

    walk(root, 0)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("module_dir")
    ap.add_argument("--lib", default="", help="已构建的 .so，用于列出 NEEDED")
    a = ap.parse_args()

    toml = os.path.join(a.module_dir, "cjpm.toml")
    if not os.path.isfile(toml):
        print(f"找不到 {toml}", file=sys.stderr)
        return 2

    deps = collect(a.module_dir)
    lock = parse_lock(os.path.join(a.module_dir, "cjpm.lock"))

    print(f"# 依赖取证清单：{os.path.basename(os.path.abspath(a.module_dir))}")
    print()
    print("| 组件 | 来源 | 声明版本 | 锁定版本 | 引入自 | 取证状态 |")
    print("|---|---|---|---|---|---|")
    shown = set()
    for name, kind, ver, origin in deps:
        if name in shown:
            continue
        shown.add(name)
        locked = lock.get(name, "-")
        print(f"| `{name}` | {kind} | {ver} | {locked} | {origin} | 待查 |")

    if not deps:
        print("| <无声明依赖> | - | - | - | - |")

    print()
    print("## 取证命令（结果必须回填到上表）")
    print()
    print("```bash")
    print("# 中心仓模块：OSV 无仓颉生态，按组件名 + 版本到 NVD/GitHub Advisory 人工检索")
    print("#   https://services.nvd.nist.gov/rest/json/cves/2.0?keywordSearch=<name>+<version>")
    print("# 链接编译进来的 C 库：先拿 NEEDED 列表，再逐个查")
    if a.lib:
        print(f"readelf -d '{a.lib}' | grep NEEDED")
    else:
        print("readelf -d <lib.so> | grep NEEDED")
    print("```")
    return 0


if __name__ == "__main__":
    sys.exit(main())
