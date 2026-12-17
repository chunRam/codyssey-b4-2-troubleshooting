#!/usr/bin/env bash
# Linux only. Run in a fresh output directory with the app's listening PID.
set -eu
export LC_ALL=C TZ=UTC
pid=${1:?usage: monitor.sh PID}
[[ $pid =~ ^[1-9][0-9]*$ ]]
printf 'utc,pid,elapsed_s,state,rss_kib,rss_mib,cpu_pct\n' > monitor.csv
# Keep top's original frame timestamps. Its output can arrive a frame late.
top -b -w 160 -d "${TOP_INTERVAL:-1}" -p "$pid" > top.log &
top_pid=$!
trap 'kill "$top_pid" 2>/dev/null || true; wait "$top_pid" || true' EXIT
hz=$(getconf CLK_TCK)
previous=""
while [[ -r /proc/$pid/stat ]]; do
    stamp=$(date -u +%FT%T.%3NZ)
    read -r elapsed status rss < <(ps -p "$pid" -o etimes=,stat=,rss=) || break
    [[ $status != Z* ]] || break
    # Remove PID and (command). Fields 14 and 15 are user and system CPU ticks.
    read -r stat < "/proc/$pid/stat" || break
    read -ra fields <<< "${stat##*) }"
    ticks=$((fields[11]+fields[12]))
    read -r now _ < /proc/uptime
    cpu=NA
    if [[ -n $previous ]]; then
        cpu=$(awk -v dticks="$((ticks-last_ticks))" -v hz="$hz" -v t="$now" -v prev="$previous" \
            'BEGIN {if(t>prev) printf "%.2f",100*dticks/hz/(t-prev); else print "NA"}')
    fi
    previous=$now
    last_ticks=$ticks
    mib=$(awk -v kib="$rss" 'BEGIN {printf "%.2f", kib/1024}')
    printf '%s,%s,%s,%s,%s,%s,%s\n' "$stamp" "$pid" "$elapsed" "$status" "$rss" "$mib" "$cpu" >> monitor.csv
    {
        echo "$stamp"
        ps -L -p "$pid" -o pid,tid,stat,time,wchan:24,comm || break
    } >> threads.log
    sleep 1
done
