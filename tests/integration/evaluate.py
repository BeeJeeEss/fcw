#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina

"""Ocena prób Machine1 według kontraktu FCW v1.1."""
import argparse
from bisect import bisect_left
import csv
from dataclasses import dataclass
from itertools import groupby
import math
import re
import struct
import sys
from pathlib import Path


MS = 1_000_000
SECOND = 1000 * MS
CYCLE = 50 * MS
MAX_LATENCY = 20 * MS
RATE_WINDOW = 10 * SECOND
PERFORMANCE_WINDOW = 60 * SECOND
PERFORMANCE_CYCLES = PERFORMANCE_WINDOW // CYCLE
RESTART_DELAY = SECOND
RESTART_LIMIT = 2 * SECOND
STOP_WINDOW = 5 * SECOND
UNAVAILABLE = 3
LEVELS = {"kNone": 0, "kPreliminary": 1, "kCollision": 2, "kUnavailable": 3}
APPS = {"radar_provider", "fcw_consumer"}
CAPTURE_FIELDS = (
    "kind", "receive_ns", "timestamp_ns", "level", "id", "distance_bits",
    "rel_speed_bits", "quality_pct", "object_count",
)

UPDATE_FIELDS = ("source_timestamp_ns", "update_begin_ns", "update_return_ns", "level")
TRACE_FIELDS = (*UPDATE_FIELDS, "cause", "list_timestamp_ns", "last_accept_ns", "result")
TIMEOUT_FIELDS = ("source_timestamp_ns", "last_accept_ns", "update_begin_ns",
                  "update_return_ns")
EVENT_FIELDS = ("kind", "ns", "app", "pid", "value")
CLOCK_FIELDS = ("offset_min_ns", "offset_max_ns")


class Failed(Exception):
    """Próba dostarczyła dowodu rozbieżności."""


class Incomplete(Exception):
    """Dane nie pozwalają rozstrzygnąć próby."""


def check(condition, message):
    if not condition:
        raise Failed(message)


def evidence(condition, message):
    if not condition:
        raise Incomplete(message)


def rows(path, fields):
    with path.open(encoding="utf-8", newline="") as stream:
        return list(read_rows(stream, fields))


def read_rows(stream, fields):
    reader = csv.DictReader(stream, strict=True)
    evidence(tuple(reader.fieldnames or ()) == fields,
             f"oczekiwane kolumny: {','.join(fields)}")
    for row in reader:
        evidence(None not in row and None not in row.values(),
                 f"zła liczba pól w wierszu {reader.line_num}")
        yield row


@dataclass
class Frame:
    ns: int
    received: int
    objects: list


@dataclass
class Warning:
    ns: int
    source: int
    level: int

    @property
    def effective_level(self):
        return self.level if 0 <= self.level <= 3 else UNAVAILABLE


class Capture:
    def __init__(self, path):
        self.frames = []
        self.warnings = []
        self.gets = []
        self.marks = {}
        records = iter(rows(path, CAPTURE_FIELDS))
        previous_ns = 0
        for row in records:
            kind = row["kind"]
            ns = int(row["receive_ns"])
            evidence(ns >= previous_ns, "cofnięty czas odbioru")
            previous_ns = ns
            if kind == "object_list":
                self.frames.append(self.read_frame(row, records))
            elif kind in ("warning", "get"):
                target = self.gets if kind == "get" else self.warnings
                target.append(Warning(ns, int(row["timestamp_ns"]),
                                      int(row["level"])))
            else:
                evidence(kind in ("capture_start", "capture_stop", "capture_end",
                                  "warning_subscribe", "warning_subscribed",
                                  "warning_unsubscribed", "object_subscribed",
                                  "object_unsubscribed", "object_available",
                                  "object_unavailable"),
                         f"nieznany rodzaj rekordu {kind}")
                self.marks.setdefault(kind, []).append(ns)
        self.start = self.marker("capture_start")
        finalized = self.marker("capture_end")
        self.end = self.marker("capture_stop") if "capture_stop" in self.marks else finalized
        evidence(finalized == previous_ns and self.start < self.end <= finalized,
                 "zapis nie zakończył się poprawnym capture_end")

    def marker(self, kind):
        values = self.marks.get(kind, [])
        evidence(len(values) == 1, f"oczekiwano jednego znacznika {kind}")
        return values[0]

    @staticmethod
    def read_frame(row, records):
        frame = Frame(int(row["timestamp_ns"]), int(row["receive_ns"]), [])
        count = int(row["object_count"])
        evidence(count >= 0, "ujemna liczba obiektów")
        for _ in range(count):
            obj = next(records, {})
            evidence(obj.get("kind") == "object" and
                     obj["receive_ns"] == row["receive_ns"] and
                     obj["timestamp_ns"] == row["timestamp_ns"],
                     "niepełny zapis ObjectList")
            real_fields = obj["distance_bits"], obj["rel_speed_bits"]
            evidence(all(re.fullmatch(r"[0-9a-f]{16}", bits)
                         for bits in real_fields),
                     "oczekiwano 16 cyfr szesnastkowych na double")
            frame.objects.append((int(obj["id"]), *real_fields,
                                  int(obj["quality_pct"])))
        return frame

    def covered(self, start, end):
        evidence(self.start <= start < end <= self.end,
                 f"zapis nie obejmuje przedziału {start}..{end} ns")

    def subscribed(self, service, start, end):
        self.covered(start, end)
        online = [ns for ns in self.marks.get(service + "_subscribed", [])
                  if ns <= start]
        offline = self.marks.get(service + "_unsubscribed", [])
        evidence(online and not any(online[-1] <= ns < end for ns in offline),
                 f"brak potwierdzonej ciągłej subskrypcji {service}")


