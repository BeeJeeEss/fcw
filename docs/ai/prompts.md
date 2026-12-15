# Prompty i zlecenia

Prowadzi: Orkiestrator. Zawiera wiadomości ludzi do Orkiestratora i pełną treść każdej wiadomości wysłanej przez Orkiestratora do innych agentów. Definicje (profile) agentów: `docs/ai/agents/`.

---

## P-001 · 2026-12-15 · Ludzie → Orkiestrator · Start F0

```text
Startujemy Fazę 0.

Kontekst:
- Repo projektu: ~/OpenBot/Shared/fcw (puste, git zainicjalizowany). Wszyscy agenci pracują w tym katalogu, a nie w swoich prywatnych folderach OpenBot. Każde Twoje zlecenie zaczyna się od: „Pracujesz w ~/OpenBot/Shared/fcw. Najpierw przeczytaj AGENTS.md”. Skille są w ~/OpenBot/Shared/fcw/.claude/skills/ i agenci czytają je po pełnej ścieżce.
- CAPI jest sklonowane w ~/merit/capi. Kontener deweloperski uruchamiamy przez devcontainer CLI: devcontainer up / devcontainer exec --workspace-folder ~/merit/capi.
- Właśnie ręcznie buduję CAPI według README (build, pack, instalacja SDK, helloworld-cm). Dam znać, gdy skończę. Do tego czasu nikt nie buduje ani nie uruchamia niczego w ~/merit/capi.
- Demo z dwiema maszynami (capi_demo) pomijamy. Projekt działa na jednej maszynie (Machine1).

Zadania dla Ciebie:
1. Załóż w repo strukturę katalogów: docs/, docs/ai/agents/, model/, config/, scripts/, apps/radar_provider/, apps/fcw_consumer/, libs/fcw_core/, tools/scenario_gen/, data/scenarios/, tests/, cmake/, reports/, .claude/skills/.
2. Utwórz AGENTS.md: opis projektu, struktura, właściciele katalogów, zasady (Google C++ Style Guide, bez wyjątków, ara::core::Result, nie zgadujemy API ara::), ścieżki (repo ~/OpenBot/Shared/fcw, CAPI ~/merit/capi), komendy build/test (na razie TODO) oraz sekcję Komunikacja:
   - zadania zleca tylko Orkiestrator,
   - agenci raportują Tobie po każdym zadaniu,
   - pytania do innego agenta mogą iść bezpośrednio, ale z kopią do Ciebie,
   - po 3 wymianach bez rozwiązania sprawa idzie do ludzi.
3. Utwórz docs/status.md, docs/decisions.md, docs/learning.md, docs/ai/prompts.md i docs/ai/sources.md. Do prompts.md zapisz tę wiadomość i pełną treść każdej wiadomości, którą wyślesz innemu agentowi.
4. Przygotuj zlecenia na F0:
   - Integrator: na razie tylko czytanie (README, docs/building_and_running_CAPI.rst, .devcontainer/, samples/helloworld-cm z kodem, ARXML i CMake, isoft/arxmls, ara-gen) i szkic ~/OpenBot/Shared/fcw/.claude/skills/capi-integration/SKILL.md: kroki budowania, zmienne środowiskowe, które pliki są manifestami i interfejsami usług, jak powstaje kod z ara-gen. Do tego propozycja, jak udostępnić ~/OpenBot/Shared/fcw w kontenerze CAPI bez zmieniania źródeł CAPI (np. opcja --mount w devcontainer up), i plan dwóch pustych aplikacji Provider/Consumer wymieniających jeden event na Machine1. Niepewne rzeczy ma wyraźnie oznaczyć.
   - Architekt: szkic wymagań REQ-xx w docs/requirements.md, jeszcze bez ARXML.
   - Data engineer: pobranie i rozpoznanie Open ACC (surowe dane poza repo), raport z faktycznych kolumn i propozycja wyliczenia odległości i prędkości względnej.
   - Build & Quality: .clang-format, .clang-tidy, CPPLINT.cfg i szkielet CMake dla fcw_core bez CAPI.
5. Developerom, Testerowi i Audytorowi nic jeszcze nie zlecasz.

Bramka F0: CAPI zbudowane, helloworld-cm startuje na Machine1, a dwie nasze puste aplikacje wymieniają event przez ara::com. Najpierw pokaż mi zlecenia. Po mojej akceptacji wyślij je sam.
```

---

