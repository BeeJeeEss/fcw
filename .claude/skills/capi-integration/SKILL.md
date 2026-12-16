---
name: capi-integration
description: Jak zbudować CAPI (iSOFT, AUTOSAR Adaptive R20-11), zainstalować SDK, wygenerować kod ara-gen z ARXML, zbudować i uruchomić aplikacje ara::com na jednej maszynie (Machine1) w kontenerze devcontainer CAPI. Używaj przy każdej pracy z config/, manifestami ARXML, scripts/ i uruchamianiem FCW na CAPI.
---

# CAPI integration (FCW, Machine1)

Źródła: ścieżki względem `~/merit/capi` (w kontenerze `/workspaces/capi`), chyba że podano inaczej.
Oznaczenia:
- **[NIEPEWNE]** – wniosek z lektury, niepotwierdzony w kodzie/dokumentacji wprost.
- **[NIESPRAWDZONE – do weryfikacji po buildzie]** – komenda znana tylko z lektury, nieuruchomiona przez Integratora.
- **[ZAOBSERWOWANE]** – stan widoczny w artefaktach po ręcznym buildzie ludzi (odczyt plików, bez uruchamiania).

Zasady: nie modyfikujemy źródeł CAPI ani wyjścia ara-gen; wszystko uruchamiamy w kontenerze CAPI:
`devcontainer up --workspace-folder ~/merit/capi`, potem `devcontainer exec --workspace-folder ~/merit/capi <cmd>` (FCW `AGENTS.md`).
W praktyce używaj skryptów z `scripts/` (sekcja h): `capi_up.sh` montuje FCW pod `/workspaces/fcw`, a `f0_*.sh` same przechodzą z hosta do kontenera.

---

## a) Build CAPI: build, pack, instalacja SDK

Wymagania hosta/kontenera: Ubuntu 20.04, Python 3.8 (`docs/building_and_running_CAPI.rst:38-39`), pakiety apt/pip (`docs/building_and_running_CAPI.rst:45-53`). Obraz devcontainera już je ma: `FROM mcr.microsoft.com/devcontainers/base:ubuntu20.04` (`.devcontainer/Dockerfile:29`), apt (`.devcontainer/Dockerfile:41-55`), pip z przypiętymi wersjami (`.devcontainer/Dockerfile:57-66`). Samo `docker run` obrazu nie wystarcza (`.devcontainer/README.rst:35`).

Kroki (w kontenerze; zmienne z sekcji b są już ustawione przez obraz). Wszystkie trzy mają log z uruchomienia [ZAOBSERWOWANE]:
- kroki 1–2 wykonali ludzie (2026-12-15): `~/merit/capi/build/sdk-utils.log` (koniec: `package apall built status: Finished`) i `~/merit/capi/build/sdk/sdk-utils.log` (`packing SDK ... Done`). Logi potwierdzają wynik, ale nie zapisują samej linii polecenia; komenda w tabeli jest z README.
- krok 3 wykonał Integrator przez `scripts/capi_up.sh --recreate --install-sdk` (F0-07): `fcw_logs/f0/01_capi_up.log:106-113` (`OK: SDK zainstalowane`).

| # | Krok | Komenda | Źródło | Wynik |
|---|------|---------|--------|-------|
| 1 | Build | `${SDK_UTILS} build -o "${CAPI_BUILD_DIR}" -v "2608" "apall#${CAPI_SRC_DIR}"` | `README.rst:96`, `docs/building_and_running_CAPI.rst:100-101` | `/workspaces/capi/build/` (m.in. `build/ara-sysroot/`, `build/toolchain/toolchain.cmake`, log `build/sdk-utils.log`) [ZAOBSERWOWANE] |
| 2 | Pack | `${SDK_UTILS} pack -o "${SDK_OUTPUT_DIR}" "${CAPI_BUILD_DIR}"` | `README.rst:98`, `docs/building_and_running_CAPI.rst:102-104` | `build/sdk/SDK-1.0.0.2608-x86_64-ubuntu20.04-native-Debug.run` [ZAOBSERWOWANE] |
| 3 | Instalacja SDK | `${SDK_OUTPUT_DIR}/SDK-*.run ${SDK_INST_DIR}` | `README.rst:101`, `docs/building_and_running_CAPI.rst:119` | `SDK_INST_DIR=/home/vscode/capi/sdk-native` → `ara-sysroot/`, `toolchain/toolchain.cmake` (ścieżki widoczne w `samples/helloworld-cm/.build/CMakeCache.txt:18,155,288`) [ZAOBSERWOWANE] |

Uwagi:
- Stan na dziś: ludzie zbudowali CAPI ręcznie; `build/sdk-utils.log` kończy się `package apall built status: Finished` [ZAOBSERWOWANE].
- **SDK i `ARA_SYSROOT` leżą w `$HOME` kontenera (`/home/vscode/...`), nie w bind-moncie.** Odtworzenie kontenera (np. `--remove-existing-container`) kasuje instalację SDK, `~/.isoft` i `ARA_SYSROOT`; trzeba powtórzyć krok 3 (plik `.run` przetrwa w `build/sdk/`) oraz `build.sh -i` i `config.sh` (sekcja f) [NIEPEWNE – wniosek z `Dockerfile:71-85` i mountów kontenera].
- `-v "2608"` to numer wersji w nazwie SDK (`SDK-1.0.0.2608-...`) (`docs/building_and_running_CAPI.rst:104`).
- Szczegóły narzędzia: `isoft/sdk-utils/doc/SDK-Utils_User_Manual.md` (rozdz. 6 build ~L343, 7 pack ~L468, 11 katalogi ~L829); `isoft/sdk-utils/doc/SDK_User_Manual.md` (5.3 zmienne ~L338).

## b) Zmienne środowiskowe

Ustawiane przez obraz (`ENV` w `.devcontainer/Dockerfile:71-85`), tak samo opisane do ręcznego `export` w `docs/building_and_running_CAPI.rst:75-86`.

| Zmienna | Wartość | Kto ustawia | Po co |
|---------|---------|-------------|-------|
| `CAPI_SRC_DIR` | `/workspaces/capi` | Dockerfile ENV | korzeń źródeł CAPI (bind mount z `~/merit/capi`) |
| `HOME` | `/home/vscode` | Dockerfile ENV | baza dla SDK/sysroot, `~/.isoft` |
| `SDK_UTILS` | `${CAPI_SRC_DIR}/isoft/sdk-utils/bin/sdk-utils.py` | Dockerfile ENV | narzędzie build/pack |
| `CAPI_BUILD_DIR` | `${CAPI_SRC_DIR}/build` | Dockerfile ENV | katalog wyjściowy builda |
| `REL_SDK_OUTPUT_DIR` | `build/sdk` | Dockerfile ENV | względna ścieżka pakietu SDK |
| `SDK_OUTPUT_DIR` | `${CAPI_SRC_DIR}/build/sdk` | Dockerfile ENV | gdzie `pack` kładzie `SDK-*.run` |
| `SDK_INST_DIR` | `${HOME}/capi/sdk-native` | Dockerfile ENV | gdzie instalujemy SDK (`ara-sysroot/`, `toolchain/`) |
| `ARA_SYSROOT` | `${HOME}/capi/ara-sysroot` | Dockerfile ENV | sysroot docelowej maszyny po `config.sh`, z niego startuje `run.sh` |

Ustawiane przez `run.sh` przy `-a` (uruchomienie pojedynczej aplikacji): `LD_LIBRARY_PATH`, `ISOFT_ARA_FSH_SYSROOT`, `ISOFT_ARA_FSH_PROC_CONFIG_DIR=<exe>/../../etc/process`, `ISOFT_ARA_RUNTIME_DIR=/tmp` (`isoft/sdk-utils/src/template/are-run.sh:186-196`).
Workspace `config.sh`: `${HOME}/.isoft` (`isoft/sdk-utils/src/template/ara-config.sh:29`).
Zmienne procesu z manifestu: np. `proxy=192.168.1.2` w STARTUP-CONFIG klienta (`samples/helloworld-cm/model/library_for_machine1_integration/client_deployment.arxml:88-104`) [NIEPEWNE – znaczenie zmiennej nie wyjaśnione]. F0 nie ustawia jej i komunikacja lokalna na Machine1 działa (F0-07) [ZAOBSERWOWANE].

## c) Toolchain i standard C++

