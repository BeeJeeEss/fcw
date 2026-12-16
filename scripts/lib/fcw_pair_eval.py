#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""F2-13: ocena przebiegow pary FCW z logu EMD (scripts/fcw_pair_test.sh).

Uzycie:
  fcw_pair_eval.py PRZYPADEK RUN_DIR --expected PLIK.expected.csv
PRZYPADEK: provider-first, consumer-first, restart, kill, term, term-direct.
RUN_DIR/ara_loader.log to wyjscie run.sh -R (EMD, SMD i aplikacje).
term-direct: SIGTERM wysyla skrypt, nie EMD; czasy w RUN_DIR/sigterm.txt
("RRRR/MM/DD GG:MM:SS.mmm PID", zegar maszyny jak w logu).
F2-16: po nieoczekiwanym koncu procesu FcwSM wznawia FcwGroup.Running:
kill wymaga wznowienia bez zadania ze skryptu, term-direct przyjmuje
jednego wznowionego Consumera na cykl (zamkniety kodem 0 przez EMD).
Na stdout jedna linia na cykl (PASS/FAIL i liczby), potem podsumowanie.
Kod wyjscia: 0 = PASS kazdego cyklu, 1 = FAIL albo brak danych, 2 = uzycie.

Zrodla czasu (jeden zegar maszyny, rozdzielczosc 1 ms):
- SMD: ShellRequestImpl::SetFGState() = zadanie zmiany stanu FcwGroup,
- EMD: Enter Starting/Running State, Terminate Process (SIGTERM),
  Terminated with exit code / by signal, Force to kill process,
- RADP Debug "Cykl, ramka: N" = wyslanie ramki N (po Send),
- FCWC: "Znaleziono usluge", "Koniec degradacji", "Wejscie w degradacje",
  "Zmiana poziomu ostrzezenia" (teksty od F2-15).
