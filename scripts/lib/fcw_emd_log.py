#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""F2-01: stan procesow FCW z logu EMD (ara_loader.log, wyjscie run.sh -R).

Uzycie:
  fcw_emd_log.py running LOG PROC... [--absent PROC...]
      0, gdy kazdy PROC ma ostatni pid w stanie Running i bez zakonczenia,
      a zaden z --absent nie wystartowal.
  fcw_emd_log.py stopped LOG PROC... [--max-stop-ms MS]
      0, gdy kazdy PROC dostal SIGTERM od EMD (Terminate Process) i
      zakonczyl sie kodem 0 w MS od SIGTERM, bez wymuszonego kill.

Na stdout jedna linia na proces. Napisy EMD jak w F1-07/F1-09:
  Process <p> { pid } Enter Starting State.
  Process <p> { pid } Enter Running State.
  Terminate  Process { <p> , pid }
  <p> { pid } Terminated with exit code { N }.
  Force to kill process ... (ExitTimeout)
Linie logu bywaja sklejone, dlatego szukamy w calym tekscie, nie od
poczatku linii.
"""

import datetime
import re
import sys

_TS = (r"(\d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2}\.\d{3}) \d+ EMD #EMD \w+ "
       r"\[ ")


def _time(text):
    return datetime.datetime.strptime(text, "%Y/%m/%d %H:%M:%S.%f")


class Proc:
    """Ostatnie uruchomienie jednego procesu w logu."""

    def __init__(self, text, name):
        p = re.escape(name)
        self.name = name
        starts = list(re.finditer(
            _TS + r"Process " + p + r" \{ (\d+) \} Enter Starting State\.",
            text))
        self.pid = starts[-1].group(2) if starts else None
        self.running = None
        self.term = None
        self.exit_time = None
        self.exit_code = None
        self.killed = False
        if self.pid is None:
            return
        pid = re.escape(self.pid)
        for m in re.finditer(_TS + r"Process " + p + r" \{ " + pid +
                             r" \} Enter Running State\.", text):
            self.running = _time(m.group(1))
        for m in re.finditer(_TS + r"Terminate  Process \{ " + p + r" , " +
                             pid + r" \}", text):
            self.term = _time(m.group(1))
        for m in re.finditer(_TS + p + r" \{ " + pid +
                             r" \} Terminated with exit code \{ (-?\d+) \}",
                             text):
            self.exit_time = _time(m.group(1))
            self.exit_code = int(m.group(2))
        self.killed = re.search(r"Force to kill process[^\]]*" + p,
                                text) is not None

    def stop_ms(self):
        if self.term is None or self.exit_time is None:
            return None
        return int((self.exit_time - self.term).total_seconds() * 1000)

    def describe(self):
        return ("{} pid={} running={} sigterm={} exit_code={} stop_ms={} "
                "force_kill={}").format(
                    self.name, self.pid or "-",
                    "yes" if self.running else "no",
                    "yes" if self.term else "no",
                    "-" if self.exit_code is None else self.exit_code,
                    "-" if self.stop_ms() is None else self.stop_ms(),
                    "yes" if self.killed else "no")


def _split(args, flag):
    if flag in args:
        i = args.index(flag)
        return args[:i], args[i + 1:]
    return args, []


def main(argv):
    if len(argv) < 4 or argv[1] not in ("running", "stopped"):
        sys.stderr.write(__doc__)
        return 2
    mode, log = argv[1], argv[2]
    with open(log, encoding="utf-8", errors="replace") as f:
        text = f.read()
    ok = True
    if mode == "running":
        names, absent = _split(argv[3:], "--absent")
        for name in names:
            proc = Proc(text, name)
            print(proc.describe())
            if proc.running is None or proc.exit_code is not None:
                ok = False
        for name in absent:
            proc = Proc(text, name)
            if proc.pid is not None:
                print(name + " started, but should not run in this state")
                ok = False
    else:
        names, limit = _split(argv[3:], "--max-stop-ms")
        max_ms = int(limit[0]) if limit else 2000
        for name in names:
            proc = Proc(text, name)
            print(proc.describe())
            ms = proc.stop_ms()
            if (proc.exit_code != 0 or ms is None or ms > max_ms or
                    proc.killed):
                ok = False
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
