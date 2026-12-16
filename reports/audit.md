# Audyt F0

Data przeglądu: 2026-12-15. Stan repo: gałąź `master`, commit `9b865dc` (czyste drzewo przed tym plikiem). Logi: `~/OpenBot/Shared/fcw_logs/f0/`. Kontenera CAPI nie uruchamiano i niczego w nim nie zmieniano.

## Podsumowanie

Fazę F0 można **zamknąć z uwagami**. Bramka platformy jest spełniona: SDK jest zainstalowane, klient `helloworld-cm` wstaje na Machine1, a para `f0_provider` / `f0_consumer` wymienia event i kończy się kodem 0. Do zaliczenia całego projektu nadal brakuje implementacji FCW (to F2 i F3, nie F0). Zanim ludzie zagłosują nad kontraktem, trzeba poprawić opis testu fieldu i nie zamrażać liczby 20 ms.

Trzy kroki, zanim ludzie zatwierdzą kontrakty:

1. **Architekt i Integrator CAPI.** Rozpisać wynik F0-06 przebieg po przebiegu. Zdanie „field potwierdzony 4/4” jest szersze niż logi.
2. **Architekt.** Nie wstawiać `kMaxLatencyMs = 20` do zamrożonego kontraktu, dopóki nie ma pomiaru całej ścieżki. W logach samo dostarczenie wartości początkowej fieldu trwa 21–23 ms.
3. **Architekt.** Przed głosowaniem skreślić wariant DEC-14 (c), bo używa `std::optional` (C++17), a projekt jest na C++14. Poprawić też sposób sprawdzenia REQ-13: dzisiejszy test dowodzi serializacji `double`, nie odtwarzania pliku.

## Werdykt

**Zamknąć z uwagami.**

Żadne ustalenie nie jest blokujące dla bramki F0 z `AGENTS.md`. Cztery ustalenia ważne dotyczą szkicu wymagań, na którym ludzie mają się oprzeć w F1. Drobne dotyczą odnośników i dokumentacji.

## 1. Bramka F0

Ocena: **spełniona**. Każdy punkt sprawdzony w logu albo w komendzie, nie w opisie `docs/status.md`.

| Punkt bramki | Ocena | Dowód |
|---|---|---|
| CAPI zbudowane (build, pack, instalacja SDK) | spełniony | `~/merit/capi/build/sdk-utils.log` kończy się `package apall built status: Finished` (2026-12-15 19:32:04). `01_capi_up.log:106-113`: instalacja `SDK-1.0.0.2608-x86_64-ubuntu20.04-native-Debug.run` i `OK: SDK zainstalowane`. Dalej sample i nasze aplikacje linkują się z tym SDK (`A1_hw_build.log`, `B1_f0_build.log`). |
| Klient `helloworld-cm` na Machine1 | spełniony | `A3_hw_fg.log:2` `SetFgState Succeed: HelloWorldGroup.Driving`, linia 12 `Off`. `A4_hw_ara_loader.log:200` w stanie Driving jest tylko `client_process`. Linia 2497: `Helloworld-cm-Client ReportExecutionState kRunning`. Linia 2582: SIGKILL po `ExitTimeout` 5 s (klient wisi, bo serwer sampla jest na Machine2). Linia 3095: `EMD exited with 0`. |
| Dwie puste aplikacje wymieniają jeden event | spełniony | `B3b_f0_run.log:5-10` i `F06_smoke_rerun.log:5-10`: oba procesy `kRunning` raz, provider 16 różnych wartości, consumer 15, próg 5, wpis `PASS`. `F06_smoke_rerun_ara_loader.log:3556` i `:3594`: `f0_consumer_process` i `f0_provider_process` `Terminated with exit code { 0 }`. Build z `-Werror`: `B1_f0_provider_flags.make:5`, `B1_f0_consumer_flags.make:5`, a `B1_f0_build.log` kończy się zbudowanymi oboma programami. |

Pierwszy skrót `B3_f0_run.log` ma `FAIL` i „0 wartości”. W tym samym oknie `B3_f0_ara_loader_run1.log` ma `sent counter= 0` i odbiór od 1 do 15. Przyczyna jest w skillu (sekcja g): `ara::log` wstawia spację (`counter= 3`), a wczesny grep jej nie łapał. Aktualny `scripts/f0_run.sh:158-160` ma wzorzec `counter= ?[0-9]+`. Późniejsze przebiegi są PASS. To nie jest otwarta wada platformy.

Zaginiona wartość to 0: provider wysyła ją, zanim consumer zrobi `Subscribe`. Event nie trzyma historii. Widać to w `B3_f0_ara_loader_run1.log` (jest `sent counter= 0`, nie ma `received counter= 0`).

Host, ten przegląd: `cmake --workflow --preset ci` zakończył się kodem 0. Testów jednostkowych jest 0 (`No tests were found!!!`, oczekiwane: nie ma jeszcze `libs/fcw_core`). `format-check` i `cpplint`: 4 pliki, OK. `clang-tidy` i `-fanalyzer`: brak jednostek kompilacji, bo `f0_smoke` nie wchodzi do głównego `compile_commands.json`.

## 2. Zgodność z AGENTS.md

Ocena: **spełniona, z drobnymi rozjazdami w opisach**. Katalogi i zakazy publicznego repo są dotrzymane.

**Właściciele.** Pliki z ostatniego commita leżą u właścicieli z `AGENTS.md`. `apps/f0_smoke/` i `scripts/` należą do Integratora (D-006). `tools/scenario_gen/` do Data engineera. `docs/requirements.md` do Architekta. Główny CMake, `cmake/` i `reports/` poza tym plikiem do Build & Quality. `apps/radar_provider/`, `apps/fcw_consumer/`, `libs/fcw_core/`, `model/`, `config/`, `tests/` i `data/scenarios/` mają tylko `.gitkeep`. Nie znaleziono kodu w cudzym katalogu.

Rozjazd opisów, nie plików: `docs/ai/agents/README.md:8` nie wymienia `apps/f0_smoke/` przy Integratorze, a `AGENTS.md:53` tak. `README.md:14` oddaje Build & Quality całe `reports/`, a `AGENTS.md:59` wyłącza `reports/audit.md`. Ustalenie AUD-09.

**Copyright (D-012).** Przejrzenie wszystkich `.h`, `.cc`, `.py`, `.sh`, `*.cmake` i `CMakeLists.txt`: każdy ma linię `Copyright 2026 Borys Strzeboński, Konrad Sawina`, w skryptach z shebangiem zaraz pod nią. Braków: 0.

**Sekrety, dane osobowe, surowe dane, logi (D-016).** `git grep` po wszystkich commitach nie znalazł klucza, tokenu ani hasła. Jedyny adres w historii to `git@github.com:BeeJeeEss/fcw.git` (adres repo, nie skrzynka osoby). W historii nie ma plików `.csv`, `.log`, `.dlt`, `.pcap`, `.pem`. Logi uruchomień są poza repo, w `fcw_logs/`. `.build/` i `.run/` są w `apps/f0_smoke/.gitignore`. Nazwiska w linii copyright są wymagane przez D-012, nie są wyciekiem.

**API `ara::`.** Wywołania w `apps/f0_smoke/*/src/main.cc` mają odnośnik do nagłówka. Sprawdzone w `~/merit/capi` (nie z pamięci): `InstanceSpecifier::Create` (`instance_specifier.h:105`), `Result` (`result.h:205`, `:228`, `:239`), `Skeleton::Create` / `OfferService` / `StopOfferService` (`skeleton.h:348`, `:407`, `:432`), `ReportExecutionState` i `kRunning` (`execution_client.h:75`, `:109`, `:173`), `kTerminating` deprecated (`execution_client.h:77-86`), zwrot sukcesu bez wysyłki (`execution_client.cpp:275-276`), `Send` (`skeleton/event.h:342`), `Subscribe` / `Unsubscribe` / `GetNewSamples` (`proxy/event.h:209`, `:221`, `:418`), `FindService` (`proxy.h:379`), pusta kolejka jako `kMaxSamplesReached` (`nsomeip_event.h:308-313`), `kFieldValueIsNotValid` gdy field nie ma wartości (`skeleton/field.h:958-975`), `Get` bez handlera zwraca ostatnią próbkę (`field.h:1029-1034`), `Initialize` / `Deinitialize` (`initialization.h:67`, `:165`), `CreateLogger` (`logger_api.h:88`), `SteadyClock` (`steady_clock.h:53`). Zapis `double` idzie szablonem kopiującym bajty (`nsomeip_serialize_stream.h:1171-1187`).

Dwa miejsca są nieaktualnie oznaczone `[NIEPEWNE]`, choć build i bieg je potwierdziły: `apps/f0_smoke/provider/src/main.cc:27` (nazwa pliku i klasy) i `:74` (skeleton bez klasy pochodnej). Generowany nagłówek jest nazwany w skillu, sekcja e, a program się zbudował. Ustalenie AUD-06. Świadomie otwarte zostaje znaczenie zmiennej `proxy=` w manifeście sampla (skill, sekcja b). F0 jej nie ustawia, a lokalna wymiana działa.

`emd` ignoruje stan inny niż `kRunning`: `exec/execution-manager/src/emd/src/execution_manager.cpp:1267-1270`. Cytat w REQ podaje skrót `emd/src/execution_manager.cpp:1267-1271`. Numer linii się zgadza, ścieżka jest skrócona. SIGKILL jest w `Process::Kill`, `emd/src/process.cpp:700`, a nie w zakresie `:648-673` (tam jest SIGTERM i start timera). Ustalenie AUD-05.

## 3. Wymagania DRAFT v0.1.3

Ocena: **częściowo**. Jest 27 wymagań, REQ-01…REQ-27, każde z treścią, uzasadnieniem, sposobem sprawdzenia i źródłem. Da się z nich ułożyć test. Są cztery rzeczy, które zmienią kontrakt albo oczekiwany wynik, jeśli zostaną tak, jak są napisane.

**Mierzalność.** Progi, histereza, timeout, cykl i opóźnienie mają liczbę, jednostkę i przypadek testowy. Reguły brzegowe, które sprawdziłem na papierze, trzymają się wzorów:

- REQ-05: TTC 4,0 s to `kPreliminary` (próg kolizji 3,0 s, włącznie).
- REQ-06: z `kCollision` przy 3,4 s zostaje kolizja (próg przesunięty 3,5 s); przy 3,6 s spada do wstępnego; z wstępnego przy 4,5 s zostaje, przy 4,51 s gaśnie.
- REQ-07: pierwszy wynik przy 3,4 s to wstępny, nie kolizyjny, bo poprzedni poziom to `kNone`.
- Wykres w sekcji DEC-03 liczy się z podanego wzoru `1,2 + v/8`: 30 km/h → 2,24 s, 50 → 2,94 s, 55 → 3,11 s, 80 → 3,98 s. Samej normy i PDF Euro NCAP w tym przeglądzie nie otwierano.

**Luki wobec zakresu projektu.** W REQ nie ma osobnych wymagań na CMake, analizę statyczną, styl Google ani dokumentację AI. To jest w `AGENTS.md` i ma wrócić przy F3. Puste są, zgodnie z fazą: `fcw_core`, testy, `model/` kontraktu, `config/` manifestów produkcyjnych, `docs/architecture.md`. REQ-26 mówi o manifestach w `config/`. W F0 manifesty powstają z ARXML w `apps/f0_smoke/model/` przez `config.sh`. To nie jest sprzeczność, o ile F2 nie zostawi dwóch miejsc na manifesty.

REQ-23 każe szukać usługi przez `StartFindService`. Smoke używa pętli `FindService`, żeby dało się przerwać czekanie sygnałem SIGTERM (`consumer/src/main.cc:149-159`). To dobry smoke, nie wzorzec do skopiowania jako spełnienie REQ-23.

**Sprzeczności i nadmiarowe zdania.**

- AUD-01. REQ i skill mówią, że field działa w 4 z 4 przebiegów. Log `F06_probe_run2.log:22-25`: subskrybent dostał poziomy `[3, 4]` zamiast `[1, 2, 3, 4]`, skrypt zapisał `DEC-12 (c): FAIL`. Przebiegi 1, 3 i 4 są PASS. Osobno, bity `double` (REQ-13) są PASS w 1, 2, 3 i 4. Spóźniony subskrybent (punkt c) jest PASS także w przebiegu 2 (21 ms). Zdania „każdy Update dociera” i „field 4/4” trzeba zwęzić.
- AUD-02. Rekomendacja `kMaxLatencyMs = 20` (`requirements.md:39` i wiersz DEC-12) nie ma pomiaru ścieżki Provider → `fcw_core` → DriverWarning, bo tej ścieżki jeszcze nie ma. Dostarczenie wartości początkowej fieldu w F0-06: 23 ms (`F06_probe_run1.log:22`), 21 ms (run2, punkt c), 22 ms (run3:23 i run4:23). Budżet 20 ms na całość jest ciaśniejszy niż sam transport initial event.
- AUD-03. DEC-14 (c) to `std::optional` plus osobny kod. `std::optional` jest z C++17. Projekt jest na C++14 (`AGENTS.md`, zasada o toolchainie; `isoft-cmake-common.cmake:126`). Wariant (a) jest zgodny. (c) nie powinien iść pod głosowanie jako równorzędny.
- AUD-04. Treść REQ-13: Provider publikuje wartości z pliku bez filtrowania. Sposób weryfikacji w tym samym REQ: log Consumera pokazuje odrzucenie NaN. To sprawdza REQ-10, nie REQ-13. Test F0-06 sprawdza bity `double` na evencie, nie odtwarzanie pliku scenariusza (takiego Providera jeszcze nie ma).

**Które decyzje są najważniejsze dla ludzi.** Reszta (DEC-04, 05, 06, 07, 08, 10, 15, 16) to strojenie liczb. Da się je zmienić bez ruszania kształtu usług. Te pięć zmieniają kontrakt albo oczekiwany wynik testu:

| ID | Dlaczego teraz |
|---|---|
| DEC-01 | Znak `rel_speed_mps` zmienia wzór TTC i mapowanie Open ACC. Po zamrożeniu plików scenariuszy cofanie jest drogie. |
| DEC-02 | Jedno pole enum kontra osobne pole statusu. Od tego zależy ARXML `DriverWarning`. |
| DEC-03 | Progi 4,0 / 3,0 s są propozycją z modelu kierowcy, nie liczbą z normy. Od nich zależą wszystkie oczekiwane poziomy. |
| DEC-12 | Field albo event oraz `kMaxLatencyMs`. Field jest technicznie możliwy (z zastrzeżeniem AUD-01). Liczba 20 ms nie jest zmierzona (AUD-02). |
| DEC-13 | „Najmniejszy TTC” albo „najbliższy obiekt” (tak jest w skrócie ISO 15623, 3.19). Inny wybór daje inny poziom przy dwóch obiektach. |

DEC-11 (150 ms, wyjście po jednej liście) i DEC-17 (koniec scenariusza = stop publikacji, proces żyje) warto rozstrzygnąć razem z DEC-03, bo od nich zależą testy timeoutu. Nie zmieniają kształtu usługi tak jak pięć powyższych.

## 4. docs/learning.md

Ocena: **spełniona**. Wyjaśnienia F0 zgadzają się z kodem i logami. Odnośniki do linii trafiają w to, co opisują.

