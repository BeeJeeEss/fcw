#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""Testy parsera i stanu podgladu F3-13 (python3 fcw_live_view_test.py).

Porownanie --dump z plikiem z przebiegu: zmienna FCW_LIVE_SAMPLE (domyslnie
~/OpenBot/Shared/fcw_logs/f3/f3-06/20261216T133538Z-Running/capture.csv);
test pomijany, gdy pliku nie ma.
"""

import csv
import io
import math
import os
import struct
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fcw_live_view as lv  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
SAMPLE = os.environ.get("FCW_LIVE_SAMPLE", os.path.expanduser(
    "~/OpenBot/Shared/fcw_logs/f3/f3-06/20261216T133538Z-Running/capture.csv"))


def hexd(value):
    return struct.pack(">d", value).hex()


def row(kind, ns, level="", oid="", dist="", speed="", count=""):
    return "%s,%d,0,%s,%s,%s,%s,,%s" % (kind, ns, level, oid, dist, speed,
                                         count)


class ParseTest(unittest.TestCase):
    def test_decode_double(self):
        self.assertAlmostEqual(lv.decode_double("4050aaaaaaaaaaab"), 66.6667,
                               places=3)
        self.assertAlmostEqual(lv.decode_double("c030aaaaaaaaaaab"), -16.6667,
                               places=3)
        self.assertIsNone(lv.decode_double(""))
        self.assertIsNone(lv.decode_double("zz50aaaaaaaaaaab"))

    def test_header_and_garbage(self):
        self.assertIsNone(lv.parse_line(
            "kind,receive_ns,timestamp_ns,level,id,distance_bits,"
            "rel_speed_bits,quality_pct,object_count\n"))
        self.assertIsNone(lv.parse_line(""))
        self.assertIsNone(lv.parse_line("warning,abc,0,1,,,,,"))
        self.assertIsNone(lv.parse_line("warning,1,0"))

    def test_warning(self):
        rec = lv.parse_line(row("warning", 5, level="2"))
        self.assertEqual(rec["kind"], "warning")
        self.assertEqual(rec["level"], "2")
        self.assertEqual(rec["receive_ns"], 5)


class LevelTest(unittest.TestCase):
    def test_known(self):
        self.assertEqual(lv.level_info("0")[0], "kNone")
        self.assertEqual(lv.level_info("1")[0], "kPreliminary")
        self.assertEqual(lv.level_info("2")[0], "kCollision")
        self.assertEqual(lv.level_info("3")[0], "kUnavailable")

    def test_out_of_range_is_unavailable(self):
        for raw in ("4", "255", "-1", "", "x"):
            self.assertEqual(lv.level_info(raw)[0], "kUnavailable", raw)

    def test_colors(self):
        self.assertEqual(lv.level_info("0")[3], "green")
        self.assertEqual(lv.level_info("1")[3], "yellow")
        self.assertEqual(lv.level_info("2")[3], "red")
        self.assertEqual(lv.level_info("3")[3], "grey")
        self.assertEqual(lv.NO_DATA[3], "grey")


class TtcTest(unittest.TestCase):
    def test_closing(self):
        self.assertAlmostEqual(lv.preview_ttc(50.0, -10.0), 5.0)

    def test_not_closing(self):
        self.assertIsNone(lv.preview_ttc(50.0, 0.0))
        self.assertIsNone(lv.preview_ttc(50.0, -0.1))
        self.assertIsNone(lv.preview_ttc(50.0, 3.0))
        self.assertIsNone(lv.preview_ttc(0.0, -5.0))
        self.assertIsNone(lv.preview_ttc(math.nan, -5.0))
        self.assertIsNone(lv.preview_ttc(10.0, None))


class StateTest(unittest.TestCase):
    def feed(self, st, *lines):
        for line in lines:
            rec = lv.parse_line(line)
            if rec is not None:
                st.feed(rec)

    def test_level_and_stale(self):
        st = lv.ViewState()
        self.assertEqual(st.shown_level(0)[0], "brak danych")
        self.feed(st, row("warning", 1000, level="1"))
        self.assertEqual(st.shown_level(1000)[0], "kPreliminary")
        self.assertEqual(st.shown_level(1000 + lv.STALE_NS)[0], "kPreliminary")
        self.assertEqual(st.shown_level(1001 + lv.STALE_NS)[0], "brak danych")
        self.assertEqual(st.warnings, 1)

    def test_get_sets_level(self):
        st = lv.ViewState()
        self.feed(st, row("get", 10, level="7"))
        self.assertEqual(st.shown_level(10)[0], "kUnavailable")
        self.assertEqual(st.warnings, 0)

    def test_list_closest(self):
        st = lv.ViewState()
        self.feed(st,
                  row("object_list", 20, count="3"),
                  row("object", 20, oid="1", dist=hexd(40.0),
                      speed=hexd(-8.0)),
                  row("object", 20, oid="2", dist=hexd(25.0),
                      speed=hexd(-5.0)),
                  row("object", 20, oid="3", dist=hexd(math.inf),
                      speed=hexd(-1.0)))
        self.assertEqual(st.list_count, 3)
        best = st.closest()
        self.assertEqual(best["id"], "2")
        self.assertAlmostEqual(lv.preview_ttc(best["distance_m"],
                                              best["rel_speed_mps"]), 5.0)

    def test_partial_list_keeps_previous(self):
        st = lv.ViewState()
        self.feed(st,
                  row("object_list", 20, count="1"),
                  row("object", 20, oid="1", dist=hexd(40.0), speed=hexd(0.0)),
                  row("object_list", 30, count="2"),
                  row("object", 30, oid="5", dist=hexd(10.0), speed=hexd(0.0)))
        self.assertEqual(st.list_ns, 20)
        self.assertEqual(st.closest()["id"], "1")

    def test_empty_list(self):
        st = lv.ViewState()
        self.feed(st, row("object_list", 40, count="0"))
        self.assertEqual(st.list_count, 0)
        self.assertIsNone(st.closest())


class LiveClockTest(unittest.TestCase):
    def test_burst_is_delayed_not_dropped(self):
        clk = lv.LiveClock()
        sec = 1_000_000_000
        # Kontener: receive_ns 0..4 s co 1 s; porcja dociera na hoscie
        # w chwili 105 s (zegar hosta przesuniety o 100 s).
        for i in range(5):
            clk.add({"kind": "warning", "receive_ns": i * sec,
                     "level": str(i % 4)}, 105 * sec)
        self.assertEqual(clk.delay_ns(), 4 * sec + lv.LiveClock.MARGIN_NS)
        shown = clk.display_ns(105 * sec)
        self.assertEqual(shown, 0 - lv.LiveClock.MARGIN_NS)
        self.assertEqual(clk.due(shown), [])
        got = [r["receive_ns"] for r in clk.due(clk.display_ns(107 * sec))]
        self.assertEqual(got, [0, sec])
        got = [r["receive_ns"] for r in clk.due(clk.display_ns(110 * sec))]
        self.assertEqual(got, [2 * sec, 3 * sec, 4 * sec])

    def test_hold_between_bursts(self):
        sec = 1_000_000_000
        clk = lv.LiveClock()
        self.assertFalse(clk.hold(0))
        clk.add({"kind": "warning", "receive_ns": 0, "level": "1"}, 10 * sec)
        clk.add({"kind": "warning", "receive_ns": sec, "level": "1"},
                16 * sec)
        self.assertEqual(clk.max_gap, 6 * sec)
        # okno: max(6 s, HOLD_MIN_NS = 10 s) + 1 s od ostatniego odczytu
        self.assertTrue(clk.hold(27 * sec))
        self.assertFalse(clk.hold(27 * sec + 1))
        clk.add({"kind": "warning", "receive_ns": 2 * sec, "level": "1"},
                30 * sec)
        self.assertEqual(clk.max_gap, 14 * sec)
        self.assertTrue(clk.hold(45 * sec))
        self.assertFalse(clk.hold(45 * sec + 1))
        st = lv.ViewState()
        st.feed(lv.parse_line(row("warning", 0, level="1")))
        self.assertEqual(st.shown_level(5 * sec, hold=True)[0],
                         "kPreliminary")
        self.assertEqual(st.shown_level(5 * sec, hold=False)[0],
                         "brak danych")

    def test_delay_capped(self):
        clk = lv.LiveClock()
        clk.add({"kind": "warning", "receive_ns": 0, "level": "0"}, 0)
        clk.add({"kind": "warning", "receive_ns": 0, "level": "0"},
                10 * lv.LiveClock.MAX_DELAY_NS)
        self.assertEqual(clk.delay_ns(), lv.LiveClock.MAX_DELAY_NS)


class LogTest(unittest.TestCase):
    def test_levels(self):
        base = "2026/12/16 14:47:28.962 0 EMD #EMD %s [ x ]"
        for lvl in ("Fatal", "Error", "Warn", "Info", "Debug", "Verbose"):
            self.assertEqual(lv.log_level(base % lvl), lvl)
        self.assertIsNone(lv.log_level("+++ araLoader::Config"))
        self.assertEqual(lv.log_level("a.out: x.cc:1: Assertion `0' failed."),
                         "Error")

    def test_color_only_when_asked(self):
        line = "2026/12/16 14:47:28.962 0 EMD #EMD Error [ x ]"
        self.assertEqual(lv.color_log_line(line, False), line)
        self.assertTrue(lv.color_log_line(line, True).startswith("\x1b[1;91m"))
        info = "2026/12/16 14:47:28.962 0 EMD #EMD Info [ x ]"
        self.assertEqual(lv.color_log_line(info, True), info)

    def test_no_color_env(self):
        old = os.environ.get("NO_COLOR")
        os.environ["NO_COLOR"] = "1"
        try:
            self.assertFalse(lv.use_color("auto", io.StringIO()))
        finally:
            if old is None:
                del os.environ["NO_COLOR"]
            else:
                os.environ["NO_COLOR"] = old
        self.assertFalse(lv.use_color("auto", io.StringIO()))
        self.assertTrue(lv.use_color("always", io.StringIO()))


class BigTextTest(unittest.TestCase):
    def test_all_words_have_glyphs(self):
        for _, big, _, _ in list(lv.LEVELS.values()) + [lv.NO_DATA]:
            for ch in big:
                self.assertIn(ch, lv.FONT, big)
            self.assertEqual(len(lv.big_text(big)), 5)


@unittest.skipUnless(os.path.isfile(SAMPLE), "brak pliku " + SAMPLE)
class ReplayDumpTest(unittest.TestCase):
    def test_same_levels_same_order(self):
        expected = []
        with open(SAMPLE, newline="", encoding="utf-8") as fh:
            for rec in csv.DictReader(fh):
                if rec["kind"] == "warning":
                    expected.append(rec["level"])
        out = subprocess.run(
            [sys.executable, os.path.join(HERE, "fcw_live_view.py"),
             "replay", SAMPLE, "--dump"],
            check=True, capture_output=True, text=True).stdout
        got = [ln.split(",")[2] for ln in out.splitlines()
               if ln.startswith("warning,")]
        self.assertTrue(expected)
        self.assertEqual(got, expected)


if __name__ == "__main__":
    unittest.main()
