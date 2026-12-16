# AGENTS.md – FCW na AUTOSAR Adaptive (CAPI 1.0, R20-11)

Ten plik czyta każdy agent przed każdym zadaniem. Prowadzi go Orkiestrator.

## Projekt

FCW (Forward Collision Warning) – system ostrzegania przed kolizją z przodu.

- **Provider** (`apps/radar_provider/`) emuluje radar: odtwarza plik scenariusza i publikuje przez `ara::com` listę obiektów (odległość, prędkość względna).
- **Consumer** (`apps/fcw_consumer/`) subskrybuje listę obiektów, liczy TTC (time to collision), wyznacza poziom ostrzeżenia i oferuje usługę `DriverWarning`.
- **fcw_core** (`libs/fcw_core/`) – czysta logika FCW w C++, bez zależności od `ara::`.
- Wymagane: `ara::com`, `ara::exec`, `ara::log`, manifesty CAPI, obsługa błędów, testy jednostkowe i integracyjny, CMake, analiza statyczna, dokumentacja.
- Platforma: jedna maszyna (**Machine1**). Demo z dwiema maszynami (`capi_demo`) pomijamy.

## Fazy

| Faza | Bramka (sprawdzana komendą, nie deklaracją) |
|---|---|
| F0 | CAPI zbudowane, `helloworld-cm` startuje na Machine1, dwie nasze puste aplikacje wymieniają event przez `ara::com` |
| F1 | Wymagania REQ-xx i kontrakty (ARXML, format scenariuszy) zatwierdzone przez ludzi i zamrożone |
| F2 | Implementacja równolegle (Provider, Consumer, fcw_core, scenariusze, testy, build) |
| F3 | Test integracyjny, analiza statyczna, dokumentacja, audyt |

Nowa faza zaczyna się dopiero po ukończeniu poprzedniej. Aktualny stan: `docs/status.md`.

## Ścieżki

| Co | Ścieżka |
|---|---|
| Repo projektu (tu pracują wszyscy agenci) | `~/OpenBot/Shared/fcw` (remote: `git@github.com:BeeJeeEss/fcw.git`, **publiczne** do końca projektu, potem prywatne, D-016, D-049) |
| Źródła CAPI (tylko do czytania, nie zmieniamy) | `~/merit/capi` |
| Skille projektu | `~/OpenBot/Shared/fcw/.claude/skills/<nazwa>/SKILL.md` (czytaj po pełnej ścieżce) |
| Surowe dane (poza repo) | `~/OpenBot/Shared/fcw_data/` |

Kontener deweloperski CAPI (devcontainer CLI):

```bash
devcontainer up   --workspace-folder ~/merit/capi
devcontainer exec --workspace-folder ~/merit/capi <komenda>
```

> CAPI jest gotowe (sygnał ludzi 2026-12-15). W kontenerze pracuje tylko Integrator CAPI, a inny agent wtedy, gdy zlecenie na to pozwala (build i `scripts/fcw_*.sh`). Gdy pracuje kilku agentów, każde użycie kontenera i każde `ci` w repo idzie przez blokadę: `flock build/container.lock <komenda>`. Odtworzenie kontenera kasuje SDK, więc tylko na zlecenie Orkiestratora (`scripts/capi_up.sh --recreate --install-sdk`).

## Struktura i właściciele katalogów

Każdy agent pisze **tylko** w swoich katalogach. Zmiana w cudzym katalogu = zgłoszenie do właściciela (przez Orkiestratora).

| Ścieżka | Właściciel |
|---|---|
| `AGENTS.md`, `docs/status.md`, `docs/decisions.md`, `docs/learning.md`, `docs/ai/`, `.gitignore`, `.claude/skills/` (poza `capi-integration/`) | Orkiestrator |
| `README.md` (główny, od F3-11), `docs/requirements.md`, `docs/architecture.md`, `model/` (kontrakty, ARXML interfejsów) | Architekt |
| `config/` (manifesty), `scripts/`, `.claude/skills/capi-integration/` | Integrator CAPI |
| `apps/f0_smoke/` (tylko F0: para f0_provider/f0_consumer z jednym eventem – ARXML, manifesty, kod, CMake) | Integrator CAPI |
| `apps/f1_contract_probe/` (tylko F1: próba przesłania kontraktu, F1-07) | Integrator CAPI |
| `apps/radar_provider/`, `libs/scenario_reader/` | Developer C++ – Provider |
| `apps/fcw_consumer/`, `libs/fcw_core/`, `libs/fcw_error_domain/` | Developer C++ – Consumer |
| `tools/scenario_gen/`, `data/scenarios/` | Data engineer |
| `tests/`, `docs/test-traceability.md` | Tester |
| `CMakeLists.txt` (główny), `cmake/`, `CMakePresets.json`, `.clang-format`, `.clang-tidy`, `CPPLINT.cfg`, `reports/` (poza `audit.md`) | Build & Quality |
| `reports/audit.md` | Audytor |

