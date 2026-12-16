#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina

"""Konwersja logów Machine1 i dziennika operatora na dane do evaluate.py."""
import argparse
import calendar
import csv
from datetime import datetime
from pathlib import Path
import re
import sys

from evaluate import (CLOCK_FIELDS, EVENT_FIELDS, MS, SECOND, TIMEOUT_FIELDS,
                      TRACE_FIELDS, Incomplete, evidence, rows)

HEADER = re.compile(
    r"(?P<wall>\d{4}/\d\d/\d\d \d\d:\d\d:\d\d\.\d{3})\s+\d+\s+"
    r"(?P<app>\S+)\s+\S+\s+(?P<level>\w+)\s+\[")
PUBLICATION = re.compile(
    r"Publikacja:\s+przyczyna=\s*(lista|odrzucona|timeout|okresowa)\s+"
    r"lista_ns=\s*(\d+)\s+source_ns=\s*(\d+)\s+przyjeto_ns=\s*(\d+)\s+"
    r"przed_ns=\s*(\d+)\s+po_ns=\s*(\d+)\s+poziom=\s*([0-3])\s+"
    r"wynik=\s*(ok|blad)")
PROCESS = r"(radar_provider|fcw_consumer)_process\s+\{\s*(\d+)\s*\}"
START = re.compile(r"Process\s+" + PROCESS + r"\s+Enter Starting State\.")
RUNNING = re.compile(PROCESS + r"\s+Report Running")
EXIT = re.compile(PROCESS + r"\s+Terminated (with exit code|by signal)\s+\{\s*(\d+)\s*\}\.")
GROUP = re.compile(r"FunctionGroup\s+\{\s*/FunctionGroups/Fcw/FunctionGroupsSet/"
                   r"FcwGroup\s*\}\s+(?:change to|fell into)\s+(\w+)\s+state")
SCENARIO_ERROR = re.compile(r"Blad scenariusza:.*\bwiersz:\s*(\d+)\b.*")
SENT_FRAME = re.compile(r"Cykl, ramka:\s*(\d+)\s+obiektow:\s*\d+")
SCENARIO_END = re.compile(r"Koniec scenariusza, ramek:\s*(\d+)")
LEVELS = {"RADP": "radar_provider", "FCWC": "fcw_consumer"}
SIGNALS = {"6": "SIGABRT", "9": "SIGKILL", "11": "SIGSEGV", "15": "SIGTERM"}


def wall_ns(value, utc_offset):
    whole, milliseconds = value.split(".")
    stamp = datetime.strptime(whole + utc_offset, "%Y/%m/%d %H:%M:%S%z")
    return calendar.timegm(stamp.utctimetuple()) * SECOND + int(milliseconds) * MS


def log_records(path):
    with path.open(encoding="utf-8") as stream:
        for number, line in enumerate(stream, 1):
            # Two processes can have their complete entries joined on one line.
            matches = list(HEADER.finditer(line))
            for index, match in enumerate(matches):
                end = matches[index + 1].start() if index + 1 < len(matches) else len(line)
                body = line[match.end():end].strip().rstrip("]").rstrip()
                yield number, match["wall"], match["app"], match["level"], body


def emd_event(body, ns):
    for kind, pattern in (("start", START), ("running", RUNNING), ("exit", EXIT)):
        match = pattern.fullmatch(body)
        if match:
            app, pid, *status = match.groups()
            value = ""
            if status:
                reason, code = status
                value = code if reason == "with exit code" else SIGNALS.get(code, "signal " + code)
            if int(pid):
                return kind, ns, app, int(pid), value
    group = GROUP.fullmatch(body)
    if group:
        return "group", ns, "", "", group[1]
    return None


def app_event(origin, level, body, ns, active):
    app = LEVELS[origin]
    pid = active.get(app, 0)
    if origin == "RADP" and level == "Info" and body.startswith("Koniec scenariusza,"):
        end = SCENARIO_END.fullmatch(body)
        return "eof", ns, app, pid or "", end[1] if end else ""
    if origin == "RADP" and level == "Debug" and pid:
        sent = SENT_FRAME.fullmatch(body)
        if sent:
            return "frame_sent", ns, app, pid, sent[1]
    if origin == "RADP" and level == "Error":
        error = SCENARIO_ERROR.fullmatch(body)
        if error:
            evidence(pid, "Error scenariusza bez wcześniejszego startu z PID w EMD")
            return "error", ns, app, pid, error[1]
    if origin == "FCWC" and level == "Warn":
        if body.startswith("Wejscie w degradacje,"):
            return "degraded", ns, app, pid or "", ""
        if body == "Koniec degradacji":
            return "recovered", ns, app, pid or "", ""
    return None


