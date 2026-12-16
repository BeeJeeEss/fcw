# Analiza statyczna FCW

Właściciel: Build & Quality. Wymagany artefakt projektu.
Stan końcowy F3: F3-12 (2026-12-16), HEAD `660c396`.

| Pytanie | Odpowiedź |
|---|---|
| Czy `ci` i `sanitizers` przechodzą? | Oba exit 0. Każdy preset uruchomił 68 testów, 0 pominiętych |
| Co sprawdza clang-tidy? | 22 jednostki (9 hosta i 13 z CAPI), w tym `tests/integration/receiver.cc` po F3-09. 0 zgłoszeń w kodzie objętym bramką |
| Co sprawdza `-fanalyzer`? | 16 jednostek (10 skutecznych według kanarka, 6 nieskutecznych według D-030). 76 ostrzeżeń nieblokujących |
| Jaki jest zakres wyniku „skuteczna”? | GCC wykrył błąd kontrolny w jednostce. W próbach F2-10b nadal przeoczył część podłożonych błędów |
| Czy formatowanie i styl przechodzą? | `format-check` i `cpplint` przeszły, każdy sprawdził 55 plików |
| Co jest poza clang-tidy? | Próby F0 i F1, kod generowany i nagłówki SDK oraz skrypty Pythona i powłoki, w tym `scripts/fcw_probe_run.sh` (sekcja 4) |

Bramka pilnuje też braku wyjątków (REQ-17), pominiętych wyników
`Result`/`Expected` (REQ-16) i pominiętych testów.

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
| localedef | glibc 2.39 | nieużywany (testy tylko na hoście) | – |

Wersje hosta odczytane komendami `--version` (`f3/f3-05/wersje.log`).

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
| Pominięty wynik (REQ-16) | `.clang-tidy` | `bugprone-unused-return-value`: do domyślnych typów dodane `ara::core::Result` i `fcw::core::Expected`, `AllowCastToVoid: true`; `bugprone-unused-local-non-trivial-variable`: te same 2 typy |
| Wyjątki (REQ-17) | `cmake/fcw_quality.py` (`no-exceptions`) | zabronione `throw`, `try`, `catch`, `ValueOrThrow`, rzucające funkcje standardowe (`std::stoi` i rodzina, `std::rethrow_exception`, `std::throw_with_nested`) oraz wywołania `.at(` i `->at(` w `libs/` i `apps/`, poza komentarzami i literałami |
| GCC | `cmake/FcwCompilerSettings.cmake` | `-Wall -Wextra -Wpedantic -Werror` + zestaw z `apcommon_defaults()` CAPI: `-Wdeprecated -Wfloat-equal -Wshadow -Wuninitialized -Wunused -Wctor-dtor-privacy -Wnon-virtual-dtor -Wold-style-cast -Woverloaded-virtual -Wsign-promo`; tylko nasze cele (PRIVATE) |
| GCC analyzer | `cmake/fcw_quality.py` (`analyze`) | `-fanalyzer -O0` + flagi z `compile_commands.json` bez `-O*`, `-fsanitize*` i `-fno-sanitize*`, więc wynik nie zależy od presetu; jednostki z `libs/`, `apps/`; `--param=analyzer-bb-explosion-factor=20` i `-fno-analyzer-suppress-followups` (F2-10b); kanarek w każdej jednostce (sekcja 4) |
| Kod z CAPI na hoście | `cmake/fcw_quality.py`, opcje `FCW_CAPI_*` (`cmake/FcwOptions.cmake`) | baza z kontenera przepisana do `build/<preset>/capi/compile_commands.json`: ścieżki kontenera na hosta, `-I` sysrootu na `-isystem`, `g++` na GCC 13 hosta (sekcja „Bramka kodu z CAPI”) |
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
`no-exceptions`, `lint` (= cpplint + no-exceptions + clang-tidy), `analyze`,
`no-skipped-tests`.

### Pominięte testy (F3-05)

CTest z pominiętym testem kończy się kodem 0 i pisze „100% tests passed”. Cel
`no-skipped-tests` czyta wynik zapisany przez preset testów
(`build/<preset>/fcw_ctest.xml`) i kończy się błędem, gdy test był pominięty,
wyłączony albo nie uruchomiono żadnego. Podaje nazwę testu i powód. Jest
krokiem po testach w każdym `cmake --workflow`. Samo `ctest --preset <preset>`
nadal kończy się kodem 0, a pominięty test wypisuje tylko na liście „did not
run”.

Pomijany był `ScenarioReaderFileTest.ReadsDecimalDotWithDecimalCommaLocale`,
bo host nie ma locale pl_PL.UTF-8. Teraz `cmake/FcwTestLocale.cmake` buduje je
przy konfiguracji do `build/<preset>/locale`, a presety testów podają
`LOCPATH`. Nie wymaga to uprawnień roota.

### Wyjątki i pominięte wyniki (F2-10)

**REQ-17, cel `no-exceptions`.** Kod z CAPI nie może mieć `-fno-exceptions`
(nagłówki SDK używają `try`), więc kompilator nie zatrzyma tam `throw`. Skrypt
czyta tekst plików `.h` i `.cc` z `libs/` i `apps/` i podaje plik i wiersz. Nie
potrzebuje bazy kompilacji, więc działa też przed buildem w kontenerze.
Porównuje całe identyfikatory: `ThrowAsException` przechodzi. Pomija
komentarze, napisy (także surowe `R"(...)"`), literały znakowe, `/gen/`,
katalogi ukryte i drzewa buildu. `tests/` są poza zakresem wymagania.

Zabronione nazwy i zamienniki, które podaje komunikat (F2-10a):

| Zabronione | Zamiast tego |
|---|---|
| `throw`, `try`, `catch`, `rethrow_exception`, `throw_with_nested` | zwrócić `ara::core::Result` albo `fcw::core::Expected` |
| `ValueOrThrow` | `HasValue()`, potem `Value()` albo `Error()` |
| `stoi`, `stol`, `stoll`, `stoul`, `stoull`, `stof`, `stod`, `stold` | odpowiednie `std::strto*` ze sprawdzeniem `errno`, wskaźnika końca i zakresu |
| `.at(`, `->at(` | sprawdzony indeks i `[]`, a w mapie `find()` |

