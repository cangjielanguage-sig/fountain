#!/usr/bin/env python3
"""WCAG 2.1 contrast checker (standard library only).

Usage:
  python contrast_check.py FG BG [--mode normal|large|ui] [--font-size 16 --bold]
  python contrast_check.py FG BG --suggest
  python contrast_check.py --file pairs.tsv [--suggest] [--json]

Batch file format (TSV): foreground<TAB>background<TAB>[mode]<TAB>[label]
  mode: normal (default, 4.5:1) | large (3:1) | ui (3:1, graphics and borders)
  Lines starting with ';' or '//' and blank lines are ignored.

Exit codes: 0 = all checked pairs pass, 1 = at least one pair fails, 2 = usage error.
"""

import argparse
import json
import sys
from pathlib import Path

AA_NORMAL = 4.5
AA_LARGE = 3.0
AAA_NORMAL = 7.0
AAA_LARGE = 4.5
UI_COMPONENT = 3.0

_ASCII_HEX = "0123456789abcdefABCDEF"


def parse_hex(text):
    """Return normalized 6-digit lowercase hex string without '#'."""
    s = text.strip()
    if s.startswith("#"):
        s = s[1:]
    if len(s) == 3:
        s = "".join(ch * 2 for ch in s)
    if len(s) != 6 or any(ch not in _ASCII_HEX for ch in s):
        raise ValueError(
            "invalid hex color {0!r} (expected #RGB or #RRGGBB)".format(text)
        )
    return s.lower()


def hex_to_rgb(hex6):
    return tuple(int(hex6[i:i + 2], 16) for i in (0, 2, 4))


def rgb_to_hex(rgb):
    parts = []
    for value in rgb:
        clamped = max(0, min(255, int(round(value))))
        parts.append("{0:02x}".format(clamped))
    return "#" + "".join(parts)


