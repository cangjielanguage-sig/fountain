#!/usr/bin/env bash
# f_llm 单元/集成测试入口。
#
# 注意 cjHeapSize：Loom 装配类用例（LoomWiring*）会在同一进程里反复构造 host/store，
# 默认堆不够时会抛 OutOfMemoryError（栈落在 f_bloom.BloomFilter 的位图分配处，容易被
# 误判成数据损坏）。这里统一抬到 8GB；机器内存紧张可下调，但要保证不再 OOM。
set -euo pipefail

cd "$(dirname "$0")"

# 仓颉环境脚本默认在仓库的上一层目录（cangjie/cangjie.sh）；已 source 过则跳过
ENV_SCRIPT="$(cd ../../.. && pwd)/cangjie.sh"
if [ -f "$ENV_SCRIPT" ]; then
    # shellcheck disable=SC1090
    source "$ENV_SCRIPT" >/dev/null 2>&1
fi

export cjHeapSize="${cjHeapSize:-8GB}"

# --parallel 1：用例共享 PG/MySQL 的 fllm_test 库，并发会互相踩表
cjpm test --parallel 1 --no-progress --no-color "$@"
