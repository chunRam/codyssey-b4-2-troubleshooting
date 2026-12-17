#!/usr/bin/env bash
# Replay the six saved runs without Docker or credentials.
set -euo pipefail
cd "$(dirname "$0")/results"
export LC_ALL=C

show_duration() {
    awk '
        function seconds(t, parts) {
            split(substr(t, 12), parts, ":")
            return parts[1]*3600 + parts[2]*60 + parts[3]
        }
        /^window_s=/ {window=substr($1,10); start=seconds(substr($2,7))}
        /^observation_limit=/ {limited=1}
        /^end=/ {
            elapsed=seconds(substr($1,5))-start
            if (elapsed<0) elapsed+=86400
            if (limited) printf "최소 %s초 생존 (관찰 시간 종료)\n", window
            else printf "실행 시간 %.3f초\n", elapsed
        }' "$1/run.txt"
}

show_pair() {
    local run pid
    for run in "$@"; do
        echo "=== $run ==="
        cat "$run/run.txt"
        show_duration "$run"
        case "$run" in
            20261217T142048Z-cs2J2m|20261217T142057Z-lWctvX)
                awk -F, 'NR==1 || $6!=rss {print $3, $6; rss=$6}' "$run/monitor.csv"
                grep -E 'Memory limit exceeded|Self-terminating process|SELF-TERMINATED' "$run/console.log"
                ;;
            20261217T142220Z-JkmRSi|20261217T142254Z-fKGzD7)
                pid=$(awk 'NR==2 {print $2}' "$run/process.log")
                awk -v pid="$pid" '/^top - / {t=$3; frame++}
                    frame>1 && $1==pid && (!found || $9+0>peak) {found=1; peak=$9; time=t; prev=last}
                    $1==pid {last=$9}
                    END {
                        if (!found) {print "PID별 CPU 표본 부족"; exit 1}
                        printf "%s UTC  PID %s  직전 %.1f%% → 최고 %.1f%%\n", time,pid,prev,peak
                    }' "$run/top.log"
                grep -E 'CPU Threshold Violated|WATCHDOG|Starting cooldown' "$run/console.log"
                ;;
            20261217T142203Z-lcxRvC)
                cat "$run/process.log"
                grep -E 'LOCK ACQUIRED|WAITING for|Status: BLOCKED' "$run/app.log"
                awk -F, 'NR==1 || $3==10 || $3==44' "$run/monitor.csv"
                echo '10~44초 구간 표본 수 / PID / RSS(MiB) / CPU(%)'
                awk -F, 'NR>1 && $3>=10 && $3<=44 {print $2, $6, $7}' "$run/monitor.csv" | sort | uniq -c
                tail -n 5 "$run/threads.log"
                ;;
            20261217T142249Z-7UhPAy)
                awk '/Status: BLOCKED/ {n++} END {print "BLOCKED 기록 수", n+0}' "$run/app.log"
                tail -n 3 "$run/app.log"
                ;;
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
