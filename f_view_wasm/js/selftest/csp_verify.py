#!/usr/bin/env python3
"""校验 CSP 检查页输出：阻断页应给出 wasm-unsafe-eval 提示，放行页应成功加载应用与字体。"""
import json
import sys


def load(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except Exception as e:
        return {"_error": str(e)}


def main():
    if len(sys.argv) < 3:
        print("usage: csp_verify.py BLOCKED_JSON OK_JSON")
        return 2
    blocked = load(sys.argv[1])
    ok = load(sys.argv[2])
    checks = [
        ("blocked page rejected wasm", blocked.get("blocked") is True),
        ("blocked hint mentions wasm-unsafe-eval",
         bool(blocked.get("hint")) and "wasm-unsafe-eval" in blocked.get("error", "")),
        ("allowed page loaded app", ok.get("ok") is True),
        ("allowed page loaded font", int(ok.get("fontCount", 0) or 0) >= 1),
        ("allowed page secure context", ok.get("secureContext") is True),
        ("allowed page environment fields", isinstance(ok.get("env"), dict) and "hasClipboard" in ok.get("env", {})),
    ]
    for name, passed in checks:
        print(f"CSP: {'OK' if passed else 'FAIL'} {name}")
    if not all(p for _, p in checks):
        print("blocked:", blocked)
        print("ok:", ok)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
