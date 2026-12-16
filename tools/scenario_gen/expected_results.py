# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""Wyniki referencyjne oparte na REQ-01–15 oraz sekcji 6 formatu."""

from dataclasses import dataclass
import math

from scenario_format import CYCLE_MS, Frame, Object

COLUMNS = "time_ms,list,level,object_id,ttc_s"
NONE, PRELIMINARY, COLLISION = range(3)
LEVEL_NAMES = ("kNone", "kPreliminary", "kCollision")
PRELIMINARY_S = 4.0
COLLISION_S = 3.0
HYSTERESIS_S = 0.5
MIN_CLOSING_MPS = 0.1
MAX_RANGE_M = 200.0
MAX_REL_SPEED_MPS = 50.0
MIN_QUALITY = 50
MAX_OBJECTS = 32
DEGRADE_AFTER_REJECTIONS = 5
UNSPECIFIED_REJECTIONS = (3, 4)


@dataclass(frozen=True)
class Result:
    """Stan po jednej ramce w formacie pliku oczekiwanych wyników."""

    accepted: bool
    level: str
    object_id: int | None = None
    ttc_s: float | None = None

    def row(self, time_ms: int) -> str:
        """Zwraca jeden wiersz CSV."""
        if not self.accepted:
            return f"{time_ms},rejected,{self.level},,"
        if self.ttc_s is None:
            return f"{time_ms},ok,{self.level},,no_ttc"
        return f"{time_ms},ok,{self.level},{self.object_id},{self.ttc_s!r}"


def valid_object(obj: Object) -> bool:
    """Oddziela poprawność pól od zasięgu według D-022."""
    return (
        math.isfinite(obj.distance_m)
        and obj.distance_m >= 0.0
        and math.isfinite(obj.rel_speed_mps)
        and abs(obj.rel_speed_mps) <= MAX_REL_SPEED_MPS
        and MIN_QUALITY <= obj.quality_pct <= 100
    )


def time_to_collision(obj: Object) -> float | None:
    """REQ-01–03 na poprawnym obiekcie w zasięgu."""
    if obj.distance_m == 0.0:
        return 0.0 if obj.rel_speed_mps <= 0.0 else None
    if obj.rel_speed_mps < -MIN_CLOSING_MPS:
        return obj.distance_m / -obj.rel_speed_mps
    return None


def _level(ttc_s: float, shift_s: float = 0.0) -> int:
    if ttc_s <= COLLISION_S + shift_s:
        return COLLISION
    if ttc_s <= PRELIMINARY_S + shift_s:
        return PRELIMINARY
    return NONE


def expected_results(frames: list[Frame]) -> list[Result]:
    """Wyznacza przyjęcie, cel i poziom od startu przez wszystkie ramki."""
    previous = NONE
    last_accepted: int | None = None
    results = []
    for index, frame in enumerate(frames):
        valid = [obj for obj in frame if valid_object(obj)]
        if len(frame) > MAX_OBJECTS or (frame and not valid):
            rejected_count = index - last_accepted if last_accepted is not None else 0
            if last_accepted is None or rejected_count >= DEGRADE_AFTER_REJECTIONS:
                level = "kUnavailable"
                previous = NONE
            elif rejected_count in UNSPECIFIED_REJECTIONS:
                level = "any"
            else:
                level = LEVEL_NAMES[previous]
            results.append(Result(False, level))
            continue

        # Po 3–4 odrzuceniach wynik samych tych ramek zależy od zegara.
        # Jeżeli kolejna ramka jest dopiero w cyklu 5, upłynęło 250 ms.
        elapsed_cycles = index - last_accepted if last_accepted is not None else 0
        if elapsed_cycles >= DEGRADE_AFTER_REJECTIONS:
            previous = NONE
        last_accepted = index
        threats = []
        for obj in valid:
            if obj.distance_m <= MAX_RANGE_M:
                ttc_s = time_to_collision(obj)
                if ttc_s is not None:
                    threats.append((ttc_s, obj.distance_m, obj.id))

        ttc_s, _, object_id = min(threats, default=(math.inf, math.inf, None))
        raw = _level(ttc_s)
        previous = raw if raw >= previous else min(previous, _level(ttc_s, HYSTERESIS_S))
        if elapsed_cycles in UNSPECIFIED_REJECTIONS and previous != raw:
            raise ValueError(f"{index * CYCLE_MS} ms: wynik zależy od chwili timeoutu")
        results.append(Result(
            True, LEVEL_NAMES[previous], object_id, ttc_s if threats else None,
        ))
    return results


def render_expected(frames: list[Frame]) -> str:
    """Serializuje po jednym wierszu wyniku na ramkę scenariusza."""
    rows = [result.row(index * CYCLE_MS)
            for index, result in enumerate(expected_results(frames))]
    return "\n".join([COLUMNS, *rows]) + "\n"
