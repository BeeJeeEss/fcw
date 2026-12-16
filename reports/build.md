# Build FCW

Właściciel: Build & Quality. Stan: F3-05a (2026-12-16).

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
| CI: build + ctest + kontrola pominiętych testów + format-check + lint + analyze | `cmake --workflow --preset ci` |
| Krokami | `cmake --preset debug` → `cmake --build --preset debug` → `ctest --preset debug` |
| Formatowanie: sprawdzenie / poprawa | `cmake --build --preset debug --target format-check` / `format` |
| Lint (cpplint + no-exceptions + clang-tidy) | `cmake --build --preset debug --target lint` |
| Sam zakaz wyjątków (REQ-17; bez buildu w kontenerze) | `cmake --build --preset debug --target no-exceptions` |
| Czy w ostatnim `ctest --preset debug` działały wszystkie testy | `cmake --build --preset debug --target no-skipped-tests` |
| Analiza GCC `-fanalyzer` | `cmake --build --preset debug --target analyze` |

Katalogi budowania: `build/<preset>/` (w `.gitignore`).
`compile_commands.json`: `build/<preset>/compile_commands.json`.

**Pominięty test = błąd.** Każdy `cmake --workflow` ma po testach krok
`no-skipped-tests`. Samo `ctest` kończy się kodem 0 także wtedy, gdy test był
pominięty.

**Locale pl_PL.UTF-8 dla testów.** Konfiguracja buduje je programem `localedef`
do `build/<preset>/locale` (`cmake/FcwTestLocale.cmake`), bez roota. Presety
testów podają ten katalog przez `LOCPATH`. Gdy log pokazuje „test NIE DZIAŁAŁ”,
uruchom ponownie cały workflow, a przy ostrzeżeniu z konfiguracji sprawdź, czy
host ma `localedef`, `gzip` i `/usr/share/i18n/locales/pl_PL`. Uruchomienie
`ctest` bez presetu wymaga ręcznego `LOCPATH=<build>/locale`.

Bez presetów (np. CMake 3.16 w kontenerze CAPI):

```bash
cmake -S . -B build/manual -DCMAKE_BUILD_TYPE=Debug
cmake --build build/manual
(cd build/manual && ctest --output-on-failure)
```

## Opcje CMake

| Opcja | Domyślnie | Znaczenie |
|---|---|---|
| `FCW_WITH_CAPI` | OFF | Tryb z SDK CAPI: tylko w kontenerze, z toolchainem SDK |
| `FCW_BUILD_TESTS` | ON | GoogleTest + ctest |
| `FCW_WERROR` | ON | `-Werror` w naszych celach |
| `FCW_SANITIZERS` | puste | `address;undefined` |
| `FCW_GTEST_PROVIDER` | FETCH | `FETCH` (v1.14.0 + SHA256) albo `PACKAGE` |
| `FCW_CXX_STANDARD` | 14 | Zgodnie z toolchainem CAPI |
| `FCW_GENERATED_DIR_REGEX` | `/gen/` | Kod ara-gen poza jakością |
| `FCW_CAPI_DIRS` | `apps/radar_provider apps/fcw_consumer libs/fcw_error_domain` | Kod z `ara::`, który bramka na hoście bierze z buildu w kontenerze |
| `FCW_CAPI_TIDY_DIRS` | `tests/integration` | Kod testowy z `ara::` (odbiorca), tylko w clang-tidy (D-043) |
| `FCW_CAPI_REPO_PREFIX` | `/workspaces/fcw` | Repo w kontenerze (mount, D-007) |
| `FCW_CAPI_SDK_SYSROOT` | `/home/vscode/capi/sdk-native/ara-sysroot` | Sysroot SDK w kontenerze |
| `FCW_CAPI_HOST_SYSROOT` | `~/merit/capi/build/ara-sysroot` | Ten sam sysroot na hoście (tylko odczyt; nagłówki identyczne, F2-02) |

## Kontrakt dla podkatalogów

Główny `CMakeLists.txt` dodaje katalog tylko, gdy ma on `CMakeLists.txt`:
`libs/fcw_core`, `libs/scenario_reader`, `tests` zawsze, a w trybie CAPI
dodatkowo `libs/fcw_error_domain`, `apps/radar_provider`,
`apps/fcw_consumer`. Dostępne funkcje:

- `fcw_target_defaults(<cel> [NO_EXCEPTIONS])` – ostrzeżenia FCW + `-Werror`
  (+ `-fno-exceptions` dla kodu bez `ara::`),
- `fcw_add_unit_test(<nazwa> SOURCES ... [LIBS ...])` – test GoogleTest
  zarejestrowany w ctest,
- `fcw_mark_generated_sources(<pliki>...)` – kod z ara-gen bez ostrzeżeń,
- zmienna `FCW_WITH_CAPI` – `tests/` wybiera zestaw testów dla trybu,
- tylko w trybie CAPI: `fcw_capi_target_defaults(<cel> [NO_GEN] [GEN_EXE
  <exe>] [GEN_DIR <dir>])` (`cmake/FcwCapi.cmake`) i
  `fcw_capi_add_executable(<exe> SOURCES ... [LINK_LIBRARIES ...])`
  (`config/fcw/cmake/FcwCapiApp.cmake`, Integrator CAPI, D-028).

## Tryb z CAPI

Build tylko w kontenerze CAPI (GCC 9.4, CMake 3.16.3). Analiza tylko na
hoście (D-010), na bazie `compile_commands.json` z kontenera.

### Funkcja CMake

`fcw_capi_target_defaults(<cel> [NO_GEN] [GEN_EXE <exe>] [GEN_DIR <dir>])`
w `cmake/FcwCapi.cmake`:

