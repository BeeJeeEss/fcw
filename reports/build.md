# Build FCW

Właściciel: Build & Quality. Stan: F0-04 (2026-12-15).

## Przygotowanie hosta (jednorazowo)

Host nie ma systemowych cmake, clang-format, clang-tidy ani cpplint. Narzędzia
są w venv użytkownika (bez pakietów systemowych), wersje w
`cmake/quality-tools-requirements.txt`:

```bash
export PATH=~/OpenBot/Shared/fcw_tools/venv/bin:$PATH
```

Odtworzenie venv od zera: komentarz na górze
`cmake/quality-tools-requirements.txt`.

## Tryb bez CAPI (fcw_core + testy jednostkowe)

| Cel | Komenda |
|---|---|
| Szybka pętla: configure + build + ctest | `cmake --workflow --preset debug` |
| Release | `cmake --workflow --preset release` |
| ASan + UBSan | `cmake --workflow --preset sanitizers` |
| CI: build + ctest + format-check + lint + analyze | `cmake --workflow --preset ci` |
| Krokami | `cmake --preset debug` → `cmake --build --preset debug` → `ctest --preset debug` |
| Formatowanie: sprawdzenie / poprawa | `cmake --build --preset debug --target format-check` / `format` |
| Lint (cpplint + clang-tidy) | `cmake --build --preset debug --target lint` |
| Analiza GCC `-fanalyzer` | `cmake --build --preset debug --target analyze` |

Katalogi budowania: `build/<preset>/` (w `.gitignore`).
`compile_commands.json`: `build/<preset>/compile_commands.json`.

Bez presetów (np. CMake 3.16 w kontenerze CAPI):

```bash
cmake -S . -B build/manual -DCMAKE_BUILD_TYPE=Debug
cmake --build build/manual
(cd build/manual && ctest --output-on-failure)
```

## Opcje CMake

| Opcja | Domyślnie | Znaczenie |
|---|---|---|
| `FCW_WITH_CAPI` | OFF | Tryb z SDK CAPI (TODO, po bramce F0) |
| `FCW_BUILD_TESTS` | ON | GoogleTest + ctest |
| `FCW_WERROR` | ON | `-Werror` w naszych celach |
| `FCW_SANITIZERS` | puste | `address;undefined` |
| `FCW_GTEST_PROVIDER` | FETCH | `FETCH` (v1.14.0 + SHA256) albo `PACKAGE` |
| `FCW_CXX_STANDARD` | 14 | Zgodnie z toolchainem CAPI |
| `FCW_GENERATED_DIR_REGEX` | `(^\|/)(gen\|generated\|ara_gen\|ara-gen)/` | Kod ara-gen poza jakością |

## Kontrakt dla podkatalogów

Główny `CMakeLists.txt` dodaje `libs/fcw_core`, `tests` (oraz w trybie CAPI
`apps/radar_provider`, `apps/fcw_consumer`) tylko, gdy istnieje w nich
`CMakeLists.txt`. Dostępne funkcje:

- `fcw_target_defaults(<cel> [NO_EXCEPTIONS])` – ostrzeżenia FCW + `-Werror`
  (+ `-fno-exceptions` dla kodu bez `ara::`),
- `fcw_add_unit_test(<nazwa> SOURCES ... [LIBS ...])` – test GoogleTest
  zarejestrowany w ctest,
- `fcw_mark_generated_sources(<pliki>...)` – kod z ara-gen bez ostrzeżeń,
- zmienna `FCW_WITH_CAPI` – `tests/` wybiera zestaw testów dla trybu.

## Tryb z CAPI

TODO (Integrator CAPI + Build & Quality) – plan w `cmake/FcwCapi.cmake`.
