# Wdrożenie FCW na Machine1

Właściciel: Integrator CAPI. Pliki z tego katalogu i kontrakt z `model/` są wspólne dla wszystkich wdrożeń; `scripts/fcw_deploy.sh` składa je w jeden model dla `config.sh`.

| Plik | Zawartość |
|---|---|
| `someip/fcw_someip_deployments.arxml` | wdrożenie SOME/IP obu usług, wersja 1.0 |
| `machine1/fcw_someip_instances.arxml` | instancje usług i porty UDP na Machine1 |
| `machine1/fcw_iam_grants.arxml` | uprawnienia IAM (Machine1 ich dziś nie egzekwuje) |

## Identyfikatory

| | ObjectList | DriverWarning |
|---|---|---|
| ID usługi | 3101 (0x0C1D) | 3102 (0x0C1E) |
| ID instancji | 1 | 1 |
| event lub notifier | `object_list`: 1 (na łączu 0x8001) | `driver_warning`: 2 (na łączu 0x8002) |
| metoda GET | brak | 16 (0x0010) |
| SET | brak | brak |
| grupa eventów | 1 | 2 |
| port UDP nadawcy | 5201 | 5202 |

Zajęte gdzie indziej: ID usług CAPI 30–120, `apps/f0_smoke` 3001 i 3002; porty UDP 5000, 5001, 5101, 5102, 13400, 30928, 32000, 32001.

Serializacja jest domyślna: lista ma pole długości 4 B, struktury nie mają pola długości ani TLV, kolejność bajtów big-endian. 32 obiekty to 684 B danych, z nagłówkiem SOME/IP 700 B.

Mapowania portów procesów (`SERVICE-INSTANCE-TO-PORT-PROTOTYPE-MAPPING`), function group, software cluster i kanały logów należą do modelu konkretnego wdrożenia: FCW w `fcw/model/` (niżej), próby w `apps/f1_contract_probe/model/`. `fcw_deploy.sh` kopiuje do każdego wdrożenia tylko `someip/` i `machine1/`, nigdy `fcw/`.

## FCW: radar_provider i fcw_consumer (F2-01, D-024)

Obie aplikacje są w jednym projekcie SDK (`fcw/CMakeLists.txt`), w jednym software cluster `Fcw` i w jednej function group `FcwGroup`. Jedna komenda buduje je z CAPI, wdraża razem na Machine1 i uruchamia.

### Komendy (host albo kontener CAPI)

```bash
scripts/fcw_run.sh --scenario data/scenarios/ccrs.csv            # build + wdrożenie + start, oba procesy
scripts/fcw_stop.sh                                               # FcwGroup.Off, kontrola kodów wyjścia, stop platformy
scripts/fcw_run.sh --scenario data/scenarios/ccrs.csv --duration 20   # start, 20 s, stop
scripts/fcw_run.sh --scenario PLIK --state ProviderOnly           # albo ConsumerOnly (testy kolejności startu, F3)
scripts/fcw_run.sh --scenario PLIK --no-deploy                    # bez builda; para musi być wdrożona
```

