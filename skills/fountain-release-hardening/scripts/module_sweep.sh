#!/usr/bin/env bash
# module_sweep.sh — fountain 逐模块执行 cjpm 命令，产出覆盖清单
#
# 用法:
#   module_sweep.sh [--mode test|build] [--timeout 秒] [--out modules.tsv] [--only m1,m2]
#
# 清单口径：所有含 cjpm.toml 的 f_* 目录，加上不带下划线的 fboot/fdbm/fmq/fprobe/fhydra，
# 不是根 cjpm.toml 的依赖列表（仓库里有若干独立模块未接入根依赖，按依赖枚举会静默漏掉）。
# 执行顺序：根 cjpm.toml 的依赖顺序优先（近似拓扑序），其余按字母序追加。
# 单个模块失败不中断，全部跑完后汇总；退出码 1 表示存在 FAIL/TIMEOUT。

set -uo pipefail

# 不带下划线但同样参与测试的模块，新增时只改这一行
EXTRA="fboot fdbm fmq fprobe fhydra"

ROOT="${SWEEP_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}"
MODE=test
TIMEOUT=600
OUT="$ROOT/modules.tsv"
ONLY=""
LIST=0

while [ $# -gt 0 ]; do
  case "$1" in
    --mode)    MODE="$2"; shift 2 ;;
    --timeout) TIMEOUT="$2"; shift 2 ;;
    --out)     OUT="$2"; shift 2 ;;
    --only)    ONLY="$2"; shift 2 ;;
    --list)    LIST=1; shift ;;
    -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

[ -d "$ROOT" ] || { echo "仓库根不存在: $ROOT" >&2; exit 2; }

order_modules() {
  local m d
  if [ -f "$ROOT/cjpm.toml" ]; then
    grep -oE '"fountain::[^"]+"' "$ROOT/cjpm.toml" | sed 's/"fountain:://; s/"//g'
  fi
  for d in "$ROOT"/f_*/; do
    [ -f "$d/cjpm.toml" ] && basename "$d"
  done | sort
  for m in $EXTRA; do
    [ -f "$ROOT/$m/cjpm.toml" ] && echo "$m"
  done
}

if [ "$LIST" -eq 1 ]; then
  order_modules | awk '!seen[$0]++'
  exit 0
fi

command -v cjpm >/dev/null 2>&1 || { echo "cjpm 不在 PATH，先执行 source cangjie.sh && cj env <sdk> <stdx>" >&2; exit 2; }

printf 'module\tstatus\tseconds\tdetail\n' > "$OUT"
pass=0; fail=0
while IFS= read -r m; do
  [ -n "$m" ] || continue
  if [ -n "$ONLY" ] && ! printf ',%s,' "$ONLY" | grep -q ",$m,"; then continue; fi

  start=$(date +%s)
  ( cd "$ROOT/$m" && timeout "$TIMEOUT" cjpm "$MODE" ) > "/tmp/sweep_$m.log" 2>&1
  rc=$?
  dur=$(( $(date +%s) - start ))

  case $rc in
    0)   status=PASS;    pass=$((pass+1)) ;;
    124) status=TIMEOUT; fail=$((fail+1)) ;;
    *)   status=FAIL;    fail=$((fail+1)) ;;
  esac

  detail=$(grep -E 'error|Error|failed|FAILED' "/tmp/sweep_$m.log" | tail -1 | cut -c1-120)
  [ -z "$detail" ] && detail=$(tail -1 "/tmp/sweep_$m.log" | cut -c1-120)

  printf '%s\t%s\t%s\t%s\n' "$m" "$status" "$dur" "${detail:-<无输出>}" | tee -a "$OUT"
done < <(order_modules | awk '!seen[$0]++')

echo "---"
echo "通过 $pass / 失败或超时 $fail（$MODE，单模块超时 ${TIMEOUT}s）"
echo "清单: $OUT"
[ "$fail" -eq 0 ]
