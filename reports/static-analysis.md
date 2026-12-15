# Analiza statyczna FCW

Właściciel: Build & Quality. Wymagany artefakt projektu.
Stan: F0-04 (2026-12-15), szkielet bez kodu produkcyjnego.

## 1. Narzędzia i wersje

| Narzędzie | Host (tryb bez CAPI) | Toolchain CAPI (kontener) | Źródło informacji o CAPI |
|---|---|---|---|
| System | Ubuntu 24.04.5 LTS (WSL2) | Ubuntu 20.04 | `.devcontainer/Dockerfile` (`devcontainers/base:ubuntu20.04`) |
| Kompilator | GCC 13.3.0 | GCC 9.4.0 (`g++`) | `build/toolchain/toolchain.cmake`, `CMakeCXXCompiler.cmake` w `build/.build/*` |
| Standard C++ | C++14 (wymuszony przez nas) | C++14 | `isoft-cmake-common.cmake`: `BUILD_WITH_CXX17` = OFF; `CMakeCache.txt` SDK |
| CMake | 3.28.4 (venv) | 3.16.3 | `CMakeCache.txt` (`/usr/bin/cmake`), `CMakeFiles/3.16.3` |
| Ninja | 1.11.1 (venv) | brak (Make) | Dockerfile |
| clang-format | 19.1.7 (venv) | brak | Dockerfile nie instaluje |
| clang-tidy | 19.1.0 (venv) | brak | Dockerfile nie instaluje |
| cpplint | 2.0.2 (venv) | brak | Dockerfile nie instaluje |
| GCC `-fanalyzer` | dostępny (GCC 13) | niedostępny (od GCC 10) | dokumentacja GCC |
| Python | 3.12.3 | 3 (z Dockerfile) | Dockerfile (`python3-pip`) |
| GoogleTest | v1.14.0 (FetchContent, SHA256) | brak w SDK i kontenerze | przeszukanie `build/ara-sysroot` |

Narzędzia hosta są w venv użytkownika `~/OpenBot/Shared/fcw_tools/venv`
(wersje przypięte w `cmake/quality-tools-requirements.txt`). Nie zainstalowano
pakietów systemowych.

Wniosek: analiza statyczna (clang-format, cpplint, clang-tidy, `-fanalyzer`)
działa na hoście. Kontener CAPI nie ma tych narzędzi, a GCC 9.4 nie ma
`-fanalyzer`. Build z CAPI i analiza to więc dwa osobne kroki.

## 2. Konfiguracja

| Narzędzie | Plik | Ustawienia |
|---|---|---|
| clang-format | `.clang-format` | `BasedOnStyle: Google`, `Standard: c++14`, jawnie `PointerAlignment: Left` (bez zgadywania z pliku) |
| cpplint | `CPPLINT.cfg` | `set noparent`, `linelength=80`, `extensions=h,cc`, `headers=h`, bez własnych filtrów |
| clang-tidy | `.clang-tidy` | `google-*`, `bugprone-*`, `performance-*`; `WarningsAsErrors: '*'`; nagłówki tylko z `libs/`, `apps/`, `tests/`; `ExcludeHeaderFilterRegex: '.*/gen/.*'` (wymaga clang-tidy >= 19) |
| GCC | `cmake/FcwCompilerSettings.cmake` | `-Wall -Wextra -Wpedantic -Werror` + zestaw z `apcommon_defaults()` CAPI: `-Wdeprecated -Wfloat-equal -Wshadow -Wuninitialized -Wunused -Wctor-dtor-privacy -Wnon-virtual-dtor -Wold-style-cast -Woverloaded-virtual -Wsign-promo`; tylko nasze cele (PRIVATE) |
| GCC analyzer | `cmake/fcw_quality.py` (`analyze`) | `-fanalyzer` + flagi z `compile_commands.json`, jednostki z `libs/`, `apps/` |
| Sanitizery | `cmake/FcwSanitizers.cmake` | `-fsanitize=address,undefined -fno-omit-frame-pointer -fno-sanitize-recover=all` |

Zakres: `libs/`, `apps/`, `tests/`. Poza zakresem: kod generowany przez
ara-gen (wzorzec `FCW_GENERATED_DIR_REGEX` = `/gen/`; ara-gen zapisuje do
`${PROJECT_BINARY_DIR}/gen/<exe>/{includes,net-bindings}` według
`.claude/skills/capi-integration/SKILL.md`, sekcja e; potwierdzone w
`flags.make` po buildzie F0, F0-07), nagłówki CAPI, GoogleTest.