Nazwy funkcji są zabronione także bez `std::` (działają przez `using` i ADL).
`-fno-exceptions` ich nie zatrzymuje: `fcw_core` z `std::stoi` i `.at()`
buduje się bez błędu (próba F2-10a). `.at(` sprawdzamy bez znajomości typu,
więc własna metoda `at()` też byłaby błędem. Takiej nie mamy, a mechanizmu
wyjątków od reguły celowo nie ma. Nazwy typu `format_at(` przechodzą.

**REQ-16, clang-tidy.** `Result` i `Expected` nie mają `[[nodiscard]]`, więc
kompilator milczy. Opcja `CheckedReturnTypes` działa dla obu typów. Druga
reguła łapie wynik zapisany do zmiennej, której nikt nie czyta. Jawne
pominięcie `static_cast<void>(...)` jest dozwolone; to samo dotyczy `(void)`.
`AllowCastToVoid` działa dla całej reguły, więc rzutowanie na `void` ucisza
ją też dla funkcji z listy domyślnej (np. `std::async`).

Czego te kontrole nie łapią (ocenia przegląd kodu):

- **`Value()` bez wcześniejszego `HasValue()`** oraz `f().HasValue();` z
  pominiętą odpowiedzią. Bramka sprawdza, czy wynik został użyty, a nie czy
  został użyty poprawnie.
- Wynik pominięty w operatorze przecinka (`f(), g();`), w `b ? f() : g();`,
  przez `std::function<void()>`, przez nadpisanie zmiennej oraz w szablonie,
  gdy wywołanie zależy od parametru szablonu (`t.M();`).
- Pominięty `ara::core::Future` (np. `s.Fu();`); REQ-16 mówi o `Result`.
- Inne rzucające elementy biblioteki standardowej, choć REQ-17 ich zabrania,
  np. `new` i rosnące kontenery (`std::bad_alloc`), `std::string::substr`,
  `std::future::get`, pusty `std::function`, konstruktory `std::thread` i
  `std::regex`. Także `at` bez `.at(`, np. wskaźnik na metodę
  `&std::vector<int>::at`.
- Słowo złożone przez preprocesor (`##`). Słowo w treści makra i w `#if 0`
  jest zgłaszane.
- `// NOLINT` ucisza clang-tidy, jak każdą regułę; nie działa na
  `no-exceptions`.

### Bramka kodu z CAPI (F2-02)

Kod z `ara::` buduje tylko kontener (GCC 9.4), a analiza działa tylko na
hoście (D-010). Cele `clang-tidy` i `analyze` w trybie hosta:

1. Szukają w repo (bez `.git`) plików `compile_commands.json` z jednostkami
   spod `/workspaces/fcw` (`FCW_CAPI_REPO_PREFIX`). Dziś są to
   `config/fcw/.build/` (wdrożenie Integratora, `scripts/fcw_deploy.sh`),
   `build/<dir>/` (główny projekt z `FCW_WITH_CAPI=ON`) i
   `build/capi-test-receiver/` (odbiorca testowy). Gdy plik jest w kilku
   bazach lub celach, wygrywa wpis bez `gen/` jako zwykłego `-I` (nie wariant
   `*_strict`), a przy remisie nowsza baza.
2. Biorą tylko jednostki z `FCW_CAPI_DIRS` (domyślnie `apps/radar_provider`,
   `apps/fcw_consumer`, `libs/fcw_error_domain`). `clang-tidy` bierze też
   `FCW_CAPI_TIDY_DIRS` (domyślnie `tests/integration`, D-043).
3. Przepisują je: `/workspaces/fcw` na repo, sysroot SDK
   (`/home/vscode/capi/sdk-native/ara-sysroot`) na
   `~/merit/capi/build/ara-sysroot` (nagłówki identyczne, 2353 pliki,
   `fcw_logs/f2/f2-02_sysroot_compare.log`), `-I` sysrootu na `-isystem`,
   kompilator na GCC 13 hosta. Ścieżka kontenera, która zostanie po
   przepisaniu, albo brakujący katalog include to błąd.
4. **Błąd (kod 1), nie „POMINIĘTE”**: gdy w `FCW_CAPI_DIRS` jest plik `.cc`,
   którego nie ma w żadnej bazie (np. nowy plik Developera bez świeżego
   buildu w kontenerze), albo plik z bazy już nie istnieje. Tak samo dla
   `FCW_CAPI_TIDY_DIRS`, ale tylko w `clang-tidy`; komunikat podaje wtedy
   gotową komendę buildu odbiorcy.
5. „POMINIĘTE” (kod 0) tylko, gdy w `FCW_CAPI_DIRS` nie ma żadnego `.cc`.

Sprawdzanie „baza starsza niż źródła” (propozycja F1-03, punkt 6) nie
weszło: baza niesie tylko flagi, nie treść plików, więc zmiana treści
istniejącego `.cc` nie wymaga nowej bazy. Nowe i usunięte pliki łapie punkt 4.
Nowa zależność od innego katalogu include wymaga buildu w kontenerze, a ten
build i tak jest bramką `-Werror` dla GCC 9.4.

## 3. Wyłączenia reguł (z uzasadnieniem)

| Narzędzie | Reguła | Uzasadnienie | Ponowna ocena |
|---|---|---|---|
| clang-tidy | `bugprone-easily-swappable-parameters` | Funkcje FCW mają z natury kilka parametrów tego samego typu (odległość [m], prędkość względna [m/s]). Reguła zgłasza prawie każdą z nich. Pomyłkę ograniczają jednostki w nazwach (AGENTS.md) i testy z wartościami asymetrycznymi. | F3 lub gdy fcw_core wprowadzi silne typy |
| cpplint | `build/include_alpha` (domyślny filtr cpplint) | Google Style nie wymaga kolejności alfabetycznej; grupy include porządkuje clang-format. | – |
| cpplint | `readability/fn_size` (domyślny filtr cpplint) | Heurystyka; Google Style zaleca krótkie funkcje, ale nie wymusza limitu. | F3 |
| cpplint | `runtime/references` (domyślny filtr cpplint) | Reguła usunięta z Google Style (2020). | – |
| GCC `-fanalyzer` | `analyzer-use-of-uninitialized-value` pozostaje ostrzeżeniem (`-Wno-error=` w `analyze`) | GCC 13 zgłasza ją fałszywie w poprawnym kodzie, który zwraca przez wartość `std::string`, `std::unique_ptr`, `Expected` lub `Result` albo używa `std::ostringstream`, na `-O0`, `-Og` i `-O2`. W F3-12 w logu jest 76 zgłoszeń (sekcja 4). Zmienne lokalne blokują nadal `-Wuninitialized` i clang-tidy (`clang-diagnostic-sometimes-uninitialized`, sprawdzone). Niezainicjowana pamięć na stercie już nie blokuje. | Po zmianie GCC |

