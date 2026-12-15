#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""F1-01: ocena pomiaru opoznienia SOME/IP z plikow CSV.

Wejscie: katalog z podkatalogami <wariant>_<nr>/{provider,consumer}.csv
(tworzy je scripts/f1_latency_run.sh). Kod wyjscia 0, gdy w kazdym przebiegu
doszly wszystkie probki, dokladnie raz i po kolei, a zegar jest wspolny.
"""

import argparse
import csv
import math
import pathlib
import sys

US = 1000.0
OVER_LIMIT_NS = 20_000_000  # robocze kMaxLatencyMs (DEC-12)


def read_csv(path):
    """Zwraca (pola naglowka '# k=v', wiersze jako slowniki)."""
    with open(path, encoding="utf-8") as handle:
        header = dict(
            item.split("=", 1) for item in handle.readline()[1:].split()
        )
        rows = list(csv.DictReader(handle))
    return header, rows


def percentile(ordered, percent):
    """Percentyl metoda najblizszej rangi (zawsze realna probka)."""
    rank = max(1, math.ceil(percent / 100.0 * len(ordered)))
    return ordered[rank - 1]


def row_text(label, sent, values):
    """Jeden wiersz tabeli; values w ns."""
    if not values:
        return f"{label:<30}{sent:>6}{0:>6}   brak probek"
    ordered = sorted(values)
    cells = [
        ordered[0],
        percentile(ordered, 50),
        percentile(ordered, 95),
        percentile(ordered, 99),
        ordered[-1],
    ]
    over = sum(value > OVER_LIMIT_NS for value in ordered)
    text = "".join(f"{cell / US:>10.0f}" for cell in cells)
    return f"{label:<30}{sent:>6}{len(values):>6}{text}{over:>8}"


def evaluate_run(run_dir, expected, pooled):
    """Ocenia jeden przebieg, dopisuje probki do pooled, zwraca bledy."""
    errors = []
    variant = run_dir.name.rsplit("_", 1)[0]
    sent_header, sent = read_csv(run_dir / "provider.csv")
    recv_header, received = read_csv(run_dir / "consumer.csv")

    if sent_header["time_ns"] != recv_header["time_ns"]:
        errors.append("procesy maja rozne przestrzenie czasu")
    for who, header in (("provider", sent_header), ("consumer", recv_header)):
        if header["steady_is_monotonic"] != "yes":
            errors.append(f"{who}: steady_clock to nie CLOCK_MONOTONIC")

    for kind in ("field", "event"):
        calls = [row for row in sent if row["kind"] == kind]
        sources = [int(row["source_ns"]) for row in calls]
        known = set(sources)
        got = [
            row
            for row in received
            if row["kind"] == kind and int(row["source_ns"]) in known
        ]
        repeats = 0
        if kind == "field":
            # Powtorzenia ostatniej wartosci (REQ-21) liczymy osobno.
            last = sources[-1] if sources else None
            tail = [row for row in got if int(row["source_ns"]) == last]
            repeats = max(0, len(tail) - 1)
            got = got[: len(got) - repeats]
        failed = sum(row["ok"] != "1" for row in calls)
        order = [int(row["source_ns"]) for row in got]
        if len(calls) != expected or failed:
            errors.append(f"{kind}: wywolan {len(calls)}, nieudanych {failed}")
        if order != sources:
            errors.append(
                f"{kind}: wyslano {len(sources)}, odebrano {len(order)}"
                f" (roznych {len(set(order))}) albo inna kolejnosc"
            )
        # total: do naszego kodu z gotowa probka. wake: do wejscia handlera
        # (wariant handler) albo do poczatku odpytania (wariant poll).
        total = [int(row["recv_ns"]) - int(row["source_ns"]) for row in got]
        if any(value <= 0 for value in total):
            errors.append(f"{kind}: opoznienie <= 0, zegary sie nie zgadzaja")
        call = [int(row["call_done_ns"]) - int(row["source_ns"])
                for row in calls]
        print(row_text(f"{run_dir.name} {kind}", len(calls), total))
        bucket = pooled.setdefault((variant, kind), {"total": [], "call": []})
        bucket["total"] += total
        bucket["call"] += call
        if variant == "handler":
            bucket.setdefault("wake", []).extend(
                int(row["wake_ns"]) - int(row["source_ns"]) for row in got
            )
        if kind == "field":
            asked = sum(row["kind"] == "repeat" and row["ok"] == "1"
                        for row in sent)
            pooled.setdefault("repeats", []).append(
                (run_dir.name, asked, repeats)
            )
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=pathlib.Path)
    parser.add_argument("--expected", type=int, default=1000,
                        help="probek kazdego rodzaju w przebiegu")
    parser.add_argument("--runs", type=int, required=True,
                        help="oczekiwana liczba przebiegow")
    args = parser.parse_args()

    run_dirs = sorted(path for path in args.directory.iterdir()
                      if path.is_dir())
    head = f"{'przebieg':<30}{'wysl':>6}{'odebr':>6}" + "".join(
        f"{name:>10}" for name in ("min", "mediana", "p95", "p99", "max")
    ) + f"{'>20 ms':>8}"
    print("Opoznienie od Update()/Send() do probki w kodzie odbiorcy [us]")
    print(head)

    pooled = {}
    failed = len(run_dirs) != args.runs
    if failed:
        print(f"BLAD: przebiegow {len(run_dirs)}, oczekiwano {args.runs}")
    for run_dir in run_dirs:
        try:
            errors = evaluate_run(run_dir, args.expected, pooled)
        except (OSError, KeyError, ValueError) as error:
            errors = [f"nie mozna odczytac CSV: {error!r}"]
        for error in errors:
            print(f"  BLAD {run_dir.name}: {error}")
        failed = failed or bool(errors)

    repeats = pooled.pop("repeats", [])
    print("\nRazem ze wszystkich przebiegow [us]")
    print(head)
    names = {
        "total": "",
        "wake": " do handlera",
        "call": " samo wywolanie",
    }
    for (variant, kind), series in sorted(pooled.items()):
        for name, values in series.items():
            print(row_text(f"{variant} {kind}{names[name]}", len(values),
                           values))

    print("\nUpdate() fieldu z niezmieniona wartoscia (REQ-21)")
    for name, asked, got in repeats:
        print(f"  {name}: wywolan {asked}, notyfikacji odebranych {got}")

    print(f"\nWYNIK: {'FAIL' if failed else 'PASS'}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
