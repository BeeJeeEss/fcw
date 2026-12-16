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