Inne odstępstwa od pełnej analizy (nie są wyłączeniami reguł):

- Kod z CAPI, clang-tidy: `--extra-arg=-fdelayed-template-parsing`. Bez tej
  flagi clang 19 nie parsuje nagłówków rapidjson z SDK. Nieużyte szablony
  nie są wtedy w pełni sprawdzane, więc flaga dotyczy tylko jednostek z CAPI,
  nie `libs/fcw_core`.
- Każda jednostka `analyze`: limit pamięci 4 GiB i czasu 300 s (do F2-10b
  900 s). Przekroczenie nie jest błędem bramki, ale jednostka trafia na listę
  „analiza NIESKUTECZNA (limit pamięci/czasu)” w logu.
- Do F2-10b kod z CAPI miał budżet grafu 3. Teraz każda jednostka ma 20.
  Pliki z ara::com kończą się wtedy limitem pamięci zamiast cichym
  przerwaniem. W obu wariantach są nieskuteczne, ale teraz przepada też wynik
  częściowy, który GCC mógł podać przed przerwaniem.
- `-Wold-style-cast` w aplikacjach z CAPI nie działa: cel SDK `isoft-ara-fsh`
  dokleja `-Wno-old-style-cast` po naszych flagach
  (`isoft-ara-fsh-targets.cmake:57`). Zastępuje go clang-tidy
  `google-readability-casting` (sprawdzone w próbie F2-02).

- `clang-tidy` dostaje `--extra-arg=-Wno-unknown-warning-option`, bo
  `compile_commands.json` pochodzi z GCC. Nie wyłącza to żadnej reguły tidy,
  tylko pozwala clangowi przyjąć flagi GCC.
- `analyze` nie obejmuje `tests/` (kod testów nie jest kodem produkcyjnym,
  a GoogleTest generuje dużo szumu analizatora).
- GCC 13: `-fanalyzer` dla C++ jest oznaczony w dokumentacji GCC jako
  rozwijany; możliwe fałszywe alarmy będą opisane tutaj, nie wyłączane po cichu.

## 4. Wyniki

### Aktualny: F3-12 (2026-12-16)

Oba przebiegi na hoście w repo na czystym HEAD `660c396`, po zmianach
`tests/integration/receiver.cc` (F3-09) i `scripts/fcw_probe_run.sh`
(F3-10). Użyto narzędzi z venv i istniejących baz kompilacji CAPI.
Oba buildy były przyrostowe (`ninja: no work to do.`).
Logi są w `~/OpenBot/Shared/fcw_logs/f3/f3-12/`.

| Komenda | Wynik | Czas łącznie z oczekiwaniem na blokadę | Log |
|---|---|---:|---|
| `flock build/container.lock cmake --workflow --preset ci` | exit 0 | 98 s | `ci.log` |
| `flock build/container.lock cmake --workflow --preset sanitizers` | exit 0 | 3 s | `sanitizers.log` |

| Kontrola | Sprawdzone | Wynik |
|---|---|---|
| CTest w `ci` | 68 testów | 68 zaliczonych, 0 pominiętych |
| CTest w `sanitizers` | 68 testów | 68 zaliczonych, 0 pominiętych |
| `format-check` | 55 plików `.h` i `.cc` | OK |
| `cpplint` | 55 plików `.h` i `.cc` | OK |
| `no-exceptions` | 49 plików z `libs/` i `apps/` | OK |
| clang-tidy | 22 jednostki (9 hosta, 13 z CAPI), w tym `tests/integration/receiver.cc` | 0 zgłoszeń z położeniem w kodzie objętym bramką, 0 nieudanych jednostek |
| `-fanalyzer` | 16 jednostek (4 hosta, 12 z CAPI) | 10 skutecznych według kanarka, 6 nieskutecznych, 0 nieudanych, 76 ostrzeżeń nieblokujących |

`no-skipped-tests` potwierdza w obu logach 0 pominiętych. Test
`ScenarioReaderFileTest.ReadsDecimalDotWithDecimalCommaLocale` ma wynik
`Passed` w obu przebiegach. `sanitizers` uruchamia testy z ASan i UBSan.
Kontrole formatowania, stylu i analizy są krokami `ci`.

Log `ci` potwierdza objęcie odbiorcy po poprawkach F3-09 wierszem
`clang-tidy: kod testowy z CAPI: tests/integration/receiver.cc` (D-043).
Między początkiem kroku clang-tidy i jego podsumowaniem w logu są 22 wiersze
`warnings generated.` z sumą 438 649. Są to surowe liczniki Clanga
sprzed filtrowania diagnostyki. W tym kroku log nie zawiera żadnego
zgłoszenia z plikiem i wierszem ani nieudanej jednostki.

**Jednostki sprawdzane przez `-fanalyzer` (D-030).** Lista z baz
`compile_commands.json` w `build/ci/` i `build/ci/capi/`. Log wymienia sześć
nieskutecznych jednostek. Dla każdej z pozostałych dziesięciu GCC zgłosił
błąd kontrolny (kanarka).

| Katalog | Skuteczne według kanarka | Nieskuteczne i powód |
|---|---|---|
| `apps/radar_provider/` | `error_conversion.cc`, `frame_conversion.cc`, `provider_app.cc` | `main.cc`, `object_list_host.cc` (limit pamięci) |
| `apps/fcw_consumer/` | `consumer_app.cc`, `rate_limited_log.cc`, `type_conversion.cc` | `object_list_receiver.cc`, `warning_publisher.cc` (limit pamięci), `main.cc` (brak kanarka bez zgłoszenia limitu) |
| `libs/fcw_core/src/` | `object_validator.cc`, `ttc.cc`, `warning_logic.cc` | — |
| `libs/fcw_error_domain/src/` | `fcw_error_domain.cc` | — |
| `libs/scenario_reader/src/` | — | `scenario_reader.cc` (brak kanarka bez zgłoszenia limitu; w F2-10b wykazano wyczerpanie budżetu grafu) |

