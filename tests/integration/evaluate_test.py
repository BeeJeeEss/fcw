# Copyright 2026 Borys Strzeboński, Konrad Sawina

"""Próby regresyjne oceny na danych syntetycznych, bez uruchamiania CAPI."""
from contextlib import redirect_stdout
import csv
import io
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from evaluate import CAPTURE_FIELDS, CLOCK_FIELDS, CYCLE, MS, SECOND, TRACE_FIELDS, main


FIRST = 10 * SECOND
BASE = (
    ("capture_start", 1), ("object_subscribed", 2),
    ("warning_subscribe", 3), ("warning_subscribed", 4),
    ("get", 5, 0, 3), ("warning", 6, 0, 3),
)
UPDATE_FIELDS = ("source_timestamp_ns", "update_begin_ns",
                 "update_return_ns", "level")
EVENT_FIELDS = ("kind", "ns", "app", "pid", "value")
PROVIDER = "radar_provider"
CONSUMER = "fcw_consumer"


class EvaluatorTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.directory = Path(directory.name)

    def write_csv(self, name, fields, records):
        path = self.directory / name
        with path.open("w", encoding="utf-8", newline="") as stream:
            writer = csv.writer(stream, lineterminator="\n")
            writer.writerow(fields)
            for record in records:
                writer.writerow((*record, *[""] * (len(fields) - len(record))))
        return path

    def capture(self, records):
        return self.write_csv("capture.csv", CAPTURE_FIELDS,
                              sorted(records, key=lambda row: row[1]))

    def run_case(self, code, message, *args):
        output = io.StringIO()
        with patch("sys.argv", ["evaluate.py", *map(str, args)]), redirect_stdout(output):
            self.assertEqual(main(), code, output.getvalue())
        self.assertIn(message, output.getvalue())

    def scenario(self, count):
        scenario = self.directory / "scenario.csv"
        header = (
            "# fcw_scenario_version: 1\n# cycle_period_ms: 50\n"
            f"# row_count: {count}\n# source: synthetic evaluator test\n"
            "time_ms,id,distance_m,rel_speed_mps,quality_pct\n"
        )
        scenario.write_text(header + "".join(f"{i * 50},1,-0.0,0.0,100\n"
                                             for i in range(count)),
                            encoding="utf-8")
        expected = self.write_csv(
            "scenario.expected.csv", ("time_ms", "list", "level", "object_id", "ttc_s"),
            [(i * 50, "ok", "kNone", "", "no_ttc") for i in range(count)])
        return scenario, expected

    def regular_records(self, count, jitter=0, level=0, distance="8000000000000000"):
        data = list(BASE)
        for i in range(count):
            extra = min(i, jitter) * 11 - max(0, min(i - jitter, jitter * 11))
            ns = FIRST + i * CYCLE + extra * MS
            data.extend((
                ("object_list", ns + MS, ns, "", "", "", "", "", 1),
                ("object", ns + MS, ns, "", 1, distance, "0000000000000000", 100),
                ("warning", ns + 2 * MS, ns, level),
            ))
        data.append(("capture_end", ns + SECOND))
        return data

    def test_sequence_and_missing_frame(self):
        scenario, expected = self.scenario(4)
        data = self.regular_records(4)
        self.run_case(0, "4 list", "sequence", self.capture(data), scenario, expected)
        del data[len(BASE) + 3:len(BASE) + 5]
        self.run_case(1, "3 list zamiast 4", "sequence", self.capture(data),
                      scenario, expected)

    def test_wrong_level_and_changed_bit(self):
        scenario, expected = self.scenario(2)
        data = self.regular_records(2, level=1)
        self.run_case(1, "odebrano [1]", "sequence", self.capture(data),
                      scenario, expected)
        data = self.regular_records(2, distance="8000000000000001")
        self.run_case(1, "8000000000000001 zamiast 8000000000000000",
                      "sequence", self.capture(data), scenario, expected)

    def test_timeout_boundary_allows_both_warning_orders(self):
        scenario, _ = self.scenario(6)
        expected = self.write_csv(
            "boundary.expected.csv",
            ("time_ms", "list", "level", "object_id", "ttc_s"),
            [(0, "ok", "kNone", "", "no_ttc"), (50, "rejected", "kNone"),
             (100, "rejected", "kNone"), (150, "rejected", "any"),
             (200, "rejected", "any"), (250, "ok", "kNone", "", "no_ttc")])
        data = self.regular_records(6)
        for i in (1, 2, 3, 4):
            pos = len(BASE) + 3 * i + 2
            data[pos] = ("warning", data[pos][1], FIRST, 0)
        boundary = len(BASE) + 3 * 3 + 2
        for level in (0, 3, 2):
            with self.subTest(level=level):
                ns = data[boundary][1]
                data[boundary] = ("warning", ns, FIRST, level)
                self.run_case(1 if level == 2 else 0,
                              "odebrano [2]" if level == 2 else "6 list",
                              "sequence", self.capture(data), scenario, expected)

    def test_rejected_frame_needs_causal_trace_when_supplied(self):
        scenario, _ = self.scenario(2)
        expected = self.write_csv(
            "rejected.expected.csv", ("time_ms", "list", "level", "object_id", "ttc_s"),
            [(0, "ok", "kNone", "", "no_ttc"), (50, "rejected", "kNone")])
        data = self.regular_records(2)
        ns = FIRST + CYCLE
        data[-2] = ("warning", ns + 2 * MS, FIRST, 0)
        capture = self.capture(data)
        for cause, input_ns, result, rc in (("odrzucona", ns, "ok", 0),
                                             ("okresowa", 0, "ok", 1),
                                             ("odrzucona", ns, "blad", 1)):
            with self.subTest(cause=cause, result=result):
                trace = self.write_csv("updates.csv", TRACE_FIELDS, [
                    (FIRST, FIRST + MS, FIRST + 2 * MS, 0, "lista", FIRST,
                     FIRST + MS, "ok"),
                    (FIRST, ns + MS, ns + 2 * MS, 0, cause, input_ns, FIRST + MS, result),
                ])
                self.run_case(rc, "2 list" if rc == 0 else "przyczyną odrzucona",
                              "sequence", capture, scenario, expected, "--updates", trace)

    def test_period_99_percent_and_98_point_9_percent(self):
        scenario, _ = self.scenario(1201)
        self.run_case(0, "1188/1200 (99.000%)", "period",
                      self.capture(self.regular_records(1201, jitter=12)), scenario)
        self.run_case(1, "1187/1200 (98.917%)", "period",
                      self.capture(self.regular_records(1201, jitter=13)), scenario)

    def test_latency_pass_fail_and_overlap_of_bound(self):
        scenario, expected = self.scenario(1201)
        capture = self.capture(self.regular_records(1201))
        for count, begin, end, result in ((12, 21, 22, 0), (13, 21, 22, 1),
                                          (13, 19, 21, 2)):
            with self.subTest(count=count, begin=begin):
                updates = []
                for i in range(1200):
                    ns = FIRST + i * CYCLE
                    low, high = (begin, end) if i < count else (2, 3)
                    updates.append((ns, ns + low * MS, ns + high * MS, 0))
                path = self.write_csv("updates.csv", UPDATE_FIELDS, updates)
                self.run_case(result, "REQ-20", "latency", capture, scenario,
                              expected, path)

    def test_repeat_warning_is_not_first_update(self):
        scenario, expected = self.scenario(1201)
        capture = self.capture(self.regular_records(1201))
        updates = []
        for i in range(1200):
            ns = FIRST + i * CYCLE
            updates.append((ns, ns + MS, ns + 2 * MS, 0))
            updates.append((ns, ns + 30 * MS, ns + 32 * MS, 3))
        path = self.write_csv("updates.csv", UPDATE_FIELDS, updates)
        self.run_case(0, "1200", "latency", capture, scenario, expected, path)

    def test_rate_has_lower_bound_only_and_ignores_get(self):
        for mode, level in (("normal", 0), ("degraded", 3)):
            for count, code in ((189, 1), (190, 0), (211, 0)):
                with self.subTest(mode=mode, count=count):
                    data = [*BASE, ("capture_end", FIRST + 11 * SECOND)]
                    data.extend(("warning", FIRST + i * 10 * SECOND // count, FIRST - MS, level)
                                for i in range(count))
                    self.run_case(code, f"minimum {count}", "rate", self.capture(data),
                                  mode, FIRST, FIRST + 10 * SECOND)

    def test_late_get_and_notification(self):
        data = [("capture_start", FIRST), ("warning_subscribe", FIRST + MS),
                ("get", FIRST + 2 * MS, FIRST - MS, 2),
                ("warning", FIRST + 3 * MS, FIRST - MS, 2),
                ("capture_end", FIRST + SECOND)]
        self.run_case(0, "Get i notifier", "late", self.capture(data), "kCollision",
                      FIRST, FIRST + 50 * MS, "--source-ns", FIRST - MS)
        data[2] = ("get", FIRST + 2 * MS, FIRST - MS, 0)
        self.run_case(1, "Get", "late", self.capture(data), "kCollision",
                      FIRST, FIRST + 50 * MS)

    def test_eof_and_timeout(self):
        scenario, _ = self.scenario(2)
        data = self.regular_records(2)
        final = FIRST + CYCLE
        data.extend((("warning", final + 155 * MS, final, 3),
                     ("object_available", final + 500 * MS)))
        capture = self.capture(data)
        events = self.write_csv("events.csv", EVENT_FIELDS,
                                [("eof", final + MS, PROVIDER, 1)])
        self.run_case(0, "koniec, oferta i degradacja", "eof", capture, scenario, events,
                      "--event-clock", "steady")
        path = self.write_csv("timeout.csv",
                              ("source_timestamp_ns", "last_accept_ns",
                               "update_begin_ns", "update_return_ns"),
                              [(final, final + 2 * MS, final + 153 * MS, final + 154 * MS)])
        self.run_case(0, "151–152 ms", "timeout", capture, path)
        self.run_case(1, "brak oferty", "eof",
                      self.capture([row for row in data if row[0] != "object_available"]),
                      scenario, events, "--event-clock", "steady")
        self.run_case(1, "oferta ObjectList wycofana", "eof",
                      self.capture([*data, ("object_unsubscribed", final + 400 * MS)]),
                      scenario, events, "--event-clock", "steady")

    def test_eof_requires_clock_map_and_resolves_order_outside_its_bounds(self):
        scenario, _ = self.scenario(2)
        final = FIRST + CYCLE
        data = self.regular_records(2)
        data.extend((("warning", final + 155 * MS, final, 3),
                     ("object_available", final + 500 * MS)))
        capture = self.capture(data)
        offset = 1000 * SECOND
        clock = self.write_csv("clock.csv", CLOCK_FIELDS,
                               [(offset - MS, offset + MS)])
        events = self.write_csv("events.csv", EVENT_FIELDS,
                                [("eof", offset + final + 3 * MS, PROVIDER, 1)])
        self.run_case(2, "wymaga --clock-map", "eof", capture, scenario, events)
        for difference, code in ((3 * MS, 0), (0, 2), (-4 * MS, 1)):
            path = self.write_csv("events.csv", EVENT_FIELDS,
                                  [("eof", offset + final + difference, PROVIDER, 1)])
            self.run_case(code, "REQ-27", "eof", capture, scenario, path,
                          "--clock-map", clock)
        stamp = offset + final
        end = ("eof", stamp, PROVIDER, 1, 2)
        sent = ("frame_sent", stamp, PROVIDER, 1, 2)
        for records, code in (([sent, end], 0), ([end, sent], 1),
                              ([("frame_sent", stamp, PROVIDER, 2, 2), end], 2)):
            path = self.write_csv("events.csv", EVENT_FIELDS, records)
            self.run_case(code, "REQ-27", "eof", capture, scenario, path,
                          "--clock-map", clock)

    def test_invalid_and_retry(self):
        capture = self.capture([*BASE, ("capture_end", 23 * SECOND)])
        events = []
        for i in range(16):
            start = SECOND + i * (SECOND + 2 * MS)
            events.extend((("start", start, PROVIDER, i + 1),
                           ("error", start + MS, PROVIDER, i + 1, 2),
                           ("exit", start + 2 * MS, PROVIDER, i + 1, 1)))
        events += [("request", 17 * SECOND, "", "", "Off"),
                   ("group", 17 * SECOND + MS, "", "", "Off"),
                   ("observe", 22 * SECOND + MS)]
        path = self.write_csv("events.csv", EVENT_FIELDS, events)
        self.run_case(0, "16 prób", "invalid", capture, path,
                      "--line", 2, "--retry", "--event-clock", "steady")
        self.run_case(1, "wiersz 2 zamiast 3", "invalid", capture, path,
                      "--line", 3, "--retry", "--event-clock", "steady")

    def test_restart_and_stop(self):
        ns = FIRST
        events = [("running", ns - 2 * MS, PROVIDER, 41),
                  ("running", ns - MS, CONSUMER, 55),
                  ("group", ns, "", "", "Running"),
                  ("signal", ns + MS, PROVIDER, 41, "SIGKILL"),
                  ("exit", ns + 2 * MS, PROVIDER, 41, "9"),
                  ("start", ns + SECOND, PROVIDER, 42),
                  ("running", ns + SECOND + 2 * MS, PROVIDER, 42)]
        path = self.write_csv("events.csv", EVENT_FIELDS, events)
        self.run_case(0, "1001", "restart", path, "single",
                      "--app", PROVIDER, "--signal", "SIGKILL")
        self.run_case(1, "brak kRunning", "restart",
                      self.write_csv("bad.csv", EVENT_FIELDS, events[:-1]), "single")
        observed = ns + 2 * SECOND
        for exit_ns, code, message in (
                (observed + MS, 0, "1001"),
                (observed - MS, 1, "nieplanowany koniec procesu"),
                (ns + 1, 1, "nieplanowany koniec procesu")):
            path = self.write_csv("observed.csv", EVENT_FIELDS, sorted(
                [*events, ("observe", observed), ("exit", exit_ns, CONSUMER, 55, 0)],
                key=lambda row: row[1]))
            self.run_case(code, message, "restart", path, "single")
        events.insert(5, ("request", ns + 3 * MS, "", "", "ProviderOnly"))
        events.extend((("group", ns + SECOND + 3 * MS, "", "", "Running"),
                       ("request", ns + 2 * SECOND, "", "", "ProviderOnly"),
                       ("exit", ns + 2 * SECOND + MS, CONSUMER, 55, 0),
                       ("group", ns + 2 * SECOND + 2 * MS, "", "", "ProviderOnly"),
                       ("observe", ns + 7 * SECOND + 2 * MS)))
        self.run_case(0, "5 s bez wznowienia", "stop",
                      self.write_csv("events.csv", EVENT_FIELDS, events),
                      "during", "ProviderOnly")

    def test_provider_recovery(self):
        scenario, expected = self.scenario(2)
        restart = FIRST + 2 * SECOND
        resumed = restart + 3 * SECOND
        data = self.regular_records(2)[:-1]
        data.extend((("warning", FIRST + 150 * MS, FIRST + CYCLE, 3),
                     ("object_list", resumed + MS, resumed, "", "", "", "", "", 1),
                     ("object", resumed + MS, resumed, "", 1, "8000000000000000",
                      "0000000000000000", 100),
                     ("warning", resumed + 3 * MS, resumed, 0),
                     ("capture_end", resumed + SECOND)))
        events = self.write_csv(
            "events.csv", EVENT_FIELDS,
            [("signal", FIRST + 100 * MS, PROVIDER, 42, "SIGKILL"),
             ("exit", FIRST + 101 * MS, PROVIDER, 42, "SIGKILL"),
             ("degraded", FIRST + 150 * MS, CONSUMER, 55),
             ("start", restart - MS, PROVIDER, 43),
             ("running", restart, PROVIDER, 43),
             ("recovered", resumed + 3 * MS, CONSUMER, 55)])
        updates = self.write_csv(
            "updates.csv", UPDATE_FIELDS,
            [(resumed, resumed + MS, resumed + 2 * MS, 0)])
        self.run_case(0, "od ramki 0", "recovery", self.capture(data),
                      scenario, expected, events, PROVIDER, "--updates", updates,
                      "--event-clock", "steady")



if __name__ == "__main__":
    unittest.main()
