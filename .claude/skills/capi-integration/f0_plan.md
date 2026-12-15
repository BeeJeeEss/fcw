# F0 – plan integracji (tylko plan, bez kodu)

Źródła: ścieżki względem `~/merit/capi`, chyba że podano inaczej. Oznaczenia jak w `SKILL.md`: [NIEPEWNE], [NIESPRAWDZONE – do weryfikacji po buildzie], [ZAOBSERWOWANE].

---

## a) Udostępnienie `~/OpenBot/Shared/fcw` w kontenerze CAPI (bez zmian w źródłach CAPI)

### Stan wyjściowy

- `.devcontainer/devcontainer.json`: **brak** `workspaceMount`, `mounts`, `remoteUser`, `updateRemoteUserUID` (`:24-41`); jest `name: capidevcontainer` (`:24`), obraz `capi-devcontainer-image:latest` (`:25-30`), feature docker-outside-of-docker (`:32`), `initializeCommand` tworzy sieć `capi_shared_network` (`:38`), `runArgs --network=capi_shared_network` (`:39-41`).
- `USER vscode` w obrazie (`.devcontainer/Dockerfile:88`); `HOME=/home/vscode` (`:71-85`).
- Działający kontener [ZAOBSERWOWANE, `docker inspect`, tylko odczyt]: bind `~/merit/capi → /workspaces/capi` (RW), `remoteUser vscode`, obraz z sufiksem `-uid` (CLI dopasował UID). Host `borys` ma uid/gid 1000 = `vscode` 1000 → **brak problemów z uprawnieniami** do plików FCW [NIEPEWNE: uid `vscode` w obrazie nie sprawdzony wprost, wniosek z sufiksu `-uid` i domyślnego `updateRemoteUserUID=true`].
- devcontainer CLI 0.92.0 (`devcontainer up --help`): `--mount "type=<bind|volume>,source=<source>,target=<target>[,external=<true|false>]"`, `--remove-existing-container`, `--override-config`, `--id-label`; `exec`: `--remote-env`. Dokumentacja: https://github.com/devcontainers/cli, specyfikacja `mounts`: https://containers.dev/implementors/json_reference/

### Rekomendacja: opcja 1 – `--mount` przy `devcontainer up`

```bash
devcontainer up --workspace-folder ~/merit/capi \
  --mount "type=bind,source=/home/borys/OpenBot/Shared/fcw,target=/workspaces/fcw" \
  --remove-existing-container
```
[NIESPRAWDZONE – do weryfikacji po buildzie]

- Zero zmian w CAPI; ścieżka w kontenerze `/workspaces/fcw` (obok `/workspaces/capi`).
- **Wada:** `up` ponownie używa istniejącego kontenera; nowy mount wejdzie dopiero po odtworzeniu (`--remove-existing-container`) [NIEPEWNE: zachowanie CLI wnioskowane z opisu flag]. Odtworzenie kasuje `$HOME` kontenera: SDK (`/home/vscode/capi/sdk-native`), `ARA_SYSROOT`, `~/.isoft`. Odbudowa po recreate: instalacja SDK z `build/sdk/SDK-*.run` (`README.rst:101`), `build.sh -i` sampla, `config.sh` (`README.rst:103-106`). Build CAPI (`build/`) przetrwa, bo jest na bind moncie.
- Każde kolejne `devcontainer up` musi podawać ten sam `--mount` (inaczej przy kolejnym recreate mount zniknie) → zamknąć w `scripts/capi_up.sh` (Integrator).
- **Wymaga zgody ludzi i okna czasowego** (teraz ręcznie budują CAPI).

### Alternatywy

| Opcja | Jak | Wady |
|-------|-----|------|
| 2. `--override-config` | kopia `devcontainer.json` w `config/devcontainer/` z dodanym `"mounts": [...]` | ścieżki względne (`build.dockerfile`, context) liczą się od pliku override [NIEPEWNE]; rozjazd z oryginałem przy aktualizacji CAPI; też wymaga recreate |
| 3. Kopiowanie (`docker cp` / `rsync` do `/workspaces/capi/...` lub `/home/vscode/fcw`) | kopia FCW do kontenera przed buildem | ręczna synchronizacja, ryzyko starej wersji; kopia do `/workspaces/capi` = zapis w drzewie CAPI (zabronione); do `$HOME` znika przy recreate |
| 4. FCW wewnątrz `~/merit/capi` | przeniesienie repo | zabronione (nie zmieniamy drzewa CAPI) |
| 5. Symlink z `~/merit/capi` do FCW | link w drzewie CAPI | zapis w CAPI + link wskazuje ścieżkę hosta, niewidoczną w kontenerze |
| 6. Drugi bind przez `docker run -v` | ręczny kontener z obrazu | `.devcontainer/README.rst:35`: samo uruchomienie obrazu nie wystarcza (brak features/onCreate) |
| 7. Własny `devcontainer.json` w FCW (`config/devcontainer/`) z tym samym Dockerfile | `devcontainer up --workspace-folder ~/OpenBot/Shared/fcw` + mount CAPI | drugi, niezależny kontener; SDK trzeba instalować osobno; zgodność z `AGENTS.md` (który zakłada kontener CAPI) do uzgodnienia |