| Zdanie w notatce | Sprawdzenie |
|---|---|
| Specifier `f0_provider/provider/counter_PPort` w `provider/src/main.cc:34` | Linia 34 jest tym tekstem. |
| Przepływ providera `:75-121`, consumera `:61-111` i `:149-159` | Tworzenie szkieletu, `OfferService`, pętla `Send`; u consumera `Subscribe` i pętla `FindService`. |
| `ReportExecutionState` w `provider/src/main.cc:98` | Wywołanie jest w liniach 98–99. Consumer zgłasza `kRunning` wcześniej, w linii 133, zanim zacznie szukać usługi. Notatka mówi o providerze i tam cytat jest dobry. |
| `GetNewSamples` zwraca `kMaxSamplesReached` przy pustej kolejce, `consumer/src/main.cc:95-103` | Komentarz i warunek są w tych liniach. Mechanizm: `nsomeip_event.h:308-313`. |
| Provider wysłał 16, consumer odebrał 15, zginęło 0 | `B3b_f0_run.log:8-9` i log loadera z wartościami 0…15 bez odbioru 0. |
| Field dochodzi po około 22 ms | 21–23 ms w czterech przebiegach F0-06, punkt c. |
| Kto nie skończy w 5 s, dostaje SIGKILL; nasze aplikacje kończą się kodem 0 | `A4_hw_ara_loader.log:2582` (sample) i `F06_smoke_rerun_ara_loader.log:3556`, `:3594` (nasze). |
| SDK w katalogu domowym kontenera, skrypty `build.sh`, `config.sh`, `run.sh` | Instalacja do `/home/vscode/capi/sdk-native` (`01_capi_up.log:106`). Nasze opakowania: `scripts/f0_build.sh`, `f0_config.sh`, `f0_run.sh`. |

Notatka nie cytuje błędnego zakresu SIGKILL. Nie pisze też „4/4”. Tego nie trzeba w niej poprawiać.

## 5. Dokumentacja użycia AI

Ocena: **częściowo**. Zlecenia, profile, skill i źródła literatury są. Brakuje jednego zlecenia i dwóch źródeł narzędzi.

- `docs/ai/prompts.md` ma wiadomości ludzi (P-001…P-008) i zlecenia F0-01, F0-02, F0-03, F0-03a, F0-04, F0-04a, F0-04b, F0-05, F0-06, F0-07, F0-08, F0-10. Nie ma treści zlecenia **F0-04c** (jest tylko w `docs/status.md:33`). F0-09 nie miało osobnej wiadomości: notatkę napisał Orkiestrator, wynik to `docs/learning.md`. Ustalenie AUD-08.
- `docs/ai/agents/` ma dziewięć profili (Orkiestrator, Architekt, Integrator, obaj developerzy, Data engineer, Tester, Build & Quality, Audytor) i spis w `README.md`.
- Skill jest jeden i na tę fazę wystarcza: `.claude/skills/capi-integration/SKILL.md` oraz `f0_plan.md`. Sekcje a–i pokrywają build, ARXML, `ara-gen`, uruchomienie i wynik F0-06. Tabela komend build/pack w sekcji a nadal ma znacznik „niesprawdzone po buildzie”, choć `sdk-utils.log` kończy się `Finished`, a SDK zostało wgrane. To ten sam rodzaj nieaktualnej niepewności co AUD-06.
- `docs/ai/sources.md` ma CAPI, Google C++ Style Guide, ISO 15623, dwa dokumenty Euro NCAP, Open ACC i artykuł metodyczny. Nie ma GoogleTest v1.14.0 (D-009, pobierany przez CMake) ani clang 19 (D-013). Ustalenie AUD-10.

## Ustalenia

| ID | Waga | Dowód | Właściciel | Proponowana poprawka |
|---|---|---|---|---|
| AUD-01 | ważne | `F06_probe_run2.log:22-25` (`DEC-12 (c): FAIL`, odebrane `[3, 4]`). PASS: run1, run3, run4. REQ-13 PASS we wszystkich czterech. Tekst „4/4” dla całego fieldu: `docs/requirements.md:242`, `.claude/skills/capi-integration/SKILL.md:225` i `:233` | Architekt (zdanie w REQ), Integrator CAPI (skill) | Napisać osobno: bity `double` 4/4, spóźniony subskrybent 4/4, „każdy Update dociera” 3/4 (run2 odpadł). Nie zostawiać jednego „4/4” nad całym fieldem. |
| AUD-02 | ważne | Rekomendacja 20 ms: `docs/requirements.md:39` i wiersz DEC-12. Czasy initial event: `F06_probe_run1.log:22` (23 ms), `F06_probe_run2.log:23` (21 ms), `F06_probe_run3.log:23` (22 ms), `F06_probe_run4.log:23` (22 ms) | Architekt | Przed głosowaniem pokazać ludziom te czasy. `kMaxLatencyMs` zamrozić dopiero po pomiarze Update → DriverWarning na docelowym kontrakcie. |
| AUD-03 | ważne | DEC-14 (c) w `docs/requirements.md:344` (`std::optional`). Zakaz C++17: `AGENTS.md` (standard wyznacza toolchain), `~/merit/capi/isoft/apcommon-cmake-modules/src/isoft-cmake-common.cmake:126` | Architekt | Oznaczyć (c) jako niezgodny z C++14. Zostawić (a) i (b). |
| AUD-04 | ważne | Treść REQ-13 a sposób weryfikacji: `docs/requirements.md:151-155`. Test bitów: `F06_probe_run1.log:6-18` (i run2, run3, run4) | Architekt | Zostawić test bitów jako dowód serializacji. Osobny test REQ-13: plik z NaN wchodzi do Providera i wychodzi bez zmiany. Odrzucenie NaN opisać przy REQ-10. |
| AUD-05 | drobne | SIGTERM i timer: `~/merit/capi/exec/execution-manager/src/emd/src/process.cpp:648-673`. SIGKILL: ten sam plik, `:700`. REQ cytuje `:648-673` jako SIGKILL (`docs/requirements.md:260`) | Architekt | Poprawić odnośnik na `process.cpp:700` (`Process::Kill`). Zakres 648–673 zostawić przy SIGTERM. |
| AUD-06 | drobne | `[NIEPEWNE]` po udanym buildzie i biegu: `apps/f0_smoke/provider/src/main.cc:27` i `:74`. Klasa opisana jako zaobserwowana w skillu, sekcja e. Tabela build/pack w skillu, sekcja a, nadal „niesprawdzone”, a `sdk-utils.log` kończy się `Finished` | Integrator CAPI | Zdjąć `[NIEPEWNE]` z dwóch komentarzy albo napisać, co dokładnie zostało potwierdzone. W sekcji a skillu oznaczyć build i instalację SDK jako zaobserwowane. `proxy=` zostaje niepewne. |
| AUD-07 | drobne | `reports/static-analysis.md:76-80` nadal: „repo bez kodu C++”, „brak plików”. Ten przegląd: `cmake --workflow --preset ci` → kod 0; format i cpplint widzą 4 pliki `main.cc`; tidy i analyzer nie mają jednostek, bo `f0_smoke` jest osobnym projektem (`apps/f0_smoke/CMakeLists.txt`, skill sekcja h) | Build & Quality | Dopisać wynik z 4 plikami. Napisać wprost, że clang-tidy i `-fanalyzer` nie obejmują `f0_smoke`, dopóki nie ma go w `compile_commands.json`. |
| AUD-08 | drobne | Zlecenie F0-04c jest w `docs/status.md:33`, nie ma go w `docs/ai/prompts.md`. Skutek w kodzie jest: `cmake/fcw_quality.py:54-56` pomija katalogi ukryte i drzewa buildu | Orkiestrator | Dopisać do `prompts.md` treść zlecenia F0-04c, tak jak pozostałe. |
| AUD-09 | drobne | `docs/ai/agents/README.md:8` i `:14` węższe albo szersze niż `AGENTS.md:53` i `:59` | Orkiestrator | Dopisać Integratorowi `apps/f0_smoke/`. Przy Build & Quality wyłączyć `reports/audit.md`. |
| AUD-10 | drobne | `docs/ai/sources.md` nie wymienia GoogleTest v1.14.0 ani clang 19. Wersje są w `docs/decisions.md` (D-009, D-013) i w `reports/static-analysis.md:16-17` | Build & Quality, wpis przez Orkiestratora | Dodać wiersze: nazwa, wersja, licencja, do czego użyte. |

## Czego nie sprawdzono

- Pełnego przebiegu build i pack CAPI nie powtarzano (zakaz uruchamiania kontenera). Jest koniec `sdk-utils.log` i log instalacji SDK. Nie sprawdzano, czy plik `.run` da się wgrać od zera.
- Treści ISO 15623:2013 i PDF Euro NCAP nie otwierano ponownie. Sprawdzona jest tylko arytmetyka wzoru wpisanego w `docs/requirements.md`.
- MD5 i CRC archiwów Open ACC nie były liczone ponownie. Raport Data engineera nie był weryfikowany na plikach w `~/OpenBot/Shared/fcw_data/`.
- Nie wiadomo, czy `Update()` tą samą wartością fieldu wysyła kolejne powiadomienie. F0-06 zmieniał poziom (0…4). Od tego zależy test REQ-21 („publikacja także gdy poziom stoi”).
- `clang-tidy` i `-fanalyzer` nie były puszczone na `f0_smoke` z nagłówkami SDK. Format i cpplint tych czterech `main.cc` przeszły (kod wyjścia 0, także osobno: `clang-format --dry-run --Werror` i `cpplint`).
- Znaczenie `proxy=` w STARTUP-CONFIG sampla. Zostaje `[NIEPEWNE]` w skillu. Na bramkę F0 nie wpływa: para F0 działa bez tej zmiennej.

## Pytania na obronę (kod, który już jest)

Krótkie odpowiedzi z plików F0. To nie jest kontrakt F1. Smoke jest prostszy niż REQ-23.

1. **Gdzie i po co jest `ReportExecutionState`?** Provider woła je po `OfferService` (`provider/src/main.cc:98-106`), consumer zanim zacznie szukać usługi (`consumer/src/main.cc:129-140`). Execution Management czeka na `kRunning`, inaczej uzna, że start się nie udał. `kTerminating` w R20-11 jest przestarzałe: `execution_client.h:77-86`, a `execution_client.cpp:275-276` zwraca sukces i nic nie wysyła.
2. **Jak consumer znajduje usługę?** W pętli woła `FindService` (`consumer/src/main.cc:149-156`, API `proxy.h:379`), aż dostanie uchwyt albo przyjdzie SIGTERM. `HandleType` nie ma pustego konstruktora, więc uchwyt idzie od razu dalej. REQ-23 dla właściwego Consumera mówi o `StartFindService`. Tego smoke nie robi.
3. **Co się stanie, gdy provider przestanie wysyłać?** W smoke nic alarmowego: `GetNewSamples` przy pustej kolejce zwraca `kMaxSamplesReached` i consumer kręci się dalej (`consumer/src/main.cc:95-103`, `nsomeip_event.h:308-313`). Stanu „brak danych = niedostępne” (REQ-14) ten program nie ma.
4. **Skąd biorą się manifesty?** Źródłem jest ARXML w `apps/f0_smoke/model/`. `config.sh` (przez `scripts/f0_config.sh`) woła `ara-gen` / configMachine i kładzie JSON procesu do sysroota. W logu widać wczytanie `f0_provider_process/manifest.json` (`B4_f0_ara_loader.log:150`). Ręcznie tych JSON-ów nie piszemy.
5. **Czym jest instance specifier i co psuje literówka?** To tekst `program/komponent/port`, na przykład `f0_provider/provider/counter_PPort` (`provider/src/main.cc:34`). Musi być taki sam jak port w ARXML. Program się skompiluje, a `FindService` nie znajdzie usługi.
6. **Dlaczego consumer widzi 15 wartości, a provider wysłał 16?** Event nie oddaje starej próbki nowemu subskrybentowi. Wartość 0 wyszła przed `Subscribe`. Log: `B3_f0_ara_loader_run1.log` oraz skrót `B3b_f0_run.log:8-9`.
7. **Dlaczego klient helloworld-cm ginie sygnałem SIGKILL, a nasze programy nie?** Sample na Machine1 nie ma serwera i czeka w `future.get()` bez obsługi SIGTERM. Po 5 s EM wysyła SIGKILL (`A4_hw_ara_loader.log:2582`, `process.cpp:700`). Nasze programy łapią SIGTERM, wychodzą z pętli, wołają `StopOfferService` albo `Unsubscribe` i kończą się kodem 0 (`F06_smoke_rerun_ara_loader.log:3556`, `:3594`).
8. **Kto uruchamia procesy?** Nie terminal studenta. Proces `emd` startuje to, co jest przypisane do stanu grupy funkcyjnej. Dla smoke jest `F0Group.Running` (`f0_run.sh` przełącza ten stan). Kolejność dwóch procesów nie jest gwarantowana, dlatego consumer szuka usługi w pętli.
9. **Co się stanie, gdy field dostanie `OfferService` bez `Update`?** API zwraca `kFieldValueIsNotValid` (`skeleton/field.h:963-965`). W teście: `ComError:6` i PASS punktu a, na przykład `F06_probe_run4.log:20`.
10. **Czym się różni proxy od skeletonu?** Skeleton oferuje usługę (provider, `F0CounterServiceSkeleton`). Proxy z niej korzysta (consumer, `F0CounterServiceProxy`). Klasy generuje `ara-gen` z ARXML do `.build/<aplikacja>/gen/`. Tych plików się nie edytuje.
11. **Dlaczego błąd nie jest wyjątkiem?** Każde `ara::core::Result` jest sprawdzone przed `Value()` (`provider/src/main.cc:63-68` i dalej). `fcw_core`, gdy powstanie, nie może include’ować `ara/` (`AGENTS.md`). W aplikacjach nie ma `-fno-exceptions`, bo nagłówki CAPI mają `try` (`skeleton.h:354`).
12. **Co zostało świadomie niepewne?** Znaczenie `proxy=192.168.1.2` w manifeście klienta sampla (skill, sekcja b). Na jednej maszynie para F0 działa bez tego. Drugie: dlaczego initial event fieldu ginie, gdy ten sam proxy najpierw subskrybuje event, a zaraz potem field. Obserwacja jest w skillu, sekcja g. Przyczyna w `nsi_service.c:2502` jest oznaczona `[NIEPEWNE]`.

# Audyt F1

Data przeglądu: 2026-12-16. Gałąź `master`, commit `eb1d15c`. Tag `contract-v1.0` wskazuje commit `45acc8b` (F1-11). Między tagiem a HEAD kontrakt się nie zmienia: `git diff --name-only contract-v1.0^{}..HEAD` to tylko `docs/ai/prompts.md`, `docs/decisions.md`, `docs/learning.md` i `docs/status.md`. Logi: `~/OpenBot/Shared/fcw_logs/f1/`. Kontenera CAPI nie uruchamiano i niczego w nim nie zmieniano. `cmake --workflow --preset ci` nie był powtarzany: w drzewie są już cudze zmiany w `cmake/`, a ostatni przebieg na kontrakcie jest w logu (`F1-09_ci_final.log:46`, `ci rc=0`).

## Podsumowanie

Fazę F1 można **zamknąć z uwagami**. Bramka jest spełniona: ludzie zatwierdzili DEC-01…DEC-17, regułę 200 m i zamrożenie, a pliki kontraktu mają wersję 1.0 i status ZAMROŻONE. Próby F1-07 i F1-09 mają własny dowód w logach, w tym 150 cykli zamknięcia po obejściu zakleszczenia.

