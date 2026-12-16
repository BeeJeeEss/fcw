#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""Sprawdza format scenariuszy, wyniki FCW i oznaczone trajektorie."""

import argparse
import csv
from itertools import pairwise
import math
from pathlib import Path
import sys

from expected_results import (
    COLLISION_S,
    COLUMNS as EXPECTED_COLUMNS,
    HYSTERESIS_S,
    MAX_RANGE_M,
    MAX_REL_SPEED_MPS,
    MIN_CLOSING_MPS,
    PRELIMINARY_S,
    expected_results,
    time_to_collision,
    valid_object,
)
from generate_scenarios import DEFAULT_OUTPUT
from scenario_format import CYCLE_MS, Frame, ScenarioError, read_scenario

_TTC_THRESHOLDS_S = (
    COLLISION_S, PRELIMINARY_S, COLLISION_S + HYSTERESIS_S,
    PRELIMINARY_S + HYSTERESIS_S,
)
# Tylko te ramki mają celowo trafić dokładnie w progi TTC.
_TTC_BOUNDARY_MS = {
    "contract_example": {0},
    "ccrs": {0, 500, 1000},
    "ccrm": {0, 500, 1000},
    "hysteresis": {50, 150, 250, 350},
    "multi_object": {0, 50, 100},
    "noise": {0},
}
_SYNTHETIC_PHYSICS = {"ccrs", "ccrm", "ccrb", "cut_in"}
_NATURAL_PHYSICS = {"open_acc_normal", "open_acc_low_ttc", "open_acc_range", "open_acc_braking"}


def _validate_metadata(name: str, headers: dict[str, str]) -> None:
    source = headers["source"].casefold()
    derived = (
        name in _NATURAL_PHYSICS or "open acc" in source or "openacc" in source
        or "10.2905/jrc.kmh3d00" in source or "euro ncap" in source
        or not source.startswith("synthetic")
        or "license" in headers or "transform" in headers
    )
    if derived:
        if not {"license", "transform"} <= headers.keys():
            raise ValueError("Dane pochodne wymagają source, license i transform.")
        if not any(url.startswith("https://") or url.startswith("http://")
                   for url in headers["license"].split()):
            raise ValueError("Pole license musi zawierać adres licencji.")
    if name in _NATURAL_PHYSICS:
        if not ("10.2905/jrc.kmh3d00" in source and "cc by 4.0" in headers["license"].casefold()):
            raise ValueError("Scenariusz Open ACC wymaga DOI JRC i licencji CC BY 4.0.")


def _check_boundaries(name: str, frames: list[Frame]) -> None:
    for index, frame in enumerate(frames):
        time_ms = index * CYCLE_MS
        for obj in frame:
            float_boundaries = (
                ("zasięg", obj.distance_m, MAX_RANGE_M,
                 name == "range_200" and time_ms == 100),
                ("odległość zerowa", obj.distance_m, 0.0,
                 name == "zero_distance"),
                ("moduł prędkości", abs(obj.rel_speed_mps), MAX_REL_SPEED_MPS,
                 name == "invalid_objects"),
                ("minimalne zbliżanie", obj.rel_speed_mps, -MIN_CLOSING_MPS,
                 name == "closing_speed" and time_ms == 150),
            )
            for field, value, boundary, intentional in float_boundaries:
                if abs(value - boundary) <= 1e-9 and not (intentional and value == boundary):
                    # Subnormalna i DBL_MIN są świadomymi wektorami próby transportu.
                    if name == "invalid_objects" and obj.id in (16, 18) and field == "odległość zerowa":
                        continue
                    raise ValueError(f"{time_ms} ms, id {obj.id}: nieplanowana granica {field} ({value!r})")
            if not valid_object(obj) or obj.distance_m > MAX_RANGE_M:
                continue
            ttc_s = time_to_collision(obj)
            if ttc_s is None:
                continue
            for boundary in _TTC_THRESHOLDS_S:
                if abs(ttc_s - boundary) <= max(1.0, boundary) * 1e-9:
                    if ttc_s == boundary and time_ms in _TTC_BOUNDARY_MS.get(name, set()):
                        continue
                    raise ValueError(
                        f"{time_ms} ms, id {obj.id}: TTC {ttc_s!r} zbyt blisko {boundary} s"
                    )