def scenario_frames(path):
    fields = ("time_ms", "id", "distance_m", "rel_speed_mps", "quality_pct")
    with path.open(encoding="utf-8", newline="") as stream:
        data = read_rows((line for line in stream if not line.startswith("#")),
                         fields)
        frames = []
        for time, group in groupby(data, key=lambda row: int(row["time_ms"])):
            evidence(time * MS == len(frames) * CYCLE,
                     "niespójny czas w scenariuszu")
            objects = list(group)
            if len(objects) == 1 and all(not objects[0][field]
                                         for field in fields[1:]):
                objects = []
            frames.append([(int(obj["id"]), float(obj["distance_m"]),
                            float(obj["rel_speed_mps"]), int(obj["quality_pct"]))
                           for obj in objects])
    evidence(frames, "pusty scenariusz")
    return frames


def compare_objects(observed, expected, label):
    check(len(observed) == len(expected),
          f"{label}: obiekty {len(observed)} zamiast {len(expected)}")
    for index, (actual, wanted) in enumerate(zip(observed, expected)):
        obj_id, distance, speed, quality = actual
        want_id, want_distance, want_speed, want_quality = wanted
        check((obj_id, quality) == (want_id, want_quality),
              f"{label}, obiekt {index}: id/jakość {(obj_id, quality)} "
              f"zamiast {(want_id, want_quality)}")
        for name, result, value in (("distance_m", distance, want_distance),
                                    ("rel_speed_mps", speed, want_speed)):
            bits = struct.pack(">d", value).hex()
            if math.isnan(value):
                matches = math.isnan(struct.unpack(">d", bytes.fromhex(result))[0])
                expected_bits = "NaN"
            else:
                matches, expected_bits = result == bits, bits
            check(matches, f"{label}, obiekt {index}, {name}: "
                  f"{result} zamiast {expected_bits}")


def frame_sequence(capture, path):
    expected = scenario_frames(path)
    check(len(capture.frames) == len(expected),
          f"REQ-13/22/27: {len(capture.frames)} list zamiast {len(expected)}")
    previous = 0
    for index, (frame, wanted) in enumerate(zip(capture.frames, expected)):
        check(previous < frame.ns <= frame.received,
              f"ramka {index}: niewłaściwy timestamp_ns {frame.ns}")
        compare_objects(frame.objects, wanted, f"ramka {index}")
        previous = frame.ns
    return expected


def expected_rows(path, count):
    expected = rows(path, ("time_ms", "list", "level", "object_id", "ttc_s"))
    evidence(len(expected) == count, "wzorzec nie ma wiersza na każdą ramkę")
    for index, row in enumerate(expected):
        evidence(int(row["time_ms"]) * MS == index * CYCLE and
                 row["list"] in ("ok", "rejected") and
                 (row["level"] in LEVELS or row["level"] == "any"),
                 f"niepoprawny wzorzec dla ramki {index}")
    return expected


def first_warnings(warnings):
    first = {}
    for warning in warnings:
        if warning.source:
            first.setdefault(warning.source, warning)
    return first


def evaluate_sequence(args):
    capture = Capture(args.capture)
    frames = frame_sequence(capture, args.scenario)
    first_ns = capture.frames[0].ns
    capture.subscribed("object", first_ns, capture.end)
    capture.subscribed("warning", first_ns, capture.end)
    expected = expected_rows(args.expected, len(frames))
    first = first_warnings(capture.warnings)
    rejected = None
    if args.updates is not None:
        trace = trace_rows(args.updates)
        if trace and "cause" in trace[0]:
            rejected = {}
            for row in trace:
                if row["cause"] == "odrzucona" and row["result"] == "ok":
                    rejected.setdefault(int(row["list_timestamp_ns"]), []).append(row)
    last_valid = 0
    previous_level = UNAVAILABLE
    accepted_sources = {frame.ns for frame, row in zip(capture.frames, expected)
                        if row["list"] == "ok"}
    check(all(w.source == 0 or w.source in accepted_sources for w in capture.warnings),
          "DriverWarning: source_timestamp_ns spoza przyjętych list")
    receive_times = [item.ns for item in capture.warnings]
    first_accepted = next((frame.ns for frame, row in zip(capture.frames, expected)
                           if row["list"] == "ok"), None)
    if args.startup:
        evidence(first_accepted is not None, "brak ramki przyjętej we wzorcu")
        initial = [warning for warning in capture.warnings
                   if warning.ns < first_accepted]
        check(initial and all(w.level == UNAVAILABLE and w.source == 0
                              for w in initial),
              "REQ-15: przed pierwszą przyjętą listą oczekiwano kUnavailable/0")
    for index, (frame, wanted) in enumerate(zip(capture.frames, expected)):
        # The next source timestamp bounds the observation slot for a rejected
        # input, whose publication still has the previous accepted timestamp.
        end = (capture.frames[index + 1].ns if index + 1 < len(frames)
               else capture.end)
        if wanted["list"] == "ok":
            last_valid = frame.ns
            warning = first.get(last_valid)
            candidates = [warning] if warning else []
        else:
            start_index = bisect_left(receive_times, frame.ns)
            end_index = bisect_left(receive_times, end)
            candidates = [warning for warning in capture.warnings[start_index:end_index]
                          if warning.source == last_valid]
        check(candidates, f"ramka {index}: brak publikacji z timestamp {last_valid}")
        level = wanted["level"]
        if level == "any":
            # D-025 permits either side of the timeout boundary.
            allowed = {UNAVAILABLE, previous_level}
        else:
            allowed = {LEVELS[level]}
            previous_level = LEVELS[level]
        if wanted["list"] == "rejected" and rejected is not None:
            publications = rejected.get(frame.ns, [])
            matching = [item for item in publications
                        if int(item["source_timestamp_ns"]) == last_valid and
                        int(item["level"]) in allowed]
            check(matching,
                  f"ramka {index}: brak udanego Update z przyczyną odrzucona "
                  f"dla wejścia {frame.ns}, źródła {last_valid} i poziomu {sorted(allowed)}")
            check(any(warning.level == int(item["level"]) and
                      warning.ns >= int(item["update_begin_ns"])
                      for item in matching for warning in candidates),
                  f"ramka {index}: w cyklu nie odebrano poziomu zapisanego w Update")
        check(any(warning.level in allowed for warning in candidates),
              f"ramka {index}: oczekiwano {sorted(allowed)}, odebrano "
              f"{[warning.level for warning in candidates]}")
    if args.startup:
        updates = read_updates(args.updates)
        qualifying = [frame.ns for index, frame in enumerate(capture.frames)
                      if expected[index]["list"] == "ok" and
                      (index == 0 or frame.ns == first_accepted or
                       expected[index - 1]["level"] in ("any", "kUnavailable"))]
        for ns in qualifying:
            update = updates.get(ns)
            check_deadline(update, ns, "REQ-15")
            check(update[2] == first[ns].level,
                  f"REQ-15: różnica między Update i notyfikacją dla {ns}")
    return f"REQ-13/22/24/27: {len(frames)} list i wartości zgodne ze wzorcem"


