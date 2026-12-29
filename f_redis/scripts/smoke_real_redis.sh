#!/usr/bin/env bash
# 真实 redis-server 集成冒烟：起各类实例（含 Sentinel 多主/主从切换、集群失败转移专用拓扑）→ F_REDIS_SMOKE=1 cjpm test → 清理
set -u
export PATH="$PATH:$HOME/.local/bin"
WD="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
PIDS=()

cleanup() {
  for p in "${PIDS[@]:-}"; do kill "$p" 2>/dev/null; done
  sleep 0.3
  for p in "${PIDS[@]:-}"; do kill -9 "$p" 2>/dev/null; done
  rm -rf "$TMP"
}
trap cleanup EXIT

wait_port() { # port
  for _ in $(seq 1 50); do
    if redis-cli -p "$1" ping 2>/dev/null | grep -q PONG; then return 0; fi
    sleep 0.2
  done
  return 1
}

wait_sentinel_replica() { # sentinel_port master_name
  for _ in $(seq 1 100); do
    if redis-cli -p "$1" sentinel replicas "$2" 2>/dev/null | grep -q "127.0.0.1"; then return 0; fi
    sleep 0.2
  done
  return 1
}

# 两个独立单机 6390 / 6395
for port in 6390 6395; do
  redis-server --port $port --bind 127.0.0.1 --save "" --appendonly no --dir "$TMP" --logfile "$TMP/s$port.log" &
  PIDS+=($!)
done
# 主 6391 + 从 6392
redis-server --port 6391 --bind 127.0.0.1 --save "" --appendonly no --dir "$TMP" --logfile "$TMP/s6391.log" &
PIDS+=($!)
redis-server --port 6392 --bind 127.0.0.1 --save "" --appendonly no --dir "$TMP" --logfile "$TMP/s6392.log" --replicaof 127.0.0.1 6391 &
PIDS+=($!)

# 主 6306 + 从 6307（专用 Sentinel 主从切换）
redis-server --port 6306 --bind 127.0.0.1 --save "" --appendonly no --dir "$TMP" --logfile "$TMP/s6306.log" &
PIDS+=($!)
redis-server --port 6307 --bind 127.0.0.1 --save "" --appendonly no --dir "$TMP" --logfile "$TMP/s6307.log" --replicaof 127.0.0.1 6306 &
PIDS+=($!)

# Sentinel 26390 监控 mymaster=6391 + secondmaster=6395（多主）
cat > "$TMP/sentinel.conf" <<CONF
port 26390
bind 127.0.0.1
sentinel monitor mymaster 127.0.0.1 6391 1
sentinel down-after-milliseconds mymaster 5000
sentinel failover-timeout mymaster 10000
sentinel monitor secondmaster 127.0.0.1 6395 1
sentinel down-after-milliseconds secondmaster 5000
sentinel failover-timeout secondmaster 60000
daemonize no
dir $TMP
logfile $TMP/sentinel.log
CONF
redis-sentinel "$TMP/sentinel.conf" &
PIDS+=($!)

# Sentinel 26391 监控 failmaster=6306（专用主从切换）
cat > "$TMP/sentinel-fail.conf" <<CONF
port 26391
bind 127.0.0.1
sentinel monitor failmaster 127.0.0.1 6306 1
sentinel down-after-milliseconds failmaster 2000
sentinel failover-timeout failmaster 10000
daemonize no
dir $TMP
logfile $TMP/sentinel-fail.log
CONF
redis-sentinel "$TMP/sentinel-fail.conf" &
PIDS+=($!)

# 三主无从集群 7000-7002
for port in 7000 7001 7002; do
  redis-server --port $port --bind 127.0.0.1 --cluster-enabled yes --cluster-config-file "$TMP/nodes-$port.conf" \
    --cluster-node-timeout 5000 --cluster-bus-port-protected-mode no --save "" --appendonly no --dir "$TMP" --logfile "$TMP/c$port.log" &
  PIDS+=($!)
done

# 三主三从集群 7100-7102 主 + 7103-7105 从（--cluster-replicas 1）
for port in 7100 7101 7102 7103 7104 7105; do
  redis-server --port $port --bind 127.0.0.1 --cluster-enabled yes --cluster-config-file "$TMP/nodes-$port.conf" \
    --cluster-node-timeout 5000 --cluster-bus-port-protected-mode no --save "" --appendonly no --dir "$TMP" --logfile "$TMP/d$port.log" &
  PIDS+=($!)
done

# 三主三从集群 7200-7202 主 + 7203-7205 从（专用集群失败转移）
for port in 7200 7201 7202 7203 7204 7205; do
  redis-server --port $port --bind 127.0.0.1 --cluster-enabled yes --cluster-config-file "$TMP/nodes-$port.conf" \
    --cluster-node-timeout 5000 --cluster-bus-port-protected-mode no --save "" --appendonly no --dir "$TMP" --logfile "$TMP/e$port.log" &
  PIDS+=($!)
done

for p in 6390 6395 6391 6392 6306 6307 26390 26391 7000 7001 7002 7100 7101 7102 7103 7104 7105 7200 7201 7202 7203 7204 7205; do
  if ! wait_port $p; then echo "!! port $p not ready"; tail -5 "$TMP"/*.log 2>/dev/null; exit 1; fi
done

redis-cli --cluster create 127.0.0.1:7000 127.0.0.1:7001 127.0.0.1:7002 --cluster-replicas 0 --cluster-yes >/dev/null 2>&1
redis-cli --cluster create 127.0.0.1:7100 127.0.0.1:7101 127.0.0.1:7102 127.0.0.1:7103 127.0.0.1:7104 127.0.0.1:7105 --cluster-replicas 1 --cluster-yes >/dev/null 2>&1
redis-cli --cluster create 127.0.0.1:7200 127.0.0.1:7201 127.0.0.1:7202 127.0.0.1:7203 127.0.0.1:7204 127.0.0.1:7205 --cluster-replicas 1 --cluster-yes >/dev/null 2>&1
for _ in $(seq 1 50); do
  if redis-cli -p 7000 cluster info 2>/dev/null | grep -q 'cluster_state:ok' \
    && redis-cli -p 7100 cluster info 2>/dev/null | grep -q 'cluster_state:ok' \
    && redis-cli -p 7200 cluster info 2>/dev/null | grep -q 'cluster_state:ok'; then break; fi
  sleep 0.3
done
wait_sentinel_replica 26390 mymaster || { echo "!! sentinel 26390 did not discover mymaster replica"; exit 1; }
wait_sentinel_replica 26391 failmaster || { echo "!! sentinel 26391 did not discover failmaster replica"; exit 1; }
echo "== servers ready =="

cd "$WD"
F_REDIS_SMOKE=1 timeout 900 cjpm test 2>&1 | tee /tmp/smoke_full.log | grep -aE "RealRedisSmoke_test|TOTAL:|PASSED:|FAILED:|ERROR:|cjpm test" | tail -40