Bramka wypisuje wspólną etykietę „limit pamięci/czasu”. W tym przebiegu
trzy procesy GCC zgłosiły `out of memory`, a jeden `std::bad_alloc`.
Log nie zgłasza przekroczenia limitu czasu. Zgodnie z D-030 wynik pozostaje
nieblokujący, a wykrycie kanarka daje tylko częściowy obraz pokrycia
(próby F2-10b).

**Ostrzeżenia nieblokujące.** Wszystkie 76 to
`-Wanalyzer-use-of-uninitialized-value` dla wartości `<unknown>`.
Rozkład to 28 w `expected.h`, 12 w `provider_app.cc`, 9 w
`frame_conversion.cc`, 8 w `scenario_reader.cc`, 6 w `type_conversion.cc`,
5 w `object_validator.cc`, 4 w `warning_logic.cc` i 4 bez pliku
(`cc1plus`). W `ci.log` można je policzyć poleceniem
`rg -c 'warning:.*\[-Wanalyzer-use-of-uninitialized-value\]$' ci.log`.
Uzasadnienie statusu tych ostrzeżeń jest w sekcji 3 (D-018).

W F3-12 wykonano tylko te dwa przebiegi. Wykrywalność podłożonych błędów
opisują wcześniejsze próby. Świeżego buildu z CAPI, uruchomienia na
Machine1 i serii zamknięć pod obciążeniem (D-045) nie sprawdzano.
Po pomiarze HEAD przesunął się do `58836e0` (D-046 i zlecenie F3-13).
Ten commit zmienia wyłącznie dokumentację, więc wynik zachowano z
faktycznie sprawdzonego `660c396`.

### Skrypty Pythona i powłoki (F3-18, AUD-19)

Git śledzi **22 pliki `.py` i 22 pliki `.sh`** według
`git ls-files -- '*.py'` i `git ls-files -- '*.sh'`. Wykaz jest taki sam
w rewizji audytu `87cdcb9` i w `21e7b15`.

- `cmake/` (`py`, 1) `fcw_quality.py`.
- `scripts/` (`sh`, 18) `capi_up.sh`, `f0_build.sh`, `f0_config.sh`,
  `f0_probe_run.sh`, `f0_run.sh`, `f0_stop.sh`, `f1_contract_run.sh`,
  `f1_find_service_run.sh`, `f1_latency_run.sh`, `fcw_deploy.sh`,
  `fcw_live.sh`, `fcw_log_color.sh`, `fcw_pair_eval_check.sh`,
  `fcw_pair_test.sh`, `fcw_probe_eval.sh`, `fcw_probe_run.sh`, `fcw_run.sh`,
  `fcw_stop.sh`.
- `scripts/lib/` (`py`, 12) `f1_contract_eval.py`, `f1_find_service_eval.py`,
  `f1_latency_eval.py`, `fcw_clock.py`, `fcw_emd_log.py`, `fcw_emd_watch.py`,
  `fcw_frame_lag.py`, `fcw_live_view.py`, `fcw_live_view_test.py`,
  `fcw_operator_check.py`, `fcw_pair_eval.py`, `fcw_sm_patch.py`.
- `scripts/lib/` (`sh`, 4) `capi_common.sh`, `f1_probe_common.sh`,
  `fcw_live_common.sh`, `fcw_run_common.sh`.
- `tests/integration/` (`py`, 4) `evaluate.py`, `evaluate_test.py`,
  `extract_logs.py`, `extract_logs_test.py`.
- `tools/scenario_gen/` (`py`, 5) `download_open_acc.py`,
  `expected_results.py`, `generate_scenarios.py`, `scenario_format.py`,
  `validate_scenarios.py`.

Bramka `lint` nie obejmuje tych skryptów analizą statyczną (D-043).
CTest w `ci` uruchamia `tests/integration/evaluate_test.py` i
`tests/integration/extract_logs_test.py`. Zestaw 21 testów podglądu
(D-046) w `scripts/lib/fcw_live_view_test.py` uruchamia się ręcznie.
Pozostaje poza CTest i `ci` go nie uruchamia.

```bash
python3 scripts/lib/fcw_live_view_test.py
```

W zapisanym przebiegu F3-13 wszystkie 21 testów przeszło
(`~/OpenBot/Shared/fcw_logs/f3/f3-13/checks/unit_tests.txt`).

### Historyczny: F3-05a (2026-12-16)

Czysta kopia: `git clone` z HEAD `5567bc0` + zmiany F3-05a + gotowe buildy z
kontenera (`build/capi`, `build/capi-test-receiver`). Komendy uruchomione przez
blokadę `build/container.lock`. Logi:
`~/OpenBot/Shared/fcw_logs/f3/f3-05a/`. Pliki z katalogu `f3/f3-05/` są
podane z nazwą katalogu.

| Komenda | Wynik | Czas | Log |
|---|---|---|---|
| `cmake --workflow --preset ci` | exit 0 | 104 s | `ci.log` |
| `cmake --workflow --preset sanitizers` | exit 0 | nie mierzono (F3-05: 8 s) | `sanitizers.log` |

| Bramka w `ci` | Sprawdzone | Wynik |
|---|---|---|
| ctest | 68 testów | 68 przeszło, 0 pominiętych (tak samo w `sanitizers`) |
| format-check | 55 plików `.h` i `.cc` | OK |
| cpplint | 55 plików `.h` i `.cc` | OK |
| no-exceptions | 49 plików z `libs/` i `apps/` | OK |
| clang-tidy | 22 jednostki (9 hosta, 13 z CAPI) | 0 nieudanych |
| `-fanalyzer` | 16 jednostek (4 hosta, 12 z CAPI) | 0 nieudanych, 10 skutecznych, **6 nieskutecznych** |

