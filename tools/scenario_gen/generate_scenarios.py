#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""Odtwarza scenariusze i wyniki referencyjne FCW z kontraktu v1.0."""

import argparse
import csv
from dataclasses import dataclass
from itertools import islice, pairwise
import math
from pathlib import Path
import random
from zipfile import ZipFile

from expected_results import render_expected
from scenario_format import COLUMNS, CYCLE_MS, Frame, Object, render_scenario

REPO = Path(__file__).resolve().parents[2]
DEFAULT_OUTPUT = REPO / "data" / "scenarios"
DEFAULT_OPEN_ACC = REPO.parent / "fcw_data" / "open_acc"
DEFAULT_SEED = 20261216
NCAP = "Euro NCAP AEB Car-to-Car Test Protocol v4.3.1"
NCAP_URL = (
    "https://cdn.euroncap.com/cars/assets/"
    "euro_ncap_aeb_c2c_test_protocol_v431_532926aad1.pdf"
)
OPEN_ACC = "European Commission, Joint Research Centre (2020), Open ACC 5.0.0, DOI 10.2905/JRC.KMH3D00"
OPEN_ACC_LICENSE = "CC BY 4.0, https://creativecommons.org/licenses/by/4.0/"


@dataclass(frozen=True)
class Case:
    """Scenariusz wraz z danymi do wygenerowania indeksu."""

    name: str
    description: str
    parameters: str
    requirements: str
    frames: list[Frame]
    metadata: dict[str, str]


@dataclass(frozen=True)
class Sample:
    """Jedna próbka wybranej pary Open ACC przed interpolacją."""

    time_s: float
    gap_m: float
    leader_mps: float
    follower_mps: float

    @property
    def relative_mps(self) -> float:
        return self.leader_mps - self.follower_mps


def one(distance_m: float, speed_mps: float, quality: int = 100) -> Frame:
    """Pojedynczy obiekt o ID 1."""
    return (Object(1, distance_m, speed_mps, quality),)


def _ncap_case(
    name: str, description: str, params: str, requirements: str, frames: list[Frame],
) -> Case:
    return Case(name, description, params, requirements, frames, {
        "source": f"synthetic, parametry z {NCAP}, §4.1 i §8.2.2, {NCAP_URL}",
        "license": f"© Euro NCAP 2024 (protokół referencyjny), {NCAP_URL}",
        "transform": f"własna trajektoria podłużna 50 ms z kinematyki, {params}",
    })


def _rear_cases() -> list[Case]:
    cases = []
    for name, description, ego_kmh, target_kmh in (
        ("ccrs", "Dojazd do stojącego pojazdu", 60, 0),
        ("ccrm", "Dojazd do jadącego pojazdu", 65, 20),
    ):
        closing_mps = (ego_kmh - target_kmh) / 3.6
        frames = [one((4.0 - k / 20) * closing_mps, -closing_mps) for k in range(80)]
        params = f"ego {ego_kmh} km/h, cel {target_kmh} km/h, początkowy TTC 4 s"
        cases.append(_ncap_case(name, description, params, "01, 05, 27", frames))

    frames = []
    for k in range(100):
        elapsed_s = max(0.0, k / 20 - 1.0)
        # Narastanie opóźnienia do 6 m/s² przez 0,5 s (parametr własny).
        ramp_s = min(elapsed_s, 0.5)
        steady_s = elapsed_s - ramp_s
        speed_loss = 6.0 * ramp_s**2 + 6.0 * steady_s
        gap_loss = 2.0 * ramp_s**3 + 1.5 * steady_s + 3.0 * steady_s**2
        if gap_loss >= 12.0:
            break
        frames.append(one(12.0 - gap_loss, -speed_loss))
    params = "oba 50 km/h, 12 m, cel −6 m/s² od 1 s z własną rampą 0,5 s"
    cases.append(_ncap_case("ccrb", "Hamowanie pojazdu z przodu", params, "01, 02, 05, 27", frames))
    return cases


