#!/usr/bin/env bash
# 构建浏览器 wasm 产物：临时把 wasm_adapter/*.cj 并入 src（去除同包自引用），
# 调用 cjcj cjpm build --target wasm32-js，结束后清理临时文件。
# 用法：先 source cjcj envsetup.sh 并设置 CANGJIE_STDX_STATIC_PATH，然后 bash build_wasm.sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
cd "$HERE" || exit 1
STAGED=()
cleanup() {
  for f in "${STAGED[@]:-}"; do
    [ -n "$f" ] && rm -f "$f"
  done
}
trap cleanup EXIT
for f in wasm_adapter/*.cj; do
  [ -f "$f" ] || continue
  base=$(basename "$f" .cj)
  dest="src/__wasm_adapter_${base}.cj"
  sed '/^import fountain::f_view_wasm\.\*$/d' "$f" > "$dest"
  STAGED+=("$dest")
done
timeout 600 cjpm build --target wasm32-js "$@"
rc=$?
exit $rc