## P-002 · 2026-12-15 · Ludzie → Orkiestrator · Akceptacja zleceń F0

```text
wysyłaj
```

---

## Zlecenia F0 – WYSŁANE 2026-12-15 (po akceptacji ludzi, treść bez zmian)

### F0-01 · Orkiestrator → Integrator CAPI

```text
Pracujesz w ~/OpenBot/Shared/fcw. Najpierw przeczytaj AGENTS.md.

ZLECENIE F0-01 – rozpoznanie CAPI i szkic skilla capi-integration

Cel: zebrać wiedzę o budowaniu i uruchamianiu CAPI tak, żeby inni agenci i studenci nie musieli sami eksplorować ~/merit/capi, oraz zaplanować dwie puste aplikacje do bramki F0.

WAŻNE – tylko czytanie: ludzie właśnie ręcznie budują CAPI. Do mojego sygnału NIE uruchamiasz devcontainer up/exec, nie budujesz, nie uruchamiasz niczego i nie tworzysz ani nie zmieniasz plików w ~/merit/capi. Demo z dwiema maszynami (demo/, capi_demo) pomijamy – działamy na jednej maszynie, Machine1.

Wejście (czytasz):
- ~/merit/capi/README.rst
- ~/merit/capi/docs/building_and_running_CAPI.rst
- ~/merit/capi/.devcontainer/ (Dockerfile, devcontainer.json, README.rst)
- ~/merit/capi/samples/helloworld-cm/ – CMakeLists.txt, client/, server/, model/: kod, ARXML, CMake
- ~/merit/capi/isoft/arxmls/
- ~/merit/capi/isoft/ara-gen/

Wyjście (piszesz tylko w .claude/skills/capi-integration/):
1. .claude/skills/capi-integration/SKILL.md – szkic skilla (frontmatter: name, description), sekcje:
   a) Kroki budowania CAPI: build, pack, instalacja SDK – dokładne komendy, katalogi wynikowe, ścieżka instalacji SDK.
   b) Zmienne środowiskowe (nazwa, wartość, kto ustawia, po co).
   c) Toolchain: kompilator, wersja, standard C++ (to wyznacza standard dla projektu).
   d) Mapa plików helloworld-cm: które pliki są interfejsami usług (ARXML), które manifestami (wykonania, maszyny, instancji usługi/deployment), które kodem aplikacji, a które powstają z ara-gen.
   e) ara-gen: wejście, wyjście, sposób wywołania (ręcznie i z CMake), gdzie lądują proxy i skeletony.
   f) Uruchomienie helloworld-cm na Machine1: komendy i oczekiwane logi.
   g) Typowe błędy i rozwiązania (na razie TODO).
2. .claude/skills/capi-integration/f0_plan.md:
   a) Propozycja, jak udostępnić ~/OpenBot/Shared/fcw w kontenerze CAPI bez zmiany źródeł CAPI (np. devcontainer up --mount "type=bind,source=...,target=..."). Sprawdź w devcontainer.json (workspaceMount, remoteUser, UID) i w dokumentacji devcontainer CLI, czy to zadziała, podaj alternatywy z wadami.
   b) Plan dwóch pustych aplikacji Provider/Consumer wymieniających jeden event (np. licznik uint32) przez ara::com na Machine1: minimalny ARXML interfejsu, manifesty, generowanie przez ara-gen, CMake, kolejność uruchomienia, jak potwierdzić wymianę w logach. Zaproponuj, gdzie w repo leżą ich pliki, zgodnie z podziałem katalogów w AGENTS.md. Tylko plan, bez kodu.

Zasady:
- Każdy fakt i każda komenda ze źródłem: plik:linia w ~/merit/capi (albo link do dokumentacji zewnętrznej).
- Wszystko, czego nie potwierdziłeś w źródłach, oznaczasz [NIEPEWNE]. Komendy znane tylko z lektury oznaczasz [NIESPRAWDZONE – do weryfikacji po buildzie].
- Piszesz tylko w .claude/skills/capi-integration/.

Kryteria akceptacji:
- SKILL.md zawiera sekcje a–g, f0_plan.md zawiera a–b.
- Każda komenda ma źródło; niepewne rzeczy są oznaczone.
- Brak zmian w ~/merit/capi i poza .claude/skills/capi-integration/ (git status w repo FCW pokazuje tylko ten katalog).

REQ-xx: brak (zadanie platformowe, bramka F0).

Raport do Orkiestratora (odpowiedź na tę wiadomość): lista plików, 5 najważniejszych ustaleń, lista punktów [NIEPEWNE], pytania do ludzi. Pytania do innego agenta możesz wysłać bezpośrednio, z kopią do mnie.
```