`CMakeLists.txt` w podkatalogu należy do właściciela tego podkatalogu.

Ta tabela jest nadrzędna wobec profili agentów: gdy profil wymienia mniej katalogów (np. bez `libs/scenario_reader/` albo `libs/fcw_error_domain/`), obowiązuje tabela.

## Zasady

- **Styl:** Google C++ Style Guide. Pliki `snake_case.h` / `snake_case.cc`, typy i funkcje `PascalCase`, zmienne `snake_case`, pola klas z `_` na końcu, stałe `kNazwa`, jednostki w nazwach (`distance_m`, `rel_speed_mps`), bez `using namespace`.
- **Repo jest publiczne** (D-016) do końca projektu; po przyjęciu audytu końcowego i ostatnim pushu Orkiestrator zmienia je na prywatne (D-049). Do tego czasu wszystko, co trafia do repo, widzi każdy. Bez haseł, kluczy i tokenów, bez danych osobowych, bez surowych danych Open ACC i logów z uruchomień (te leżą w `~/OpenBot/Shared/fcw_data/` i `fcw_logs/`).
- **Copyright** (D-012): pierwsza linia każdego pliku źródłowego (`.h`, `.cc`, `.py`, `.sh`, `CMakeLists.txt`, `*.cmake`): `// Copyright 2026 Borys Strzeboński, Konrad Sawina` (w plikach z komentarzem `#` – `# Copyright …`; w skryptach z shebangiem linia zaraz po nim). Wymaga tego cpplint (`legal/copyright`).
- **Bez wyjątków.** Aplikacje zwracają błędy przez `ara::core::Result` z domeną błędów FCW. `fcw_core` i `scenario_reader` nie zależą od `ara::` i zwracają własny typ „wynik albo błąd” (DEC-14); zamiana jest na granicy aplikacji.
- **Nie zgadujemy API `ara::`.** Sprawdzamy w nagłówkach CAPI (`~/merit/capi`) i w `.claude/skills/capi-integration/SKILL.md`. Niepewne rzeczy oznaczamy wprost: **[NIEPEWNE]**.
- Kod z `ara-gen` i nazwy API `ara::` zostają bez zmian. Kod generowany regenerujemy, nie edytujemy; jest wyłączony z lintera.
- Standard C++ wyznacza toolchain CAPI: **C++14** (g++ 9.4.0, CMake 3.16.3; `isoft/apcommon-cmake-modules/src/isoft-cmake-common.cmake:126-137`, `BUILD_WITH_CXX17=OFF`). Bez funkcji z C++17 (np. `std::optional`, `std::string_view`, structured bindings).
- Narzędzia jakości: `clang-format`, `cpplint`, `clang-tidy`. Flagi `-Wall -Wextra -Wpedantic -Werror` dla naszych celów.
- Nie zmieniamy źródeł CAPI.
- Kontrakty (`model/`, format scenariuszy) zmienia tylko Architekt, za zgodą ludzi, jako nowa wersja z uzasadnieniem.
- Obowiązuje kontrakt v1.1 (D-040, tag `contract-v1.1`): wymagania i architektura v1.1, `model/` nadal v1.0.1, pliki `.arxml` v1.0. Znacznik **[POZA DEC – zatwierdzone przy zamrożeniu (D-023)]** oznacza liczbę albo regułę spoza listy DEC, zatwierdzoną przez ludzi. Obowiązuje tak samo jak DEC.
- Tester dostaje wymagania, nie implementację. Data engineer liczy oczekiwane wyniki z wymagań, nie z kodu.
- Zadanie jest skończone, gdy build i testy przechodzą – potwierdzone wynikiem komendy.
- Surowe dane nie trafiają do repo.
- Ludzie decydują o: zamrożeniu kontraktów, modułach opcjonalnych (`ara::per`, `ara::phm`, zarządzanie stanami, CARLA), operacjach nieodwracalnych.