Lista jednostek clang-tidy: `f3/f3-05/jednostki.log` + `receiver.cc`.
`-fanalyzer` bierze z niej wszystko poza 6 plikami z `tests/`.

**Jednostki nieskuteczne dla `-fanalyzer` (D-030).** GCC przerwał analizę
przed końcem pliku, więc brak zgłoszeń nic tam nie znaczy. Nie blokuje to
`ci`, a log wymienia te pliki. Nadal sprawdza je clang-tidy i `-Werror`.

| Plik | Dlaczego |
|---|---|
| `apps/radar_provider/main.cc`, `object_list_host.cc` | limit pamięci 4 GiB; nagłówki ara::com |
| `apps/fcw_consumer/object_list_receiver.cc`, `warning_publisher.cc` | limit pamięci 4 GiB; nagłówki ara::com |
| `libs/scenario_reader/src/scenario_reader.cc` | brak kanarka: budżet grafu 20 nie wystarcza (F2-10b). Plik sprawdzają też testy z ASan i UBSan |
| `apps/fcw_consumer/main.cc` | brak kanarka bez limitu pamięci i czasu; prawdopodobnie też budżet grafu, nie badane osobno |

**Ostrzeżenia nieblokujące: 76**, wszystkie
`-Wanalyzer-use-of-uninitialized-value` i wszystkie o zmiennej bez nazwy
(`<unknown>`). Innych ostrzeżeń `-fanalyzer` nie zgłosił
(podział na pliki z F3-05: `f3/f3-05/ostrzezenia.log`; liczba w
F3-05a ta sama).

| Plik | Zgłoszenia |
|---|---|
| `libs/fcw_core/include/fcw_core/expected.h` | 28 |
| `apps/radar_provider/provider_app.cc` | 12 |
| `apps/radar_provider/frame_conversion.cc` | 9 |
| `libs/scenario_reader/src/scenario_reader.cc` | 8 |
| `apps/fcw_consumer/type_conversion.cc` | 6 |
| `libs/fcw_core/src/object_validator.cc` | 5 |
| `libs/fcw_core/src/warning_logic.cc` | 4 |
| bez położenia w pliku (`cc1plus`) | 4 |

Dlaczego nie blokują: GCC 13 zgłasza tę regułę fałszywie przy zwracaniu obiektu
przez wartość (D-018). Przejrzane miejsca z położeniem pasują do tego wzorca:
funkcje tworzą i zwracają `Expected`, `Result` albo listę obiektów, a pola
mają wartości. To ocena z czytania kodu. Nie potwierdza jej narzędzie do
niezainicjowanej pamięci (MSan, Valgrind); ASan i UBSan takich błędów nie
szukają.

**`tests/integration/receiver.cc`** (odbiorca testowy z F3-02, D-043):

| Kontrola w `ci` | Obejmuje `receiver.cc`? |
|---|---|
| format-check, cpplint | tak |
| clang-tidy | **tak, od F3-05a**; log wymienia ten plik z nazwy |
| `-fanalyzer` | nie: plik kończy się limitem pamięci (próba F3-05, `f3/f3-05/receiver.log`) |
| no-exceptions | nie (obejmuje tylko kod produkcyjny) |

Próby w kopii (`proby.log`):

| Przypadek | Wynik |
|---|---|
| podłożony pominięty `Result` w `receiver.cc` | clang-tidy exit 1, `bugprone-unused-return-value` z plikiem i wierszem |
| brak `build/capi-test-receiver` | clang-tidy exit 1, komunikat z gotową komendą buildu |
| baza jest, ale bez `receiver.cc` | jak wyżej |
| `sanitizers` bez bazy odbiorcy | exit 0 |

Komenda z komunikatu, skopiowana bez zmian i uruchomiona w repo, kończy się
kodem 0 (`komenda_odbiorcy.log`). Katalog buildu już istniał, więc był to
build przyrostowy.

**Próby pominiętego testu** (F3-05, kopia, preset `debug`,
`f3/f3-05/proby_negatywne.log`):

| Przypadek | Wynik |
|---|---|
| usunięte `build/debug/locale`, potem `ctest` i `no-skipped-tests` | `ctest` exit 0, `no-skipped-tests` exit 1 z nazwą testu i powodem |
| `localedef` kończy się błędem, cały workflow | ostrzeżenie przy konfiguracji, workflow exit 1 |
| brak pliku z wynikiem testów | exit 1 |
| po naprawie, cały workflow | exit 0, 68 testów, 0 pominiętych |

### F2-10b (2026-12-16), skuteczność `-fanalyzer`: podstawa obecnych ustawień

Pliki z tabel podłożonych błędów nie zmieniły się od tej próby, więc jej
wyniki nadal obowiązują.

Logi: `~/OpenBot/Shared/fcw_logs/f2/f2-10b_*`. Repo: HEAD `0a0f6eb` + zmiany
F2-10b.

**Wynik w repo** (przez `flock build/container.lock`): `ci` → rc=0 w 103,8 s,
testy 66/66, `analyze`: 16 jednostek, 10 skutecznych, 6 nieskutecznych,
nieudanych 0 (`f2-10b_repo_ci.log`). `sanitizers` → rc=0, testy 66/66, budowa
przyrostowa (`f2-10b_repo_sanitizers.log`).

**Rozpoznawanie braku pamięci.** Pierwszy przebieg `ci` z nowymi opcjami dał
rc=1 bez błędu w kodzie: GCC zakończył jedną jednostkę ara::com komunikatem
`std::bad_alloc` zamiast `out of memory`, a bramka znała tylko drugi. Postać
komunikatu zmienia się między przebiegami. Teraz oba znaczą „NIESKUTECZNA
(limit pamięci/czasu)”. Inny wewnętrzny błąd GCC oraz błąd wypisany przed
przerwaniem nadal dają rc=1. Sprawdzone atrapą kompilatora, 4 przypadki
(`f2-10b_limit_pamieci.log`).

**Przyczyna.** Kanarek był dodany dobrze. Winne były dwa ustawienia GCC 13:

