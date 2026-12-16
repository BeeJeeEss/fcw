#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""F3-07: zdarzenia jednego procesu z logu EMD w czasie przebiegu.

Uzycie (czasy w ns od epoki UTC; log EMD ma czas UTC z dokladnoscia 1 ms):
  fcw_emd_watch.py exit LOG PROC PID
      czas konca PID (exit code albo sygnal) i opis; kod 1, gdy brak.
  fcw_emd_watch.py start-after LOG PROC NS
      "PID CZAS" pierwszego startu PROC od NS (ta sama milisekunda
      tez sie liczy); kod 1, gdy brak.
  fcw_emd_watch.py running LOG PROC PID
      czas kRunning PID; kod 1, gdy brak.
  fcw_emd_watch.py group-after LOG GRUPA.STAN NS
      czas pierwszego "FunctionGroup { .../GRUPA } change to STAN state"
      od NS (ta sama milisekunda tez sie liczy); kod 1, gdy brak.
  fcw_emd_watch.py last LOG PROC -
      "PID START KONIEC" ostatniego startu PROC; KONIEC to "-", gdy proces
      jeszcze dziala; kod 1, gdy PROC nie startowal.

Napisy EMD jak w fcw_emd_log.py; linie logu bywaja sklejone, dlatego
szukamy w calym tekscie.
"""

import calendar
import datetime
import re
import sys

_TS = (r"(\d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2}\.\d{3}) \d+ EMD #EMD \w+ "
       r"\[ ")
MS = 1000000


def _ns(text):
    t = datetime.datetime.strptime(text, "%Y/%m/%d %H:%M:%S.%f")
    return calendar.timegm(t.timetuple()) * 10**9 + t.microsecond * 1000


def main(argv):
    if len(argv) != 5 or argv[1] not in ("exit", "start-after", "running",
                                             "last", "group-after"):
        sys.stderr.write(__doc__)
        return 2
    mode, log, proc = argv[1], argv[2], re.escape(argv[3])
    with open(log, encoding="utf-8", errors="replace") as f:
        text = f.read()
    if mode == "group-after":
        group, _, state = argv[3].partition(".")
        since = int(argv[4]) // MS * MS
        for m in re.finditer(_TS + r"FunctionGroup \{ [^ ]*/" +
                             re.escape(group) + r" \} change to " +
                             re.escape(state) + r" state", text):
            if _ns(m.group(1)) >= since:
                print(_ns(m.group(1)))
                return 0
        return 1
    if mode == "start-after":
        since = int(argv[4]) // MS * MS
        for m in re.finditer(_TS + r"Process " + proc +
                             r" \{ (\d+) \} Enter Starting State\.", text):
            if _ns(m.group(1)) >= since:
                print(m.group(2), _ns(m.group(1)))
                return 0
        return 1
    if mode == "last":
        starts = list(re.finditer(_TS + r"Process " + proc +
                                  r" \{ (\d+) \} Enter Starting State\.", text))
        if not starts:
            return 1
        last = starts[-1]
        m = re.search(_TS + proc + r" \{ " + last.group(2) +
                      r" \} Terminated (with exit code|by signal)", text)
        print(last.group(2), _ns(last.group(1)),
              _ns(m.group(1)) if m else "-")
        return 0
    pid = re.escape(argv[4])
    if mode == "running":
        m = re.search(_TS + r"Process " + proc + r" \{ " + pid +
                      r" \} Enter Running State\.", text)
        if m is None:
            return 1
        print(_ns(m.group(1)))
        return 0
    m = re.search(_TS + proc + r" \{ " + pid +
                  r" \} Terminated (with exit code|by signal) \{ (-?\d+) \}",
                  text)
    if m is None:
        return 1
    kind = "code" if m.group(2).startswith("with") else "signal"
    print(_ns(m.group(1)), kind, m.group(3))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
