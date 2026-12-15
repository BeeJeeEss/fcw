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

## f) Otwarte punkty [NIEPEWNE] (do zamknięcia przy pierwszym uruchomieniu)

1. Nazwy wygenerowanych nagłówków i klas (`fcw/f0/f0counterservice_{skeleton,proxy}.h`, `fcw::f0::{skeleton,proxy}::F0CounterService{Skeleton,Proxy}`) – z wzorca helloworld-cm.
2. Czy skeleton bez metod da się utworzyć bez klasy pochodnej (`CounterSkeleton::Create`).
3. Czy `-isystem` dla `gen/` wygrywa z `-I` z helper library; czy kod ara-gen przechodzi `-Werror`.
4. Czy configMachine scala `GRANT-REFS` z naszego pliku z platformowymi (IAM na Machine1 i tak wyłączone).
5. Pominięta zmienna środowiskowa `proxy=...` ze STARTUP-CONFIG sampla – znaczenie nieznane.
6. Konflikty ID 3001 / port UDP 5101 z innymi usługami platformy.
7. `FindService(InstanceSpecifier)` na tej samej maszynie (lokalnie przez SOME/IP).
8. Gdzie lądują logi aplikacji (konsola `ara_loader` czy `/var/redirected/`).
9. Kod wyjścia `run.sh -c` przy sukcesie i gotowość `shell_request_client` tuż po starcie emd.
10. `sudo` bez hasła dla `vscode` w kontenerze.
11. Czy lista `ARA_GEN_ARXMLS` bez `machine2` wystarcza ara-gen.
12. Długość APPLICATION-ID (`F0PR`, `F0CO` – 4 znaki jak w samplu).
13. Czy configMachine przyjmuje dwa exe w jednym software clusterze.
14. Domyślny `exitTimeout` dla naszych procesów (SIGKILL po SIGTERM).
15. Czy `config.sh` dla F0 usuwa z sysroot konfigurację helloworld-cm (patrz e).
