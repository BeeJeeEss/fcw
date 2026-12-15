# Analiza statyczna FCW

Właściciel: Build & Quality. Wymagany artefakt projektu.
Stan: F1-03 (2026-12-15). Jedyny kod C++ w repo to para testowa
`apps/f0_smoke`; kodu produkcyjnego (`libs/fcw_core`, aplikacje FCW) jeszcze
nie ma. clang-tidy i `-fanalyzer` nie sprawdzają dziś żadnego pliku
(sekcja 4).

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
| GCC analyzer | `cmake/fcw_quality.py` (`analyze`) | `-fanalyzer -O0` + flagi z `compile_commands.json` bez `-O*`, `-fsanitize*` i `-fno-sanitize*`, więc wynik nie zależy od presetu; jednostki z `libs/`, `apps/` |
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
| GCC `-fanalyzer` | `analyzer-use-of-uninitialized-value`: **nie wyłączona**, tylko nie blokuje (`-Wno-error=` w `analyze`) | GCC 13 zgłasza ją fałszywie w poprawnym kodzie, który zwraca `std::string` lub `std::unique_ptr` albo używa `std::ostringstream`, na `-O0`, `-Og` i `-O2`. Zgłoszenia zostają w logu. Zmienne lokalne blokują nadal `-Wuninitialized` i clang-tidy (`clang-diagnostic-sometimes-uninitialized`, sprawdzone). Niezainicjowana pamięć na stercie już nie blokuje. | F3 lub po zmianie GCC |

Inne odstępstwa od pełnej analizy (nie są wyłączeniami reguł):

- `clang-tidy` dostaje `--extra-arg=-Wno-unknown-warning-option`, bo
  `compile_commands.json` pochodzi z GCC. Nie wyłącza to żadnej reguły tidy,
  tylko pozwala clangowi przyjąć flagi GCC.
- `analyze` nie obejmuje `tests/` (kod testów nie jest kodem produkcyjnym,
  a GoogleTest generuje dużo szumu analizatora).
- GCC 13: `-fanalyzer` dla C++ jest oznaczony w dokumentacji GCC jako
  rozwijany; możliwe fałszywe alarmy będą opisane tutaj, nie wyłączane po cichu.

## 4. Wyniki

### Aktualny: F1-03 (2026-12-15 22:47 CET, commit `c2d8f15` + zmiana `analyze`)

`cmake --workflow --preset ci` (PATH z `~/OpenBot/Shared/fcw_tools/venv/bin`):
**exit 0**.

| Bramka | Sprawdzone | Wynik |
|---|---|---|
| build (`-Werror`) | 0 naszych celów (tylko GoogleTest) | OK |
| ctest | 0 testów | `No tests were found!!!` |
| format-check | 9 plików (6 `.cc`, 3 `.h`) | OK |
| cpplint | 9 plików (te same) | OK |
| clang-tidy | **0 jednostek** | `POMINIĘTE: 0 jednostek` |
| `-fanalyzer` (`analyze`) | **0 jednostek** | `POMINIĘTE: 0 jednostek` |

Wszystkie 9 plików leży w `apps/f0_smoke`. Wcześniejsze przebiegi (F0-13),
też exit 0: 22:42 na `b21a9d1` z 9 plikami, 22:16 na `66473e5` (stan z
audytu, AUD-07) z 4 plikami `main.cc`.

Do F1-03 przy 0 jednostkach obie bramki wypisywały „OK”. Teraz wypisują
„POMINIĘTE: 0 jednostek”; kod wyjścia zostaje 0.

### Czego clang-tidy i `-fanalyzer` dziś nie sprawdzają

- **Całego kodu C++ w repo, czyli `apps/f0_smoke`.** Obie bramki biorą pliki z
  `build/<preset>/compile_commands.json`. `f0_smoke` to osobny projekt
  budowany w kontenerze CAPI, więc go tam nie ma.