## b) Plan: dwie puste aplikacje Provider/Consumer z jednym eventem (uint32 counter) na Machine1

Cel: Provider co ~1 s wysyła `counter` (uint32) przez ara::com (SOME/IP, nsomeip2), Consumer subskrybuje i loguje wartość. Oba procesy na Machine1, w jednej function group.

### b1. Minimalny model ARXML

Wzorzec: `samples/helloworld-cm/model/` (mapa w `SKILL.md` d). Nazwy robocze (do zatwierdzenia przez Architekta):

| Element | Zawartość | Wzorzec w CAPI |
|---------|-----------|----------------|
| SERVICE-INTERFACE `F0CounterService` | namespace np. `fcw::f0`, wersja 1.0, jeden EVENT `counter` typu `/AUTOSAR/StdTypes/uint32_t` | `model/library_common/service_interfaces.arxml:95-118`; typ `isoft/arxmls/models/common/AUTOSAR_MOD_StandardTypes.arxml:28-31,69` |
| SOMEIP-SERVICE-INTERFACE-DEPLOYMENT | SERVICE-INTERFACE-ID (≠101), EVENT-ID, EVENT-GROUP, transport UDP | `service_interfaces_someip_deployments.arxml:30-63` |
| FUNCTION-GROUP `F0Group` | MODE-DECLARATION-GROUP: Off (initial), Running | `model/library_common/function_groups.arxml:33-59` |
| Provider design | PROCESS-DESIGN, EXECUTABLE `f0_provider` (APPLICATION_LEVEL, USES-LOGGING, REPORTS-EXECUTION-STATE), SWC z P-PORT | `model/app/server_design.arxml:30-62` |
| Consumer design | to samo z R-PORT | `model/app/client_design.arxml` |
| Deployment Provider na Machine1 | PROCESS (FG `F0Group.Running`), STARTUP-CONFIG (NOT-SELF-TERMINATING), PROCESS-TO-MACHINE-MAPPING `/ISOFT/Development/Machine1`, SOMEIP-SERVICE-INSTANCE-TO-MACHINE-MAPPING (connector `/ISOFT/Development/MachineDesign1/CommunicationConnector1`), SERVICE-INSTANCE-TO-PORT-PROTOTYPE-MAPPING, DLT log channel mapping, **granty COM-OFFER-SERVICE-GRANT i COM-EVENT-GRANT** | `library_for_machine1_integration/server_deployment.arxml.del` + granty z `library_for_machine2_integration/server_deployment.arxml` |
| Deployment Consumer na Machine1 | jak wyżej + granty COM-FIND-SERVICE-GRANT i grant na event (subskrypcja) [NIEPEWNE: nazwa grantu po stronie R-PORT dla eventu] | `library_for_machine1_integration/client_deployment.arxml:31-130` |
| Software clustery | po jednym na aplikację, CLAIMED-FUNCTION-GROUP `F0Group`, zawierają exe + process | `client_distribution.arxml:41-57`; `library_for_machine2_integration/server_distribution.arxml` |
| Service instances | PROVIDED + REQUIRED SOMEIP instance (wspólne instance id), port UDP providera | `library_for_machine1_integration/service_instances_someip_deployments.arxml:31-55`; UDP port `server_deployment.arxml.del:62` |
| Machine extension (log) | LOG-AND-TRACE-INSTANTIATION dla obu procesów, CONSOLE (+FILE) | `library_for_machine1_integration/machine_extension.arxml:34-121` |

### b2. Rozmieszczenie w repo FCW (wg własności z `AGENTS.md`)

```
model/f0/                      # Architekt: interfejs, SOME/IP interface deployment, FG, design obu exe
  service_interfaces.arxml
  service_interfaces_someip_deployments.arxml
  function_groups.arxml
  app/f0_provider_design.arxml
  app/f0_consumer_design.arxml
config/machine1/f0/            # Integrator: deployment/manifesty na Machine1
  f0_provider_deployment.arxml
  f0_provider_distribution.arxml
  f0_consumer_deployment.arxml
  f0_consumer_distribution.arxml
  service_instances_someip_deployments.arxml
  machine_extension.arxml
apps/radar_provider/           # Provider dev: kod F0 providera (main.cpp, CMakeLists.txt, files/aragen-helper.cmake)
apps/fcw_consumer/             # Consumer dev: kod F0 consumera
scripts/                       # Integrator: capi_up.sh, f0_build.sh, f0_config.sh, f0_run.sh
CMakeLists.txt, cmake/         # Build&Quality: korzeń CMake, wspólne opcje (C++14, -Werror poza gen/)
```
Alternatywa do decyzji Orkiestratora: osobny katalog smoke `apps/f0_*`, jeśli F0 ma nie mieszać się z docelowymi aplikacjami.

### b3. Generacja ara-gen i CMake

