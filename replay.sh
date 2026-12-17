#!/usr/bin/env bash
# Replay the six published runs without Docker or credentials.
set -euo pipefail
cd "$(dirname "$0")/results"
export LC_ALL=C

show_pair() {
    local run pid
    for run in "$@"; do
        echo "=== $run ==="
        cat "$run/run.txt"
        case "$run" in
            20261217T142048Z-cs2J2m|20261217T142057Z-lWctvX)
                awk -F, 'NR==1 || $6!=rss {print $3, $6; rss=$6}' "$run/monitor.csv"
                grep -E 'Memory limit exceeded|SELF-TERMINATED' "$run/console.log"
                ;;
            20261217T142220Z-JkmRSi|20261217T142254Z-fKGzD7)
                pid=$(awk 'NR==2 {print $2}' "$run/process.log")
                awk -v pid="$pid" '/^top - / {t=$3; frame++}
                    frame>1 && $1==pid && $9+0>peak {peak=$9; time=t; prev=last}
                    $1==pid {last=$9}
                    END {printf "%s UTC  PID %s  직전 %.1f%% → 최고 %.1f%%\n", time,pid,prev,peak}' "$run/top.log"
                grep -E 'CPU Threshold Violated|WATCHDOG|Starting cooldown' "$run/console.log"
                ;;
            20261217T142203Z-lcxRvC)
                grep -E 'LOCK ACQUIRED|WAITING for|Status: BLOCKED' "$run/app.log"
                awk -F, 'NR==1 || $3==10 || $3==44' "$run/monitor.csv"
                ;;
            20261217T142249Z-7UhPAy) tail -3 "$run/app.log" ;;
        esac
    done
}
choice=${1:-all}
case "$choice" in
    1|2|3|all) ;;
    *) echo '사용법: bash replay.sh [1|2|3|all]' >&2; exit 2 ;;
esac
echo 'B4-2 | 저장된 실험 기록 재생 · 2026-12-17 UTC'
if [[ "$choice" == all || "$choice" == 1 ]]; then
    echo '① 메모리 누수'
    show_pair 20261217T142048Z-cs2J2m 20261217T142057Z-lWctvX
fi
if [[ "$choice" == all || "$choice" == 2 ]]; then
    echo '② CPU 과점유'
    show_pair 20261217T142220Z-JkmRSi 20261217T142254Z-fKGzD7
fi
if [[ "$choice" == all || "$choice" == 3 ]]; then
    echo '③ 교착상태'
    show_pair 20261217T142203Z-lcxRvC 20261217T142249Z-7UhPAy
fi
