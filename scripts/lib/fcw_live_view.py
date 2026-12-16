#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""F3-13 (D-046): podglad FCW na zywo w terminalu i kolorowanie logu ara.

Tylko biblioteka standardowa. Zrodlo danych: capture.csv niezaleznego
odbiorcy testowego (tests/integration/README.md, "Format danych"):
kind,receive_ns,timestamp_ns,level,id,distance_bits,rel_speed_bits,
quality_pct,object_count; pola double jako 16 cyfr hex (big endian).

Uzycie:
  fcw_live_view.py view --capture PLIK [--log PLIK] [--log-lines N]
      [--log-level POZIOM] [--status-file PLIK] [--watch-pid PID]
      [--screen-log PLIK] [--color auto|always|never]
      Czyta PLIK na biezaco (zwykly plik albo FIFO), ekran co 0,1 s.
  fcw_live_view.py replay PLIK.csv [--speed X] [--dump] [--exit-at-end]
      [--screen-log PLIK] [--color ...]
      Odtwarza zapisany capture.csv w tempie receive_ns. --dump: bez
      ekranu, jeden wiersz na notyfikacje i GET (rodzaj, receive_ns,
      surowy poziom, nazwa), potem podsumowanie.
  fcw_live_view.py color [--min-level POZIOM] [--color ...]
      Filtr stdin -> stdout dla logu ara: Error i Fatal czerwone, Warn
      zolte, Debug i Verbose przygaszone.