def performance_span(capture, frames):
    evidence(len(frames) >= PERFORMANCE_CYCLES + 1,
             "potrzeba scenariusza z ≥1201 nominalnymi ramkami")
    start = capture.frames[0].ns
    end = start + PERFORMANCE_WINDOW
    capture.subscribed("object", start, end)
    finish = bisect_left([frame.ns for frame in capture.frames], end)
    evidence(0 < finish < len(frames),
             "nie zarejestrowano listy na granicy lub po 60 s")
    return finish


def evaluate_period(args):
    capture = Capture(args.capture)
    frames = frame_sequence(capture, args.scenario)
    finish = performance_span(capture, frames)
    observed = capture.frames
    periods = [b.ns - a.ns for a, b in zip(observed[:finish], observed[1:finish + 1])]
    good = sum(abs(period - CYCLE) <= 10 * MS for period in periods)
    result = (f"REQ-19: {good}/{len(periods)} ({good / len(periods):.3%}) w 40–60 ms, "
              f"min {min(periods) / MS:g} ms, max {max(periods) / MS:g} ms")
    check(good * 100 >= 99 * len(periods), result)
    return result


def trace_rows(path):
    evidence(path is not None, "brak śladu pierwszego Update w Consumerze")
    with path.open(encoding="utf-8", newline="") as stream:
        header = tuple(next(csv.reader(stream, strict=True), ()))
        evidence(header in (UPDATE_FIELDS, TRACE_FIELDS), "nieznany format updates.csv")
        stream.seek(0)
        trace = list(read_rows(stream, header))
    if header == TRACE_FIELDS:
        evidence(trace, "brak wpisów Publikacja w śladzie Consumera")
    return trace


def read_updates(path):
    result = {}
    for row in trace_rows(path):
        ns = int(row["source_timestamp_ns"])
        before, after = int(row["update_begin_ns"]), int(row["update_return_ns"])
        evidence(0 <= ns <= before <= after, "niespójne znaczniki Update")
        if "cause" in row and (row["cause"] != "lista" or row["result"] != "ok"
                               or int(row["list_timestamp_ns"]) != ns):
            continue
        if ns:
            old = result.get(ns)
            if old is None or before < old[0]:
                result[ns] = before, after, int(row["level"])
    return result


def check_deadline(update, ns, req):
    evidence(update is not None, f"{req}: brak zapisu Update dla {ns}")
    before, after, _ = update
    check(before - ns <= MAX_LATENCY,
          f"{req}: wejście w Update po {(before - ns) / MS:g} ms (>20 ms)")
    evidence(after - ns <= MAX_LATENCY,
             f"{req}: odstęp do powrotu w przedziale "
             f"{(before - ns) / MS:g}–{(after - ns) / MS:g} ms przecina próg 20 ms")


