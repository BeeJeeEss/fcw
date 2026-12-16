#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""F3-04: spoznienia ramek w przebiegu (metoda F3-01, prog 5 ms).

Uzycie: fcw_frame_lag.py ara_loader.log [capture.csv ...] [--limit-ms MS]

Zrodla (kazde osobno, kazdy ciag ramek osobno):
  RADP     wpis 'Cykl, ramka: N' Providera (po powrocie z Send), log 1 ms
  FCWC     wpis #COM OnNotification eventu 32769 (ObjectList) w Consumerze,
           przypisany do ramki w oknie [Cykl - 20 ms, Cykl + 25 ms)
  capture  rekordy object_list sondy: receive_ns wzgledem harmonogramu
           z timestamp_ns (zegar monotoniczny, ns) i receive_ns - timestamp_ns
Spoznienie ramki k: czas - (t1 + 50 ms * (k - k1)), minus minimum w ciagu,
czyli przesuniecie wzgledem najwczesniejszej ramki. Nowy ciag: ramka 1
Providera (wznowienie) albo w capture skok timestamp_ns o > 1 s lub w tyl.
Linie logu bywaja sklejone, wiec dzielimy po znaczniku czasu wpisu.
Na stdout jedna linia na ciag oraz lista spoznien > MS (domyslnie 5).
Kod: 0 = zero spoznien > MS, 1 = sa spoznienia, 2 = brak danych.
"""

import csv
import re
import sys
from datetime import datetime

PERIOD_MS = 50.0
REC = re.compile(r"(\d{4}/\d\d/\d\d \d\d:\d\d:\d\d\.\d{3}) \d+ (\w+) (\S+) "
                 r"(\w+) \[")


def stamp_ms(text):
    return datetime.strptime(text, "%Y/%m/%d %H:%M:%S.%f").timestamp() * 1e3


def records(text):
    found = list(REC.finditer(text))
    for i, m in enumerate(found):
        end = found[i + 1].start() if i + 1 < len(found) else len(text)
        yield m.group(1), m.group(2), m.group(3), text[m.end():end]


def lateness(points):
    """points: (indeks ramki, czas ms, etykieta) -> [(spoznienie ms, etykieta)]."""
    k1, t1 = points[0][0], points[0][1]
    raw = [(t - (t1 + PERIOD_MS * (k - k1)), label) for k, t, label in points]
    low = min(x for x, _ in raw)
    return [(round(x - low, 3), label) for x, label in raw]


def from_log(path):
    with open(path, errors="replace") as f:
        text = f.read()
    radp, fcwc = [], []
    for stamp, app, ctx, msg in records(text):
        if app == "RADP" and ctx == "RADP":
            m = re.match(r" Cykl, ramka: (\d+)", msg)
            if m:
                k = int(m.group(1))
                if k == 1 or not radp:
                    radp.append([])
                radp[-1].append((k, stamp_ms(stamp), stamp[11:]))
        elif (app == "FCWC" and "OnNotification" in msg and "32769" in msg):
            fcwc.append((stamp_ms(stamp), stamp[11:]))
    series = [("RADP", r) for r in radp]
    for r in radp:
        rx, j = [], 0
        for k, t, _ in r:
            while j < len(fcwc) and fcwc[j][0] < t - 20:
                j += 1
            if j < len(fcwc) and fcwc[j][0] < t + 25:
                rx.append((k, fcwc[j][0], fcwc[j][1]))
                j += 1
        if rx:
            series.append(("FCWC", rx))
    return series


def from_capture(path):
    rows = []
    with open(path, newline="") as f:
        for row in csv.DictReader(f):
            if row.get("kind") == "object_list":
                rows.append((int(row["timestamp_ns"]), int(row["receive_ns"])))
    series, delays = [], []
    for ts, recv in rows:
        if (not series or ts < series[-1][-1][3]
                or ts - series[-1][-1][3] > 1_000_000_000):
            series.append([])
            base = ts
        k = round((ts - base) / (PERIOD_MS * 1e6))
        series[-1].append((k, recv / 1e6, f"ts={ts}", ts))
        delays.append(((recv - ts) / 1e6, ts))
    out = [(f"capture {path}", [p[:3] for p in s]) for s in series]
    return out, delays


def main(argv):
    limit = 5.0
    args = list(argv[1:])
    if "--limit-ms" in args:
        i = args.index("--limit-ms")
        limit = float(args[i + 1])
        del args[i:i + 2]
    if not args:
        sys.stderr.write(__doc__)
        return 2
    series = from_log(args[0])
    delay_info = []
    for path in args[1:]:
        s, delays = from_capture(path)
        series += s
        delay_info.append((path, delays))
    if not series:
        print("brak ramek w danych")
        return 2
    total_late = 0
    for name, points in series:
        if len(points) < 2:
            print(f"{name}: ciag z {len(points)} ramka, pominiety")
            continue
        late = lateness(points)
        over = [(x, label) for x, label in late if x > limit]
        total_late += len(over)
        print(f"{name}: ramki {len(points)}, spoznien > {limit:g} ms: "
              f"{len(over)}, max {max(x for x, _ in late):g} ms")
        if over:
            print("    " + ", ".join(f"{label} +{x:g}" for x, label in over[:30])
                  + (" ..." if len(over) > 30 else ""))
    for path, delays in delay_info:
        if not delays:
            continue
        over = [(d, ts) for d, ts in delays if d > limit]
        total_late += len(over)
        print(f"capture {path}: receive_ns - timestamp_ns, listy {len(delays)}, "
              f"max {max(d for d, _ in delays):.3f} ms, > {limit:g} ms: "
              f"{len(over)}")
        if over:
            print("    " + ", ".join(f"ts={ts} {d:.3f}" for d, ts in over[:30]))
    return 1 if total_late else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