Żadne ustalenie nie jest blokujące. Dwa są ważne, zanim Developerzy zaczną pisać kod. Znacznik **[PROPOZYCJA – poza DEC]** w zamrożonych plikach nadal jest zdefiniowany jako „ludzie jeszcze nie potwierdzili”, choć nagłówek i D-023 mówią, że te punkty zatwierdzono przy zamrożeniu. Profile agentów w `docs/ai/agents/` są węższe niż `AGENTS.md`: nie obejmują `libs/scenario_reader/` ani `libs/fcw_error_domain/`.

Poprawka AUD-11 edytuje zamrożone pliki. Reguł nie zmienia. Wymaga zgody ludzi i przechodzi przez Architekta.

## Werdykt

**Zamknąć z uwagami.**

## 1. Bramka F1

Ocena: **spełniona**. Sprawdzone w plikach decyzji, w cytatach ludzi i w logach. Opis w `docs/status.md` nie był źródłem werdyktu.

| Punkt | Ocena | Dowód |
|---|---|---|
| DEC-01, 02, 03, 11, 12, 13, 17 | ludzie, D-019 | `docs/ai/prompts.md:737` („Zgoda na wszystkie decyzje”), mapowanie na te siedem decyzji w `:739` i w `docs/decisions.md:25` |
| DEC-04…10 i DEC-14…16 | ludzie, D-020 | `docs/ai/prompts.md:761` („Zatwierdzam te zmiany”), `docs/decisions.md:26` |
| Obiekt dalej niż 200 m, wariant A | ludzie, D-022 | `docs/ai/prompts.md:837` (sama litera „A”), legenda w `:839`, treść w `docs/decisions.md:28` |
| Zamrożenie, wariant A na Q-008 | ludzie, D-023 | `docs/ai/prompts.md:909` (sama litera „A”), warunek F1-09 i REQ-13 w `:911`, `docs/decisions.md:29` |
| Pliki zamrożone jako v1.0 | tak, po tagu bez zmian treści | nagłówki: `docs/requirements.md:6`, `docs/architecture.md:5-6`, `model/scenario_format.md:5-6`, `model/fcw_service_interfaces.arxml:3-4`, `model/fcw_types.arxml:3` |
| F1-07, przesłanie kontraktu | PASS, 26 z 26 | `~/OpenBot/Shared/fcw_logs/f1/contract/summary.txt` (26 linii PASS, 0 FAIL, `WYNIK: PASS` w linii 27); ten sam wynik w `F1-07_contract_run.log:35` |
| F1-09, trzy przebiegi kontraktu | PASS | `F1-09_contract_run_1.log:35`, `F1-09_contract_run_2.log:31`, `F1-09_contract_run_3.log:31` (`WYNIK: PASS`, po 26 linii PASS w przebiegu 1) |
| F1-09, kolejność startu i 150 zamknięć | PASS | `find_service/summary.txt`: przypadki a, b, c oraz `d_1`…`d_150`, 0 linii FAIL, `WYNIK: PASS` w linii 385. `d_150` kończy się kodem 0 (linie 383–384) |
| Zakleszczenie `StopFindService` | zaobserwowane przed poprawką, po poprawce 150 z 150 kod 0 | `F1-09_deadlock_contract/summary.txt:26-27` (FAIL: brak rekordu zakończenia consumera). Wcześniejsze 60 cykli bez trafienia: `F1-09_stop_at_shutdown_2/summary.txt` (`d_1`…`d_60`, `WYNIK: PASS` w linii 150). Reguła w kodzie próby: `apps/f1_contract_probe/consumer/src/main.cc:79-84` i `:128-135` |

D-023 wymienia jeszcze wersje sprzed numeru 1.0 (`requirements` v0.3, architektura v0.4). To jest zapis tego, co ludzie wtedy widzieli. F1-11 podniosło numer do 1.0 i dopisało w architekturze 4.1 regułę `StopFindService` (`docs/architecture.md:534`). REQ-23 nie dostał nowej treści (`docs/requirements.md:241`). Warunek D-023 („jeśli F1-09 wymusi zmianę REQ-23, pytanie wraca do ludzi”) nie został uruchomiony.

REQ-23 w produkcie wymaga `StartFindService`. Próba to robi (`main.cc:98-100`, API `proxy.h:496` i `StopFindService` w `:521`).

## 2. Spójność kontraktu

Ocena: **spełniona co do reguł**. Nazwy, typy, jednostki i kierunek usług są te same w ARXML, w architekturze (sekcja 3), w wymaganiach i w formacie scenariusza. Macierz ma 27 z 27 REQ. Nie znalazłem dwóch różnych oczekiwanych poziomów dla tego samego przypadku. Została niespójność znacznika, AUD-11. Poprawka tego znacznika jest zmianą zamrożonego pliku.

Pola, które porównałem:

| Miejsce | ObjectList | DriverWarning |
|---|---|---|
| ARXML | event `object_list`, typ `ObjectListType` (`fcw_service_interfaces.arxml:33-38`) | field `driver_warning`, getter i notifier, bez settera (`:57-64`) |
| Typy | `timestamp_ns` `uint64_t`; `objects` wektor; obiekt: `id` `uint32_t`, `distance_m` `double`, `rel_speed_mps` `double`, `quality_pct` `uint8_t` (`fcw_types.arxml:97-191`) | `level` 0 `kNone`, 1 `kPreliminary`, 2 `kCollision`, 3 `kUnavailable`; `source_timestamp_ns` `uint64_t` (`fcw_types.arxml:22-48`, `:214-228`) |
| Architektura 3.1–3.2 | te same nazwy i jednostki: ns, m, m/s, % (`docs/architecture.md:196-210`, `:222-227`) | field, te same cztery poziomy (`:218-236`) |
| Scenariusz | kolumny `time_ms,id,distance_m,rel_speed_mps,quality_pct`; `timestamp_ns` wstawia Provider (`model/scenario_format.md:73-81`, `:93`) | oczekiwany poziom w osobnym pliku (`:136-147`) |

Macierz REQ → komponent → test jest w `docs/architecture.md:451-479`: REQ-01 … REQ-27, każdy wiersz ma komponent i rodzaj testu. Przy każdym REQ w `docs/requirements.md` jest akapit **Weryfikacja** z przypadkami albo progiem.

Sprawdzone pary, które łatwo rozjechać, a tu mają jeden wynik:

- TTC jest liczone tylko przy `distance_m > 0` i `rel_speed_mps < −0,1`. Granica −0,1 daje „brak TTC” (REQ-01, REQ-02, weryfikacja REQ-02).
- Odległość 0 i prędkość ≤ 0 daje TTC 0. Odległość 0 i prędkość > 0 daje brak TTC (REQ-03). To jest ten sam wybór co DEC-06 (a).
- 200,0 m jest w zasięgu, 200,01 m jest poza zasięgiem i nie jest błędem (REQ-10). Sama taka lista jest przyjęta i daje poziom jak pusta, także z `kCollision` (REQ-09, REQ-12).
- Jakość 50 jest używana, 49 i 101 są niepoprawne (REQ-11). Plik może mieć 0–255, bo taki jest `uint8_t`; ocenę robi Consumer.
- Próg 3,0 / 4,0 włącznie, histereza 0,5 tylko przy wygaszaniu. Z `kCollision` przy TTC 3,4 s zostaje `kCollision`, przy 3,6 s schodzi do `kPreliminary` (REQ-05, REQ-06, weryfikacja REQ-06).
- Timeout: `kUnavailable` najpóźniej po 150 ms + 50 ms (REQ-14). Plik oczekiwanych wyników stawia tam `any` na trzeciej i czwartej odrzuconej ramce (`model/scenario_format.md:163`). To jest ten sam przedział, nie drugi próg.
- REQ-13 sprawdza Providera (plik → subskrybent i plik niezgodny z formatem). Odrzucenie NaN przez Consumera jest przy REQ-10.
- REQ-21 ma jeden próg zaliczenia: co najmniej 190 publikacji w 10 s. Górnej liczby nie ma. W degradacji architektura dopuszcza publikację cyklu i osobną publikację po odrzuconej liście (`docs/architecture.md:245`). Poziom w obu jest `kUnavailable`. Tester nie potrzebuje drugiej liczby.

Pierwsza lista nie ma „ostatniego” `timestamp_ns`. Z REQ-12 warunek „nie większy niż w ostatniej przyjętej” jej nie dotyczy. Wartość początkową pamięci (0 albo maksimum) architektura zostawia implementacji, byle pierwsza lista przeszła. To jest pytanie na obronę, nie sprzeczność.

## 3. Gotowość do F2

Ocena: **można zaczynać po dwóch poprawkach organizacyjnych** (AUD-11 w tekście kontraktu, AUD-12 w profilach). Developer, Tester i Data engineer mają z dokumentów: wzór TTC, progi, histerezę, walidację, kody błędów, format CSV, plik oczekiwanych wyników, nazwy pól i sposób szukania usługi. Nie muszą zgadywać poziomu dla przypadków z sekcji 2.

Czego w F1 świadomie nie ma, a F2 ma to dostarczyć:

- `data/scenarios/` zawiera tylko `.gitkeep`. Format jest zamrożony. Pliki robi Data engineer.
- Manifestów `radar_provider` i `fcw_consumer` nie ma. D-024 oddaje je Integratorowi (`docs/decisions.md:30`). Zlecenie jest w `docs/ai/prompts.md` (M-034).
- `docs/test-traceability.md` i `tests/` jeszcze nie istnieją. Macierz na F1 jest w architekturze, sekcja 8. Plik Testera jest na F2.
- clang-tidy i `-fanalyzer` pominęłyby aplikacje CAPI. To jest przekazanie w `docs/status.md:71` i zlecenie F2-02, nie luka kontraktu.

**[NIEPEWNE], które nie zatrzymują F2**, bo dotyczą numeru, sieci albo zegara, a nie pól kontraktu:

- najwyższy bit numeru własnej domeny błędów (`docs/architecture.md:164`); numer nie może się powtórzyć z CAPI, konkretną wartość wybiera właściciel `libs/fcw_error_domain/`;
- czy próg 1400 B w nsomeip liczy nagłówki (`docs/architecture.md:216`); na Machine1 i tak jest gniazdo uniksowe;
- reakcja `emd` na wyjście przed `kRunning` (`docs/architecture.md:297`);
- `std::condition_variable` a zegar systemowy w GCC 9 (`docs/architecture.md:423`); testy zegara nie cofają;
- znaczenie `proxy=` w manifeście sampla (skill, sekcja b); para F0 działa bez tej zmiennej.

Znacznik [PROPOZYCJA – poza DEC] **może zatrzymać F2**, jeśli agent przeczyta definicję, a pominie nagłówek. Dotyczy tolerancji 1e-9, 10 ms, 99 % i 60 s, `Subscribe(4)`, identyfikatorów logów `RADP` i `FCWC` oraz traktowania `level` spoza 0–3 jak `kUnavailable`. Nagłówek i D-023 te punkty zatwierdzają. Definicja w tekście mówi coś przeciwnego. To jest AUD-11.

## 4. Zgodność z AGENTS.md

Ocena: **spełniona w commitach, katalogach i zakazach; profile agentów są w tyle** (AUD-12).

Commity F1 ma jeden autor, konto Orkiestratora (`BeeJeeEss`). W każdym commicie pliki merytoryczne należą do agenta ze zlecenia: Architekt do `docs/requirements.md`, `docs/architecture.md` i `model/`; Integrator do `apps/f1_contract_probe/`, `config/`, `scripts/` i skilla; Build & Quality do `cmake/` i `reports/static-analysis.md`. `docs/status.md`, `docs/ai/prompts.md`, `docs/decisions.md` i wiersz właściciela w `AGENTS.md` dochodzą w tym samym commicie jako księgowość. Commit `97cea03` łączy pliki F1-09 (Integrator) i `docs/requirements.md` z F1-10 (Architekt), bo oba zadania przyjęto razem. To nie jest edycja cudzego katalogu w trakcie jednego zlecenia.

Copyright (D-012): skrypt po plikach `.h`, `.cc`, `.py`, `.sh`, `.cmake` i `CMakeLists.txt` w repo nie znalazł pliku bez linii `Copyright 2026 Borys Strzeboński, Konrad Sawina`.

Sekrety, dane osobowe poza tą linią, surowe dane i logi: `git ls-files` nie ma `.csv`, `.log` ani kluczy. `git grep` po wzorcach klucza, hasła i bloku PEM nic nie zwrócił. W historii są tylko `tools/scenario_gen/download_open_acc.py` i `open_acc_report.md` (skrypt i opis, nie archiwum pomiarów). Logi F1 leżą poza repo.

API `ara::` użyte w architekturze, sekcja 9, jest w nagłówkach (ścieżki względem `~/merit/capi`):

| Wywołanie | Linia, którą sprawdzono |
|---|---|
| `Proxy::Create`, `StartFindService`, `StopFindService` | `proxy.h:311`, `:496`, `:521` |
| `Subscribe`, `SetReceiveHandler`, `GetNewSamples` | `proxy/event.h:209`, `:254`, `:418` |
| `Field::Update`, gałąź `HAS_COM_EVENT_SEND_TRIGGER` | `skeleton/field.h:658`, `:682-734` |
| `Event::Send` | `skeleton/event.h:342` |
| `InstanceSpecifier::Create`, `SteadyClock::now` | `instance_specifier.h:106`, `steady_clock.h:73` |
| `ReportExecutionState`, `kTerminating` | `execution_client.h:173`, `:86` |
| `CreateLogger` | `logger_api.h:88` |
| SIGTERM i timer, SIGKILL | `emd/src/process.cpp:648-673`, `:700` |

## 5. Ustalenia F0 (AUD-01…AUD-10)

Ocena: **wszystkie dziesięć zamknięte w plikach**. Żadne nie wraca jako powód, żeby nie zamykać F1.

| ID | Stan | Dowód zamknięcia |
|---|---|---|
| AUD-01 | zamknięte | REQ-24 rozpisuje przebiegi osobno, w tym FAIL skryptu w przebiegu 2 (`docs/requirements.md:252`). Skill, sekcja i, ma tabelę osobnych 4/4 (`SKILL.md:234-236`), a nie jedno „field 4/4”. |
| AUD-02 | zamknięte decyzją ludzi | 20 ms jest w DEC-12 (D-019) po pomiarze handlera: p99 ok. 1,2 ms, 0 z 6000 próbek powyżej 20 ms (`docs/requirements.md:221`). REQ-20 wprost mówi, że F1-01 nie zastępuje pomiaru całej ścieżki. Powtórka jest w F3. |
| AUD-03 | zamknięte | DEC-14 (c) oznaczony jako niedostępny w C++14; wybrany wariant (a) (`docs/requirements.md:374`). Architektura używa `Expected`, nie `std::optional` (`docs/architecture.md:64-66`). |
| AUD-04 | zamknięte | Weryfikacja REQ-13 jest o pliku i subskrybencie oraz o pliku niezgodnym z `model/scenario_format.md` (`docs/requirements.md:160-164`). |
| AUD-05 | zamknięte | REQ-26: SIGTERM i timer `:648-673`, SIGKILL `:700` (`docs/requirements.md:270`). Te linie w `process.cpp` nadal są tymi wywołaniami. |
| AUD-06 | zamknięte | W `apps/f0_smoke/provider/src/main.cc` nie ma już `[NIEPEWNE]`. `proxy=` zostaje niepewne w skillu, sekcja b, tak jak prosił audyt. |
| AUD-07 | zamknięte | `reports/static-analysis.md` opisuje 9 plików w `apps/f0_smoke` i osobny projekt względem `compile_commands.json` (`:94-104`). Stare „repo bez kodu” jest w sekcji historycznej (`:183`). Bramka dla aplikacji CAPI jest zlecona jako F2-02. |
| AUD-08 | zamknięte | `docs/ai/prompts.md:560` zapisuje, że F0-04c nie miało osobnego zlecenia. Skutek w kodzie został przy F0. |
| AUD-09 | zamknięte w punkcie z F0 | `docs/ai/agents/README.md:9` ma `apps/f0_smoke/`, a `:14` wyłącza `reports/audit.md`. Nowa rozbieżność po D-021 jest osobno, jako AUD-12. |
| AUD-10 | zamknięte | `docs/ai/sources.md:14-15`: GoogleTest v1.14.0 i clang 19. |