def evaluate_latency(args):
    capture = Capture(args.capture)
    frames = frame_sequence(capture, args.scenario)
    expected = expected_rows(args.expected, len(frames))
    finish = performance_span(capture, frames)
    timestamps = [frame.ns for frame in capture.frames[:finish]]
    evidence(all(len(objects) <= 32 and row["list"] == "ok"
                 for objects, row in zip(frames[:finish], expected)),
             "REQ-20: potrzeba przyjętych list z najwyżej 32 obiektami")
    updates = read_updates(args.updates)
    certain, possible = 0, len(timestamps)
    after_ns, widths = [], []
    for frame_index, ns in enumerate(timestamps):
        if ns not in updates:
            continue
        before, after, level = updates[ns]
        evidence(expected[frame_index]["level"] in LEVELS,
                 "REQ-20: brak jednoznacznego poziomu dla przyjętej listy")
        check(level == LEVELS[expected[frame_index]["level"]],
              f"REQ-20: zły poziom z pierwszego Update dla timestamp {ns}")
        certain += after - ns <= MAX_LATENCY
        possible -= before - ns > MAX_LATENCY
        after_ns.append(after - ns)
        widths.append(after - before)
    result = (f"REQ-20: co najmniej {certain}, co najwyżej {possible} z "
              f"{len(timestamps)} cykli w 20 ms; znaczniki {len(after_ns)}")
    check(possible * 100 >= 99 * len(timestamps), result)
    evidence(certain * 100 >= 99 * len(timestamps), result)
    return (f"{result}; max do znacznika po Update {max(after_ns) / MS:g} ms, "
            f"max szerokość przedziału {max(widths) / MS:g} ms")


def evaluate_rate(args):
    capture = Capture(args.capture)
    capture.subscribed("warning", args.start_ns, args.end_ns)
    evidence(args.end_ns - args.start_ns >= RATE_WINDOW and
             args.start_ns > capture.marker("warning_subscribe"),
             "REQ-21: potrzeba ≥10 s po początkowej wartości subskrypcji")
    warnings = [w for w in capture.warnings if args.start_ns <= w.ns < args.end_ns]
    earlier = [w for w in capture.warnings if w.ns < args.start_ns]
    evidence(earlier, "REQ-21: brak powiadomienia kontrolnego przed oknem")
    degraded = args.mode == "degraded"
    check(all(w.level == UNAVAILABLE if degraded else
              0 <= w.level < UNAVAILABLE and w.source > 0 for w in warnings),
          "REQ-21: zmiana trybu, brak czasu źródła lub niepoprawny poziom")
    times = [warning.ns for warning in warnings]
    last_start = args.end_ns - RATE_WINDOW
    # In a half-open integer-ns window the count can only decrease just
    # after a sample leaves on the left. Include both ends of the run.
    starts = [args.start_ns, last_start]
    starts.extend(ns + 1 for ns in times if ns < last_start)
    counts = [bisect_left(times, start + RATE_WINDOW) - bisect_left(times, start)
              for start in starts]
    minimum = min(counts)
    result = f"REQ-21 ({args.mode}): minimum {minimum} powiadomień na 10 s"
    check(minimum >= 190, result)
    return result


def evaluate_late(args):
    capture = Capture(args.capture)
    subscribe = capture.marker("warning_subscribe")
    evidence(args.stable_from_ns < subscribe < args.stable_until_ns <= capture.end,
             "REQ-24: subskrypcja nie mieściła się w przedziale stałego poziomu")
    check(len(capture.gets) == 1 and capture.warnings,
          "REQ-24: oczekiwano jednego Get i co najmniej jednej notyfikacji")
    expected = LEVELS[args.level]
    for name, warning in (("Get", capture.gets[0]), ("notifier", capture.warnings[0])):
        check(subscribe <= warning.ns < args.stable_until_ns and
              warning.level == expected,
              f"REQ-24 {name}: surowy poziom {warning.level} "
              f"(interpretacja odbiorcy {warning.effective_level}) "
              f"zamiast {expected} w oknie")
        if args.source_ns is not None:
            check(warning.source == args.source_ns,
                  f"REQ-24 {name}: source={warning.source}, oczekiwano {args.source_ns}")
    return f"REQ-24: Get i notifier podały {args.level} przed zmianą poziomu"


@dataclass
class Event:
    kind: str
    ns: int
    app: str
    pid: int
    value: str


EVENT_KINDS = {"signal", "start", "running", "exit", "error", "eof", "frame_sent",
               "request", "group", "observe", "degraded", "recovered"}


def lifecycle(path):
    events = [Event(r["kind"], int(r["ns"]), r["app"], int(r["pid"] or 0), r["value"])
              for r in rows(path, EVENT_FIELDS)]
    evidence(events and all(event.kind in EVENT_KINDS and event.ns > 0
                            for event in events) and
             all(a.ns <= b.ns for a, b in zip(events, events[1:])),
             "brak lub niespójny porządek zdarzeń procesu")
    return events


def select(events, kind, app=None):
    return [event for event in events
            if event.kind == kind and (app is None or event.app == app)]


class EventClock:
    def __init__(self, args):
        self.wall = args.event_clock == "wall"
        self.offset_low, self.offset_high = 0, 0
        if self.wall:
            evidence(args.clock_map is not None,
                     "porównanie z czasem ściennym wymaga --clock-map")
            records = rows(args.clock_map, CLOCK_FIELDS)
            evidence(len(records) == 1, "potrzeba jednego przedziału przesunięcia zegarów")
            self.offset_low = int(records[0]["offset_min_ns"])
            self.offset_high = int(records[0]["offset_max_ns"])
            evidence(self.offset_low <= self.offset_high, "niespójny przedział zegarów")

    def interval(self, event):
        precision = MS - 1 if self.wall else 0
        return event.ns - self.offset_high, event.ns + precision - self.offset_low


def inside(intervals, start, end, message):
    """Require an event certainly inside an inclusive window."""
    if any(start <= low <= high <= end for low, high in intervals):
        return
    evidence(not any(start <= high and low <= end for low, high in intervals),
             message + " (niepewność kolejności)")
    check(False, message)


