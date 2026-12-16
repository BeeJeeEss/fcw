# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""Format CSV v1 według model/scenario_format.md."""

from dataclasses import dataclass
import math
from pathlib import Path
import re

CYCLE_MS = 50
COLUMNS = "time_ms,id,distance_m,rel_speed_mps,quality_pct"
_REQUIRED = {"fcw_scenario_version", "cycle_period_ms", "row_count", "source"}
_OPTIONAL = {"license", "transform"}
_UINT64_MAX = 2**64 - 1
_UINT = re.compile(r"[0-9]+")
_REAL = re.compile(r"-?[0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?")
_HEADER = re.compile(r"# ([a-z_]+): ([^\r\n]+)")


@dataclass(frozen=True)
class Object:
    """Jeden obiekt zapisany w ramce."""

    id: int
    distance_m: float
    rel_speed_mps: float
    quality_pct: int = 100


Frame = tuple[Object, ...]


class ScenarioError(ValueError):
    """Błąd ze specyfikacji architektury 2.2 i numer wiersza od 1."""

    def __init__(self, code: str, line: int) -> None:
        super().__init__(f"{code}, wiersz {line}")
        self.code = code
        self.line = line


def render_scenario(metadata: dict[str, str], frames: list[Frame]) -> str:
    """Zapisuje rozbicie na ramki i wartości double przez repr()."""
    headers = {
        "fcw_scenario_version": "1",
        "cycle_period_ms": str(CYCLE_MS),
        "row_count": str(sum(max(len(frame), 1) for frame in frames)),
        **metadata,
    }
    rows = [f"# {key}: {value}" for key, value in headers.items()]
    rows.append(COLUMNS)
    for index, frame in enumerate(frames):
        time_ms = index * CYCLE_MS
        if not frame:
            rows.append(f"{time_ms},,,,")
        for obj in frame:
            rows.append(
                f"{time_ms},{obj.id},{obj.distance_m!r},"
                f"{obj.rel_speed_mps!r},{obj.quality_pct}"
            )
    return "\n".join(rows) + "\n"


def _uint(token: str, maximum: int = _UINT64_MAX) -> int:
    if not _UINT.fullmatch(token):
        raise ValueError(token)
    digits = token.lstrip("0") or "0"
    if len(digits) > len(str(maximum)):
        raise ValueError(token)
    value = int(digits)
    if value > maximum:
        raise ValueError(token)
    return value


def _real(token: str) -> float:
    if token in {"nan", "inf", "-inf"}:
        return float(token)
    if _REAL.fullmatch(token):
        value = float(token)
        if math.isfinite(value):
            return value
    raise ValueError(token)


def _line_text(raw: bytes, line: int) -> str:
    if not raw.endswith(b"\n") or b"\r" in raw or b"\xef\xbb\xbf" in raw:
        raise ScenarioError("kInvalidText", line)
    try:
        return raw[:-1].decode("utf-8")
    except UnicodeDecodeError as error:
        raise ScenarioError("kInvalidText", line) from error


def _metadata(text: str, line: int, headers: dict[str, str]) -> str:
    match = _HEADER.fullmatch(text)
    if match is None:
        raise ScenarioError("kInvalidHeader", line)
    key, value = match.groups()
    if (key in headers or key not in _REQUIRED | _OPTIONAL
            or value.startswith((" ", "\t", "\v", "\f"))
            or (key == "fcw_scenario_version") != (line == 1)
            or (key == "fcw_scenario_version" and value != "1")
            or (key == "cycle_period_ms" and value != str(CYCLE_MS))):
        raise ScenarioError("kInvalidHeader", line)
    if key == "row_count":
        try:
            _uint(value)
        except ValueError as error:
            raise ScenarioError("kInvalidHeader", line) from error
    headers[key] = value
    return key


def read_scenario(path: Path) -> tuple[dict[str, str], list[Frame]]:
    """Czyta cały plik, zwracając pierwszy błąd formatu wraz z wierszem."""
    try:
        stream = path.open("rb")
    except IsADirectoryError as error:
        raise ScenarioError("kFileReadFailed", 0) from error
    except OSError as error:
        raise ScenarioError("kFileOpenFailed", 0) from error
    headers: dict[str, str] = {}
    frames: list[list[Object]] = []
    line = columns_line = row_count_line = row_count = 0
    try:
        with stream:
            for line, raw in enumerate(stream, start=1):
                content = _line_text(raw, line)
                if not columns_line:
                    if content.startswith("#"):
                        key = _metadata(content, line, headers)
                        if key == "row_count":
                            row_count_line = line
                        continue
                    if _REQUIRED - headers.keys():
                        raise ScenarioError("kInvalidHeader", line)
                    if content != COLUMNS:
                        raise ScenarioError("kInvalidColumns", line)
                    columns_line = line
                    continue

                fields = content.split(",")
                if len(fields) != 5 or content.startswith("#") or not fields[0]:
                    raise ScenarioError("kInvalidRow", line)
                empty = not any(fields[1:])
                if not empty and not all(fields[1:]):
                    raise ScenarioError("kInvalidRow", line)
                try:
                    time_ms = _uint(fields[0])
                except ValueError as error:
                    raise ScenarioError("kInvalidNumber", line) from error
                previous_time = (len(frames) - 1) * CYCLE_MS
                same_frame = time_ms == previous_time
                if same_frame and (empty or not frames[-1]):
                    raise ScenarioError("kInvalidRow", line)
                try:
                    obj = None if empty else Object(
                        _uint(fields[1], 2**32 - 1), _real(fields[2]),
                        _real(fields[3]), _uint(fields[4], 255),
                    )
                except ValueError as error:
                    raise ScenarioError("kInvalidNumber", line) from error
                if not same_frame:
                    if time_ms != len(frames) * CYCLE_MS:
                        raise ScenarioError("kInvalidFrameTime", line)
                    frames.append([])
                if obj is not None:
                    frames[-1].append(obj)
                row_count += 1
    except OSError as error:
        raise ScenarioError("kFileReadFailed", 0) from error
    if not columns_line:
        raise ScenarioError("kInvalidColumns", line)
    if row_count != _uint(headers["row_count"]):
        raise ScenarioError("kRowCountMismatch", row_count_line)
    if not frames:
        raise ScenarioError("kNoFrames", columns_line)
    return headers, [tuple(frame) for frame in frames]
