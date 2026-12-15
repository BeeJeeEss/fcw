#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""Ocena proby F1-09: StartFindService przy roznej kolejnosci startu.

Czyta katalogi a_N, b_N, c_N i d_N z rekordami obu procesow oraz ara_loader.log,
z ktorego bierze kod wyjscia i czas zamkniecia procesu (log emd).
Kod wyjscia: 0 = wszystkie przypadki PASS, 1 = FAIL.
"""

import argparse
import datetime
import pathlib
import re
import sys

# python3 -I nie dodaje katalogu skryptu do sciezki.
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
# pylint: disable=wrong-import-position
from f1_contract_eval import Records, Report, check_lists  # noqa: E402

MIN_GAP_MS = 3000.0  # odstep startow z zadania F1-09
SHUTDOWN_LIMIT_MS = 1000.0  # kShutdownTimeoutMs, REQ-26
EMD_LINE = re.compile(
    r'(\d{4}/\d\d/\d\d \d\d:\d\d:\d\d\.\d{3}) \d+ EMD #EMD \w+ \[ (.*) \]'
)


class EmdLog:
    """Czas SIGTERM i zakonczenia kazdego procesu wedlug emd."""

    def __init__(self, path):
        self.terminating = {}
        self.terminated = {}
        text = path.read_text(encoding='utf-8', errors='replace')
        for stamp, message in EMD_LINE.findall(text):
            time = datetime.datetime.strptime(stamp, '%Y/%m/%d %H:%M:%S.%f')
            match = re.fullmatch(
                r'Process \w+ \{ (\d+) \} Enter Terminating State\.', message
            )
            if match:
                # Po EXIT-TIMEOUT emd wpisuje ten stan drugi raz.
                self.terminating.setdefault(int(match[1]), time)
            match = re.fullmatch(
                r'\w+ \{ (\d+) \} Terminated '
                r'(with exit code|by signal) \{ (-?\d+) \}\.',
                message,
            )
            if match:
                kind = 'kod' if match[2] == 'with exit code' else 'sygnal'
                self.terminated[int(match[1])] = (time, kind, int(match[3]))

    def shutdown(self, pid):
        """('kod' albo 'sygnal', numer, czas zamkniecia w ms) albo None."""
        if pid not in self.terminating or pid not in self.terminated:
            return None
        end, kind, number = self.terminated[pid]
        return kind, number, (end - self.terminating[pid]).total_seconds() * 1000.0


def check_exit(report, name, process, records, emd):
    result = emd.shutdown(int(records.attributes['pid']))
    if result is None:
        report.case(f'{name} zamkniecie {process}', False, 'brak w logu emd')
        return
    kind, number, time_ms = result
    hung = 'find_stop' in records.events and (
        'find_stopped' not in records.events
    )
    report.case(
        f'{name} zamkniecie {process}',
        (kind, number) == ('kod', 0) and time_ms <= SHUTDOWN_LIMIT_MS,
        f'{kind} {number}, {time_ms:.0f} ms od SIGTERM (log emd)'
        + (', zawieszony w StopFindService' if hung else ''),
    )


def check_same_process(report, name, directory, process, records):
    """Czy proces uruchomiony jako pierwszy przetrwal zmiane stanu FG."""
    before = Records(directory / f'{process}_before.txt')
    pids = (before.attributes['pid'], records.attributes['pid'])
    report.case(
        f'{name} {process} bez restartu przy zmianie stanu',
        pids[0] == pids[1],
        f'pid {pids[0]} i {pids[1]}',
    )


def describe_call(call, consumer, origin):
    count, tid, thread, time = call
    main = tid == int(consumer.attributes['tid'])
    return (
        f"uchwyty {count}, watek {'main' if main else 'CAPI'} "
        f'(tid {tid}, {thread}), {(time - origin) / 1e6:.1f} ms'
    )


def check_found(report, name, provider, consumer, provider_first):
    events = consumer.events
    offered = provider.events['offered']
    start = events['find_start']
    gap = (start - offered if provider_first else offered - start) / 1e6
    report.case(
        f"{name} kolejnosc: {'nadawca' if provider_first else 'odbiorca'} "
        'pierwszy',
        gap >= MIN_GAP_MS,
        f'{gap:.0f} ms miedzy OfferService a StartFindService',
    )
    # Wywolania w czasie pracy; po find_stop i przy zamykaniu osobno.
    found = [call for call in consumer.find_calls if call[0] > 0]
    detail = 'brak wywolania'
    if found:
        first = found[0][3]
        detail = (
            f'{(first - provider.events["offer"]) / 1e6:.1f} ms od wejscia '
            f'do OfferService, {(first - offered) / 1e6:.1f} ms od powrotu, '
            f'{(first - start) / 1e6:.1f} ms od StartFindService'
        )
    report.case(f'{name} handler zglosil usluge', bool(found), detail)
    print(
        f'INFO  {name} wywolania handlera: {len(consumer.find_calls)} '
        f'(z usluga {len(found)}); czas od StartFindService:'
    )
    for call in consumer.find_calls:
        print(f'INFO    {describe_call(call, consumer, start)}')
    returned = (events['find_started'] - start) / 1e6
    print(f'INFO  {name} StartFindService trwalo {returned:.1f} ms')


def check_not_found(report, name, consumer):
    found = [call for call in consumer.find_calls if call[0] > 0]
    report.case(
        f'{name} nadawcy nie ma',
        not found and 'subscribe' not in consumer.events,
        f'wywolania handlera: {len(consumer.find_calls)}',
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=pathlib.Path)
    parser.add_argument('--repeat', type=int, default=1)
    parser.add_argument('--stop-cycles', type=int, default=0)
    options = parser.parse_args()
    report = Report()
    try:
        emd = EmdLog(options.directory / 'ara_loader.log')
        for number in range(1, options.repeat + 1):
            for case, first in (
                ('a', 'provider'),
                ('b', 'consumer'),
                ('c', None),
            ):
                name = f'{case}_{number}'
                directory = options.directory / name
                consumer = Records(directory / 'consumer.txt')
                if first is None:
                    if (directory / 'provider.txt').exists():
                        raise ValueError(f'{name}: nadawca zostal uruchomiony')
                    check_not_found(report, name, consumer)
                else:
                    provider = Records(directory / 'provider.txt')
                    check_found(
                        report, name, provider, consumer, first == 'provider'
                    )
                    check_same_process(
                        report,
                        name,
                        directory,
                        first,
                        provider if first == 'provider' else consumer,
                    )
                    check_lists(report, provider, consumer)
                    check_exit(report, name, 'provider', provider, emd)
                check_exit(report, name, 'consumer', consumer, emd)
        for number in range(1, options.stop_cycles + 1):
            name = f'd_{number}'
            for process in ('provider', 'consumer'):
                records = Records(options.directory / name / f'{process}.txt')
                if process == 'consumer' and (
                    'subscribed' not in records.events
                ):
                    report.case(f'{name} subskrypcja', False, 'brak')
                check_exit(report, name, process, records, emd)
    except (OSError, ValueError, KeyError, IndexError) as error:
        print(f'FAIL  zly albo brakujacy plik: {error!r}')
        return 1
    print(f"WYNIK: {'PASS' if report.failed == 0 else 'FAIL'}")
    return 0 if report.failed == 0 else 1


if __name__ == '__main__':
    sys.exit(main())
