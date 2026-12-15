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

---

## a) Build CAPI: build, pack, instalacja SDK

Wymagania hosta/kontenera: Ubuntu 20.04, Python 3.8 (`docs/building_and_running_CAPI.rst:38-39`), pakiety apt/pip (`docs/building_and_running_CAPI.rst:45-53`). Obraz devcontainera już je ma: `FROM mcr.microsoft.com/devcontainers/base:ubuntu20.04` (`.devcontainer/Dockerfile:29`), apt (`.devcontainer/Dockerfile:41-55`), pip z przypiętymi wersjami (`.devcontainer/Dockerfile:57-66`). Samo `docker run` obrazu nie wystarcza (`.devcontainer/README.rst:35`).

Kroki (w kontenerze; zmienne z sekcji b są już ustawione przez obraz) [NIESPRAWDZONE – do weryfikacji po buildzie]:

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
Zmienne procesu z manifestu: np. `proxy=192.168.1.2` w STARTUP-CONFIG klienta (`samples/helloworld-cm/model/library_for_machine1_integration/client_deployment.arxml:88-104`) [NIEPEWNE – znaczenie zmiennej nie wyjaśnione].

## c) Toolchain i standard C++

- Kompilator: `g++` / `gcc` z systemu (`build/toolchain/toolchain.cmake:87-88`), rozwiązany do `/usr/bin/g++`, **GNU 9.4.0** (`samples/helloworld-cm/.build/CMakeFiles/3.16.3/CMakeCXXCompiler.cmake:1,3-4`) [ZAOBSERWOWANE].
- CMake **3.16.3** (katalog `CMakeFiles/3.16.3` w buildzie sampla) [ZAOBSERWOWANE].
- Toolchain file: `${SDK_INST_DIR}/toolchain/toolchain.cmake` (`CMakeCache.txt:288`); dodaje `-I${SYSROOT}/usr/include`, `-L${SYSROOT}/usr/lib` (`build/toolchain/toolchain.cmake:91,93`), `CMAKE_PREFIX_PATH` = `${SYSROOT}/usr` i `${SYSROOT}/ara/framework/${SDK_VERSION}` (`:98-102`), `TOOLCHAIN_NAME native` (`:108`).
- **Standard: C++14 domyślnie**, C++17 tylko z opcją `-DBUILD_WITH_CXX17=ON`; `CMAKE_CXX_EXTENSIONS OFF`, C99 (`isoft/apcommon-cmake-modules/src/isoft-cmake-common.cmake:126-137`). Build sampla faktycznie ma `-std=c++14` (`samples/helloworld-cm/.build/client/src/CMakeFiles/clientd.dir/flags.make`) [ZAOBSERWOWANE].
- **Wniosek dla FCW:** standard projektu = **C++14**, chyba że Build&Quality zdecyduje o `BUILD_WITH_CXX17=ON` (wymaga sprawdzenia, czy biblioteki SDK budowane w C++14 są ABI-zgodne z kodem C++17 – [NIEPEWNE]).
- Flagi z sampla: `-Wall -Wextra -Wpedantic -Wshadow -Wold-style-cast -Wno-old-style-cast ...` (bez `-Werror`); definicje `-DR2011 -DHAS_ARA_COM -DHAS_NSOMEIP_BINDING ...` (`flags.make`). Nasze `-Werror` (FCW `AGENTS.md`) może łapać ostrzeżenia z nagłówków generowanych – nagłówki SDK są `-isystem`, ale `gen/<exe>/includes` są `-I` [NIEPEWNE: czy generowany kod przejdzie z `-Werror`].
- Komentarz w `isoft-cmake-common.cmake:126` mówi o wyłączonych wyjątkach (zgodne z FCW `AGENTS.md`).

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

## e) ara-gen

- Wejście: katalogi/pliki ARXML (wszystkie `*.arxml` rekursywnie z podanych katalogów; `isoft/ara-gen/cmake/ara-gen.cmake:137-150`). W samplu: `${ARA_ARXMLS_DIR}/common`, `model/library_common`, `model/app`, `model/library_for_machine1_integration`, `${ARA_ARXMLS_DIR}/development_machines/system`, `.../machine1/common` (`samples/helloworld-cm/client/CMakeLists.txt:39-59`). `ARA_ARXMLS_DIR` = zainstalowane `share/ara-arxmls` z `isoft/arxmls/models` (`isoft/arxmls/CMakeLists.txt:125,142-145`).
- Tryby `-g ALL|CODE|PROJECT|PROJECT_UPDATE`, `-e <exe FQN>`, `-p <process>`, `-m <machine>`, `--someip-libs`, `--list-files` itd. (`isoft/ara-gen/README.md:100-175`).
- Ręcznie (z dokumentacji) [NIESPRAWDZONE – do weryfikacji po buildzie]:
  - kod: `aragen -g CODE -e /ClientApp/exe/clientd -o ./output/gen ./isoft/arxmls ./samples/helloworld-cm` (`isoft/ara-gen/README.md:290`)
  - szkielet projektu CMake: `aragen -g PROJECT -e /ClientApp/exe/clientd -o ./output ./isoft/arxmls ./samples/helloworld-cm` (`isoft/ara-gen/README.md:284`)
  - manifesty procesu: `-p /ClientDeployment/client_process` (`:296`); maszyny: `-m /ISOFT/Development/Machine1` (`:302`).
  - Binarka w SDK: `${SDK_INST_DIR}/ara-sysroot/ara/framework/1.0.0/bin/aragen` (`CMakeCache.txt:18`) [ZAOBSERWOWANE]; w źródłach wrapper `isoft/ara-gen/aragen` (`isoft/ara-gen/README.md:57-58`).
  - Alternatywa: `${SDK_INST_DIR}/ara-sysroot/build.sh -g PROJECT_CONFIG_DIR` (projectGenerate + `generateCodeConfig.json`) (`isoft/sdk-utils/src/template/sdk-build.sh.template:83-92,109-117`) [NIEPEWNE – format configu nieczytany].
