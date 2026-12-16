#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""F3-07: zgodnosc operator.csv z logiem EMD (events.csv z extract_logs.py).

Uzycie: fcw_operator_check.py EVENTS_CSV

events.csv z extract_logs.py --operator-events zawiera wpisy operatora
(signal, request, observe) i zdarzenia EMD (start, running, exit, group).
Sprawdza:
  signal  PID byl ostatnim kRunning aplikacji przed sygnalem i konczy sie
          po sygnale (log EMD ma 1 ms, dlatego tolerancja 1 ms); dla KILL,
          SEGV i ABRT koniec tym sygnalem, dla TERM kod albo SIGTERM;
  request po zadaniu grupa osiaga zadany stan przed nastepnym zadaniem
          albo obserwacja (nadpisanie przez Running jest dozwolone, gdy
          potem przychodzi ponowienie);
  observe jest dokladnie jeden, na koncu wpisow operatora.
Jedna linia na wpis operatora. Kod 0 = zgodne, 1 = niezgodne, 2 = brak
danych.
"""

import csv
import sys

MS = 1000000


def main(argv):
    if len(argv) != 2:
        sys.stderr.write(__doc__)
        return 2
    with open(argv[1], newline="", encoding="utf-8") as f:
        events = list(csv.DictReader(f))
    for e in events:
        e["ns"] = int(e["ns"])
    operator = [e for e in events
                if e["kind"] in ("signal", "request", "observe")]
    if not operator:
        print("brak wpisow operatora")
        return 2
    ok = True
    marks = [e["ns"] for e in operator if e["kind"] != "signal"]
    for e in operator:
        if e["kind"] == "signal":
            app, pid, sig = e["app"], e["pid"], e["value"]
            running = [r for r in events if r["kind"] == "running" and
                       r["app"] == app and r["ns"] <= e["ns"]]
            current = running[-1]["pid"] if running else "-"
            ends = [r for r in events if r["kind"] == "exit" and
                    r["app"] == app and r["pid"] == pid and
                    r["ns"] + MS > e["ns"]]
            end = ends[0] if ends else None
            if sig == "SIGTERM":
                end_ok = end is not None
            else:
                end_ok = end is not None and end["value"] == sig
            good = current == pid and end_ok
            print("{} signal {} {} pid {}: biezacy kRunning pid {}, koniec "
                  "{}".format(
                      "OK " if good else "BLAD", sig, app, pid, current,
                      "brak" if end is None else "{} po {:.1f} ms".format(
                          end["value"], (end["ns"] - e["ns"]) / MS)))
            ok = ok and good
        elif e["kind"] == "request":
            later = [m for m in marks if m > e["ns"]]
            until = later[0] if later else None
            groups = [g for g in events if g["kind"] == "group" and
                      g["ns"] + MS > e["ns"] and
                      (until is None or g["ns"] < until)]
            reached = [g for g in groups if g["value"] == e["value"]]
            seen = ",".join(g["value"] for g in groups) or "brak"
            retried = any(r["kind"] == "request" and r["ns"] > e["ns"] and
                          r["value"] == e["value"] for r in operator)
            good = bool(reached) or retried
            note = "" if reached or not retried else " (nadpisane, ponowione)"
            print("{} request {}: stany grupy do nastepnego wpisu: {}{}".format(
                "OK " if good else "BLAD", e["value"], seen, note))
            ok = ok and good
    observes = [e for e in operator if e["kind"] == "observe"]
    good = len(observes) == 1 and operator[-1]["kind"] == "observe"
    print("{} observe: {} wpis(y), ostatni wpis operatora: {}".format(
        "OK " if good else "BLAD", len(observes), operator[-1]["kind"]))
    ok = ok and good
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