Consumer nie loguje kazdej przyjetej listy, wiec pierwsza przyjeta ramka to
ostatnia ramka wyslana przed "Koniec degradacji" (ramki co 50 ms), a jej
poziom i TTC musza sie zgadzac z wierszem PLIK.expected.csv.
Gdy ostatnia ramka wyszla przed znalezieniem uslugi (krotki scenariusz,
Provider pierwszy z dluga przerwa), poprawne jest: brak list i zmian poziomu.
"""

import argparse
import csv
import datetime
import os
import re
import sys

PROV = "radar_provider_process"
CONS = "fcw_consumer_process"
PROCS = PROV + "|" + CONS
TS = r"(\d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2}\.\d{3}) \d+ "

PATTERNS = [
    ("set", TS + r"SMD #CMG Info \[ ShellRequestImpl::SetFGState\(\), "
     r"fgName: FcwGroup fgState: (\w+)"),
    ("start", TS + r"EMD #EMD Info \[ Process (" + PROCS +
     r") \{ (\d+) \} Enter Starting State\."),
    ("running", TS + r"EMD #EMD Info \[ Process (" + PROCS +
     r") \{ (\d+) \} Enter Running State\."),
    ("term", TS + r"EMD #EMD \w+ \[ Terminate  Process \{ (" + PROCS +
     r") , (\d+) \}"),
    ("exit", TS + r"EMD #EMD Info \[ (" + PROCS +
     r") \{ (\d+) \} Terminated with exit code \{ (-?\d+) \}"),
    ("signal", TS + r"EMD #EMD Info \[ (" + PROCS +
     r") \{ (\d+) \} Terminated by signal \{ (-?\d+) \}"),
    ("unexpected", TS + r"EMD #EMD Error \[ Process \{ (" + PROCS +
     r") \} terminated Unexpected because of \{ ([^}]*) \}"),
    ("forcekill", TS + r"EMD #EMD \w+ \[ Force to kill process ?(" + PROCS +
     r")"),
    ("frame", TS + r"RADP RADP Debug \[ Cykl, ramka: (\d+) "),
    ("p_end", TS + r"RADP RADP Info \[ Koniec scenariusza, ramek: (\d+)"),
    ("found", TS + r"FCWC FCWC Info \[ Znaleziono usluge ObjectList, "
     r"subskrypcja aktywna"),
    ("left", TS + r"FCWC FCWC Warn \[ Koniec degradacji"),
    ("deg", TS + r"FCWC FCWC Warn \[ Wejscie w degradacje, brak "
     r"poprawnej ObjectList od ms: (\d+)"),
    ("level", TS + r"FCWC FCWC Info \[ Zmiana poziomu ostrzezenia: (\w+) -> (\w+) "
     r"(?:TTC \[s\]: ([-+0-9.eE]+) id: (\d+)|bez TTC i id obiektu)"),
    ("rejected", TS + r"FCWC FCWC Warn \[ Lista ObjectList odrzucona: ([^\]]*)"),
    ("app_error", TS + r"(RADP RADP|FCWC FCWC) (Error|Fatal) \[ ([^\]]*)"),
    ("capi_error", TS + r"(RADP|FCWC) (#\w+) (Error|Fatal) \[ ([^\n]{0,100})"),
    ("capi_warn", TS + r"(RADP|FCWC) (#\w+) Warn \[ ([^\n]{0,100})"),
]

# Tolerancje (zlecenie F2-13, M-054; F2-12: chwile zmian +-25 ms).
DEG_MS = 150
LOOP_MS = 20
LEVEL_DT_MS = 25
TTC_EPS = 1e-3
STOP_LIMIT_MS = 2000
TERM_STOP_LIMIT_MS = 1000
TERM_WINDOW_MS = (0, 150)
TERM_MIN_IN_WINDOW = 30


def _time(text):
    return datetime.datetime.strptime(text, "%Y/%m/%d %H:%M:%S.%f")


def ms(a, b):
    """Czas od a do b w ms."""
    return int(round((b - a).total_seconds() * 1000))


class Event:
    def __init__(self, kind, t, pos, groups):
        self.kind = kind
        self.t = t
        self.pos = pos
        self.g = groups


def parse(text):
    events = []
    for kind, pattern in PATTERNS:
        for m in re.finditer(pattern, text):
            events.append(Event(kind, _time(m.group(1)), m.start(),
                                m.groups()[1:]))
    events.sort(key=lambda e: (e.t, e.pos))
    return events


class Life:
    """Jedno uruchomienie procesu (pid) wedlug EMD."""

    def __init__(self, proc, pid, start):
        self.proc = proc
        self.pid = pid
        self.start = start
        self.running = None
        self.term = None
        self.end = None
        self.code = None
        self.signal = None
        self.killed = False
        self.unexpected = None

    def stop_ms(self):
        if self.term is None or self.end is None:
            return None
        return ms(self.term, self.end)

    def describe(self):
        if self.end is None:
            how = "dziala do konca logu"
        elif self.signal is not None:
            how = "sygnal {}".format(self.signal)
        else:
            how = "kod {}".format(self.code)
        return "{} pid {}: {}, stop {} ms{}".format(
            self.proc, self.pid, how,
            "-" if self.stop_ms() is None else self.stop_ms(),
            ", SIGKILL od EMD" if self.killed else "")


def lives(events, proc):
    result = []
    by_pid = {}
    for e in events:
        if e.kind == "start" and e.g[0] == proc:
            life = Life(proc, e.g[1], e.t)
            result.append(life)
            by_pid[e.g[1]] = life
            continue
        if e.kind in ("running", "term", "exit", "signal") and e.g[0] == proc:
            life = by_pid.get(e.g[1])
            if life is None:
                continue
            if e.kind == "running":
                life.running = e.t
            elif e.kind == "term":
                life.term = e.t
            elif e.kind == "exit":
                life.end, life.code = e.t, int(e.g[2])
            else:
                life.end, life.signal = e.t, int(e.g[2])
        elif e.kind in ("forcekill", "unexpected") and e.g[0] == proc:
            # Dotyczy ostatniego uruchomienia przed tym wpisem.
            started = [x for x in result if x.start <= e.t]
            if started:
                if e.kind == "forcekill":
                    started[-1].killed = True
                else:
                    started[-1].unexpected = e.g[1]
    return result


def exit_ok(life, limit_ms):
    """Pusty napis, gdy proces dostal SIGTERM i skonczyl sie kodem 0."""
    if life.end is None:
        return "{} pid {} nie skonczyl sie".format(life.proc, life.pid)
    if life.killed:
        return "{} pid {}: SIGKILL od EMD".format(life.proc, life.pid)
    if life.signal is not None or life.code != 0:
        return "{} pid {}: {}".format(life.proc, life.pid, life.describe())
    if life.term is None:
        return "{} pid {}: koniec bez SIGTERM od EMD".format(life.proc,
                                                            life.pid)
    if life.stop_ms() > limit_ms:
        return "{} pid {}: stop {} ms > {} ms".format(
            life.proc, life.pid, life.stop_ms(), limit_ms)
    return ""


def load_expected(path):
    rows = []
    with open(path, encoding="utf-8") as f:
        for row in csv.DictReader(f):
            ttc = row["ttc_s"]
            ident = row["object_id"]
            rows.append({
                "time_ms": int(row["time_ms"]),
                "list": row["list"],
                "level": row["level"],
                "ttc": None if ttc in ("", "no_ttc") else float(ttc),
                "id": None if ident == "" else int(ident),
            })
    return rows


def expected_transitions(rows, first, last):
    """Zmiany poziomu dla ramek first..last (numeracja od 1)."""
    result = []
    prev = "kUnavailable"
    for frame in range(first, last + 1):
        row = rows[frame - 1]
        if row["level"] == "any":
            continue
        if row["level"] != prev:
            result.append((frame, row))
            prev = row["level"]
    return result


def level_text(level, ttc, ident):
    if ttc is None:
        return "{} bez TTC".format(level)
    return "{} TTC {:.3f} id {}".format(level, ttc, ident)


class Segment:
    """Odbior list Consumera w czasie jednego zycia Providera."""

    def __init__(self, events, rows, prov, until, need_first_frame):
        self.ok = True
        self.reasons = []
        self.first = None
        self.last = None
        self.deg_ms = None
        self.deg_logged_ms = None
        self.recovery_ms = None
        self.found_ms = None
        self.level_at_stop = None
        self.transitions = 0
        self.note = None
        start = prov.start
        window = [e for e in events if start <= e.t < until]
        frames = [(int(e.g[0]), e.t) for e in window if e.kind == "frame" and
                  (prov.end is None or e.t <= prov.end)]
        if not frames:
            self._fail("brak ramek Providera pid {}".format(prov.pid))
            return
        self.last, t_last = frames[-1]
        if self.last > len(rows):
            self._fail("ramka {} poza scenariuszem".format(self.last))
            return
        self.level_at_stop = rows[self.last - 1]["level"]
        found = [e for e in window if e.kind == "found"]
        if found and prov.running is not None:
            self.found_ms = ms(prov.running, found[0].t)
        if found and found[0].t > t_last:
            # Krotki scenariusz (np. multi_object, 4 ramki) skonczyl sie,
            # zanim Consumer znalazl usluge: zadna lista nie mogla dojsc,
            # wiec poprawne jest tylko "brak list i brak zmian poziomu".
            late = [e for e in window if e.kind in ("left", "level") and
                    e.t >= found[0].t]
            if late:
                self._fail("ostatnia ramka {} ms przed znalezieniem uslugi, "
                           "a Consumer zmienil poziom".format(
                               ms(t_last, found[0].t)))
            else:
                self.note = ("scenariusz skonczony {} ms przed znalezieniem "
                             "uslugi, brak list zgodnie z oczekiwaniem".format(
                                 ms(t_last, found[0].t)))
            return
        lefts = [e for e in window if e.kind == "left" and
                 e.t >= frames[0][1] - datetime.timedelta(milliseconds=5)]
        if not lefts:
            self._fail("brak 'Koniec degradacji' (Consumer nie przyjal listy)")
            return
        t_left = lefts[0].t
        if prov.running is not None:
            self.recovery_ms = ms(prov.running, t_left)
        before = [(n, t) for n, t in frames
                  if t <= t_left + datetime.timedelta(milliseconds=5)]
        if not before:
            self._fail("'Koniec degradacji' przed pierwsza ramka")
            return
        self.first = before[-1][0]
        if need_first_frame and self.first != 1:
            self._fail("pierwsza przyjeta ramka {}, oczekiwana 1".format(
                self.first))
        degs = [e for e in window if e.kind == "deg" and e.t > t_left]
        t_deg = degs[0].t if degs else until
        if degs:
            if degs[0].t < t_last:
                self._fail("degradacja przed ostatnia ramka {}".format(
                    self.last))
            self.deg_ms = ms(t_last, degs[0].t)
            self.deg_logged_ms = int(degs[0].g[0])
            if abs(self.deg_ms - DEG_MS) > LOOP_MS:
                self._fail("degradacja {} ms po ostatniej liscie, oczekiwane "
                           "{}+-{}".format(self.deg_ms, DEG_MS, LOOP_MS))
            after = [e for e in window if e.kind == "level" and
                     e.t >= degs[0].t]
            if not after or after[0].g[1] != "kUnavailable":
                self._fail("po degradacji brak zmiany na kUnavailable")
            later = [e for e in degs[1:]]
            if later:
                self._fail("{} dodatkowych degradacji".format(len(later)))
        else:
            self._fail("brak degradacji po ostatniej liscie (ramka {})".format(
                self.last))
        if all(r["list"] == "ok" for r in rows):
            rejected = [e for e in window if e.kind == "rejected"]
            if rejected:
                self._fail("{} odrzuconych list".format(len(rejected)))
        levels = [e for e in window if e.kind == "level" and
                  t_left <= e.t < t_deg]
        exp = expected_transitions(rows, self.first, self.last)
        frame_time = dict(frames)
        self.transitions = len(levels)
        if len(levels) != len(exp):
            self._fail("zmian poziomu {}, oczekiwane {}: log [{}], "
                       "scenariusz [{}]".format(
                           len(levels), len(exp),
                           ", ".join(e.g[1] for e in levels),
                           ", ".join(r["level"] for _, r in exp)))
        for e, (frame, row) in zip(levels, exp):
            ttc = None if e.g[2] is None else float(e.g[2])
            ident = None if e.g[3] is None else int(e.g[3])
            good = (e.g[1] == row["level"] and
                    (ttc is None) == (row["ttc"] is None) and
                    (ttc is None or abs(ttc - row["ttc"]) <= TTC_EPS) and
                    (ttc is None or ident == row["id"]))
            dt = ms(frame_time[frame], e.t) if frame in frame_time else None
            if not good:
                self._fail("ramka {}: log {}, scenariusz {}".format(
                    frame, level_text(e.g[1], ttc, ident),
                    level_text(row["level"], row["ttc"], row["id"])))
            elif dt is None or abs(dt) > LEVEL_DT_MS:
                self._fail("ramka {}: zmiana {} ms od wyslania".format(
                    frame, dt))

    def _fail(self, reason):
        self.ok = False
        self.reasons.append(reason)

    def describe(self):
        if self.note:
            return "ostatnia ramka {}: {}".format(self.last, self.note)
        return ("ramki {}..{} (przepadlo {}), zmian poziomu {}, "
                "kRunning->1. lista {} ms, degradacja {} ms (log {} ms), "
                "poziom przy ostatniej ramce {}").format(
                    self.first, self.last,
                    "-" if self.first is None else self.first - 1,
                    self.transitions,
                    "-" if self.recovery_ms is None else self.recovery_ms,
                    "-" if self.deg_ms is None else self.deg_ms,
                    "-" if self.deg_logged_ms is None else self.deg_logged_ms,
                    self.level_at_stop)


def windows(events, state):
    """Okna od kolejnych zadan FcwGroup.state do nastepnego takiego zadania."""
    sets = [e.t for e in events if e.kind == "set" and e.g[0] == state]
    end = datetime.datetime.max
    return [(t, sets[i + 1] if i + 1 < len(sets) else end)
            for i, t in enumerate(sets)]


def report(name, ok, text, reasons):
    print("{} {}: {}".format(name, "PASS" if ok else "FAIL", text))
    for reason in reasons:
        print("    - " + reason)


def in_window(life_list, a, b):
    return [x for x in life_list if a <= x.start < b]


def eval_order(events, rows, case):
    first_state = "ProviderOnly" if case == "provider-first" else "ConsumerOnly"
    provs, conss = lives(events, PROV), lives(events, CONS)
    sets_running = [e.t for e in events if e.kind == "set" and
                    e.g[0] == "Running"]
    results = []
    for number, (a, b) in enumerate(windows(events, first_state), 1):
        reasons = []
        p_list, c_list = in_window(provs, a, b), in_window(conss, a, b)
        t_run = [t for t in sets_running if a <= t < b]
        if len(p_list) != 1 or len(c_list) != 1 or len(t_run) != 1:
            report("cykl {}".format(number), False, "uruchomien Providera {}, "
                   "Consumera {}, zadan Running {}".format(
                       len(p_list), len(c_list), len(t_run)), [])
            results.append(False)
            continue
        prov, cons, t_run = p_list[0], c_list[0], t_run[0]
        first, second = (prov, cons) if case == "provider-first" else (cons,
                                                                       prov)
        if not first.start < t_run <= second.start:
            reasons.append("kolejnosc startu inna niz {} -> Running".format(
                first_state))
        if first.end is not None and first.end < second.start:
            reasons.append("{} skonczyl sie przed startem drugiego".format(
                first.proc))
        extra = ""
        if case == "consumer-first":
            frames = [e.t for e in events if e.kind == "frame" and
                      prov.start <= e.t < b]
            t_frame = frames[0] if frames else b
            early = [e for e in events if e.kind in ("left", "level") and
                     cons.start <= e.t < t_frame]
            if early:
                reasons.append("zmiana poziomu przed pierwsza ramka "
                               "(Consumer nie byl w kUnavailable)")
            if cons.running is not None:
                extra = ", Consumer bez Providera {} ms".format(
                    ms(cons.running, prov.start))
        seg = Segment(events, rows, prov, min(b, cons.end or b),
                      case == "consumer-first")
        reasons += seg.reasons
        for life in (prov, cons):
            problem = exit_ok(life, STOP_LIMIT_MS)
            if problem:
                reasons.append(problem)
        gap = ms(first.start, t_run)
        ok = not reasons
        report("cykl {}".format(number), ok,
               "{} pierwszy, Running po {} ms{}; Provider kRunning->found {} "
               "ms; {}; stop P {} ms, C {} ms".format(
                   first.proc, gap, extra,
                   "-" if seg.found_ms is None else seg.found_ms,
                   seg.describe(), prov.stop_ms(), cons.stop_ms()), reasons)
        results.append(ok)
    return results


def eval_restart(events, rows, case):
    provs, conss = lives(events, PROV), lives(events, CONS)
    results = []
    if len(conss) != 1:
        report("Consumer", False, "uruchomien {} (oczekiwane 1, ten sam "
               "pid)".format(len(conss)), [])
        return [False]
    cons = conss[0]
    print("Consumer: jeden pid {} przez caly przebieg; {}".format(
        cons.pid, cons.describe()))
    if case == "kill":
        return eval_kill(events, rows, provs, cons)
    for number, prov in enumerate(provs):
        until = provs[number + 1].start if number + 1 < len(provs) else (
            cons.end or datetime.datetime.max)
        seg = Segment(events, rows, prov, until, True)
        reasons = list(seg.reasons)
        problem = exit_ok(prov, STOP_LIMIT_MS)
        if problem:
            reasons.append(problem)
        if prov.unexpected is not None:
            reasons.append("EMD: nieoczekiwane zakonczenie Providera")
        name = "start" if number == 0 else "restart {}".format(number)
        ok = not reasons
        report(name, ok, "Provider pid {}: {}; stop {} ms".format(
            prov.pid, seg.describe(), prov.stop_ms()), reasons)
        results.append(ok)
    problem = exit_ok(cons, STOP_LIMIT_MS)
    if problem:
        report("Consumer koniec", False, problem, [])
        results.append(False)
    return results


def eval_kill(events, rows, provs, cons):
    results = []
    if len(provs) < 2:
        report("kill", False, "Provider uruchomiony {} raz(y), oczekiwane 2 "
               "(przed i po SIGKILL)".format(len(provs)), [])
        return [False]
    killed, again = provs[0], provs[1]
    sets = [e.t for e in events if e.kind == "set"]
    after_kill = [t for t in sets if killed.end and t > killed.end]
    auto = after_kill and again.start < after_kill[0]
    print("EMD po SIGKILL: {}; nieoczekiwane zakonczenie: {}; nowy start "
          "Providera {} (pid {}, {} ms po zabiciu)".format(
              killed.describe(), killed.unexpected or "brak wpisu",
              "sam (FcwSM, bez zadania ze skryptu)" if auto else "dopiero po zadaniu "
              "FcwGroup.Running", again.pid,
              ms(killed.end, again.start) if killed.end else "-"))
    states = [e for e in events if e.kind == "set" and killed.end and
              e.t > killed.end]
    print("Zadania stanu po SIGKILL: {}".format(
        ", ".join(e.g[0] for e in states) or "brak"))
    seg = Segment(events, rows, killed, again.start, True)
    reasons = list(seg.reasons)
    if killed.signal != 9:
        reasons.append("Provider nie skonczyl sie sygnalem 9")
    # F2-16: wznowienie robi FcwSM (ErrorRecovery), nie skrypt.
    if not auto:
        reasons.append("Provider nie wznowiony sam (FcwSM)")
    elif again.running is None:
        reasons.append("wznowiony Provider bez kRunning")
    else:
        print("Wznowienie: SIGKILL -> kRunning {} ms".format(
            ms(killed.end, again.running)))
    if len(provs) != 2:
        reasons.append("Provider uruchomiony {} razy, oczekiwane 2".format(
            len(provs)))
    report("SIGKILL", not reasons, "Provider pid {}: {}".format(
        killed.pid, seg.describe()), reasons)
    results.append(not reasons)
    until = cons.end or datetime.datetime.max
    seg = Segment(events, rows, again, until, True)
    reasons = list(seg.reasons)
    problem = exit_ok(again, STOP_LIMIT_MS)
    if problem:
        reasons.append(problem)
    report("ponowny start", not reasons, "Provider pid {}: {}".format(
        again.pid, seg.describe()), reasons)
    results.append(not reasons)
    problem = exit_ok(cons, STOP_LIMIT_MS)
    if problem:
        report("Consumer koniec", False, problem, [])
        results.append(False)
    return results


def load_sigterms(run_dir):
    """term-direct: pid -> czas SIGTERM z sigterm.txt (pomocnik roota)."""
    result = {}
    path = os.path.join(run_dir, "sigterm.txt")
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"(\d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2}\.\d{3}) "
                         r"(\d+)$", line.strip())
            if m:
                result[m.group(2)] = _time(m.group(1))
    return result


def eval_term(events, direct=None):
    conss = lives(events, CONS)
    founds = [e.t for e in events if e.kind == "found"]
    results = []
    delays = []
    stops = []
    restarted = 0
    for number, (a, b) in enumerate(windows(events, "Running"), 1):
        c_list = in_window(conss, a, b)
        if direct is not None and len(c_list) > 1:
            # F2-16: po SIGTERM spoza EMD FcwSM uruchamia Consumera
            # ponownie, a ProviderOnly zamyka go zwyczajnie (kod 0).
            extra, c_list = c_list[1:], c_list[:1]
            for life in extra:
                problem = exit_ok(life, STOP_LIMIT_MS)
                ok = not problem and len(extra) == 1
                report("cykl {} wznowienie".format(number), ok,
                       "Consumer pid {} od FcwSM: {}".format(
                           life.pid, life.describe()),
                       [problem] if problem else [])
                results.append(ok)
                restarted += 1
        if len(c_list) != 1:
            report("cykl {}".format(number), False,
                   "uruchomien Consumera {}".format(len(c_list)), [])
            results.append(False)
            continue
        cons = c_list[0]
        end = cons.end or b
        found = [t for t in founds if cons.start <= t <= end]
        reasons = []
        if direct is not None:
            # SIGTERM od skryptu: EMD nie ma wpisu Terminate, koniec
            # zglasza jako nieoczekiwany. Liczy sie kod 0 i czas.
            if cons.term is not None:
                reasons.append("EMD wyslal SIGTERM, oczekiwany tylko od "
                               "skryptu")
            cons.term = direct.get(cons.pid)
            if cons.term is None:
                reasons.append("brak czasu SIGTERM w sigterm.txt")
        problem = exit_ok(cons, TERM_STOP_LIMIT_MS)
        if problem:
            reasons.append(problem)
        delay = None
        if found and cons.term is not None:
            delay = ms(found[0], cons.term)
        if cons.stop_ms() is not None:
            stops.append(cons.stop_ms())
        where = "SIGTERM przed znalezieniem uslugi"
        if delay is not None:
            where = "SIGTERM {} ms po znalezieniu".format(delay)
            delays.append(delay)
        ok = not reasons
        report("cykl {}".format(number), ok, "Consumer pid {}: {}; {}".format(
            cons.pid, where, cons.describe()), reasons)
        results.append(ok)
    if direct is not None:
        print("Consumer wznowiony przez FcwSM po SIGTERM spoza EMD: {} z {} "
              "cykli".format(restarted, len(results) - restarted))
    lo, hi = TERM_WINDOW_MS
    inside = [d for d in delays if lo <= d <= hi]
    buckets = {}
    for d in inside:
        start = (d // 25) * 25
        buckets[start] = buckets.get(start, 0) + 1
    print("Opoznienie SIGTERM od znalezienia (ms), w oknie {}..{}: {} "
          "zamkniec; przedzialy po 25 ms: {}".format(
              lo, hi, len(inside), ", ".join(
                  "{}-{}: {}".format(k, k + 24, v)
                  for k, v in sorted(buckets.items()))))
    print("Opoznienia: min {} max {}; poza oknem: {}; czas zamkniecia max {} "
          "ms".format(min(delays) if delays else "-",
                      max(delays) if delays else "-",
                      len(delays) - len(inside),
                      max(stops) if stops else "-"))
    if len(inside) < TERM_MIN_IN_WINDOW:
        report("okno", False, "{} zamkniec w oknie, wymagane {}".format(
            len(inside), TERM_MIN_IN_WINDOW), [])
        results.append(False)
    return results


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("case", choices=["provider-first", "consumer-first",
                                         "restart", "kill", "term",
                                         "term-direct"])
    parser.add_argument("run_dir")
    parser.add_argument("--expected", required=True)
    args = parser.parse_args(argv[1:])
    log = os.path.join(args.run_dir, "ara_loader.log")
    try:
        with open(log, encoding="utf-8", errors="replace") as f:
            text = f.read()
    except OSError as err:
        print("FAIL: brak logu {}: {}".format(log, err))
        return 1
    events = parse(text)
    if not any(e.kind == "set" for e in events):
        print("FAIL: w logu brak zadan FcwGroup ({})".format(log))
        return 1
    rows = load_expected(args.expected)
    if args.case in ("provider-first", "consumer-first"):
        results = eval_order(events, rows, args.case)
    elif args.case in ("restart", "kill"):
        results = eval_restart(events, rows, args.case)
    elif args.case == "term":
        results = eval_term(events)
    else:
        try:
            direct = load_sigterms(args.run_dir)
        except OSError as err:
            print("FAIL: brak sigterm.txt: {}".format(err))
            return 1
        results = eval_term(events, direct)
        unexpected = [e for e in events if e.kind == "unexpected"]
        print("EMD: nieoczekiwane zakonczenie {}x (oczekiwane przy SIGTERM "
              "spoza EMD)".format(len(unexpected)))
    errors = [e for e in events if e.kind == "app_error"]
    for e in errors:
        print("Blad aplikacji: {} {} {}".format(e.t.time(), e.g[0], e.g[2]))
    capi = {}
    for e in events:
        if e.kind in ("capi_error", "capi_warn"):
            key = "{} {} {}".format(e.g[0], e.g[1], e.g[-1][:70])
            capi[key] = capi.get(key, 0) + 1
    for key, count in sorted(capi.items(), key=lambda kv: -kv[1])[:8]:
        print("CAPI Warn/Error x{}: {}".format(count, key))
    if errors and args.case != "kill":
        results.append(False)
    if not results:
        print("FAIL: brak cykli do oceny")
        return 1
    failed = results.count(False)
    print("WYNIK: {} ({} ocen, {} FAIL)".format(
        "PASS" if failed == 0 else "FAIL", len(results), failed))
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
