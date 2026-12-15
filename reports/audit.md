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
