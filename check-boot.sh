#!/usr/bin/env bash
# Run from macOS. Stream the matching executable into a temporary Linux container.
set -euo pipefail
: "${AGENT_TEST_KEY:?Set AGENT_TEST_KEY before running}"
export AGENT_TEST_KEY
cd "$(dirname "$0")"
source ./platform.sh
unzip -p agent-app-leak.zip "$binary" |
docker run --rm -i -e AGENT_TEST_KEY --platform "$platform" -e AGENT_BIN="$binary" --network none --user 1000:1000 \
  --cpus 1 --memory 1g --memory-swap 1g --pids-limit 64 \
  --cap-drop ALL --security-opt no-new-privileges --read-only \
  --tmpfs /tmp:rw,exec,nosuid,nodev,size=256m ubuntu:24.04 bash -ceu '
  umask 077
  export AGENT_HOME=/tmp/agent AGENT_PORT=15034
  export AGENT_UPLOAD_DIR=$AGENT_HOME/upload_files AGENT_KEY_PATH=$AGENT_HOME/api_keys
  export AGENT_LOG_DIR=$AGENT_HOME/logs
  export MEMORY_LIMIT=512 CPU_MAX_OCCUPY=100 MULTI_THREAD_ENABLE=false
  mkdir -p "$AGENT_UPLOAD_DIR" "$AGENT_KEY_PATH" "$AGENT_LOG_DIR"
  cd "$AGENT_HOME"
  printf "%s" "$AGENT_TEST_KEY" > "$AGENT_KEY_PATH/secret.key"
  unset AGENT_TEST_KEY
  cat > "$AGENT_BIN"
  chmod 700 "$AGENT_BIN"
  date -u
  uname -sm
  id
  echo "MEMORY_LIMIT=$MEMORY_LIMIT CPU_MAX_OCCUPY=$CPU_MAX_OCCUPY MULTI_THREAD_ENABLE=$MULTI_THREAD_ENABLE"
  echo "write test" > "$AGENT_LOG_DIR/.probe"
  echo "Log directory writable"
  timeout -k 2s 25s ./"$AGENT_BIN" > console.log 2>&1 &
  runner=$!
  port=$(printf "%04X" "$AGENT_PORT")
  result=1
  for i in {1..100}; do
    kill -0 "$runner" 2>/dev/null || break
    if grep -q "00000000:$port .* 0A " /proc/net/tcp; then
      echo "LISTEN 0.0.0.0:$AGENT_PORT (Linux /proc/net/tcp)"
      sleep 2
      if kill -0 "$runner" 2>/dev/null && grep -q "00000000:$port .* 0A " /proc/net/tcp; then
        result=0
        break
      fi
    fi
    sleep 0.2
  done
  cat console.log
  ls -l "$AGENT_LOG_DIR"
  if kill -0 "$runner" 2>/dev/null; then
    echo "Boot check complete. Stopping test run manually."
    kill -TERM "$runner" 2>/dev/null || true
  fi
  wait "$runner" || true
  exit "$result"
'