def _synthetic_cases(seed: int) -> list[Case]:
    source = {"source": "synthetic, test wymagań FCW v1.0"}
    rows32 = (*one(25.0, -10.0), *(Object(i, 250.0, 0.0) for i in range(2, 33)))
    invalid_frame = (Object(1, math.nan, -10.0), Object(2, 40.0, -10.0, 49))
    wire = (
        *one(34.0, -10.0), Object(2, math.nan, -10.0),
        Object(3, -1.0, -10.0), Object(4, math.inf, -10.0),
        Object(5, -math.inf, -10.0), Object(6, 25.0, math.nan),
        Object(7, 25.0, math.inf), Object(8, 25.0, -math.inf),
        Object(9, 25.0, -50.01), Object(10, 25.0, 50.01),
        Object(11, 25.0, 50.0), Object(12, 200.01, math.nan),
        Object(13, 200.01, -10.0, 49), Object(14, 200.01, -50.01),
        Object(15, 25.0, -50.0), Object(16, 5e-324, -0.0),
        Object(17, 1.7976931348623157e308, -2.0),
        Object(18, 2.2250738585072014e-308, -0.0),
    )
    rng = random.Random(seed)
    noisy = [one(44.0 + rng.uniform(-0.2, 0.2), -10.0) for _ in range(21)]
    entries = [
        ("cut_in", "Dołączenie nowego obiektu", "po 1 s, 18 m, −10 m/s",
         "01, 05, 08, 09", [() for _ in range(20)] +
         [one(18.0 - k * 0.5, -10.0) for k in range(21)]),
        ("multi_object", "Wybór celu i oba rozstrzygnięcia remisu",
         "minimum TTC, potem odległość, potem id", "01, 08, 10",
         [(Object(1, 50.0, -10.0), Object(2, 20.0, -2.0), Object(3, 30.0, -10.0)),
          (Object(1, 60.0, -20.0), Object(2, 30.0, -10.0)),
          (Object(4, 30.0, -10.0), Object(2, 30.0, -10.0)),
          (Object(1, 200.01, -25.0), Object(2, 100.0, -10.0))]),
        ("hysteresis", "Wejście, utrzymanie i zejście na obu progach",
         "TTC 5 → 4 → 4,25 → 4,5 → 4,51 → 3 → 3,4 → 3,5 → 3,6 → 4,51 s",
         "01, 04, 05, 06",
         [one(gap, -10.0) for gap in (50., 40., 42.5, 45., 45.1, 30., 34., 35., 36., 45.1)]),
        ("closing_speed", "Oddalanie, równa prędkość i minimalne zbliżanie",
         "20 m, +5 / 0 / −0,05 / −0,1 / −0,1001 m/s", "01, 02, 09",
         [one(20.0, speed) for speed in (5., 0., -0.05, -0.1, -0.1001)]),
        ("zero_distance", "Kontakt i rozchodzenie się", "0 m przy −5, 0, +5 m/s",
         "03, 05, 09, 13", [one(0.0, speed) for speed in (-5., 0., 5.)]),
        ("empty_list", "Wygaszenie ostrzeżenia po pustej liście",
         "2,5 s TTC → pusta lista", "05, 06, 09, 12, 27", [one(25.0, -10.0), (), ()]),
        ("object_limit", "Dokładnie 32 i 33 obiekty", "limit obejmuje dalekie cele",
         "08, 10, 12, 13", [rows32, (*rows32, Object(33, 250.0, 0.0)),
                             tuple(Object(i, 250.0, 0.0) for i in range(1, 34)), ()]),
        ("range_200", "Wejście w zasięg z ruchem jednostajnym i lista mieszana",
         "201 → 200 → 199 m, −10 m/s, potem 6 ramek poza zasięgiem + NaN",
         "08, 09, 10, 12",
         [one(gap, -10.0) for gap in (201., 200.5, 200., 199.5, 199.)] +
         [(Object(2, 201.0, -10.0), Object(3, math.nan, -10.0))] * 6),
        ("quality", "Granica jakości i wartość poza zakresem",
         "49, 50, 101; obok poprawnego celu i w listach jednego celu",
         "08, 10, 11, 12, 13",
         [(Object(1, 25.0, -10.0, quality), Object(2, 60.0, -10.0))
          for quality in (49, 50, 101)] +
         [one(25.0, -10.0, quality) for quality in (49, 50, 101)]),
        ("invalid_objects", "Uszkodzone pola obok poprawnych obiektów",
         "NaN, ±inf, −1 m, ±50 i ±50,01 m/s, −0,0 i skrajne double",
         "02, 08, 10, 11, 12, 13", [wire]),
        ("startup", "Stan przed pierwszą przyjętą ramką i pierwsze ostrzeżenie",
         "odrzucenie po starcie, potem TTC 3,4 → 2,9 → 3,4 s",
         "04, 05, 06, 07, 12, 15",
         [invalid_frame, one(34.0, -10.0), one(29.0, -10.0), one(34.0, -10.0)]),
        ("degradation_recovery", "Odrzucone ramki, degradacja i powrót",
         "start TTC 2,5 s, 6 odrzuceń, powrót z TTC 3,4 s",
         "04, 05, 07, 10, 11, 12, 14, 15, 27",
         [one(25.0, -10.0), *([invalid_frame] * 6), one(34.0, -10.0), ()]),
        ("noise", "Zaszumiony odstęp w paśmie histerezy",
         f"TTC start 4 s, potem 44 m ±0,2 m, −10 m/s, seed {seed}",
         "04, 05, 06", [one(40.0, -10.0), *noisy, one(46.0, -10.0)]),
    ]
    return [Case(name, desc, params, reqs, frames, source)
            for name, desc, params, reqs, frames in entries]