- **Przyszłych `apps/radar_provider` i `apps/fcw_consumer`.** Główny CMake
  dodaje je tylko przy `FCW_WITH_CAPI=ON`, a ten tryb nie jest jeszcze
  zaimplementowany. Bez zmian z sekcji 5 `ci` pominie je z kodem 0.
- **`tests/` w `-fanalyzer`** (celowo, sekcja 3). clang-tidy obejmie `tests/`,
  gdy powstanie tam cel CMake.
- `libs/fcw_core` wejdzie do obu bramek samo, gdy dostanie `CMakeLists.txt`.

### Próba: poziom optymalizacji a `-fanalyzer` (F1-03)

Przy `-O2` `-fanalyzer` **przeocza część błędów**, nie wszystkie. GCC 13.3.0,
5 małych plików bez CAPI, każdy z podłożonym błędem, flagi `-std=c++14
-fanalyzer`:

| Podłożony błąd | `-O0` | `-Og` | `-O1` | `-O2` |
|---|---|---|---|---|
| podwójne `free`, wskaźnik nieużywany | ✓ | — | — | — |
| podwójne `free`, wskaźnik używany | ✓ | ✓ | — | — |
| użycie wyniku `malloc` bez sprawdzenia | ✓ | ✓ | — | — |
| użycie po `free` | ✓ | ✓ | ✓ | ✓ |
| wyciek pamięci | ✓ | ✓ | ✓ | ✓ |

✓ = wykryte, — = przeoczone. Pierwszy wiersz to
`void* p = std::malloc(4); std::free(p); std::free(p);`. Niezależna próba
Orkiestratora (6 innych plików): przy `-O2` zgłoszenie dało 5 z 6, nie dał go
ten sam przykład. Prawdopodobna przyczyna (hipoteza): optymalizator usuwa
taki kod przed analizą.

Zmiana w `analyze`: zawsze `-O0`, bez flag sanitizerów. Samo `-O0` nie
wystarczało, bo w presecie `sanitizers` błąd „wynik `malloc` bez sprawdzenia”
nadal przechodził.

Próba kontrolna w kopii repo (`/tmp`), mały `fcw_core` ze `std::vector`,
`std::string` i `std::unique_ptr`; kod wyjścia celu `analyze`:

| Kod | debug | release | sanitizers | ci |
|---|---|---|---|---|
| podwójne `free` (wiersz 1 wyżej) | 1 | 1 | 1 | 1 |
| wynik `malloc` bez sprawdzenia | 1 | 1 | 1 | 1 |
| bez błędu | 0 | 0 | 0 | 0 |

- Cały `cmake --workflow --preset ci`: z podwójnym `free` exit 1, bez błędu
  exit 0. Podwójne `free` zatrzymuje już krok build (`-Wuse-after-free` z
  `-Wall`), więc `analyze` sprawdzono też osobno. „Wynik `malloc` bez
  sprawdzenia” łapie w `ci` dopiero `analyze`.
- `-D_FORTIFY_SOURCE=2` i `=3` razem z `-O0` nie dają na tym hoście
  ostrzeżeń, `analyze` kończy się kodem 0. Presety FCW tych flag nie ustawiają.
- Przed zmianą `analyze` w `ci` kończył się kodem 1 także dla kodu bez błędu,
  przez fałszywe `use-of-uninitialized-value` (sekcja 3).

### Próba: analiza na hoście z nagłówkami CAPI (F0-13)

Jednorazowo, poza repo (`/tmp`), bez kontenera i bez zmian w konfiguracji.
Pliki: 4 `main.cc` z `66473e5`. Nagłówki jako `-isystem`:
`~/merit/capi/build/ara-sysroot` i `apps/f0_smoke/.build/*/gen/`.