## 6. `docs/learning.md`, sekcja F1

Ocena: **wyjaśnienia są poprawne; jedno pytanie w „Sprawdź się” nie ma jednego poziomu**. AUD-14.

Zgadza się z kontraktem i z logami: po co jest zamrożenie, różnica REQ i DEC, progi 4,0 / 3,0 / 0,5, 200 m, jakość 50, timeout 150 ms, brak `ara::` w `fcw_core`, lista 33 obiektów w F1-07, enum bez kontroli zakresu, `StopFindService` zaraz po znalezieniu, 150 cykli (potwierdzone wyżej), handler w wątku CAPI i mutex w sekcji 5 architektury.

Pytanie 4 ma w treści dobrą odpowiedź: 200 ms. Pytanie 3 też ma jeden wynik w REQ-06: przy TTC 3,4 s zostaje `kCollision`. Pytanie 2, druga część, tego jednego wyniku nie ma (AUD-14).

## 7. Dokumentacja użycia AI

Ocena: **spełniona**.

- Wiadomości ludzi o kontrakcie: P-009, P-010, P-011, P-012 (`docs/ai/prompts.md:735`, `:759`, `:835`, `:907`).
- Zlecenia F1: F1-01 w M-017, dalej M-020 (F1-02), M-022 (F1-03), M-023 (F1-04), M-024 (F1-05), M-025 (F1-06), M-026 (F1-04a), M-027 (F1-07), M-028 (F1-04b), M-029 (F1-08), M-030 (F1-09), M-031 (F1-10), M-032 (F1-11), M-033 (F1-12).
- Decyzje D-019…D-024 są w `docs/decisions.md:25-30`, z alternatywą i tym, kto zatwierdził.
- Źródła literatury, GoogleTest i clang są w `docs/ai/sources.md`. Nowego źródła zewnętrznego w F1 nie doszło. Pomiar F1-01 i próby F1-07 / F1-09 odsyłają do skilla i do logów poza repo.

## Ustalenia

| ID | Waga | Dowód | Właściciel | Proponowana poprawka | Zamrożony kontrakt |
|---|---|---|---|---|---|
| AUD-11 | ważne | Definicja „ludzie jeszcze nie potwierdzili”: `docs/requirements.md:18`, `docs/architecture.md:17`, `model/README.md:13`. Sekcje 2–7 formatu nadal „propozycją do przeglądu”: `model/scenario_format.md:15`. Sekcja 10 architektury nadal „Do decyzji ludzi”, czas teraźniejszy: `docs/architecture.md:501-514`. Nagłówek tych samych plików i D-023 mówią, że punkty B1–B12 zatwierdzono przy zamrożeniu (`docs/requirements.md:7`, `docs/decisions.md:29`) | Architekt | Zostawić liczby i reguły. Zmienić definicję znacznika na „zatwierdzone przy zamrożeniu (D-023), poza listą DEC”. W `scenario_format.md:15` skreślić „do przeglądu”. W sekcji 10 przenieść punkty 3–5 i 7–9 do „Ustalone” | tak: edycja zamrożonych plików, reguły bez zmian, potrzebna zgoda ludzi |
| AUD-12 | ważne | `AGENTS.md:55-56` daje Providerowi `libs/scenario_reader/`, a Consumerowi `libs/fcw_error_domain/`. Profil Provider pisze tylko w `apps/radar_provider/` (`docs/ai/agents/developer_provider.md:6`) i w skrócie mówi „timestamp, quality” (`:8`). Profil Consumer pisze tylko w `apps/fcw_consumer/` i `libs/fcw_core/` (`developer_consumer.md:6`). README powtarza tę węższą listę (`docs/ai/agents/README.md:9-11`) i nie ma `apps/f1_contract_probe/`, które jest w `AGENTS.md:54` | Orkiestrator | Przed zleceniami F2 dopisać biblioteki z D-021 do profili i do README. W zdaniu o polach użyć `timestamp_ns` i `quality_pct`. Integratorowi dopisać `apps/f0_smoke/` i `apps/f1_contract_probe/` | nie |
| AUD-13 | drobne | Notatki „Do F1” nadal brzmią jak praca otwarta: F1-09 „zlecone” (`docs/status.md:92`), zamrożenie jako przyszły krok (`:93`), właściciel wspólnego wdrożenia „do ustalenia” (`:95`). Lista na górze pliku i D-024 są już zamknięte (`docs/status.md:29-31`, `docs/decisions.md:30`) | Orkiestrator | Przenieść te punkty do historii albo oznaczyć je jako zrobione, żeby nie wyglądały na otwartą bramkę | nie |
| AUD-14 | drobne | Pytanie 2 w `docs/learning.md:135`: „A gdy ma jakość 30 %?”. Jedyny obiekt o jakości 30 % jest niepoprawny, więc lista jest odrzucona i poziom się nie zmienia (REQ-12, `docs/requirements.md:153`). Przy starcie zostaje `kUnavailable` (REQ-15), a nie `kNone`. Pierwsza połowa pytania (250 m, dane poprawne) ma jeden wynik: `kNone` (REQ-09) | Orkiestrator | Dopisać stan poprzedni albo oczekiwaną odpowiedź: lista odrzucona, poziom bez zmian. Obiekt 250 m z jakością 90 % zostaje przy `kNone` | nie |

## Czego nie sprawdzono

- Kontenera CAPI nie uruchamiano. Linii nagłówków nie wykonywano, tylko je odczytano.
- `cmake --workflow --preset ci` nie był puszczany ponownie. Jest `F1-09_ci_final.log:46` (`ci rc=0`) z czasu przed cudzymi zmianami w `cmake/`.
- Nie przeliczano ponownie percentyli F1-01 z CSV. Zdanie o p99 ok. 1,2 ms jest wzięte z `docs/requirements.md:221` i ze skilla, sekcja j.
- Nie powtarzano ośmiu zepsutych kopii, na których Orkiestrator sprawdzał skrypt oceny F1-07. Sam log próby (26 PASS) został przeczytany.
- Treści ISO 15623 i PDF Euro NCAP nie otwierano. Sprawdzona jest zgodność wzoru i progów wewnątrz kontraktu.
- Nie wiadomo, czy profile w OpenBot są nowsze niż kopie w `docs/ai/agents/`. Ustalenie AUD-12 dotyczy tych kopii.
- Przyczyna zakleszczenia jest oparta na objawie w `F1-09_deadlock_contract/summary.txt` i na komentarzu w `main.cc:79-84`. Pełnej ścieżki mutexów w `nsomeip_runtime.cpp` nie odtwarzano instrukcja po instrukcji.
- IAM, ruch UDP między maszynami i praca pod obciążeniem nie były w próbie. Skill, sekcja k, mówi o tym wprost. Na bramkę F1, która jest o kontrakcie na Machine1, to nie wpływa.

## Pytania na obronę

Krótkie odpowiedzi z kontraktu v1.0 i z próby F1. To jest materiał na rozmowę, nie nowa treść wymagań.

1. **Dlaczego produkt nie szuka usługi pętlą `FindService`?** REQ-23 wymaga `StartFindService`, żeby SIGTERM doszedł także w czasie czekania (`docs/requirements.md:241`). Próba woła `ObjectListProxy::StartFindService` (`apps/f1_contract_probe/consumer/src/main.cc:98-100`). API jest w `proxy.h:496`.
2. **Kiedy woła się `StopFindService`?** Po znalezieniu usługi, w następnym obiegu pętli, a przy zamykaniu tylko wtedy, gdy usługi nie było (`main.cc:79-84`, `:128-135`). Przy równoczesnym SIGTERM `StopFindService` potrafi zakleszczyć się z wątkiem CAPI. Log przed poprawką: `F1-09_deadlock_contract/summary.txt:26-27`. Po poprawce: 150 par, kod 0, `find_service/summary.txt:385`.
3. **Lista 33 obiektów przeszła przez `ara::com`. Co robi `fcw_core`?** Odrzuca całą listę (`kTooManyObjects`, REQ-12). ARXML limitu nie pilnuje (`model/README.md`, sekcja 2.1). W próbie rozmiary 0, 1, 32 i 33 doszły bez zmian (`contract/summary.txt:1-5`).
4. **Jedyny obiekt jest 250 m przed nami i ma jakość 90 %. Jaki poziom?** Lista przyjęta, obiekt poza zasięgiem, poziom jak przy pustej liście: `kNone` (REQ-09, REQ-10). Przykład jest w `model/scenario_format.md:47`.
5. **A gdy ten sam obiekt ma jakość 30 %?** Jest niepoprawny (REQ-11). Lista z samymi niepoprawnymi obiektami jest odrzucona i poziom zostaje poprzedni (REQ-12). Na starcie zostaje `kUnavailable`.
6. **Było `kCollision`, TTC urosło do 3,4 s. Co dalej?** Zostaje `kCollision`, bo 3,4 ≤ 3,0 + 0,5 (REQ-06, weryfikacja w `docs/requirements.md:105`). Przy 3,6 s schodzi do `kPreliminary`.
7. **Provider milknie. Kiedy będzie `kUnavailable`?** Najpóźniej 200 ms po ostatniej przyjętej liście: 150 ms timeoutu i jeden cykl 50 ms (REQ-14).
8. **Co się stanie przy `OfferService` fielda bez `Update`?** `kFieldValueIsNotValid`. Dlatego DriverWarning startuje od `Update(kUnavailable)` (REQ-24, `skeleton/field.h:958`).
9. **Jak REQ-13 porównuje NaN?** Plik zapisuje samo `nan`, bez bitów. Test sprawdza, że odebrana wartość jest NaN. Skończone liczby i ±∞ porównuje bitowo (`model/scenario_format.md:109-115`, REQ-13).
10. **Jaki znak ma `rel_speed_mps`, gdy lider jedzie wolniej?** Ujemny. To prędkość lidera minus nasza (DEC-01). TTC jest odległość podzielona przez wartość przeciwną do tej prędkości (REQ-01).
11. **Skąd 20 ms, skoro całej ścieżki FCW jeszcze nie zmierzono?** Ludzie zatwierdzili 20 ms po pomiarze samego transportu z handlerem (p99 ok. 1,2 ms, REQ-20). Koniec pomiaru produktu to powrót z `Update()` ostrzeżenia. Ten pomiar jest w F3. F1-01 go nie zastępuje (`docs/requirements.md:220-221`).
12. **Dlaczego `fcw_core` nie czyta zegara i nie include’uje `ara/`?** Czas przychodzi argumentem, więc test jednostkowy na hoście podstawia własny (`docs/architecture.md:49`). `ara::core::Result` jest tylko w aplikacjach. Biblioteka zwraca `Expected` (DEC-14, REQ-18). `std::optional` odpada, bo to C++17.

# Audyt F2

Data przeglądu: 2026-12-16. Gałąź `master`, commit `658ea30`. Tag `contract-v1.1` jest na `bd0b884`. Po tagu doszły tylko `docs/ai/prompts.md`, `docs/learning.md` i `docs/status.md` (zlecenie tego przeglądu i sekcja F2 w nauce). Logi: `~/OpenBot/Shared/fcw_logs/f2/`. Kontenera CAPI nie uruchamiano i niczego w nim nie zmieniano. Na hoście, z blokadą `build/container.lock`: `cmake --workflow --preset ci` oraz `--preset sanitizers`.

## Podsumowanie

Fazę F2 można **zamknąć z uwagami**. Obie aplikacje są w repo, biblioteki bez `ara::` przechodzą 66 testów, para na Machine1 kończy się kodem 0 po SIGTERM, a platforma wznawia proces po awarii w około 1 s. Do zaliczenia nie brakuje kodu ani przebiegu bramki.

Żadne ustalenie nie jest blokujące. Jedno jest ważne przed obroną: macierz w `docs/test-traceability.md` nadal opisuje kontrakt 1.0 i nie ma w niej REQ-28, a wiersze integracyjne zostały przy słowie „planowane”, choć część tych przebiegów jest już w logach F2. Dwa ustalenia są drobne: brak linii copyright w jednym pliku CMake oraz tabela w `docs/status.md`, która nadal wygląda na otwarte zadanie.

Żadna poprawka nie wymaga zmiany zamrożonego kontraktu.

Trzy kroki przed F3:

1. Tester dopisuje REQ-28 do macierzy i rozdziela przebiegi już zrobione w F2 od pomiarów zostawionych na F3.
2. Integrator dodaje linię copyright w `config/fcw/cmake/FcwCapiApp.cmake`.
3. Tester przygotowuje odbiorcę pola DriverWarning. Bez niego nie da się zaliczyć REQ-20, REQ-21 i wartości początkowej.

## Werdykt

**Zamknąć z uwagami.**

## 1. Bramka F2

Ocena: **spełniona**. Źródłem są logi i komendy z tego przeglądu. Zdania w `docs/status.md` nie były werdyktem.

| Punkt | Ocena | Dowód |
|---|---|---|
| Biblioteki na hoście, `-Werror`, testy | 66/66, kod 0 | ten przegląd: preset `ci`, `FCW_WERROR=ON`, `FCW_WITH_CAPI=OFF`, „100% tests passed, 0 tests failed out of 66”, `CI_RC=0`. To samo dla `sanitizers`, `SAN_RC=0` |
| Styl w zestawie projektu | spełniony dla 54 plików | ten sam przebieg `ci`: `format-check: 54 plików, OK`, `cpplint: 54 plików, OK` |
| Aplikacje z CAPI i `-Werror` | zbudowane w kontenerze w F2 | flaga w `cmake/FcwCompilerSettings.cmake:66-67` i `cmake/FcwCapi.cmake:84`. Wczesny build wypisał `-Werror` przy obu exe (`f2-02_capi_main_project_apps.log:147` i `:150`). Późniejsze wdrożenia kończą się `[100%] Built target fcw_consumer` (`20261216T111540Z-Running/build.log:57`) i `Built target radar_provider` (`f2-16/20261216T111358Z-kill/build.log:56`) |
| Scenariusze z oczekiwanym wynikiem | 21 par | `data/scenarios/`: 21 plików `.csv` i 21 `.expected.csv`. W `invalid/` jest 12 złych plików i `index.csv` |
| Para startuje razem i po SIGTERM kończy kodem 0 | tak | `f2-18/20261216T102252Z-term/summary.txt`: 40 cykli PASS, kod 0, najdłuższe zamknięcie 267 ms, `WYNIK: PASS` w linii 45. To samo 40/40 w `f2-16/20261216T110532Z-term/summary.txt:45` |

