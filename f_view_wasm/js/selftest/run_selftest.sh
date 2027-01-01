#!/usr/bin/env bash
# 无头 Chromium 浏览器自测：WebGPU/JS 胶水自测 + 构建产物 wasm 加载测试。
# 依赖：python3、chromium（支持 --enable-unsafe-webgpu 与 SwiftShader Vulkan）。
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
PORT=${PORT:-8779}
cd "$ROOT" || exit 1
python3 -m http.server "$PORT" >/tmp/f_view_wasm_selftest_http.log 2>&1 &
HTTP_PID=$!
trap 'kill $HTTP_PID 2>/dev/null' EXIT
sleep 1

python3 "$HERE/cdp_eval.py" "http://127.0.0.1:$PORT/js/selftest/index.html" 30 \
  "window.__SELFTEST__ ? JSON.stringify(window.__SELFTEST__) : null" > /tmp/f_view_wasm_selftest.json 2>/tmp/f_view_wasm_selftest.err
RC1=$?
python3 - <<'PY'
import json, sys
try:
    d=json.load(open('/tmp/f_view_wasm_selftest.json'))
    print(f"JS/WebGPU selftest: {d['total']-d['failed']}/{d['total']} passed")
    for r in d['results']:
        if not r['ok']:
            print('  FAIL', r['name'], r.get('detail',''))
    sys.exit(0 if d['failed']==0 and d['total']>0 else 1)
except Exception as e:
    print('JS/WebGPU selftest failed to produce JSON:', e)
    try: print(open('/tmp/f_view_wasm_selftest.json').read()[:500])
    except Exception: pass
    sys.exit(1)
PY
RC2=$?

WASM_DIR="$ROOT/target/wasm32-js/release/f_view_wasm@fountain"
WASM_RC=0
if [ -f "$WASM_DIR/f_view_wasm@fountain.mjs" ]; then
  python3 "$HERE/cdp_eval.py" "http://127.0.0.1:$PORT/js/selftest/wasm_loader.html" 30 \
    "window.__WASMTEST__ ? JSON.stringify(window.__WASMTEST__) : null" > /tmp/f_view_wasm_wasmtest.json 2>/tmp/f_view_wasm_wasmtest.err
  python3 - <<'PY'
import json, sys
try:
    d=json.load(open('/tmp/f_view_wasm_wasmtest.json'))
    print(f"wasm loader selftest: {d['total']-d['failed']}/{d['total']} passed")
    for r in d['results']:
        if not r['ok']:
            print('  FAIL', r['name'], r.get('detail',''))
    sys.exit(0 if d['failed']==0 and d['total']>0 else 1)
except Exception as e:
    print('wasm loader selftest failed to produce JSON:', e)
    try: print(open('/tmp/f_view_wasm_wasmtest.json').read()[:500])
    except Exception: pass
    sys.exit(1)
PY
  WASM_RC=$?
else
  echo "wasm loader selftest: SKIP (先运行 cjpm build --target wasm32-js)"
fi

[ "$RC1" -eq 0 ] && [ "$RC2" -eq 0 ] && [ "$WASM_RC" -eq 0 ]