Wersja clang 19 (a nie 18 z Ubuntu 24.04): `ExcludeHeaderFilterRegex` jest
dopiero od LLVM 19, a regex POSIX w `HeaderFilterRegex` nie potrafi wykluczyć
`/gen/` (brak lookahead). Kod generowany leży w `build/.../apps/...`, więc bez
wykluczenia pasowałby do filtra nagłówków.

Cele CMake: `format-check`, `format`, `cpplint`, `clang-tidy`,
`lint` (= cpplint + clang-tidy), `analyze`.

## 3. Wyłączenia reguł (z uzasadnieniem)

| Narzędzie | Reguła | Uzasadnienie | Ponowna ocena |
|---|---|---|---|
| clang-tidy | `bugprone-easily-swappable-parameters` | Funkcje FCW mają z natury kilka parametrów tego samego typu (odległość [m], prędkość względna [m/s]). Reguła zgłasza prawie każdą z nich. Pomyłkę ograniczają jednostki w nazwach (AGENTS.md) i testy z wartościami asymetrycznymi. | F3 lub gdy fcw_core wprowadzi silne typy |
| cpplint | `build/include_alpha` (domyślny filtr cpplint) | Google Style nie wymaga kolejności alfabetycznej; grupy include porządkuje clang-format. | – |
| cpplint | `readability/fn_size` (domyślny filtr cpplint) | Heurystyka; Google Style zaleca krótkie funkcje, ale nie wymusza limitu. | F3 |
| cpplint | `runtime/references` (domyślny filtr cpplint) | Reguła usunięta z Google Style (2020). | – |

Inne odstępstwa od pełnej analizy (nie są wyłączeniami reguł):

- `clang-tidy` dostaje `--extra-arg=-Wno-unknown-warning-option`, bo
  `compile_commands.json` pochodzi z GCC. Nie wyłącza to żadnej reguły tidy,
  tylko pozwala clangowi przyjąć flagi GCC.
- `analyze` nie obejmuje `tests/` (kod testów nie jest kodem produkcyjnym,
  a GoogleTest generuje dużo szumu analizatora).
- GCC 13: `-fanalyzer` dla C++ jest oznaczony w dokumentacji GCC jako
  rozwijany; możliwe fałszywe alarmy będą opisane tutaj, nie wyłączane po cichu.

## 4. Wyniki

### F0-04 (2026-12-15), repo bez kodu C++

| Komenda | Wynik |
|---|---|
| `cmake --workflow --preset ci` | exit 0; ctest: 0 testów; format-check, lint, analyze: brak plików, OK |
| `cmake --build --preset debug --target format-check` | exit 0 |
| `cmake --build --preset debug --target lint` | exit 0 |
| `cmake --build --preset debug --target analyze` | exit 0 |

### Samotest łańcucha (kopia repo w /tmp, przykładowy fcw_core + 2 testy)

Każda bramka sprawdzona na celowo wprowadzonym błędzie (kod usunięty po teście):

| Bramka | Wprowadzony błąd | Wynik |
|---|---|---|
| GCC `-Werror` | nieużywana zmienna w fcw_core | błąd `-Werror=unused-variable` |
| `-fno-exceptions` (fcw_core) | `throw` w fcw_core | błąd `exception handling disabled` |
| format-check | `distance_m/closing_speed_mps` | błąd `-Wclang-format-violations` |
| cpplint | `using namespace std;` | `[build/namespaces]`, exit ≠ 0 |
| clang-tidy | `using namespace std;` / `1 / 2 * x` | `google-build-using-namespace`, `bugprone-integer-division` |
| analyze | podwójne `free` | `-Werror=analyzer-double-free` (CWE-415) |
| sanitizers | zapis poza tablicą w teście | ASan `heap-buffer-overflow`, test Failed |
| CMake 3.16.8 | konfiguracja bez presetów + build + ctest + jakość | OK |

Flagi z `compile_commands.json`: `-Werror` tylko w naszych celach (fcw_core,
test), brak w celach GoogleTest; nagłówki GoogleTest jako `-isystem`;
`-std=c++14` wszędzie.

## 5. Otwarte

- Kod ara-gen w trybie CAPI: helper library podaje `gen/<exe>/includes` jako
  zwykłe `-I`. Rozwiązanie sprawdzone w F0-07 (`apps/f0_smoke`):
  `target_include_directories(SYSTEM PRIVATE ...)` na naszym exe daje w
  `flags.make` wyłącznie `-isystem`, build z `-Werror` bez ostrzeżeń. Do
  przeniesienia do `cmake/FcwCapi.cmake` w F2.
- Tryb z CAPI: `toolchain.cmake` dodaje `-I${SYSROOT}/usr/include` jako
  zwykłe `-I`; trzeba to przestawić na `-isystem`, inaczej ostrzeżenia z
  nagłówków CAPI złamią `-Werror`.
