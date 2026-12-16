# Copyright 2026 Borys Strzeboński, Konrad Sawina

"""Próby ekstrakcji ze spreparowanych komunikatów w formacie Machine1."""
from contextlib import redirect_stderr, redirect_stdout
import io
from pathlib import Path
import tempfile
import unittest

from evaluate import (CLOCK_FIELDS, EVENT_FIELDS, MS, TIMEOUT_FIELDS, TRACE_FIELDS,
                      rows)
from extract_logs import extract, main, wall_ns


class ExtractLogsTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.directory = Path(directory.name)
        self.log = self.directory / "ara_loader.log"

    def run_extract(self, *args):
        with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
            return main([str(self.log), str(self.directory), "--utc-offset", "+0100",
                         *map(str, args)])

    def test_publications_and_bounds(self):
        self.log.write_text(
            "2026/12/16 12:00:00.001 1 FCWC FCWC Debug [ Publikacja: przyczyna= lista "
            "lista_ns=123 source_ns= 123 przyjeto_ns=124 przed_ns=125 po_ns=126 "
            "poziom= 1 wynik= ok ]\n"
            "2026/12/16 12:00:00.002 2 FCWC FCWC Debug [ Publikacja: przyczyna=odrzucona "
            "lista_ns= 1000123 source_ns=123 przyjeto_ns= 124 przed_ns=1000125 "
            "po_ns=1000126 poziom=1 wynik=blad ]\n"
            "2026/12/16 12:00:00.151 3 FCWC FCWC Debug [ Publikacja: przyczyna=timeout "
            "lista_ns=0 source_ns=123 przyjeto_ns=124 przed_ns=150000125 "
            "po_ns=150000126 poziom=3 wynik=ok ]\n"
            "2026/12/16 12:00:00.201 4 FCWC FCWC Debug [ Publikacja: przyczyna=okresowa "
            "lista_ns=0 source_ns=123 przyjeto_ns=124 przed_ns=200000125 "
            "po_ns=200000126 poziom=3 wynik=ok ]\n", encoding="utf-8")
        self.assertEqual(self.run_extract("--max-log-lag-ns", MS), 0)
        updates = rows(self.directory / "updates.csv", TRACE_FIELDS)
        self.assertEqual([row["cause"] for row in updates],
                         ["lista", "odrzucona", "timeout", "okresowa"])
        self.assertEqual(updates[1]["result"], "blad")
        self.assertEqual(updates[1]["list_timestamp_ns"], "1000123")
        times = rows(self.directory / "timeout.csv", TIMEOUT_FIELDS)
        self.assertEqual(times, [dict(zip(TIMEOUT_FIELDS,
                                         ("123", "124", "150000125", "150000126")))])
        clock = rows(self.directory / "clock.csv", CLOCK_FIELDS)[0]
        offset = wall_ns("2026/12/16 12:00:00.001", "+0100") - 126
        self.assertEqual((int(clock["offset_min_ns"]), int(clock["offset_max_ns"])),
                         (offset - MS, offset + MS - 1))
        self.assertEqual(self.run_extract(), 0)
        self.assertEqual(rows(self.directory / "clock.csv", CLOCK_FIELDS), [])

    def test_events_with_glued_records_and_operator_log(self):
        self.log.write_text(
            "2026/12/16 12:00:00.010 1 EMD #EMD Info [ Process radar_provider_process "
            "{ 42 } Enter Starting State. ]2026/12/16 12:00:00.011 5 SMD #CMG Info [ Inne ]"
            "2026/12/16 12:00:00.012 1 RADP RADP Error [ Blad scenariusza: "
            "/tmp/scenario.csv wiersz: 2 Niepoprawny naglowek scenariusza ]\n"
            "2026/12/16 12:00:00.013 2 EMD #EMD Info [ radar_provider_process "
            "{ 42 } Terminated with exit code { 1 }. ]\n"
            "2026/12/16 12:00:01.014 3 EMD #EMD Info [ Process radar_provider_process "
            "{ 43 } Enter Starting State. ]\n"
            "2026/12/16 12:00:01.015 4 EMD #EMD Info [ radar_provider_process "
            "{ 43 } Report Running ]\n"
            "2026/12/16 12:00:01.016 5 EMD #EMD Info [ FunctionGroup "
            "{ /FunctionGroups/Fcw/FunctionGroupsSet/FcwGroup } change to Running state ]\n"
            "2026/12/16 12:00:01.100 2 FCWC FCWC Warn [ Wejscie w degradacje, "
            "brak poprawnej ObjectList od ms: 150 ]\n"
            "2026/12/16 12:00:01.200 3 FCWC FCWC Warn [ Koniec degradacji ]\n"
            "2026/12/16 12:00:02.500 2 RADP RADP Debug [ Cykl, ramka: 80 obiektow: 1 ]\n"
            "2026/12/16 12:00:02.500 3 RADP RADP Info [ Koniec scenariusza, ramek: 80 ]\n"
            "2026/12/16 12:00:03.005 6 EMD #EMD Info [ radar_provider_process "
            "{ 43 } Terminated by signal { 9 }. ]\n", encoding="utf-8")
        _, events = extract(self.log, "+0100")
        self.assertEqual([(k, v) for k, _, _, _, v in events],
                         [("start", ""), ("error", "2"), ("exit", "1"), ("start", ""),
                          ("running", ""), ("group", "Running"), ("degraded", ""),
                          ("recovered", ""), ("frame_sent", "80"), ("eof", "80"),
                          ("exit", "SIGKILL")])
        self.assertEqual(events[1][3], 42)
        self.assertEqual(events[-1][3], 43)
        operator = self.directory / "operator.csv"
        before_exit = wall_ns("2026/12/16 12:00:03.004", "+0100")
        operator.write_text("kind,ns,app,pid,value\n"
                            f"signal,{before_exit},radar_provider,43,SIGKILL\n",
                            encoding="utf-8")
        self.assertEqual(self.run_extract("--operator-events", operator), 0)
        records = rows(self.directory / "events.csv", EVENT_FIELDS)
        self.assertEqual([row["kind"] for row in records[-4:-2]], ["frame_sent", "eof"])
        self.assertEqual([row["kind"] for row in records[-2:]], ["signal", "exit"])

    def test_malformed_trace_and_inconsistent_clock_are_inconclusive(self):
        prefix = "2026/12/16 12:00:00.001 1 FCWC FCWC Debug [ Publikacja: "
        self.log.write_text(prefix + "przyczyna=lista ]\n", encoding="utf-8")
        self.assertEqual(self.run_extract(), 2)
        payload = ("przyczyna=lista lista_ns=123 source_ns=123 przyjeto_ns=124 "
                   "przed_ns=125 po_ns=126 poziom=1 wynik=ok ]\n")
        self.log.write_text(prefix + payload + prefix.replace(".001", ".004") + payload,
                            encoding="utf-8")
        self.assertEqual(self.run_extract("--max-log-lag-ns", MS), 2)


if __name__ == "__main__":
    unittest.main()