- `--scenario`: plik w repo (tylko repo widać w kontenerze). Skrypt kopiuje go do `/tmp/fcw_run/scenario.csv`; tę stałą ścieżkę Provider dostaje w manifeście. Zmiana scenariusza nie wymaga nowego wdrożenia.
- Kod wyjścia `fcw_run.sh`: 0, gdy procesy stanu zgłosiły kRunning (log EMD). Po błędzie po starcie platformy skrypt sam ją zatrzymuje. Platforma po sukcesie działa dalej, aż do `fcw_stop.sh`.
- Kod wyjścia `fcw_stop.sh`: 0, gdy każdy proces stanu dostał SIGTERM od EMD i zakończył się kodem 0 w czasie ≤ `--max-stop-ms` (domyślnie 2000 ms = EXIT-TIMEOUT-VALUE, DEC-15), bez wymuszonego kill.
- Logi: `fcw/.run/` (`build.log`, `config.log`, `ara_loader.log` z logami EMD i aplikacji, `fg.log`, `state.txt`, `stop.txt`). Z hosta kopia trafia do `~/OpenBot/Shared/fcw_logs/f2/<czas UTC>-<stan>[-stubs]/`.
- **Log w pamięci (D-042, F3-04).** W czasie przebiegu log konsoli platformy jest w `/dev/shm/fcw_run/ara_loader.log` w kontenerze. `fcw_stop.sh` kopiuje go do `fcw/.run/ara_loader.log` w pułapce EXIT (także po błędzie skryptu): kopia `.part`, `cmp`, zmiana nazwy, potem usunięcie katalogu w `/dev/shm`. Nieudana kopia daje `UWAGA: BLAD: kopia … nieudana; oryginal zostaje w /dev/shm/fcw_run` i kod 1. `fcw_pair_test.sh` czyta ten sam plik na bieżąco. Tryb FILE (pliki `.dlt` w `/var/redirected/`) jest wyłączony; log konsoli ma te same wpisy RADP i FCWC.
- **`--log-on-disk`** (`fcw_run.sh`, `fcw_pair_test.sh`, `fcw_probe_run.sh`): log od razu w `fcw/.run/`, do przebiegu porównawczego. `state.txt` ma wiersz `log memory` albo `log disk`.
- **Miejsce w `/dev/shm` (64 MB).** Start sprawdza wolne miejsce (`df`; minimum 24 MB, w kontenerze zmienna `FCW_SHM_MIN_FREE_MB`) i usuwa stary `/dev/shm/fcw_run`. Zmierzone przyrosty: log pary ok. 3,3 MB/min, CSV jednej sondy z 32 obiektami ok. 3,0 MB/min. Mieści się: sama para ok. 20 min, para i jedna sonda ok. 10 min, para i dwie sondy ok. 7 min.
- `scripts/f1_contract_run.sh` wdraża sondę F1 w miejsce FCW (config.sh wdraża jeden projekt naraz). Potem `fcw_run.sh` trzeba uruchomić bez `--no-deploy`.
- `--stubs`: atrapy z `apps/f1_contract_probe/fcw_stubs/` (sprawdzenie wdrożenia bez prawdziwych aplikacji).

### Pliki `fcw/`

| Plik | Zawartość |
|---|---|
| `CMakeLists.txt` | projekt dla `build.sh -i config/fcw`: `libs/fcw_core`, `libs/fcw_error_domain`, `libs/scenario_reader` (jeśli mają `CMakeLists.txt`), potem `apps/radar_provider` i `apps/fcw_consumer` (wymagane) |
| `cmake/FcwCapiApp.cmake` | funkcja `fcw_capi_add_executable()` (ara-gen, exe, flagi z `cmake/FcwCapi.cmake`, instalacja dla `config.sh`) i `find_package` pakietów ara |
| `cmake/FcwDeployment.cmake` | dane: katalogi ARXML dla ara-gen, nazwy exe i ich ścieżki w modelu |
| `model/app/radar_provider_design.arxml` | exe `/FcwRadarProviderApp/exe/radar_provider`, komponent `provider`, P-port `object_list_PPort` |
| `model/app/fcw_consumer_design.arxml` | exe `/FcwConsumerApp/exe/fcw_consumer`, komponent `consumer`, R-port `object_list_RPort`, P-port `driver_warning_PPort` |
| `model/machine1/radar_provider_deployment.arxml` | proces `radar_provider_process`: argumenty, SCHED_OTHER, stany, mapowanie portu, kanały logów |
| `model/machine1/fcw_consumer_deployment.arxml` | proces `fcw_consumer_process`: stany, mapowania portów, kanały logów |
| `model/machine1/fcw_function_group.arxml` | `FcwGroup`: `Off` (początkowy), `Running`, `ProviderOnly`, `ConsumerOnly` |
| `model/machine1/fcw_distribution.arxml` | software cluster `Fcw` 1.0.0 |
| `model/machine1/fcw_machine_extension.arxml` | logi: aplikacja `RADP` i `FCWC`, poziom Debug, konsola + sieć (bez pliku, D-042) |

Procesy: SCHED_OTHER, priorytet 12, ENTER-TIMEOUT 5,0 s, EXIT-TIMEOUT 2,0 s (DEC-15), `PROCESS-IS-NOT-SELF-TERMINATING`, bez `EXECUTION-DEPENDENCY` (REQ-23). Stany: `Running` uruchamia oba procesy, `ProviderOnly` tylko Providera, `ConsumerOnly` tylko Consumera. Proces działa jako root, katalog roboczy `${ARA_SYSROOT}/ara/swcls/Fcw/1.0.0`, `argv[0]` = nazwa exe.

### Wzorzec dla Developerów

Developer pisze tylko kod i `CMakeLists.txt` w `apps/radar_provider/` albo `apps/fcw_consumer/`. Model, `project()`, `find_package`, ara-gen, flagi ostrzeżeń i `-Werror` daje funkcja `fcw_capi_add_executable()`.