| Próba | Wynik |
|---|---|
| clang-tidy 19, bez dodatkowych flag | błąd parsowania w każdym z 4 plików: `rapidjson/document.h:319` z SDK (przypisanie do pola `const`; GCC to przyjmuje) |
| clang-tidy 19 z `--extra-arg=-fdelayed-template-parsing` | parsuje wszystkie 4; provider i probe_provider bez zgłoszeń; 4 zgłoszenia `performance-unnecessary-value-param` (`SamplePtr` przez wartość w lambdzie): `consumer/src/main.cc:89`, `probe_consumer/src/main.cc:144`, `:155`, `:205` |
| ten sam clang-tidy, podłożone `using namespace std;` | wykryte (`google-build-using-namespace`) |
| `-fanalyzer` (GCC 13), 4 pliki | exit 0, 0 zgłoszeń, ale **wynik niewiarygodny**, patrz niżej |

Podłożone podwójne `free` (wskaźnik używany), zgłoszenie
`-Wanalyzer-double-free`:

| Plik | `-O0` | `-O2` |
|---|---|---|
| bez nagłówków CAPI | wykryte | **niewykryte** |
| z `ara/log`, `ara/exec` i skeletonem usługi | wykryte | **niewykryte** |
| provider `main.cc` (dołącza `ara/core/initialization.h`) | **niewykryte** | **niewykryte** |

Przy `-O0` wystarczy dołączyć sam `ara/core/initialization.h`, żeby błąd
zniknął z wyników. Przyczyna nie jest potwierdzona. Hipoteza: nagłówek
definiuje zwykłe funkcje (nie `inline`), więc analizator wchodzi w kod SDK i
wyczerpuje limity. Podniesienie `analyzer-bb-explosion-factor` do 20 i 100
nie pomogło: analiza jednego pliku nie skończyła się w 280 s.

### Historyczny: F0-04 (2026-12-15), repo bez kodu C++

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
- **Propozycja na F2 (niewdrożona): clang-tidy i `-fanalyzer` dla
  `apps/radar_provider` i `apps/fcw_consumer`.** Analiza zostaje na hoście
  (D-010), kontener tylko buduje:
  1. Build z CAPI w kontenerze z `CMAKE_EXPORT_COMPILE_COMMANDS=ON`. Daje
     `compile_commands.json` i kod `gen/`, widoczne na hoście przez mount
     repo (D-007).
  2. Skrypt w `cmake/` przepisuje ścieżki do osobnej bazy dla hosta:
     `/workspaces/fcw` na repo, sysroot SDK z kontenera na
     `~/merit/capi/build/ara-sysroot` (tylko odczyt), `-I` sysrootu na
     `-isystem`, `g++` na GCC 13 hosta. Do sprawdzenia: czy ten sysroot jest
     zgodny z SDK zainstalowanym w kontenerze.
  3. clang-tidy na tej bazie z `-fdelayed-template-parsing`. Flaga nie
     wyłącza żadnej reguły, ale nieużyte szablony nie są wtedy w pełni
     sprawdzane, więc tylko dla aplikacji z CAPI, nie dla `fcw_core`.
  4. `-fanalyzer` z wymuszonym `-O0`: zrobione w F1-03 dla całego `analyze`.
  5. `ara/core/initialization.h` tylko w `main.cc`, a logika aplikacji w
     osobnych `.cc` bez tego nagłówka. Dla samego `main.cc` raport podaje
     „`-fanalyzer` nieskuteczny”, nie „OK”. Przyjęte jako D-017.
  6. Bramka z CAPI kończy się błędem, gdy bazy brakuje, jest starsza niż
     źródła albo ma 0 jednostek. Dziś 0 jednostek daje „POMINIĘTE” i kod 0.
  7. Próba kontrolna z podłożonym błędem dla obu narzędzi przed uznaniem
     bramki za działającą.

  Ograniczenie: analiza używa GCC 13 i clang 19, a produkt buduje GCC 9.4,
  więc nie zastępuje buildu z `-Werror` w kontenerze. Alternatywa, czyli
  clang-tools w kontenerze, odpada dziś przez D-010 i nie daje `-fanalyzer`
  (GCC 9.4 go nie ma).