- Każda aplikacja jak w samplu: `files/aragen-helper.cmake` z `ARA_GEN_EXECUTABLE_FQN` (np. `/F0ProviderApp/exe/f0_provider`), lista `ARA_GEN_ARXMLS` = `${ARA_ARXMLS_DIR}/common`, `${ARA_ARXMLS_DIR}/development_machines/system`, `.../machine1/common`, `model/f0`, `config/machine1/f0`; `aragen_helper_add_build_helper_library()` + `aragen_helper_register_target(<exe> TYPE EXE)` (`samples/helloworld-cm/client/CMakeLists.txt:33-62`, `client/src/CMakeLists.txt:27-44`, `isoft/ara-gen/cmake/ara-gen-helper-base.cmake:131-169`).
- Wygenerowany kod tylko w `build/.../gen/<exe>/` (nie commitujemy, nie edytujemy).
- Szybka weryfikacja modelu przed CMake: `aragen --list-files -e <FQN> <katalogi ARXML>` i `aragen --list-processes ...` (`isoft/ara-gen/README.md:100-175`) [NIESPRAWDZONE – do weryfikacji po buildzie].
- Build w kontenerze: `${SDK_INST_DIR}/ara-sysroot/build.sh -i /workspaces/fcw` (zakłada korzeń CMake w FCW; `sdk-build.sh.template:119-132`) [NIESPRAWDZONE – do weryfikacji po buildzie].

### b4. Konfiguracja maszyny

Problem: `config.sh` bierze ARXML aplikacji tylko z `<-a>/model` (`isoft/sdk-utils/src/template/ara-config.sh:125-133`), a nasze ARXML są w dwóch katalogach (`model/f0`, `config/machine1/f0`).
- Opcja A (rekomendowana): `scripts/f0_config.sh` składa katalog tymczasowy `build/f0_stage/model/` (kopie/symlinki z `model/f0` i `config/machine1/f0`) i woła `config.sh -m Machine1 -s ${ARA_SYSROOT} -a build/f0_stage -p $(hostname -I)` [NIEPEWNE: czy configMachine akceptuje symlinki].
- Opcja B: `scripts/` wołają `configMachine` bezpośrednio z kilkoma katalogami ARXML (te same flagi co `ara-config.sh:125-133`) [NIEPEWNE: czy configMachine przyjmuje wiele katalogów aplikacji; trzeba przeczytać `ara-tools/configMachine --help`].
- Warunek wstępny: istnieje `.../ara/framework/1.0.0/share/samples` (`ara-config.sh:103-107`) – już spełnione po instalacji helloworld-cm [ZAOBSERWOWANE w `install_manifest.txt`].
- Ryzyko: sysroot po `config.sh` może zawierać też helloworld (`share/samples/com_examples`) [NIEPEWNE – czy configMachine wdraża zainstalowane sample automatycznie].

### b5. Kolejność startu i potwierdzenie

1. `sudo ${ARA_SYSROOT}/run.sh -R` (terminal 1, pierwszy plan) (`README.rst:126`, `are-run.sh:198-218`).
2. `sudo ${ARA_SYSROOT}/run.sh -c F0Group.Running` (terminal 2) – EM startuje oba procesy; kolejność Provider/Consumer nie jest krytyczna, bo Consumer używa `StartFindService` (asynchroniczne znalezienie) (`client/src/main.cpp:93-108`).
3. Opcjonalnie `run.sh -C F0Group` – odczyt stanu FG (`are-run.sh:235-251`).
4. Stop: `sudo ${ARA_SYSROOT}/run.sh -s` (`README.rst:149`).

Kryteria akceptacji (logi do ustalenia z Provider/Consumer dev):
- Provider: `ReportExecutionState kRunning`, potem `F0 provider sent counter=<n>` co ~1 s.
- Consumer: `ReportExecutionState kRunning`, `F0 consumer found service`, `F0 consumer subscribed`, potem `F0 consumer received counter=<n>` z rosnącym n.
- Test zaliczony: ≥5 kolejnych wartości bez przerw po stronie Consumera w ciągu 10 s; brak błędów EM w logu `ara_loader`.
- API po stronie Consumera: `Subscribe(maxSampleCount)`, `SetReceiveHandler(...)`, `GetNewSamples(cb, max)` (`com/com/src/com/include/ara/com/internal/proxy/event.h:103-139,209-256`); Providera: `OfferService()`, `Allocate()`/`Send()` (`server/src/main.cpp:89-93,120`; `com/com/src/com/include/ara/com/internal/skeleton/event.h:199,231`).

### b6. Kolejność prac (propozycja)

1. Ludzie: zgoda i okno na recreate kontenera z mountem (a).
2. Architekt: `model/f0/*` (interfejs + design).
3. Integrator: `config/machine1/f0/*`, `scripts/*`, walidacja `aragen --list-*`.
4. Build&Quality: korzeń CMake (C++14).
5. Provider/Consumer dev: `main.cpp` obu aplikacji.
6. Integrator: build, config, run, logi → uzupełnienie `SKILL.md` g).