### F0-02 · Orkiestrator → Architekt

```text
Pracujesz w ~/OpenBot/Shared/fcw. Najpierw przeczytaj AGENTS.md.

ZLECENIE F0-02 – szkic wymagań REQ-xx

Cel: pierwszy szkic wymagań systemu FCW do przeglądu przez ludzi. Zamrożenie wymagań i kontraktów to dopiero F1.

Wejście:
- AGENTS.md (opis projektu, zakres)
- ~/merit/capi (tylko czytanie; ludzie właśnie budują CAPI, więc niczego tam nie uruchamiasz): docs/software_architecture.rst, samples/helloworld-cm – żeby wymagania platformowe (ara::com, ara::exec, ara::log) były zgodne z tym, co CAPI faktycznie oferuje
- źródła progów: ISO 15623 (FCW), Euro NCAP AEB Car-to-Car (podaj wersję protokołu); brakujące dane oznacz, nie zgaduj

Wyjście: docs/requirements.md, status DRAFT v0.1:
- Format każdego wymagania: REQ-xx, tytuł, treść („System shall…” albo „System musi…”), uzasadnienie, sposób weryfikacji (unit / integration / review / analysis), źródło.
- Obszary: liczenie TTC (zbliżanie, oddalanie, zerowa prędkość względna, odległość 0), poziomy ostrzeżeń z progami i histerezą, wybór najgroźniejszego obiektu, walidacja danych (NaN, inf, ujemna odległość), timeout danych i stan degradacji, obsługa błędów przez ara::core::Result (bez wyjątków), cykl i opóźnienie, użycie ara::com, ara::exec, ara::log.
- Sekcja „Decyzje do zatwierdzenia przez ludzi”: każdy próg i parametr (progi TTC, liczba poziomów, histereza, timeout, okres cyklu) z 2–3 alternatywami i rekomendacją.
- Sekcje „Poza zakresem” i „Słownik”.

Nie robisz teraz: ARXML, model/, docs/architecture.md.

Kryteria akceptacji:
- Każde wymaganie testowalne: mierzalne kryterium i sposób weryfikacji.
- Każda liczba ma źródło albo oznaczenie [PROPOZYCJA – decyzja ludzi].
- Zakres minimalny (projekt ma 70–80 godzin): orientacyjnie 15–30 wymagań.
- Zmiany tylko w docs/requirements.md.

Raport do Orkiestratora (odpowiedź na tę wiadomość): liczba REQ w każdym obszarze, lista decyzji dla ludzi, źródła do docs/ai/sources.md (nazwa, wersja, licencja, cytowanie). Pytania do innego agenta możesz wysłać bezpośrednio, z kopią do mnie.
```

### F0-03 · Orkiestrator → Data engineer

