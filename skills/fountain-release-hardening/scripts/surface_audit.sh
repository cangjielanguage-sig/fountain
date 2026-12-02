#!/usr/bin/env bash
# surface_audit.sh — fountain 动态库发布前导出面与加固基线检查
#
# 用法:
#   surface_audit.sh <lib.so> [allowlist.txt]
#   surface_audit.sh --emit-allowlist <lib.so>        # 生成白名单初稿
#
# 退出码: 0 通过 / 1 有违例 / 2 用法或环境错误
# 只做只读解析，不加载目标库（不使用 ldd）。

set -uo pipefail

LIB=""
ALLOW=""
EMIT=0
if [[ "${1:-}" == "--emit-allowlist" ]]; then
  EMIT=1; LIB="${2:-}"
elif [[ $# -ge 1 ]]; then
  LIB="$1"; ALLOW="${2:-}"
fi

if [[ -z "$LIB" || ! -f "$LIB" ]]; then
  echo "用法: $0 <lib.so> [allowlist.txt] | --emit-allowlist <lib.so>" >&2
  exit 2
fi

for t in nm readelf; do
  command -v "$t" >/dev/null 2>&1 || { echo "缺少工具: $t" >&2; exit 2; }
done

# 导出符号名（去掉版本后缀 sym@VER / sym@@VER）
exports() {
  nm -D --defined-only "$LIB" 2>/dev/null \
    | awk 'NF>=3 { t=$(NF-1); n=$NF; if (t!="A") print n }' \
    | sed 's/@.*//' | grep -v '^$' | sort -u
}

if [[ $EMIT -eq 1 ]]; then
  echo "# $(basename "$LIB") 导出符号白名单初稿  $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "# 逐条确认：公共 API 保留，内部实现删除后重跑检查"
  exports
  exit 0
fi

EXP_TOTAL=$(exports | grep -c . || true)
UNEXP=""
UNEXP_N="n/a"

if [[ -n "$ALLOW" ]]; then
  [[ -f "$ALLOW" ]] || { echo "白名单不存在: $ALLOW" >&2; exit 2; }
  mapfile -t PATTERNS < <(grep -vE '^[[:space:]]*(#|$)' "$ALLOW")
  UNEXP=$(
    while IFS= read -r sym; do
      [[ -z "$sym" ]] && continue
      hit=0
      for pat in "${PATTERNS[@]+"${PATTERNS[@]}"}"; do
        # 去掉行尾空白后按 glob 匹配：api_* 匹配前缀，其余精确匹配
        pat="${pat%"${pat##*[![:space:]]}"}"
        if [[ "$sym" == $pat ]]; then hit=1; break; fi
      done
      [[ $hit -eq 0 ]] && echo "$sym"
    done < <(exports)
  )
  UNEXP_N=$(printf '%s\n' "$UNEXP" | grep -c . || true)
fi

RPATH_LINE=$(readelf -d "$LIB" 2>/dev/null | grep -E '\((RPATH|RUNPATH)\)' | head -1 || true)
DBG_N=$(readelf -S "$LIB" 2>/dev/null | grep -c '\.debug_' || true)
SYMTAB=$(readelf -S "$LIB" 2>/dev/null | grep -c '\.symtab' || true)
RELRO=$(readelf -lW "$LIB" 2>/dev/null | grep -c 'GNU_RELRO' || true)
BINDNOW=$(readelf -d "$LIB" 2>/dev/null | grep -c 'BIND_NOW' || true)
# 必须用 -lW 宽格式：非宽格式会在 80 列处折行，flags 落到下一行，导致误判为"无该段"
STACK_LINE=$(readelf -lW "$LIB" 2>/dev/null | grep 'GNU_STACK' | head -1 || true)
STACK_FLAGS=$(echo "$STACK_LINE" | awk '{print $(NF-1)}')
NEEDED=$(readelf -d "$LIB" 2>/dev/null | grep NEEDED | sed 's/.*\[\(.*\)\]/\1/' || true)

fail=0
declare -a VIOL=()

[[ "$DBG_N" -gt 0 ]] && { fail=1; VIOL+=(".debug_* 段残留 ${DBG_N} 个"); }
[[ "$RELRO" -eq 0 ]] && { fail=1; VIOL+=("缺少 GNU_RELRO"); }
[[ -n "$RPATH_LINE" ]] && echo "$RPATH_LINE" | grep -qE '\[/' && { fail=1; VIOL+=("RPATH/RUNPATH 含绝对路径"); }
echo "$STACK_LINE" | grep -qE 'RWE' && { fail=1; VIOL+=("GNU_STACK 可执行（NX 未开）"); }
[[ "$UNEXP_N" != "n/a" && "$UNEXP_N" != "0" ]] && { fail=1; VIOL+=("白名单外导出 ${UNEXP_N} 个"); }

rpath_show="无"; [[ -n "$RPATH_LINE" ]] && rpath_show="$RPATH_LINE"
stack_show="通过"; echo "$STACK_LINE" | grep -qE 'RWE' && stack_show="违例"
relro_show="通过"; [[ "$RELRO" -eq 0 ]] && relro_show="违例"
dbg_show="通过";   [[ "$DBG_N" -gt 0 ]] && dbg_show="违例"
unexp_show="未判定（未给白名单）"
[[ "$UNEXP_N" == "0" ]] && unexp_show="通过"
[[ "$UNEXP_N" != "0" && "$UNEXP_N" != "n/a" ]] && unexp_show="违例"

cat <<EOF
# 导出面与加固基线：$(basename "$LIB")

| 检查项 | 期望 | 实测 | 结论 |
|---|---|---|---|
| 导出符号总数 | 与白名单一致 | ${EXP_TOTAL} | 统计 |
| 白名单外导出 | 0 | ${UNEXP_N} | ${unexp_show} |
| RPATH/RUNPATH | 无或 \$ORIGIN 相对路径 | ${rpath_show} | $( [[ -z "$RPATH_LINE" ]] && echo 通过 || echo 复核 ) |
| .debug_* 段 | 0 | ${DBG_N} | ${dbg_show} |
| .symtab | 建议已剥离 | $( [[ "$SYMTAB" -gt 0 ]] && echo 存在 || echo 已剥离 ) | 提示 |
| GNU_RELRO | 存在 | $( [[ "$RELRO" -gt 0 ]] && echo 存在 || echo 缺失 ) | ${relro_show} |
| BIND_NOW（Full RELRO） | 存在 | $( [[ "$BINDNOW" -gt 0 ]] && echo 存在 || echo 缺失 ) | $( [[ "$BINDNOW" -gt 0 ]] && echo 通过 || echo 建议开启 ) |
| GNU_STACK | 不可执行 | ${STACK_FLAGS:-无该段} | ${stack_show} |

## 直接依赖（NEEDED）

\`\`\`
${NEEDED:-<无>}
\`\`\`
EOF

if [[ "$UNEXP_N" != "n/a" && "$UNEXP_N" != "0" ]]; then
  cat <<EOF

## 白名单外导出（${UNEXP_N} 个）

\`\`\`
${UNEXP}
\`\`\`
EOF
fi

if [[ ${#VIOL[@]} -gt 0 ]]; then
  printf '\n## 违例\n\n'
  for v in "${VIOL[@]}"; do printf -- '- %s\n' "$v"; done
fi

exit "$fail"
