# F0 – plan integracji (stan po F0-05: przygotowane, nieuruchomione)

Źródła: ścieżki względem `~/merit/capi`, chyba że podano inaczej. Oznaczenia jak w `SKILL.md`: [NIEPEWNE], [NIESPRAWDZONE – do weryfikacji po buildzie], [ZAOBSERWOWANE].
Szczegóły plików i komend: `SKILL.md`, sekcja h.

## Decyzje, które ustalają plan

| ID | Treść | Skutek dla F0 |
|----|-------|---------------|
| D-005 | C++14 (domyślny toolchain CAPI, g++ 9.4.0) | `CXX_STANDARD 14`, bez `BUILD_WITH_CXX17` |
| D-006 | Para smoke w `apps/f0_smoke/`, w całości Integrator | model ARXML, kod i CMake F0 w jednym katalogu; `model/` i docelowe aplikacje zostają czyste |
| D-007 | Recreate kontenera z mountem FCW dopiero po sygnale ludzi; SDK reinstaluje `scripts/capi_up.sh` | `capi_up.sh --recreate --install-sdk` jako pierwszy krok po sygnale |
| D-008 | Bramka F0: klient helloworld-cm startuje na Machine1 + wymiana eventu w parze f0 | dwa dowody, sekwencje niżej |
| D-015 | Do ludzi tylko przez Orkiestratora | raporty i pytania Integratora idą do Orkiestratora |

## a) Mount FCW w kontenerze

`scripts/capi_up.sh` = `devcontainer up --workspace-folder ~/merit/capi --mount "type=bind,source=<repo FCW>,target=/workspaces/fcw"` (+ `--remove-existing-container` przy `--recreate`), potem sprawdzenie `test -d /workspaces/fcw/apps/f0_smoke` w kontenerze. Każde kolejne `up` musi iść przez ten skrypt, żeby mount nie zniknął przy następnym recreate. Recreate kasuje `$HOME` kontenera (SDK, `ARA_SYSROOT`, `~/.isoft`); `--install-sdk` instaluje SDK z `build/sdk/SDK-*.run` (`README.rst:101`). Build CAPI w `build/` przetrwa (bind mount).

## b) Model i kod (gotowe)

- Jeden katalog modelu `apps/f0_smoke/model/` z podziałem jak w samplu (`library_common/`, `app/`, `library_for_machine1_integration/`). **Bez katalogu pośredniego (staging):** `config.sh` bierze `<-a>/model` (`isoft/sdk-utils/src/template/ara-config.sh:125-133`), a `-a` wskazuje wprost `apps/f0_smoke`.
- Model: interfejs `F0CounterService` (event `counter`, uint32), SOME/IP ID 3001 / event 0x0001 / eventgroup 1, instancja 1, port UDP 5101, FG `F0Group` (Off/Running), jeden software cluster `F0Smoke`, granty IAM, logi DLT.
- Kontrole statyczne na hoście [ZAOBSERWOWANE 2026-12-15]: 11 plików ARXML poprawnych składniowo (python `xml.dom.minidom`, bo na hoście brak `xmllint`); 75 referencji `*-REF`/`*-TREF`, 0 nierozwiązanych względem naszego modelu + `isoft/arxmls/models/{common,development_machines/system,development_machines/machine1/common}`; brak zdublowanych elementów poza `Machine1` / `IamModuleInstantiation` (celowe dopięcie, ten sam wzorzec co platformowe `grant.arxml`).
- Kod: `f0_provider` oferuje usługę i co 1 s wysyła `counter`; `f0_consumer` zgłasza kRunning, szuka usługi `FindService` w pętli (przerywalnej SIGTERM), subskrybuje i loguje próbki. Oba: `ara::core::Initialize/Deinitialize`, `ara::log`, `ara::exec::ExecutionClient::ReportExecutionState(kRunning)`, koniec z kodem 0 po SIGTERM. Brak `-fno-exceptions` (nagłówki CAPI używają wyjątków wewnętrznie). clang-format i cpplint (venv D-010): czysto.

## c) Build i konfiguracja