def extract(path, utc_offset):
    active, publications, events = {}, [], []
    for line, wall, origin, level, body in log_records(path):
        if origin != "EMD" and origin not in LEVELS:
            continue
        ns = wall_ns(wall, utc_offset)
        if origin == "FCWC" and level == "Debug" and body.startswith("Publikacja:"):
            match = PUBLICATION.fullmatch(body)
            evidence(match, f"niepełny wpis Publikacja w {path}:{line}")
            cause, input_ns, source, accept, before, after, warning, result = match.groups()
            input_ns, source, accept, before, after, warning = map(
                int, (input_ns, source, accept, before, after, warning))
            evidence(0 <= source <= before <= after and 0 <= accept <= before
                     and 0 <= input_ns <= before,
                     f"niespójne znaczniki Publikacja w {path}:{line}")
            publications.append((ns, (source, before, after, warning, cause,
                                      input_ns, accept, result)))
        if origin == "EMD":
            event = emd_event(body, ns)
        else:
            event = app_event(origin, level, body, ns, active)
        if event:
            kind, _, app, pid, _ = event
            if kind in ("start", "running"):
                active[app] = pid
            elif kind == "exit" and active.get(app) == pid:
                active.pop(app)
            events.append(event)
    return publications, events


def clock_bounds(publications, max_lag_ns):
    evidence(max_lag_ns >= 0, "maksymalne opóźnienie zapisu musi być nieujemne")
    evidence(publications, "brak par czasowych z wpisów Publikacja")
    offsets = [wall - update[2] for wall, update in publications]
    low = max(offsets) - max_lag_ns
    high = min(offsets) + MS - 1
    evidence(low <= high,
             "niezgodne zegary lub podane ograniczenie opóźnienia jest za małe")
    return low, high


def write_csv(directory, name, fields, records):
    with (directory / name).open("w", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(fields)
        writer.writerows(records)


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("log", type=Path)
    cli.add_argument("output_dir", type=Path, help="istniejący katalog danego przebiegu")
    cli.add_argument("--utc-offset", required=True, help="offset ściennego zegara logu, np. +0000")
    cli.add_argument("--operator-events", type=Path)
    cli.add_argument("--max-log-lag-ns", type=int, help="zweryfikowana granica na Machine1")
    args = cli.parse_args(argv)
    try:
        evidence(re.fullmatch(r"[+-]\d{4}", args.utc_offset), "zły offset strefy")
        publications, events = extract(args.log, args.utc_offset)
        if args.operator_events:
            for row in rows(args.operator_events, EVENT_FIELDS):
                evidence(row["kind"] in ("request", "signal", "observe"),
                         "dziennik operatora przyjmuje request, signal i observe")
                ns = int(row["ns"])
                evidence(ns > 0, "czas zdarzenia operatora musi być dodatni")
                events.append((row["kind"], ns, row["app"], row["pid"], row["value"]))
        bounds = clock_bounds(publications, args.max_log_lag_ns) if (
            args.max_log_lag_ns is not None) else None
        updates = [record for _, record in publications]
        timeouts = [(source, accept, before, after)
                    for source, before, after, level, cause, _, accept, result in updates
                    if cause == "timeout" and result == "ok" and level == 3 and source and accept]
        write_csv(args.output_dir, "updates.csv", TRACE_FIELDS, updates)
        write_csv(args.output_dir, "timeout.csv", TIMEOUT_FIELDS, timeouts)
        write_csv(args.output_dir, "events.csv", EVENT_FIELDS,
                  sorted(events, key=lambda event: event[1]))
        write_csv(args.output_dir, "clock.csv", CLOCK_FIELDS, [bounds] if bounds else [])
    except (Incomplete, OSError, ValueError, csv.Error) as error:
        print(f"INCONCLUSIVE: {error}", file=sys.stderr)
        return 2
    print(f"Update: {len(updates)}, timeout: {len(timeouts)}, zdarzenia: {len(events)}")
    if not publications:
        print("Brak wpisów Publikacja od Consumera (F3-03).", file=sys.stderr)
    if not args.operator_events:
        print("Brak dziennika Integratora z czasem wysłania sygnałów, żądań i obserwacji.",
              file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
