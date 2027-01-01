#!/usr/bin/env bash
# 无头 Chromium 浏览器自测：WebGPU/JS 胶水 + wasm 加载 + 完整 wasm 应用入口。
# 依赖：python3、chromium（支持 --enable-unsafe-webgpu 与 SwiftShader Vulkan）。
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
PORT=${PORT:-8779}
cd "$ROOT" || exit 1
python3 -m http.server "$PORT" >/tmp/f_view_wasm_selftest_http.log 2>&1 &
HTTP_PID=$!
trap 'kill ${HTTP_PID:-} ${CSP_PID:-} 2>/dev/null' EXIT
sleep 1

run_one() {
  local NAME="$1" PAGE="$2" GLOBAL="$3" OUT="$4"
  python3 "$HERE/cdp_eval.py" "http://127.0.0.1:$PORT/js/selftest/$PAGE" 30 \
    "window.$GLOBAL ? JSON.stringify(window.$GLOBAL) : null" > "$OUT" 2>/tmp/f_view_wasm_selftest.err
  python3 - "$NAME" "$OUT" <<'PY'
import json, sys
name, path = sys.argv[1], sys.argv[2]
try:
    d = json.load(open(path))
    print(f"{name}: {d['total'] - d['failed']}/{d['total']} passed")
    for r in d['results']:
        if not r['ok']:
            print('  FAIL', r['name'], r.get('detail', ''))
    if d.get('bench'):
        b = d['bench']
        print(f"  bench: firstFrame={b.get('firstFrameMs',0):.2f}ms clickMedian={b.get('clickMedianMs',0):.2f}ms clickP95={b.get('clickP95Ms',0):.2f}ms hash={b.get('snapshotHash','')[:16]}...")
    sys.exit(0 if d['failed'] == 0 and d['total'] > 0 else 1)
except Exception as e:
    print(f"{name}: failed to produce JSON ({e})")
    try:
        print(open(path).read()[:400])
    except Exception:
        pass
    sys.exit(1)
PY
}

RC=0
run_one "JS/WebGPU selftest" "index.html" "__SELFTEST__" /tmp/f_view_wasm_selftest.json || RC=1
WASM_DIR="$ROOT/target/wasm32-js/release/f_view_wasm@fountain"
if [ -f "$WASM_DIR/f_view_wasm@fountain.wasm" ]; then
  run_one "wasm loader selftest" "wasm_loader.html" "__WASMTEST__" /tmp/f_view_wasm_wasmtest.json || RC=1
  run_one "wasm app selftest" "browser_app.html" "__APPTEST__" /tmp/f_view_wasm_apptest.json || RC=1
  python3 "$HERE/cdp_screenshot.py" "http://127.0.0.1:$PORT/js/selftest/webgpu_canvas.html"     "window.__WG_CANVAS__ && window.__WG_CANVAS__.ready ? 'ready' : null" /tmp/f_view_wasm_wg.png 0 0 96 64 >/dev/null 2>&1 || RC=1
  python3 "$HERE/cdp_screenshot.py" "http://127.0.0.1:$PORT/demo/index.html"     "window.__DEMO__ && window.__DEMO__.ready ? 'ready' : null" /tmp/f_view_wasm_demo_full.png >/dev/null 2>&1 || RC=1
  python3 "$HERE/cdp_screenshot.py" "http://127.0.0.1:$PORT/demo/index.html"     "window.__DEMO__ && window.__DEMO__.ready ? 'ready' : null" /tmp/f_view_wasm_demo_canvas.png 25 25 240 260 >/dev/null 2>&1 || RC=1
  python3 "$HERE/verify_screenshots.py" /tmp/f_view_wasm_wg.png /tmp/f_view_wasm_demo_full.png /tmp/f_view_wasm_demo_canvas.png > /tmp/f_view_wasm_shotcheck.txt 2>&1
  SHOT_RC=$?
  head -n -1 /tmp/f_view_wasm_shotcheck.txt | sed 's/^/  screenshot: /'
  echo "screenshot verification: $([ "$SHOT_RC" -eq 0 ] && echo OK || echo FAILED)"
  [ "$SHOT_RC" -eq 0 ] || RC=1
  # CSP/安全上下文检查：csp_server.py 对两页返回不同 CSP 响应头
  CSP_PORT=$((PORT + 1))
  python3 "$HERE/csp_server.py" "$CSP_PORT" "$ROOT" >/tmp/f_view_wasm_csp_http.log 2>&1 &
  CSP_PID=$!
  sleep 1
  python3 "$HERE/cdp_eval.py" "http://127.0.0.1:$CSP_PORT/js/selftest/csp_blocked.html" 30 \
    "window.__CSPTEST__ ? JSON.stringify(window.__CSPTEST__) : null" > /tmp/f_view_wasm_csp_blocked.json 2>/tmp/f_view_wasm_csp.err || RC=1
  python3 "$HERE/cdp_eval.py" "http://127.0.0.1:$CSP_PORT/js/selftest/csp_ok.html" 30 \
    "window.__CSPTEST__ ? JSON.stringify(window.__CSPTEST__) : null" > /tmp/f_view_wasm_csp_ok.json 2>>/tmp/f_view_wasm_csp.err || RC=1
  python3 "$HERE/csp_verify.py" /tmp/f_view_wasm_csp_blocked.json /tmp/f_view_wasm_csp_ok.json > /tmp/f_view_wasm_csp_check.txt 2>&1
  CSP_RC=$?
  sed 's/^/  /' /tmp/f_view_wasm_csp_check.txt
  [ "$CSP_RC" -eq 0 ] || RC=1
  kill $CSP_PID 2>/dev/null
else
  echo "wasm tests: SKIP (先运行 bash build_wasm.sh 生成 wasm 产物)"
fi
exit $RC