def covers_events(capture, clock, start, end):
    inside([clock.interval(start)], capture.start, capture.end,
           "początek próby poza zapisem sondy")
    inside([clock.interval(end)], capture.start, capture.end,
           "koniec próby poza zapisem sondy")


def evaluate_eof(args):
    capture = Capture(args.capture)
    frame_sequence(capture, args.scenario)
    last = capture.frames[-1]
    events = lifecycle(args.events)
    matches = select(events, "eof", "radar_provider")
    check(len(matches) == 1, "REQ-27: brak pojedynczego Info o końcu")
    end = matches[0]
    clock = EventClock(args)
    eof = clock.interval(end)
    lower_bound = last.ns
    order_note = ""
    if eof[0] < last.ns <= eof[1] and end.pid and end.value == str(len(capture.frames)):
        # The converter preserves file order for equal timestamps. A per-PID
        # cycle record is emitted after Send; it can order EOF within that tick.
        same_tick = [event for event in events if event.app == end.app
                     and event.pid == end.pid and event.ns == end.ns
                     and event.kind in ("frame_sent", "eof")]
        final_frames = [event for event in same_tick
                        if event.kind == "frame_sent" and event.value == end.value]
        if len(final_frames) == 1:
            check(same_tick.index(final_frames[0]) < same_tick.index(end),
                  "REQ-27: Info o końcu przed wpisem ostatniego Send w logu RADP")
            lower_bound = eof[0]
            order_note = "; kolejność z logu RADP"
    inside([eof], lower_bound, capture.end,
           "REQ-27: Info o końcu poza zakresem od ostatniego wysłania")
    availability = capture.marks.get("object_available", [])
    check(availability, "REQ-27: brak oferty ObjectList przy zamknięciu odbiorcy")
    inside([eof], lower_bound, max(availability),
           "REQ-27: sprawdzenie usługi nastąpiło przed Info o końcu")
    # Captures from before F3-09 took object_available from FindService, which
    # also reports ObjectList when only DriverWarning is offered.
    check(not any(ns > last.received
                  for ns in capture.marks.get("object_unsubscribed", [])),
          "REQ-27: oferta ObjectList wycofana po ostatniej liście")
    warnings_after_eof = [warning for warning in capture.warnings
                          if warning.ns > last.received]
    first_degraded = next((index for index, warning in enumerate(warnings_after_eof)
                           if warning.level == UNAVAILABLE and warning.source == last.ns),
                          None)
    check(first_degraded is not None,
          "REQ-27: brak kUnavailable po ostatniej przyjętej liście")
    check(all(warning.level == UNAVAILABLE and warning.source == last.ns
              for warning in warnings_after_eof[first_degraded:]),
          "REQ-27: poziom lub źródło zmieniły się bez kolejnej listy")
    return f"REQ-27: dokładnie {len(capture.frames)} list, koniec, oferta i degradacja{order_note}"


def check_error_exits(events, line):
    starts = select(events, "start", "radar_provider")
    errors = select(events, "error", "radar_provider")
    exits = select(events, "exit", "radar_provider")
    running = select(events, "running", "radar_provider")
    check(starts and not running and len(starts) == len(exits) == len(errors),
          "REQ-13/27/28: każda próba ma zakończyć się jednym Error i wyjściem "
          "przed kRunning")
    for start, error, exit_ in zip(starts, errors, exits):
        check(start.pid == error.pid == exit_.pid > 0 and
              start.ns <= error.ns <= exit_.ns and exit_.value == "1",
              f"REQ-27: błędna sekwencja Error/EXIT_FAILURE dla PID {start.pid}")
        if line is not None:
            check(error.value == str(line),
                  f"REQ-27: Error podaje wiersz {error.value} zamiast {line}")
    return starts, exits


def evaluate_invalid(args):
    capture = Capture(args.capture)
    events = lifecycle(args.events)
    starts, exits = check_error_exits(events, args.line)
    clock = EventClock(args)
    covers_events(capture, clock, starts[0], exits[-1])
    check(not capture.frames, "REQ-13/27: Provider opublikował listę ze złego pliku")
    if args.retry:
        request = select(events, "request")
        evidence(request and request[0].value == "Off" and
                 request[0].ns - starts[0].ns >= 15 * SECOND,
                 "REQ-28.5: brak pętli ≥15 s przed żądaniem Off")
        observations = select(events, "observe")
        evidence(observations, "REQ-28.5: brak końcowej obserwacji")
        covers_events(capture, clock, starts[0], observations[-1])
        if len(request) == 2:
            check(any(request[0].ns <= start.ns < request[1].ns for start in starts),
                  "REQ-28.5: brak ponownego startu między żądaniami Off")
        check(len(starts) > 1, "REQ-28.5: brak ponawiania uruchomienia")
        for a, b, exit_ in zip(starts, starts[1:], exits):
            check(b.ns - a.ns >= RESTART_DELAY and
                  0 <= b.ns - exit_.ns <= RESTART_LIMIT,
                  f"REQ-28.5: PID {b.pid}, odstęp od poprzedniego startu "
                  f"{(b.ns - a.ns) / MS:g} ms, od końca "
                  f"{(b.ns - exit_.ns) / MS:g} ms")
        stop_group(events, "Off")
    return f"REQ-13/27: 0 list, Error i EXIT_FAILURE dla {len(starts)} prób"


