#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""Cele jakości FCW: format-check, format, cpplint, no-exceptions,
clang-tidy, analyze, no-skipped-tests.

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
- brak narzędzia = błąd z instrukcją (nie ciche przejście),
- kod z ara:: (--capi-dirs) budujemy w kontenerze CAPI, a analizujemy na
  hoście (D-010): clang-tidy i analyze szukają w repo compile_commands.json
  z buildu w kontenerze (ścieżki z --capi-repo-prefix), przepisują ścieżki
  repo i sysrootu SDK na hosta i dokładają te jednostki do analizy. Plik
  .cc z --capi-dirs, którego nie ma w takiej bazie, to błąd (nie
  POMINIĘTE): bramka nie może przejść, gdy nic nie sprawdziła. Tak samo
  --capi-tidy-dirs (odbiorca testowy), ale tylko w clang-tidy,
- no-exceptions (REQ-17) czyta tekst plików, nie bazę kompilacji: działa
  tak samo dla kodu z ara:: i bez, także przed buildem w kontenerze,
- no-skipped-tests czyta wynik ostatniego ctest --preset (JUnit): test
  pominięty albo wyłączony to błąd, bo CTest sam kończy się wtedy kodem 0.
"""

import argparse
import concurrent.futures
import json
import os
import re
import resource
import shlex
import shutil
import signal
import subprocess
import sys
import xml.etree.ElementTree as ET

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
# clang-tidy dla jednostek z CAPI: rapidjson z SDK (rapidjson/document.h:319,
# przypisanie do pola const w nieużytym szablonie) nie parsuje się w clang
# bez tej flagi (próba F0-13). Nie wyłącza żadnej reguły, ale nieużyte
# szablony nie są wtedy w pełni sprawdzane – dlatego tylko dla CAPI.
CAPI_TIDY_EXTRA_ARGS = ("-fdelayed-template-parsing",)
# Flagi -fanalyzer dla każdej jednostki (próby F2-10b):
#  - budżet grafu całego pliku (domyślnie 5 stanów na węzeł). Po przekroczeniu
#    GCC kończy analizę, a ostrzeżenie o tym ginie, gdy wypada w nagłówku
#    systemowym. Kod z std::vector i Result potrzebuje więcej niż 5.
#  - domyślnie GCC porzuca ścieżkę po pierwszym zgłoszeniu, także po fałszywym
#    use-of-uninitialized-value, i nie widzi błędów dalej w funkcji.
ANALYZER_FLAGS = ("--param=analyzer-bb-explosion-factor=20",
                  "-fno-analyzer-suppress-followups")
# Bezpiecznik hosta dla analyze: limit pamięci i czasu na jednostkę.
# Przekroczenie = analiza jednostki nieskuteczna (jawnie w logu).
ANALYZE_MEM_LIMIT = 4 * 1024 ** 3
# GCC zgłasza brak pamięci na trzy sposoby, zależnie od miejsca alokacji. Inny
# wewnętrzny błąd kompilatora nadal zatrzymuje bramkę.
RESOURCE_ABORT = ("cc1plus: out of memory", "Killed signal terminated",
                  "terminate called after throwing an instance of "
                  "'std::bad_alloc'")
# Najdłuższa jednostka, która kończy się sama, trwa ok. 90 s bez obciążenia.
ANALYZE_TIMEOUT_S = 300
# Kanarek: do każdej jednostki dołączamy (-include) funkcję ze znanym
# wyciekiem. GCC analizuje go na końcu, więc brak zgłoszenia znaczy, że
# przerwał analizę pliku przed czasem (D-017) i wynik OK nic nie znaczy.
# Kanarek wykryty nie znaczy, że analiza jest pełna: GCC pomija część ścieżek
# (reports/static-analysis.md). Zgłoszenie kanarka to ostrzeżenie (pragma),
# nie błąd; z logu je wycinamy.
CANARY_NAME = "fcw_analyzer_canary.h"
CANARY_SOURCE = """\
// Plik tymczasowy bramki analyze (cmake/fcw_quality.py). Nie edytować.
#pragma GCC diagnostic push
#pragma GCC diagnostic warning "-Wanalyzer-malloc-leak"
#include <cstdlib>
namespace fcw_analyzer_canary {
inline void* CanaryAlloc() { return std::malloc(1); }
void CanaryLeak();
void CanaryLeak() { void* leaked = CanaryAlloc(); (void)leaked; }
}  // namespace fcw_analyzer_canary
#pragma GCC diagnostic pop
"""
# REQ-17: nazwy zabronione w naszym kodzie i co napisać zamiast nich. Całe
# identyfikatory, więc np. ThrowAsException przechodzi, a stoi bez std::
# (using albo ADL) nie. Kompilator tego nie pilnuje w kodzie z CAPI: nagłówki
# SDK używają wyjątków, więc nie ma tam -fno-exceptions. -fno-exceptions nie
# zatrzymuje też funkcji standardowych, które rzucają same.
_USE_RESULT = "zwróć ara::core::Result albo fcw::core::Expected"
_USE_STRTO = ("użyj std::{} i sprawdź errno, wskaźnik końca i zakres, a błąd "
              "zwróć jako ara::core::Result albo fcw::core::Expected")
FORBIDDEN_EXCEPTION_NAMES = {
    "throw": _USE_RESULT,
    "try": _USE_RESULT,
    "catch": _USE_RESULT,
    "rethrow_exception": _USE_RESULT,
    "throw_with_nested": _USE_RESULT,
    "ValueOrThrow": "sprawdź HasValue(), potem użyj Value() albo Error()",
    "stoi": _USE_STRTO.format("strtol"),
    "stol": _USE_STRTO.format("strtol"),
    "stoll": _USE_STRTO.format("strtoll"),
    "stoul": _USE_STRTO.format("strtoul"),
    "stoull": _USE_STRTO.format("strtoull"),
    "stof": _USE_STRTO.format("strtof"),
    "stod": _USE_STRTO.format("strtod"),
    "stold": _USE_STRTO.format("strtold"),
}
_USE_INDEX = ("sprawdź indeks względem size() i użyj operatora [], a w mapie "
              "użyj find()")
# .at( i ->at( szukamy bez znajomości typu: nasza własna metoda at() też
# byłaby błędem (decyzja w F2-10a: takiej nie mamy).
FORBIDDEN_EXCEPTION_RE = re.compile(
    r"\b(?P<name>" + "|".join(FORBIDDEN_EXCEPTION_NAMES) + r")\b"
    r"|(?:\.|->)\s*(?P<at>at)\s*\(")
# Kolejność ma znaczenie: literał surowy i komentarze przed zwykłymi
# napisami. Liczba jest osobno, żeby separator cyfr (1'000) nie otworzył
# literału znakowego. Niedomknięty napis kończy się z końcem wiersza.
CPP_TOKEN_RE = re.compile(
    r"""
      (?P<raw>\b(?:u8|[uUL])?R"(?P<delim>[^()\\\s]{0,16})\(
          .*?(?:\)(?P=delim)"|\Z))
    | (?P<line_comment>//(?:\\\r?\n|[^\n])*)
    | (?P<block_comment>/\*.*?(?:\*/|\Z))
    | (?P<string>"(?:\\\r?\n|\\.|[^"\\\n])*(?:"|(?=\n)|\Z))
    | (?P<number>\.?[0-9](?:[eEpP][+-]|'[0-9A-Za-z_]|[0-9A-Za-z_.])*)
    | (?P<char>'(?:\\\r?\n|\\.|[^'\\\n])*(?:'|(?=\n)|\Z))
    | (?P<word>[A-Za-z_][A-Za-z0-9_]*)
    """, re.VERBOSE | re.DOTALL)
CAPI_BUILD_HINT = (
    "Zbuduj kod z CAPI w kontenerze z eksportem compile_commands.json "
    "(cmake/FcwCapi.cmake; komenda w reports/build.md, „Tryb z CAPI”) "
    "i uruchom bramkę ponownie."
)
# Odbiorca testowy ma osobny projekt CMake, więc i osobny build (D-043).
CAPI_TIDY_BUILD_HINT = (
    "Zbuduj odbiorcę testowego w kontenerze i uruchom bramkę ponownie. "
    "Komenda (w katalogu repo):\n"
    "flock build/container.lock devcontainer exec "
    "--workspace-folder ~/merit/capi bash -lc 'cd /workspaces/fcw && "
    "cmake -S tests/integration -B build/capi-test-receiver "
    "-DCMAKE_TOOLCHAIN_FILE=\"$SDK_INST_DIR/toolchain/toolchain.cmake\" "
    "-DFCW_WERROR=ON && cmake --build build/capi-test-receiver "
    "--target fcw_test_receiver -- -j2'"
)


def log(msg):
    print(f"[fcw-quality] {msg}", flush=True)


def log_skipped(name, dirs):
    log(f"{name}: POMINIĘTE: 0 jednostek (w compile_commands.json nie ma "
        "plików z " + ", ".join(dirs) + ")")


def rel(path, root):
    return os.path.relpath(os.path.abspath(path), root).replace(os.sep, "/")


def is_excluded(relpath, exclude_re):
    return exclude_re is not None and exclude_re.search(relpath) is not None


def collect_files(args, exts, dirs=None):
    files = []
    for d in (args.dirs if dirs is None else dirs):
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


class CapiError(Exception):
    """Bramka CAPI nie może rzetelnie sprawdzić kodu z ara::."""


def path_re(prefix):
    # Prefiks ścieżki tylko jako cały komponent (/workspaces/fcw, nie
    # /workspaces/fcw2).
    return re.compile(re.escape(prefix.rstrip("/")) + r"(?=/|$)")


def find_capi_compdbs(args):
    """compile_commands.json w repo pochodzące z buildu w kontenerze."""
    marker = path_re(args.capi_repo_prefix)
    found = []
    for root, dirnames, filenames in os.walk(args.source_dir):
        dirnames[:] = sorted(d for d in dirnames if d != ".git")
        if "compile_commands.json" not in filenames:
            continue
        path = os.path.join(root, "compile_commands.json")
        try:
            with open(path, encoding="utf-8") as f:
                entries = json.load(f)
        except (OSError, ValueError) as e:
            raise CapiError(f"nie da się odczytać {path}: {e}") from e
        if any(marker.match(e.get("directory", "")) or
               marker.match(e.get("file", "")) for e in entries):
            found.append((os.path.getmtime(path), path, entries))
    # Najnowsza baza pierwsza: przy powtórzonym pliku wygrywa świeższy build.
    found.sort(key=lambda t: t[0], reverse=True)
    return found


def rewrite_capi_entry(args, entry, db_path):
    """Przepisuje jednostkę z kontenera na ścieżki hosta."""
    maps = [(path_re(args.capi_repo_prefix), args.source_dir)]
    if args.capi_sysroot_map:
        old, new = args.capi_sysroot_map.split("=", 1)
        maps.append((path_re(old), os.path.expanduser(new).rstrip("/")))
        host_sysroot = os.path.expanduser(new).rstrip("/")
        # Katalog domowy kontenera (/home/vscode/), w nim jest SDK. Ścieżka
        # z niego po przepisaniu = coś spoza repo i sysrootu, czego host nie
        # ma (np. inny katalog SDK).
        container_root = "/" + "/".join(old.strip("/").split("/")[:2]) + "/"
    else:
        host_sysroot = None
        container_root = None

    def fix(text):
        for regex, new in maps:
            text = regex.sub(lambda _m, n=new: n, text)
        return text

    argv = [fix(a) for a in compiler_args(entry)]
    argv[0] = args.host_cxx
    out = []
    i = 0
    while i < len(argv):
        a = argv[i]
        inc = None
        if a == "-I" and i + 1 < len(argv):
            inc = argv[i + 1]
            i += 1
        elif a.startswith("-I"):
            inc = a[2:]
        if inc is not None:
            # Sysroot SDK zawsze jako systemowy (toolchain daje zwykłe -I).
            if host_sysroot and (inc == host_sysroot or
                                 inc.startswith(host_sysroot + "/")):
                out += ["-isystem", inc]
            else:
                out.append("-I" + inc)
        else:
            out.append(a)
        i += 1

    leftovers = [a for a in out
                 if path_re(args.capi_repo_prefix).search(a) or
                 (container_root and container_root in a)]
    if leftovers:
        raise CapiError(f"{db_path}: nieprzepisane ścieżki kontenera: "
                        + " ".join(leftovers[:3]))
    for flag, value in zip(out, out[1:] + [""]):
        d = None
        if flag == "-isystem":
            d = value
        elif flag.startswith("-I") and len(flag) > 2:
            d = flag[2:]
        if d is not None and not os.path.isdir(d):
            raise CapiError(f"{db_path}: brak na hoście katalogu nagłówków "
                            f"{d}. Sysroot SDK: FCW_CAPI_HOST_SYSROOT; kod "
                            "ara-gen: przebuduj w kontenerze.")
    directory = fix(entry["directory"])
    path = fix(entry["file"])
    if not os.path.isabs(path):
        path = os.path.join(directory, path)
    return {"directory": directory, "file": os.path.normpath(path),
            "arguments": out}


def capi_units(args, tidy_dirs=()):
    """Jednostki z --capi-dirs i tidy_dirs z buildu CAPI, z kontrolą pokrycia.

    Zwraca (units, compdb_dir). Rzuca CapiError, gdy kod z ara:: istnieje,
    a bramka nie może go sprawdzić.
    """
    dirs = list(args.capi_dirs) + list(tidy_dirs)
    if not dirs:
        return [], None
    prefixes = tuple(d.rstrip("/") + "/" for d in dirs)
    tidy_prefixes = tuple(d.rstrip("/") + "/" for d in tidy_dirs)

    def hint(files):
        # Pusta krotka w startswith() daje False.
        test = [f for f in files if f.startswith(tidy_prefixes)]
        return " ".join(([CAPI_BUILD_HINT] if len(test) < len(files) else [])
                        + ([CAPI_TIDY_BUILD_HINT] if test else []))

    chosen = {}
    used_dbs = set()
    for _, db_path, entries in find_capi_compdbs(args):
        for entry in entries:
            new = rewrite_capi_entry(args, entry, db_path)
            relpath = rel(new["file"], args.source_dir)
            if not relpath.startswith(prefixes):
                continue
            if is_excluded(relpath, args.exclude_re):
                continue
            # Ten sam plik w kilku celach (np. wariant *_strict z gen/ przez
            # zwykłe -I): bierzemy wariant z gen/ jako -isystem, tak jak
            # kompiluje się exe.
            strict = any(a.startswith("-I") and "/gen/" in a
                         for a in new["arguments"])
            key = new["file"]
            if key in chosen and (chosen[key][0] <= strict):
                continue
            chosen[key] = (strict, new)
            used_dbs.add(rel(db_path, args.source_dir))

    stale = sorted(rel(f, args.source_dir) for f in chosen
                   if not os.path.isfile(f))
    if stale:
        raise CapiError("w compile_commands.json z buildu CAPI są pliki, "
                        "których nie ma w repo: " + ", ".join(stale)
                        + ". " + hint(stale))
    sources = collect_files(args, SOURCE_EXTS, dirs=dirs)
    missing = sorted(rel(f, args.source_dir) for f in sources
                     if os.path.normpath(f) not in chosen)
    if missing:
        raise CapiError(
            f"{len(missing)} plików .cc z kodem z CAPI nie ma w "
            "compile_commands.json z buildu w kontenerze, więc bramka ich nie "
            "sprawdzi: " + ", ".join(missing) + ". " + hint(missing))
    if not chosen:
        log("CAPI: POMINIĘTE: 0 jednostek, 0 plików .cc w "
            + ", ".join(dirs))
        return [], None

    compdb_dir = os.path.join(args.build_dir, "capi")
    os.makedirs(compdb_dir, exist_ok=True)
    entries = [chosen[k][1] for k in sorted(chosen)]
    with open(os.path.join(compdb_dir, "compile_commands.json"), "w",
              encoding="utf-8") as f:
        json.dump(entries, f, indent=2)
    log("CAPI: " + str(len(entries)) + " jednostek z "
        + ", ".join(sorted(used_dbs)) + " -> "
        + rel(os.path.join(compdb_dir, "compile_commands.json"),
              args.source_dir))
    return [(e["file"], e) for e in entries], compdb_dir


def capi_units_or_fail(args, name, tidy_dirs=()):
    try:
        return capi_units(args, tidy_dirs)
    except CapiError as e:
        log(f"{name}: BŁĄD (kod z CAPI): {e}")
        return None, None


def _run_limited(cmd, mem_limit, timeout):
    def preexec():
        if mem_limit:
            resource.setrlimit(resource.RLIMIT_AS, (mem_limit, mem_limit))
    # Własna grupa procesów: po przekroczeniu czasu zabijamy też cc1plus,
    # nie tylko powłokę.
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True,
                            start_new_session=True,
                            preexec_fn=preexec if mem_limit else None)
    try:
        out, _ = proc.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        os.killpg(proc.pid, signal.SIGKILL)
        out, _ = proc.communicate()
        out += (f"\n[fcw-quality] BŁĄD: przekroczony limit czasu {timeout} s"
                f": {cmd[-1][-200:]}")
        return subprocess.CompletedProcess(cmd, 124, out)
    return subprocess.CompletedProcess(cmd, proc.returncode, out)


def run_parallel(cmds, mem_limit=None, timeout=None, post=None):
    """Uruchamia komendy równolegle; zwraca liczbę nieudanych.

    post(cmd, res) -> (tekst do wypisania, czy_błąd); domyślnie całe
    wyjście i kod wyjścia != 0.
    """
    failed = 0
    workers = max(1, os.cpu_count() or 1)
    if mem_limit:
        # Nie więcej procesów, niż zmieści się w pamięci z limitem każdego.
        total = os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES")
        workers = max(1, min(workers, total // mem_limit))
    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
        futures = {
            pool.submit(_run_limited, cmd, mem_limit, timeout): cmd
            for cmd in cmds
        }
        for fut in concurrent.futures.as_completed(futures):
            res = fut.result()
            if post:
                text, bad = post(futures[fut], res)
            else:
                text, bad = res.stdout, res.returncode != 0
            if text.strip():
                print(text.rstrip(), flush=True)
            if bad:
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


def find_exception_words(text):
    """Zwraca [(wiersz, nazwa, co zamiast)] poza komentarzami i literałami."""
    def blank(m):
        if m.lastgroup in ("word", "number"):
            return m.group()
        # Spacje zamiast treści; znaki nowego wiersza zostają, żeby numery
        # wierszy się zgadzały.
        return re.sub(r"[^\n]", " ", m.group())

    code = CPP_TOKEN_RE.sub(blank, text)
    found = []
    for m in FORBIDDEN_EXCEPTION_RE.finditer(code):
        name = m.group("name")
        pos = m.start("name") if name else m.start("at")
        found.append((code.count("\n", 0, pos) + 1, name or ".at()",
                      FORBIDDEN_EXCEPTION_NAMES[name] if name
                      else _USE_INDEX))
    return found


def cmd_no_exceptions(args):
    files = collect_files(args, SOURCE_EXTS + HEADER_EXTS,
                          dirs=args.exception_dirs)
    if not files:
        log("no-exceptions: brak plików C++ w "
            + ", ".join(args.exception_dirs) + " – OK")
        return 0
    hits = 0
    for path in files:
        with open(path, encoding="utf-8", errors="replace") as f:
            text = f.read()
        for line, name, instead in find_exception_words(text):
            hits += 1
            print(f"{path}:{line}: error: '{name}' jest zabronione w "
                  f"apps/ i libs/ (REQ-17); {instead} [fcw-no-exceptions]",
                  flush=True)
    log(f"no-exceptions: {len(files)} plików, "
        f"{'OK' if not hits else f'BŁĘDY: {hits}'}")
    return 1 if hits else 0


def cmd_no_skipped_tests(args):
    try:
        cases = list(ET.parse(args.junit).getroot().iter("testcase"))
    except (OSError, ET.ParseError) as e:
        log(f"no-skipped-tests: BŁĄD: brak wyniku testów ({e}). Uruchom "
            "najpierw ctest --preset <preset>.")
        return 1
    # CTest: run = przeszedł, fail = nie przeszedł, reszta (notrun,
    # disabled) = nie działał.
    idle = [c for c in cases if c.get("status") not in ("run", "fail")]
    for case in idle:
        # GoogleTest podaje powód w wierszu po „plik:wiersz: Skipped”.
        reason = re.search(r": Skipped\n(.+)",
                           case.findtext("system-out") or "")
        log(f"BŁĄD: test NIE DZIAŁAŁ: {case.get('name')}"
            + (f" – {reason.group(1).strip()}" if reason else ""))
    failed = sum(c.get("status") == "fail" for c in cases)
    log(f"no-skipped-tests: {len(cases)} testów, nieudanych: {failed}, "
        f"pominiętych: {len(idle)}"
        + ("" if cases else " – BŁĄD: nie uruchomiono żadnego testu"))
    return 1 if idle or failed or not cases else 0


def cmd_clang_tidy(args):
    require_tool(args.tool, "clang-tidy")
    units = compdb_units(args, args.dirs)
    cunits, capi_dir = capi_units_or_fail(args, "clang-tidy",
                                          args.capi_tidy_dirs)
    if cunits is None:
        return 1
    if args.capi_tidy_dirs:
        prefixes = tuple(d.rstrip("/") + "/" for d in args.capi_tidy_dirs)
        files = [rel(path, args.source_dir) for path, _ in cunits]
        log("clang-tidy: kod testowy z CAPI: "
            + (", ".join(f for f in files if f.startswith(prefixes))
               or "brak plików .cc"))
    if not units and not cunits:
        log_skipped("clang-tidy", args.dirs)
        return 0
    # compile_commands.json jest z GCC: flagi ostrzeżeń nieznane clangowi
    # nie mogą zatrzymać analizy (nie wyłącza to żadnej reguły clang-tidy).
    base = [args.tool, "--quiet", "--extra-arg=-Wno-unknown-warning-option"]
    cmds = [base + ["-p", args.build_dir, path] for path, _ in units]
    capi_extra = [f"--extra-arg={a}" for a in CAPI_TIDY_EXTRA_ARGS]
    cmds += [base + capi_extra + ["-p", capi_dir, path]
             for path, _ in cunits]
    failed = run_parallel(cmds)
    log(f"clang-tidy: {len(units) + len(cunits)} jednostek "
        f"(host: {len(units)}, CAPI: {len(cunits)}), nieudanych: {failed}")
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
    cunits, _ = capi_units_or_fail(args, "analyze")
    if cunits is None:
        return 1
    if not units and not cunits:
        log_skipped("analyze", args.analyze_dirs)
        return 0
    canary = os.path.join(args.build_dir, CANARY_NAME)
    os.makedirs(args.build_dir, exist_ok=True)
    with open(canary, "w", encoding="utf-8") as f:
        f.write(CANARY_SOURCE)
    cmds = []
    unit_of = {}
    for path, entry in units + cunits:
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
        out += list(ANALYZER_FLAGS)
        out += ["-include", canary]
        cmd = ["sh", "-c", f"cd {shlex.quote(entry['directory'])} && "
               + " ".join(shlex.quote(a) for a in out)]
        cmds.append(cmd)
        unit_of[id(cmd)] = rel(path, args.source_dir)

    blind = []

    def post(cmd, res):
        text, seen = strip_canary(res.stdout, canary)
        unit = unit_of[id(cmd)]
        if res.returncode == 0:
            if not seen:
                blind.append(unit)
            return text, False
        # Limit pamięci lub czasu: analiza przerwana. To ta sama sytuacja co
        # brak kanarka (jawnie w logu), nie wada kodu. Błąd wypisany przed
        # przerwaniem nadal zatrzymuje bramkę.
        aborted = (res.returncode == 124
                   or any(m in text for m in RESOURCE_ABORT))
        if aborted and ": error:" not in text:
            blind.append(unit + " (limit pamięci/czasu)")
            return text, False
        return text, True

    failed = run_parallel(cmds, mem_limit=ANALYZE_MEM_LIMIT,
                          timeout=ANALYZE_TIMEOUT_S, post=post)
    if blind:
        log(f"analyze: UWAGA: analiza NIESKUTECZNA w {len(blind)} "
            "jednostkach (-fanalyzer nie zgłosił kanarka, więc nie sprawdził "
            "całego pliku; D-017, reports/static-analysis.md): "
            + ", ".join(sorted(blind)))
    log(f"analyze: {len(units) + len(cunits)} jednostek "
        f"(host: {len(units)}, CAPI: {len(cunits)}), nieudanych: {failed}, "
        f"skutecznych: {len(units) + len(cunits) - failed - len(blind)}, "
        f"nieskutecznych: {len(blind)}")
    return 1 if failed else 0


def strip_canary(output, canary):
    """Wycina z wyjścia GCC diagnostykę kanarka; zwraca (tekst, czy_był)."""
    seen = False
    kept = []
    skipping = False
    for line in output.splitlines():
        if line.startswith(canary):
            skipping = True
            if "-Wanalyzer-malloc-leak" in line:
                seen = True
            continue
        if skipping and (line.startswith((" ", "\t")) or not line.strip()):
            continue
        skipping = False
        kept.append(line)
    return "\n".join(kept), seen


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--source-dir", required=True)
    p.add_argument("--build-dir", required=True)
    p.add_argument("--dirs", nargs="+", required=True)
    p.add_argument("--exclude", default="")
    sub = p.add_subparsers(dest="cmd", required=True)
    for name in ("format-check", "format", "cpplint"):
        sp = sub.add_parser(name)
        sp.add_argument("--tool", default="")
    sn = sub.add_parser("no-exceptions")
    sn.add_argument("--exception-dirs", nargs="+", default=["libs", "apps"])
    ss = sub.add_parser("no-skipped-tests")
    ss.add_argument("--junit", required=True)
    st = sub.add_parser("clang-tidy")
    st.add_argument("--tool", default="")
    # Tylko clang-tidy: -fanalyzer kończy się na tym kodzie limitem pamięci.
    st.add_argument("--capi-tidy-dirs", nargs="*", default=[])
    sa = sub.add_parser("analyze")
    sa.add_argument("--analyze-dirs", nargs="+", default=["libs", "apps"])
    for sp in (st, sa):
        sp.add_argument("--capi-dirs", nargs="*", default=[])
        sp.add_argument("--capi-repo-prefix", default="/workspaces/fcw")
        sp.add_argument("--capi-sysroot-map", default="",
                        help="SYSROOT_W_KONTENERZE=SYSROOT_NA_HOŚCIE")
        sp.add_argument("--host-cxx", default="g++")
    args = p.parse_args()

    args.source_dir = os.path.abspath(args.source_dir)
    args.build_dir = os.path.abspath(args.build_dir)
    args.exclude_re = re.compile(args.exclude) if args.exclude else None
    if hasattr(args, "host_cxx"):
        args.host_cxx = shutil.which(args.host_cxx) or args.host_cxx

    if args.cmd == "format-check":
        return cmd_format(args, check=True)
    if args.cmd == "format":
        return cmd_format(args, check=False)
    if args.cmd == "cpplint":
        return cmd_cpplint(args)
    if args.cmd == "no-exceptions":
        return cmd_no_exceptions(args)
    if args.cmd == "no-skipped-tests":
        return cmd_no_skipped_tests(args)
    if args.cmd == "clang-tidy":
        return cmd_clang_tidy(args)
    return cmd_analyze(args)


if __name__ == "__main__":
    sys.exit(main())