Poziom pochodzi zawsze z DriverWarning (wiersze warning i get). Wartosc
spoza 0-3 to kUnavailable (docs/architecture.md, D-023). TTC najblizszego
obiektu liczone tylko do podgladu, nie wplywa na poziom. Gdy przez ponad
1 s nie ma notyfikacji, ekran pokazuje "brak danych".
Kolory tylko na terminalu; NO_COLOR (niepuste) albo wyjscie nie do
terminala wylacza kolory.
"""

import argparse
import collections
import math
import os
import re
import signal
import stat
import struct
import sys
import time

REFRESH_S = 0.1
STALE_NS = 1_000_000_000
MIN_CLOSING_SPEED_MPS = 0.1  # libs/fcw_core constants.h, kMinClosingSpeedMps

LEVELS = {
    0: ("kNone", "NONE", "brak ostrzeżenia", "green"),
    1: ("kPreliminary", "PRELIMINARY", "ostrzeżenie wstępne", "yellow"),
    2: ("kCollision", "COLLISION", "ostrzeżenie kolizyjne", "red"),
    3: ("kUnavailable", "UNAVAILABLE", "funkcja niedostępna", "grey"),
}
NO_DATA = ("brak danych", "BRAK DANYCH", "brak notyfikacji przez ponad 1 s",
           "grey")

ANSI = {
    "green": "\x1b[1;92m",
    "yellow": "\x1b[1;93m",
    "red": "\x1b[1;91m",
    "grey": "\x1b[90m",
    "dim": "\x1b[2m",
    "bold": "\x1b[1m",
    "reset": "\x1b[0m",
}

# 5x5, '#' = pelny blok.
FONT = {
    "A": [" ### ", "#   #", "#####", "#   #", "#   #"],
    "B": ["#### ", "#   #", "#### ", "#   #", "#### "],
    "C": [" ####", "#    ", "#    ", "#    ", " ####"],
    "D": ["#### ", "#   #", "#   #", "#   #", "#### "],
    "E": ["#####", "#    ", "#### ", "#    ", "#####"],
    "H": ["#   #", "#   #", "#####", "#   #", "#   #"],
    "I": ["#####", "  #  ", "  #  ", "  #  ", "#####"],
    "K": ["#   #", "#  # ", "###  ", "#  # ", "#   #"],
    "L": ["#    ", "#    ", "#    ", "#    ", "#####"],
    "M": ["#   #", "## ##", "# # #", "#   #", "#   #"],
    "N": ["#   #", "##  #", "# # #", "#  ##", "#   #"],
    "O": [" ### ", "#   #", "#   #", "#   #", " ### "],
    "P": ["#### ", "#   #", "#### ", "#    ", "#    "],
    "R": ["#### ", "#   #", "#### ", "#  # ", "#   #"],
    "S": [" ####", "#    ", " ### ", "    #", "#### "],
    "U": ["#   #", "#   #", "#   #", "#   #", " ### "],
    "V": ["#   #", "#   #", "#   #", " # # ", "  #  "],
    "Y": ["#   #", " # # ", "  #  ", "  #  ", "  #  "],
    " ": ["   ", "   ", "   ", "   ", "   "],
}

LOG_RE = re.compile(
    r"^\d{4}/\d\d/\d\d \d\d:\d\d:\d\d\.\d+ +\d+ +\S+ +\S+ +"
    r"(Fatal|Error|Warn|Info|Debug|Verbose) +\[")
LOG_ORDER = {"Fatal": 0, "Error": 1, "Warn": 2, "Info": 3, "Debug": 4,
             "Verbose": 5}
LOG_STYLE = {"Fatal": "red", "Error": "red", "Warn": "yellow",
             "Debug": "dim", "Verbose": "dim"}


def use_color(mode, stream):
    """Kolory tylko na terminalu i bez NO_COLOR (chyba ze --color always)."""
    if mode == "always":
        return True
    if mode == "never" or os.environ.get("NO_COLOR", ""):
        return False
    return stream.isatty()


def paint(text, style, color):
    if not color or not style:
        return text
    return ANSI[style] + text + ANSI["reset"]


def decode_double(bits):
    """16 cyfr hex (big endian) -> float; None przy blednym polu."""
    if len(bits) != 16:
        return None
    try:
        return struct.unpack(">d", bytes.fromhex(bits))[0]
    except ValueError:
        return None


def level_info(raw):
    """Surowy poziom z DriverWarning -> (nazwa, duzy napis, opis, kolor).

    Wartosc spoza 0-3 albo nieliczbowa to kUnavailable (D-023).
    """
    try:
        value = int(raw)
    except (TypeError, ValueError):
        return LEVELS[3]
    return LEVELS.get(value, LEVELS[3])


def preview_ttc(distance_m, rel_speed_mps):
    """TTC tylko do podgladu (wzor z REQ-01/02); None = brak TTC."""
    if distance_m is None or rel_speed_mps is None:
        return None
    if not (math.isfinite(distance_m) and math.isfinite(rel_speed_mps)):
        return None
    if distance_m <= 0 or rel_speed_mps >= -MIN_CLOSING_SPEED_MPS:
        return None
    return distance_m / -rel_speed_mps


def parse_line(line):
    """Wiersz capture.csv -> slownik albo None (naglowek, pusty, zly)."""
    line = line.rstrip("\r\n")
    if not line or line.startswith("kind,"):
        return None
    fields = line.split(",")
    if len(fields) < 9:
        return None
    kind = fields[0]
    try:
        receive_ns = int(fields[1])
    except ValueError:
        return None
    rec = {"kind": kind, "receive_ns": receive_ns}
    if kind in ("warning", "get"):
        rec["timestamp_ns"] = fields[2]
        rec["level"] = fields[3]
    elif kind == "object_list":
        rec["timestamp_ns"] = fields[2]
        try:
            rec["count"] = int(fields[8])
        except ValueError:
            rec["count"] = 0
    elif kind == "object":
        rec["id"] = fields[4]
        rec["distance_m"] = decode_double(fields[5])
        rec["rel_speed_mps"] = decode_double(fields[6])
        rec["quality_pct"] = fields[7]
    return rec


class ViewState:
    """Stan podgladu z kolejnych wierszy capture.csv."""

    def __init__(self):
        self.level_raw = None
        self.level_kind = None
        self.level_ns = None
        self.warnings = 0
        self.list_ns = None
        self.list_count = None
        self.objects = []
        self._pending = None
        self._pending_ns = None
        self._pending_count = 0
        self.last_event = None
        self.history = []  # (kind, receive_ns, raw) dla --dump

    def feed(self, rec):
        kind = rec["kind"]
        if kind in ("warning", "get"):
            self.level_raw = rec["level"]
            self.level_kind = kind
            self.level_ns = rec["receive_ns"]
            if kind == "warning":
                self.warnings += 1
            self.history.append((kind, rec["receive_ns"], rec["level"]))
        elif kind == "object_list":
            self._finish_list()
            self._pending = []
            self._pending_ns = rec["receive_ns"]
            self._pending_count = rec["count"]
            if self._pending_count == 0:
                self._finish_list()
        elif kind == "object":
            if self._pending is not None and rec["receive_ns"] == self._pending_ns:
                self._pending.append(rec)
                if len(self._pending) >= self._pending_count:
                    self._finish_list()
        else:
            self.last_event = kind

    def _finish_list(self):
        if self._pending is None:
            return
        self.list_ns = self._pending_ns
        self.list_count = self._pending_count
        self.objects = self._pending
        self._pending = None

    def closest(self):
        best = None
        for obj in self.objects:
            d = obj["distance_m"]
            if d is None or not math.isfinite(d):
                continue
            if best is None or d < best["distance_m"]:
                best = obj
        return best

    def shown_level(self, now_ns, hold=False):
        """Poziom na ekranie: z DriverWarning albo 'brak danych'.

        hold: kolejna porcja danych jest jeszcze spodziewana (LiveClock).
        """
        if self.level_ns is None:
            return NO_DATA
        if now_ns - self.level_ns > STALE_NS and not hold:
            return NO_DATA
        return level_info(self.level_raw)


class LiveClock:
    """Zegar podgladu na zywo w skali receive_ns odbiorcy.

    Odbiorca zapisuje wiersze danych przez bufor std::ofstream (flush tylko
    przy znacznikach, tests/integration/receiver.cc), wiec wiersze docieraja
    porcjami, do kilku sekund po receive_ns (porcja 8 KiB przy samych
    notyfikacjach 20 Hz to ok. 7 s). Podglad pokazuje stan z chwili
    "teraz - opoznienie": opoznienie = rozrzut (odczyt - receive_ns) plus
    margines, tylko rosnie, najwyzej MAX_DELAY_NS. Gdy pozniejsza porcja
    jest wieksza, obraz na chwile stoi: hold() mowi, ze kolejna porcja jest
    jeszcze spodziewana (od ostatniego odczytu minelo nie wiecej niz
    max(najdluzsza dotad przerwa miedzy porcjami, HOLD_MIN_NS) + 1 s), wiec
    zamiast "brak danych" zostaje ostatni poziom z dopiskiem "czekam na
    kolejna porcje". Dlatego na zywo "brak danych" pojawia sie dopiero po
    ok. 11 s bez nowych wierszy, a nie po 1 s (w --replay po 1 s).
    Najmniejsze (odczyt - receive_ns) wyrownuje zegary hosta i kontenera.
    """

    MARGIN_NS = 300_000_000
    MAX_DELAY_NS = 15_000_000_000
    HOLD_MIN_NS = 10_000_000_000

    def __init__(self):
        self.min_lag = None
        self.max_lag = None
        self.pending = collections.deque()
        self.last_arrival = None
        self.max_gap = 0

    def add(self, rec, arrival_ns):
        if self.last_arrival is not None:
            self.max_gap = max(self.max_gap, arrival_ns - self.last_arrival)
        self.last_arrival = arrival_ns
        lag = arrival_ns - rec["receive_ns"]
        if self.min_lag is None:
            self.min_lag = self.max_lag = lag
        else:
            self.min_lag = min(self.min_lag, lag)
            self.max_lag = max(self.max_lag, lag)
        self.pending.append(rec)

    def delay_ns(self):
        if self.min_lag is None:
            return 0
        return min(self.max_lag - self.min_lag + self.MARGIN_NS,
                   self.MAX_DELAY_NS)

    def hold(self, now_mono_ns):
        if self.last_arrival is None:
            return False
        window = max(self.max_gap, self.HOLD_MIN_NS) + STALE_NS
        return now_mono_ns - self.last_arrival <= window

    def display_ns(self, now_mono_ns):
        return now_mono_ns - (self.min_lag or 0) - self.delay_ns()

    def due(self, display_ns):
        """Wiersze z receive_ns <= display_ns, w kolejnosci pliku."""
        out = []
        while self.pending and self.pending[0]["receive_ns"] <= display_ns:
            out.append(self.pending.popleft())
        return out


class LineSource:
    """Nieblokujacy odczyt wierszy z pliku albo FIFO (jak tail -f)."""

    def __init__(self, path):
        self.path = path
        self.fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
        self.fifo = stat.S_ISFIFO(os.fstat(self.fd).st_mode)
        self.buf = b""

    def read_lines(self, limit=4 << 20):
        lines = []
        total = 0
        while total < limit:
            try:
                chunk = os.read(self.fd, 65536)
            except BlockingIOError:
                break
            if not chunk:
                break  # koniec danych na teraz (plik rosnie, FIFO bez pisarza)
            total += len(chunk)
            self.buf += chunk
        if b"\n" in self.buf:
            *done, self.buf = self.buf.split(b"\n")
            lines = [d.decode("utf-8", "replace") for d in done]
        return lines

    def close(self):
        os.close(self.fd)


def big_text(word):
    rows = ["", "", "", "", ""]
    for ch in word:
        glyph = FONT.get(ch, FONT[" "])
        for i in range(5):
            rows[i] += glyph[i].replace("#", "\u2588") + " "
    return [r.rstrip() for r in rows]


def fmt_age(ns):
    if ns is None:
        return "-"
    return "%.2f s" % (max(ns, 0) / 1e9)


def log_level(line):
    m = LOG_RE.match(line)
    if m:
        return m.group(1)
    if "Assertion" in line or "[ERROR]" in line:
        return "Error"
    return None


def color_log_line(line, color):
    level = log_level(line)
    return paint(line, LOG_STYLE.get(level), color)


class Screen:
    """Ramka tekstowa; ta sama tresc z kolorami i bez (zrzut)."""

    def __init__(self, title):
        self.title = title

    def lines(self, state, now_ns, width, status=None, log_lines=(),
              source_note="", delay_s=None, hold=False):
        """Lista (tekst, styl) do wypisania."""
        out = []
        clock = time.strftime("%H:%M:%S")
        out.append(("%s   %s" % (self.title, clock), "bold"))
        out.append(("\u2500" * min(width, 78), None))
        name, big, desc, style = state.shown_level(now_ns, hold)
        word_w = sum(len(FONT.get(c, FONT[" "])[0]) + 1 for c in big)
        if word_w <= width - 2:
            for row in big_text(big):
                out.append((" " + row, style))
        else:
            out.append((" " + big, style))
        if name == NO_DATA[0]:
            out.append((" %s" % desc, style))
        else:
            wait = ""
            if now_ns - state.level_ns > STALE_NS:
                wait = "  [czekam na kolejną porcję capture.csv]"
            out.append((" %s (%s): %s, z DriverWarning (%s)%s" % (
                name, state.level_raw, desc, state.level_kind, wait), style))
        out.append(("", None))
        age = None if state.level_ns is None else now_ns - state.level_ns
        out.append((" Ostatnia notyfikacja: %s temu   notyfikacji: %d%s" % (
            fmt_age(age), state.warnings, source_note), None))
        if delay_s is not None:
            out.append((" Opóźnienie podglądu: %.1f s (odbiorca zapisuje "
                        "capture.csv porcjami)" % delay_s, "dim"))
        if state.list_ns is None:
            out.append((" Lista obiektów: brak", None))
        else:
            note = "" if now_ns - state.list_ns <= STALE_NS \
                else " (brak nowych list)"
            out.append((" Lista obiektów: %d obiekt(y), %s temu%s" % (
                state.list_count, fmt_age(now_ns - state.list_ns), note),
                None))
        obj = state.closest()
        if obj is None:
            out.append((" Najbliższy obiekt: brak", None))
            out.append(("", None))
        else:
            v = obj["rel_speed_mps"]
            out.append((" Najbliższy obiekt: id %s   odległość %.1f m   "
                        "prędkość względna %s m/s" % (
                            obj["id"], obj["distance_m"],
                            "-" if v is None else "%+.2f" % v), None))
            ttc = preview_ttc(obj["distance_m"], v)
            ttc_txt = "brak (obiekt się nie zbliża)" if ttc is None \
                else "%.2f s" % ttc
            out.append((" TTC %s  (liczone tylko do podglądu, poziom "
                        "jest z DriverWarning)" % ttc_txt, "dim"))
        if state.last_event:
            out.append((" Odbiorca: %s" % state.last_event, "dim"))
        if status:
            out.append((" Przebieg: %s" % status, "dim"))
        if log_lines:
            out.append(("\u2500" * min(width, 78), None))
            for line in log_lines:
                out.append((line, LOG_STYLE.get(log_level(line))))
        out.append(("", None))
        out.append((" Ctrl+C: koniec", "dim"))
        return [(text[:width], st) for text, st in out]


def render(lines, color):
    return "\n".join(paint(t, s, color) for t, s in lines)


class Terminal:
    def __init__(self, enabled, color):
        self.enabled = enabled
        self.color = color
        self.active = False

    def __enter__(self):
        if self.enabled:
            sys.stdout.write("\x1b[?1049h\x1b[?25l")
            sys.stdout.flush()
            self.active = True
        return self

    def __exit__(self, *exc):
        if self.active:
            sys.stdout.write("\x1b[?25h\x1b[?1049l")
            sys.stdout.flush()
        return False

    def draw(self, lines):
        text = "\x1b[H" + "".join(
            paint(t, s, self.color) + "\x1b[K\n" for t, s in lines) + "\x1b[J"
        sys.stdout.write(text)
        sys.stdout.flush()


class ScreenLog:
    """Zrzut tekstowy bez kodow kolorow: przy zmianie poziomu i na koncu."""

    def __init__(self, path):
        self.fh = open(path, "a", encoding="utf-8") if path else None
        self.last = None

    def maybe(self, level_name, lines, force=False):
        if self.fh is None or (level_name == self.last and not force):
            return
        self.last = level_name
        self.fh.write("=== %s  %s\n" % (time.strftime("%H:%M:%S"), level_name))
        self.fh.write(render(lines, False) + "\n\n")
        self.fh.flush()

    def close(self):
        if self.fh:
            self.fh.close()


def read_status(path):
    """Ostatni niepusty wiersz pliku stanu (log skryptu przebiegu)."""
    if not path:
        return None
    try:
        with open(path, "rb") as fh:
            fh.seek(0, os.SEEK_END)
            size = fh.tell()
            fh.seek(max(0, size - 2048))
            data = fh.read().decode("utf-8", "replace")
    except OSError:
        return None
    for line in reversed(data.splitlines()):
        if line.strip():
            return line.strip()
    return None


def pid_alive(pid):
    try:
        with open("/proc/%d/stat" % pid, encoding="ascii") as fh:
            return fh.read().rsplit(")", 1)[1].split()[0] != "Z"
    except (OSError, IndexError):
        return False


def install_signals():
    """Ctrl+C, SIGTERM i SIGHUP koncza podglad z kodem 0.

    SIGINT ustawiany jawnie: proces uruchomiony w tle przez nieinteraktywna
    powloke dziedziczy ignorowanie SIGINT.
    """
    def stop(_signum, _frame):
        raise KeyboardInterrupt
    signal.signal(signal.SIGINT, stop)
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGHUP, stop)


def run_view(args):
    color = use_color(args.color, sys.stdout)
    tty = sys.stdout.isatty()
    state = ViewState()
    src = LineSource(args.capture)
    log_src = LineSource(args.log) if args.log else None
    log_min = LOG_ORDER[args.log_level]
    log_tail = collections.deque(maxlen=max(args.log_lines, 0))
    screen = Screen("FCW podgląd na żywo (capture.csv odbiorcy testowego)")
    shot = ScreenLog(args.screen_log)
    clock = LiveClock()
    lines = []
    last_plain = None
    install_signals()
    try:
        with Terminal(tty, color) as term:
            while True:
                tick = time.monotonic()
                now_mono = time.monotonic_ns()
                for line in src.read_lines():
                    rec = parse_line(line)
                    if rec is not None:
                        clock.add(rec, now_mono)
                if log_src is not None:
                    for line in log_src.read_lines():
                        if not line.strip():
                            continue
                        lvl = log_level(line)
                        if LOG_ORDER.get(lvl, 3) <= log_min:
                            log_tail.append(line)
                now_ns = clock.display_ns(now_mono)
                for rec in clock.due(now_ns):
                    state.feed(rec)
                hold = clock.hold(now_mono)
                level = state.shown_level(now_ns, hold)
                lines = screen.lines(
                    state, now_ns, term_width(), read_status(args.status_file),
                    list(log_tail), delay_s=clock.delay_ns() / 1e9, hold=hold)
                if tty:
                    term.draw(lines)
                elif level[0] != last_plain:
                    print("%s %s" % (time.strftime("%H:%M:%S"), level[0]),
                          flush=True)
                last_plain = level[0]
                shot.maybe(level[0], lines)
                if args.watch_pid and not pid_alive(args.watch_pid):
                    break
                time.sleep(max(0.0, REFRESH_S - (time.monotonic() - tick)))
    except KeyboardInterrupt:
        pass
    finally:
        if lines:
            shot.maybe("koniec", lines, force=True)
        shot.close()
        src.close()
        if log_src is not None:
            log_src.close()
    return 0


def term_width():
    try:
        return os.get_terminal_size().columns
    except OSError:
        return 80


def load_records(path):
    recs = []
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            rec = parse_line(line)
            if rec is not None:
                recs.append(rec)
    return recs


def run_replay(args):
    recs = load_records(args.csv)
    state = ViewState()
    if args.dump:
        for rec in recs:
            state.feed(rec)
        for kind, ns, raw in state.history:
            print("%s,%d,%s,%s" % (kind, ns, raw, level_info(raw)[0]))
        n_warn = sum(1 for k, _, _ in state.history if k == "warning")
        print("# notyfikacji %d, get %d, list %d" % (
            n_warn, len(state.history) - n_warn,
            sum(1 for r in recs if r["kind"] == "object_list")))
        return 0
    if not recs:
        print("brak wierszy danych w %s" % args.csv, file=sys.stderr)
        return 1
    color = use_color(args.color, sys.stdout)
    tty = sys.stdout.isatty()
    screen = Screen("FCW odtworzenie %s (x%g)" % (
        os.path.basename(args.csv), args.speed))
    shot = ScreenLog(args.screen_log)
    start_ns = recs[0]["receive_ns"]
    end_ns = recs[-1]["receive_ns"]
    t0 = time.monotonic_ns()
    i = 0
    lines = []
    last_plain = None
    install_signals()
    try:
        with Terminal(tty, color) as term:
            while True:
                tick = time.monotonic()
                now_ns = start_ns + int((time.monotonic_ns() - t0) * args.speed)
                while i < len(recs) and recs[i]["receive_ns"] <= now_ns:
                    state.feed(recs[i])
                    i += 1
                level = state.shown_level(now_ns)
                note = "" if i < len(recs) else "   (koniec pliku)"
                lines = screen.lines(state, now_ns, term_width(),
                                     source_note=note)
                if tty:
                    term.draw(lines)
                elif level[0] != last_plain:
                    print("%s %s" % (fmt_age(now_ns - start_ns), level[0]),
                          flush=True)
                last_plain = level[0]
                shot.maybe(level[0], lines)
                if args.exit_at_end and now_ns > end_ns:
                    break
                time.sleep(max(0.0, REFRESH_S - (time.monotonic() - tick)))
    except KeyboardInterrupt:
        pass
    finally:
        if lines:
            shot.maybe("koniec", lines, force=True)
        shot.close()
    return 0


def run_color(args):
    color = use_color(args.color, sys.stdout)
    min_order = LOG_ORDER[args.min_level]
    try:
        for line in sys.stdin:
            line = line.rstrip("\n")
            if LOG_ORDER.get(log_level(line), 3) > min_order:
                continue
            sys.stdout.write(color_log_line(line, color) + "\n")
            sys.stdout.flush()
    except KeyboardInterrupt:
        pass
    except BrokenPipeError:
        sys.stderr.close()
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    colors = ("auto", "always", "never")
    levels = list(LOG_ORDER)

    v = sub.add_parser("view", help="podglad na zywo")
    v.add_argument("--capture", required=True)
    v.add_argument("--log")
    v.add_argument("--log-lines", type=int, default=5)
    v.add_argument("--log-level", choices=levels, default="Info")
    v.add_argument("--status-file")
    v.add_argument("--watch-pid", type=int)
    v.add_argument("--screen-log")
    v.add_argument("--color", choices=colors, default="auto")

    r = sub.add_parser("replay", help="odtworzenie capture.csv")
    r.add_argument("csv")
    r.add_argument("--speed", type=float, default=1.0)
    r.add_argument("--dump", action="store_true")
    r.add_argument("--exit-at-end", action="store_true")
    r.add_argument("--screen-log")
    r.add_argument("--color", choices=colors, default="auto")

    c = sub.add_parser("color", help="kolorowanie logu ara (stdin)")
    c.add_argument("--min-level", choices=levels, default="Verbose")
    c.add_argument("--color", choices=colors, default="auto")

    args = ap.parse_args(argv)
    if args.cmd == "view":
        return run_view(args)
    if args.cmd == "replay":
        if args.speed <= 0:
            ap.error("--speed musi byc > 0")
        return run_replay(args)
    return run_color(args)


if __name__ == "__main__":
    sys.exit(main())
