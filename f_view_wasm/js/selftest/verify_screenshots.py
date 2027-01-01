#!/usr/bin/env python3
"""Verify CDP screenshots: WebGPU canvas pixels + demo canvas/whole-page hashes."""
import hashlib, json, sys
from PIL import Image

WG_PNG, DEMO_FULL, DEMO_CANVAS = sys.argv[1], sys.argv[2], sys.argv[3]
checks = []
def check(name, ok, detail=""):
    checks.append({"name": name, "ok": bool(ok), "detail": detail})

def near(c, target, tol=4):
    return all(abs(c[i] - target[i]) <= tol for i in range(3))

try:
    im = Image.open(WG_PNG).convert("RGBA")
    check("wg screenshot size", im.size == (96, 64), str(im.size))
    px = lambda x, y: im.getpixel((x, y))
    check("wg red", near(px(40, 40), (255, 0, 0)) and px(40, 40)[3] == 255, str(px(40, 40)))
    check("wg scissor green", near(px(8, 8), (0, 255, 0)) and px(8, 8)[3] == 255, str(px(8, 8)))
    check("wg blue texture", near(px(60, 18), (0, 0, 255)) and px(60, 18)[3] == 255, str(px(60, 18)))
    ap = px(30, 48)
    check("wg alpha blend", ap[0] >= 240 and 120 <= ap[1] <= 136 and 120 <= ap[2] <= 136 and ap[3] == 255, str(ap))
except Exception as e:
    check("wg screenshot decode", False, str(e))

try:
    canvas = Image.open(DEMO_CANVAS).convert("RGBA")
    check("demo canvas size", canvas.size == (240, 260), str(canvas.size))
    ch = hashlib.sha256(canvas.tobytes()).hexdigest()
    # 平台基准：WSL Chromium 与 Windows Chrome 在圆角边缘存在 ±1 级舍入差异，各记录基线哈希
    allowed = {
        "57eba8741d6756da0be0e0f511ed2726e02af5a88aa29f5cc6e5acf6ed2363f5",
        "3003794cf214c6ac7b57a26b28a575049e806fd59be989c35581cf5807e67ef6",
    }
    check("demo canvas pixel hash", ch in allowed, ch)
    bg = canvas.getpixel((4, 4)); sw = canvas.getpixel((20, 20))
    check("demo background", bg[0] < 60 and bg[1] < 60 and bg[2] < 70, str(bg))
    check("demo swatch red", sw[0] >= 180 and sw[1] <= 80, str(sw))
except Exception as e:
    check("demo canvas decode", False, str(e))

try:
    full = Image.open(DEMO_FULL).convert("RGBA")
    fh = hashlib.sha256(full.tobytes()).hexdigest()
    check("demo full screenshot captured", full.size[0] >= 600 and full.size[1] >= 300,
          f"{full.size[0]}x{full.size[1]} sha256={fh}")
except Exception as e:
    check("demo full decode", False, str(e))

failed = [c for c in checks if not c["ok"]]
for c in checks:
    print(("PASS" if c["ok"] else "FAIL"), c["name"], c["detail"])
print(json.dumps({"total": len(checks), "failed": len(failed), "results": checks}))
sys.exit(0 if not failed else 1)