- ostrzeżenia FCW i `-Werror`, C++14 bez rozszerzeń GNU,
- `-isystem ${SYSROOT}/usr/include`. Toolchain SDK podaje ten katalog jako
  `-I` w `CMAKE_CXX_FLAGS`. CMake 3.16 uznaje go wtedy za katalog niejawny i
  pomija w `target_include_directories(SYSTEM)`, dlatego funkcja daje go jako
  opcję kompilacji. GCC przy `-I` i `-isystem` dla jednego katalogu traktuje
  go jak systemowy. Sprawdzone: GCC 9.4 w kontenerze
  (`fcw_logs/f2/f2-02_gcc94_isystem_check.log`) i GCC 13 na hoście,
- kod ara-gen `gen/<exe>/{includes,net-bindings}` jako `-isystem` (`NO_GEN`
  dla bibliotek bez ara-gen, np. `fcw_error_domain`),
- `CMAKE_EXPORT_COMPILE_COMMANDS=ON` w cache (CMake 3.16 nie ma zmiennej
  środowiskowej ani właściwości celu).

Developerzy nie wołają jej sami: `fcw_capi_add_executable()` Integratora
woła ją dla każdej aplikacji.

### Świeża kopia: dwa buildy w kontenerze przed `ci`

Bez nich `ci` kończy się błędem, celowo: kod z CAPI nie byłby sprawdzony.
`debug`, `release` i `sanitizers` ich nie potrzebują. Na hoście, w katalogu
repo:

```bash
# 1. Aplikacje (główny projekt z CAPI)
flock build/container.lock devcontainer exec --workspace-folder ~/merit/capi \
  bash -lc 'cd /workspaces/fcw && cmake -S . -B build/capi \
    -DCMAKE_TOOLCHAIN_FILE="$SDK_INST_DIR/toolchain/toolchain.cmake" \
    -DFCW_WITH_CAPI=ON -DFCW_BUILD_TESTS=OFF && make -C build/capi -j8'
# 2. Odbiorca testowy (osobny projekt, D-043)
flock build/container.lock devcontainer exec --workspace-folder ~/merit/capi \
  bash -lc 'cd /workspaces/fcw && cmake -S tests/integration \
    -B build/capi-test-receiver \
    -DCMAKE_TOOLCHAIN_FILE="$SDK_INST_DIR/toolchain/toolchain.cmake" \
    -DFCW_WERROR=ON && cmake --build build/capi-test-receiver \
    --target fcw_test_receiver -- -j2'
# 3. Bramka
cmake --workflow --preset ci
```

- Katalog `build/` musi istnieć przed `flock` (`mkdir -p build`).
- Kontener widzi tylko repo zamontowane jako `/workspaces/fcw`. Do kopii w
  innym miejscu skopiuj `build/capi` i `build/capi-test-receiver`.
- Powtórz build po dodaniu albo usunięciu pliku `.cc`. Zmiana treści pliku go
  nie wymaga.

### Komendy

| Cel | Komenda |
|---|---|
| Wspólne wdrożenie FCW (build + config.sh; właściciel Integrator) | `scripts/fcw_deploy.sh fcw` (atrapy: `--apps-dir apps/f1_contract_probe/fcw_stubs`) |
| Główny projekt z CAPI, bez wdrożenia (w kontenerze, w `/workspaces/fcw`) | `cmake -S . -B build/capi -DCMAKE_TOOLCHAIN_FILE=$SDK_INST_DIR/toolchain/toolchain.cmake -DFCW_WITH_CAPI=ON -DFCW_BUILD_TESTS=OFF && make -C build/capi -j8` |
| Analiza kodu z CAPI (na hoście, po buildzie w kontenerze) | `cmake --workflow --preset ci` albo `cmake --build --preset ci --target clang-tidy analyze` |

`compile_commands.json` z kontenera: `config/fcw/.build/` (wdrożenie) albo
`build/capi/` (główny projekt), a dla odbiorcy testowego
`build/capi-test-receiver/`. Bramka znajduje je sama
(`reports/static-analysis.md`, sekcja 2).

### Sprawdzone (F2-02, 2026-12-16)

| Co | Wynik | Log w `~/OpenBot/Shared/fcw_logs/f2/` |
|---|---|---|
| `fcw_deploy.sh fcw --apps-dir …/fcw_stubs` po zmianie `-isystem` | exit 0, 0 ostrzeżeń, `-isystem` sysrootu w `flags.make` obu exe | `f2-02_capi_deploy_stubs.log`, `f2-02_capi_flags_make.txt` |
| Główny projekt, `FCW_WITH_CAPI=ON`, CMake 3.16.3, bez aplikacji | configure + make exit 0, 0 ostrzeżeń | `f2-02_capi_main_project.log` |
| To samo z atrapami skopiowanymi do `apps/` (kopia repo w `/tmp` kontenera) | exit 0, oba exe, 0 ostrzeżeń, `flags.make` z `-isystem` | `f2-02_capi_main_project_apps.log` |
| `fcw_capi_target_defaults` na CMake 3.16.8 z atrapą SDK (host) | `-isystem` mimo katalogu niejawnego, `-Werror`, `-std=c++14`, `compile_commands.json` także z podkatalogu | (próba w `/tmp/f202`) |
| Nagłówki sysrootu: host vs kontener | 2353 pliki, sumy SHA-256 identyczne | `f2-02_sysroot_compare.log` |

Ograniczenie: `-Wold-style-cast` w aplikacjach nie działa. Cel `isoft-ara-fsh`
z SDK dokleja `-Wno-old-style-cast` po naszych flagach
(`isoft-ara-fsh-targets.cmake:57`). Rzutowania w stylu C w `apps/` łapie
clang-tidy (`google-readability-casting`).