`apps/radar_provider/CMakeLists.txt` (cały plik; listę `SOURCES` dopasować do plików z `docs/architecture.md` 2.3):

```cmake
# Copyright 2026 Borys Strzeboński, Konrad Sawina
fcw_capi_add_executable(radar_provider
  SOURCES
    main.cc
    provider_app.cc
    object_list_host.cc
    frame_conversion.cc
    error_conversion.cc
  LINK_LIBRARIES
    fcw::scenario_reader
    fcw::error_domain)
```

`apps/fcw_consumer/CMakeLists.txt`:

```cmake
# Copyright 2026 Borys Strzeboński, Konrad Sawina
fcw_capi_add_executable(fcw_consumer
  SOURCES
    main.cc
    consumer_app.cc
    object_list_receiver.cc
    warning_publisher.cc
    type_conversion.cc
    rate_limited_log.cc
  LINK_LIBRARIES
    fcw::core
    fcw::error_domain)
```

| | `radar_provider` | `fcw_consumer` |
|---|---|---|
| cel CMake = plik wykonywalny | `radar_provider` | `fcw_consumer` |
| proces na Machine1 | `radar_provider_process` | `fcw_consumer_process` |
| InstanceSpecifier ObjectList | `radar_provider/provider/object_list_PPort` (skeleton) | `fcw_consumer/consumer/object_list_RPort` (proxy) |
| InstanceSpecifier DriverWarning | — | `fcw_consumer/consumer/driver_warning_PPort` (skeleton) |
| nagłówki ara-gen | `fcw/service/objectlist_skeleton.h` | `fcw/service/objectlist_proxy.h`, `fcw/service/driverwarning_skeleton.h` |
| klasy | `fcw::service::skeleton::ObjectListSkeleton` | `fcw::service::proxy::ObjectListProxy`, `fcw::service::skeleton::DriverWarningSkeleton` |
| typy (`fcw/service/impl_type_*.h`) | `ObjectListType`, `RadarObjectType`, `RadarObjectVectorType` | te same oraz `DriverWarningType`, `WarningLevelType` |
| `ara::log::CreateLogger(ctxId, …)` | `"RADP"` | `"FCWC"` |
| argumenty procesu | `--scenario /tmp/fcw_run/scenario.csv --start-delay-ms 3000` | brak |

Szczegóły:

- **Biblioteki.** `fcw::core` (`libs/fcw_core`, nagłówki `#include "fcw_core/ttc.h"` itd.). Biblioteka z ara:: (`fcw_error_domain`) dodaje ustawienia przez `fcw_capi_target_defaults(<cel> NO_GEN)` z `cmake/FcwCapi.cmake`. Biblioteki bez ara:: używają `fcw_target_defaults(<cel> [NO_EXCEPTIONS])`. Testy w `libs/*/CMakeLists.txt` tylko pod `if(FCW_BUILD_TESTS)`: projekt `config/fcw` ustawia `FCW_BUILD_TESTS=OFF`.
- **Nazwy celów bibliotek.** `fcw::core` i `fcw::scenario_reader` (nagłówki `scenario_reader/…`) są w `libs/*/CMakeLists.txt`. `fcw::error_domain` to [PROPOZYCJA] według tego samego wzorca: `add_library(fcw_error_domain …)` + `add_library(fcw::error_domain ALIAS fcw_error_domain)`. Jeśli właściciel biblioteki wybierze inną nazwę, zmienia się tylko `LINK_LIBRARIES`.
- **Własne nagłówki aplikacji:** funkcja dodaje korzeń repo jako katalog include, więc `#include "apps/radar_provider/provider_app.h"`. Strażnik nagłówka liczony przez cpplint od korzenia repo: `APPS_RADAR_PROVIDER_PROVIDER_APP_H_`. Sama nazwa (`#include "provider_app.h"`) nie przejdzie: cpplint zgłasza `build/include_subdir`. Konwencja to [PROPOZYCJA] Integratora.
- **Nagłówki ara-gen** są `-isystem` (ostrzeżenia z kodu generowanego nie zatrzymują `-Werror`). Kod generowany jest w `config/fcw/.build/gen/<exe>/`; nie poprawia się go ręcznie.
- **Argumenty Providera:** każdy napis to osobny `argv[i]`: `argv[1]="--scenario"`, `argv[2]="/tmp/fcw_run/scenario.csv"`, `argv[3]="--start-delay-ms"`, `argv[4]="3000"`. Ścieżka zawsze bezwzględna (D-021). Nazwy opcji to [PROPOZYCJA] Integratora: w dokumentach nie ma nazw, jest tylko ich treść.
- **Cykl życia** (wzorzec: `apps/f1_contract_probe/consumer/src/main.cc` i `fcw_stubs/`): `ara::core::Initialize()` tylko w `main.cc` (D-017); obsługa SIGTERM przez `sigaction` i flagę `std::atomic_bool`; skeletony: `Create`, w Consumerze `driver_warning.Update(kUnavailable)` przed `OfferService()` (REQ-24); potem `ReportExecutionState(kRunning)`; ObjectList w Consumerze przez `StartFindService` (REQ-23), `StopFindService` po znalezieniu albo przy zamykaniu, gdy usługi nie znaleziono (F1-09); po SIGTERM `StopOfferService`, `Deinitialize()`, kod 0 w ≤ 2 s.
- **Logi** aplikacji (`RADP`, `FCWC`) i EMD trafiają do `/dev/shm/fcw_run/ara_loader.log`, a po zatrzymaniu do `fcw/.run/ara_loader.log`.

