#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""F3-04: clock.csv z bezposredniego pomiaru zegarow na Machine1.

Uzycie: fcw_clock.py WYJSCIE [--period-s S]

ara::core::SteadyClock to std::chrono::steady_clock, czyli CLOCK_MONOTONIC
(M-070). Co S s (domyslnie 1) czyta kolejno monotonic (m1), realtime (r),
monotonic (m2). Przesuniecie scienny - monotoniczny w tej probce lezy w
[r - m2, r - m1]. Plik WYJSCIE (tests/integration/README.md, clock.csv):
  offset_min_ns,offset_max_ns
  min(r - m2),max(r - m1)
czyli najmniejsze i najwieksze mozliwe przesuniecie z calego przebiegu.
Pierwsza probka od razu, ostatnia przy SIGTERM/SIGINT; plik powstaje
dopiero wtedy (w czasie przebiegu nic nie pisze na dysk). Na stdout przy
koncu: liczba probek, offset_min_ns, offset_max_ns, najwieksza szerokosc
pojedynczej probki (m2 - m1) w ns.
Kod: 0 = zapisano, 1 = blad zapisu albo brak probek.
"""

import os
import signal
import sys
import time

MONO = time.CLOCK_MONOTONIC
REAL = time.CLOCK_REALTIME


def main(argv):
    if len(argv) not in (2, 4) or (len(argv) == 4 and argv[2] != "--period-s"):
        sys.stderr.write(__doc__)
        return 2
    out = argv[1]
    period = float(argv[3]) if len(argv) == 4 else 1.0
    stop = []

    def on_signal(signum, _frame):
        stop.append(signum)

    signal.signal(signal.SIGTERM, on_signal)
    signal.signal(signal.SIGINT, on_signal)
    lo = None
    hi = None
    width = 0
    count = 0
    while True:
        m1 = time.clock_gettime_ns(MONO)
        r = time.clock_gettime_ns(REAL)
        m2 = time.clock_gettime_ns(MONO)
        lo = r - m2 if lo is None else min(lo, r - m2)
        hi = r - m1 if hi is None else max(hi, r - m1)
        width = max(width, m2 - m1)
        count += 1
        if stop:
            break
        # sleep przerwany sygnalem wraca od razu (PEP 475 tylko gdy handler
        # nie rzuca), wiec petla konczy sie po nastepnej probce.
        deadline = m2 + int(period * 1e9)
        while not stop:
            left = deadline - time.clock_gettime_ns(MONO)
            if left <= 0:
                break
            time.sleep(min(left / 1e9, 0.2))
    tmp = out + ".part"
    try:
        with open(tmp, "w", encoding="ascii") as f:
            f.write("offset_min_ns,offset_max_ns\n")
            f.write(f"{lo},{hi}\n")
        os.replace(tmp, out)
    except OSError as err:
        sys.stderr.write(f"fcw_clock.py: zapis {out}: {err}\n")
        return 1
    print(f"probki {count} offset_min_ns {lo} offset_max_ns {hi} "
          f"rozrzut_ns {hi - lo} max_szerokosc_probki_ns {width}")
    return 0 if count else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