1. **Budżet grafu całego pliku.** GCC liczy stany wszystkich funkcji razem,
   także z `std::vector` i `ara::core::Result`. Po przekroczeniu budżetu kończy
   pracę i nie sprawdza reszty funkcji. Komunikat „analysis bailed out early”
   (`-Wanalyzer-too-complex`) ma położenie w nagłówku systemowym, więc GCC go
   ukrywa. Widać go z `-Wsystem-headers`: w `frame_conversion.cc`
   `stl_vector.h:495`, w `provider_app.cc` `ara/core/result.h:146`.
   Wykrycie kanarka wraca przy budżecie 10 w `frame_conversion.cc` i 20 w
   `provider_app.cc`.
2. **Porzucanie ścieżki po zgłoszeniu.** Fałszywe
   `use-of-uninitialized-value` (sekcja 3) kończyło analizę ścieżki. W
   `frame_conversion.cc` sam większy budżet przywracał kanarka, ale z 11
   podłożonych użyć po zwolnieniu GCC widział 1. Z
   `-fno-analyzer-suppress-followups` widzi 11.

**Jednostki przed i po** (pełny cel `analyze`, ta sama kopia repo):

| Jednostka | Przed | Po |
|---|---|---|
| `libs/fcw_core/src/object_validator.cc`, `ttc.cc` | skuteczna | skuteczna |
| `libs/fcw_error_domain/src/fcw_error_domain.cc` | skuteczna | skuteczna |
| `apps/radar_provider/error_conversion.cc` | skuteczna | skuteczna |
| `apps/radar_provider/frame_conversion.cc`, `provider_app.cc` | nieskuteczna | **skuteczna** |
| `libs/fcw_core/src/warning_logic.cc` | nieskuteczna | **skuteczna** |
| `apps/fcw_consumer/consumer_app.cc`, `rate_limited_log.cc`, `type_conversion.cc` | nieskuteczna | **skuteczna** |
| `libs/scenario_reader/src/scenario_reader.cc` | nieskuteczna | nieskuteczna (budżet 20 nie wystarcza) |
| `apps/radar_provider/object_list_host.cc`, `main.cc` (ara::com) | nieskuteczna | nieskuteczna (limit pamięci) |
| `apps/fcw_consumer/object_list_receiver.cc`, `warning_publisher.cc` (ara::com) | nieskuteczna | nieskuteczna (limit pamięci) |
| `apps/fcw_consumer/main.cc` | nieskuteczna | nieskuteczna |
| **Razem skutecznych** | **4 z 16** | **10 z 16** |

| Koszt `analyze` | Przed | Po | Limit |
|---|---|---|---|
| czas całego celu | 51 s | 88 s | – |
| największy proces | 3,94 GiB | 3,97 GiB | 4 GiB |

Limit czasu na jednostkę zmniejszony z 900 s do 300 s. Najdłuższa jednostka,
która kończy się sama (`scenario_reader.cc`), trwa ok. 84 s bez obciążenia.
Pliki z ara::com kończą się po ok. 35 s limitem pamięci; przy braku wolnej
pamięci na hoście trwało to ponad 5 minut. Na mocno obciążonym hoście
jednostka może przez to trafić na listę nieskutecznych; log to pokaże.

**„Skuteczna” nie znaczy pełna.** Kanarek dowodzi, że GCC doszedł do końca
pliku, nie że sprawdził każdą ścieżkę. Podłożony błąd wstawiano kolejno po
instrukcjach w treści pliku, po jednym na kompilację
(`f2-10b_miejsca.log`; kanarek wykryty we wszystkich przypadkach):

| Plik | Użycie po zwolnieniu | Wyciek |
|---|---|---|
| `frame_conversion.cc` | 11 z 11 | 11 z 11 |
| `provider_app.cc` (co drugie miejsce) | 46 z 46 | **43 z 46** |
| `warning_logic.cc` | 62 z 62 | **52 z 62** |

Dlaczego wycieki giną mimo kanarka:

- `warning_logic.cc` i 1 miejsce w `provider_app.cc`: GCC trzyma najwyżej 8
  stanów na punkt programu i dalsze porzuca. W `warning_logic.cc` wszystkie 10
  miejsc leży w pętli po obiektach.
- 2 miejsca w `provider_app.cc`: GCC znajduje wyciek, ale podaje położenie w
  nagłówku SDK (`ara/core/result.h:864`), więc zgłoszenie jest ukryte.

Wycieki na ścieżkach wykonywanych w testach jednostkowych łapie preset
`sanitizers` (ASan).

**Próba końcowa na bramce** (kopia repo, po jednym wycieku w
`frame_conversion.cc` i `provider_app.cc`): stara bramka exit 0, nowa exit 1
z oboma zgłoszeniami (`f2-10b_podlozone_*.log`).

Nie sprawdzono:

- miejsc podłożenia błędu w `apps/fcw_consumer` (wiadomo tylko, że kanarek
  jest wykryty) i innych rodzajów błędów;
- czy stary budżet 3 dawał w plikach z ara::com użyteczny wynik częściowy;
- czy podział `scenario_reader.cc` na mniejsze pliki pomógłby. To zmiana w
  kodzie, poza zakresem zadania.

Skutek uboczny: log `analyze` urósł z ok. 300 do ok. 3700 wierszy, bo
fałszywych `use-of-uninitialized-value` jest więcej. Nadal nie blokują.

### Historyczny: F2-10a (2026-12-16, HEAD `3ddc2a2` + zmiany F2-10a)

Logi: `~/OpenBot/Shared/fcw_logs/f2/f2-10a_*`.

Repo, `flock build/container.lock cmake --workflow --preset ci`: **exit 0**
(`f2-10a_repo_ci.log`). 66/66 testów; format-check i cpplint 34 pliki;
`no-exceptions` 29 plików; clang-tidy 10 jednostek (9 hosta, 1 z CAPI), 0
nieudanych; `-fanalyzer` 5 jednostek, 0 nieudanych, 2 nieskuteczne (te same
co w F2-02). Aplikacji Developerów jeszcze nie było w repo.

**Próba z podłożonymi błędami** (kopia commitu w `/tmp/f210a/repo`, pełne
`ci`; baza syntetyczna: flagi kontenera z `fcw_error_domain` przepisane na
`apps/radar_provider/main.cc`; `f2-10a_trial.log`). We wszystkich przypadkach
build, testy, format-check i cpplint przechodzą; `ci` zatrzymuje dopiero
`no-exceptions`.