def _contract_example() -> Case:
    return Case(
        "contract_example", "Przykład z sekcji 1 i 6 kontraktu", "6 kolejnych ramek",
        "01, 04, 05, 08, 09, 10, 12, 13, 27",
        [one(40.0, -10.0, 90), (Object(1, 39.5, -10.0, 90), Object(2, 60.0, 2.0, 80)),
         (), (Object(1, math.nan, -10.0, 90), Object(2, 38.0, -math.inf, 90)),
         (Object(1, 25.0, -10.0, 90),), (Object(1, 250.0, -10.0, 90),)],
        {"source": "synthetic, example for model/scenario_format.md"},
    )


def _read_samples(
    root: Path, campaign: str, file: str, pair: int, start: int, count: int,
) -> list[Sample]:
    with ZipFile(root / f"open_acc_database_{campaign}.zip") as archive:
        # Pełny odczyt członu ZIP sprawdza jego CRC także dla krótkiego wycinka.
        rows = csv.reader(archive.read(file).decode("utf-8-sig").splitlines())
        header = next(row for row in rows if row and row[0] == "Time")
        indices = [header.index(col) for col in
                   ("Time", f"IVS{pair}", f"Speed{pair}", f"Speed{pair + 1}")]
        samples = [Sample(*(float(row[i]) for i in indices))
                   for row in islice(rows, start, start + count)]
    if len(samples) != count:
        raise ValueError(f"{file}: oczekiwano {count} próbek")
    for item in samples:
        values = item.time_s, item.gap_m, item.leader_mps, item.follower_mps
        if not all(map(math.isfinite, values)) or min(values[1:]) < 0:
            raise ValueError(f"{file}: niepoprawne dane przy Time={item.time_s}")
    for left, right in pairwise(samples):
        if abs(right.time_s - left.time_s - 0.1) > 1e-6:
            raise ValueError(f"{file}: przerwa przy Time={right.time_s}")
    return samples


def _open_acc_frames(samples: list[Sample]) -> list[Frame]:
    frames = []
    for left, right in pairwise(samples):
        frames.append(one(left.gap_m, left.relative_mps))
        frames.append(one(
            (left.gap_m + right.gap_m) / 2.0,
            (left.relative_mps + right.relative_mps) / 2.0,
        ))
    frames.append(one(samples[-1].gap_m, samples[-1].relative_mps))
    return frames