Sprawdzenie wdrożenia atrapami (te same nazwy, ścieżki i wzorzec CMake): `scripts/fcw_run.sh --stubs --scenario apps/f1_contract_probe/fcw_stubs/stub_scenario.csv --duration 8`.

## Odbiorca testowy na Machine1 (F3-04)

Sonda `fcw_test_receiver` z `tests/integration/` jest wdrażana tylko na żądanie: `scripts/fcw_deploy.sh fcw --test-receiver`. Zwykłe `fcw_deploy.sh fcw` (także w `fcw_run.sh` i `fcw_pair_test.sh`) jej nie zawiera; zmiana wariantu buduje projekt od zera, a kontrola po wdrożeniu sprawdza obecność albo brak `swcls/FcwTest`.

| Plik `fcw/test_receiver/model/` | Zawartość |
|---|---|
| `fcw_test_receiver_deployment.arxml` | procesy `fcw_test_receiver_process` (CSV `/dev/shm/fcw_test/capture.csv`) i `fcw_test_receiver2_process` (`capture2.csv`), argument `--start-delay-ms 0`, po dwa mapowania R-portów, kanały logów |
| `fcw_test_receiver_cluster.arxml` | function groups `FcwTestGroup` i `FcwTestGroup2` (`Off`, `Capture`), software cluster `FcwTest` |
| `fcw_test_receiver_machine.arxml` | logi `FCWT` i `FCWU` (Info, konsola + sieć), uprawnienia IAM do szukania usług i odbioru eventu i pola |

Sondy mają własne grupy i domyślne maszyny stanów, bez wpływu na `FcwSM` (REQ-28): awaria sondy zostawia `FcwTestGroup` w Undefined bez wznowienia i nie zmienia pid pary. Awaria pary nie zatrzymuje sondy. Ścieżka CSV sond: `/dev/shm/fcw_test/` (D-042).

```bash
flock build/container.lock scripts/fcw_probe_run.sh --scenario PLIK [--scenario-missing] [--expect-fail] \
    [--state Running|ProviderOnly|ConsumerOnly|none] [--probes 1|2] [--probe2-after-signal] [--probe2-at S] \
    [--signal APP:KILL|TERM|SEGV|ABRT ...] [--signal-after S] [--signal-mode series|both|overlap] [--signal-gap S] \
    [--overlap-delay-ms MS] [--request STAN] [--request-after S | --request-after-exit MS] [--request-retry] \
    [--fail-retry-ms MS] [--settle S] [--observe S] [--no-deploy] [--log-on-disk] [--log-task NAZWA] [--evaluate] \
    [--stop-file SCIEZKA]   # F3-13: plik wzgledem repo konczy obserwacje wczesniej (podglad na zywo)
scripts/fcw_probe_eval.sh KATALOG_WYNIKOW      # extract_logs.py, evaluate.py sequence --updates, fcw_frame_lag.py, fcw_operator_check.py
python3 -I scripts/lib/fcw_frame_lag.py ara_loader.log [capture.csv ...] [--limit-ms 5]
python3 -I scripts/lib/fcw_operator_check.py extract/events.csv   # operator.csv zgodny z logiem EMD
python3 -I scripts/lib/fcw_emd_watch.py exit|start-after|running|last|group-after LOG PROC ARG
```

