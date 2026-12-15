#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""Cele jakości FCW: format-check, format, cpplint, clang-tidy, analyze.

Właściciel: Build & Quality. Wywoływany przez cele CMake z
cmake/FcwQuality.cmake; można też uruchomić ręcznie.

Zasady:
- pliki zbieramy w chwili uruchomienia (nowe pliki są widoczne bez
  ponownej konfiguracji),
- kod generowany (ara-gen) pomijamy wzorcem --exclude, a katalogi ukryte
  i drzewa buildu CMake (z CMakeCache.txt) pomijamy zawsze,
- brak plików do sprawdzenia = sukces z komunikatem; gdy clang-tidy albo
  analyze mają 0 jednostek, komunikat to POMINIĘTE, nie OK (nic nie
  sprawdzono),
- analyze zawsze kompiluje z -O0 i bez sanitizerów, niezależnie od presetu:
  inaczej -fanalyzer przeocza część błędów (reports/static-analysis.md),
- brak narzędzia = błąd z instrukcją (nie ciche przejście).
"""

import argparse
import concurrent.futures
import json
import os
import re
import shlex
import subprocess
import sys

SOURCE_EXTS = (".cc", ".cpp", ".cxx")
HEADER_EXTS = (".h", ".hh", ".hpp")
INSTALL_HINT = (
    "Zainstaluj narzędzia z cmake/quality-tools-requirements.txt "
    "(venv: ~/OpenBot/Shared/fcw_tools/venv, dodaj jego bin/ do PATH) "
    "i skonfiguruj build ponownie."
)
MIN_GCC_ANALYZER = 10
# Flagi presetu, których analyze nie przekazuje do -fanalyzer: wynik ma nie
# zależeć od presetu. Przy -O1/-O2 i z -fsanitize=undefined analizator
# przeocza część błędów (próby w reports/static-analysis.md), więc zamiast
# nich dajemy zawsze -O0.
ANALYZER_DROPPED_FLAGS = ("-O", "-fsanitize", "-fno-sanitize")
# Reguły -fanalyzer, które zostają widoczne jako ostrzeżenia, ale nie psują
# celu analyze. Uzasadnienie w reports/static-analysis.md, sekcja 3.
#  - use-of-uninitialized-value: GCC 13 zgłasza ją fałszywie w poprawnym
#    kodzie zwracającym std::string lub std::unique_ptr, na każdym -O*.
ANALYZER_NON_BLOCKING = ("analyzer-use-of-uninitialized-value",)


def log(msg):
    print(f"[fcw-quality] {msg}", flush=True)


def log_skipped(name, dirs):
    log(f"{name}: POMINIĘTE: 0 jednostek (w compile_commands.json nie ma "
        "plików z " + ", ".join(dirs) + ")")


def rel(path, root):
    return os.path.relpath(os.path.abspath(path), root).replace(os.sep, "/")


def is_excluded(relpath, exclude_re):
    return exclude_re is not None and exclude_re.search(relpath) is not None


def collect_files(args, exts):
    files = []
    for d in args.dirs:
        base = os.path.join(args.source_dir, d)
        if not os.path.isdir(base):
            continue
        for root, dirnames, filenames in os.walk(base):
            # Pomijamy katalogi ukryte (np. .build/ i .run/ tworzone przez
            # build.sh SDK w apps/f0_smoke) i drzewa buildu CMake – to kod
            # cudzy lub wygenerowany, nie nasze źródła.
            dirnames[:] = sorted(
                d for d in dirnames
                if not d.startswith(".") and not os.path.isfile(
                    os.path.join(root, d, "CMakeCache.txt")))
            for name in sorted(filenames):
                if not name.endswith(exts):
                    continue
                path = os.path.join(root, name)
                if is_excluded(rel(path, args.source_dir), args.exclude_re):
                    continue
                files.append(path)
    return files


def require_tool(tool, name):
    if not tool or tool.endswith("-NOTFOUND") or not os.path.exists(tool):
        log(f"BŁĄD: nie znaleziono '{name}'. {INSTALL_HINT}")
        sys.exit(2)


def load_compdb(args):
    path = os.path.join(args.build_dir, "compile_commands.json")
    if not os.path.isfile(path):
        log(f"BŁĄD: brak {path}. Skonfiguruj build (CMAKE_EXPORT_COMPILE_COMMANDS).")
        sys.exit(2)
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def compdb_units(args, dirs):
    """Jednostki z compile_commands.json leżące w `dirs`, bez generowanych."""
    units = []
    prefixes = tuple(d.rstrip("/") + "/" for d in dirs)
    for entry in load_compdb(args):
        path = entry["file"]
        if not os.path.isabs(path):
            path = os.path.join(entry["directory"], path)
        relpath = rel(path, args.source_dir)
        if relpath.startswith("..") or not relpath.startswith(prefixes):
            continue
        if is_excluded(relpath, args.exclude_re):
            continue
        units.append((path, entry))
    return units


def run_parallel(cmds):
    """Uruchamia komendy równolegle; zwraca liczbę nieudanych."""
    failed = 0
    workers = max(1, os.cpu_count() or 1)
    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
        futures = {
            pool.submit(subprocess.run, cmd, stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT, text=True): cmd
            for cmd in cmds
        }
        for fut in concurrent.futures.as_completed(futures):
            res = fut.result()
            if res.stdout.strip():
                print(res.stdout.rstrip(), flush=True)
            if res.returncode != 0:
                failed += 1
    return failed


def cmd_format(args, check):
    require_tool(args.tool, "clang-format")
    files = collect_files(args, SOURCE_EXTS + HEADER_EXTS)
    name = "format-check" if check else "format"
    if not files:
        log(f"{name}: brak plików C++ w " + ", ".join(args.dirs) + " – OK")
        return 0
    base = [args.tool, "--style=file"]
    base += ["--dry-run", "--Werror"] if check else ["-i"]
    res = subprocess.run(base + files, check=False)
    log(f"{name}: {len(files)} plików, "
        f"{'OK' if res.returncode == 0 else 'BŁĘDY'}")
    return res.returncode


def cmd_cpplint(args):
    require_tool(args.tool, "cpplint")
    files = collect_files(args, SOURCE_EXTS + HEADER_EXTS)
    if not files:
        log("cpplint: brak plików C++ – OK")
        return 0
    res = subprocess.run([args.tool, "--quiet"] + files, check=False)
    log(f"cpplint: {len(files)} plików, "
        f"{'OK' if res.returncode == 0 else 'BŁĘDY'}")
    return res.returncode


def cmd_clang_tidy(args):
    require_tool(args.tool, "clang-tidy")
    units = compdb_units(args, args.dirs)
    if not units:
        log_skipped("clang-tidy", args.dirs)
        return 0
    cmds = [[args.tool, "-p", args.build_dir, "--quiet",
             # compile_commands.json jest z GCC: flagi ostrzeżeń nieznane
             # clangowi nie mogą zatrzymać analizy (nie wyłącza to żadnej
             # reguły clang-tidy).
             "--extra-arg=-Wno-unknown-warning-option",
             path] for path, _ in units]
    failed = run_parallel(cmds)
    log(f"clang-tidy: {len(units)} jednostek, nieudanych: {failed}")
    return 1 if failed else 0


def compiler_args(entry):
    if "arguments" in entry:
        return list(entry["arguments"])
    return shlex.split(entry["command"])


def gcc_major(compiler):
    try:
        out = subprocess.run([compiler, "-dumpfullversion", "-dumpversion"],
                             stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                             text=True, check=True).stdout.strip()
        ident = subprocess.run([compiler, "--version"], stdout=subprocess.PIPE,
                               stderr=subprocess.DEVNULL, text=True,
                               check=True).stdout
    except (OSError, subprocess.CalledProcessError):
        return None
    if "clang" in ident.lower():
        return None
    return int(out.split(".")[0])


def cmd_analyze(args):
    units = compdb_units(args, args.analyze_dirs)
    if not units:
        log_skipped("analyze", args.analyze_dirs)
        return 0
    cmds = []
    for path, entry in units:
        argv = compiler_args(entry)
        major = gcc_major(argv[0])
        if major is None or major < MIN_GCC_ANALYZER:
            log(f"BŁĄD: -fanalyzer wymaga GCC >= {MIN_GCC_ANALYZER}, "
                f"kompilator: {argv[0]} (GCC {major}). Toolchain CAPI ma "
                "GCC 9.4 – analizę uruchamiamy na hoście.")
            return 2
        out = []
        skip = False
        for a in argv:
            if skip:
                skip = False
                continue
            if a == "-o":
                skip = True
                continue
            if a.startswith("-o") and len(a) > 2:
                continue
            if a.startswith(ANALYZER_DROPPED_FLAGS):
                continue
            out.append(a)
        out += ["-O0", "-fanalyzer", "-o", os.devnull]
        out += [f"-Wno-error={w}" for w in ANALYZER_NON_BLOCKING]
        cmds.append(["sh", "-c", f"cd {shlex.quote(entry['directory'])} && "
                     + " ".join(shlex.quote(a) for a in out)])
    failed = run_parallel(cmds)
    log(f"analyze: {len(units)} jednostek, nieudanych: {failed}")
    return 1 if failed else 0


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--source-dir", required=True)
    p.add_argument("--build-dir", required=True)
    p.add_argument("--dirs", nargs="+", required=True)
    p.add_argument("--exclude", default="")
    sub = p.add_subparsers(dest="cmd", required=True)
    for name in ("format-check", "format", "cpplint", "clang-tidy"):
        sp = sub.add_parser(name)
        sp.add_argument("--tool", default="")
    sa = sub.add_parser("analyze")
    sa.add_argument("--analyze-dirs", nargs="+", default=["libs", "apps"])
    args = p.parse_args()

    args.source_dir = os.path.abspath(args.source_dir)
    args.build_dir = os.path.abspath(args.build_dir)
    args.exclude_re = re.compile(args.exclude) if args.exclude else None

    if args.cmd == "format-check":
        return cmd_format(args, check=True)
    if args.cmd == "format":
        return cmd_format(args, check=False)
    if args.cmd == "cpplint":
        return cmd_cpplint(args)
    if args.cmd == "clang-tidy":
        return cmd_clang_tidy(args)
    return cmd_analyze(args)


if __name__ == "__main__":
    sys.exit(main())