def _open_acc_cases(root: Path) -> list[Case]:
    entries = (
        ("open_acc_normal", "Jazda za liderem", "casale", "part6.csv", 1, 0, 600,
         "01, 02, 05, 08, 09, 27"),
        ("open_acc_low_ttc", "Mały TTC pod koniec przejazdu", "casale", "part11.csv", 1, 3061, 200,
         "01, 02, 05, 06, 08, 09, 27"),
        ("open_acc_range", "Wyjście z zasięgu 200 m i powrót", "vicolungo",
         "JRC-VC_260219_part2.csv", 4, 562, 275, "01, 02, 08, 09, 10, 12, 27"),
        ("open_acc_braking", "Hybryda z wstrzykniętym hamowaniem lidera",
         "casale", "part6.csv", 1, 0, 71, "01, 02, 05, 08, 09, 27"),
    )
    cases = []
    for name, desc, campaign, file, pair, start, count, reqs in entries:
        samples = _read_samples(root, campaign, file, pair, start, count)
        params = f"{file}, para {pair}→{pair + 1}, próbki {start}–{start + count - 1}"
        transform = (
            f"próbki {start}–{start + count - 1} od 0, "
            f"Time={samples[0].time_s:.1f}–{samples[-1].time_s:.1f} s, "
            f"IVS{pair}, Speed{pair}−Speed{pair + 1}, czas od zera; "
            "interpolacja liniowa 100→50 ms, id=1 i jakość=100 przyjęte"
        )
        if name == "open_acc_braking":
            params += ", dodatkowe −6 m/s² od 4 s do końca"
            transform += (
                "; od 4 s dodano do prędkości lidera −6τ m/s i do IVS −3τ² m "
                "dla τ w sekundach od początku hamowania, pojazd własny bez zmian"
            )
            for index in range(41, len(samples)):
                item = samples[index]
                elapsed_s = (index - 40) / 10.0
                samples[index] = Sample(
                    item.time_s, item.gap_m - 3.0 * elapsed_s**2,
                    item.leader_mps - 6.0 * elapsed_s, item.follower_mps,
                )
                if samples[index].leader_mps < 0 or samples[index].gap_m <= 0:
                    raise ValueError("Hybryda przekroczyła granicę prędkości albo odstępu.")
        cases.append(Case(name, desc, params, reqs,
                          _open_acc_frames(samples), {
                              "source": f"{OPEN_ACC}, {campaign}/{file}",
                              "license": OPEN_ACC_LICENSE, "transform": transform,
                          }))
    return cases


def _invalid_files() -> dict[str, str]:
    meta = "# fcw_scenario_version: 1\n# cycle_period_ms: 50\n"
    header = meta + "# row_count: 1\n# source: synthetic, test parsera\n"
    good = header + COLUMNS + "\n"
    valid_row = "0,1,25.0,-10.0,100\n"
    uint64_overflow = "18446744073709551616"
    cases = (
        ("invalid_text", "kInvalidText", 6, good + valid_row.rstrip("\n")),
        ("invalid_header", "kInvalidHeader", 2, (good + valid_row).replace("ms: 50", "ms: 40")),
        ("invalid_columns", "kInvalidColumns", 5, header + "time_ms,id\n" + valid_row),
        ("invalid_row", "kInvalidRow", 7, good.replace("row_count: 1", "row_count: 2") +
         valid_row + "50,1,20.0,,100\n"),
        ("invalid_number", "kInvalidNumber", 6, good + "0,1,1e999,-10.0,100\n"),
        ("invalid_frame_time", "kInvalidFrameTime", 6, good + "50,1,25.0,-10.0,100\n"),
        ("row_count_mismatch", "kRowCountMismatch", 3,
         good.replace("row_count: 1", "row_count: 2") + valid_row),
        ("no_frames", "kNoFrames", 5, good.replace("row_count: 1", "row_count: 0")),
        ("row_count_overflow", "kInvalidHeader", 3,
         good.replace("row_count: 1", f"row_count: {uint64_overflow}") + valid_row),
        ("time_ms_overflow", "kInvalidNumber", 6,
         good + f"{uint64_overflow},1,25.0,-10.0,100\n"),
        ("leading_metadata_space", "kInvalidHeader", 4,
         good.replace("# source: synthetic", "# source:  synthetic") + valid_row),
        ("embedded_bom", "kInvalidText", 4,
         good.replace("synthetic, test", "synthetic,\ufeff test") + valid_row),
    )
    files = {f"invalid/{name}.csv": content for name, _, _, content in cases}
    files["invalid/index.csv"] = "file,code,line\n" + "".join(
        f"{name}.csv,{code},{line}\n" for name, code, line, _ in cases
    )
    return files