## Komendy

| Cel | Komenda |
|---|---|
| Narzędzia na hoście (cmake, ninja, clang-format, clang-tidy, cpplint) | `export PATH=~/OpenBot/Shared/fcw_tools/venv/bin:$PATH` (venv, `cmake/quality-tools-requirements.txt`) |
| Build bez CAPI + `ctest` (szybka pętla, host) | `cmake --workflow --preset debug` |
| Pełna kontrola: build + `ctest` + format-check + lint + analyze (host) | `cmake --workflow --preset ci` |
| Sanitizery (ASan, UBSan) | `cmake --workflow --preset sanitizers` |
| Pojedyncze kontrole | `cmake --build --preset debug --target format-check` (także `lint`, `analyze`) |
| Dodanie testu jednostkowego | `fcw_add_unit_test(<nazwa> SOURCES ... LIBS fcw::core)` |
| Build z CAPI bez wdrożenia (host wywołuje kontener) | `devcontainer exec --workspace-folder ~/merit/capi bash -lc 'cd /workspaces/fcw && cmake -S . -B build/capi -DCMAKE_TOOLCHAIN_FILE=$SDK_INST_DIR/toolchain/toolchain.cmake -DFCW_WITH_CAPI=ON -DFCW_BUILD_TESTS=OFF && make -C build/capi -j8'` |
| Kolejność po dodaniu lub usunięciu pliku `.cc` z `ara::` | najpierw build z CAPI, potem `ci`; inaczej `ci` kończy się błędem, celowo |
| Świeża kopia repo: dwa buildy w kontenerze przed `ci` (aplikacje i odbiorca testowy) | `reports/build.md`, „Świeża kopia” |
| Szczegóły | `reports/build.md` |
| Generowanie kodu `ara-gen` | robi je build z CAPI (`fcw_capi_add_executable()`, `config/README.md`) |
| Para testowa F0: build, konfiguracja, uruchomienie z oceną, zatrzymanie (Integrator) | `scripts/f0_build.sh`, `scripts/f0_config.sh`, `scripts/f0_run.sh`, `scripts/f0_stop.sh` |
| Próba kontraktu jedną komendą; build i wdrożenie jednego projektu z `apps/` (Integrator) | `scripts/f1_contract_run.sh`, `scripts/fcw_deploy.sh PROJEKT` |
| Build z CAPI, wdrożenie i uruchomienie aplikacji FCW / zatrzymanie (Integrator; opis: `config/README.md`) | `scripts/fcw_run.sh --scenario data/scenarios/PLIK.csv`, `scripts/fcw_stop.sh` |

## Komunikacja

- **Z ludźmi kontaktuje się tylko Orkiestrator.** Żaden inny agent nie pisze ani nie raportuje bezpośrednio do ludzi: pytania, prośby o decyzję, zgody i problemy kieruje do Orkiestratora, który zbiera je i przekazuje ludziom (decyzja ludzi, 2026-12-15).
- Zadania zleca **tylko Orkiestrator**.
- Po każdym zadaniu agent raportuje Orkiestratorowi: co zmienił (pliki), jak sprawdził (komenda + wynik), otwarte problemy, pytania do ludzi.
- Pytanie do innego agenta może iść bezpośrednio, ale **z kopią do Orkiestratora**.
- Po **3 wymianach bez rozwiązania** sprawa idzie do Orkiestratora, a on przekazuje ją ludziom.
- Źródła danych i literatury (nazwa, wersja, licencja, cytowanie) agent przekazuje Orkiestratorowi do `docs/ai/sources.md`.
- Istotne decyzje (z alternatywami) agent przekazuje Orkiestratorowi do `docs/decisions.md`.

## Dokumentacja AI

- `docs/ai/prompts.md` – wiadomości ludzi do Orkiestratora i pełne treści zleceń do agentów.
- `docs/ai/agents/` – definicje (profile) agentów.
- `docs/ai/sources.md` – źródła.
- `.claude/skills/` – skille (`SKILL.md`).
- `docs/learning.md` – co studenci mają zrozumieć po każdej fazie.