`-fanalyzer` w dzisiejszym `ci` jest nieskuteczny w 6 jednostkach (limit pamięci albo czasu): `apps/fcw_consumer/main.cc`, `object_list_receiver.cc`, `warning_publisher.cc`, `apps/radar_provider/main.cc`, `object_list_host.cc`, `libs/scenario_reader/src/scenario_reader.cc`. `ci` przez to nie pada. Taką regułę ludzie przyjęli w D-030.

## 2. Zgodność kodu z kontraktem v1.1

Ocena: **spełniona dla REQ-01–REQ-28 w kodzie, który da się czytać bez kontenera**. Stałe aplikacji w `libs/fcw_core/include/fcw_core/constants.h` są takie same jak tabela w `docs/requirements.md:30-44`: 4,0 s, 3,0 s, 0,5 s, 0,1 m/s, 200 m, 50 m/s, jakość 50, 32 obiekty, cykl 50 ms, timeout 150 ms, 20 ms, zamknięcie 1000 ms, limit logu 1 s. `kRestartTimeoutMs` 2000 i `kRestartDelayMs` 1000 są stałymi platformy (`docs/requirements.md:45-46`). W kodzie aplikacji ich nie ma, zgodnie z REQ-28.

Sprawdzone reguły w kodzie:

- TTC: odległość podzielona przez prędkość zbliżania, brak TTC przy prędkości od −0,1 m/s w górę, przy odległości 0 i prędkości ≤ 0 czas wynosi 0 (`libs/fcw_core/src/ttc.cc:10-17`).
- Histereza wchodzi przy 3,0 i 4,0, schodzi przy 3,5 i 4,5, nie podnosi poziomu (`warning_logic.cc:35-47`). Brak TTC daje od razu `kNone` (`:40-41`), także z `kCollision`.
- Wybór: najmniejszy TTC, potem odległość, potem `id` (`warning_logic.cc:102-108`).
- Lista ponad 32 obiekty, stary znacznik czasu i lista z samymi złymi obiektami są odrzucane. Znacznik 0 jest legalny na pierwszej liście (`warning_logic.cc:76-81`, `:111-112`). Obiekt dalej niż 200 m jest poza zasięgiem i lista zostaje przyjęta (`object_validator.cc:15-32`).
- Provider przepisuje pola z pliku bez filtrowania (`apps/radar_provider/frame_conversion.cc:13-20`). `timestamp_ns` wstawia tuż przed `Send` z `SteadyClock` (`object_list_host.cc:49-52`).
- Termin ramki to początek plus numer razy 50 ms (`provider_app.cc:120-123`). Po ostatniej ramce usługa zostaje, nowych list nie ma (`:146-149`).
- Consumer przed `OfferService` woła `Update` z `kUnavailable` (`consumer_app.cc:228-234`). Szuka usługi przez `StartFindService` (`object_list_receiver.cc:61-69`). `Subscribe` dostaje 4 próbki: 150/50 + 1 (`:159-160`, `:203`).
- `kRunning` jest po `OfferService`: Provider w `provider_app.cc:158-163`, Consumer w `consumer_app.cc:234-240`. `kTerminating` nie występuje w `apps/radar_provider` ani `apps/fcw_consumer`.
- Błąd pliku jest przed `kRunning` (`apps/radar_provider/main.cc:60-64`). `--start-delay-ms` przyjmuje 0–600000 (`provider_app.h:25`, `provider_app.cc:32-46`).
- Przerwa 1 s i powrót automatu do `Initial` przed `Sync` są w `scripts/lib/fcw_sm_patch.py` (argumenty `--sleep 1 --early-start`). Skrypt dopisuje je do wdrożonego manifestu. Aplikacje nie dołączają `ara/sm/`.

## 3. Poprawność kodu

Ocena: **spełniona w przejrzanych ścieżkach**. Wątki, zamykanie i `Result` zgadzają się z decyzjami D-025, D-026, D-031, D-032 i D-038.

- Handler w wątku CAPI tylko ustawia znacznik i budzi pętlę (`object_list_receiver.cc:195-201`). TTC liczy pętla w `main` (`consumer_app.cc:110-119`).
- Listy są obsługiwane przed timeoutem (`consumer_app.cc:71-72`). To jest kolejność, która zostawia histerezę, gdy obie chwile padają na ten sam moment (D-025). Testy mają obie kolejności (`tests/warning_logic_test.cc`: `ProcessingAtDeadlineBeforeTimeoutKeepsCollision`, `TimeoutAtDeadlineBeforeProcessingResetsHysteresis`).
- Start logiki jest w degradacji (`warning_logic.h:54-55`). Pierwsza przyjęta lista z niej wychodzi. Timeout ustawia poprzedni poziom na `kNone` (`warning_logic.cc:135-137`), więc powrót idzie progami wejścia (REQ-07).
- `HasValue()` jest sprawdzane przed odczytem wartości w obu aplikacjach. `ThrowAsException` woła `ara::core::Abort`, a nie `throw` (`libs/fcw_error_domain/src/fcw_error_domain.cc:58-60`). W `apps/` i `libs/` nie ma `throw`, `try`, `catch`, `ValueOrThrow` ani `std::optional`.
- Po nieudanym `Initialize` proces kończy się kodem 1 i nie tworzy loggera (`apps/radar_provider/main.cc:86-89`, `apps/fcw_consumer/main.cc:44-48`). To jest wyjątek D-031.
- Po znalezieniu usługi szukanie jest zatrzymywane (`object_list_receiver.cc:99-102`). Przy zamykaniu, gdy usługa już była, `StopFindService` nie jest wołane (`:136-144`). Między `UnsetReceiveHandler` a `Unsubscribe` jest 150 ms (`:149-153`).
- Pusta kolejka `GetNewSamples` zwraca `kMaxSamplesReached` i kod to przyjmuje (`:128-131`). API: `UnsetReceiveHandler` w `com/.../proxy/event.h:296`. Destruktor `FindServiceHandle` nic nie zatrzymuje (`com/com/src/com/src/types.cpp:147`).
- SIGTERM tylko ustawia flagę. Pętla budzi się najpóźniej po 50 ms (`consumer_app.cc:18-19`, `provider_app.cc:101-110`). Zamknięcia w logu są krótsze niż 1000 ms (punkt 1).
- Ostrzeżenie o złym obiekcie i o odrzuconej liście jest najwyżej raz na 1 s (`rate_limited_log.cc:13`, `:46-47`). Teksty `Message()` są po polsku, bez znaków diakrytycznych (`fcw_error_domain.cc:15-52`).
- W `libs/fcw_core` i `libs/scenario_reader` nie ma `#include` z `ara/`.

`cpplint` i `clang-format --dry-run` z presetu `ci` przeszły. Osobnego przeglądu każdego wiersza wobec całego Google C++ Style Guide nie robiłem.

## 4. Testy i luki na F3

Ocena: **testy jednostkowe są wystarczające na bramkę F2. Macierz weryfikacji jest w tyle za kodem i za logami.** To jest AUD-15.

W `tests/` jest 66 testów: TTC, walidacja, histereza, timeout w obie strony D-025, `Expected` łącznie z przerwaniem przy złym odczycie, 24 testy czytnika scenariuszy. Preset `ci` i `sanitizers` zaliczyły 66/66 w tym przeglądzie.

Czego test jednostkowy świadomie nie robi, a F3 ma zrobić z prawdziwą parą i odbiorcą pola:

- REQ-20: 60 s, 99 % cykli, koniec pomiaru przy powrocie z `Update`.
- REQ-21: co najmniej 190 publikacji w 10 s, w pracy i w degradacji.
- REQ-24: spóźniony subskrybent i `Get` bieżącej wartości.
- Praca pod obciążeniem, awaria `emd` albo `smd`, zawieszony proces, który nadal żyje.

Przebiegi pary z F2 już pokrywają część wierszy, które macierz nadal nazywa „planowane”: czas do `kUnavailable` około 150–153 ms, obie kolejności startu, SIGTERM z kodem 0, zły plik z kodem 1. Szczegóły są w sekcji 5. Macierz tego nie rozdziela.

## 5. REQ-28, D-039 i obejście D-038

Ocena: **spełniona na logach z Machine1, bez obciążenia.**

Wznawianie. Patch wdrożonego manifestu wstawia 1 s przerwy i powrót `FcwSM` do `Initial` przed `Sync` (`f2-16/b-a-v5b-20261216T104831Z/steps.txt:4`). Pięć kolejnych SIGKILL Providera: nowy proces, partner bez zmian pid, `kRunning` po 1021–1024 ms (`b-a-v5b-.../ana.txt:22-26`). Zły plik: kolejne próby co 1003–1008 ms, kod 1, bez `kRunning`, a po `Off` procesy znikają (`b-e2-v5b-20261216T105322Z/ana.txt:22-31`, `steps.txt:8-12`).

Sześć awarii w jednym przebiegu, czasy od wpisu `emd` „Terminated” do „kRunning zgloszony” w `f2-16/odbior-20261216T111010Z/ara_loader.log`:

| Koniec | Czas do `kRunning` | Linie |
|---|---|---|
| Provider, sygnał 11 | 1021 ms | `:3779` → `:4232` |
| Consumer, sygnał 6 | 1022 ms | `:5781` → `:6137` |
| Provider, kod wyjścia 0 po SIGTERM spoza platformy | 1023 ms | `:6873` → `:7276` |
| Consumer, sygnał 9 | 1024 ms | `:8830` → `:9185` |
| Consumer, sygnał 11 | 1021 ms | `:9833` → `:10189` |
| Provider, sygnał 9 | 1023 ms | `:10836` → `:11270` |

Wszystkie są poniżej 2000 ms. Partner w `steps.txt` tego przebiegu zachowuje pid, dopóki awaria nie dotyczy jego. Degradacja po zniknięciu list jest 150–153 ms, a pierwsza lista nowego Providera jest około 3000 ms po jego `kRunning` (`f2-16/20261216T111358Z-kill/summary.txt:4-6`). To jest opóźnienie startu z D-021, doliczone do około 1 s wznowienia.

Sygnał 11 przy zamykaniu. Przed poprawką summary w `f2-13a/` mają FAIL, na przykład `20261216T095315Z-consumer-first/summary.txt:3` i `:8`. Po D-038: 55 zamknięć consumer-first (`f2-18/20261216T102057Z-consumer-first/summary.txt:59`), 5 katalogów restart po 2 oceny PASS i 40 cykli SIGTERM (`f2-18/20261216T102252Z-term/summary.txt:45`). W tych plikach nie ma „sygnal 11”. Kod czekania: `object_list_receiver.cc:38` i `:149-153`.

`Off` wysłane w trakcie 1 s przerwy potrafi zostać nadpisane: po SIGKILL Providera i równoczesnym zatrzymaniu oba procesy znów zgłosiły `kRunning` o 11:11:27.102 (`ara_loader.log:13720` i `:13729`), a Execution Manager zakończył się o 11:11:28.338 (`:14279`). Skrypt widział potem puste procesy (`steps.txt:16-18`). Osobnego drugiego `fcw_stop` w tym pliku kroków nie ma. D-039 mówi, że drugie żądanie działa. Tego powtórzenia jako osobnej komendy tu nie widać.

## 6. Repozytorium publiczne

Ocena: **spełniona, z jedną luką copyright.** AUD-16.

- Sekrety: `git log -S` dla `BEGIN PRIVATE KEY` i `AKIA` nic nie zwraca. `git grep` po wzorcu klucza PEM i `api_key` w bieżącym drzewie nic nie zwraca.
- Dane osobowe: nazwiska w linii copyright są wymagane przez D-012. Adres w `AGENTS.md:30` to `git@github.com:BeeJeeEss/fcw.git`, czyli adres repozytorium.
- Surowe Open ACC i logi uruchomień: w `git ls-files` nie ma `.log`, `.zip`, `.dmp` ani archiwów pomiarów. Pliki `data/scenarios/open_acc_*.csv` mają po kilka–kilkadziesiąt kilobajtów i nagłówek z DOI oraz licencją CC BY 4.0 (`open_acc_normal.csv:1-6`). To są wyprowadzone scenariusze, nie surowe archiwum.
- Historia: jeden autor commitów od `contract-v1.0`, konto `BeeJeeEss`. Katalogi w commitach F2 trzymają się właścicieli: F2-11 to `apps/radar_provider/` plus księgowość w `docs/`, F2-12 to `apps/fcw_consumer/` plus profile i `docs/`, F2-16 to `config/`, `scripts/` i skill, F2-18 to `apps/fcw_consumer/object_list_receiver.cc` i `docs/status.md`, F2-17 to dokumenty kontraktu i `AGENTS.md`.
- Copyright: skan `.h`, `.cc`, `.py`, `.sh`, `.cmake` i `CMakeLists.txt` znalazł jeden plik bez linii `Copyright 2026 Borys Strzeboński, Konrad Sawina`: `config/fcw/cmake/FcwCapiApp.cmake`.

## 7. Ustalenia F0 i F1

Ocena: **AUD-01–AUD-14 są zamknięte w plikach, których dotyczyły.** AUD-01–AUD-10 zostały zamknięte w przeglądzie F1 i ten kod ich nie otwiera. Niżej tylko cztery z F1.

| ID | Stan | Dowód |
|---|---|---|
| AUD-11 | zamknięte | Definicja znacznika to „zatwierdzone przy zamrożeniu (D-023)”: `docs/requirements.md:18`, `docs/architecture.md:17`. Stara nazwa zostaje w historii zmian, tak jak prosiła poprawka. |
| AUD-12 | zamknięte co do skutku | Tabela katalogów obejmuje `libs/scenario_reader/` i `libs/fcw_error_domain/` (`docs/ai/agents/README.md:12-13`). Zdanie w `:5` mówi, że przy rozbieżności obowiązuje `AGENTS.md` i nazwy `timestamp_ns`, `quality_pct`. Stary tekst profilu w `developer_provider.md:6` nadal wymienia tylko `apps/radar_provider/`. README mówi wprost, że ten tekst nie rozstrzyga. |
| AUD-13 | zamknięte w punktach z F1 | F1-09 jest „zrobione, przyjęte” (`docs/status.md:119`). D-024 zamyka właściciela wdrożenia (`:122`). Została inna tabela, która nadal brzmi jak praca otwarta. To jest AUD-17, nie powrót AUD-13. |
| AUD-14 | zamknięte | Pytanie 2 w `docs/learning.md:135` ma odpowiedź: jakość 30 % odrzuca listę i zostawia `kPreliminary`, a po 150 ms bez dobrej listy jest `kUnavailable`. |

## 8. `docs/learning.md`, sekcja F2

Ocena: **wyjaśnienia, numery linii i odpowiedzi się zgadzają z kodem.**

| Cytat w nauce | Co jest w pliku |
|---|---|
| `apps/radar_provider/main.cc:60-64` | wczytanie całego pliku przed `kRunning` |
| `provider_app.cc:119-129` | termin ramki od początku i `Send` |
| `object_list_receiver.cc:109-134` | pobranie list, `kMaxSamplesReached` |
| `warning_logic.cc:73-127` | `ProcessList` |
| `consumer_app.cc:124-142` | publikacja przed wpisem do logu |
| `consumer_app.cc:66-75` | pętla: czekanie, połączenie, listy, timeout |
| `warning_logic.cc:35-48` | progi 3,0 / 4,0 i 3,5 / 4,5 |
| `object_list_receiver.cc:149-153` | 150 ms między zdjęciem handlera a `Unsubscribe` |
| `object_list_receiver.cc:195-201` | handler tylko budzi pętlę |

