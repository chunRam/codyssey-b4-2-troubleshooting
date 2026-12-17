#!/usr/bin/env bash
# macOS with OrbStack. Only the application and monitor enter the container.
set -euo pipefail
: "${AGENT_TEST_KEY:?Set AGENT_TEST_KEY before running}"
export AGENT_TEST_KEY
cd "$(dirname "$0")"
source ./platform.sh
mem=${1:-512}
cpu=${2:-100}
threads=${3:-false}
seconds=${4:-45}
top_interval=${5:-1}
[[ $top_interval == 1 || $top_interval == 0.1 ]]
[[ $mem =~ ^[1-9][0-9]{1,2}$ && $mem -ge 50 && $mem -le 512 ]]
[[ $cpu =~ ^[1-9][0-9]{1,2}$ && $cpu -ge 10 && $cpu -le 100 ]]
[[ $threads == true || $threads == false ]]
[[ $seconds =~ ^[1-9][0-9]{0,3}$ && $seconds -le 3600 ]]
# Optional Linux py-spy binary for two snapshots of the lab process.
docker_args=(--rm -i)
if [[ -n ${STACK_TOOL:-} ]]; then
    if [[ $STACK_TOOL != /* || ! -f $STACK_TOOL || ! -x $STACK_TOOL || $threads != true || $seconds -lt 20 ]]; then
        echo 'STACK_TOOL requires an absolute executable path, threads=true and at least 20 seconds.' >&2
        exit 2
    fi
    docker_args+=(-v "$STACK_TOOL:/py-spy:ro")
fi
mkdir -p results
out=$(mktemp -d "results/$(date -u +%Y%m%dT%H%M%SZ)-XXXXXX")
echo "Output: $out"
unzip -p agent-app-leak.zip "$binary" |
docker run "${docker_args[@]}" -e AGENT_TEST_KEY --platform "$platform" -e AGENT_BIN="$binary" --network none --user 1000:1000 \
    --cpus 1 --memory 1g --memory-swap 1g --pids-limit 64 \
    --cap-drop ALL --security-opt no-new-privileges --read-only \
    --tmpfs /tmp:rw,exec,nosuid,nodev,size=256m \
    -v "$PWD/monitor.sh:/monitor.sh:ro" \
    -e MEMORY_LIMIT="$mem" -e CPU_MAX_OCCUPY="$cpu" -e MULTI_THREAD_ENABLE="$threads" \
    -e DURATION="$seconds" -e TOP_INTERVAL="$top_interval" -e TZ=UTC -e LC_ALL=C ubuntu:24.04 bash -ceu '
    umask 077
    export AGENT_HOME=/tmp/agent AGENT_PORT=15034
    export AGENT_UPLOAD_DIR=$AGENT_HOME/upload_files AGENT_KEY_PATH=$AGENT_HOME/api_keys
    export AGENT_LOG_DIR=$AGENT_HOME/logs
    mkdir -p "$AGENT_UPLOAD_DIR" "$AGENT_KEY_PATH" "$AGENT_LOG_DIR" /tmp/results
    cd "$AGENT_HOME"
    printf "%s" "$AGENT_TEST_KEY" > "$AGENT_KEY_PATH/secret.key"
    unset AGENT_TEST_KEY
    cat > "$AGENT_BIN"
    chmod 700 "$AGENT_BIN"
    {
        echo "MEMORY_LIMIT=$MEMORY_LIMIT CPU_MAX_OCCUPY=$CPU_MAX_OCCUPY MULTI_THREAD_ENABLE=$MULTI_THREAD_ENABLE"
        echo "window_s=$DURATION start=$(date -u +%FT%T.%3NZ)"
        echo "top_interval_s=$TOP_INTERVAL"
    } > /tmp/results/run.txt
    # A terminal lets the app flush its final message before a termination signal.
    if command -v script >/dev/null; then
        script -qec "./$AGENT_BIN" /dev/null > /tmp/results/console.log 2>&1 &
    else
        ./"$AGENT_BIN" > /tmp/results/console.log 2>&1 &
    fi
    launcher=$!
    cd /tmp/results
    # A packaged app can fork. Match the listening socket inode to its owner.
    port=$(printf "%04X" "$AGENT_PORT")
    pid=""
    for i in {1..100}; do
        kill -0 "$launcher" 2>/dev/null || break
        inode=$(awk -v addr="00000000:$port" "\$2==addr && \$4==\"0A\" {print \$10; exit}" /proc/net/tcp)
        if [[ -n $inode ]]; then
            for fd in /proc/[0-9]*/fd/*; do
                if [[ $(readlink "$fd" || true) == "socket:[$inode]" ]]; then
                    pid=${fd#/proc/}
                    pid=${pid%%/*}
                    break 2
                fi
            done
        fi
        sleep 0.1
    done
    if [[ -z $pid ]]; then cat console.log >&2; exit 1; fi
    echo "launcher=$launcher pid=$pid listen_port=$AGENT_PORT inode=$inode" >> run.txt
    ps -ef | awk -v pid="$pid" "\$2 == pid || NR == 1" > process.log
    echo "Monitoring PID $pid for up to $DURATION seconds" >&2
    cp /monitor.sh /tmp/monitor.sh
    bash /tmp/monitor.sh "$pid" >&2 &
    monitor=$!
    (sleep "$DURATION"
     if kill -0 "$pid" 2>/dev/null; then
        echo "observation_limit=$(date -u +%FT%T.%3NZ)" >> run.txt
        kill -TERM "$pid" || true
        sleep 2
        kill -KILL "$pid" 2>/dev/null || true
     fi) &
    timer=$!
    files=(run.txt process.log console.log app.log monitor.csv top.log threads.log)
    if [[ -x /py-spy ]]; then
        files+=(stack.log)
        {
            /py-spy --version
            for delay in 12 4; do
                sleep "$delay"
                echo "utc=$(date -u +%FT%T.%3NZ) pid=$pid"
                timeout 3 /py-spy dump --pid "$pid"
            done
        } > stack.log
    fi
    rc=0
    wait "$launcher" || rc=$?
    echo "end=$(date -u +%FT%T.%3NZ) exit=$rc" >> run.txt
    kill "$timer" 2>/dev/null || true
    wait "$monitor"
    cp "$AGENT_LOG_DIR/agent_app.log" app.log
    tar -cf - "${files[@]}"
' | tar -xf - -C "$out"
cat "$out/run.txt"
head -3 "$out/monitor.csv"
tail -3 "$out/monitor.csv"
tail -6 "$out/app.log"
test "$(wc -l < "$out/monitor.csv")" -gt 2