Przebiegi z planu Testera (F3-07), każdy z prefiksem `flock build/container.lock scripts/fcw_probe_run.sh --no-deploy --scenario PLIK`:

| Przypadek | Opcje |
|---|---|
| seria 5 awarii (REQ-28 p. 3) | `--signal radar_provider:KILL` ×5 albo na zmianę z `fcw_consumer:KILL`, `--signal-after 10 --observe 40` |
| dwa sygnały (p. 4) | `--signal radar_provider:KILL --signal fcw_consumer:KILL --signal-mode both` albo `overlap`, `--observe 30` |
| błędny plik / brak pliku (REQ-13/27, p. 5) | `--scenario data/scenarios/invalid/invalid_header.csv --expect-fail` albo `--scenario-missing` (bez `--scenario`), `--request Off --request-after 17 --request-retry --observe 20` |
| żądanie po awarii (p. 6) | `--signal APP:KILL --request Off` (albo `ProviderOnly`, `ConsumerOnly`) `--request-after-exit 3000 --observe 25` |
| żądanie w pierwszej sekundzie (p. 7) | jak wyżej z `--request-after-exit 300 --request-retry` |
| sygnały spoza EMD (p. 1), tryb pojedynczy | `--signal APP:SEGV` (albo `ABRT`, `TERM`) `--observe 20`; `--state ProviderOnly --signal radar_provider:KILL`, `--state ConsumerOnly --signal fcw_consumer:KILL` |
| późny odbiorca (REQ-24) | `--probes 2 --probe2-at 20 --observe 40` |

- Kolejność: sonda (czeka na kRunning), stan pary, opcjonalny sygnał lub żądanie stanu, obserwacja `--observe` s od kRunning pary, sondy Off, `fcw_stop.sh`, kopia CSV z `/dev/shm/fcw_test` (`.part`, `cmp`, ostatni wiersz `capture_end`), sprzątanie. Kroki końcowe idą także po błędzie.
- `operator.csv` (`kind,ns,app,pid,value`): `signal` z czasem ściennym pobranym w procesie roota tuż przed `kill()`, `request` tuż przed `run.sh -c`, `observe` na końcu obserwacji.
- **Żądania (F3-07).** Każde żądanie to jedno `run.sh -c` z wpisem `request` (bez ukrytych ponowień). Przebieg przechodzi, gdy po ostatnim żądaniu FcwGroup osiąga żądany stan w logu EMD i żaden zatrzymany proces nie startuje potem. Żądanie w pierwszej sekundzie po awarii nadpisuje `Running` z listy Recover FcwSM; `--request-retry` ponawia je po kRunning nowego procesu.
- **Błędny plik.** Provider żyje ok. 70–90 ms na próbę, następna próba startuje ok. 1000 ms po końcu poprzedniej (Sleep FcwSM). Off, które dojdzie do SMD w czasie Sleep, zostaje skasowane przez `Running` z Recover (`Can't SetState`). Ponowienie z `--request-retry` idzie 1000 ms + `--fail-retry-ms` po końcu ostatniej próby, gdy Provider żyje.
- **Odbiorca testowy po F3-09.** Kod różny od 0 albo sygnał u sondy jest błędem przebiegu (kod 1). Późny odbiorca (`--probe2-at`) działa: CAPI przy starcie wyszukiwania porównuje wersję, nie ID usługi, i zwraca dwa uchwyty tej samej instancji, które odbiorca przyjmuje. SIGABRT przy zamykaniu bez usługi Providera zniknął: odbiorca zatrzymuje wyszukiwanie nieoferowanej usługi osobno dla każdej usługi.
- `clock.csv` (`offset_min_ns,offset_max_ns`) z pomiaru `scripts/lib/fcw_clock.py`: co sekundę MONOTONIC, REALTIME, MONOTONIC przez cały przebieg (ara SteadyClock = `std::chrono::steady_clock`). Konwersja w `fcw_probe_eval.sh` idzie bez `--max-log-lag-ns`, z tym plikiem.
- Scenariusz spoza repo jest kopiowany do `config/fcw/.probe/` (w `.gitignore`). Wyniki z hosta: `${FCW_LOG_DIR:-~/OpenBot/Shared/fcw_logs}/f3/<log-task>/<czas UTC>-<stan>[-app-SYG][-disk][-live]/`.

## Podgląd na żywo