- Z CMake (tak robi sample):
  1. `aragen-helper.cmake` ustawia `ARA_GEN_EXECUTABLE_FQN` (np. `/ClientApp/exe/clientd`, `client/files/aragen-helper.cmake:29`), `find_package(ara-gen ara-core ara-exec-execution-client ara-com ara-com-nsomeip)` (`:65-70`), `USE_NSOMEIP2 ON` (`:60-61`).
  2. `aragen_helper_add_build_helper_library()` (`client/CMakeLists.txt:62`) → `add_aragen` z `-o <DEST> -g CODE -e <exe>` (`isoft/ara-gen/cmake/ara-gen.cmake:80-191`); `--list-files` w czasie configure, błąd = `FATAL_ERROR "aragen failed!"` (`:129-132`); ARXML są `CMAKE_CONFIGURE_DEPENDS`.
  3. Powstaje biblioteka OBJECT `<exe>-build-helper-library` z include `<DEST>/includes` i `<DEST>/net-bindings` (`isoft/ara-gen/cmake/ara-gen-helper-base.cmake:68-84,157-169`); `DEST = ${PROJECT_BINARY_DIR}/gen/<exe>`.
  4. `aragen_helper_register_target(<exe> TYPE EXE)` (`client/src/CMakeLists.txt:27-44`) instaluje exe do `${HOME}/.isoft/tmp/ara_binout/<FQN>/<SDK_NAME>/` (`ara-gen-helper-base.cmake:131-155`) – stamtąd bierze je `config.sh`.
- Gdzie lądują proxy/skeletony [ZAOBSERWOWANE w `samples/helloworld-cm/.build`]:
  - `client/gen/clientd/includes/hello/world/cm/servicehelloworld_proxy.h`, `servicehelloworld_common.h`, `includes/impl_type_*.h`
  - `client/gen/clientd/net-bindings/hello/world/cm/nsomeip/servicehelloworld_proxy_impl.h`, `net-bindings/client/runtime.cpp`
  - `server/gen/serverd/includes/hello/world/cm/servicehelloworld_skeleton.h` (+ `skeleton_impl.h` w net-bindings)
- Wyjścia manifestów (tryb deploy): `{process}_manifest.json`, `{process}_service_instance_manifest.json`, `{process}_nsomeip.json`, `{process}_log.json`, `{machine}_machine_manifest.json`, `{swcl}_function_groups.json` (`isoft/ara-gen/README.md:187-244`).
- Nie edytujemy wyjścia ara-gen ręcznie (FCW `AGENTS.md`).

## f) Uruchomienie helloworld-cm na Machine1

Sekwencja z dokumentacji [NIESPRAWDZONE – do weryfikacji po buildzie]:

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

**Uwaga – Machine1 vs demo dwóch maszyn:** na Machine1 sample wdraża **tylko klienta**; serwer jest na Machine2 (`library_for_machine2_integration/`), a pliki serwera dla Machine1 są wyłączone (`*.arxml.del`). Na jednej maszynie klient będzie czekał w `StartFindService` bez odpowiedzi [NIEPEWNE]. Uruchomienie pary klient+serwer na Machine1 wymaga kopii sampla poza CAPI (np. w FCW) z włączonymi plikami serwera – decyzja ludzi (źródeł CAPI nie zmieniamy).

Oczekiwane logi (teksty z kodu; prefiksy linii DLT/konsoli [NIEPEWNE]):
- serwer: `iSOFT for CAPI: ReportExecutionState kRunning` (`server/src/main.cpp:123`), `iSOFT for CAPI: EchoMethod call from client :<msg>` (`:86`).
- klient: `iSOFT for CAPI: Helloworld-cm-Client ReportExecutionState kRunning` (`client/src/main.cpp:91`), `... StartFindService CB called` (`:104`), `iSOFT for CAPI: Helloworld-cm-Client [n] call EchoMethod recv echo: From service iSOFT for CAPI:<msg>` (`:115-116`, `server/src/main.cpp:96`).
- README opisuje „logs of the two machines echoing” (`README.rst:141`); logi też w dlt-viewer 2.30.0 (`docs/building_and_running_CAPI.rst:166,183`) oraz w trybie FILE do `/var/redirected/` (`machine_extension.arxml:34-121`) [NIEPEWNE: czy w kontenerze plik powstaje].

## g) Typowe błędy

TODO – uzupełnić po pierwszym własnym buildzie i uruchomieniu (format: objaw → przyczyna → poprawka → źródło). Kandydaci z lektury, do potwierdzenia:
- `aragen failed!` w czasie `cmake` (`isoft/ara-gen/cmake/ara-gen.cmake:129-132`) – zła ścieżka ARXML lub zły FQN exe.
- `config.sh` przerywa, gdy brak `share/samples` (`ara-config.sh:103-107`) – najpierw `build.sh -i` jakiegoś sampla.
- Brak SDK po odtworzeniu kontenera (sekcja a).
- Klient wisi w FindService na Machine1 (sekcja f).
- Brak grantów IAM (`COM-OFFER-SERVICE-GRANT`, `COM-EVENT-GRANT`) przy serwerze na Machine1 [NIEPEWNE].