```text
Pracujesz w ~/OpenBot/Shared/fcw. Najpierw przeczytaj AGENTS.md.

ZLECENIE F0-03 – pobranie i rozpoznanie Open ACC

Cel: poznać faktyczną strukturę danych Open ACC (JRC) i zaproponować, jak z nich wyliczyć odległość i prędkość względną dla par lider–naśladowca. Generator scenariuszy i format plików scenariuszy to F1/F2 (czekają na kontrakt Architekta).

Wejście:
- Open ACC, JRC: doi:10.2905/JRC.KMH3D00 (katalog danych JRC)

Kroki:
1. Znajdź oficjalne źródło, wersję, licencję i wymagany sposób cytowania.
2. Przed pobraniem sprawdź rozmiar. Jeśli całość przekracza ok. 5 GB, pobierz najpierw jedną kampanię lub jeden plik, a o resztę zapytaj w raporcie.
3. Surowe dane zapisz poza repo: ~/OpenBot/Shared/fcw_data/open_acc/.
4. Napisz skrypt tools/scenario_gen/download_open_acc.py: CLI (--help, katalog docelowy, wybór plików), idempotentny, sprawdza sumę kontrolną, jeśli źródło ją podaje. Zależności w tools/scenario_gen/requirements.txt.
5. Przeanalizuj faktyczne pliki (nie zakładaj kolumn) i napisz tools/scenario_gen/open_acc_report.md:
   - lista plików i kampanii, rozmiary, częstotliwość próbkowania;
   - faktyczne kolumny z jednostkami: z dokumentacji i z danych (przykładowe wiersze, zakresy wartości, braki/NaN);
   - jak w danych zakodowane są pojazdy i ich kolejność w kolumnie;
   - propozycja wyliczenia dla każdej pary lider–naśladowca: odległość (odstęp; czy jest gotowa kolumna, czy trzeba z pozycji minus długość pojazdu) i prędkość względna = v_lidera − v_naśladowcy, z konwencją znaku – jako PROPOZYCJA do uzgodnienia z kontraktem Architekta;
   - przykładowe statystyki dla jednej pary (min/max odstępu, prędkości względnej, wyliczony TTC przy zbliżaniu);
   - ograniczenia danych i ocena, czy nadają się do testów negatywnych (normalna jazda bez fałszywych ostrzeżeń).

Zasady: Google Python Style Guide, type hints. Piszesz tylko w tools/scenario_gen/ (i surowe dane w ~/OpenBot/Shared/fcw_data/). Surowe dane nie trafiają do repo. Niczego nie uruchamiasz w ~/merit/capi.

Kryteria akceptacji:
- python3 tools/scenario_gen/download_open_acc.py --help działa, a co najmniej jeden plik Open ACC jest pobrany (pokaż komendę i wynik).
- Kolumny w raporcie pochodzą z prawdziwego pliku (pokaż komendę, którą je odczytałeś, i jej wynik).
- git status w repo nie pokazuje surowych danych.

Raport do Orkiestratora (odpowiedź na tę wiadomość): pliki, ile danych pobrano i gdzie, najważniejsze ustalenia o kolumnach, propozycja wyliczeń, otwarte problemy, wpis do docs/ai/sources.md (nazwa, wersja, licencja, cytowanie). Pytania do innego agenta możesz wysłać bezpośrednio, z kopią do mnie.
```

### F0-04 · Orkiestrator → Build & Quality

```text
Pracujesz w ~/OpenBot/Shared/fcw. Najpierw przeczytaj AGENTS.md.

ZLECENIE F0-04 – konfiguracja jakości i szkielet CMake bez CAPI

Cel: przygotować narzędzia jakości i szkielet buildu dla fcw_core i testów jednostkowych bez CAPI (szybka pętla), zanim Developer zacznie pisać kod w F2.

Wejście:
- AGENTS.md
- ~/merit/capi (tylko czytanie; ludzie właśnie budują CAPI, więc niczego tam nie uruchamiasz ani nie budujesz): .devcontainer/Dockerfile, CMakeLists.txt, cmake/, docs/coding_standards.rst – ustal kompilator, jego wersję i standard C++ toolchainu CAPI.

Wyjście (piszesz tylko w swoich plikach):
1. .clang-format (BasedOnStyle: Google).
2. .clang-tidy (google-*, bugprone-*, performance-*); każde wyłączenie reguły z uzasadnieniem w komentarzu.
3. CPPLINT.cfg.
4. Główny CMakeLists.txt i moduły w cmake/:
   - standard C++ zgodny z toolchainem CAPI,
   - -Wall -Wextra -Wpedantic -Werror tylko dla naszych celów,
   - eksport compile_commands.json,
   - cele format-check, lint, analyze,
   - opcja trybu bez CAPI (fcw_core + testy jednostkowe) i miejsce na tryb z CAPI (na razie wyłączony, TODO),
   - GoogleTest: zaproponuj sposób pozyskania (np. FetchContent albo pakiet z kontenera) z uzasadnieniem.
5. CMakePresets.json: co najmniej preset bez CAPI (debug); jeśli zdążysz – release, sanitizers (ASan, UBSan), ci.

Granica katalogów: libs/fcw_core/ i tests/ należą do innych agentów. Główny CMakeLists.txt dodaje je przez add_subdirectory tylko, jeśli istnieje w nich CMakeLists.txt. Nie twórz tam plików; proponowaną treść libs/fcw_core/CMakeLists.txt (biblioteka fcw_core bez zależności od ara::) wklej do raportu – przekażę ją właścicielowi.

Gdzie budujesz: w F0 tryb bez CAPI budujesz na hoście (poza kontenerem CAPI). W raporcie podaj wersje narzędzi na hoście i porównaj z toolchainem CAPI. Jeśli brakuje narzędzia (cmake, clang-format, clang-tidy, cpplint), zgłoś to – nie instaluj pakietów systemowych bez zgody ludzi.

Kryteria akceptacji (pokaż komendy i ich wynik):
- cmake --preset <preset bez CAPI> i cmake --build --preset <ten sam> przechodzą.
- ctest --preset <ten sam> uruchamia się (0 testów na tym etapie jest OK).
- Cele format-check i lint uruchamiają się bez błędu konfiguracji.
- Zmiany tylko w: CMakeLists.txt, cmake/, CMakePresets.json, .clang-format, .clang-tidy, CPPLINT.cfg, reports/.

Raport do Orkiestratora (odpowiedź na tę wiadomość): zmienione pliki, wynik komend, wersje narzędzi (host vs CAPI), proponowana treść libs/fcw_core/CMakeLists.txt, otwarte problemy. Pytania do innego agenta możesz wysłać bezpośrednio, z kopią do mnie.
```