Dodatek demonstracyjny poza REQ (F3-13, D-046): duży kolorowy poziom ostrzeżenia w terminalu. Źródłem jest `capture.csv` niezależnego odbiorcy testowego, aplikacje FCW są bez zmian. Tylko biblioteka standardowa Pythona.

```bash
scripts/fcw_live.sh --scenario data/scenarios/ccrs.csv            # na żywo; Ctrl+C kończy
scripts/fcw_live.sh --scenario data/scenarios/ccrs.csv --log 5    # + 5 ostatnich wpisów logu ara (od Info)
scripts/fcw_live.sh --replay KATALOG_WYNIKOW/capture.csv [--speed 2]   # odtworzenie bez Machine1
scripts/fcw_live.sh --replay KATALOG_WYNIKOW/capture.csv --dump        # wsadowo: wiersz na notyfikację i GET
scripts/fcw_log_color.sh [--no-follow] [--min-level Warn] [PLIK|-]     # kolorowy log ara; bez PLIKU log bieżącego przebiegu
python3 scripts/lib/fcw_live_view_test.py                              # testy parsera i porównanie --dump z przebiegiem F3-06
```

- **Ekran.** Poziom z `DriverWarning` (wiersze `warning` i `get`): `kNone` zielony, `kPreliminary` żółty, `kCollision` czerwony, `kUnavailable` i „brak danych” szare. Wartość spoza 0–3 to `kUnavailable` z surową wartością w nawiasie. Pod poziomem: wiek ostatniej notyfikacji, liczba notyfikacji, liczba obiektów ostatniej listy i najbliższy obiekt (odległość, prędkość względna, TTC). TTC liczone jest tylko do podglądu (wzór z REQ-01/02, `kMinClosingSpeedMps` 0,1) i nie wpływa na poziom. Odświeżanie co 0,1 s.
- **Start.** `fcw_live.sh` bierze `build/container.lock` na cały przebieg (czeka, gdy zajęta) i uruchamia `fcw_probe_run.sh --observe 300 --stop-file build/fcw_live/stop --log-task live`. Wdrożenie pary z odbiorcą idzie tylko, gdy go brak (`--deploy` wymusza, `--no-deploy` pomija). Najdłużej `--max` s (domyślnie 300, limit miejsca w `/dev/shm`).
- **Ctrl+C** kończy podgląd, tworzy plik stopu i czeka na zwykły koniec przebiegu: sondy Off, `fcw_stop.sh`, kopia logu i CSV, sprzątanie `/dev/shm`. Strumienie z kontenera (`tail -F`) kończą się same po pliku stopu. Wyniki: `${FCW_LOG_DIR:-~/OpenBot/Shared/fcw_logs}/f3/live/<czas UTC>-Running-live/`, a w nim także `live.log` (wyjście przebiegu) i `screen.txt` (zrzut tekstowy ekranu bez kolorów przy każdej zmianie poziomu). Kod wyjścia to kod `fcw_probe_run.sh`.
- **Opóźnienie na żywo.** Odbiorca zapisuje wiersze danych przez bufor pliku (flush tylko przy znacznikach), więc trafiają one do podglądu porcjami co kilka sekund. Podgląd odtwarza je w tempie `receive_ns` z opóźnieniem równym rozrzutowi porcji (pokazane na ekranie, zwykle 5–10 s). Kolejność poziomów jest zachowana. Między porcjami zostaje ostatni poziom z dopiskiem „czekam na kolejną porcję”. Na żywo „brak danych” pojawia się po ok. 11 s bez nowych wierszy, w `--replay` po 1 s bez notyfikacji.
- **Kolory** tylko na terminalu. `NO_COLOR` (niepuste), `--no-color` albo wyjście do pliku lub potoku wyłącza kolory. Bez terminala podgląd wypisuje jeden wiersz na zmianę poziomu. Log: Error i Fatal czerwone, Warn żółte, Debug i Verbose przygaszone. `fcw_log_color.sh` tylko czyta i nie bierze blokady.
- **Znany objaw (AUD-20).** Odbiorca testowy czasem zawiesza się na starcie, gdy obie usługi pojawią się w odstępie kilku ms (w F3-13 raz na 7 przebiegów). Wtedy `capture.csv` ma tylko wiersz `capture_start`, a przebieg kończy się kodem 1 po Exit Timeout i SIGKILL sondy. Zasada: kod 1 i pusty `capture.csv` (tylko `capture_start`) oznaczają, że trzeba powtórzyć przebieg. Na pokaz warto mieć zapisany udany przebieg i w razie potrzeby pokazać go przez `--replay`.