- Kompilator: `g++` / `gcc` z systemu (`build/toolchain/toolchain.cmake:87-88`), rozwiązany do `/usr/bin/g++`, **GNU 9.4.0** (`samples/helloworld-cm/.build/CMakeFiles/3.16.3/CMakeCXXCompiler.cmake:1,3-4`) [ZAOBSERWOWANE].
- CMake **3.16.3** (katalog `CMakeFiles/3.16.3` w buildzie sampla) [ZAOBSERWOWANE].
- Toolchain file: `${SDK_INST_DIR}/toolchain/toolchain.cmake` (`CMakeCache.txt:288`); dodaje `-I${SYSROOT}/usr/include`, `-L${SYSROOT}/usr/lib` (`build/toolchain/toolchain.cmake:91,93`), `CMAKE_PREFIX_PATH` = `${SYSROOT}/usr` i `${SYSROOT}/ara/framework/${SDK_VERSION}` (`:98-102`), `TOOLCHAIN_NAME native` (`:108`).
- **Standard: C++14 domyślnie**, C++17 tylko z opcją `-DBUILD_WITH_CXX17=ON`; `CMAKE_CXX_EXTENSIONS OFF`, C99 (`isoft/apcommon-cmake-modules/src/isoft-cmake-common.cmake:126-137`). Build sampla faktycznie ma `-std=c++14` (`samples/helloworld-cm/.build/client/src/CMakeFiles/clientd.dir/flags.make`) [ZAOBSERWOWANE].
- **Wniosek dla FCW:** standard projektu = **C++14**, chyba że Build&Quality zdecyduje o `BUILD_WITH_CXX17=ON` (wymaga sprawdzenia, czy biblioteki SDK budowane w C++14 są ABI-zgodne z kodem C++17 – [NIEPEWNE]).
- Flagi z sampla: `-Wall -Wextra -Wpedantic -Wshadow -Wold-style-cast -Wno-old-style-cast ...` (bez `-Werror`); definicje `-DR2011 -DHAS_ARA_COM -DHAS_NSOMEIP_BINDING ...` (`flags.make`). Nasze `-Werror` (FCW `AGENTS.md`): kod ara-gen F0 przechodzi z `-Werror`, 0 ostrzeżeń (F0-07) [ZAOBSERWOWANE].
- **Wyjątki: nie dodawaj `-fno-exceptions`.** Nagłówki CAPI i kod ara-gen używają ich wewnętrznie: `try` w `com/com/src/com/include/ara/com/internal/skeleton/skeleton.h:354`, konstruktory wygenerowanych proxy/skeletonów wołają `Initialize().ValueOrThrow()`. Nasz kod nie rzuca i nie łapie, tylko sprawdza każdy `ara::core::Result` (wzorzec: `apps/f0_smoke/*/src/main.cc`).
- `-Werror` a kod ara-gen: wygenerowane katalogi `gen/<exe>/{includes,net-bindings}` trafiają do exe jako zwykłe `-I` (`isoft/ara-gen/cmake/ara-gen-helper-base.cmake:69-74`). Natywny toolchain nie dodaje `-isystem` (robi to tylko gałąź cross w `toolchain.cmake.template`). F0 dodaje je jeszcze raz jako `SYSTEM PRIVATE` (`apps/f0_smoke/cmake/f0_smoke_warnings.cmake`) Wynik w `.build/provider/src/CMakeFiles/f0_provider.dir/flags.make` (F0-07): `CXX_FLAGS` zawiera `-isystem /workspaces/fcw/apps/f0_smoke/.build/provider/gen/f0_provider/includes` i `-isystem .../gen/f0_provider/net-bindings`; **brak `-I` dla gen/**. CMake sam zostawia tylko `-isystem`, gdy ten sam katalog przychodzi jako zwykły i SYSTEM [ZAOBSERWOWANE]. Nagłówki SDK: `-isystem .../ara-sysroot/ara/framework/1.0.0/include`, wyjątek `-I.../ara-sysroot/usr/include`. Wyłącznik: `F0_SMOKE_WERROR=OFF` / `scripts/f0_build.sh --no-werror`.

## d) Mapa plików helloworld-cm (`samples/helloworld-cm/`)

| Rola | Plik | Źródło/uwagi |
|------|------|--------------|
| Interfejs usługi (SERVICE-INTERFACE) | `model/library_common/service_interfaces.arxml` | `ServiceHelloWorld`, namespace `hello::world::cm` (`:95-110`), event `testEvent` typu `/ISOFT/SharedTypes/ByteArray` (`:113-118`), method `EchoMethod` (`:119-139`) |
| Wdrożenie SOME/IP interfejsu | `model/library_common/service_interfaces_someip_deployments.arxml` | SERVICE-INTERFACE-ID 101, event 0x0001, method 32000, eventgroup 1 (`:30-63`) |
| Function group aplikacji | `model/library_common/function_groups.arxml` | `HelloWorldGroup` stany Off/Driving/Parking/Verify (`:33-59`) |
| Projekt aplikacji (PROCESS-DESIGN, EXECUTABLE, SWC z portem) | `model/app/server_design.arxml`, `model/app/client_design.arxml` | serverd: P-PORT `helloworld_PPort` (`server_design.arxml:30-62`); clientd: R-PORT `helloworld_RPort` |
| Manifest wykonania (PROCESS, STARTUP-CONFIG, mapping na maszynę, grants) | `model/library_for_machine1_integration/client_deployment.arxml` | `:31-130` |
| Software cluster | `model/library_for_machine1_integration/client_distribution.arxml` | `CMDemo_client` (`:41-57`) |
| Manifest maszyny (rozszerzenie: log/DLT) | `model/library_for_machine1_integration/machine_extension.arxml` | `:34-121`, logi do `/var/redirected/`, tryby CONSOLE/FILE/NETWORK |
| Service instance deployment | `model/library_for_machine1_integration/service_instances_someip_deployments.arxml` | Provided/Required instance id 29 (`:31-55`) |
| Serwer na Machine1 (wyłączony) | `model/library_for_machine1_integration/server_deployment.arxml.del`, `server_distribution.arxml.del` | rozszerzenie `.del` → nie łapie się w glob `*.arxml`; brak w nich grantów, które ma wersja Machine2 |
| Serwer na Machine2 | `model/library_for_machine2_integration/*` | demo dwóch maszyn – **pomijamy** |
| Kod aplikacji | `client/src/main.cpp`, `server/src/main.cpp` | sekcja „wzorce API” niżej |
| CMake | `CMakeLists.txt`, `client/CMakeLists.txt`, `client/files/aragen-helper.cmake`, `client/src/CMakeLists.txt` (analogicznie server) | sekcja e |
| Mapowanie instance specifier | `client/files/instance_specifier.txt:53-57` | `clientd/client/helloworld_RPort`, `serverd/server/helloworld_PPort` |
| Wygenerowane przez ara-gen | `.build/client/gen/clientd/includes/...`, `.build/client/gen/clientd/net-bindings/...` | sekcja e [ZAOBSERWOWANE] |

Wzorce API ara::com (z sampla i nagłówków CAPI):
- Init/deinit: `ara::core::Initialize()` / `Deinitialize()` (`client/src/main.cpp:79,122`); stan: `ara::exec::ExecutionClient{}.ReportExecutionState(kRunning)` (`:90`).
- Log: `CreateLogger("#COM","com-clientd",kDebug)` (`client/src/main.cpp:83`).
- Proxy: `Proxy::StartFindService(cb, InstanceIdentifier::MakeAny())`, `Proxy::Create(handle)` (`client/src/main.cpp:93-108`).
- Skeleton: klasa dziedzicząca po `skeleton::ServiceHelloWorldSkeleton`, `Create<Impl>(InstanceSpecifier{"serverd/server/helloworld_PPort"}).Value()`, `OfferService()` / `StopOfferService()` (`server/src/main.cpp:73-128`).
- Event po stronie skeletona: `Allocate()` → wypełnij → `Send(std::move(sample))` (`server/src/main.cpp:89-93`); API: `com/com/src/com/include/ara/com/internal/skeleton/event.h:199,231` (jest też `Send(const SampleType&)`, `:110`).
- Event po stronie proxy (sample go nie używa, klient woła metodę): `Subscribe(maxSampleCount)`, `SetReceiveHandler(handler)`, `GetNewSamples(callback, maxNumberOfSamples)`, `GetSubscriptionState()` (`com/com/src/com/include/ara/com/internal/proxy/event.h:103-139,209-256`).
- Pułapki API (z nagłówków):
  - `Proxy::HandleType` **nie ma konstruktora domyślnego** (`com/com/src/com/include/ara/com/internal/proxy/proxy.h:154-174`) – uchwyt z `FindService` przekazuj dalej od razu, nie deklaruj pustej zmiennej.
  - `FindService(InstanceSpecifier const&)` synchroniczne (`proxy.h:379`), zwraca `ara::core::Vector<HandleType>` (`types.h:215`).
  - Field po stronie skeletona: `Update(initial)` **przed** `OfferService`, inaczej `kFieldValueIsNotValid` (`skeleton/field.h:958-977`).
  - `ExecutionState::kTerminating` jest w R20-11 deprecated (`ara/exec/execution_client.h:77-86`), `execution_client.cpp:275-277` zwraca sukces bez wysyłki, emd ignoruje stany inne niż kRunning (`execution_manager.cpp:1267-1271`). Po SIGTERM po prostu kończ proces z kodem 0; po `exitTimeout` emd wysyła SIGKILL.

## e) ara-gen

- Wejście: katalogi/pliki ARXML (wszystkie `*.arxml` rekursywnie z podanych katalogów; `isoft/ara-gen/cmake/ara-gen.cmake:137-150`). W samplu: `${ARA_ARXMLS_DIR}/common`, `model/library_common`, `model/app`, `model/library_for_machine1_integration`, `${ARA_ARXMLS_DIR}/development_machines/system`, `.../machine1/common` (`samples/helloworld-cm/client/CMakeLists.txt:39-59`). `ARA_ARXMLS_DIR` = zainstalowane `share/ara-arxmls` z `isoft/arxmls/models` (`isoft/arxmls/CMakeLists.txt:125,142-145`).
- Tryby `-g ALL|CODE|PROJECT|PROJECT_UPDATE`, `-e <exe FQN>`, `-p <process>`, `-m <machine>`, `--someip-libs`, `--list-files` itd. (`isoft/ara-gen/README.md:100-175`).
- Ręcznie (komendy z dokumentacji; nikt z nas nie wpisał ich z palca, oznaczenie mówi, czy dany tryb `aragen` ma log z uruchomienia przez CMake albo `config.sh`):
  - kod: `aragen -g CODE -e /ClientApp/exe/clientd -o ./output/gen ./isoft/arxmls ./samples/helloworld-cm` (`isoft/ara-gen/README.md:290`). Tryb `-g CODE -e <exe>` działa: woła go build (`B1_f0_build.log:66-74`, `Generating f0_provider-build-helper-library_CodeGenerated.stamp`; pełna linia w `.build/provider/CMakeFiles/f0_provider-build-helper-library_CodeGenerated.dir/build.make:102`, tam `-e f0_provider`, czyli krótka nazwa, nie FQN) [ZAOBSERWOWANE]
  - szkielet projektu CMake: `aragen -g PROJECT -e /ClientApp/exe/clientd -o ./output ./isoft/arxmls ./samples/helloworld-cm` (`isoft/ara-gen/README.md:284`) [NIESPRAWDZONE – brak logu z uruchomienia]
  - manifesty procesu: `-p /ClientDeployment/client_process` (`:296`); maszyny: `-m /ISOFT/Development/Machine1` (`:302`). Oba tryby działają w jednym wywołaniu `aragen -m ... -p <lista procesów> --software-cluster ...`, które robi `config.sh` (`B2_f0_config.log:297-298`, `returncode:0`) [ZAOBSERWOWANE].
  - Binarka w SDK: `${SDK_INST_DIR}/ara-sysroot/ara/framework/1.0.0/bin/aragen` (`CMakeCache.txt:18`) [ZAOBSERWOWANE]; w źródłach wrapper `isoft/ara-gen/aragen` (`isoft/ara-gen/README.md:57-58`).
  - Alternatywa: `${SDK_INST_DIR}/ara-sysroot/build.sh -g PROJECT_CONFIG_DIR` (projectGenerate + `generateCodeConfig.json`) (`isoft/sdk-utils/src/template/sdk-build.sh.template:83-92,109-117`) [NIEPEWNE – format configu nieczytany].
- Z CMake (tak robi sample):
  1. `aragen-helper.cmake` ustawia `ARA_GEN_EXECUTABLE_FQN` (np. `/ClientApp/exe/clientd`, `client/files/aragen-helper.cmake:29`), `find_package(ara-gen ara-core ara-exec-execution-client ara-com ara-com-nsomeip)` (`:65-70`), `USE_NSOMEIP2 ON` (`:60-61`).
  2. `aragen_helper_add_build_helper_library()` (`client/CMakeLists.txt:62`) → `add_aragen` z `-o <DEST> -g CODE -e <exe>` (`isoft/ara-gen/cmake/ara-gen.cmake:80-191`); `--list-files` w czasie configure, błąd = `FATAL_ERROR "aragen failed!"` (`:129-132`); ARXML są `CMAKE_CONFIGURE_DEPENDS`.
  3. Powstaje biblioteka OBJECT `${ARA_GEN_EXECUTABLE}-build-helper-library` (`isoft/ara-gen/cmake/ara-gen-helper-base.cmake:162`) z include `<DEST>/includes` i `<DEST>/net-bindings` (`:69-74`); `DEST = ${PROJECT_BINARY_DIR}/gen/${ARA_GEN_EXECUTABLE}` (`:164`). Dla F0: `f0_provider-build-helper-library`, `.build/provider/gen/f0_provider/includes/fcw/f0/f0counterservice_skeleton.h` (klasa `fcw::f0::skeleton::F0CounterServiceSkeleton`), `.build/consumer/gen/f0_consumer/includes/fcw/f0/f0counterservice_proxy.h` (`fcw::f0::proxy::F0CounterServiceProxy`), `net-bindings/fcw/f0/nsomeip/*_impl.h` [ZAOBSERWOWANE].
  4. `aragen_helper_register_target(TARGET <exe> TYPE EXE)` (`client/src/CMakeLists.txt:27-44`) instaluje exe do `${HOME}/.isoft/tmp/ara_binout/<FQN>/<SDK_NAME>/` (`ara-gen-helper-base.cmake:131-153`) – stamtąd bierze je `config.sh`. Dlatego build musi zrobić `make install` (`build.sh -i`), samo `make` nie wystarczy.
- Gdzie lądują proxy/skeletony [ZAOBSERWOWANE w `samples/helloworld-cm/.build`]:
  - `client/gen/clientd/includes/hello/world/cm/servicehelloworld_proxy.h`, `servicehelloworld_common.h`, `includes/impl_type_*.h`
  - `client/gen/clientd/net-bindings/hello/world/cm/nsomeip/servicehelloworld_proxy_impl.h`, `net-bindings/client/runtime.cpp`
  - `server/gen/serverd/includes/hello/world/cm/servicehelloworld_skeleton.h` (+ `skeleton_impl.h` w net-bindings)
- Wyjścia manifestów (tryb deploy): `{process}_manifest.json`, `{process}_service_instance_manifest.json`, `{process}_nsomeip.json`, `{process}_log.json`, `{machine}_machine_manifest.json`, `{swcl}_function_groups.json` (`isoft/ara-gen/README.md:187-244`).
- Nie edytujemy wyjścia ara-gen ręcznie (FCW `AGENTS.md`).

## f) Uruchomienie helloworld-cm na Machine1

Sekwencja z dokumentacji, uruchomiona w F0-07 (wszystkie rc=0) [ZAOBSERWOWANE]:

```bash
# 1. build + install sampla (cmake w <prj>/.build, make install)
${SDK_INST_DIR}/ara-sysroot/build.sh -i "${CAPI_SRC_DIR}/samples/helloworld-cm"         # README.rst:103, docs:141-142
# 2. konfiguracja maszyny (configMachine -> manifesty + sysroot)
${SDK_INST_DIR}/ara-sysroot/config.sh -m Machine1 -s ${ARA_SYSROOT} \
    -a ${CAPI_SRC_DIR}/samples/helloworld-cm -p $(hostname -I)                         # README.rst:106, docs:155-158
# 3. start platformy (pierwszy znak pierwszego planu, ten sam terminal)
sudo ${ARA_SYSROOT}/run.sh -R                                                          # README.rst:126, docs:174
# 4. w drugim terminalu: przełączenie FG -> start aplikacji
sudo ${ARA_SYSROOT}/run.sh -c HelloWorldGroup.Driving                                  # README.rst:129, docs:178-181
# 5. stop
sudo ${ARA_SYSROOT}/run.sh -s                                                          # README.rst:149, docs:189
```

Co robią skrypty:
- `build.sh -i`: `cmake ${CMAKE_ARGS} -DCMAKE_INSTALL_PREFIX=<sysroot>/ara/framework/<ver> ..`, `make -j$(nproc)`, `make install` w `<prj>/.build` (`isoft/sdk-utils/src/template/sdk-build.sh.template:119-132`). Sample instaluje też `model/` do `share/samples/com_examples/${PRJ_NAME}/model` (`samples/helloworld-cm/CMakeLists.txt:31-34`), a exe do `~/.isoft/tmp/ara_binout/...` (`install_manifest.txt`) [ZAOBSERWOWANE].
- `config.sh`: wymaga `ara-tools/configMachine` (`ara-config.sh:97`) i istnienia `.../ara/framework/1.0.0/share/samples` (`:103-107`, wersja 1.0.0 na sztywno); woła `configMachine --keep-ara-gen-output -m /ISOFT/Development/${MACHINE} -r ${ARA_SYSROOT} ... -e ${HOME}/.isoft/tmp/ara_binout --withSDK ... --canUseExistingExe <sdk>/share/ara-arxmls ${APPLICATION}/model` (`:125-133`) → **bierze ARXML aplikacji tylko z `<-a>/model`**; podmienia IP maszyny w JSON (`:145-175`); kopiuje `run.sh` do `ARA_SYSROOT` (`:177`).
- `run.sh -R`: `ara_loader -s ${ARA_SYSROOT} -v` na pierwszym planie, bez cgroup (`are-run.sh:198-218`); `-c <FG>.<State>` → `shell_request_client -f -s` (`:220-233`); `-s` zabija `emd` SIGTERM (`:303-324`); pomoc `:363-376` (`-a` app, `-C` odczyt FG, `-m/-M` state machine, `-u` uninstall).

**Uwaga – Machine1 vs demo dwóch maszyn:** na Machine1 sample wdraża **tylko klienta**; serwer jest na Machine2 (`library_for_machine2_integration/`), a pliki serwera dla Machine1 są wyłączone (`*.arxml.del`). Na jednej maszynie klient startuje (`ReportExecutionState kRunning`), ale wisi w `future.get()` (`client/src/main.cpp:93-110`); przy `HelloWorldGroup.Off` nie kończy się po SIGTERM i EMD zabija go SIGKILL po `ExitTimeout` 5 s (`Process { client_process } terminated Unexpected because of { ExitTimeout }`) [ZAOBSERWOWANE F0-07]. To zachowanie sampla, nie platformy (`EMD exited with 0`). Uruchomienie pary klient+serwer na Machine1 wymaga kopii sampla poza CAPI (np. w FCW) z włączonymi plikami serwera – decyzja ludzi (źródeł CAPI nie zmieniamy).

Logi aplikacji idą na konsolę `ara_loader` (stdout `run.sh -R`), format: `2026/12/15 20:24:52.108 34 F0CO #COM Info [ F0 consumer received counter= 1 ]` (APPID, kontekst, poziom). **ara::log wstawia spację między argumentami strumienia** (`counter= 1`) [ZAOBSERWOWANE]. Teksty z kodu:
- serwer: `iSOFT for CAPI: ReportExecutionState kRunning` (`server/src/main.cpp:123`), `iSOFT for CAPI: EchoMethod call from client :<msg>` (`:86`).
- klient: `iSOFT for CAPI: Helloworld-cm-Client ReportExecutionState kRunning` (`client/src/main.cpp:91`), `... StartFindService CB called` (`:104`), `iSOFT for CAPI: Helloworld-cm-Client [n] call EchoMethod recv echo: From service iSOFT for CAPI:<msg>` (`:115-116`, `server/src/main.cpp:96`).
- README opisuje „logs of the two machines echoing” (`README.rst:141`); logi też w dlt-viewer 2.30.0 (`docs/building_and_running_CAPI.rst:166,183`) oraz w trybie FILE do `/var/redirected/` (`machine_extension.arxml:34-121`) – w kontenerze powstają binarne `/var/redirected/<APPID>.dlt` (np. `F0CO.dlt`, `F0PR.dlt`, `clie.dlt`; root, czytać dlt-viewerem) [ZAOBSERWOWANE].

## g) Typowe błędy

Format: objaw → przyczyna → poprawka → źródło. Wszystko z lektury; po pierwszym własnym buildzie i uruchomieniu dopisać [ZAOBSERWOWANE].

| Objaw | Przyczyna | Poprawka | Źródło |
|-------|-----------|----------|--------|
| `build.sh` kończy się „build result have been installed”, a exe nie ma | `build.sh` nie ma `set -e`; błąd cmake/make nie przerywa skryptu ani nie zmienia kodu wyjścia | sprawdzaj pliki wyjściowe i log (robi to `scripts/f0_build.sh`) | `isoft/sdk-utils/src/template/sdk-build.sh.template:119-132` |
| `config.sh` zwraca 0 mimo błędu configMachine | kod wyjścia to wynik końcowego `cp run.sh`; błąd widać tylko jako `❌ Error: Machine configuration update failed` | szukaj w logu `Machine configuration updated successfully` (robi to `scripts/f0_config.sh`) | `ara-config.sh:135-145,177-179` |
| `aragen failed!` w czasie `cmake` | zła ścieżka ARXML, zły FQN exe albo nierozwiązana referencja w modelu | sprawdź `ARA_GEN_EXECUTABLE_FQN` i listę `ARA_GEN_ARXMLS` | `isoft/ara-gen/cmake/ara-gen.cmake:129-132` |
| `config.sh`: `... share/samples not exist` | wersja `1.0.0` na sztywno, katalog powstaje dopiero przy `make install` jakiejś aplikacji | najpierw `build.sh -i` (F0 instaluje `share/samples/f0_smoke/model`) | `ara-config.sh:103-107` |
| Brak SDK / `build.sh` po odtworzeniu kontenera | SDK, `ARA_SYSROOT`, `~/.isoft` leżą w `$HOME` kontenera | `scripts/capi_up.sh --install-sdk`, potem build i config od nowa | sekcja a, D-007 |
| `capi_up.sh`: brak `/workspaces/fcw` w kontenerze | `devcontainer up` użył istniejącego kontenera bez mountu | `scripts/capi_up.sh --recreate` (tylko po sygnale ludzi, D-007) | devcontainer CLI 0.92.0 |
| Klient helloworld-cm wisi w FindService na Machine1 | serwer sampla jest tylko na Machine2 (`server_*.arxml.del` na Machine1) | dowód ara::com daje para F0 (D-008) | sekcja f |
| `error: no matching function for call to ...HandleType()` | `HandleType` nie ma konstruktora domyślnego | przekaż uchwyt z `FindService` bezpośrednio | `proxy.h:154-174` |
| Field: `kFieldValueIsNotValid` przy `OfferService` | brak `Update(initial)` przed ofertą | `field.Update(v)` przed `OfferService()` | `skeleton/field.h:958-977` |
| `f0_run.sh`/grep nie widzi wartości `counter=N` | ara::log dodaje spację między argumentami: `counter= N` | regex `counter= ?[0-9]+` (poprawione w `scripts/f0_run.sh`) | F0-07, `ara_loader.log` |
| `GetNewSamples` co poll zwraca `ComError:2` „Application holds more SamplePtrs than commited in Subscribe()” | binding nsomeip zwraca `ComErrc::kMaxSamplesReached` także przy **pustej** kolejce („no new samples”) | traktuj `kMaxSamplesReached` przy pollingu jako brak próbek (consumer F0); CAPI i tak loguje własne Warn „no new samples” | `com/com/src/nsomeip/include/ara/com/internal/nsomeip/proxy/nsomeip_event.h:308-314`, `com_error_domain.h:59` |
| Po `config.sh` innej aplikacji znika poprzednia (np. `CMDemo_client`) | configMachine czyści katalog `swcls/` w sysroot i wdraża tylko podane `-a` | po zmianie aplikacji zawsze `config.sh` od nowa; na raz jedna aplikacja (dwa procesy w jednym wdrożeniu: sekcja k) | `B2_f0_config.log:309` („cleanDir, entry:<DirEntry 'CMDemo_client'> is removed”) |
| Proces zabity SIGKILL przy zmianie FG na Off | nie zakończył się w `ExitTimeout` (domyślnie 5 s, `DefaultExitTimeout: 5`) | obsłuż SIGTERM i wyjdź z pętli; nie blokuj na `future.get()` bez timeoutu | `A4_hw_ara_loader.log` |
| Field: pierwsza próbka u subskrybenta to dopiero następny `Update`, brak wartości bieżącej | ten sam proxy subskrybuje **najpierw event, potem field** (dwa `Subscribe` tuż po sobie): initial value fieldu nie przychodzi (2/2 przebiegi). Field subskrybowany sam (4/4) albo przed eventem (2/2): wartość bieżąca po ~22 ms (z odpytywaniem co 20 ms, `kPollPeriod` w `probe_consumer/src/main.cc`, więc to nie czas transportu) | subskrybuj fieldy **przed** eventami; po `Subscribe` zrób raz `Get()` jako zabezpieczenie | F0-06 [ZAOBSERWOWANE]; przyczyna [NIEPEWNE]: logika initial events w `isoft/nsomeip/src/nsomeip/core/nsi_service.c:2502-2575` (jedno initial na komunikat SD, PRS_SOMEIPSD_00571/572) |
| `ParseError: not well-formed` w ARXML z komentarzem | `--` (np. `--late`) jest niedozwolone w komentarzu XML | nie pisz `--` w `<!-- -->` | XML 1.0; F0-06 |
| cpplint `whitespace/indent_namespace` przy stałej z napisem w następnym wierszu | fałszywy alarm: wcięta kontynuacja bezpośrednio w namespace (typowe dla długich ścieżek InstanceSpecifier) | przenieś stałą do funkcji, która jej używa; przy tablicy daj przecinek po ostatnim elemencie | F1-07 [ZAOBSERWOWANE] |
| Brak grantów IAM | na Machine1 egzekwowanie IAM jest wyłączone, więc brak grantu nie blokuje; F0 i tak deklaruje granty (offer/find/event) na przyszłość | – | `isoft/arxmls/models/development_machines/machine1/common/simple_module_instantiations/iam.arxml:38-39`; `isoft/ara-gen/generator/parser/iam_builder.py:79-95,292-313` |

## h) F0 smoke: para `f0_provider` / `f0_consumer` (`apps/f0_smoke/`)

Decyzje: D-005 (C++14), D-006 (`apps/f0_smoke/` w całości Integrator), D-007 (recreate kontenera tylko po sygnale ludzi), D-008 (bramka F0). Stan: **bramka F0 PASS (F0-07, 2026-12-15)**: build z `-Werror` bez ostrzeżeń, provider wysłał 16, consumer odebrał 15 różnych wartości w 15 s, oba procesy `Terminated with exit code { 0 }` po SIGTERM [ZAOBSERWOWANE]. Logi: `~/OpenBot/Shared/fcw_logs/f0/`.

Układ (ścieżki względem repo FCW):

| Plik / katalog | Rola |
|----------------|------|
| `apps/f0_smoke/model/library_common/f0_service_interfaces.arxml` | `/F0Smoke/Interfaces/F0CounterService`, namespace `fcw::f0`, event `counter` typu `/AUTOSAR/StdTypes/uint32_t` |
| `.../library_common/f0_service_interfaces_someip_deployments.arxml` | SERVICE-INTERFACE-ID 3001, event 0x0001 (UDP), eventgroup 1 |
| `.../library_common/f0_function_groups.arxml` | FG `F0Group`: `Off` (initial), `Running` (smoke), `Probe` (F0-06), `LatencyHandler` i `LatencyPoll` (F1-01) |
| `.../app/f0_{provider,consumer}_design.arxml` | exe `/F0ProviderApp/exe/f0_provider` (SWC `provider`, P-PORT `counter_PPort`), `/F0ConsumerApp/exe/f0_consumer` (SWC `consumer`, R-PORT `counter_RPort`) |
| `.../library_for_machine1_integration/f0_{provider,consumer}_deployment.arxml` | PROCESS w `F0Group.Running`, STARTUP-CONFIG, mapowanie na Machine1, DLT, port UDP providera 5101 |
| `.../library_for_machine1_integration/f0_service_instances_someip_deployments.arxml` | instancja 1 (provided/required) |
| `.../library_for_machine1_integration/f0_distribution.arxml` | jeden software cluster `F0Smoke` z obiema aplikacjami |
| `.../library_for_machine1_integration/f0_iam_grants.arxml` | granty offer/find/event dopięte do `Machine1/IamModuleInstantiation` (ten sam wzorzec dzielenia `GRANT-REFS` na wiele plików stosuje platforma, np. `development_machines/machine1/processes/ucmmd/deployment/grant.arxml`) |
| `.../library_for_machine1_integration/f0_machine_extension.arxml` | LOG-AND-TRACE dla `F0PR` / `F0CO` |
| `apps/f0_smoke/CMakeLists.txt` | osobny projekt (nie w głównym CMake FCW); instaluje `model/` do `share/samples/f0_smoke/model` |
| `apps/f0_smoke/{provider,consumer}/` | `CMakeLists.txt`, `files/aragen-helper.cmake` (kopia wzorca sampla z innym FQN), `src/main.cc` |
| `.../library_common/f0_probe_service_interfaces{,_someip_deployments}.arxml` | F0-06: `/F0Smoke/Interfaces/F0ProbeService` (ID 3002): event `value_f64` (double, 0x0001, eventgroup 1), field `warning` typu struct `fcw::f0::F0WarningType {uint32_t level; uint64_t source_timestamp_ns}` (getter METHOD-ID 16, notifier EVENT-ID 2, eventgroup 2, bez settera) |
| `.../app/f0_probe_{provider,consumer}_design.arxml`, `.../f0_probe_{provider,consumer}_deployment.arxml`, `.../f0_probe_service_instances_someip_deployments.arxml` | F0-06: exe `f0_probe_provider` (UDP 5102), `f0_probe_consumer` w **dwóch procesach** (`f0_probe_consumer_process`, `f0_probe_late_process` z argumentem `--late`), wszystkie w `F0Group.Probe`; APPID `F0PP`/`F0PC`/`F0PL` |
| `apps/f0_smoke/probe_{provider,consumer}/` | F0-06: testy REQ-13 i DEC-12 (c); `scripts/f0_probe_run.sh`. F1-01: `src/latency_{provider,consumer}.{h,cc}`, uruchamiane argumentami `--latency`, `--latency-handler`, `--latency-poll` |
| `apps/f0_smoke/probe_common/latency_common.h` | F1-01: wspólne stałe, zegar i nagłówek CSV obu stron pomiaru |
| `scripts/f1_latency_run.sh`, `scripts/lib/f1_latency_eval.py` | F1-01: pomiar jedną komendą i ocena CSV (sekcja j) |
| `apps/f0_smoke/cmake/f0_smoke_warnings.cmake` | C++14, `-Wall -Wextra -Wpedantic [-Werror]`, gen jako SYSTEM |

Kontrakt instance specifier: `<exe>/<root SWC prototype>/<port>` → `f0_provider/provider/counter_PPort`, `f0_consumer/consumer/counter_RPort`.

Sekwencja (host, repo FCW; każdy skrypt ma `--help`, `f0_*` same przechodzą do kontenera):

```bash
scripts/capi_up.sh --recreate --install-sdk   # tylko po sygnale (D-007); bez --recreate, gdy mount już jest
scripts/f0_build.sh                           # build.sh -i apps/f0_smoke; --no-werror przy ostrzeżeniach z gen/
scripts/f0_config.sh                          # config.sh -m Machine1 -a /workspaces/fcw/apps/f0_smoke
scripts/f0_run.sh                             # run.sh -R w tle, -c F0Group.Running, ocena logów, stop
scripts/f0_stop.sh                            # sprzątanie, gdy f0_run.sh --keep-running albo przerwany
```

Kryterium PASS (`f0_run.sh`): consumer zalogował `F0 consumer received counter= <n>` (ze spacją) dla ≥ 5 różnych n w ciągu 15 s. Logi w `apps/f0_smoke/.run/` (`build.log`, `config.log`, `ara_loader.log`, `fg.log`, `collected.log`); `.build/` i `.run/` są w `.gitignore`. Pierwsza wartość (`counter= 0`) zwykle ginie: provider wysyła ją przed subskrypcją consumera.

F0-06 (testy przed zamrożeniem kontraktu F1): `scripts/f0_probe_run.sh` (domyślnie 25 s, stan `F0Group.Probe`, logi `.run/probe_*.log`), wyniki w sekcji i. Smoke `f0_run.sh` nie widzi procesów probe (inny stan FG) i nadal daje rc=0 [ZAOBSERWOWANE].

Kontrole statyczne na hoście (dozwolone bez kontenera):

```bash
for f in scripts/*.sh scripts/lib/*.sh; do bash -n "$f"; done
python3 -I -c "import sys,xml.dom.minidom; [xml.dom.minidom.parse(f) for f in sys.argv[1:]]" $(find apps/f0_smoke/model -name '*.arxml')   # brak xmllint na hoście
V=~/OpenBot/Shared/fcw_tools/venv/bin; $V/clang-format --dry-run --Werror apps/f0_smoke/*/src/main.cc; $V/cpplint apps/f0_smoke/*/src/main.cc
```

## i) ara::com: double i field na Machine1 (F0-06, 2026-12-15)

Wszystko [ZAOBSERWOWANE] w 4 przebiegach `scripts/f0_probe_run.sh` (logi `~/OpenBot/Shared/fcw_logs/f0/F06_*`), lokalnie na Machine1 przez SOME/IP (nsomeip). Wynik każdego kryterium osobno:

| Co sprawdzono | Wynik | Log |
|---------------|-------|-----|
| `double` bit w bit (REQ-13) | 4/4 | `F06_probe_run{1,2,3,4}.log`, `REQ-13: PASS` |
| każdy `Update` wykonany **po** `Subscribe` dociera | 4/4 | `F06_probe{1,2,3,4}_ara_loader.log` |
| spóźniony subskrybent dostaje wartość bieżącą | 4/4 | `F06_probe_run{1,2,3,4}.log`, punkt c |

**Przebieg 2 ma w logu `DEC-12 (c): FAIL`** (`F06_probe_run2.log:22-25`, odebrane `[3, 4]`). Ówczesne kryterium b wymagało wszystkich poziomów 1..4, a konsument znalazł usługę dopiero po `Update` 1 i 2: `Update` 1 o 16.340, 2 o 17.343, `Subscribe` o 17.671, `Update` 3 o 18.345, 4 o 19.347 (`F06_probe2_ara_loader.log:2883-3915`). Poziomy 3 i 4, wysłane po `Subscribe`, oba doszły. Po tym przebiegu kryterium b w skrypcie brzmi „dociera każdy `Update` po `Subscribe`”; przebiegi 3 i 4 oceniono już tak.

**Czasy ~20 i ~22 ms poniżej zawierają odpytywanie co 20 ms** (`kPollPeriod` w `apps/f0_smoke/probe_consumer/src/main.cc`), więc nie są czasem transportu. Pomiar samego transportu: sekcja j.

**double (REQ-13):** event typu `/AUTOSAR/StdTypes/double` przenosi 64 bity bez zmian dla: `0.0`, `-0.0`, `1.5`, `-123.25`, `DBL_MAX`, `DBL_MIN`, `denorm_min` (`0x0000000000000001`), `+inf`, `-inf`, quiet NaN (`0x7ff8000000000000`) i NaN z payloadem `0x7ff8000000000abc`. Bity porównywane przez `memcpy` do `uint64_t`; ara::log nie ma publicznego hex dla 64 bitów, formatujemy ręcznie.

**Field z notifierem i getterem, bez settera (DEC-12 wariant c, REQ-24):**
- ARXML: `<FIELD>` z `HAS-GETTER true`, `HAS-NOTIFIER true`, `HAS-SETTER false` (wzorzec `ucm/service_interface/package_management.arxml:56-64`); w deploymencie `SOMEIP-FIELD-DEPLOYMENT` z `<GET>` (METHOD-ID) i `<NOTIFIER>` (EVENT-ID), eventgroup wskazuje `.../<deployment>/<field>/<field>_notifier` (`service_interface_someip/package_management.arxml:38-53,159-167`).
- `OfferService()` bez wcześniejszego `Update()` zwraca `ComError:6:Field Value is not valid` (`ComErrc::kFieldValueIsNotValid`, `com_error_domain.h:63`); źródło: wygenerowany `OfferService` woła `EnsureAvailable()` (`ara-gen templates/service/skeleton_service_h.j2:110-121`, `skeleton/field.h:958-977`).
- `Update(initial)` **przed** `OfferService()` zwraca sukces, potem `OfferService()` OK.
- Każdy `Update` po subskrypcji dociera do subskrybenta, 4/4 przebiegi (w ciągu ~20 ms, z odpytywaniem co 20 ms).
- Spóźniony subskrybent (Subscribe ~6,2 s po ostatnim `Update`, 4/4 przebiegi) dostaje wartość bieżącą ~22 ms po `Subscribe`, z odpytywaniem co 20 ms (initial event SOME/IP SD).
- `Get()` (proxy, `Future<T>`, `proxy/field.h:762`) zwraca wartość bieżącą bez `RegisterGetHandler` po stronie skeletonu (CAPI odpowiada z ostatniej wartości, `skeleton/field.h:1030`).
- **Pułapka:** gdy proxy subskrybuje event i zaraz potem field, initial value fieldu nie przychodzi (sekcja g). Reguła: fieldy subskrybuj przed eventami, a po `Subscribe` wywołaj raz `Get()`.
- Typ struct: `impl_type_<nazwa_lowercase>.h` w `gen/<exe>/includes/<namespace>/`, pola jak SHORT-NAME elementów (`level`, `source_timestamp_ns`); nagłówek proxy/skeleton włącza go sam.

**Dwa procesy z jednego exe:** dwa PROCESS z tym samym `EXECUTABLE-REF`, osobne STARTUP-CONFIG (drugi z `<PROCESS-ARGUMENTS><PROCESS-ARGUMENT><ARGUMENT>--late</ARGUMENT>`, wzorzec `ucmmd/integration/process.arxml:78-85`), osobne mapowania `SERVICE-INSTANCE-TO-PORT-PROTOTYPE-MAPPING` i DLT; jeden `SOMEIP-SERVICE-INSTANCE-TO-MACHINE-MAPPING` na instancję. W `manifest.json` procesu: `"processArgument": ["--late"]`.

## j) Opóźnienie SOME/IP na Machine1 (F1-01, 2026-12-15)

Wszystko [ZAOBSERWOWANE], chyba że oznaczono inaczej. Logi: `~/OpenBot/Shared/fcw_logs/f1/` (`summary.txt`, CSV każdego przebiegu, `ara_loader.log`, `transport_check.txt`).

```bash
scripts/f1_latency_run.sh            # 3 przebiegi na wariant, ok. 7 min; --runs N; rc=0 tylko gdy doszły wszystkie próbki
```

Wymaga wcześniej `f0_build.sh` i `f0_config.sh`. Skrypt sam startuje i zatrzymuje platformę.

**Metoda:** nadawca co 50 ms (20 Hz) wysyła field, a 25 ms później event; w obu jest czas `steady_clock` w ns sprzed `Update()`/`Send()`. Po 1000 próbek każdego rodzaju na przebieg. Odbiorca zapisuje czas po wyjęciu próbki przez `GetNewSamples`. Dwa warianty: handler (`SetReceiveHandler`, `GetNewSamples` wywołane w handlerze) i odpytywanie co 20 ms. Próbki są trzymane w pamięci i zapisywane do CSV na końcu.

**Ten sam zegar:** oba procesy mają tę samą przestrzeń czasu (`/proc/self/ns/time` = `time:[4026531834]`) i `steady_clock` równy `CLOCK_MONOTONIC`; każdy CSV ma to w nagłówku. Wszystkie opóźnienia są dodatnie.

**Wynik** (µs, 3 przebiegi × 1000 próbek w każdym wierszu, doszło 12000 z 12000):

| Odbiór | Rodzaj | Wysłane / odebrane | min | mediana | p95 | p99 | max | > 20 ms |
|--------|--------|--------------------|-----|---------|-----|-----|-----|---------|
| handler | field | 3000 / 3000 | 411 | 633 | 930 | 1172 | 9500 | 0 |
| handler | event | 3000 / 3000 | 425 | 630 | 913 | 1108 | 9306 | 0 |
| co 20 ms | field | 3000 / 3000 | 539 | 10866 | 19965 | 20764 | 28817 | 147 (4,9 %) |
| co 20 ms | event | 3000 / 3000 | 526 | 10770 | 19921 | 20735 | 29518 | 140 (4,7 %) |

- Sam transport, od `Update()` do wejścia do handlera: field mediana 600, p99 1087, max 9467; event 603, 1064, 9262.
- W tym samo wywołanie `Update()`/`Send()` po stronie nadawcy: mediana ok. 0,2 ms, max 9 ms.
- Field i event różnią się nieznacznie, więc opóźnienie nie rozstrzyga wyboru w DEC-12.

**Wniosek dla `kMaxLatencyMs` (DEC-12, REQ-20; decyzja ludzi):**
- Odpytywanie co 20 ms nie spełnia 20 ms w ≥ 99 % cykli: w limicie mieści się ok. 95 %, a p99 to 20,8 ms. Do tego dochodzą obliczenia i wysłanie DriverWarning.
- Z handlerem 20 ms zostawia zapas: p99 ok. 1,2 ms, max 9,5 ms, bez obliczeń FCW i bez obciążenia.
- Liczby dotyczą jednego przesłania (Provider → Consumer). REQ-20 kończy się na wysłaniu DriverWarning, więc trzeba doliczyć obliczenia i drugie wywołanie `Update()`.

**Handler:** działa w wątku CAPI, nie w `main` (log `received_on_main_thread= no`), więc dane wspólne z `main` wymagają synchronizacji. `GetNewSamples` wolno wołać w handlerze: próbka jest już w kolejce, a wywołanie idzie poza mutexem bindingu.

**`Update()` z niezmienioną wartością wysyła notyfikację (REQ-21):** tak, 10 z 10 w każdym z 6 przebiegów. Dowód w `ara_loader.log`: `F1 latency provider unchanged Update n= …` i `F1 latency consumer unchanged value received n= …`. Pomijanie takich samych wartości istnieje w kodzie tylko pod `HAS_COM_EVENT_SEND_TRIGGER` (`skeleton/field.h:682-734`); opcja jest domyślnie wyłączona (`cmake/Config.cmake:118`) i nie ma jej we flagach naszego buildu. Po włączeniu tej opcji w SDK sprawdź to ponownie.

**Dane nie idą przez UDP:** na jednej maszynie próbki przechodzą przez gniazdo uniksowe demona `nsomeipd`. W 10 s wysłano 400 komunikatów, a licznik `OutDatagrams` wzrósł o 25 przy `InDatagrams` 0 (`transport_check.txt`). Pomiar nie mówi nic o opóźnieniu w sieci Ethernet.

**Reguła `SCHEDULING-POLICY`:** w manifestach FCW używamy `SCHED_OTHER` z `SCHEDULING-PRIORITY` 12, tak jak 40 STARTUP-CONFIG w `isoft/` i `samples/` CAPI.
- Nie kopiuj `RR` z helloworld-cm (`client_deployment.arxml`, `server_deployment.arxml`). EMD odrzuca tę wartość (`Invalid SchedulingPolicy of { RR }, set to default value {Other}`) i ustawia zwykłą klasę. Pomiar F1-01 szedł jeszcze z `RR`, czyli w tej samej klasie co teraz.
- Parser zna m.in. `SCHED_RR` (`exec/execution-manager/src/config/src/execution_manifest.cpp:471-482`), ale żadne REQ go nie wymaga i go nie testujemy.
- Priorytet przy `SCHED_OTHER` działa jako nice: nice = 20 − priorytet, czyli 12 daje nice 8 (`process.cpp:850-855`, `nai_unix.c:306-395`; `ps` w F0-14: TS, NI 8). To samo mają `nsomeipd`, `tsyncd` i `phmd`. Wyższa liczba to wyższy priorytet. Pod obciążeniem procesy z nice 0 dostaną więcej czasu procesora niż FCW.
- Po zmianie (F0-14) log EMD nie zawiera `Invalid SchedulingPolicy`: `~/OpenBot/Shared/fcw_logs/f1/F0-14_f0_run_ara_loader.log`.

**Ograniczenia:** jedna maszyna; WSL2 (bez gwarancji czasu rzeczywistego, stąd możliwe pojedyncze skoki do 9,5 ms, przyczyny nie badano); bez obciążenia; ładunek 12 B (field) i 8 B (event), dużo mniejszy niż lista do 32 obiektów; SDK z buildu Debug; logi CAPI na poziomie DEBUG w czasie pomiaru. Po powstaniu prawdziwej ObjectList pomiar trzeba powtórzyć na jej ładunku.

## k) Kontrakt FCW na Machine1 i wskazówki do F2 (F1-07, F1-09, 2026-12-15)

[ZAOBSERWOWANE], chyba że oznaczono inaczej. Para próbna: `apps/f1_contract_probe/` (to nie są aplikacje FCW). Logi: `~/OpenBot/Shared/fcw_logs/f1/contract/` i pliki `F1-07_*` obok.

```bash
scripts/f1_contract_run.sh              # build, wdrożenie, próba, ocena, stop; rc=0 tylko przy PASS
scripts/f1_contract_run.sh --no-deploy  # sama próba na tym, co już wdrożone
scripts/fcw_deploy.sh PROJEKT           # samo zbudowanie i wdrożenie dowolnego apps/PROJEKT
scripts/f1_find_service_run.sh --clean --repeat 3 --stop-cycles 150
                                        # F1-09: StartFindService przy różnej kolejności startu; rc=0 tylko przy PASS
scripts/f0_stop.sh --group ContractProbeGroup   # sprzątanie po przerwanej próbie
```

Po próbie wdrożona jest ostatnia aplikacja. Powrót do F0: `scripts/f0_build.sh`, `scripts/f0_config.sh`.

### Jedno wdrożenie z kilku katalogów

`fcw_deploy.sh` buduje `apps/PROJEKT`, składa katalog tymczasowy i podaje go do `config.sh -a`:

```
model/*.arxml                     ->  KAT/.stage/model/contract/
config/someip, config/machine1    ->  KAT/.stage/model/config/
KAT/model/                        ->  KAT/.stage/model/app/
```

KAT to `apps/PROJEKT`, a dla projektu `fcw` katalog `config/fcw` (F2-01). Od F2-01 do wdrożenia idą tylko `config/someip` i `config/machine1`. `config/fcw/` to model jednego wdrożenia i nie może trafić do sondy F1.

- `.stage/`, `.build/` i `.run/` muszą być w `.gitignore` projektu. W repo jest tylko jedna kopia kontraktu.
- Przy kompilacji ara-gen czyta `model/` i `config/` prosto z repo (`cmake/f1_contract_probe.cmake`, `F1_PROBE_ARXMLS`).
- `config/` ma to, co wspólne: ID SOME/IP, instancje, porty UDP, granty (tabela w `config/README.md`). Model aplikacji ma exe, procesy, function group, software cluster, mapowania portów i kanały logów.
- Skrypt przerywa, gdy `emd` działa albo gdy w logu buildu jest ostrzeżenie lub błąd (`build.sh` sam zwraca 0).
- `radar_provider` i `fcw_consumer` mają osobne katalogi, a wdrożyć trzeba je razem. Od F2-01 robi to projekt zbiorczy `config/fcw` (niżej): `add_subdirectory` katalogów spoza drzewa projektu działa, gdy poda się katalog binarny.

### Dwa procesy w jednym wdrożeniu

| Element | Gdzie w próbie | Uwaga |
|---|---|---|
| `SOFTWARE-CLUSTER` | `f1_contract_distribution.arxml` | jeden; wymienia **każde** exe (`CONTAINED-AR-ELEMENT-REFS`) i **każdy** proces (`CONTAINED-PROCESS-REFS`) |
| function group | `f1_contract_function_group.arxml` | jedna, stany `Off`, `Running` oraz `ProviderOnly`, `ConsumerOnly`, `Both` (F1-09); klaster ją zgłasza w `CLAIMED-FUNCTION-GROUP-REFS` |
| `PROCESS` + `STARTUP-CONFIG` | `f1_contract_{provider,consumer}_deployment.arxml` | osobne dla każdego procesu, także gdy dwa procesy mają to samo exe |
| `PROCESS-TO-MACHINE-MAPPING` | tamże | po jednym na proces |
| `SERVICE-INSTANCE-TO-PORT-PROTOTYPE-MAPPING` | tamże | po jednym na parę proces–port; portu, którego proces nie używa, nie mapuj |
| kanały logów i APPID | `*_deployment.arxml`, `f1_contract_machine_extension.arxml` | osobne dla każdego procesu |

IAM: ara-gen daje uprawnienie tylko pierwszemu procesowi zmapowanemu na daną instancję usługi, chyba że wybierze go `DESIGN-REF` (`iam_builder.py:292-313`). Na Machine1 to nie blokuje, bo IAM nie jest egzekwowane. Przy testowym odbiorcy obok `fcw_consumer` trzeba o tym pamiętać.

### Nazwy w kodzie i InstanceSpecifier

Nazwy z `model/README.md`, sekcja 2.3, są potwierdzone:

| | ObjectList | DriverWarning |
|---|---|---|
| nagłówki | `fcw/service/objectlist_{skeleton,proxy}.h` | `fcw/service/driverwarning_{skeleton,proxy}.h` |
| klasy | `fcw::service::skeleton::ObjectListSkeleton`, `fcw::service::proxy::ObjectListProxy` | `fcw::service::skeleton::DriverWarningSkeleton`, `fcw::service::proxy::DriverWarningProxy` |
| składowa | `object_list` (event) | `driver_warning` (field) |
| typy w `fcw::service` | `ObjectListType`, `RadarObjectType`, `RadarObjectVectorType` (= `ara::core::Vector<RadarObjectType>`) | `DriverWarningType`, `enum class WarningLevelType : std::uint8_t` |

- Exe dostaje tylko nagłówki strony, której używa (skeleton dla P-PORT, proxy dla R-PORT).
- Pola wygenerowanych struktur nie mają wartości początkowych: pisz `ObjectListType list{};`.

Wzór ścieżki: `<SHORT-NAME exe>/<SHORT-NAME ROOT-SW-COMPONENT-PROTOTYPE>/<SHORT-NAME portu>`. Nie ma w niej nazwy procesu ani pakietu.

| Port | Ścieżka w próbie | Propozycja na F2 |
|---|---|---|
| nadawca ObjectList | `f1_contract_provider/provider/object_list_PPort` | `radar_provider/provider/object_list_PPort` |
| odbiorca ObjectList | `f1_contract_consumer/consumer/object_list_RPort` | `fcw_consumer/consumer/object_list_RPort` |
| nadawca DriverWarning | `f1_contract_consumer/consumer/driver_warning_PPort` | `fcw_consumer/consumer/driver_warning_PPort` |
| odbiorca DriverWarning | `f1_contract_provider/provider/driver_warning_RPort` | w osobnym testowym odbiorcy |

### Argumenty i otoczenie procesu

Argument z wartością to **dwa** osobne `PROCESS-ARGUMENT`; w `argv` są wtedy dwa napisy:

```xml
<STARTUP-CONFIG>
  <SHORT-NAME>f1_contract_provider_config</SHORT-NAME>
  <PROCESS-ARGUMENTS>
    <PROCESS-ARGUMENT><ARGUMENT>--start-delay-ms</ARGUMENT></PROCESS-ARGUMENT>
    <PROCESS-ARGUMENT><ARGUMENT>3000</ARGUMENT></PROCESS-ARGUMENT>
  </PROCESS-ARGUMENTS>
  <SCHEDULING-POLICY>SCHED_OTHER</SCHEDULING-POLICY>
  <SCHEDULING-PRIORITY>12</SCHEDULING-PRIORITY>
  <TERMINATION-BEHAVIOR>PROCESS-IS-NOT-SELF-TERMINATING</TERMINATION-BEHAVIOR>
  <TIMEOUT>
    <ENTER-TIMEOUT-VALUE>5.0</ENTER-TIMEOUT-VALUE>
    <EXIT-TIMEOUT-VALUE>2.0</EXIT-TIMEOUT-VALUE>
  </TIMEOUT>
</STARTUP-CONFIG>
```

- `argv[0]` to sama nazwa exe, bez ścieżki.
- Katalog roboczy: `${ARA_SYSROOT}/ara/swcls/<software cluster>/1.0.0`. Użytkownik: root (uid 0).
- Wartości `TIMEOUT` są w sekundach i trafiają do `manifest.json` (`enterTimeout`, `exitTimeout`).

### Szukanie usługi: StartFindService (F1-09)

Odbiorca `apps/f1_contract_probe/consumer/src/main.cc` (klasa `ObjectListFinder`) szuka ObjectList przez `StartFindService`. Przeciążenie z `InstanceSpecifier`: `proxy.h:496-512` (`com/com/src/com/include/ara/com/internal/proxy/`), `StopFindService`: `proxy.h:520`.

Wzorzec (skrót; pełny kod w pliku):

```cpp
// Handler tylko zapisuje uchwyty pod własnym mutexem: działa w wątku CAPI
// pod mutexem CAPI albo w main, w środku StartFindService.
auto started = ObjectListProxy::StartFindService(
    [this](Handles handles, ara::com::FindServiceHandle) { Put(handles); },
    port);                                   // ara::core::InstanceSpecifier
// Pętla główna (co kPollPeriod, do SIGTERM) woła Poll():
//   lista pusta          -> szukamy dalej
//   pierwszy raz niepusta -> nic (jeden obieg zwłoki, zob. niżej)
//   drugi raz niepusta    -> StopFindService, potem Proxy::Create i Subscribe
// Przy zamykaniu StopFindService tylko, jeśli usługi nie znaleziono.
```

Kolejność startu wymusza EM, bez `EXECUTION-DEPENDENCY` i bez opóźnienia w programie: stany `ProviderOnly`/`ConsumerOnly`, po 4 s `Both`. Proces z tym samym `STARTUP-CONFIG` w obu stanach działa dalej (ten sam pid przed i po zmianie stanu). Wyniki, 3 przebiegi na przypadek (`~/OpenBot/Shared/fcw_logs/f1/F1-09_find_service_run.log`, katalogi `find_service/{a,b,c}_N/`):

| Przypadek | Handler zgłosił usługę | Wątek handlera | Wywołań | Listy | Zamknięcie odbiorcy |
|---|---|---|---|---|---|
| a) nadawca pierwszy | 0,5–0,7 ms po wywołaniu `StartFindService` (usługa już była) | `main`, w środku `StartFindService` | 1 | 64/64 | kod 0, 84–92 ms |
| b) odbiorca pierwszy, nadawca 4,1 s później | 0,2–0,9 ms po powrocie z `OfferService` (1,0–1,4 ms od wejścia) | wątek CAPI | 1 | 64/64 | kod 0, 84–100 ms |
| c) bez nadawcy, SIGTERM w trakcie szukania | – | – | 0 | – | kod 0, 85–105 ms |

Czasy zamknięcia liczone z logu EMD (od SIGTERM do zakończenia procesu). Samo `StartFindService` trwa 0,5–0,7 ms.

**Zakleszczenie w `StopFindService` [ZAOBSERWOWANE, przyczyna ze źródeł].** Pierwsza wersja wołała `StopFindService` przy zamykaniu. Gdy nadawca i odbiorca dostają SIGTERM razem, wątek CAPI zgłasza zniknięcie usługi (`OnServiceAvailable avail 0`), a w tej samej chwili `main` woła `StopFindService`. `StopFindService` trzyma mutex CAPI i czeka na wątek CAPI (`nsomeip_runtime.cpp:2573-2583`, `nsi_routing.c:826-829`), a wątek CAPI czeka na ten sam mutex (`:2557-2561`). Objaw: w rekordzie odbiorcy jest `find_stop` bez `find_stopped`, a EMD po `EXIT-TIMEOUT-VALUE` zabija proces: `Force to kill process f1_contract_consumer_process ... TerminateCause: ExitTimeout`, `Terminated by signal { 9 }` (`F1-09_deadlock_contract/ara_loader.log:8104-8107`). Zdarzyło się raz w próbie kontraktu, a w 60 cyklach zamknięcia naraz ani razu (`F1-09_stop_at_shutdown_2/`), więc to rzadki wyścig.

Reguła: `StopFindService` wołamy o jeden obieg pętli po pierwszym zgłoszeniu usługi, gdy wątek CAPI skończył już obsługę zgłoszenia. Przy zamykaniu wołamy je tylko wtedy, gdy usługi nie znaleziono, czyli gdy nie ma nadawcy, który mógłby zniknąć. Zostaje okno ok. 0,3 ms na zmianę dostępności w trakcie samego `Stop()`. Po tej zmianie: 150 cykli zamknięcia naraz bez zakleszczenia: 300 zamknięć (nadawca i odbiorca), wszystkie z kodem 0 w 51–135 ms (przypadek d w tym samym logu).

Wcześniejsze `StopFindService` nie psuje powrotu nadawcy: nadawca zatrzymany i uruchomiony ponownie (stany `Both`, `ConsumerOnly`, `Both`) po ponownym `OfferService` znów wysyła do tego samego proxy, a odbiorca dostał 64 + 64 listy bez nowego szukania (`F1-09_restart/`, jednorazowo).

### Co będzie potrzebne w manifestach `radar_provider` i `fcw_consumer`

| Wymaganie | W manifeście | W kodzie |
|---|---|---|
| start w dowolnej kolejności (REQ-23) | brak `EXECUTION-DEPENDENCY` między procesami | `StartFindService` z handlerem, `StopFindService` zaraz po znalezieniu (wzorzec niżej); `driver_warning.Update(kUnavailable)` przed `OfferService()` |
| plik scenariusza (D-021) | dwa `PROCESS-ARGUMENT`: nazwa opcji i ścieżka **bezwzględna** (katalog roboczy to `swcls/...`) | błąd pliku zgłosić przed `kRunning` |
| opóźnienie 3000 ms (D-021) | dwa `PROCESS-ARGUMENT`: `--start-delay-ms`, `3000` | sprawdzić zakres wartości |
| zatrzymanie w 1000 ms (DEC-15, REQ-26) | `EXIT-TIMEOUT-VALUE` > 1.0, propozycja 2.0 (domyślnie jest 5 s) | wyjście z pętli po SIGTERM |
| szeregowanie (F0-14) | `SCHED_OTHER`, priorytet 12 | – |

Nie ustalono, czy plik scenariusza da się wdrożyć razem z software clusterem [NIEPEWNE]. W kontenerze repo jest widoczne pod `/workspaces/fcw`, więc na Machine1 wystarczy ścieżka do tego katalogu.

### Wynik próby kontraktu

- ara-gen przyjmuje oba pliki bez ostrzeżeń, a wygenerowane nagłówki kompilują się w C++14 z `-Wall -Wextra -Wpedantic -Werror`. Cele `*_strict` włączają je zwykłym `-I`, bo przy `SYSTEM` ostrzeżenia byłyby ukryte.
- ObjectList z 0, 1, 32 i 33 obiektami: doszło 64 z 64 list w każdym przebiegu, wszystkie pola takie same, `double` bit w bit, także NaN (4 rodzaje) i ±∞.
- **33 obiekty przechodzą bez błędu.** Limitu 32 musi pilnować aplikacja (REQ-12).
- DriverWarning: 4 poziomy i `source_timestamp_ns` zgodne w notyfikacji i w `Get()`. Odbiorca, który zasubskrybował 5 s po ostatnim `Update()`, dostał wartość bieżącą po ok. 21 ms (z odpytywaniem co 20 ms).
- F1-09: próba powtórzona na `model/` v0.2 (zmieniony tylko opis `distance_m` i komentarz), z odbiorcą na `StartFindService`: 3 z 3 przebiegów PASS, rc=0 (`F1-09_contract_run_{1,2,3}.log`).
- Rozmiar danych: 0 obiektów 12 B, 1 obiekt 33 B, 32 obiekty 684 B, 33 obiekty 705 B, DriverWarning 9 B. Nagłówek SOME/IP dodaje 16 B, czyli 700 B dla 32 obiektów.

**Nie sprawdzono:** sieci między maszynami (lokalnie dane idą przez gniazdo uniksowe, sekcja j); egzekwowania IAM; kolejności startu w samej próbie kontraktu (tu oba procesy startują razem; kolejność sprawdza F1-09, wyżej); zabicia procesu po `EXIT-TIMEOUT-VALUE` poza przypadkiem zakleszczenia; wartości enum spoza 0–3; pracy pod obciążeniem.

### Wspólne wdrożenie FCW (F2-01, D-024, 2026-12-16)

Wzorzec dla Developerów, tabela nazw, komendy i pliki: `config/README.md`, sekcja „FCW: radar_provider i fcw_consumer”. Tu są tylko ustalenia [ZAOBSERWOWANE] w F2-01.

```bash
scripts/fcw_run.sh --scenario data/scenarios/X.csv [--state Running|ProviderOnly|ConsumerOnly] [--stubs] [--duration S]
scripts/fcw_stop.sh       # FcwGroup.Off, kod wyjścia 0 i czas od SIGTERM z logu EMD, stop platformy
scripts/fcw_deploy.sh fcw [--apps-dir apps/f1_contract_probe/fcw_stubs]   # sam build i wdrożenie
```

- **Jeden projekt SDK, dwa exe.** Pakiety ara są szukane raz. Funkcja `fcw_capi_add_executable()` (`config/fcw/cmake/FcwCapiApp.cmake`) ustawia w swoim zakresie `ARA_GEN_EXECUTABLE`, `ARA_GEN_EXECUTABLE_FQN` i `ARA_GEN_ARXMLS`, potem woła makro `aragen_helper_add_build_helper_library()` i `aragen_helper_register_target()`. Osobny `project()` na każde exe nie jest potrzebny. `ARA_GEN_SDK_NAME` ustawia `_aragen_helper_init` przy `find_package(ara-gen)` (`ara-gen-helper-base.cmake:105-135`).
- **build.sh nie przyjmuje `-D`.** Wybór katalogu aplikacji idzie przez zmienną środowiskową `FCW_APPS_DIR` (atrapy). `fcw_deploy.sh` zapamiętuje go w `.build/fcw_apps_dir.txt` i przy zmianie buduje od zera.
- **Sysroot nie jest `-isystem`.** Toolchain dopisuje `-I${SYSROOT}/usr/include` do `CMAKE_CXX_FLAGS` przed wykryciem kompilatora, więc CMake 3.16 uznaje ten katalog za systemowy (`CMAKE_CXX_IMPLICIT_INCLUDE_DIRECTORIES` w `.build/CMakeFiles/3.16.3/CMakeCXXCompiler.cmake:85`) i pomija go w `target_include_directories(SYSTEM)`. W `flags.make` zostaje samo `-I` z `CXX_FLAGS`. Kod ara-gen (`gen/<exe>/…`) jest poprawnie `-isystem`. Build atrap z `-Werror` przechodzi, ale ostrzeżenie z nagłówka w sysroot (asio, rapidjson, fastdds) zatrzymałoby build. Sprawa dla `cmake/FcwCapi.cmake` (Build & Quality).
- **Scenariusz.** Argument Providera w manifeście ma stałą ścieżkę `/tmp/fcw_run/scenario.csv`. `fcw_run.sh` kopiuje do niej wybrany plik z repo, więc zmiana scenariusza nie wymaga nowego wdrożenia. Katalog `/tmp/fcw_run` znika po przebiegu (F2-13a): `fcw_run.sh` usuwa go po błędzie i po `--duration`, a gdy platforma zostaje włączona, usuwa go `fcw_stop.sh`, bo Provider czyta plik przy każdym starcie. `fcw_pair_test.sh` usuwa go zawsze na końcu. To odpowiada na wcześniejsze [NIEPEWNE] z tabeli manifestów.
- **Stan procesów z logu EMD:** `scripts/lib/fcw_emd_log.py running|stopped LOG PROC…`. Linie `ara_loader.log` bywają sklejone, dlatego szuka w całym tekście.
- **Atrapy** (`apps/f1_contract_probe/fcw_stubs/`, te same nazwy i InstanceSpecifier): `Running`, `ProviderOnly` i `ConsumerOnly` dają kRunning właściwych procesów. Consumer znajduje ObjectList przez `StartFindService` i odbiera 53 z 53 list. Pierwsza lista przychodzi 3,0 s po starcie (opóźnienie z argumentu). Po `FcwGroup.Off` oba procesy kończą się kodem 0 w 69–101 ms. Platforma uruchomiona przez `fcw_run.sh` z hosta działa dalej po wyjściu z `devcontainer exec`. Logi: `~/OpenBot/Shared/fcw_logs/f2/`.
- **Logi aplikacji** z `CreateLogger("RADP"|"FCWC", …)` trafiają do `ara_loader.log` jako `RADP RADP Info [ … ]` i `FCWC FCWC Info [ … ]`. `GetNewSamples` na pustej kolejce daje wpis CAPI `#COM Warn … no new samples` przy każdym odpytaniu (atrapa: odpytywanie co 20 ms, ok. 4 wpisy na jedną listę), co powiększa log.
- **Jeden projekt na Machine1.** `f1_contract_run.sh` wdraża sondę w miejsce `Fcw`. Potem `fcw_run.sh --no-deploy` kończy się błędem „para FCW nie jest wdrożona”.

### Prawdziwa para: start, restart, SIGKILL, SIGTERM (F2-13, 2026-12-16)

Przebiegi sterowane stanami FcwGroup z oceną ze skryptu. Przydadzą się w testach F3. Logi: `~/OpenBot/Shared/fcw_logs/f2/f2-13/`.

```bash
flock build/container.lock scripts/fcw_pair_test.sh --case provider-first|consumer-first|restart|kill|term|term-direct \
    [--scenario data/scenarios/X.csv] [--repeat N] [--gaps 1,3,5] [--stop-frame F] [--term-start-ms D] [--term-step-ms K] [--no-deploy]
python3 -I scripts/lib/fcw_pair_eval.py PRZYPADEK RUN_DIR --expected data/scenarios/X.expected.csv   # sama ocena logu
scripts/fcw_pair_eval_check.sh RUN_DIR_restart data/scenarios/X.expected.csv [OUT]   # zepsute kopie logu muszą dać FAIL
```

- **Pierwsza przyjęta lista.** Consumer nie loguje każdej listy. Pierwsza przyjęta ramka to ostatni wpis `RADP … Cykl, ramka: N` przed `FCWC … Koniec degradacji`. Ramka N odpowiada wierszowi N-1 w `*.expected.csv`. Wpis RADP powstaje po `Send`, więc kolejność jest pewna.
- **Consumer bez Providera** nie pisze nic o poziomie. Startuje z `kUnavailable` (pole `level_` w `consumer_app.cc`), a pierwszy wpis to `Koniec degradacji` przy pierwszej liście. Ocena sprawdza, że przed pierwszą ramką nie ma zmiany poziomu.
- **Provider pierwszy:** ramki wysłane przed znalezieniem usługi przepadają, bo nie ma kolejki dla późnego subskrybenta. Przy Running po 4,1 s: przepadło 24, po 5,6 s: 54. Pierwszy poziom zgadza się z wierszem pierwszej przyjętej ramki. Krótki scenariusz (np. `multi_object.csv`, 4 ramki po 3 s opóźnienia) przy Running po 4 s kończy się, zanim Consumer znajdzie usługę. Ocena uznaje wtedy za poprawne „brak list i brak zmian poziomu” (F2-13a).
- **Restart Providera** (ConsumerOnly → Running, ten sam pid Consumera): kRunning → pierwsza lista 3001–3002 ms (opóźnienie 3 s z argumentu), degradacja 151 ms po ostatniej ramce, powrót przy pierwszej liście, bez nowego szukania usługi. Przy każdym zatrzymaniu Providera są 2 wpisy `FCWC #COM Warn subscribe bind event nack`. Po każdym ponownym starcie Provider ma 1 wpis `RADP #NAI Warn nsi_service_unsubscribe … errno 2 … did not subscribe`. Oba są nieszkodliwe [ZAOBSERWOWANE].
- **SIGSEGV Consumera przy zatrzymaniu (błąd CAPI).** Gdy Consumer robi `Unsubscribe` przy wyjściu, a Provider w tej samej chwili kończy ofertę, wątek NAI dostaje spóźnione potwierdzenie subskrypcji. `nsi_service_subscribe_ack` (`isoft/nsomeip/src/nsomeip/core/nsi_service.c:2396`) czyta wtedy `u->expire` z niezainicjowanego wskaźnika `u`, bo lista subskrypcji jest pusta. Sprawdzenie `ent == &g->subs` jest dopiero w linii 2408. Skutek: `Terminated by signal { 11 }` przed wpisem `Stop fcw_consumer`. Wpis `FCWC #NAI Warn nsi_service_subscribe_ack:2409 … will be ignore` to ta sama ścieżka, w której zdarzyło się przeżyć. W F2-13a (16.12) wystąpiło w 6 z 23 wspólnych zatrzymań pary (5 z 12 w consumer-first, 1 z 2 w restart, 0 z 9 w provider-first). Zrzuty pamięci WSL są w `C:\Users\<użytkownik>\AppData\Local\Temp\wsl-crashes` (core ELF; bez gdb adres wyciąga się z notatek PRSTATUS i NT_FILE, potem `addr2line` na bibliotece z `sdk-native/ara-sysroot/ara/framework/1.0.0/lib`) [ZAOBSERWOWANE].
- **SIGKILL procesu w Running.** EMD wpisuje `Terminated by signal { 9 }`, potem `Error … terminated Unexpected because of { Unknown }` i `FunctionGroup … fell into Undefined state`. Do F2-13 SMD wpisywał w `ErrorRecovery` tylko `anyErrRecoveryState_: is invalid` i nikt nie wznawiał procesu. Od F2-16 robi to FcwSM (sekcja niżej). Restart przy starcie (`Restartup`) EMD robi tylko po przekroczeniu enter-timeout w stanie Starting (`function_group.cpp:716-765`).
- **Ponawianie startu.** Przy błędnym scenariuszu w F2-11 5 prób startu wykonał `fcw_set_state` w `fcw_run_common.sh` (5 prób co 2 s), nie EMD. Teraz `fcw_set_state` nie ponawia, gdy odpowiedź zawiera „During transition to the requested state an error occurred”.
- **SIGTERM tuż po znalezieniu usługi.** Przez przejścia stanu (`term`, metoda F1-09) najkrótsze opóźnienie od wpisu `found` do `Terminate  Process` wynosi ok. 50–75 ms. Składa się na nie powrót `run.sh -c` (ok. 30 ms po `found`) i start kolejnego `run.sh` z `sudo` (ok. 42 ms). Krótsze czasy daje `term-direct`: pomocnik roota wysyła `kill -TERM` D ms po wpisie `found`, który odczytuje `tail -f`. Czas zapisuje do `sigterm.txt` (`EPOCHREALTIME`, ten sam zegar co log). EMD widzi wtedy koniec nieoczekiwany i FcwGroup przechodzi w Undefined. Kolejne `ProviderOnly` działa normalnie. W obu seriach zamknięcie kończy się kodem 0 w 57–138 ms. Domyślne D: `term` 0, 2, …, 78 ms (40 cykli), `term-direct` 0, 5, …, 155 ms (32 cykle). Przy kroku 5 ms w `term` połowa zamknięć wypada poza okno 0–150 ms (F2-13a).
- **Wiele `run.sh -c` naraz** może być niebezpieczne: każde wywołanie usuwa i tworzy to samo gniazdo `…/ipc//shell_request_client` [NIEPEWNE, nie testowano]. Dlatego `term-direct` puszcza w tle tylko jedno `Running` i czeka na nie przed `ProviderOnly`.

### Wznawianie FcwGroup po awarii procesu: FcwSM (F2-16, M-060, 2026-12-16)

Maszyna stanów `FcwSM` (`config/fcw/model/machine1/fcw_state_machine.arxml`) ma stany Initial, Recover i Final. Każdy błąd wykonania z FcwGroup (`RequestError` ANY) przełącza ją do Recover. Logi prób: `~/OpenBot/Shared/fcw_logs/f2/f2-16/` (`b-<punkt>-v5b-*` to wdrożony wariant).

- **Lista Recover po wdrożeniu:** `Sleep 1 s`, `SetFunctionGroupState FcwGroup Running`, `StartStateMachine FcwSM Initial`, `Sync`. ARXML opisuje tylko Running i Sync. ara-gen przepisuje z ARXML wyłącznie `type` i dane SetFunctionGroupState (`isoft/ara-gen/generator/parser/state_builder.py`), a Sleep z ARXML dostaje 0 s (`DEFAULT_SLEEP_TIME_S`, `sm/src/utils/include/ara/sm/define.h:64`). Dlatego `scripts/fcw_deploy.sh` po `config.sh` wywołuje `scripts/lib/fcw_sm_patch.py … --sleep 1 --early-start`, który zmienia wdrożony `etc/state_manager/state_machine.json`. Skrypt jest powtarzalny i kończy wdrożenie błędem, gdy nie znajdzie listy Recover.
- **Dlaczego powrót do Initial przed Sync.** SMD odrzuca `ErrorRecovery`, gdy poprzednie przetwarzanie skończyło się błędem, a `executionError` jest ten sam (`state_machine.cpp:1080`, Warn `the coming executionError is the same as lasExecutionError_`). Nasze awarie mają zawsze `executionError 0` (brak EXECUTION-ERROR w manifeście). `lasExecutionError_` kasuje tylko zmiana stanu SM na żądanie (`RequestState`), nie `StartStateMachine` ani `run.sh -c`. W kolejności z zadania (StartStateMachine po Sync) nieudane wznowienie zostawiało FcwSM w Recover z błędem. Każda następna awaria była odrzucana aż do restartu platformy: druga awaria w ciągu ok. 17 ms wznawiania (c: 1 z 3 prób, d2), proces kończący się przed kRunning (e2). `run.sh -c FcwGroup.Running` przywracał procesy, ale nie wznawianie. Z `--early-start` SM wraca do Initial zaraz po wysłaniu Running, więc kolejny Undefined zawsze uruchamia nowe wznowienie [ZAOBSERWOWANE].
- **`_stopProcessing` z StartStateMachine** ustawia kontekst bieżącej listy na Failed (`processStatus_ is set to: Failed`). EMD i SMD nie wpisują przy tym błędu, a `ErrorRecovery` w Initial/Success działa dalej. Pozycje listy po StartStateMachine (tu Sync) już się nie wykonują, dlatego Sleep musi stać przed Running.
- **Czasy (wdrożony wariant):** SIGKILL → nowy start 1003–1008 ms, → kRunning 1018–1027 ms. Pierwsza lista po kRunning: po restarcie Providera 3001–3003 ms (scenariusz od ramki 1, opóźnienie 3 s), po restarcie Consumera 57–98 ms. Partner zostaje z tym samym pid. Gdy oba procesy padną, startują oba. Bez Sleep: kRunning po 16–22 ms.
- **Ponawianie bez limitu.** Proces zabijany zaraz po każdym starcie jest wznawiany co ok. 1,15–1,2 s (bez Sleep co 144–196 ms, 89 prób w 15 s). Proces kończący się przed kRunning (zły scenariusz, kod 1) jest wznawiany co ok. 1,07 s, aż do `FcwGroup.Off`. Potem `Running` z poprawnym plikiem przywraca pracę i wznawianie. SMD nie ma licznika prób.
- **Off w oknie Sleep.** `run.sh -c FcwGroup.Off` wysłane w ciągu 1 s po awarii zostaje nadpisane przez Running z listy Recover: oba procesy startują ponownie (`b-o-*`). Drugie Off działa. Off poza tym oknem i zwykłe zatrzymanie nie wywołują wznowienia, procesy kończą się kodem 0.
- **ProviderOnly i ConsumerOnly.** Awaria procesu w tych stanach kończy się stanem Running (startuje też drugi proces), bo lista Recover zna tylko Running. Przyjęte ograniczenie: STARTUP-CONFIG nie jest dzielony na stany.
- **Powtórzone żądanie stanu.** Odkąd FcwGroup ma własną maszynę stanów, `run.sh -c FcwGroup.X`, gdy grupa już jest w X, kończy się `SetFgState failed … already in requested state` (kod EM `kAlreadyInState`). Wcześniej domyślna `FcwGroupSM` zwracała sukces. `fcw_set_state` traktuje tę odpowiedź jako sukces.
- **Inne grupy.** Awaria w FcwGroup nie zmienia MachineFG ani innych procesów platformy (jedyna zmiana MachineFG to Startup przy starcie). W Undefined wpada tylko FcwGroup.
- **Skrypt prób:** w `kill` FcwSM sam wznawia Providera (ocena wymaga nowego startu bez żądania ze skryptu). W `term-direct` FcwSM uruchamia nowego Consumera po każdym SIGTERM spoza EMD. Skrypt czeka na niego do 3 s i dopiero potem żąda ProviderOnly, żeby późne Running z listy Recover nie nadpisało ProviderOnly.

### Log w pamięci i odbiorca testowy (F3-04, D-042, 2026-12-16)

Komendy i pliki: `config/README.md`, sekcje „Log w pamięci” i „Odbiorca testowy na Machine1”. Logi prób: `~/OpenBot/Shared/fcw_logs/f3/f3-04/`.

- **Konsola zamiast `.dlt`.** Przed wyłączeniem trybu FILE log konsoli i pliki `/var/redirected/RADP.dlt`, `FCWC.dlt` miały te same wpisy RADP i FCWC (różnica liczby 0, ta sama kolejność w kontekście) [ZAOBSERWOWANE].
- **`/dev/shm` w kontenerze ma 64 MB.** Log pary ok. 3,3 MB/min, CSV sondy z 32 obiektami ok. 3,0 MB/min. Wpisy Debug sondy (`#COM`, `#NAI`, ok. 19 tys./min) dokładały ok. 3,4 MB/min, dlatego `FCWT`/`FCWU` mają poziom Info. Log w pamięci zamiast na dysku: przy 60 s z sondą największe opóźnienie odbioru względem znacznika ramki 2,9–3,3 ms zamiast 4,3 ms [ZAOBSERWOWANE, po 1 przebiegu na dysku].
- **Schemat ara-gen dla `COM-FIND-SERVICE-GRANT`:** najpierw `DESIGN-REF`, potem `SERVICE-INSTANCE-REF` (`AUTOSAR_00049.xsd`); odwrotna kolejność daje błąd „DESIGN-REF not expected”. `COM-EVENT-GRANT`/`COM-FIELD-GRANT`: `REMOTE-SUBJECT-REFS`, `SERVICE-INSTANCE-REF`, potem `DESIGN-REF`, `SERVICE-DEPLOYMENT-REF`. config.sh nie generuje z nich nic (jest tylko `iam_raw.json` z `LocalComAccessControlEnabled: false`), więc IAM na Machine1 nadal nie działa [ZAOBSERWOWANE].
- **Grupa bez własnej SM.** `FcwTestGroup` używa domyślnej `FcwTestGroupSM`: `run.sh -c FcwTestGroup.Capture|Off` działa, a awaria sondy daje „fell into Undefined state” i `anyErrRecoveryState_ is invalid` bez wznowienia. Pid pary i FcwSM bez zmian (REQ-28) [ZAOBSERWOWANE].
- **Czas sygnału.** `fcw_probe_run.sh` wysyła sygnał z `python3 -I` uruchomionego przez sudo, a czas `time.time_ns()` bierze tuż przed `os.kill`. `date` przed `sudo kill` dodawałby czas startu sudo (ok. 40 ms, F2-13).
- **Ocena `restart` z `evaluate.py`** liczy planowe zatrzymanie po oknie obserwacji jako nieplanowany koniec; przy przebiegu z `fcw_probe_run.sh` trzeba przyciąć `events.csv` do `observe` z `operator.csv`. `eof --clock-map` wychodzi INCONCLUSIVE, bo wpis „Koniec scenariusza” ma tę samą milisekundę co ostatnia ramka (rozdzielczość logu 1 ms).

### Przebiegi planu Testera: serie, żądania, błędny plik (F3-07, 2026-12-16)

Komendy: `config/README.md`, tabela „Przebiegi z planu Testera”. Logi prób: `~/OpenBot/Shared/fcw_logs/f3/f3-07/`.

- **Wznowienie po awarii.** kRunning nowego procesu 1070–1250 ms po sygnale (KILL, SEGV, ABRT, TERM, oba procesy, także w ProviderOnly i ConsumerOnly). W serii 5 awarii czas się nie wydłuża [ZAOBSERWOWANE, 21 przebiegów].
- **Żądanie w pierwszej sekundzie po awarii** (Off, ProviderOnly, ConsumerOnly) zostaje nadpisane przez `Running` z listy Recover FcwSM. Ponowienie po kRunning nowego procesu działa. Żądanie 3 s po awarii działa od razu [ZAOBSERWOWANE].
- **Błędny plik / brak pliku.** Provider żyje ok. 70–90 ms na próbę (start, Error po ok. 13 ms, kod 1), następna próba ok. 1002–1006 ms po końcu poprzedniej (Sleep 1 s w Recover). Off, które dojdzie do SMD w czasie Sleep, jest przyjęte, a potem kasowane przez `Running` z Recover (`cancel the transition to Off`, TransitionError 5); `run.sh -c` zwraca „Can't SetState From EM successfully”. Off, które dojdzie w czasie życia próby, działa: Provider kończy się kodem 1, Consumer 0, grupa Off, dalszych prób brak. Klient `run.sh -c` potrzebuje ok. 46 ms do SMD, dlatego ponowienie idzie 1000 ms + 8 ms po końcu ostatniej próby [ZAOBSERWOWANE, 2 przebiegi; zależność od obciążenia NIEPEWNE].
- **Żądania bez ukrytych ponowień.** `fcw_set_state` ponawia do 5 razy, więc w `fcw_probe_run.sh` żądania operatora idą pojedynczym `run.sh -c`, każde z wpisem w `operator.csv`. Zgodność sprawdza `scripts/lib/fcw_operator_check.py` (stan grupy z logu EMD po żądaniu).
- **Odbiorca testowy (F3-07 → F3-09).** W F3-07 odbiorca bez usługi Providera kończył się przy zamykaniu SIGABRT (`nsomeip_runtime.cpp:106 … Assertion 'g_NSomeipRuntime != nullptr' failed`), a późny odbiorca kodem 1 („ambiguous service discovery”). Tester poprawił `receiver.cc` w F3-09: CAPI przy starcie `StartFindService` porównuje wersję, nie ID usługi, więc zwraca dwa uchwyty tej samej instancji, które odbiorca teraz przyjmuje; wyszukiwanie nieoferowanej usługi jest zatrzymywane osobno dla każdej usługi. Od F3-10 skrypt nie ma wyjątku: sygnał albo kod różny od 0 u sondy to kod 1 przebiegu.

### Podgląd na żywo (F3-13, D-046, 2026-12-16)

- `scripts/fcw_live.sh --scenario data/scenarios/ccrs.csv` (opis: `config/README.md`, „Podgląd na żywo”). Źródło: `capture.csv` odbiorcy, aplikacje bez zmian. Skrypt sam bierze `build/container.lock` na cały przebieg, więc nie wołaj go przez `flock`.
- **Odbiorca zapisuje dane porcjami.** `receiver.cc` robi `flush` tylko przy znacznikach (`Marker`, koniec), więc wiersze `warning`/`object` przychodzą co ok. 5–9 s (bufor `std::ofstream`). Podgląd (`LiveClock` w `scripts/lib/fcw_live_view.py`) odtwarza je w tempie `receive_ns` z opóźnieniem równym rozrzutowi porcji i trzyma ostatni poziom między porcjami [ZAOBSERWOWANE F3-13, opóźnienie 9,5 s]. Podgląd w czasie rzeczywistym wymagałby `flush` po każdym wierszu w odbiorcy (`tests/`, poza Integratorem).
- **Zatrzymanie na żądanie.** `fcw_probe_run.sh --stop-file build/fcw_live/stop` kończy obserwację, gdy plik powstanie (ścieżka względem repo, widoczna z hosta i kontenera; `build/` jest w `.gitignore`). Nie kładź pliku stopu w `config/fcw/.run/`: przebieg czyści ten katalog na starcie.
- **Strumień z kontenera.** [NIEPEWNE, nie sprawdzano] `devcontainer exec` może nie zabić procesu w kontenerze po zamknięciu klienta, dlatego `tail -F` w kontenerze działa w pętli, która kończy go po pliku stopu (`scripts/lib/fcw_live_common.sh`).
- **Test SIGINT z nieinteraktywnej powłoki.** Proces w tle dziedziczy ignorowanie SIGINT, a bash nie ustawi `trap` na sygnał ignorowany od startu. W teście Ctrl+C przywróć SIG_DFL przed `script -c` i wyślij SIGINT do grupy procesów. Podgląd sam ustawia obsługę SIGINT.
- **Zawieszony odbiorca [ZAOBSERWOWANE raz w F3-13].** W jednym z 7 przebiegów odbiorca po `kRunning` zapisał tylko `capture_start`, bez `warning_subscribe`, i nie zakończył się po SIGTERM (`Exit Timeout`, SIGKILL; przebieg kod 1). Usługa 3102 była dostępna przed 3101 (w udanych odwrotnie). Przyczyna niepotwierdzona [NIEPEWNE: wyścig w obsłudze dostępności usług, podobny do `StopFindService`]. Log: `fcw_logs/f3/f3-13/proby/20261216T150940Z-Running-live-odbiorca-zawieszony/`.
