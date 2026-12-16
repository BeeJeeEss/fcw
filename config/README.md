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
| `model/machine1/fcw_machine_extension.arxml` | logi: aplikacja `RADP` i `FCWC`, poziom Debug, konsola + plik + sieć |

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
- **Logi** aplikacji (`RADP`, `FCWC`) i EMD trafiają do `fcw/.run/ara_loader.log`.

Sprawdzenie wdrożenia atrapami (te same nazwy, ścieżki i wzorzec CMake): `scripts/fcw_run.sh --stubs --scenario apps/f1_contract_probe/fcw_stubs/stub_scenario.csv --duration 8`.
