# FCW: ostrzeganie przed kolizją na AUTOSAR Adaptive

FCW (Forward Collision Warning) śledzi pojazdy przed autem, liczy czas do zderzenia (TTC) i ostrzega, gdy jest go za mało. To projekt studencki: dwie aplikacje w C++14 na platformie CAPI (AUTOSAR Adaptive R20-11), które wymieniają dane przez `ara::com` i SOME/IP. Radar jest symulowany, a dane o obiektach pochodzą z plików CSV.

```mermaid
flowchart LR
    S[("scenariusz CSV")] --> P["Provider<br/>radar_provider"]
    P -- "ObjectList<br/>co 50 ms" --> C["Consumer<br/>fcw_consumer"]
    C -- "DriverWarning<br/>poziom ostrzeżenia" --> D["odbiorca<br/>ostrzeżenia"]
```

`DriverWarning` ma cztery poziomy: `kNone`, `kPreliminary`, `kCollision` i `kUnavailable` (brak wiarygodnych danych). Progi i reguły opisują [wymagania](docs/requirements.md), a budowę programu [architektura](docs/architecture.md).

**Stan:** wymagania REQ-01–REQ-28 są zaliczone, dowody zawiera [macierz weryfikacji](docs/test-traceability.md). Ograniczenia są [niżej](#znane-ograniczenia).

## Struktura repo

| Katalog | Zawartość |
|---|---|
| [`apps/`](apps/) | aplikacje `radar_provider` i `fcw_consumer`; `f0_smoke` i `f1_contract_probe` to wczesne próby platformy |
| [`libs/`](libs/) | `fcw_core` (logika FCW bez `ara::`), `scenario_reader` (czytnik CSV), `fcw_error_domain` (kody błędów) |
| [`model/`](model/README.md) | interfejsy usług w ARXML i [format scenariusza](model/scenario_format.md) |
| [`config/`](config/README.md) | wdrożenie na maszynę testową Machine1 |
| [`scripts/`](scripts/) | uruchamianie, zatrzymywanie i próby na Machine1 |
| [`data/scenarios/`](data/scenarios/README.md) | scenariusze z oczekiwanymi wynikami |
| [`tools/scenario_gen/`](tools/scenario_gen/) | generator i kontrola scenariuszy |
| [`tests/`](tests/) | testy jednostkowe i [próby na Machine1](tests/integration/README.md) |
| [`reports/`](reports/) | [build](reports/build.md), [analiza statyczna](reports/static-analysis.md), [audyt](reports/audit.md) |
| [`docs/`](docs/) | wymagania, architektura, [decyzje](docs/decisions.md), [materiały do nauki](docs/learning.md), [praca agentów AI](docs/ai/agents/README.md) |

## Wymagania wstępne

- **Do logiki i testów jednostkowych:** Linux z GCC oraz CMake, Ninja, clang-tidy i cpplint w środowisku Pythona (venv). Wersje i sposób instalacji są na górze [`cmake/quality-tools-requirements.txt`](cmake/quality-tools-requirements.txt), szczegóły w [`reports/build.md`](reports/build.md).
- **Do uruchomienia aplikacji i do `ci`:** CAPI (nie ma go w tym repo), zbudowane według jego własnej instrukcji, oraz Docker i `devcontainer`. Skrypty szukają CAPI w `~/merit/capi`; inne miejsce podaje zmienna `CAPI_ROOT_HOST`.

Wszystkie komendy niżej uruchamiaj w głównym katalogu repo. Ścieżka venv jest z komputera zespołu, wstaw swoją:

```bash
export PATH=~/OpenBot/Shared/fcw_tools/venv/bin:$PATH
```

## Build

**Bez CAPI** powstają biblioteki i testy jednostkowe, razem z ich uruchomieniem:

```bash
cmake --workflow --preset debug
```

**Z CAPI** aplikacje budują się w kontenerze. Pierwsza komenda uruchamia kontener z podpiętym repo, druga buduje aplikacje i wdraża je na Machine1:

```bash
scripts/capi_up.sh
scripts/fcw_deploy.sh fcw
```

Gdy w kontenerze nie ma jeszcze SDK, zobacz `scripts/capi_up.sh --help` (opcja `--install-sdk`).

## Uruchomienie

```bash
scripts/fcw_run.sh --scenario data/scenarios/ccrs.csv   # build, wdrożenie, start obu aplikacji
scripts/fcw_stop.sh                                     # zatrzymanie i kontrola kodów wyjścia
```

`ccrs` to dojazd do stojącego pojazdu. Po starcie platforma działa, dopóki nie uruchomisz `fcw_stop.sh`. Wersja, która sama kończy po 20 s:

```bash
scripts/fcw_run.sh --scenario data/scenarios/ccrs.csv --duration 20
```

Plik scenariusza musi leżeć w repo, bo tylko repo widać w kontenerze. Pozostałe opcje: [`config/README.md`](config/README.md) albo `--help` przy każdym skrypcie.

### Co widać

Aplikacje działają w terminalu i nie mają okna. Wynik ich pracy to usługa `DriverWarning` i logi `ara::log`. Wpisy Providera mają znacznik `RADP`, a Consumera `FCWC`:

```text
2026/12/16 13:36:55.703 0 RADP RADP Info [ Start radar_provider, scenariusz: /tmp/fcw_run/scenario.csv ]
2026/12/16 13:36:55.705 0 FCWC FCWC Info [ Start fcw_consumer ]
2026/12/16 13:36:55.730 2 RADP RADP Info [ Start odtwarzania, opoznienie ms: 3000 ]
2026/12/16 13:36:55.809 4 FCWC FCWC Info [ Znaleziono usluge ObjectList, subskrypcja aktywna ]
2026/12/16 13:36:58.732 65 FCWC FCWC Warn [ Koniec degradacji ]
2026/12/16 13:36:58.732 66 FCWC FCWC Info [ Zmiana poziomu ostrzezenia: kUnavailable -> kCollision TTC [s]: 2.500000 id: 1 ]
2026/12/16 13:38:01.680 239 RADP RADP Info [ Koniec scenariusza, ramek: 1260 ]
2026/12/16 13:38:01.832 47 FCWC FCWC Warn [ Wejscie w degradacje, brak poprawnej ObjectList od ms: 150 ]
2026/12/16 13:38:01.832 48 FCWC FCWC Info [ Zmiana poziomu ostrzezenia: kCollision -> kUnavailable bez TTC i id obiektu ]
2026/12/16 13:38:02.383 240 RADP RADP Info [ Stop radar_provider ]
2026/12/16 13:38:02.535 60 FCWC FCWC Info [ Stop fcw_consumer ]
```

To wybrane wpisy z prawdziwego przebiegu (F3-06, scenariusz pomiarowy: 1260 ramek po 32 obiekty). Pełny log ma więcej wpisów, także z samej platformy. Teksty logów są bez polskich znaków (D-035).

| Kiedy | Gdzie jest log |
|---|---|
| w czasie przebiegu | `/dev/shm/fcw_run/ara_loader.log` w kontenerze (w pamięci, D-042) |
| po zatrzymaniu | `config/fcw/.run/ara_loader.log`; obok `stop.txt` z kodami wyjścia i czasem zatrzymania |
| kopia każdego przebiegu | `~/OpenBot/Shared/fcw_logs/`; inne miejsce podaje zmienna `FCW_LOG_DIR` |

### Podgląd na żywo

Podgląd pokazuje w terminalu duży kolorowy poziom `DriverWarning` oraz odległość, prędkość i TTC najbliższego obiektu. To TTC służy tylko do podglądu i nie wpływa na ostrzeżenie (D-046).

```bash
scripts/fcw_live.sh --scenario data/scenarios/ccrs.csv            # na żywo; Ctrl+C kończy i zatrzymuje platformę
scripts/fcw_live.sh --scenario data/scenarios/ccrs.csv --log 5    # dodatkowo 5 ostatnich wpisów logu
scripts/fcw_live.sh --replay capture.csv --speed 2                # zapisany przebieg, bez platformy, 2 razy szybciej
scripts/fcw_log_color.sh                                          # kolorowy log bieżącego przebiegu
```

- **Opóźnienie:** obraz na żywo jest dziś spóźniony, zwykle o 5–10 s, bo odbiorca testowy zapisuje dane porcjami. Samo ostrzeżenie w `fcw_consumer` nie jest przez to opóźnione.
- **Odtwarzanie:** w miejsce `capture.csv` podaj plik z katalogu wyników wcześniejszego przebiegu.
- **Kolorowy log:** `scripts/fcw_log_color.sh` przyjmuje też ścieżkę do zapisanego logu albo `-` (dane z potoku).

Pozostałe opcje i katalog wyników: [`config/README.md`](config/README.md#podgląd-na-żywo).

## Testy

| Co | Komenda | Czego wymaga |
|---|---|---|
| Testy jednostkowe | `cmake --workflow --preset debug` | hosta |
| Te same testy z kontrolą pamięci i niezdefiniowanych zachowań (ASan, UBSan) | `cmake --workflow --preset sanitizers` | hosta |
| Pełna bramka: testy, formatowanie, styl, analiza statyczna | `cmake --workflow --preset ci` | hosta po dwóch buildach w kontenerze |
| Para aplikacji na Machine1, np. start Providera jako pierwszego | `scripts/fcw_pair_test.sh --case provider-first` | CAPI |
| Pomiary i próby awarii na Machine1 z odbiorcą testowym | `scripts/fcw_probe_run.sh --scenario PLIK` | CAPI |

- **Przed `ci` w świeżej kopii** zbuduj w kontenerze aplikacje i odbiorcę testowego. Gotowe komendy: [`reports/build.md`](reports/build.md#świeża-kopia-dwa-buildy-w-kontenerze-przed-ci).
- **Próby na Machine1** (scenariusze, opcje, ocena wyników) opisuje [`tests/integration/README.md`](tests/integration/README.md).

## Wyniki pomiarów

Pomiary z fazy F3 na Machine1 w WSL2, bez dodatkowego obciążenia i z logami w pamięci. Źródło: [macierz weryfikacji](docs/test-traceability.md#wyniki-f3-06), a dla REQ-28 [wyniki F3-09](docs/test-traceability.md#wyniki-f3-09).

| Wymaganie | Co mierzymy | Próg | Wynik |
|---|---|---|---|
| REQ-19 | okres wysyłania `ObjectList` | 40–60 ms w co najmniej 99% okresów | 100% w trzech przebiegach po 60 s; skrajne 47,976 i 52,015 ms |
| REQ-20 | opóźnienie od listy do ostrzeżenia, listy po 32 obiekty | 20 ms w co najmniej 99% cykli | 100% w trzech przebiegach; najdłużej 2,644 ms |
| REQ-21 | liczba ostrzeżeń w dowolnym oknie 10 s | co najmniej 190 | najmniej 199 |
| REQ-14 | czas do `kUnavailable`, gdy znikną dane | 200 ms | 150,108–150,431 ms |
| REQ-28 | powrót aplikacji po awarii | 2000 ms | 33 wznowienia w 688–1248 ms |

## Znane ograniczenia

Uzasadnienia są w [decyzjach](docs/decisions.md) pod podanymi numerami.

- **Obciążony procesor (D-045):** serii zamknięć i wznowień przy pełnym obciążeniu nie sprawdzono. Jest jeden krótki przebieg informacyjny: okresy 47,157–52,730 ms, obie aplikacje zakończone kodem 0.
- **Błąd CAPI przy zamykaniu (D-038):** gdy obie aplikacje kończyły się naraz, Consumer mógł paść z sygnałem 11. Omijamy to w Consumerze przerwą 150 ms przed `Unsubscribe`. Błąd w CAPI pozostał.
- **Zatrzymanie tuż po awarii (D-039):** `Off` wysłane w ciągu 1 s po awarii aplikacji zostaje nadpisane przez automatyczne wznowienie. Trzeba je powtórzyć. Tak samo działają `ProviderOnly` i `ConsumerOnly`.
- **Wykrywanie usług w CAPI (F3-09):** wyszukiwanie nie odróżnia usług o różnych identyfikatorach, gdy mają tę samą instancję i wersję. W próbach myliło `ObjectList` z `DriverWarning`.
- **Uprawnienia (IAM):** są w konfiguracji, ale Machine1 ich nie egzekwuje ([`config/README.md`](config/README.md)).
- **Logi w pamięci (D-042):** wyniki pomiarów dotyczą logów w `/dev/shm`. Miejsca wystarcza na ok. 20 minut pracy pary. Jeden przebieg z logiem na dysku też mieścił się w progach, ale jest tylko informacyjny.
- **Zawieszenie odbiorcy testowego (D-053):** rzadko, gdy obie usługi zgłoszą się w odstępie kilku ms, odbiorca testowy zawiesza się na starcie. Przebieg kończy się wtedy kodem 1, a `capture.csv` nie ma danych: trzeba go powtórzyć. Zdarzyło się to w 1 z 91 przebiegów F3, żadnym dowodowym ([szczegóły](tests/integration/README.md#zawieszenie-odbiorcy-przy-wykrywaniu-usług-aud-20)).
- **Opóźnienie podglądu (D-051):** obraz na żywo spóźnia się zwykle o 5–10 s, samo ostrzeżenie nie ([podgląd na żywo](#podgląd-na-żywo)).
- **Analiza statyczna (D-017, D-030):** `-fanalyzer` z GCC jest nieskuteczny w 6 z 16 plików źródłowych, które sprawdza. Te pliki nadal sprawdza clang-tidy ([raport](reports/static-analysis.md)).
- **Zegar w GCC 9 (niesprawdzone):** cofnięcie zegara systemowego mogłoby wydłużyć czekanie w pętli Consumera ([architektura, sekcja 5](docs/architecture.md#5-wątki-i-dane-wspólne)).

## Dane i licencje

- **Open ACC:** cztery scenariusze `open_acc_*` powstały z danych [Open ACC Database](https://doi.org/10.2905/JRC.KMH3D00) (European Commission, Joint Research Centre, 2020) na licencji [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Dane przekształcono, a opis zmian jest w nagłówku każdego pliku CSV. `open_acc_braking` ma dodane sztuczne hamowanie. Surowych danych nie ma w repo.
- **Pozostałe scenariusze** są syntetyczne, część z parametrami z protokołów Euro NCAP. Pełna lista: [źródła](docs/ai/sources.md) i [opis scenariuszy](data/scenarios/README.md).
- **Własny kod i dokumentacja:** licencja [MIT](LICENSE) (D-048).
- **Poza MIT:** 53 pliki przerobione z przykładów CAPI (`samples/helloworld-cm`) mają oryginalny nagłówek AUTOSAR i notkę o źródle i zostają na warunkach AUTOSAR/CAPI (D-052, D-054). Leżą w [`apps/f0_smoke/`](apps/f0_smoke/), [`apps/f1_contract_probe/`](apps/f1_contract_probe/), [`config/`](config/), [`tests/integration/model/`](tests/integration/model/) i w pliku [`model/fcw_service_interfaces.arxml`](model/fcw_service_interfaces.arxml). Scenariusze `open_acc_*` zostają na CC BY 4.0.
- **Poza repo:** samo CAPI i kod generowany przez `ara-gen`.

## Jak powstał projekt

Kod, testy i dokumentację przygotował zespół agentów AI, a ludzie zatwierdzali wymagania i kluczowe decyzje.

- [Role agentów](docs/ai/agents/README.md)
- [Wszystkie zlecenia](docs/ai/prompts.md)
- [Stan prac](docs/status.md)
- [Zasady pracy w repo](AGENTS.md)