def _readme(cases: list[Case]) -> str:
    lines = [
        "# Scenariusze testowe FCW", "",
        "Każdy scenariusz CSV ma osobny plik `*.expected.csv` z wynikami po ramkach.",
        "Niezgodne z formatem pliki i ich kody zawiera [indeks invalid](invalid/index.csv).",
        "Ten komplet pokrywa dane wejściowe błędów treści dla REQ-13 i REQ-27.", "",
        "| Scenariusz | Opis | Źródło | Parametry | Czas (s) | Wymagania |",
        "|---|---|---|---|---:|---|",
    ]
    for case in cases:
        reqs = ", ".join(f"REQ-{req}" for req in case.requirements.split(", "))
        duration_s = (len(case.frames) - 1) * CYCLE_MS / 1000
        lines.append(
            f"| [{case.name}]({case.name}.csv) | {case.description} | "
            f"{case.metadata['source']} | {case.parameters} | {duration_s:g} | {reqs} |"
        )
    lines.extend([
        "", "Czas to przedział od pierwszej do ostatniej ramki. Provider wysyła jedną ramkę co 50 ms.",
        "", "## Odtworzenie i kontrola", "",
        "Z katalogu głównego repozytorium, z archiwami Open ACC obok niego w `fcw_data/open_acc/`.", "",
        "```bash",
        "python3 -B tools/scenario_gen/generate_scenarios.py",
        "python3 -B tools/scenario_gen/validate_scenarios.py",
        "```", "",
        "Generator przyjmuje `--open-acc-dir`, `--output-dir` i `--seed`.",
        "Do prób integracyjnych przydają się `ccrs`, `degradation_recovery` i `invalid/invalid_row.csv`.",
        "Dla tego ostatniego poprawna pierwsza ramka też ma pozostać nieopublikowana.",
        "Ramki 3 i 4 po ostatniej przyjętej liście mają `any` tylko wtedy, gdy są odrzucone.",
        "Czas timeoutu i zachowanie na końcu pliku mierzy test integracyjny poza CSV.",
        "Powtórzony lub cofnięty `timestamp_ns` (REQ-12) wymaga testu jednostkowego.",
        "Błędy otwarcia lub odczytu pliku (REQ-27) wymagają warunków spoza treści CSV.",
        "Dokładny zbiór poziomów (REQ-04) podlega również przeglądowi typu i kontraktu.", "",
        "## Źródła i model ruchu", "",
        f"- [Euro NCAP AEB Car-to-Car Test Protocol v4.3.1]({NCAP_URL}), luty 2024, §4.1 i §8.2.2.",
        "  CCR to własne przebiegi ruchu podłużnego do testu FCW, z krokiem 50 ms.",
        "  CCRs i CCRm kończą się przed kontaktem. CCRb używa jednej kombinacji z protokołu,",
        "  ze stałym ruchem ego i własną rampą opóźnienia. CSV przedstawia listę obiektów,",
        "  więc pomija geometrię nakładania i reakcję kierowcy lub AEB.",
        "- [Open ACC Database, JRC, wydanie 5.0.0](https://doi.org/10.2905/JRC.KMH3D00),",
        "  [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Numery próbek liczone od zera",
        "  po nagłówku danych. W `transform` są przedziały źródłowe, sposób interpolacji i modyfikacje.",
        "  Użyto plików z poprawnym CRC. Oryginały są poza repozytorium.",
        "- Scenariusze warunków brzegowych zawierają celowo niezależne ramki lub uszkodzone pola.",
        "  Kontrola kinematyki obejmuje CCR, cut-in i scenariusze Open ACC, z tolerancją na pomiar GNSS.",
        "",
    ])
    return "\n".join(lines)


def main() -> int:
    """Generuje cały zestaw w jednym uruchomieniu."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--open-acc-dir", type=Path, default=DEFAULT_OPEN_ACC)
    parser.add_argument("--output-dir", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--seed", type=int, default=DEFAULT_SEED)
    args = parser.parse_args()
    cases = [
        _contract_example(), *_rear_cases(), *_synthetic_cases(args.seed),
        *_open_acc_cases(args.open_acc_dir),
    ]
    files = {"README.md": _readme(cases), **_invalid_files()}
    for case in cases:
        files[f"{case.name}.csv"] = render_scenario(case.metadata, case.frames)
        files[f"{case.name}.expected.csv"] = render_expected(case.frames)
    for name, content in files.items():
        path = args.output_dir / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8", newline="\n")
    print(f"Wygenerowano {len(cases)} scenariuszy i {len(files) - 2*len(cases) - 2} plików błędnych.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