| Przypadek | `ci` |
|---|---|
| 1. `apps/`: nazwy w komentarzu i literale, funkcja `format_at(` | exit 0 |
| 2. `apps/`: `std::stoi(text)` | exit 1 |
| 3. `apps/`: `values.at(0)` | exit 1 |
| 4. `apps/`: `ptr->at(0)` | exit 1 |
| 5. `libs/fcw_core`: `std::stoi(text)` | exit 1 |
| 6. `libs/fcw_core`: `values.at(0)` | exit 1 |
| 7. `libs/fcw_core`: nazwy w komentarzu i literale, funkcja `format_at(` | exit 0 |

Dodatkowo 56 krótkich przypadków (24 poprawne, 32 błędne, w tym każda nazwa z
listy), wszystkie ocenione dobrze (`f2-10a_lex.log`).

### Historyczny: F2-10 (2026-12-16, HEAD `021258f` + zmiany F2-10)

Logi w `~/OpenBot/Shared/fcw_logs/f2/`, pliki `f2-10_*`.

| Przebieg | `ci` | `sanitizers` |
|---|---|---|
| repo, z `libs/fcw_error_domain` w pracy (F2-09) i bazą `build/orch_capi` | exit 0 | exit 0 |
| kopia repo bez `libs/fcw_error_domain` | exit 0 | exit 0 |

Repo, `ci`: 66/66 testów; format-check i cpplint 34 pliki; `no-exceptions`
29 plików; clang-tidy 10 jednostek (9 hosta, 1 z CAPI), 0 nieudanych;
`-fanalyzer` 5 jednostek, 0 nieudanych, 2 nieskuteczne (te same co w F2-02).

**Próba z podłożonymi błędami** (kopia w `/tmp/f210/repo`, nie repo; baza
syntetyczna: prawdziwe flagi kontenera dla atrapy `radar_provider`
przepisane na `apps/radar_provider/main.cc`; `f2-10_trial.log`). `ci`
zatrzymuje się dopiero na podanej kontroli: build, testy, format-check i
cpplint przechodzą.

| Przypadek | `ci` | Zgłasza |
|---|---|---|
| 1. czysty kod, 4 słowa w komentarzu i napisie, `static_cast<void>(Check(1))` | exit 0 | – |
| 2. `throw` w `apps/radar_provider/main.cc` | exit 1 | `no-exceptions`; także `bugprone-exception-escape`, bo to `main()` |
| 3. `ValueOrThrow()` w kodzie z CAPI | exit 1 | `no-exceptions` (clang-tidy go nie widzi) |
| 4. pominięty `ara::core::Result` w kodzie z CAPI | exit 1 | `bugprone-unused-return-value` |
| 5. `Result` w zmiennej, której nikt nie czyta | exit 1 | `bugprone-unused-local-non-trivial-variable` |
| 6. pominięty `Expected` w `libs/fcw_core` | exit 1 | `bugprone-unused-return-value` |
| 7. 4 słowa w komentarzu w `libs/fcw_core` | exit 0 | – |

Dodatkowo: 30 krótkich przypadków dla rozpoznawania komentarzy i napisów (14
poprawnych, 16 błędnych), wszystkie ocenione dobrze; składnie pominięcia
wyniku w `f2-10_forms.log`. Atrapy Integratora na prawdziwej bazie z kontenera
nie mają pominiętych wyników; zostają 3 znane uwagi z F2-02
(`f2-10_stubs_clang-tidy.log`).

### Historyczny: F2-02 (2026-12-16, HEAD `6efe752` + zmiany F2-02)

Logi w `~/OpenBot/Shared/fcw_logs/f2/`.

**Host, `cmake --workflow --preset ci`: exit 0** (`f2-02_ci_host.log`).

| Bramka | Sprawdzone | Wynik |
|---|---|---|
| build (`-Werror`) | `fcw_core`, `scenario_reader`, testy | OK |
| ctest | 66 testów | 66/66 OK |
| format-check, cpplint | 32 pliki | OK |
| kod z CAPI | 0 plików `.cc` w `FCW_CAPI_DIRS` | `POMINIĘTE` (aplikacji jeszcze nie ma) |
| clang-tidy | 9 jednostek hosta | 0 nieudanych |
| `-fanalyzer` | 4 jednostki | 0 nieudanych; skuteczna w 2, **nieskuteczna w 2** (`warning_logic.cc`, `scenario_reader.cc`) |

**Kanarek `-fanalyzer`.** Analizator potrafi po cichu nic nie zrobić (np. po
przekroczeniu budżetu). Dlatego `analyze` dokleja do każdej jednostki
`-include fcw_analyzer_canary.h` (plik w katalogu buildu) ze znanym wyciekiem
`malloc`. Kanarek jest usuwany z logu. Jeśli jednostka przeszła bez
zgłoszenia kanarka, log podaje ją jako „analiza NIESKUTECZNA”. Kod wyjścia
zostaje 0 (nieskuteczność to ograniczenie narzędzia, nie błąd w kodzie), ale
lista jest jawna, nie „OK”.

Gdzie kanarek nie był wykrywany w F2-02 (GCC 13.3, budżet 3 dla CAPI i 5 dla
hosta). **Pierwszy wiersz okazał się zbyt ogólny**: dotyczył małych plików
próbnych, a w prawdziwym kodzie z loggerem i typami ara-gen budżet się kończył.
Aktualna lista jest w F2-10b:

| Jednostka | Kanarek |
|---|---|
| zwykły `.cc`, `.cc` z loggerem ara::log, `.cc` z typami ara-gen | wykryty |
| `.cc` z `ara/core/initialization.h`, proxy albo skeletonem ara::com | **niewykryty** |
| `libs/fcw_core/src/warning_logic.cc` | **niewykryty** (`-Wanalyzer-too-complex`: analiza przerwana na `Expected`) |
| `libs/scenario_reader/src/scenario_reader.cc` | **niewykryty** (bez komunikatu) |

Wniosek (nadal aktualny): logikę aplikacji trzymać w `.cc` bez nagłówków ara::com i
`initialization.h` (D-017). `main.cc` z ara::com sprawdza w praktyce tylko
clang-tidy i `-Werror` w kontenerze.

