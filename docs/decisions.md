# Decyzje projektowe

Prowadzi: Orkiestrator. Każda decyzja: kontekst, alternatywy, wybór, kto zatwierdził.

| ID | Data | Decyzja | Alternatywy | Uzasadnienie | Zatwierdził |
|---|---|---|---|---|---|
| D-001 | 2026-12-15 | Projekt działa na jednej maszynie (Machine1); demo `capi_demo` z dwiema maszynami pomijamy | Dwie maszyny jak w `demo/` CAPI | Mniejszy zakres (70–80 h), wystarcza do pokazania `ara::com` | ludzie |
| D-002 | 2026-12-15 | Wszyscy agenci pracują w jednym repo `~/OpenBot/Shared/fcw`, z podziałem katalogów na właścicieli (AGENTS.md) | Osobne repo/foldery na agenta | Jedno źródło prawdy, prostsza integracja | ludzie |
| D-003 | 2026-12-15 | CAPI budują ludzie ręcznie według README; agenci w tym czasie tylko czytają `~/merit/capi` | Build przez Integratora | Ludzie chcą zrozumieć proces; unikamy kolizji dwóch buildów | ludzie |
| D-005 | 2026-12-15 | Standard C++14 (domyślny toolchain CAPI, g++ 9.4.0) | C++17 przez `BUILD_WITH_CXX17=ON` | Zasada „standard wyznacza toolchain CAPI”; SDK zbudowane w C++14, zgodność C++17 z SDK niepewna | Orkiestrator (wg zasad projektu) |
| D-006 | 2026-12-15 | Para smoke F0 (f0_provider/f0_consumer) w osobnym `apps/f0_smoke/`, w całości Integrator | ARXML w `model/f0` (Architekt) + kod w `apps/radar_provider`, `apps/fcw_consumer` (Developerzy) | W F0 nie angażujemy Developerów ani Architekta poza REQ; `model/` i docelowe aplikacje zostają czyste na zamrożone kontrakty F1 | Orkiestrator |
| D-007 | 2026-12-15 | Kontener CAPI odtwarza Integrator z mountem `~/OpenBot/Shared/fcw → /workspaces/fcw` dopiero po sygnale ludzi o końcu ręcznego buildu; SDK reinstaluje skryptem `scripts/capi_up.sh` | Recreate teraz; osobny kontener FCW | Nie niszczymy ręcznej pracy ludzi; jeden kontener dla całego projektu | ludzie (termin: Orkiestrator) |
| D-008 | 2026-12-15 | Bramka F0: klient `helloworld-cm` startuje na Machine1, a wymianę eventu przez `ara::com` dowodzi para `f0_provider`/`f0_consumer` | Pełna para helloworld-cm na Machine1 (kopia sampla z włączonym serwerem) | Sample wdraża na Machine1 tylko klienta (`server_*.arxml.del`); nasza para daje ten sam dowód mniejszym kosztem | ludzie |
| D-004 | 2026-12-15 | Surowe dane (Open ACC) poza repo, w `~/OpenBot/Shared/fcw_data/` | W repo (git LFS) | Rozmiar danych, licencja; w repo tylko skrypt pobierający i małe scenariusze | Orkiestrator (do potwierdzenia przez ludzi) |
