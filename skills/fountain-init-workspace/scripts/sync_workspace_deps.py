#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把 fountain workspace 的 f_base / f_verdef 依赖版本改为中心仓最新已发布版本。

背景：`fboot workspace <name>` 会把「fboot 自身携带的版本」写进新建 workspace 的
cjpm.toml（`"fountain::f_base" = "<fboot 版本>"` 等）。fboot 版本未必已发布到仓颉
中心仓（源码版本往往领先于已发布版本）；workspace 必须能解析依赖，所以版本改以
中心仓为准：分别查 `fountain::f_base`、`fountain::f_verdef` 在中心仓的最新已发布
版本，写进 workspace 根 cjpm.toml 的 `[dependencies]`。

仅依赖 Python 3 标准库，Windows / WSL / Linux 通用。

用法：
  python sync_workspace_deps.py [workspace 目录]      # 缺省当前目录
  python sync_workspace_deps.py <dir> --dry-run       # 只查询与对比，不写文件

退出码：
  0  两个依赖都已是最新已发布版本（或本次成功改为最新版本）
  1  硬失败：找不到 cjpm.toml、网络/解析失败、依赖行不是字符串版本形式等
  2  部分完成：至少一个模块在中心仓查不到制品（如新模块尚未发布）——
     该行保持 fboot 写入的值，需人工决定（等发布后重跑，或改 path 依赖）