def verify_restarts(events, signals, limit=RESTART_LIMIT):
    delays = []
    restarts = []
    for signal in signals:
        exits = [event for event in select(events, "exit", signal.app)
                 if event.pid == signal.pid and event.ns >= signal.ns]
        check(exits, f"REQ-28: brak końca PID {signal.pid}")
        started = [event for event in select(events, "start", signal.app)
                   if event.ns >= exits[0].ns]
        check(started and started[0].pid != signal.pid and started[0].pid > 0,
              f"REQ-28: brak nowego procesu {signal.app} po PID {signal.pid}")
        running = [event for event in select(events, "running", signal.app)
                   if event.pid == started[0].pid and event.ns >= started[0].ns]
        check(running, f"REQ-28: brak kRunning po sygnale dla PID {signal.pid}")
        delay = running[0].ns - signal.ns
        if limit is not None:
            check(delay <= limit,
                  f"REQ-28: PID {signal.pid} wrócił po {delay / MS:g} ms (>2000 ms)")
        delays.append(delay)
        restarts.append(running[0])
    return delays, restarts


def evaluate_restart(args):
    events = lifecycle(args.events)
    observations = select(events, "observe")
    if observations:
        evidence(len(observations) == 1, "REQ-28: niejednoznaczny koniec obserwacji")
        events = [event for event in events if event.ns < observations[0].ns]
    signals = select(events, "signal")
    case = args.case
    want_count = {"single": 1, "same": 5, "alternating": 5, "both": 2,
                  "overlap": 2, "solo": 1}[case]
    evidence(len(signals) == want_count and
             all(event.app in APPS and event.pid > 0 for event in signals),
             f"REQ-28 {case}: potrzeba {want_count} poprawnych zapisów sygnału")
    first = signals[0]
    group_after = select(events, "group")
    prior_states = [event for event in group_after if event.ns < first.ns]
    state = {"radar_provider": "ProviderOnly", "fcw_consumer": "ConsumerOnly"}
    evidence(prior_states and
             prior_states[-1].value == (state[first.app] if case == "solo" else "Running"),
             f"REQ-28 {case}: brak wymaganego stanu początkowego")
    initial = {event.app for event in select(events, "running")
               if event.ns < first.ns}
    evidence(initial == ({first.app} if case == "solo" else APPS),
             "REQ-28: brak potwierdzenia konfiguracji procesów przed awarią")
    for signal in signals:
        running = [event for event in select(events, "running", signal.app)
                   if event.ns < signal.ns]
        evidence(running and running[-1].pid == signal.pid,
                 f"REQ-28: sygnał nie dotyczy bieżącego PID {signal.app}")
    if args.app:
        evidence(first.app == args.app, f"oczekiwano awarii {args.app}")
    if args.signal:
        evidence(all(item.value == args.signal for item in signals),
                 f"oczekiwano {args.signal}")
    check(not select(events, "request"),
          "REQ-28: wznowienie nie może korzystać z żądania operatora")
    delays, restarts = verify_restarts(events, signals,
                                       limit=None if case == "solo" else RESTART_LIMIT)
    if case in ("same", "alternating"):
        for earlier, later, running in zip(signals, signals[1:], restarts):
            evidence(later.ns > running.ns and
                     (earlier.app == later.app) == (case == "same"),
                     f"REQ-28: nieprawidłowa sekwencja dla {case}")
    if case in ("both", "overlap"):
        evidence({event.app for event in signals} == APPS,
                 "REQ-28.4: brakuje sygnału dla drugiej aplikacji")
        first_exit = next(event for event in select(events, "exit", first.app)
                          if event.pid == first.pid and event.ns >= first.ns)
        second = signals[1]
        if case == "overlap":
            evidence(first_exit.ns < second.ns < restarts[0].ns,
                     "REQ-28.4: drugi sygnał poza fazą wznowienia pierwszej")
        else:
            evidence(second.ns <= first_exit.ns,
                     "REQ-28.4: obu sygnałów nie wysłano w jednej fazie awarii")
    if case == "solo":
        partner = (APPS - {first.app}).pop()
        check(any(event.ns >= first.ns for event in select(events, "running", partner))
              and any(event.value == "Running" and event.ns >= first.ns
                      for event in group_after),
              "REQ-28: po awarii w trybie pojedynczym nie wróciła para w Running")
    # Include failures between the initial state and the first injected fault.
    initial_state_ns = prior_states[-1].ns
    for event in events:
        if event.kind == "exit" and event.ns >= initial_state_ns and event.app in APPS:
            check(any(signal.app == event.app and signal.pid == event.pid and
                      signal.ns <= event.ns for signal in signals),
                  f"REQ-28: nieplanowany koniec procesu {event.app}/{event.pid}")
        if (event.kind == "start" and event.ns >= first.ns and event.app in APPS
                and case != "solo"):
            check(any(event.app == running.app and event.pid == running.pid
                      for running in restarts),
                  f"REQ-28: dodatkowy start {event.app}/{event.pid}")
    return (f"REQ-28: {len(delays)} wznowień, "
            f"{min(delays) / MS:g}–{max(delays) / MS:g} ms od sygnału do kRunning")


