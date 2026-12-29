"""Summarize logs from Everyday.swift. Each line has case, action, index,
total ms, action ms, display ms and process footprint in bytes.
"""
import math
import statistics
import sys
from collections import defaultdict
from pathlib import Path


def summarize(paths):
    rows = defaultdict(list)
    first = defaultdict(list)
    peaks = []
    for path in paths:
        lines = path.read_text().splitlines()
        assert lines[-1].startswith("done "), path
        run = defaultdict(list)
        for line in lines:
            parts = line.split()
            if parts and parts[0] in {"typical", "large"}:
                run[parts[1]].append(list(map(float, parts[3:])))
        for action, count in (("mount", 1), ("open", 50), ("type", 250), ("save", 50)):
            assert len(run[action]) == count, path
            first[action].append(run[action][0][0])
            rows[action].extend(run[action][1:])
        rows["resume"].extend(run["type"][5::5])
        rows["steady"].extend(r for i, r in enumerate(run["type"]) if i % 5)
        peaks.append(max(r[-1] for data in run.values() for r in data)/2**20)
    print(" ".join(p.name for p in paths))
    print("first in each process (ms)", {k: [round(x, 2) for x in v] for k, v in first.items()})
    print("peak sampled MiB", [round(x, 1) for x in peaks])
    print("action n median p95 mean action_median display_median (ms)")
    for action, data in rows.items():
        if not data:
            continue
        totals, action_ms, display, _ = zip(*data)
        print(action, len(totals), *(round(x, 3) for x in (
            statistics.median(totals), sorted(totals)[math.ceil(.95*len(totals))-1],
            statistics.mean(totals), statistics.median(action_ms), statistics.median(display))))


if __name__ == "__main__":
    summarize([Path(p) for p in sys.argv[1:]])