"""
from __future__ import annotations

import argparse
import json
import re
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

GROUP = "fountain"
MODULES = ("f_base", "f_verdef")
META_URL = (
    "https://pkg.cangjie-lang.cn/v1/artifact/getPackageMetadata"
    "?group={group}&moduleName={module}"
)
VERSION_RE = re.compile(r"^\d+(?:\.\d+)+$")
RETRIES = 3
TIMEOUT = 20


def setup_stdio() -> None:
    """Windows 重定向时默认按 GBK 写，中文会乱码；统一 UTF-8。"""
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            try:
                stream.reconfigure(encoding="utf-8", errors="replace")
            except Exception:
                pass


def dep_line_re(module: str) -> re.Pattern:
    """`"fountain::<module>" = "<版本>"` 行（保留缩进与行尾注释）。"""
    return re.compile(
        r'^([ \t]*"fountain::' + re.escape(module) + r'"[ \t]*=[ \t]*)"([^"]*)"([ \t]*(?:#.*)?)$',
        re.M,
    )


def dep_any_re(module: str) -> re.Pattern:
    return re.compile(r'^[ \t]*"fountain::' + re.escape(module) + r'"[ \t]*=', re.M)


def parse_metadata(payload: object) -> "tuple[str, str | None, str]":
    """解析 getPackageMetadata 响应。

    返回 (状态, 最新版本, 说明)：状态取 "ok" / "missing" / "error"。
    missing 对应 code 600009（该模块在中心仓尚无任何制品）。
    """
    if not isinstance(payload, dict):
        return "error", None, "响应不是 JSON 对象"
    code = payload.get("code")
    msg = payload.get("msg") or ""
    if code == 600009:
        return "missing", None, f"中心仓无该模块制品（code 600009，{msg}）"
    if code != 200 or msg != "success":
        return "error", None, f"中心仓返回异常（code {code}，{msg}）"
    data = payload.get("data")
    if not isinstance(data, dict):
        return "error", None, "响应缺 data 字段"
    ver = data.get("version")
    if not isinstance(ver, str) or not VERSION_RE.match(ver):
        return "error", None, f"data.version 不是合法版本号：{ver!r}"
    return "ok", ver, ""


def fetch_latest(module: str, retries: int = RETRIES, timeout: int = TIMEOUT) -> "tuple[str, str | None, str]":
    """查询某模块在中心仓的最新已发布版本（网络异常按 1s/2s 退避重试）。"""
    url = META_URL.format(group=GROUP, module=module)
    last = ""
    for i in range(retries):
        try:
            req = urllib.request.Request(url, headers={"Accept": "application/json"})
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                body = resp.read().decode("utf-8", errors="replace")
            return parse_metadata(json.loads(body))
        except (urllib.error.URLError, OSError, ValueError) as e:
            last = f"{type(e).__name__}: {e}"
            if i + 1 < retries:
                time.sleep(i + 1)
    return "error", None, f"查询 {url} 失败（先检查网络）：{last}"


def read_toml(path: Path) -> "tuple[str, bool]":
    """读 cjpm.toml 文本；返回 (文本, 是否带 UTF-8 BOM)。"""
    raw = path.read_bytes()
    bom = raw.startswith(b"\xef\xbb\xbf")
    text = raw[3:].decode("utf-8") if bom else raw.decode("utf-8")
    return text, bom


def write_toml(path: Path, text: str, bom: bool) -> None:
    data = (b"\xef\xbb\xbf" if bom else b"") + text.encode("utf-8")
    path.write_bytes(data)


def plan_changes(text: str, versions: dict) -> "tuple[list[tuple[str, str, str]], list[str], list[str]]":
    """对比 cjpm.toml 与目标版本。

    返回 (改动行列表[(模块, 旧版本, 新版本)], 保持/告警列表, 错误列表)。
    """
    changes: list[tuple[str, str, str]] = []
    notes: list[str] = []
    errors: list[str] = []
    for module, ver in versions.items():
        lines = list(dep_line_re(module).finditer(text))
        if not lines:
            if dep_any_re(module).search(text):
                notes.append(
                    f'"fountain::{module}" 不是字符串版本形式（如 path 依赖），保持原样'
                )
            else:
                errors.append(f'cjpm.toml 里没有 "fountain::{module}" 依赖行（确认是用 fboot workspace 创建的）')
            continue
        old = lines[0].group(2)
        if old == ver:
            notes.append(f'"fountain::{module}" 已是中心仓最新版本 {ver}')
        else:
            changes.append((module, old, ver))
    return changes, notes, errors


def apply_versions(text: str, versions: dict) -> str:
    for module, ver in versions.items():
        pattern = dep_line_re(module)
        if pattern.search(text):
            new_version = ver
            text = pattern.sub(
                lambda m: m.group(1) + '"' + new_version + '"' + m.group(3), text, count=1
            )
    return text


def main() -> int:
    setup_stdio()
    parser = argparse.ArgumentParser(
        description="把 workspace cjpm.toml 的 fountain::f_base / f_verdef 依赖版本改为中心仓最新已发布版本"
    )
    parser.add_argument("workspace", nargs="?", default=".", help="workspace 根目录（缺省当前目录）")
    parser.add_argument("--dry-run", action="store_true", help="只查询与对比，不写文件")
    args = parser.parse_args()

    root = Path(args.workspace).resolve()
    toml = root / "cjpm.toml"
    if not toml.is_file():
        print(f"错误：{root} 下没有 cjpm.toml；先 cd 到 workspace 根目录（fboot workspace 创建的目录）。", file=sys.stderr)
        return 1
    try:
        text, bom = read_toml(toml)
    except (OSError, UnicodeDecodeError) as e:
        print(f"错误：读取 {toml} 失败：{e}", file=sys.stderr)
        return 1

    resolved: dict[str, str] = {}
    missing: list[str] = []
    failed = False
    for module in MODULES:
        status, ver, why = fetch_latest(module)
        if status == "ok" and ver:
            print(f'中心仓 fountain::{module} 最新已发布版本：{ver}')
            resolved[module] = ver
        elif status == "missing":
            print(f'中心仓 fountain::{module}：{why}')
            missing.append(module)
        else:
            print(f'错误：fountain::{module} {why}', file=sys.stderr)
            failed = True
    if failed:
        print("错误：中心仓查询失败，未改动任何文件。", file=sys.stderr)
        return 1

    changes, notes, errors = plan_changes(text, resolved)
    for n in notes:
        print(f"  - {n}")
    if errors:
        for e in errors:
            print(f"错误：{e}", file=sys.stderr)
        print("错误：cjpm.toml 结构不符合 fboot workspace 产物，未改动任何文件。", file=sys.stderr)
        return 1

    print(f"文件：{toml}")
    if args.dry_run:
        for module, old, new in changes:
            print(f'  - "fountain::{module}" {old} -> {new}（--dry-run，未写入）')
        for module in missing:
            old = ""
            m = dep_line_re(module).search(text)
            if m:
                old = m.group(2)
            print(f'  - "fountain::{module}" 保持 {old}（中心仓尚无该模块制品）')
        return 2 if missing else 0

    if changes:
        write_toml(toml, apply_versions(text, resolved), bom)
        for module, old, new in changes:
            print(f'  - 已更新 "fountain::{module}"：{old} -> {new}')
    else:
        print("  - 无需改动")
    if missing:
        for module in missing:
            old = ""
            m = dep_line_re(module).search(text)
            if m:
                old = m.group(2)
            print(
                f'  - ⚠ "fountain::{module}" 保持 {old}（中心仓尚无该模块制品）：'
                "该模块发布后再重跑本脚本，或按 references/project-setup.md 改用 path 依赖",
                file=sys.stderr,
            )
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