Odpowiedzi w „Sprawdź się”: przy poprzednim `kCollision` i TTC 3,6 s wychodzi `kPreliminary` (powyżej 3,5 i poniżej 4,5). Spóźniona o 10 ms ramka nie przesuwa następnego terminu (`provider_app.cc:120-123`). Po awarii Providera kierowca dostaje `kUnavailable` po 150–200 ms, a nadawanie wraca po około 1 s wznowienia i 3 s opóźnienia startu. Czekanie 150 ms przy zamykaniu zależy od czasu. Zły wiersz daje wpis Error przy kolejnych próbach co około 1 s (`ana.txt` złego pliku, sekcja 5). Zielone testy jednostkowe nie zastępują pary na Machine1.

Pytanie 1 nie ma odpowiedzi w nawiasie. Odpowiedź jest w punkcie 2 tej samej sekcji: handler nie liczy TTC, bo robi to `main`.

Zdanie o 2643 ramkach i 0 różnicach jest opisem wcześniejszego porównania. Późniejsze porównanie czytników na dziesiątkach tysięcy plików jest w `docs/status.md`, nie w tej sekcji. Liczba 2643 nie jest zaprzeczeniem tamtego przebiegu.

## 9. Dokumentacja użycia AI

Ocena: **spełniona**.

- Zlecenia F2 są w `docs/ai/prompts.md`: M-034 (F2-01) przez M-063 (ten przegląd). Wiersze M-034…M-063 są na liniach 977–1706.
- Decyzje D-024…D-040 są w `docs/decisions.md`, z alternatywą i tym, kto zatwierdził. D-040 to zgoda ludzi na REQ-28, 2000 ms i 1000 ms.
- Źródła i skill CAPI są tam, gdzie w F1: `docs/ai/sources.md` i `.claude/skills/capi-integration/SKILL.md`. F2-16 dopisało do skilla opis wznawiania (commit `4c1efed`).
- `AGENTS.md` wskazuje kontrakt v1.1 i zostawia `model/` przy v1.0.1 oraz ARXML przy v1.0. To się zgadza z D-040: liczby usług i format pliku się nie zmieniły.

## Ustalenia

| ID | Waga | Dowód | Właściciel | Proponowana poprawka | Zamrożony kontrakt |
|---|---|---|---|---|---|
| AUD-15 | ważne | `docs/test-traceability.md:3` nadal mówi „Kontrakt 1.0”. Tabela kończy się na REQ-27 (`:47`). REQ-28 nie ma wiersza. REQ-14, REQ-15, REQ-23, REQ-26 i REQ-27 w kolumnie integracji są „planowane” (`:26-47`), a logi F2 mają już czas degradacji, obie kolejności startu, SIGTERM z kodem 0 i zły plik z kodem 1 (sekcja 5) | Tester | Zostawić progi bez zmian. Dopisać REQ-28 i przy każdym wierszu napisać, co zaliczyły logi F2, a co zostaje na F3: odbiorca DriverWarning, 60 s, obciążenie | nie |
| AUD-16 | drobne | `config/fcw/cmake/FcwCapiApp.cmake` ma 72 linie i w nagłówku nie ma `Copyright 2026 Borys Strzeboński, Konrad Sawina`. Skan pozostałych `.h`, `.cc`, `.py`, `.sh`, `.cmake` i `CMakeLists.txt` tej luki nie znalazł | Integrator CAPI | Dopisać tę samą linię copyright co w `cmake/FcwCapi.cmake` | nie |
| AUD-17 | drobne | `docs/status.md:99-103` to tabela „Zadania zaplanowane” z jednym wierszem: EXIT-TIMEOUT większy niż 1 s. Manifesty mają już `EXIT-TIMEOUT-VALUE` 2.0 (`config/fcw/model/machine1/radar_provider_deployment.arxml:76`, `fcw_consumer_deployment.arxml:58`) | Orkiestrator | Przenieść wiersz do historii albo oznaczyć go jako zrobione | nie |

## Czego nie sprawdzono

- Kontenera CAPI nie uruchamiano. Build aplikacji z `-Werror` jest wzięty z logów F2 i z plików CMake, nie z nowego przebiegu w kontenerze.
- Nie mierzono 60 s pod obciążeniem ani awarii procesów `emd` i `smd`. REQ-28 sam te przypadki wyłącza.
- Nie było odbiorcy pola DriverWarning, więc REQ-20, licznik REQ-21 i spóźniony `Get` nie mają nowego pomiaru. Zostają na F3.
- Nie powtarzano porównania 2643 ramek ani późniejszego porównania czytników. W tym przeglądzie uruchomione zostały testy z presetów, nie skrypt porównawczy.
- SIGTERM w pierwszych 50 ms po zgłoszeniu usługi, zanim `TryConnect` zdąży wołać `StopFindService` (`kFindSettleNs` w `object_list_receiver.cc:37`), nie ma osobnego przebiegu. Próby SIGTERM w `f2-18` są 54–148 ms po znalezieniu, a wpis „znaleziono” jest już po `StopFindService`.
- W przebiegu `odbior-20261216T111010Z` nie ma drugiej, osobnej komendy `fcw_stop` po nadpisaniu pierwszego `Off`. Maszyna i tak się zakończyła.
- Treści ISO 15623 i PDF Euro NCAP nie otwierano. Sprawdzona jest zgodność wzoru i progów z kontraktem v1.1 oraz z kodem.

## Ryzyka na F3

- Obejście D-038 jest czasowe. Odpowiedź CAPI później niż po 150 ms może znów skończyć Consumera sygnałem 11. Pod obciążeniem tego nie sprawdzono. `docs/learning.md` mówi o tym wprost.
- Preset `sanitizers` buduje biblioteki bez CAPI. Sześć plików aplikacji i czytnik scenariuszy mają nieskuteczny `-fanalyzer` (sekcja 1). Błąd pamięci w tych plikach wyjdzie na parze, nie w `ci`.
- Priorytet 12 przy `SCHED_OTHER` to niższy czas procesora niż przy nice 0. Przy pomiarze REQ-20 pod obciążeniem warto to mieć w protokole (`docs/status.md`, notatka o nice).
- `Off` w ciągu 1 s po awarii może zostać nadpisane przez wznowienie (sekcja 5). Test F3, który zatrzymuje system tuż po sygnale, potrzebuje drugiego żądania.
- Praca z jedną aplikacją po awarii uruchamia obie. REQ-28 tak stanowi. Scenariusz testowy z samym Providerem albo samym Consumerem nie może traktować powrotu drugiej aplikacji jako błędu wznawiania.

## Pytania na obronę

Krótkie odpowiedzi z kodu F2 i z logów Machine1. To jest materiał na rozmowę.

1. **Gdzie jest `ReportExecutionState(kRunning)` i dlaczego dopiero po `OfferService`?** Provider: `provider_app.cc:158-170`, po udanym `Offer`. Consumer: `consumer_app.cc:228-244`, najpierw `Update(kUnavailable)`, potem `Offer`, potem `kRunning`. Bez `Update` field zwraca `kFieldValueIsNotValid` (REQ-24). API: `execution_client.h`, `ReportExecutionState`.
2. **Jak Consumer znajduje usługę?** `ObjectListProxy::StartFindService` (`object_list_receiver.cc:61-69`). Po zgłoszeniu czeka jeden cykl i woła `StopFindService` (`:96-102`). Przy zamykaniu, gdy usługa już była, `StopFindService` nie jest wołane (`:136-144`), bo w F1-09 równoczesne zamknięcie potrafiło się zakleszczyć z wątkiem CAPI.
3. **Co się dzieje, gdy Provider przestaje działać?** Consumer po 150 ms od ostatniej przyjętej listy publikuje `kUnavailable` (`warning_logic.cc:129-138`, logi 150–153 ms). Platforma uruchamia Providera ponownie. Nowy proces zgłasza `kRunning` po około 1021–1024 ms (tabela w sekcji 5). Nadawanie list zaczyna się dopiero po 3000 ms opóźnienia startu (`object_list_host` nie, opóźnienie jest w `PlayScenario`). Kierowca widzi przerwę rzędu 4 s.
4. **Skąd biorą się manifesty wznawiania?** ARXML grupy jest w `config/fcw/model/machine1/`. Generator `ara-gen` nie przenosi powrotu automatu do `Initial`. `scripts/fcw_deploy.sh` dopisuje przerwę 1 s i ten powrót do wdrożonego JSON przez `scripts/lib/fcw_sm_patch.py`. Aplikacje tego kodu nie mają.
5. **Dlaczego po zewnętrznym SIGTERM Provider kończy kodem 0, a platforma i tak go wznawia?** Handler SIGTERM ustawia flagę, a proces wychodzi kodem 0 (`apps/radar_provider/main.cc:27`, `:80`). Dla platformy to i tak koniec, o który ona nie prosiła (REQ-28). W logu: `Terminated with exit code { 0 }` o 11:10:45.658 i nowe `kRunning` o 11:10:46.681 (`odbior-.../ara_loader.log:6873` i `:7276`).
6. **Po co jest 150 ms przy zamykaniu Consumera?** Między `UnsetReceiveHandler` a `Unsubscribe` (`object_list_receiver.cc:149-153`). Wcześniej odpowiedź Providera przychodziła po skasowaniu subskrypcji i proces dostawał sygnał 11 (`f2-13a/.../summary.txt:3`). Po zmianie 40 i 55 zamknięć ma kod 0. To czekanie, a nie poprawka CAPI. Przy odpowiedzi późniejszej niż 150 ms objaw może wrócić.
7. **Provider spóźnił jedną ramkę o 10 ms. Kiedy wyśle następną?** W jej terminie liczonym od startu odtwarzania: początek + numer ramki × 50 ms (`provider_app.cc:120-123`). Opóźnienie nie dodaje się do kolejnych ramek.
8. **Było `kCollision`, TTC urosło do 3,6 s. Jaki poziom?** `kPreliminary`. Próg zejścia z kolizji to 3,5 s, próg zejścia ze wstępnego to 4,5 s (`warning_logic.cc:37-47`). Przy 3,4 s zostałoby `kCollision`.
9. **Dlaczego `fcw_core` nie include’uje `ara/` i nie rzuca wyjątków?** Testy na hoście mają działać bez kontenera (REQ-18). Błąd wraca jako `Expected`. Odczyt bez `HasValue()` przerywa program także przy `NDEBUG` (D-026, `tests/expected_test.cc`). W aplikacjach ten sam błąd staje się `ara::core::Result` i wpisem `ara::log`.
10. **`GetNewSamples` na pustej kolejce zwraca błąd. Czy to awaria?** Nie. To `kMaxSamplesReached` i kod idzie dalej (`object_list_receiver.cc:128-131`). Inny błąd jest logowany, najwyżej raz na sekundę.
11. **Gdzie jest limit 32 obiektów, skoro `ara::com` przyjmuje 33?** W `fcw_core`, nie w ARXML. Lista 33 jest odrzucana w całości (`warning_logic.cc:76-77`, REQ-12). Provider i tak ją wyśle, jeśli jest w pliku (REQ-13).
12. **Pierwsza lista ma `timestamp_ns` równe 0. Czy zostanie odrzucona?** Nie. Porównanie ze znacznikiem poprzedniej listy włącza się dopiero po pierwszej przyjętej (`warning_logic.cc:79-80`). Kolejna lista z tym samym albo mniejszym znacznikiem jest odrzucana i nie rusza licznika timeoutu.
13. **Dlaczego `Subscribe` dostaje 4, a nie 1?** Tyle list może przyjść, zanim timeout 150 ms uzna dane za nieaktualne: trzy okresy po 50 ms plus jedna (`object_list_receiver.cc:159-160`).
14. **Co chroni przed pętlą restartów przy złym pliku?** Platforma czeka 1 s (`kRestartDelayMs`) i próbuje bez limitu, aż ktoś wyśle `Off` (D-039, D-040). W logu złego pliku kolejne starty są co około 1,0–1,1 s i każdy kończy się kodem 1, zanim aplikacja zgłosi `kRunning`.
15. **Który wątek liczy TTC?** Wątek `main`. Handler CAPI tylko budzi pętlę (`object_list_receiver.cc:195-201`). Dzięki temu logika nie dzieli mutexa z poziomem ostrzeżenia, a timeout działa także wtedy, gdy Provider milczy i handler w ogóle nie przyjdzie.

---

# Audyt F3 (końcowy)

Data przeglądu: 2026-12-16. Gałąź `master`, commit `87cdcb9`, drzewo czyste przed przeglądem. Logi: `~/OpenBot/Shared/fcw_logs/f3/`. Zlecenie: M-081 (`docs/ai/prompts.md:2119-2148`).

Co uruchomiono (zgodnie z prośbą o oszczędzanie procesora):

- Raz `export PATH=~/OpenBot/Shared/fcw_tools/venv/bin:$PATH; flock build/container.lock cmake --workflow --preset ci`. Wynik: **exit 0**, `100% tests passed, 0 tests failed out of 68`, `no-skipped-tests: 68 testów, nieudanych: 0, pominiętych: 0`, `format-check` i `cpplint` 55 plików OK, `no-exceptions` 49 plików OK, clang-tidy 22 jednostki (9 hosta, 13 z CAPI, w tym `tests/integration/receiver.cc`), 0 nieudanych, `-fanalyzer` 16 jednostek, 10 skutecznych, 6 nieskutecznych, 76 wierszy `warning:`.
- Skrypty oceny z repo i z katalogów `analysis/` na istniejących logach F3-06, F3-08, F3-09 i F3-15. Wyniki szły do `/tmp`. `eval28.sh` kasuje swój katalog `extract/`, więc uruchomiłem kopię z innym katalogiem roboczym. Katalogów z dowodami nie zmieniałem.
- Nie uruchamiano: Machine1, kontenera CAPI, presetu `sanitizers`, przebiegów na żywo.

## Podsumowanie

Fazę F3 i projekt można **zamknąć z uwagami**. Wszystkie 28 wymagań jest zaliczonych, a każdy wynik integracyjny, który sprawdziłem, wychodzi tak samo z zapisanych logów i opisanych komend. Liczby w README, architekturze i macierzy zgadzają się z tymi wynikami. `ci` przechodzi 68/68.

Nie ma ustaleń blokujących. Trzy są ważne:

1. **Zawieszony odbiorca testowy (AUD-20).** Odbiorca stoi w `StopFindService`, gdy dwie usługi zgłoszą się w odstępie kilku milisekund. Nie fałszuje wyników, bo przebieg kończy się wtedy kodem 1 i nie trafia do dowodów. Nie jest jednak opisany jako znane ograniczenie, a może zepsuć pokaz podglądu na obronie.
2. **Zakres F3-15 za wąski (AUD-21).** Ten sam skrypt i ta sama reguła z F3-15, użyte na `config/` i `tests/integration/model/`, dają 8 plików ARXML, które są przeróbkami przykładów CAPI. Żaden z nich nie ma nagłówka AUTOSAR, a `LICENSE` mówi o 40 plikach tylko w `apps/f0_smoke/` i `apps/f1_contract_probe/`.
3. **Luki w `docs/ai/prompts.md` (AUD-22).** Brakuje zleceń F3-11a, F3-11b, F3-14 i F3-15 oraz wiadomości ludzi z decyzjami F3 (D-046–D-052).

Dwa ustalenia są drobne: nagłówek macierzy (AUD-18) i nieaktualna liczba skryptów w raporcie analizy (AUD-19).