def _check_kinematics(name: str, frames: list[Frame]) -> None:
    if name not in _SYNTHETIC_PHYSICS | _NATURAL_PHYSICS:
        return
    natural = name in _NATURAL_PHYSICS
    step_s = CYCLE_MS / 1000.0
    # GNSS raportuje odstęp i prędkość niezależnie. Dopuszczamy do 0,15 m
    # różnicy na cykl pomiędzy mierzonym odstępem a całką z prędkości.
    max_gap_error_m = 0.15 if natural else 0.001
    max_rel_acceleration = 15.0 if natural else 8.0
    for index, frame in enumerate(frames):
        object_count = 0 if name == "cut_in" and index < 20 else 1
        if len(frame) != object_count or any(not valid_object(obj) for obj in frame):
            raise ValueError(f"{index * CYCLE_MS} ms: niepoprawna ramka trajektorii")
    for index, (old, new) in enumerate(pairwise(frames), start=1):
        if not old or not new:
            continue
        left, right = old[0], new[0]
        if left.id != right.id:
            raise ValueError(f"{index * CYCLE_MS} ms: nieciągłe id trajektorii")
        delta_gap = right.distance_m - left.distance_m
        predicted_delta = (left.rel_speed_mps + right.rel_speed_mps) * step_s / 2.0
        acceleration = abs(right.rel_speed_mps - left.rel_speed_mps) / step_s
        if abs(delta_gap - predicted_delta) > max_gap_error_m or acceleration > max_rel_acceleration:
            raise ValueError(f"{index * CYCLE_MS} ms: odstęp i prędkość nie opisują spójnego ruchu")


def _check_expected(path: Path, frames: list[Frame]) -> None:
    expected_path = path.with_suffix(".expected.csv")
    data = expected_path.read_bytes()
    if not data.endswith(b"\n") or b"\r" in data:
        raise ValueError(f"{expected_path.name}: wymagane zakończenia LF")
    rows = data.decode("utf-8").split("\n")[:-1]
    if rows[0] != EXPECTED_COLUMNS or len(rows) - 1 != len(frames):
        raise ValueError(f"{expected_path.name}: niezgodny nagłówek lub liczba ramek")
    for index, (row, result) in enumerate(zip(rows[1:], expected_results(frames))):
        time_ms = index * CYCLE_MS
        fields = row.split(",")
        reference = result.row(time_ms).split(",")
        if len(fields) != 5 or fields[:4] != reference[:4]:
            raise ValueError(f"{expected_path.name}: niezgodny wynik w {time_ms} ms")
        if result.ttc_s is None:
            match = fields[4] == reference[4]
        else:
            match = math.isclose(float(fields[4]), result.ttc_s, rel_tol=1e-9)
        if not match:
            raise ValueError(f"{expected_path.name}: niezgodny TTC w {time_ms} ms")


def validate_scenario(path: Path) -> None:
    """Sprawdza jeden scenariusz i jego wyniki."""
    headers, frames = read_scenario(path)
    _validate_metadata(path.stem, headers)
    _check_boundaries(path.stem, frames)
    _check_kinematics(path.stem, frames)
    _check_expected(path, frames)


def _check_invalid_index(root: Path) -> int:
    with (root / "index.csv").open(encoding="utf-8", newline="") as stream:
        index = csv.DictReader(stream)
        if index.fieldnames != ["file", "code", "line"]:
            raise ValueError("invalid/index.csv: niezgodne kolumny")
        cases = list(index)
    expected_files = {case["file"] for case in cases}
    files = {path.name for path in root.glob("*.csv")} - {"index.csv"}
    if files != expected_files or len(cases) != len(expected_files):
        raise ValueError("invalid/index.csv: niezgodna lista plików lub powtórzenie")
    for case in cases:
        path = root / case["file"]
        try:
            read_scenario(path)
        except ScenarioError as error:
            if (error.code, error.line) != (case["code"], int(case["line"])):
                raise ValueError(f"{path.name}: {error}, oczekiwano {case['code']}, "
                                 f"wiersz {case['line']}") from error
        else:
            raise ValueError(f"{path.name}: niezgodny plik został przyjęty")
    return len(cases)


def main() -> int:
    """Waliduje plik lub katalog. Błąd daje niezerowy kod wyjścia."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("path", nargs="?", type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()
    try:
        if args.path.is_dir():
            paths = [path for path in sorted(args.path.glob("*.csv"))
                     if not path.name.endswith(".expected.csv")]
            if not paths:
                raise ValueError("Brak scenariuszy CSV w katalogu.")
            expected = {p.with_suffix(".expected.csv") for p in paths}
            if set(args.path.glob("*.expected.csv")) != expected:
                raise ValueError("Niekompletny zestaw par scenariusz i expected.")
            for path in paths:
                try:
                    validate_scenario(path)
                except ValueError as error:
                    raise ValueError(f"{path.name}: {error}") from error
            invalid = args.path / "invalid"
            checked = _check_invalid_index(invalid) if invalid.exists() else 0
            print(f"Poprawnych: {len(paths)}. Odrzuconych zgodnie z indeksem: {checked}.")
        else:
            validate_scenario(args.path)
            print(f"Poprawny: {args.path}")
    except (OSError, ValueError) as error:
        print(f"{args.path}: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
