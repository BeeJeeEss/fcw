#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""Ocena proby kontraktu F1-07: porownuje rekordy nadawcy i odbiorcy.

Czyta provider.txt, consumer.txt i late.txt (format: klasa RecordFile
w apps/f1_contract_probe/common/probe_common.h). Liczby double porownuje jako
64 bity, wiec NaN i -0.0 tez musza sie zgadzac co do bitu.
Kod wyjscia: 0 = wszystkie przypadki PASS, 1 = FAIL.
"""

import argparse
import pathlib
import sys

LIST_SIZES = (0, 1, 32, 33)
ROUNDS = 16
LEVELS = {0: 'kNone', 1: 'kPreliminary', 2: 'kCollision', 3: 'kUnavailable'}
INITIAL = (3, 0)
EXPONENT = 0x7FF0000000000000
MANTISSA = 0x000FFFFFFFFFFFFF


class Records:
    """Rekordy jednego procesu."""

    def __init__(self, path):
        self.lists = []  # [(ts, liczba obiektow, [obiekt, ...])]
        self.warnings = {'update': [], 'notify': [], 'get': []}
        self.events = {}
        self.attributes = {}
        # Wywolania handlera StartFindService:
        # [(liczba uchwytow, tid, nazwa watku, czas w ns)]
        self.find_calls = []
        for line in path.read_text(encoding='utf-8').splitlines():
            kind, *rest = line.split(' ')
            if kind == 'L':
                self.lists.append((int(rest[0], 16), int(rest[1]), []))
            elif kind == 'O':
                timestamp, index, obj, distance, speed, quality = rest
                if int(timestamp, 16) != self.lists[-1][0]:
                    raise ValueError(f'{path.name}: obiekt spoza listy')
                if int(index) != len(self.lists[-1][2]):
                    raise ValueError(f'{path.name}: zly numer obiektu')
                self.lists[-1][2].append(
                    (int(obj), int(distance, 16), int(speed, 16), int(quality))
                )
            elif kind == 'W':
                source, level, timestamp, now = rest
                self.warnings[source].append(
                    ((int(level), int(timestamp, 16)), int(now))
                )
            elif kind == 'E':
                self.events[rest[0]] = int(rest[1])
            elif kind == 'F':
                self.find_calls.append(
                    (
                        int(rest[0]),
                        int(rest[1]),
                        ' '.join(rest[2:-1]),
                        int(rest[-1]),
                    )
                )
            elif kind == 'A':
                self.attributes[rest[0]] = ' '.join(rest[1:])
            else:
                raise ValueError(f'{path.name}: nieznany rekord {line!r}')

    def values(self, source):
        """Wartosci DriverWarning z danego zrodla, w kolejnosci zapisu."""
        return [value for value, _ in self.warnings[source]]


class Report:
    """Wypisuje wynik kazdego przypadku i zlicza bledy."""

    def __init__(self):
        self.failed = 0

    def case(self, name, passed, detail):
        self.failed += 0 if passed else 1
        print(f"{'PASS' if passed else 'FAIL'}  {name}: {detail}")


def is_nan(bits):
    return bits & EXPONENT == EXPONENT and bits & MANTISSA != 0


def is_inf(bits):
    return bits & EXPONENT == EXPONENT and bits & MANTISSA == 0


def check_lists(report, sender, receiver):
    """Przypadek 4a: kazda wyslana lista raz, z tymi samymi polami."""
    received = {}
    for timestamp, count, objects in receiver.lists:
        received.setdefault(timestamp, []).append((count, objects))
    for size in LIST_SIZES:
        sent = [item for item in sender.lists if item[1] == size]
        missing = repeated = different = 0
        doubles = []
        for timestamp, count, objects in sent:
            if len(objects) != count:
                raise ValueError('provider.txt: niepelna lista')
            doubles += [bits for obj in objects for bits in obj[1:3]]
            copies = received.get(timestamp, [])
            missing += 0 if copies else 1
            repeated += max(0, len(copies) - 1)
            different += sum(copy != (count, objects) for copy in copies)
        passed = len(sent) == ROUNDS and not (missing or repeated or different)
        report.case(
            f'4a ObjectList, obiektow: {size}',
            passed,
            f'wyslane {len(sent)}, brak {missing}, powtorzone {repeated}, '
            f'rozne {different}; double: {len(doubles)}, w tym '
            f'NaN {sum(map(is_nan, doubles))}, '
            f'inf {sum(map(is_inf, doubles))}',
        )
    sent_timestamps = {item[0] for item in sender.lists}
    extra = set(received) - sent_timestamps
    order = [item[0] for item in receiver.lists]
    report.case(
        '4a ObjectList, calosc',
        not extra and order == sorted(order),
        f'odebrane {len(order)}, nieznane {len(extra)}, '
        f"kolejnosc {'zachowana' if order == sorted(order) else 'zmieniona'}",
    )


def describe(value):
    return f'{LEVELS.get(value[0], value[0])}/0x{value[1]:016x}'


def check_warnings(report, sender, early, late):
    """Przypadek 4b: notyfikacja, Get() i odbiorca, ktory przyszedl pozniej."""
    updates = sender.values('update')
    levels = {level for level, _ in updates[1:]}
    report.case(
        '4b DriverWarning, dane testowe',
        updates[:1] == [INITIAL] and levels == set(LEVELS),
        f'Update: {len(updates)}, poziomy po starcie: {sorted(levels)}',
    )
    for source, name in (('notify', 'notyfikacja'), ('get', 'Get()')):
        values = early.values(source)
        for number, value in enumerate(updates):
            got = values[number] if number < len(values) else None
            report.case(
                f'4b DriverWarning, {name}, {describe(value)}',
                got == value,
                f"odebrane {describe(got) if got else 'brak'}",
            )
        report.case(
            f'4b DriverWarning, {name}, liczba wartosci',
            len(values) == len(updates),
            f'{len(values)} z {len(updates)}',
        )

    final, final_time = sender.warnings['update'][-1]
    subscribe_time = late.events.get('subscribe', 0)
    after_ms = (subscribe_time - final_time) / 1e6
    report.case(
        '4b pozniejszy odbiorca, subskrypcja po ostatnim Update',
        subscribe_time > final_time,
        f'{after_ms:.0f} ms po ostatnim Update',
    )
    for source, name in (('notify', 'notyfikacja'), ('get', 'Get()')):
        values = late.warnings[source]
        got = [value for value, _ in values]
        delay = (values[0][1] - subscribe_time) / 1e6 if values else 0.0
        report.case(
            f'4b pozniejszy odbiorca, {name}',
            got == [final],
            f"odebrane {', '.join(map(describe, got)) or 'brak'}, "
            f'{delay:.0f} ms po Subscribe',
        )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=pathlib.Path)
    directory = parser.parse_args().directory
    try:
        provider, consumer, late = (
            Records(directory / f'{name}.txt')
            for name in ('provider', 'consumer', 'late')
        )
        report = Report()
        check_lists(report, provider, consumer)
        check_warnings(report, consumer, provider, late)
    except (OSError, ValueError, KeyError, IndexError) as error:
        print(f'FAIL  zly albo brakujacy plik rekordow: {error!r}')
        return 1
    for name, records in (
        ('provider', provider),
        ('late', late),
        ('consumer', consumer),
    ):
        report.case(
            f'proces {name}',
            'stopped' in records.events,
            'zakonczony po SIGTERM'
            if 'stopped' in records.events
            else 'brak rekordu o zakonczeniu',
        )
    print(f"WYNIK: {'PASS' if report.failed == 0 else 'FAIL'}")
    return 0 if report.failed == 0 else 1


if __name__ == '__main__':
    sys.exit(main())