**Zamrożony kontrakt:** żadna poprawka go nie wymaga. Pliki ARXML z AUD-21 nie należą do tagu `contract-v1.0` (`git ls-tree -r contract-v1.0`). Pliki kontraktu `config/someip/fcw_someip_deployments.arxml`, `config/machine1/fcw_someip_instances.arxml`, `model/fcw_service_interfaces.arxml` i `model/fcw_types.arxml` są według reguły F3-15 poniżej progu przeróbki.

## Werdykt

**Zamknąć z uwagami.**

## 1. Test integracyjny: dowody i powtarzalność

Ocena: **spełniony.** Każde z REQ-01–REQ-28 ma w `docs/test-traceability.md:34-69` stan „zaliczone w F2” albo „zaliczone w F3”. Żaden wiersz tabeli nie ma innego stanu. Wyniki F3 powtórzyłem z zapisanych logów:

| Dowód | Komenda (z macierzy albo `analysis/`) | Wynik powtórzenia |
|---|---|---|
| F3-06: REQ-19, 20, 21, 14, 24 i inne | wszystkie wywołania `evaluate.py` z `f3-06/analysis/results.txt`, skrypty z bieżącego repo | każde rc 0, wiersze PASS/FAIL identyczne z zapisanymi |
| F3-06: REQ-25 | `measure.py repeated_invalid …/20261216T134411Z-Running`, `measure.py every_third_invalid …/20261216T134821Z-Running` | identyczne: INCONCLUSIVE ze znacznika logu i PASS. Macierz tak to opisuje |
| F3-08: REQ-25 | `f3-08/analysis/warn_rate.py` na obu `ara_loader.log` | najmniejszy odstęp 1000,053963 ms i 1048,803360 ms, PASS |
| F3-08: obiekt poza zasięgiem | `out_of_range.py f3-08/20261216T135834Z-Running` | 200/200 list przyjętych, 0 Warn dla 380 obiektów poza zasięgiem, kontrola NaN 1, PASS |
| F3-09: REQ-28, 24, 13, 27 | `bash ../fcw_logs/f3/f3-09/analysis/eval28.sh` (kopia z innym katalogiem `extract/`) | 33 wiersze. Extract taki sam jak zapisany, wszystkie rc 0, PASS, sondy kod 0. Kolumny 1–3 i 5–7 identyczne z `eval28.txt`. Wznowienia 688,204–1248 ms |
| F3-09: późny odbiorca, odrzucone listy, obciążenie | `late.py`, `rejected_rate.py`, `load_period.py` | `kCollision` PASS; 1049,132–1050,905 ms PASS; 449 list, 47,157–52,730 ms, 0 poza 40–60 ms |

Liczby się zgadzają:

- `README.md:134-140`: REQ-19 47,976/52,015 ms, REQ-20 2,644 ms, REQ-21 199, REQ-14 150,108–150,431 ms, REQ-28 33 wznowienia w 688–1248 ms.
- Architektura 4.6: te same 33 wznowienia. 57–98 ms do pierwszej listy jest w `f2-16/*/ana.txt`.
- `README.md:146` (D-045): 47,157–52,730 ms, tak samo jak `load_period.py`.

Uwaga bez wagi: `f3-06/analysis/revision.txt` mówi, że pomiar F3-06 zrobiono na `543a8e3` ze zmienionymi, niezacommitowanymi wersjami `evaluate.py` i `extract_logs.py`. Wersje z `87cdcb9` dają te same wyniki, więc dowód jest powtarzalny.

Drobna niezgodność: nagłówek macierzy wymienia zadania „F2-07, F2-08, F2-20, F3-06 i F3-08” (`docs/test-traceability.md:3`). Brakuje F3-09, a z niego pochodzą zaliczenia REQ-13, 24, 27 i 28 (`:213`). To AUD-18.

## 2. Analiza statyczna (F3-12)

Ocena: **spełniona.** Liczby w `reports/static-analysis.md:8-12`, `:227-233` i `:297-302` są takie same jak w `fcw_logs/f3/f3-12/ci.log` i w moim przebiegu `ci`:

- 68 testów;
- 55 plików dla `format-check` i `cpplint`;
- 49 dla `no-exceptions`;
- 22 jednostki clang-tidy, 0 nieudanych;
- `-fanalyzer`: 16 jednostek, 10 skutecznych, 6 nieskutecznych;
- 76 ostrzeżeń.

`sanitizers.log` z F3-12 ma 68/68 i 0 pominiętych.

Pominięcia mają uzasadnienie:

- **6 nieskutecznych jednostek `-fanalyzer`.** Uzasadnia je D-017 i D-030. Lista z przyczynami jest w `:307-316`, a log wymienia te pliki z nazwy.
- **76 ostrzeżeń `use-of-uninitialized-value`.** Uzasadnia je D-018. Raport mówi uczciwie, że to ocena z czytania kodu, bez MSan ani Valgrind (`:335-342`).
- **`receiver.cc` bez `-fanalyzer`.** Pada na limicie pamięci; clang-tidy go sprawdza (D-043).
- **Skrypty bez analizy.** Tak przyjęto w D-043.

Nieaktualne jest jedno zdanie: `:364` mówi o 16 plikach `.py` i 17 `.sh`. Dziś `git ls-files` daje 22 i 22: F3-06–F3-13 dodały m.in. `fcw_live_view.py`, `fcw_clock.py`, `fcw_live.sh`, `fcw_probe_run.sh`. Do tego 21 testów `scripts/lib/fcw_live_view_test.py` nie jest w CTest (`tests/CMakeLists.txt` ma tylko `evaluate_test.py` i `extract_logs_test.py`). To AUD-19.

## 3. Dokumentacja

Ocena: **spełniona, z jedną luką w znanych ograniczeniach (AUD-20).**

- **README, komendy.** Każdy skrypt wymieniony w `README.md`, `config/README.md`, architekturze i macierzy istnieje. Presety `debug`, `sanitizers` i `ci` są w `CMakePresets.json`. Wymagania wstępne (`:33-34`) rozdzielają host i CAPI, a `CAPI_ROOT_HOST` jest opisany.
- **README, znane ograniczenia** (`:146-153`) mają D-045 z liczbami zgodnymi z logiem, D-038, D-039, mylenie usług przez FindService, IAM, D-042 i D-017/D-030. D-051 (5–10 s) jest w `:111`. Brakuje zawieszania odbiorcy testowego (punkt 4).
- **Architektura 1.1.1 a kod.**
  - Tabela plików 2.3 odpowiada `apps/` i `libs/`.
  - Schemat zamykania 4.5 zgadza się z `object_list_receiver.cc:136-155` (zdjęcie handlera, 150 ms `kUnsubscribeGraceMs` z `:38`, `Unsubscribe`) i z `consumer_app.cc:259-266`.
  - Start w 4.1 zgadza się z `consumer_app.cc:239-256`: `Publish(kUnavailable)`, `Offer`, `kRunning`.
  - Odwołania API z sekcji 9 sprawdziłem w nagłówkach `~/merit/capi`: `execution_client.h:173`, `proxy.h:311/496/521`, `event.h:209/221/254/296/418`, `field.h:436/762`, `skeleton.h:348/407/432`, `skeleton/event.h:342`, `skeleton/field.h:658`, `logger_api.h:88`, `initialization.h:67/165`. Wszystkie wskazują właściwe deklaracje.
- **`config/README.md`.** Ma poprawiony wzorzec `SOURCES` z `object_list_host.cc`, opcję `--stop-file`, odbiorcę testowego po F3-09 i sekcję „Podgląd na żywo”, zgodne ze skryptami.
- **Cytaty kodu w macierzy** (`apps/radar_provider/main.cc:87-97`, `apps/fcw_consumer/main.cc:45-54`, `consumer_app.cc:124-142`) wskazują opisane miejsca.

## 4. Podgląd na żywo (F3-13) i zawieszony odbiorca

Ocena: **D-046 dotrzymane. Objaw nie podważa wiarygodności testów integracyjnych, ale nie jest opisany (AUD-20).**

**D-046.** Commit `d630340` zmienia tylko te pliki:

- `scripts/fcw_live.sh`, `fcw_log_color.sh`, `lib/fcw_live_common.sh`, `lib/fcw_live_view.py`, `lib/fcw_live_view_test.py`;
- `scripts/fcw_probe_run.sh`: nowa, opcjonalna `--stop-file`. Bez niej zostaje dawne `sleep_until`;
- `config/README.md`, skill i `docs/status.md`.

Nie zmienia `apps/`, `libs/`, `model/` ani żadnego ARXML. Zwykłe wdrożenie jest bez odbiorcy: odbiorca dochodzi tylko z `--test-receiver` (`scripts/fcw_deploy.sh:38`, `:198`). Przebieg zaliczeniowy `f3-13/20261216T151805Z-Running-live/` ma `screen.txt`, `live.log`, `steps.txt` i `cpu_sigint.txt`. `checks/replay_dump.txt` ma 242 identyczne wiersze, a `checks/unit_tests.txt` 21 OK.

**Objaw** `f3-13/proby/20261216T150940Z-Running-live-odbiorca-zawieszony/`:

- `capture.csv` ma tylko nagłówek i `capture_start`.
- `ara_loader.log:2469`: odbiorca zgłosił `kRunning` o 15:09:05.177.
- `:2972`: usługa 3102 (DriverWarning) dostępna o 05.359. `:3067`: usługa 3101 (ObjectList) o 05.363, czyli w odwrotnej kolejności niż w udanych próbach.
- Po tym nie ma już żadnego wpisu FCWT: ani `nsi_service_release`, ani `request … version(1, 0)`, ani `subscribe`. Dla porównania w `…151053Z-Running-live/ara_loader.log:2992`, `:3062` i `:3133` jest 3101, potem 3102, a potem `release`, czyli `StopFindService`.
- `:6762`: EMD zgłasza Exit Timeout, `:6771`: SIGKILL.
- `probe_stop.txt`: `force_kill=yes`. `stop.txt`: Provider i Consumer kończą kodem 0. `steps.txt:11-13`: kod przebiegu 1.

**Mechanizm, z dużym prawdopodobieństwem.** Odbiorca czeka po zgłoszeniu usługi tylko jedno okrążenie pętli, czyli `kPollPeriod` 2 ms (`tests/integration/receiver.cc:39`, `:150-158`), i woła `StopFindService` (`:195-197`). Wyszukiwanie DriverWarning widzi też ObjectList, bo CAPI porównuje tylko wersję (`:159-161`). Drugie zgłoszenie przyszło po 4 ms. `StopFindService` wołany w trakcie obsługi zgłoszenia przez wątek CAPI to znane zakleszczenie z F1-09. Consumer chroni się przed nim przerwą 50 ms (`kFindSettleNs`, `apps/fcw_consumer/object_list_receiver.cc:34-37`, `:96-99`). Odbiorca takiej przerwy nie ma. Nie sprawdzałem tego debuggerem: to wniosek z braku wpisu `release` i z kolejności w logu.

**Wpływ na wiarygodność testów:**

- **Brak fałszywego PASS.** Zawieszenie widać od razu: pusty `capture.csv`, Exit Timeout i kod przebiegu 1. Po F3-09 kod odbiorcy różny od 0 to błąd przebiegu (`config/README.md`, „Odbiorca testowy po F3-09”). Taki przebieg nie może dać PASS.
- **Żaden przebieg dowodowy nie jest dotknięty.** W 91 plikach `probe_stop.txt` w `fcw_logs/f3/` jest jeden `force_kill=yes`, właśnie ten. Wcześniejsze nieczyste wyjścia odbiorcy (F3-06, F3-07) to znany błąd sprzed F3-09, opisany w macierzy (`:178`). Wszystkie 33 przebiegi `eval28` mają sondy z kodem 0.
- **Para FCW działała poprawnie** (`stop.txt`: kody 0, 96 ms i 260 ms).

Skutek dotyczy więc powtarzalności: mniej więcej 1 na 7 prób trzeba powtórzyć. Dotyczy też pokazu: podgląd przez cały przebieg pokaże „brak danych”. Tego nie ma w README, `tests/integration/README.md` ani w `config/README.md`.

## 5. Licencje (D-048, D-052)

Ocena: **spełnione dla zakresu F3-15. Zakres był za wąski (AUD-21).**

- **`LICENSE`.** MIT z linią `Copyright (c) 2026 Borys Strzeboński, Konrad Sawina` (`:3`). Sekcja „Material not covered by the MIT License” obejmuje pliki CAPI (`:24-34`) i Open ACC na CC BY 4.0 (`:36-40`).
- **40 przeróbek z `fcw_logs/f3/f3-15/klasyfikacja.md`.** Wszystkie mają w pierwszych 25 wierszach oryginalny „Disclaimer” AUTOSAR (sprawdzone skryptem, 40/40). Żaden plik „własny” go nie ma. Jedyne inne trafienie „AUTOSAR” w `f0_iam_grants.arxml` to znacznik główny XML.
- **Copyright.** Każdy `.h`, `.cc`, `.py`, `.sh`, `.cmake` i `CMakeLists.txt` w repo ma linię D-012 albo nagłówek AUTOSAR.
- **CC BY 4.0.** Każdy z 4 plików `data/scenarios/open_acc_*.csv` ma w wierszach 4–6 źródło z DOI 10.2905/JRC.KMH3D00, licencję z linkiem i opis przekształceń. To samo jest w `data/scenarios/README.md:57-60`, `README.md:157` i `docs/ai/sources.md:13`.
- **Luka.** Skrypt F3-15 (`fcw_logs/f3/f3-15/f3-15_compare.py`) z tą samą regułą (≥ 50 % naszego kodu albo ≥ 50 % kodu wzorca), uruchomiony na `config/`, `model/`, `tests/integration/model/`, `apps/radar_provider/` i `apps/fcw_consumer/`, daje 8 przeróbek spoza zakresu F3-15. Pięć jest bez żadnego nagłówka licencyjnego, trzy mają linię copyright MIT. Szczegóły w AUD-21.
- **Ryzyko formalne D-052 zostaje.** Warunki CAPI pozwalają powielać materiał tylko bez zmian. To decyzja ludzi, nie ustalenie audytu.

## 6. Repo publiczne (D-016, D-050)

Ocena: **spełniona.**

- **Sekrety.** `git log --all -p` dla dodanych wierszy z wzorcami kluczy PEM, `AKIA…`, `ghp_`, `github_pat_`, `sk-…`, `xox[bp]-` i `api_key = "…"`: jedyne trafienie to zdanie w tym raporcie (F2). `password|token|secret` z przypisaniem: tylko nazwy parametrów `token` w Pythonie.
- **Dane osobowe.** W całej historii (106 commitów) autor i committer to jedno konto `BeeJeeEss`. Jedyne adresy e-mail w treści to adres autora commitów i `git@github.com`. Poza tym w repo są tylko nazwiska autorów w linii copyright (D-012).
- **Surowe Open ACC i logi.** W 294 ścieżkach z całej historii (`git log --all --name-only`) nie ma `.log`, `.dlt`, archiwów, `capture.csv` ani `fcw_logs`. Pliki z danymi w historii to tylko `data/scenarios/` (syntetyczne i 4 wyprowadzone `open_acc_*`, najwyżej 1206 wierszy) oraz `stub_scenario.csv`. Logi przebiegów są poza repo (`~/OpenBot/Shared/fcw_logs`).

## 7. Uwagi z audytów F0–F2