def stop_group(events, target):
    stopped = {
        "Off": APPS,
        "ProviderOnly": {"fcw_consumer"},
        "ConsumerOnly": {"radar_provider"},
    }[target]
    requests = select(events, "request")
    evidence(1 <= len(requests) <= 2 and
             all(event.value == target for event in requests),
             f"REQ-28: potrzeba jednego lub dwóch żądań {target}")
    states = select(events, "group")
    final = next((event for event in states
                  if event.ns >= requests[-1].ns and event.value == target), None)
    check(final is not None, f"REQ-28: nie osiągnięto {target}")
    exits = [event for event in select(events, "exit")
             if requests[-1].ns <= event.ns and event.app in stopped]
    settled = max([final.ns] + [event.ns for event in exits])
    evidence(any(event.ns >= settled + STOP_WINDOW
                 for event in select(events, "observe")),
             "REQ-28: potrzeba 5 s obserwacji po skutecznym zatrzymaniu")
    check(not any(event.ns >= final.ns and event.app in stopped
                  for event in select(events, "start")),
          "REQ-28: ponowny start po skutecznym poleceniu zatrzymania")
    return exits


def evaluate_stop(args):
    events = lifecycle(args.events)
    requests = select(events, "request")
    evidence(requests, "REQ-28: brak znacznika żądania stop")
    signals = select(events, "signal")
    if args.mode == "during":
        evidence(signals, "REQ-28.7: brak znacznika sygnału")
        signal = signals[-1]
        exits = [event for event in select(events, "exit", signal.app)
                 if event.pid == signal.pid and event.ns >= signal.ns]
        evidence(exits and 0 <= requests[0].ns - exits[0].ns <= RESTART_DELAY,
                 "REQ-28.7: pierwsze żądanie poza pierwszą sekundą po końcu")
        if len(requests) == 2:
            check(any(requests[0].ns <= event.ns < requests[1].ns and
                      event.value == "Running" for event in select(events, "group"))
                  and any(requests[0].ns <= event.ns < requests[1].ns and
                          event.pid != signal.pid
                          for event in select(events, "running", signal.app)),
                  "REQ-28.7: powtórzenie nie nastąpiło po wznowieniu")
    else:
        if signals:
            last = signals[-1]
            exits = [event for event in select(events, "exit", last.app)
                     if event.pid == last.pid and event.ns >= last.ns]
            evidence(exits and requests[0].ns - exits[0].ns > RESTART_DELAY,
                     "REQ-28.6: stop wykonano w oknie wznowienia")
        evidence(len(requests) == 1, "REQ-28.6: oczekiwano jednego żądania")
    exits = stop_group(events, args.target)
    if args.mode == "after":
        expected = {"Off": APPS, "ProviderOnly": {"fcw_consumer"},
                    "ConsumerOnly": {"radar_provider"}}[args.target]
        check(len(exits) == len(expected) and
              {event.app for event in exits} == expected and
              all(event.value == "0" for event in exits),
              "REQ-28.6: zatrzymywane procesy powinny zakończyć się kodem 0")
    return f"REQ-28: {args.target}, {len(requests)} żądanie(-a), 5 s bez wznowienia"


def evaluate_recovery(args):
    capture = Capture(args.capture)
    events = lifecycle(args.events)
    frames = scenario_frames(args.scenario)
    wanted = frames[0]
    expected = expected_rows(args.expected, len(frames))[0]
    evidence(expected["list"] == "ok" and expected["level"] != "any",
             "próba wymaga przyjętej pierwszej ramki i znanego poziomu")
    signal = select(events, "signal", args.app)
    evidence(len(signal) == 1, "próba wymaga jednego sygnału dla aplikacji")
    delays, running = verify_restarts(events, signal)
    clock = EventClock(args)
    covers_events(capture, clock, signal[0], running[0])
    gap_start, gap_latest = clock.interval(signal[0])
    restart, restart_latest = clock.interval(running[0])
    if args.app == "radar_provider":
        resumed = next((frame for frame in capture.frames if frame.ns >= restart), None)
        check(resumed is not None, "REQ-28.2: brak list po wznowieniu Providera")
        evidence(resumed.ns >= restart_latest,
                 "REQ-28.2: niepewna kolejność startu i pierwszej ramki")
        compare_objects(resumed.objects, wanted, "pierwsza lista po wznowieniu")
        unavailable = [(item.ns, item.ns) for item in capture.warnings
                       if item.level == UNAVAILABLE]
        inside(unavailable, gap_start, resumed.ns - 1,
               "REQ-28.2: brak notyfikacji degradacji w czasie przerwy")
        evidence(any(gap_latest <= ns < resumed.ns for ns, _ in unavailable),
                 "REQ-28.2: niepewna kolejność sygnału i notyfikacji degradacji")
        degraded = [clock.interval(event) for event in
                    select(events, "degraded", "fcw_consumer")]
        inside(degraded, gap_start, resumed.ns - 1,
               "REQ-28.2: Warn degradacji poza przerwą")
        evidence(any(gap_latest <= low <= high < resumed.ns for low, high in degraded),
                 "REQ-28.2: niepewna kolejność sygnału i Warn degradacji")
        first = first_warnings(capture.warnings).get(resumed.ns)
        updates = read_updates(args.updates)
        check_deadline(updates.get(resumed.ns), resumed.ns, "REQ-15/28.2")
        check(first is not None and first.level == LEVELS[expected["level"]],
              "REQ-28.2: brak notyfikacji powrotu po pierwszej liście")
        inside([clock.interval(event) for event in select(events, "recovered",
                                                          "fcw_consumer")],
               resumed.ns, capture.end, "REQ-28.2: brak Warn powrotu po pierwszej liście")
        return f"REQ-28.2: Provider wrócił w {delays[0] / MS:g} ms i zaczął od ramki 0"
    evidence(args.peer_capture is not None, "potrzeba zapisu dodatkowego odbiorcy")
    peer = Capture(args.peer_capture)
    evidence(any(item.ns < gap_start for item in capture.warnings),
             "potrzeba notyfikacji na tym samym proxy przed awarią Consumera")
    check(any(w.ns >= restart for w in capture.warnings),
          "REQ-28.2: istniejący proxy nie odebrał danych po wznowieniu")
    evidence(any(w.ns >= restart_latest for w in capture.warnings),
             "REQ-28.2: niepewna kolejność wznowienia i notyfikacji")
    check(len(peer.gets) == 1 and peer.gets[0].level == UNAVAILABLE and
          peer.gets[0].source == 0,
          "REQ-28.2: Get odnowionego Consumera nie zwrócił kUnavailable/0")
    inside([clock.interval(signal[0])], 0, peer.gets[0].ns,
           "REQ-28.2: odczyt GET nie nastąpił po sygnale w obserwowanej próbie")
    return "REQ-28.2: wartość początkowa nowego Consumera i odbiór przez stary proxy"