- `scripts/f0_build.sh` → `${SDK_INST_DIR}/ara-sysroot/build.sh -i /workspaces/fcw/apps/f0_smoke` (cmake z toolchainem SDK, `make`, `make install`). `make install` jest konieczne: kładzie exe do `~/.isoft/tmp/ara_binout/<FQN>/<SDK>/` (dla `config.sh`) i model do `share/samples/f0_smoke/model` (warunek `ara-config.sh:103-107`). Skrypt sprawdza pliki wyjściowe (nowsze niż start builda) i log, bo `build.sh` nie zgłasza błędów kodem wyjścia.
- `scripts/f0_config.sh` → `config.sh -m Machine1 -s ${ARA_SYSROOT} -a /workspaces/fcw/apps/f0_smoke -p <IP>`; sukces = komunikat `Machine configuration updated successfully` w logu.

## d) Uruchomienie i kryterium

`scripts/f0_run.sh`: `sudo run.sh -R` w tle → czeka na `emd` → `sudo run.sh -c F0Group.Running` (do 5 prób) → 15 s obserwacji → zbiera logi z konsoli `ara_loader` i `/var/redirected/` → **PASS, gdy consumer odebrał ≥ 5 różnych wartości `counter`** → `scripts/f0_stop.sh` (`-c F0Group.Off`, `run.sh -s`, czekanie na koniec `emd`).

## e) Sekwencja po sygnale ludzi (host, katalog repo FCW)

```bash
scripts/capi_up.sh --recreate --install-sdk
scripts/f0_build.sh            # przy ostrzeżeniach z gen/: --no-werror
scripts/f0_config.sh
scripts/f0_run.sh              # kod 0 = PASS
scripts/f0_stop.sh             # tylko gdy run przerwany lub --keep-running
```

Druga część bramki D-008 (klient helloworld-cm na Machine1), ręcznie w kontenerze; skryptu jeszcze nie ma:

```bash
${SDK_INST_DIR}/ara-sysroot/build.sh -i ${CAPI_SRC_DIR}/samples/helloworld-cm
${SDK_INST_DIR}/ara-sysroot/config.sh -m Machine1 -s ${ARA_SYSROOT} -a ${CAPI_SRC_DIR}/samples/helloworld-cm -p <IP>
sudo ${ARA_SYSROOT}/run.sh -R &   # potem: sudo ${ARA_SYSROOT}/run.sh -c HelloWorldGroup.Driving
```

Uwaga: `build.sh -i` sampla zapisuje `samples/helloworld-cm/.build/` w drzewie CAPI (tak zrobili już ludzie przy ręcznym buildzie). Każde `config.sh` przebudowuje sysroot dla jednej aplikacji z `<-a>/model`, więc F0 i helloworld-cm sprawdzamy po kolei, nie razem [NIEPEWNE].

## f) Punkty [NIEPEWNE] – stan po F0-07 (2026-12-15)

Rozwiązane [ZAOBSERWOWANE]:

1. Nagłówki/klasy zgodne z wzorcem: `fcw/f0/f0counterservice_{skeleton,proxy}.h`, `fcw::f0::{skeleton,proxy}::F0CounterService{Skeleton,Proxy}`.
2. Skeleton bez metod tworzy się bez klasy pochodnej (`Create` działa, provider wysyła).
3. W `flags.make` gen/ jest tylko jako `-isystem`; build z `-Werror` przechodzi, 0 ostrzeżeń.
4. configMachine przyjął nasz `f0_iam_grants.arxml` bez błędu (IAM na Machine1 wyłączone, scalenia nie weryfikowano w JSON).
6. Brak konfliktu ID 3001 / UDP 5101 (usługa odnaleziona, wymiana działa).
7. `FindService(InstanceSpecifier)` lokalnie na Machine1 działa (~1 s po starcie).
8. Logi: konsola `ara_loader` (tekst) + binarne `/var/redirected/<APPID>.dlt`.
9. `run.sh -c` rc=0 przy pierwszej próbie („SetFgState Succeed”).
10. `sudo -n` działa dla `vscode`.
11. `ARA_GEN_ARXMLS` bez `machine2` wystarcza.
12. APPLICATION-ID `F0PR`/`F0CO` widoczne w logu.
13. Dwa exe w jednym software clusterze `F0Smoke` przyjęte.
14. `DefaultExitTimeout: 5` s, potem SIGKILL (widoczne na `clientd`); procesy F0 kończą się same z kodem 0.
15. Tak: `config.sh` dla F0 usuwa `CMDemo_client` z sysroot (`cleanDir`).

Otwarte:

5. Zmienna `proxy=...` ze STARTUP-CONFIG sampla – znaczenie nieznane; F0 działa bez niej.