**Kod z CAPI, baza z prawdziwego buildu w kontenerze** (atrapy Integratora,
`scripts/fcw_deploy.sh fcw --apps-dir apps/f1_contract_probe/fcw_stubs`;
host z `FCW_CAPI_DIRS` = katalogi atrap):

| Bramka | Wynik | Log |
|---|---|---|
| baza | znaleziona w `config/fcw/.build/compile_commands.json`, ścieżki przepisane bez błędów | `f2-02_stubs_clang-tidy.log` |
| clang-tidy | exit 1: 3 uwagi `performance-unnecessary-value-param` w `fcw_stubs/fcw_consumer/main.cc` (77:24, 77:60, 150:59) oraz 2 `performance-inefficient-string-concatenation` w `tests/scenario_reader_test.cc` (wtedy w pracy, F2-04b; w późniejszym `ci` plik przechodzi clang-tidy) | `f2-02_stubs_clang-tidy.log` |
| `-fanalyzer` | exit 0; oba `main.cc` nieskuteczne (limit pamięci) | `f2-02_stubs_analyze.log` |

**Próba z podłożonymi błędami** (kopia repo w `/tmp/f202/repo`, nie repo;
baza złożona z prawdziwych flag kontenera dla `apps/f1_contract_probe`;
`FCW_CAPI_DIRS` = `common`, `provider`, `consumer` sondy;
`f2-02_trial_summary.log`). W kopii najpierw usunięto 9 uwag clang-tidy w
kodzie sondy:

| Plik w `apps/f1_contract_probe/` | Wiersze | Reguła |
|---|---|---|
| `common/probe_common.cc` | 136, 158, 164, 168 | `performance-avoid-endl` |
| `consumer/src/main.cc` | 99:24, 99:60, 193:59 | `performance-unnecessary-value-param` |
| `provider/src/main.cc` | 125:72 | `performance-unnecessary-value-param` |
| `provider/src/main.cc` | 96:41 | `bugprone-implicit-widening-of-multiplication-result` |

| Przypadek | clang-tidy | `-fanalyzer` |
|---|---|---|
| 1. czysty kod (11 jednostek: 8 hosta, 3 z CAPI) | exit 0 | exit 0 (nieskuteczne: oba `main.cc` sondy i 2 pliki hosta) |
| 2. błąd w `probe_common.cc` i `consumer/src/main.cc` (`long`, rzutowanie w stylu C, `malloc` bez sprawdzenia i bez `free`) | exit 1: `google-readability-casting` i `google-runtime-int` w obu plikach | exit 1: `probe_common.cc:178` `analyzer-possible-null-dereference`, `:179` `analyzer-malloc-leak`; w `consumer/src/main.cc` **niewykryty** (jednostka na liście nieskutecznych) |
| 3. nowy `consumer/src/extra.cc` bez bazy | exit 1, lista plików | exit 1, lista plików |
| 4. `apps/radar_provider/main.cc`, domyślne `FCW_CAPI_DIRS`, bez buildu w kontenerze | exit 1 | exit 1 |
| 5. `-fanalyzer` bez parametru budżetu na pliku ze skeletonem (limit 5 GB) | – | `out of memory` po 31 s |

Uwaga do próby: podwójne `free` łapie już kompilator (`-Werror=use-after-free`
w GCC 13), nie analizator, więc dowód dla `-fanalyzer` to wyciek i
dereferencja `NULL`.

### Historyczny: F1-03 (2026-12-15 22:47 CET, commit `c2d8f15` + zmiana `analyze`)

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

### Czego clang-tidy i `-fanalyzer` nie sprawdzają (stan F3-12)

- **Ograniczenia kontroli REQ-16 i REQ-17**: lista w sekcji 2.
- **Prób F0 i F1** (`apps/f0_smoke`, `apps/f1_contract_probe`), kodu
  generowanego w `gen/` i diagnostyki z systemowych nagłówków SDK. Pliki
  prób są poza ustawionymi katalogami analizy, a nagłówki SDK i generowane
  służą do odczytu typów i składni.
- **Skryptów Pythona i powłoki** (D-043), w tym `scripts/fcw_probe_run.sh`
  i podglądu na żywo z F3-13. Wykaz i zakres testów są w sekcji F3-18.
- **Pełnej zawartości 6 jednostek nieskutecznych w `-fanalyzer`**. Bieżąca
  lista i przyczyny są w F3-12. Jednostki sprawdza clang-tidy, a D-030
  pozostawia ograniczenie GCC widoczne w logu bez blokowania `ci`.
- **Części ścieżek w jednostkach skutecznych według kanarka**. W próbach
  F2-10b GCC przeoczył m.in. 3 z 46 wycieków w `provider_app.cc` i 10 z 62
  w `warning_logic.cc`. D-017 i D-030 wymagają, by logika aplikacji była
  w plikach bez `ara/core/initialization.h` i nagłówków `ara::com`.
- **`tests/` w `-fanalyzer`**. Dotyczy też odbiorcy
  `tests/integration/receiver.cc`, którego clang-tidy sprawdza zgodnie
  z D-043.
- **Zachowania na Machine1**. Host analizuje kod z CAPI przy użyciu GCC 13
  i clang 19. Build produktu z `-Werror` korzysta z GCC 9.4 w kontenerze,
  a zachowanie w uruchomionym systemie sprawdzają osobne przebiegi.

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

- **Ograniczenia GCC 13** pozostają jawne zgodnie z D-030. Bieżący wykaz
  nieskutecznych jednostek i ostrzeżeń nieblokujących jest w F3-12.
- **Seria zamknięć i wznowień pod pełnym obciążeniem CPU** pozostaje
  znanym ograniczeniem eksploatacyjnym. D-045 zamyka dalsze próby. Hostowe
  `ci` i `sanitizers` nie uruchamiają tego scenariusza.

Zamknięte punkty bramki: build i analiza CAPI od F2-02 (sekcje 2 i 4),
wykrywanie pominiętych testów od F3-05 oraz clang-tidy dla odbiorcy od
F3-05a. Wymagane buildy przed `ci` opisuje `reports/build.md`, sekcja
„Świeża kopia”. Uwagi z prób i atrap F1 są wynikiem historycznym F2-02,
poza bieżącą bramką.