---

## M-005 · 2026-12-15 · Orkiestrator → Integrator CAPI · F0-05 (odpowiedź na raport F0-01)

```text
Pracujesz w ~/OpenBot/Shared/fcw. Najpierw przeczytaj AGENTS.md (zaktualizowany: nowy wiersz własności apps/f0_smoke/).

F0-01 przyjęte – dzięki, sprawdziłem isoft-cmake-common.cmake:126-137 i pliki *.arxml.del, zgadza się.

Decyzje Orkiestratora:
1. Standard C++: C++14 (domyślny toolchain CAPI, BUILD_WITH_CXX17=OFF). Zgodnie z zasadą „standard wyznacza toolchain CAPI” nie przechodzimy na C++17. Zapisane jako D-005.
2. Lokalizacja F0: osobny katalog smoke apps/f0_smoke/, w całości Twój na czas F0 (ARXML interfejsu, deployment, manifesty, minimalny kod obu procesów, CMake). Powody: w F0 ludzie nie zlecają nic Developerom ani Architektowi poza szkicem REQ, a model/ i apps/radar_provider|fcw_consumer zostają czyste na zamrożone kontrakty F1. Zapisane jako D-006.

ZLECENIE F0-05 – przygotowanie smoke F0 (bez uruchamiania)

Cel: wszystko gotowe do zbudowania i uruchomienia pary f0_provider/f0_consumer na Machine1, tak żeby po sygnale od ludzi zostało tylko wykonanie skryptów.

Wyjście:
- apps/f0_smoke/: model ARXML (interfejs F0CounterService z eventem counter uint32, SOME/IP deployment, function group, design obu exe), deployment/distribution/service instances/machine extension dla Machine1 z grantami, kod f0_provider i f0_consumer (C++14, Google C++ Style Guide, bez wyjątków, ara::exec ReportExecutionState, ara::log, ara::com) oraz CMake z aragen-helper – wzorem samples/helloworld-cm. Układ podkatalogów wybierz tak, żeby config.sh dostał jeden katalog <-a>/model bez stage’owania, jeśli się da.
- scripts/: capi_up.sh (devcontainer up z mountem ~/OpenBot/Shared/fcw → /workspaces/fcw), f0_build.sh, f0_config.sh, f0_run.sh, f0_stop.sh – bash z set -euo pipefail, każdy z --help.
- SKILL.md i f0_plan.md zaktualizowane o tę lokalizację.

Zasady: piszesz tylko w apps/f0_smoke/, scripts/, config/ i .claude/skills/capi-integration/. Do mojego sygnału nadal NIE uruchamiasz devcontainer up/exec, aragen, buildów ani run.sh i nie zmieniasz niczego w ~/merit/capi. Statyczne sprawdzenia na hoście (bash -n, shellcheck jeśli jest, xmllint --noout na ARXML) są dozwolone. Nazwy API ara:: tylko z nagłówków CAPI, z odnośnikiem plik:linia w komentarzu przy pierwszym użyciu; niepewne miejsca oznacz [NIEPEWNE].

Kryteria akceptacji:
- bash -n przechodzi dla wszystkich skryptów; xmllint --noout przechodzi dla wszystkich ARXML (pokaż komendy i wynik).
- Każdy skrypt ma --help.
- Lista punktów [NIEPEWNE], które rozstrzygnie dopiero uruchomienie.

Pytania o recreate kontenera i parę helloworld-cm na Machine1 przekazałem ludziom; dam znać z odpowiedzią.

Raport do Orkiestratora (odpowiedź na tę wiadomość): pliki, wyniki sprawdzeń statycznych, lista [NIEPEWNE], dokładna sekwencja komend do uruchomienia po sygnale.
```
