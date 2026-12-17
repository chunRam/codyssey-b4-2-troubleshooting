"""Replay the two saved memory cases locally. No network or notification delivery."""
import csv
import re
from datetime import datetime
from pathlib import Path

RESULTS = Path(__file__).resolve().parent / "results"


def first_growth(samples):
    # Six consecutive readings from one PID span roughly five seconds.
    for i in range(5, len(samples)):
        window = samples[i-5:i+1]
        if len({row["pid"] for row in window}) != 1:
            continue
        times = [datetime.strptime(row["utc"], "%Y-%m-%dT%H:%M:%S.%fZ") for row in window]
        rss = [float(row["rss_mib"]) for row in window]
        if not all(0.5 <= (b-a).total_seconds() <= 1.5 for a, b in zip(times, times[1:])):
            continue
        if rss[-1] - rss[0] >= 40 and all(b >= a for a, b in zip(rss, rss[1:])):
            return times[-1]
    return None


def replay(folder):
    run = (folder / "run.txt").read_text()
    limit = int(re.search(r"MEMORY_LIMIT=(\d+)", run)[1])
    with (folder / "monitor.csv").open() as stream:
        warning = first_growth(list(csv.DictReader(stream)))
    urgent = previous = None
    for line in (folder / "app.log").read_text().splitlines():
        stamp = datetime.strptime(line[:23], "%Y-%m-%d %H:%M:%S,%f")
        if "Memory limit exceeded" in line:
            break
        match = re.search(r"Current Heap: (\d+)MB", line)
        if match:
            heap = int(match[1])
            if previous is not None and previous < heap and 0.75 * limit <= heap < limit:
                urgent = urgent or stamp
            previous = heap
    else:
        raise ValueError(f"{folder.name}: MemoryGuard 한도 초과 기록 없음")

    print(f"{limit} MB | 한도 초과 {stamp.time().isoformat(timespec='milliseconds')} UTC")
    for label, event in (("RSS 주의", warning), ("힙 긴급", urgent)):
        if event is None or event >= stamp:
            print(f"  {label} | 사전 경보 없음")
        else:
            print(f"  {label} | {event.time().isoformat(timespec='milliseconds')} UTC"
                  f" | {(stamp-event).total_seconds():.3f}초 전")


if __name__ == "__main__":
    for case in ("20261217T142048Z-cs2J2m", "20261217T142057Z-lWctvX"):
        replay(RESULTS / case)