def linearize(channel):
    c = channel / 255.0
    if c <= 0.03928:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def luminance(rgb):
    r, g, b = (linearize(channel) for channel in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast_ratio(fg_rgb, bg_rgb):
    l1 = luminance(fg_rgb)
    l2 = luminance(bg_rgb)
    hi, lo = (l1, l2) if l1 >= l2 else (l2, l1)
    return (hi + 0.05) / (lo + 0.05)


def mix_toward(rgb, target, amount):
    return tuple(
        int(round(channel + (goal - channel) * amount))
        for channel, goal in zip(rgb, target)
    )


def nearest_compliant(fg_rgb, bg_rgb, target):
    """Find the closest blend of fg toward black or white that meets target.

    Returns (amount, hex_color, ratio) or None when neither direction can pass.
    """
    best = None
    for goal in ((0, 0, 0), (255, 255, 255)):
        if contrast_ratio(goal, bg_rgb) < target:
            continue
        low, high = 0.0, 1.0
        for _ in range(40):
            mid = (low + high) / 2.0
            candidate = mix_toward(fg_rgb, goal, mid)
            if contrast_ratio(candidate, bg_rgb) >= target:
                high = mid
            else:
                low = mid
        candidate = mix_toward(fg_rgb, goal, high)
        ratio = contrast_ratio(candidate, bg_rgb)
        step = high
        while ratio < target and step < 1.0:
            step = min(1.0, step + 0.01)
            candidate = mix_toward(fg_rgb, goal, step)
            ratio = contrast_ratio(candidate, bg_rgb)
        if ratio >= target and (best is None or high < best[0]):
            best = (high, rgb_to_hex(candidate), ratio)
    return best


def required_ratio(mode):
    if mode == "large":
        return AA_LARGE, "large text / UI (WCAG AA 3:1)"
    if mode == "ui":
        return UI_COMPONENT, "UI component / graphic (WCAG AA 3:1)"
    return AA_NORMAL, "normal text (WCAG AA 4.5:1)"


def mode_from_font(font_size, bold):
    if font_size is None:
        return None
    if font_size >= 24.0 or (bold and font_size >= 18.67):
        return "large"
    return "normal"


def evaluate(fg_text, bg_text, mode, label, suggest):
    fg_hex = parse_hex(fg_text)
    bg_hex = parse_hex(bg_text)
    fg_rgb = hex_to_rgb(fg_hex)
    bg_rgb = hex_to_rgb(bg_hex)
    ratio = contrast_ratio(fg_rgb, bg_rgb)
    required, requirement_text = required_ratio(mode)

    result = {
        "label": label or "",
        "fg": "#" + fg_hex,
        "bg": "#" + bg_hex,
        "mode": mode,
        "ratio": round(ratio, 2),
        "required": required,
        "requirement": requirement_text,
        "pass": ratio >= required,
        "wcag": {
            "aa_normal": ratio >= AA_NORMAL,
            "aa_large": ratio >= AA_LARGE,
            "aaa_normal": ratio >= AAA_NORMAL,
            "aaa_large": ratio >= AAA_LARGE,
            "ui_component": ratio >= UI_COMPONENT,
        },
    }
    if suggest and ratio < required:
        fix = nearest_compliant(fg_rgb, bg_rgb, required)
        if fix is not None:
            result["suggestion"] = {
                "fg": fix[1],
                "ratio": round(fix[2], 2),
                "note": "blend {0:02d}% toward {1}".format(
                    int(round(fix[0] * 100)),
                    "black" if luminance(hex_to_rgb(fix[1][1:])) < luminance(fg_rgb) else "white",
                ),
            }
        else:
            result["suggestion"] = {
                "fg": None,
                "note": "no foreground blend reaches the target on this background; change background or font size",
            }
    return result


def format_line(result):
    status = "PASS" if result["pass"] else "FAIL"
    line = "{0} on {1}{2}: {3:.2f}:1 (need {4}:1) {5}".format(
        result["fg"],
        result["bg"],
        " [{0}]".format(result["label"]) if result["label"] else "",
        result["ratio"],
        result["required"],
        status,
    )
    suggestion = result.get("suggestion")
    if suggestion:
        if suggestion.get("fg"):
            line += "\n  suggest: {0} ({1:.2f}:1, {2})".format(
                suggestion["fg"], suggestion["ratio"], suggestion["note"]
            )
        else:
            line += "\n  suggest: {0}".format(suggestion["note"])
    return line


def read_pairs_file(path_text):
    path = Path(path_text)
    if not path.is_file():
        raise ValueError("pairs file not found: {0}".format(path_text))
    rows = []
    for line_no, raw in enumerate(path.read_text(encoding="utf-8-sig").splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith(";") or line.startswith("//"):
            continue
        if "\t" in line:
            parts = [part.strip() for part in line.split("\t")]
        else:
            parts = line.split()
        if len(parts) < 2:
            raise ValueError("line {0}: expected at least fg and bg".format(line_no))
        fg, bg = parts[0], parts[1]
        mode = parts[2].lower() if len(parts) >= 3 and parts[2] else "normal"
        if mode not in ("normal", "large", "ui"):
            raise ValueError(
                "line {0}: unknown mode {1!r} (use normal, large or ui)".format(line_no, mode)
            )
        label = parts[3] if len(parts) >= 4 else ""
        rows.append((fg, bg, mode, label))
    return rows


def build_parser():
    parser = argparse.ArgumentParser(
        description="WCAG 2.1 contrast checker (AA normal 4.5:1, large / UI 3:1).",
        epilog=(
            "Examples:\n"
            "  python contrast_check.py \"#0F172A\" \"#FFFFFF\"\n"
            "  python contrast_check.py \"#0F172A\" \"#FFFFFF\" --font-size 24\n"
            "  python contrast_check.py \"#94A3B8\" \"#FFFFFF\" --suggest\n"
            "  python contrast_check.py --file pairs.tsv --json\n"
        ),
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("colors", nargs="*", metavar="COLOR", help="foreground and background colors in #RGB or #RRGGBB")
    parser.add_argument("--file", "-f", metavar="PAIRS_TSV", help="batch TSV: fg, bg, [mode], [label]")
    parser.add_argument("--mode", choices=("normal", "large", "ui"), default="normal", help="requirement for the positional pair (default: normal)")
    parser.add_argument("--font-size", type=float, default=None, help="font size in px; >=24 or >=18.67 with --bold is large text")
    parser.add_argument("--bold", action="store_true", help="treat text as bold when classifying with --font-size")
    parser.add_argument("--min-ratio", type=float, default=None, help="override the required ratio (e.g. 3 for borders)")
    parser.add_argument("--suggest", action="store_true", help="suggest the nearest compliant foreground when a pair fails")
    parser.add_argument("--json", dest="as_json", action="store_true", help="emit machine-readable JSON")
    return parser


def main(argv=None):
    parser = build_parser()
    args = parser.parse_args(argv)

    if args.file and args.colors:
        parser.error("use either positional FG BG or --file, not both")
    if not args.file and len(args.colors) not in (0, 2):
        parser.error("provide exactly two colors: FG BG, or use --file")
    if not args.file and not args.colors:
        parser.print_help()
        return 2

    jobs = []
    if args.file:
        try:
            for fg, bg, mode, label in read_pairs_file(args.file):
                jobs.append((fg, bg, mode, label))
        except ValueError as exc:
            print("error: {0}".format(exc), file=sys.stderr)
            return 2
    else:
        mode = args.mode
        derived = mode_from_font(args.font_size, args.bold)
        if derived is not None:
            mode = derived
        if args.min_ratio is not None:
            mode = "custom"
        jobs.append((args.colors[0], args.colors[1], mode, ""))

    results = []
    for fg, bg, mode, label in jobs:
        try:
            if mode == "custom":
                fg_hex = parse_hex(fg)
                bg_hex = parse_hex(bg)
                fg_rgb = hex_to_rgb(fg_hex)
                bg_rgb = hex_to_rgb(bg_hex)
                ratio = contrast_ratio(fg_rgb, bg_rgb)
                required = args.min_ratio
                result = {
                    "label": label,
                    "fg": "#" + fg_hex,
                    "bg": "#" + bg_hex,
                    "mode": "custom",
                    "ratio": round(ratio, 2),
                    "required": required,
                    "requirement": "custom ({0}:1)".format(required),
                    "pass": ratio >= required,
                    "wcag": {
                        "aa_normal": ratio >= AA_NORMAL,
                        "aa_large": ratio >= AA_LARGE,
                        "aaa_normal": ratio >= AAA_NORMAL,
                        "aaa_large": ratio >= AAA_LARGE,
                        "ui_component": ratio >= UI_COMPONENT,
                    },
                }
                if args.suggest and ratio < required:
                    fix = nearest_compliant(fg_rgb, bg_rgb, required)
                    result["suggestion"] = (
                        {"fg": fix[1], "ratio": round(fix[2], 2)}
                        if fix is not None
                        else {"fg": None, "note": "no foreground blend reaches the target"}
                    )
            else:
                result = evaluate(fg, bg, mode, label, args.suggest)
        except ValueError as exc:
            print("error: {0}".format(exc), file=sys.stderr)
            return 2
        results.append(result)

    passed = sum(1 for item in results if item["pass"])
    failed = len(results) - passed

    if args.as_json:
        print(json.dumps(
            {"results": results, "summary": {"checked": len(results), "passed": passed, "failed": failed}},
            ensure_ascii=False,
            indent=2,
        ))
    else:
        for result in results:
            print(format_line(result))
        print("summary: checked {0}, passed {1}, failed {2}".format(len(results), passed, failed))

    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
