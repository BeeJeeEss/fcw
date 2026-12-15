# Status projektu FCW

Prowadzi: Orkiestrator. Ostatnia aktualizacja: 2026-12-15.

## Faza bieżąca: F0 – platforma

Bramka F0:

- [ ] CAPI zbudowane (build, pack, instalacja SDK) – **ludzie, ręcznie, w toku**
- [ ] Klient `helloworld-cm` startuje na Machine1 (serwer jest tylko na Machine2, D-008) – **ludzie, ręcznie, w toku**
- [ ] Dwie nasze puste aplikacje (Provider, Consumer) wymieniają jeden event przez `ara::com` na Machine1 – Integrator CAPI, po zakończeniu buildu CAPI

Bramkę sprawdza Orkiestrator komendą i logami, nie deklaracją.

## Zadania F0

| ID | Agent | Zadanie | Status |
|---|---|---|---|
| F0-00 | Orkiestrator | Struktura repo, AGENTS.md, dokumenty w docs/ | zrobione |
| F0-01 | Integrator CAPI | Rozpoznanie CAPI (tylko czytanie), szkic skilla capi-integration, propozycja montowania repo w kontenerze, plan pustych aplikacji | zrobione, przyjęte (SKILL.md, f0_plan.md) |
| F0-05 | Integrator CAPI | Przygotowanie smoke F0 w apps/f0_smoke/ + scripts/ (bez uruchamiania) | wysłane 2026-12-15, czeka na raport |
| F0-02 | Architekt | Szkic wymagań REQ-xx w docs/requirements.md (bez ARXML) | zrobione: DRAFT v0.1, 27 REQ, 17 decyzji DEC-01…17 dla ludzi |
| F0-03 | Data engineer | Pobranie i rozpoznanie Open ACC, raport kolumn, propozycja wyliczeń | wysłane 2026-12-15, czeka na raport |
| F0-04 | Build & Quality | .clang-format, .clang-tidy, CPPLINT.cfg, szkielet CMake dla fcw_core bez CAPI | wysłane 2026-12-15, czeka na raport |

Developerzy, Tester i Audytor: bez zadań w F0.

## Blokady

- Do sygnału od ludzi nikt nie buduje ani nie uruchamia niczego w `~/merit/capi`.

## Otwarte pytania do ludzi

- Q-004: Decyzje DEC-01…DEC-17 w `docs/requirements.md` (progi TTC, histereza, timeout, cykl itd.) – potrzebne przed zamrożeniem w F1. Uwaga: progi TTC (DEC-03) to wyprowadzenie z modelu kierowcy Euro NCAP, nie wartość podana wprost w normie. DEC-12 dodaje pole `source_timestamp_ns` do DriverWarning (poza pierwotnym profilem kontraktu).

Rozstrzygnięte: Q-001 → D-007, Q-002 → D-008, Q-003 → pierwszy commit 2026-12-15.