Ocena: **AUD-01–AUD-17 zamknięte.** AUD-01–AUD-14 były zamknięte w F2-19 (sekcja 7 audytu F2) i nic w F3 ich nie otwiera.

| ID | Stan | Dowód |
|---|---|---|
| AUD-15 | zamknięte | Macierz ma kontrakt v1.1 (`docs/test-traceability.md:3`), wiersz REQ-28 i stan każdego wiersza. F2-20 przyjęte (`docs/status.md:65`) |
| AUD-16 | zamknięte | `config/fcw/cmake/FcwCapiApp.cmake:1` ma linię copyright. F2-21 przyjęte (`docs/status.md:66`) |
| AUD-17 | zamknięte | Tabela w `docs/status.md` ma tytuł „wykonane” i notkę o F2-01. Wiersz F2 w `:31` wymienia AUD-15, 16 i 17 jako poprawione |

## 8. Dokumentacja użycia AI

Ocena: **w większości spełniona. Luki w zapisie zleceń i decyzji ludzi z F3 (AUD-22).**

- **Zlecenia.** `docs/ai/prompts.md` ma zlecenia F3 jako M-066–M-081 (`:1781-2148`): F3-01, 02, 02a, 03, 04, 05, 05a, 06, 07, 08, 09, 10, 11, 12, 13 i 16. Plik deklaruje „pełną treść każdej wiadomości wysłanej przez Orkiestratora” i wiadomości ludzi (`:3`), a README linkuje go jako „Wszystkie zlecenia” (`README.md:168`). Mimo to:
  - nie ma wpisów M- dla F3-11a, F3-11b, F3-14 i F3-15, choć są w `docs/status.md:24-26` i w commitach `c154bd2`, `0b15c55`, `bb67781`, `eec203a`;
  - F3-11b nie ma nawet wiersza w tabeli statusu;
  - ostatni wpis ludzi to P-014 (`:1680`), a decyzje D-046–D-052 są decyzjami ludzi.
- **Decyzje.** D-041–D-052 są w `docs/decisions.md:47-58`, z alternatywą, uzasadnieniem i zatwierdzającym. D-049 jest jawnie odwołane przez D-050.
- **Źródła.** `docs/ai/sources.md` ma Open ACC z DOI, licencją i opisem przekształceń (`:13`). F3 nie dodało nowych źródeł.
- **Profile.** Profile agentów są w `docs/ai/agents/`.
- `docs/learning.md`, sekcja F3: zgodnie z M-081 nie oceniano.

## Ustalenia

| ID | Waga | Dowód | Właściciel | Proponowana poprawka | Zamrożony kontrakt |
|---|---|---|---|---|---|
| AUD-18 | drobne | `docs/test-traceability.md:3` wymienia zadania „F2-07, F2-08, F2-20, F3-06 i F3-08”. Sekcja `:213` „Wyniki F3-09” zalicza REQ-13, 24, 27 i 28, a F3-14 zmieniło liczbę testów (`:22-23`) | Tester | Dopisać F3-09 i F3-14 do nagłówka | nie |
| AUD-19 | drobne | `reports/static-analysis.md:364` mówi o 16 `.py` i 17 `.sh`. `git ls-files '*.py'` daje 22, `'*.sh'` 22. `scripts/lib/fcw_live_view_test.py` (21 testów, `fcw_logs/f3/f3-13/checks/unit_tests.txt`) nie jest w `tests/CMakeLists.txt`, więc `ci` go nie uruchamia | Build & Quality | Zaktualizować liczby i napisać wprost, że test podglądu jest ręczny. Ewentualnie dodać go do CTest z etykietą `unit`, jak `evaluate_test.py` | nie |
| AUD-20 | ważne | `fcw_logs/f3/f3-13/proby/20261216T150940Z-Running-live-odbiorca-zawieszony/`: `capture.csv:2` tylko `capture_start`. `ara_loader.log:2972` (3102 o 05.359) i `:3067` (3101 o 05.363), potem żadnego `release` ani `subscribe` FCWT. `:6762` Exit Timeout, `:6771` SIGKILL, `probe_stop.txt` `force_kill=yes`. Kod: `tests/integration/receiver.cc:39` (`kPollPeriod` 2 ms), `:150-158` (`StopFindService` po jednym okrążeniu), wobec `apps/fcw_consumer/object_list_receiver.cc:34-37` (50 ms przeciw zakleszczeniu F1-09). Brak opisu w `README.md:142-153`, `tests/integration/README.md` i `config/README.md` | Tester (kod i `tests/integration/README.md`), Architekt (README) | Teraz: opisać objaw w znanych ograniczeniach i w opisie prób, z zasadą „kod 1 i pusty `capture.csv` → powtórzyć przebieg”. Przed pokazem na obronie mieć zapisany przebieg do `--replay`. Później, z próbami na Machine1: w `Discovery::Connect` czekać jak Consumer, co najmniej 50 ms od ostatniej zmiany listy uchwytów, zanim padnie `StopFindService` | nie |
| AUD-21 | ważne | Kopia `fcw_logs/f3/f3-15/f3-15_compare.py` z listą `git ls-files config model tests/integration/model apps/radar_provider apps/fcw_consumer`, reguła z `klasyfikacja.md:75` (wspólne/nasze, % naszego, % wzorca). Bez nagłówka: `config/fcw/model/app/fcw_consumer_design.arxml` 38/55 (69 %, 60 %), `radar_provider_design.arxml` 38/50 (76 %, 60 %), `config/fcw/model/machine1/fcw_distribution.arxml` 36/48 (75 %, 58 %), `fcw_function_group.arxml` 34/49 (69 %, 57 %), `fcw_machine_extension.arxml` 89/127 (70 %, 74 %). Z linią copyright MIT: `config/fcw/test_receiver/model/fcw_test_receiver_cluster.arxml` 36/87 (41 %, 58 %), `fcw_test_receiver_machine.arxml` 83/232 (36 %, 69 %), `tests/integration/model/fcw_test_receiver_design.arxml` 36/50 (72 %, 57 %). Dla porównania `f0_provider_design.arxml` 36/45 jest w F3-15 przeróbką. `LICENSE:31-32` mówi „40 files, all under apps/f0_smoke/ and apps/f1_contract_probe/”, tak samo D-052 (`docs/decisions.md:58`) i `README.md:160` | Integrator CAPI (klasyfikacja i nagłówki), ludzie (rozszerzenie D-052), Orkiestrator (`LICENSE`, README przez Architekta) | Powtórzyć klasyfikację F3-15 dla wszystkich ARXML w repo. Przeróbkom dać nagłówek AUTOSAR i notkę o źródle jak w F3-15, zdjąć linię MIT z trzech plików odbiorcy, poprawić liczbę i ścieżki w `LICENSE` i README. Zmiana dotyczy tylko komentarzy. Alternatywa do decyzji ludzi: uznać szkielet ARXML wymagany przez schemat za niechroniony i zapisać to w D-052 | nie: żaden z 8 plików nie jest w tagu `contract-v1.0`, a pliki ARXML kontraktu są według tej reguły własne |
| AUD-22 | ważne | `docs/ai/prompts.md:3` („pełną treść każdej wiadomości”) i `README.md:168` („Wszystkie zlecenia”). Nagłówki M- w `:1781-2119` nie mają F3-11a, F3-11b, F3-14 ani F3-15, choć są w `docs/status.md:24-26` i w commitach `c154bd2`, `0b15c55`, `bb67781`, `eec203a`. F3-11b nie ma też wiersza w `docs/status.md`. Ostatni wpis ludzi to P-014 (`:1680`), a D-046–D-052 (`docs/decisions.md:52-58`) to decyzje ludzi z F3 | Orkiestrator | Dopisać M-wpisy z pełną treścią czterech zleceń i P-wpisy z wiadomościami ludzi, z których wynikają D-046–D-052. Dodać wiersz F3-11b w statusie | nie |

## Czego nie sprawdzono

- Machine1, kontener i `sanitizers` nie były uruchamiane. Build w kontenerze i preset `sanitizers` są wzięte z logów F3-12 i F3-13.
- Mechanizm zawieszenia odbiorcy (AUD-20) to wniosek z logu i kodu. Nie było debuggera, zrzutu wątków ani próby powtórzenia. Nie wiem, czy to samo może spotkać `fcw_consumer`. Ma on 50 ms przerwy i w żadnym przebiegu F3 się nie zawiesił.
- Nie przeliczałem pomiarów F3-06, F3-08 i F3-09 z surowego `ara_loader.log` własnym kodem. Użyłem skryptów projektu i porównałem wyniki z zapisanymi.
- Podgląd na żywo: nie uruchamiałem go ani `--replay`. Ocena opiera się na `f3-13/report.md`, `checks/` i diffie `d630340`.
- Klasyfikacja AUD-21 używa skryptu F3-15 bez zmian w regule. Nie oceniałem prawnie, czy szkielet ARXML narzucony przez schemat jest chroniony.
- Historia git: skan wzorcami. Narzędzi typu gitleaks ani trufflehog nie było.
- Sekcja F3 w `docs/learning.md`: wyłączona z zakresu przez M-081.

## Ryzyka na obronę

- **Pokaz podglądu na żywo** może trafić na zawieszonego odbiorcę (AUD-20, 1 z 7 prób). Ekran pokaże wtedy „brak danych”. Warto mieć gotowy `scripts/fcw_live.sh --replay …/capture.csv` z `f3-13/20261216T151805Z-Running-live/`.
- **Opóźnienie podglądu 5–10 s (D-051).** Trzeba umieć powiedzieć, że to bufor pliku odbiorcy, a nie opóźnienie FCW. REQ-20 mierzy 2,644 ms od listy do `Update`.
- **Licencje.** D-052 zostawia formalną sprzeczność z warunkami CAPI („tylko bez zmian”). AUD-21 pokazuje, że przeróbek jest więcej niż 40.
- **Obciążenie (D-045).** Serii zamknięć pod pełnym obciążeniem nie ma. Jest jeden przebieg informacyjny.
- **Zależność od CAPI.** Trzy obejścia są czasowe albo strukturalne: 150 ms przed `Unsubscribe` (D-038), 50 ms przed `StopFindService` (F1-09) i rozróżnianie usług przez `IsSubscribed`. Inne CAPI albo inne obciążenie może je złamać.
- **`-fanalyzer`** nie sprawdził 6 z 16 plików, w tym obu plików z `ara::com`. Ten kod chronią tylko clang-tidy, `-Werror` i przebiegi na Machine1.

## Pytania na obronę

1. **Skąd wiadomo, że REQ-20 (20 ms) jest spełnione?** Wpis Debug „Publikacja” po powrocie z `Update` (D-041, `apps/fcw_consumer/consumer_app.cc:171`) daje koniec pomiaru, a początkiem jest przyjęcie listy. Trzy przebiegi po 60 s w F3-06: 100 % cykli, najdłużej 2,644 ms (`docs/test-traceability.md`, „Wyniki F3-06”, `README.md:137`).
2. **Jak powtórzyć wynik REQ-28?** `bash ../fcw_logs/f3/f3-09/analysis/eval28.sh`, opis w `docs/test-traceability.md:213`. Wychodzą 33 wznowienia w 688–1248 ms, przy progu 2000 ms.
3. **Po co odbiorca testowy, skoro jest Consumer?** Tylko zewnętrzny odbiorca widzi `DriverWarning` tak jak klient: notyfikacje, `Get`, czas odbioru. Jest w osobnym klastrze FcwTest i wdraża się tylko z `--test-receiver` (`scripts/fcw_deploy.sh:198`, `docs/architecture.md` 2.4).
4. **Czy zawieszony odbiorca w F3-13 podważa wyniki?** Nie. Taki przebieg kończy się kodem 1 i pustym `capture.csv`, więc nie może dać PASS. W 91 przebiegach F3 zdarzył się raz, w próbie strojenia podglądu. Para skończyła wtedy kodem 0. Przyczyna to najpewniej `StopFindService` 2 ms po zgłoszeniu usługi (`tests/integration/receiver.cc:150-158`). Consumer czeka 50 ms (`object_list_receiver.cc:34-37`).
5. **Dlaczego Consumer nie woła `StopFindService` przy zamykaniu?** Usługa często znika w tej samej chwili, a zatrzymanie wyszukiwania w trakcie obsługi zgłoszenia może się zakleszczyć (F1-09). Kod: `object_list_receiver.cc:136-155`, architektura 4.5.
6. **Co robi 150 ms przed `Unsubscribe`?** To obejście D-038: CAPI zdąży obsłużyć odpowiedź na `StopOffer` Providera, zanim zniknie subskrypcja. Wcześniej Consumer padał sygnałem 11 (`object_list_receiver.cc:38`, `:150-153`).
7. **Jak liczona jest częstość Warn dla REQ-25?** Od `przyjeto_ns` w logu Consumera, a nie od znacznika ramki (D-044, `consumer_app.cc:124-142`). Najmniejszy odstęp to 1000,054 ms (F3-08, `warn_rate.py`).
8. **Czy podgląd na żywo zmienia aplikację?** Nie. Commit `d630340` dotyka tylko `scripts/`, `config/README.md`, skilla i statusu. Źródłem obrazu jest `capture.csv` odbiorcy (D-046, `config/README.md`, „Podgląd na żywo”). TTC na ekranie liczy się osobno i nie wpływa na poziom.
9. **Dlaczego część plików nie jest na MIT?** Są przeróbkami przykładów CAPI i mają nagłówek AUTOSAR (D-048, D-052, `LICENSE:24-34`, `fcw_logs/f3/f3-15/klasyfikacja.md`). Scenariusze `open_acc_*` są na CC BY 4.0 z opisem zmian w nagłówku CSV. Uczciwa odpowiedź: według tej samej reguły 8 plików ARXML w `config/` też jest przeróbką (AUD-21).
10. **Co z obciążonym procesorem?** Pod obciążeniem zmierzono tylko okres nadawania: 449 list, 47,157–52,730 ms. Serii zamknięć i wznowień pod obciążeniem nie robiono, to świadome ograniczenie D-045 (`README.md:146`).
11. **Czy analiza statyczna sprawdza cały kod?** clang-tidy tak: 22 jednostki, łącznie z odbiorcą. `-fanalyzer` jest nieskuteczny w 6 z 16 plików, co D-030 przyjmuje. 76 ostrzeżeń to fałszywe zgłoszenia GCC 13 według D-018, ocenione czytaniem kodu (`reports/static-analysis.md:307-342`).
12. **Czy w repo są logi albo surowe dane?** Nie, także w historii: 294 ścieżki z `git log --all --name-only` bez `.log`, archiwów i `capture.csv`. Open ACC to 4 wyprowadzone scenariusze. Logi leżą poza repo, w `~/OpenBot/Shared/fcw_logs/`.
13. **Jak FCW wraca po awarii procesu?** Platforma czeka 1 s (Sleep FcwSM), uruchamia `Running` i wraca do `Initial` przed `Sync`. Robi to łatka manifestu `scripts/lib/fcw_sm_patch.py`, bo `ara-gen` jej nie przenosi. `Off` w czasie tej 1 s ginie i trzeba je powtórzyć (D-039, `README.md:148`).
14. **Dlaczego FindService myli usługi?** CAPI przy wyszukiwaniu porównuje instancję i wersję, a nie ID usługi (3101 i 3102 mają tę samą instancję i wersję, `config/README.md:15`). Odbiorca sprawdza, czy uchwyty są jednakowe (`receiver.cc:159-167`), a stan ObjectList rozpoznaje przez `IsSubscribed` (`:236-241`).