def evaluate_timeout(args):
    capture = Capture(args.capture)
    bounds = rows(args.bounds, TIMEOUT_FIELDS)
    if args.source_ns is not None:
        bounds = [row for row in bounds if int(row["source_timestamp_ns"]) == args.source_ns]
    evidence(len(bounds) == 1, "REQ-14: potrzeba jednego przejścia; użyj --source-ns")
    source, accept, before, after = (int(bounds[0][field]) for field in TIMEOUT_FIELDS)
    evidence(0 < source <= accept <= before <= after,
             "REQ-14: niespójne znaczniki czasu")
    capture.covered(source, after)
    check(any(warning.source == source and warning.level == UNAVAILABLE and
              warning.ns >= before for warning in capture.warnings),
          "REQ-14: odbiorca nie dostał kUnavailable po timeout")
    low, high = (before - accept) / MS, (after - accept) / MS
    check(low <= 200 and high >= 150,
          f"REQ-14: przedział {low:g}–{high:g} ms poza 150–200 ms")
    evidence(low >= 150 and high <= 200,
             f"REQ-14: przedział {low:g}–{high:g} ms przecina granicę")
    return f"REQ-14: przejście w degradację po {low:g}–{high:g} ms"


def parser():
    root = argparse.ArgumentParser(description=__doc__)
    cases = root.add_subparsers(dest="case_name", required=True)

    def case(name, evaluator, *inputs):
        sub = cases.add_parser(name)
        for key in inputs:
            sub.add_argument(key, type=Path)
        sub.set_defaults(evaluator=evaluator)
        return sub

    sub = case("sequence", evaluate_sequence, "capture", "scenario", "expected")
    sub.add_argument("--startup", action="store_true")
    sub.add_argument("--updates", type=Path)
    case("period", evaluate_period, "capture", "scenario")
    case("latency", evaluate_latency, "capture", "scenario", "expected", "updates")
    sub = case("rate", evaluate_rate, "capture")
    sub.add_argument("mode", choices=("normal", "degraded"))
    sub.add_argument("start_ns", type=int)
    sub.add_argument("end_ns", type=int)
    sub = case("late", evaluate_late, "capture")
    sub.add_argument("level", choices=LEVELS)
    sub.add_argument("stable_from_ns", type=int)
    sub.add_argument("stable_until_ns", type=int)
    sub.add_argument("--source-ns", type=int)
    def mixed_clock(sub):
        sub.add_argument("--event-clock", choices=("wall", "steady"), default="wall")
        sub.add_argument("--clock-map", type=Path)

    mixed_clock(case("eof", evaluate_eof, "capture", "scenario", "events"))
    sub = case("invalid", evaluate_invalid, "capture", "events")
    sub.add_argument("--line", type=int)
    sub.add_argument("--retry", action="store_true")
    mixed_clock(sub)
    sub = case("restart", evaluate_restart, "events")
    sub.add_argument("case", choices=("single", "same", "alternating", "both",
                                      "overlap", "solo"))
    sub.add_argument("--app", choices=sorted(APPS))
    sub.add_argument("--signal", choices=("SIGKILL", "SIGSEGV", "SIGABRT", "SIGTERM"))
    sub = case("stop", evaluate_stop, "events")
    sub.add_argument("mode", choices=("after", "during"))
    sub.add_argument("target", choices=("Off", "ProviderOnly", "ConsumerOnly"))
    sub = case("recovery", evaluate_recovery, "capture", "scenario", "expected", "events")
    sub.add_argument("app", choices=sorted(APPS))
    sub.add_argument("--peer-capture", type=Path)
    mixed_clock(sub)
    sub.add_argument("--updates", type=Path)
    sub = case("timeout", evaluate_timeout, "capture", "bounds")
    sub.add_argument("--source-ns", type=int)
    return root


def main():
    args = parser().parse_args()
    try:
        result = args.evaluator(args)
    except Failed as error:
        print(f"FAIL: {error}")
        return 1
    except (Incomplete, OSError, ValueError, csv.Error, KeyError) as error:
        print(f"INCONCLUSIVE: {error}")
        return 2
    print(f"PASS: {result}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
