# Status projektu FCW

Prowadzi: Orkiestrator. Ostatnia aktualizacja: 2026-12-16.

## Faza bieżąca: F3 – testy integracyjne, analiza statyczna, dokumentacja (rozpoczęta 2026-12-16)

Bramka F3: każde REQ-01–REQ-28 w `docs/test-traceability.md` ma stan „zaliczone” z dowodem (w tym REQ-19, REQ-20 i REQ-21 z pomiaru na Machine1); `ci` i `sanitizers` → exit 0; raport analizy statycznej i dokumentacja aktualne; audyt końcowy bez ustaleń blokujących.

| ID | Agent | Zadanie | Status |
|---|---|---|---|
| F3-01 | Integrator CAPI | Przyczyna spóźnień ramek Providera o 11–15 ms co ok. 5 s (REQ-19, M-066) | zrobione, przyjęte: co ok. 5 s dysk WSL2 zapisuje swój dziennik (ext4) i na 4–15 ms wstrzymuje każdy proces, który pisze do pliku, u nas logi Debug. Orkiestrator przeliczył 8 przebiegów z surowych logów: logi na dysku 3–8 spóźnień powyżej 5 ms, największe 8–10 ms (wyjątek A4: 0), logi w pamięci 0 spóźnień w 2 przebiegach, największe 1–2 ms. We wszystkich 1198 z 1198 odstępów w tolerancji. Wynik 98,998 % z F2 liczył czas wpisu po `Send`, a REQ-19 liczy `timestamp_ns` pobierany przed `Send`. Rozwiązanie: D-042 → F3-04 |
| F3-02 | Tester | Plan testów integracyjnych, niezależny odbiorca ObjectList i DriverWarning, skrypt oceny (M-067) | zrobione, przyjęte po poprawkach F3-02a |
| F3-02a | Tester | Odbiorca: pusta kolejka, odbiór przez handler, zamykanie; skrypt zamieniający logi na dane do oceny (M-068) | zrobione, przyjęte: Orkiestrator przeczytał kod, powtórzył build odbiorcy z CAPI (exit 0, 0 ostrzeżeń), 17 testów skryptów, `ci` i `sanitizers` (exit 0; 67 zaliczonych, 1 pominięty). Nie uruchomiono na Machine1 → F3-04 |
| F3-03 | Developer Consumer | Wpis Debug z czasem przed i po każdej publikacji DriverWarning, potrzebny do REQ-14 i REQ-20 (D-041, M-069) | zrobione, przyjęte: Orkiestrator przeczytał zmianę, powtórzył build z CAPI (exit 0, 0 ostrzeżeń), `ci` i `sanitizers` (exit 0). Wpisów w działającej parze jeszcze nie sprawdzono → F3-04 |
| F3-04 | Integrator CAPI | Logi w pamięci podczas przebiegów (D-042) i wdrożenie odbiorcy testowego na Machine1 (M-070) | zrobione, przyjęte: Orkiestrator przeliczył 9 przebiegów z surowych logów i powtórzył własne: 66 s z odbiorcą (1260 z 1260 list zgodnych ze wzorcem, 0 spóźnień powyżej 5 ms, największa odchyłka okresu 0,76 ms, od `timestamp_ns` do powrotu z `Update()` najwyżej 2,0 ms), SIGKILL Providera (PASS), `ci` (exit 0, 68 testów). Zwykłe wdrożenie nie zawiera odbiorcy. Dla porównania w jednym przebiegu z logami na dysku opóźnienie sięgnęło 9,3 ms. Pomiary do macierzy robi F3-06. Nie sprawdzono: późnego startu odbiorcy, serii awarii z odbiorcą → F3-07 |
| F3-05 | Build & Quality | Test przecinka dziesiętnego pomijany w `ci` (brak locale `pl_PL.UTF-8`), odświeżenie `reports/static-analysis.md` (M-071) | zrobione, przyjęte: Orkiestrator powtórzył `ci` i `sanitizers` (exit 0, 68 testów, 0 pominiętych) i usunął locale: kontrola pominiętych testów kończy się błędem. clang-tidy 21 jednostek bez uwag, `-fanalyzer` skuteczny w 10 z 16 (D-030), 76 ostrzeżeń nieblokujących ocenionych z kodu jako fałszywe |
| F3-05a | Build & Quality | Odbiorca testowy w bramce clang-tidy (D-043, M-072) | zrobione, przyjęte: Orkiestrator powtórzył `ci` (exit 0, 68 testów, clang-tidy 22 jednostki z `receiver.cc`), `sanitizers` (exit 0), brak bazy i podłożony pominięty `Result` (oba zatrzymują bramkę). Nie sprawdzono świeżej kopii od pustego `build/` |
| F3-06 | Tester | Przebiegi integracyjne i pomiary na Machine1, poprawki skryptu oceny (M-073) | zrobione, przyjęte: Orkiestrator przeliczył z surowych plików 11 przebiegów. REQ-19: 3 z 3, wszystkie okresy w 40–60 ms (skrajne 47,976 i 52,015 ms). REQ-20: 3 z 3, najwyżej 2,644 ms przy limicie 20 ms. REQ-21: co najmniej 199 publikacji na 10 s w obu trybach. REQ-14: 150,1–150,4 ms. `ci` i `sanitizers` exit 0, 68 testów. Częstość ostrzeżeń (REQ-25) przy błędzie w każdej ramce nie dała się rozstrzygnąć ze znacznika logu; z czasu decyzji najmniejszy odstęp to 1000,054 ms, spełnione (D-044), wpis do macierzy w F3-08. Niesprawdzone: złe pliki z sondą, późny odbiorca, obiekt poza zasięgiem, `Deinitialize()`, REQ-28, obciążenie |
| F3-07 | Integrator CAPI | Skrypt przebiegów z seriami awarii, złym plikiem i późnym odbiorcą, potrzebny do REQ-24, 27 i 28 (M-074) | zrobione, przyjęte: Orkiestrator przeliczył przebiegi z surowych zdarzeń i powtórzył dwa własne. Wszystkie 41 zmierzonych wznowień w 688–1248 ms od sygnału przy limicie 2000 ms, bez nieplanowanych zakończeń aplikacji przy poprawnym pliku. `ci` exit 0, 68 testów. Odbiorca testowy ma dwie usterki (późne dołączenie kończy się kodem 1, SIGABRT przy zamykaniu bez usługi Providera), poprawia je Tester w F3-09; ocena REQ-28 i 24 też w F3-09 |
| F3-08 | Tester | Domknięcie REQ-25: częstość ostrzeżeń (D-044), obiekt poza zasięgiem, `Deinitialize()` (M-075) | zrobione, przyjęte: REQ-25 zaliczone. Orkiestrator sprawdził kod i surowy log: 200 z 200 list przyjętych, 380 obiektów poza zasięgiem bez ostrzeżenia, kontrolny błędny obiekt dał jedno. `main.cc` obu aplikacji zgodne z D-031 (przegląd). Odstępu ostrzeżeń o odrzuconej liście nie zmierzono na Machine1, ogranicza go ten sam kod; krótki pomiar w następnym zleceniu |
| F3-09 | Tester | Poprawki odbiorcy testowego, potem REQ-28, 24, 13 i 27, odstęp ostrzeżeń o odrzuconej liście, obciążenie informacyjnie (M-076) | zrobione, przyjęte: REQ-13, 24, 27 i 28 zaliczone, wszystkie REQ-01–REQ-28 mają w macierzy stan „zaliczone”. Orkiestrator odtworzył ocenę REQ-28 (33 z 33 PASS, wynik identyczny z plikiem Testera), testy skryptu oceny (14), `ci` i `sanitizers` (exit 0, 68 testów) i potwierdził w `nsomeip_runtime.cpp` przyczynę usterki późnego odbiorcy: przy starcie wyszukiwania CAPI porównuje wersję, a nie ID usługi. Informacyjnie pod obciążeniem 16 rdzeni okresy 47,2–52,7 ms. Niesprawdzone: seria zamknięć pod obciążeniem (poza REQ-28; znane ograniczenie, bez dalszych prób, D-045), dwie różne instancje u odbiorcy (tylko kod) |
| F3-10 | Integrator CAPI | Usunięcie obejścia „ZNANY BLAD” ze skryptu i nieaktualnych opisów odbiorcy (M-077) | zrobione, przyjęte: Orkiestrator przeczytał zmianę (błąd sondy znów daje kod 1), sprawdził oba przebiegi z f3-10 (błędny plik i późny odbiorca: kod 0 skryptu i sond, `capture_end`, 0 asercji i zakończeń sygnałem) i log `ci` (5 kroków, 68 testów). `ci` nie powtarzał, bo zmieniły się tylko skrypt i opisy (D-045: bez zbędnego obciążania komputera). Nie sprawdzono celowej awarii sondy |
| F3-11 | Architekt | Główny `README.md` i aktualizacja `docs/architecture.md` po F2–F3 (M-078) | zlecone |
| F3-12 | Build & Quality | Końcowy stan `reports/static-analysis.md` po F3-09 i F3-10 (M-079) | zlecone |
| F3-13 | Integrator CAPI | Podgląd ostrzeżeń na żywo w terminalu i kolorowe logi (D-046, M-080) | zlecone |
| dalej | Audytor | Audyt końcowy F3 | czeka na F3-11, F3-12 i F3-13 |

## F2 – implementacja: zamknięta 2026-12-16 (kontrakt v1.1, tag `contract-v1.1`; audyt F2-19: zamknąć z uwagami, AUD-15, 16 i 17 poprawione)

Bramka F2 (PASS): obie aplikacje i biblioteki zbudowane z CAPI z `-Werror`; testy jednostkowe `fcw_core` i `scenario_reader` przechodzą (`ci` → exit 0); scenariusze z oczekiwanymi wynikami w `data/scenarios/`; para FCW startuje razem na Machine1 i kończy się kodem 0 po SIGTERM.

Kolejność: najpierw audyt F1 i infrastruktura (wdrożenie, build z CAPI, bramka analizy). Po audycie: nagłówki `fcw_core` → równolegle implementacja, testy jednostkowe, `scenario_reader`, scenariusze → aplikacje.

| ID | Agent | Zadanie | Status |
|---|---|---|---|
| F1-12 | Audytor | Przegląd po F1 (reports/audit.md) | zrobione, przyjęte: „zamknąć z uwagami”, 0 blokujących, 2 ważne, 2 drobne. AUD-12, 13, 14 poprawione przez Orkiestratora; AUD-11 poprawione w F2-14 (D-033) |
| F2-01 | Integrator CAPI | Wspólne wdrożenie radar_provider + fcw_consumer (D-024), wzorzec celu dla Developerów | zrobione, przyjęte (na atrapach): `Running`, `ProviderOnly`, `ConsumerOnly` → kRunning, 53 z 53 list, kod 0 w 69–115 ms po SIGTERM, 0 ostrzeżeń w buildzie. Orkiestrator sprawdził logi i to, że ocena logów wykrywa zły kod wyjścia, za długi stop, pusty log i brak procesu. Wymaga `cmake/FcwCapi.cmake` z F2-02. Nie sprawdzono: prawdziwych aplikacji, wymuszonego kill po EXIT-TIMEOUT, pracy pod obciążeniem. Decyzja: D-028 |
| F2-02 | Build & Quality | Build aplikacji z CAPI w `cmake/FcwCapi.cmake` (`-isystem`), bramka clang-tidy i `-fanalyzer` dla aplikacji z CAPI | zrobione, przyjęte: w czystej kopii `ci` i `sanitizers` → exit 0, 66 z 66; plik `.cc` w `apps/radar_provider` bez buildu w kontenerze zatrzymuje `ci`; główny projekt z `FCW_WITH_CAPI=ON` w kontenerze → exit 0, 0 ostrzeżeń (sprawdzone przez Orkiestratora). Ograniczenie: `-fanalyzer` nie działa w plikach z `ara::com` (D-030). Nie sprawdzono na prawdziwych aplikacjach. Brak kontroli REQ-16 i REQ-17 → F2-10 |
| F2-03 | Developer Consumer | `fcw_core`: wszystkie nagłówki publiczne, CMake, `ttc` (M-036) | zrobione, przyjęte: `ci` → exit 0, 6 z 6 nagłówków kompiluje się osobno, stałe zgodne z wymaganiami (sprawdzone przez Orkiestratora). Testów jednostkowych jeszcze nie ma (F2-07). Decyzja: D-026 |
| F2-04 | Data engineer | Scenariusze, oczekiwane wyniki, pliki błędne, walidator (M-037) | zrobione, przyjęte: 21 scenariuszy, 8 plików błędnych; zestaw odtworzony dwa razy, identyczny z repo, walidator → exit 0. Orkiestrator porównał oczekiwane wyniki z `fcw_core`: 2643 ramki, 0 różnic (2 ramki `any` bez porównania poziomu) |
| F2-04a | Data engineer | Wyrównanie czytnika w Pythonie do D-027, 2 nowe pliki błędne (M-041) | zrobione, przyjęte: 21 poprawnych, 10 odrzuconych zgodnie z indeksem, zestaw odtworzony bez różnic |
| F2-05 | Developer Consumer | Reszta `fcw_core`: `object_validator`, `warning_logic`, komentarz D-025 (M-038) | zrobione, przyjęte: w czystej kopii repo `ci` i `sanitizers` → exit 0, clang-tidy i analyze 3 z 3 plików, własna próba Orkiestratora 44 z 44 sprawdzeń (progi, histereza, remisy, timeout, obie kolejności D-025). 11 nieblokujących ostrzeżeń analizatora przy `Expected`, prawdopodobnie fałszywych (D-018). Testy jednostkowe: F2-07 |
| F2-06 | Developer Provider | `libs/scenario_reader` (M-039) | zrobione, przyjęte: `ci` i `sanitizers` → exit 0. Orkiestrator porównał czytnik C++ z Pythonem na 20 032 plikach (ASan/UBSan): wszystkie różnice to 2 przypadki nieopisane w kontrakcie, dopisane do D-027 (10, 11) i zlecone jako F2-04b. Do `ci` wchodzi z F2-02 (główny CMakeLists.txt). `-fanalyzer` nie analizuje skutecznie `scenario_reader.cc` i `warning_logic.cc`; clang-tidy przechodzi |
| F2-07 | Tester | Testy jednostkowe `fcw_core`, `docs/test-traceability.md` (M-040) | zrobione, przyjęte: 41 testów, `ci` i `sanitizers` → exit 0, macierz zgodna z plikami testów. Próba Orkiestratora: 27 z 30 zepsutych wersji `fcw_core` wykrytych, 2 równoważne oryginałowi, 1 luka (cofnięty zegar w `CheckTimeout`) → F2-08 |
| F2-04b | Data engineer | Dwie ostatnie różnice czytnika w Pythonie (M-042) | zrobione, przyjęte: 21 poprawnych, 12 odrzuconych zgodnie z indeksem. Orkiestrator powtórzył porównanie czytników C++ i Python na 30 035 plikach: 0 różnic |
| F2-08 | Tester | Testy jednostkowe `scenario_reader`, test cofniętego zegara (M-043) | zrobione, przyjęte: 66 testów (24 czytnika), `ci` i `sanitizers` → exit 0. Próba Orkiestratora: 28 z 36 zepsutych wersji wykrytych, luka z cofniętym zegarem zamknięta; 7 ocalałych to brakujące przypadki → F2-08a, 1 poza kontraktem. Test przecinka dziesiętnego jest pomijany, gdy w systemie nie ma takiego locale; z tymczasowym `pl_PL.UTF-8` przechodzi |
| F2-08a | Tester | Brakujące przypadki w testach czytnika (M-045) | zrobione, przyjęte: 7 przypadków w istniejących testach, `ci` i `sanitizers` → exit 0. Orkiestrator powtórzył 7 ocalałych zepsutych wersji: wszystkie wykryte (razem 35 z 36, ostatnia poza kontraktem) |
| F2-09 | Developer Consumer | `libs/fcw_error_domain` (M-046) | zrobione, przyjęte: 19 kodów błędów, build w kontenerze → exit 0, 0 ostrzeżeń, próba wszystkich kodów OK, `ci` i `sanitizers` w czystej kopii → exit 0, 66 z 66 (sprawdzone przez Orkiestratora) |
| F2-10 | Build & Quality | Kontrole REQ-16 (pominięty `Result`) i REQ-17 (wyjątki) w `lint` (M-047) | zrobione, przyjęte: w czystej kopii `ci` i `sanitizers` → exit 0; Orkiestrator podłożył `throw`, `ValueOrThrow` i pominięty `Result`: wszystkie zatrzymują `lint`, te same słowa w komentarzu i napisie nie. Ograniczenia: `reports/static-analysis.md`, sekcja 2 |
| F2-10a | Build & Quality | Rzucające funkcje standardowe (`std::stoi`, `.at()`) w tej samej kontroli (M-048) | zrobione, przyjęte: w czystej kopii (bez niegotowych plików aplikacji) `ci` i `sanitizers` → exit 0; Orkiestrator podłożył `std::stoi`, `stod`, `stoul`, `.at(`, `->at(` i `rethrow_exception` w `libs/` i `apps/`: wszystkie zatrzymują `no-exceptions`, te same nazwy w komentarzu i napisie oraz `format_at(` nie. Niewykrywane, do przeglądu kodu: m.in. `substr`, `future::get`, `bad_alloc` (`reports/static-analysis.md`, sekcja 2) |
| F2-10b | Build & Quality | Dlaczego `-fanalyzer` jest nieskuteczny także w plikach aplikacji bez `ara::com` (M-053, M-058) | zrobione, przyjęte: analizator jest skuteczny w 10 z 16 jednostek (było 4), pozostałe 6 wypisuje log (D-030). Orkiestrator przeczytał cały diff i powtórzył `ci` oraz `sanitizers` → exit 0, 66 z 66. „Skuteczna” nie znaczy pełna: zakres i ograniczenia w `reports/static-analysis.md` |
| F2-11 | Developer Provider | Aplikacja `apps/radar_provider`, próba z atrapą Consumera (M-049) | zrobione, przyjęte: Orkiestrator przeczytał cały kod, powtórzył build z CAPI (exit 0, 0 ostrzeżeń), `ci` i `sanitizers` (exit 0; sanitizery nie obejmują aplikacji). Logi Developera: `ccrs.csv` 80 ramek → 80 list, wpisy cykli co 50 ms, od pierwszej do ostatniej ramki 3950 ms, usługa oferowana do SIGTERM, kod 0 w 132 ms; błędny plik → Error z wierszem 6, kod 1, 0 list; SIGTERM w opóźnieniu startu → kod 0 w 81 ms. Nie uruchomiono: błędnych argumentów, błędu `Send`, pracy pod obciążeniem. Nieskuteczny `-fanalyzer` nie blokuje (D-030), przyczyna → F2-10b |
| F2-12 | Developer Consumer | Aplikacja `apps/fcw_consumer`, próba z atrapą Providera (M-050, M-051) | zrobione, przyjęte: Orkiestrator przeczytał cały kod, powtórzył build z CAPI (exit 0, 0 ostrzeżeń), `ci` i `sanitizers` (exit 0; sanitizery nie obejmują aplikacji) i uruchomił prawdziwą parę na 9 scenariuszach: zmiany poziomu, TTC, id i chwile (±25 ms) zgodne z `*.expected.csv`, po końcu `kUnavailable`, kod 0 w 71–112 ms. Z 3 przebiegami Developera razem 12 scenariuszy. Nie sprawdzono: DriverWarning po stronie subskrybenta (REQ-20, REQ-21, wartość początkowa) → F3, ścieżek błędów `ara::`, pracy pod obciążeniem; restart Providera i SIGTERM tuż po znalezieniu usługi → F2-13 |
| F2-14 | Architekt | Kontrakt v1.0.1: same opisy (D-033, M-052) | zrobione, przyjęte: 4 pliki, Orkiestrator przeczytał cały diff; zmiany tylko w zakresie D-033, 27 REQ i nazwy stałych bez zmian, `.arxml` bez zmian. Tag `contract-v1.0.1` |
| F2-13 | Integrator CAPI | Prawdziwa para na Machine1: kolejność startu, restart Providera (D-032), SIGTERM tuż po znalezieniu usługi (M-054) | zrobione, przyjęte: obie kolejności startu po 3 przebiegi, 2 × 5 restartów Providera przy jednym procesie Consumera (degradacja 151 ms po ostatniej ramce, powrót przy pierwszej liście, poziomy zgodne), 78 zamknięć 0–163 ms po znalezieniu usługi: kod 0, najdłużej 138 ms. Orkiestrator policzył to osobno z surowych logów, powtórzył restart na `cut_in.csv` (3 ×) i start Providera jako pierwszego na `open_acc_low_ttc.csv` (2 ×), sprawdził, że ocena odrzuca zły oczekiwany poziom, `ci` → exit 0. Provider pierwszy: ramki wysłane przed znalezieniem usługi przepadają. Po SIGKILL Provider nie wstaje sam (D-036). 5 prób startu z F2-11 robił `fcw_set_state`, poprawione. Uwagi → F2-13a. Nie sprawdzono: SIGKILL Consumera, pracy pod obciążeniem |
| F2-13a | Integrator CAPI | Skrypty po F2-15: nowe teksty logów w `fcw_pair_test.sh` i `fcw_pair_eval.py`; `--stop-frame` sprawdzany także tam, gdzie nie jest używany (krótki scenariusz kończy się błędem); `fcw_run.sh` zostawia `/tmp/fcw_run` (M-057) | zrobione, skrypty przyjęte: Orkiestrator przeczytał cały diff i sprawdził ocenę na zepsutych kopiach logów (wykrywa wszystkie). Próby Integratora: oba przebiegi Providera pierwszego i `term` 2 × 40 zamknięć PASS. **Znaleziony błąd:** w 6 z 23 wspólnych zamknięć pary `fcw_consumer` kończy się sygnałem 11 w bibliotece CAPI, więc próby pary dają wtedy FAIL i tak zostaje (D-038). Naprawa → F2-18 |
| F2-15 | Developer Consumer | Teksty logów Consumera i domeny błędów po polsku (D-035, M-055) | zrobione, przyjęte: 44 teksty, Orkiestrator przeczytał cały diff (zmienione tylko teksty i podział wierszy), powtórzył build z CAPI (przyrostowy), `ci` i `sanitizers` → exit 0, 66 z 66, i przeczytał log pary na `invalid_objects.csv`: 11 wpisów Consumera po polsku, obie aplikacje kod 0. Nie uruchomiono: wpisów Error i odrzucenia całej listy. Skrypty prób → F2-13a |
| F2-16 | Integrator CAPI | Automatyczne wznawianie po awarii: próba i wdrożenie w konfiguracji platformy (D-037, D-039, M-056, M-060) | zrobione, przyjęte: platforma wznawia kolejne awarie w ok. 1 s, druga aplikacja pracuje bez restartu. Próby Integratora: 10 z 10 pojedynczych awarii, awaria obu naraz i w trakcie wznawiania, pętla 13 awarii, zły plik scenariusza; 6 przypadków pary PASS (provider-first i consumer-first dopiero po poprawce `fcw_set_state`: zatrzymanie grupy już będącej w `Off` zgłaszało błąd). Orkiestrator przeczytał cały diff i powtórzył: 6 z 6 awarii (sygnały 6, 9, 11, 15) na `ccrs.csv`, zatrzymanie zaraz po awarii (procesy i platforma zatrzymane), start ze złym plikiem, `kill` i `consumer-first` PASS, `ci` i `sanitizers` → exit 0, 66 z 66. Nie sprawdzono: pracy pod obciążeniem, awarii `emd` i `smd`. Pętla ze złym plikiem trwała 32 s (31 prób), ale bez 5 s obserwacji po zatrzymaniu (F2-20) |
| F2-17 | Architekt | Wymaganie o wznawianiu po awarii i projekt kontraktu v1.1, do zgody ludzi (D-037, D-039, D-040, M-061, M-062) | zrobione, przyjęte: ludzie zatwierdzili REQ-28, DEC-18 i DEC-19 (D-040). Orkiestrator porównał wpisany tekst z zatwierdzonym projektem: jedyna zmiana treści to wyjątek przy zatrzymaniu, który obejmuje też zatrzymanie jednej aplikacji. 28 REQ, 19 DEC, REQ-01–27 i `model/` bez zmian. Tag `contract-v1.1` |
| F2-18 | Developer Consumer | Zamykanie `fcw_consumer` bez sygnału 11, gdy Provider kończy w tej samej chwili (D-038, M-059) | zrobione, przyjęte: Consumer czeka 150 ms między `UnsetReceiveHandler` a `Unsubscribe`, żeby odpowiedź Providera przyszła, gdy subskrypcja jeszcze istnieje. 60 wspólnych zamknięć (55 consumer-first, 5 restart): oba kody 0, bez sygnału 11 (było 6 z 23), odpowiedź zawsze przed `Unsubscribe`, najdłużej 274 ms. `term` 40 z 40, najdłużej 267 ms. Build z CAPI, `ci` i `sanitizers` → exit 0, 66 z 66. Orkiestrator policzył sygnały w surowych logach i sam uruchomił Consumera bez Providera (3 ×, kod 0, najdłużej 109 ms). Próby na konfiguracji bez F2-16. Ryzyko: to obejście zależne od czasu, odpowiedź późniejsza niż 150 ms może znów wywołać awarię; pod obciążeniem nie sprawdzono |
| F2-19 | Audytor | Przegląd po F2 (reports/audit.md, M-063) | zrobione, przyjęte: „zamknąć z uwagami”, 0 blokujących, 1 ważne, 2 drobne; `ci` i `sanitizers` → exit 0, 66 z 66. AUD-15 → F2-20, AUD-16 → F2-21, AUD-17 poprawione przez Orkiestratora |
| F2-20 | Tester | `docs/test-traceability.md` po F2: kontrakt v1.1, REQ-28, podział na dowody z F2 i pracę na F3 (AUD-15, M-064) | zrobione, przyjęte: 28 z 28 REQ, 36 wierszy: 26 zaliczonych w F2, 8 częściowo, 2 na F3 (REQ-20, REQ-21). Orkiestrator sprawdził, że wskazane ścieżki logów istnieją, i przeliczył z surowych logów REQ-12, REQ-19 oraz 31 prób ze złym plikiem. Wniosek: REQ-19 ma w najgorszym pełnym przebiegu F2 98,998 % przy progu 99 % → F3-01 |
| F2-21 | Integrator CAPI | Linia copyright w `config/fcw/cmake/FcwCapiApp.cmake` (AUD-16, M-065) | zrobione, przyjęte: 1 dodany wiersz, 0 plików bez copyright, `ci` → exit 0, 66 z 66 (sprawdzone przez Orkiestratora) |
| – | Orkiestrator | `docs/learning.md` dla F2 | zrobione, zgodne z kodem według audytu F2-19 |

## F1 – projekt i kontrakty: zamknięta 2026-12-16 (kontrakt v1.0, tag `contract-v1.0`; audyt F1-12: zamknąć z uwagami)

Bramka F1: wymagania i kontrakty (ARXML, format scenariuszy) zatwierdzone przez ludzi i zamrożone.

- [x] Decyzje ludzi DEC-01, 02, 03, 11, 12, 13, 17 (D-019)
- [x] Decyzje ludzi DEC-04…10 i DEC-14…16 (D-020)
- [x] Szkic architektury i formatu scenariuszy (F1-04, F1-04a, przyjęte)
- [x] Decyzja ludzi: obiekt dalej niż 200 m i lista z samymi niepoprawnymi obiektami (D-022)
- [x] D-022 wprowadzone do wymagań, architektury i formatu scenariuszy (F1-04b, przyjęte)
- [x] Szkic ARXML interfejsów (F1-06, przyjęty)
- [x] Próba kontraktu: ara-gen, kompilacja i przesłanie przez ara::com (F1-07, PASS)
- [x] Ostatnie poprawki i przegląd spójności przed zamrożeniem (F1-08, przyjęte)
- [x] `StartFindService` na Machine1 i powtórka próby kontraktu (F1-09, PASS: a/b/c po 3 przebiegi, 150 cykli zamknięcia, próba kontraktu 3/3; logi i `ci` sprawdzone przez Orkiestratora). Znaleziony błąd CAPI: `StopFindService` przy zamykaniu może się zakleszczyć → reguła: Stop zaraz po znalezieniu usługi
- [x] Zgoda ludzi na zamrożenie (Q-008 → D-023, 2026-12-16; warunek: F1-09 PASS i F1-10)
- [x] Poprawka słów w REQ-13 (F1-10, przyjęte; wymagania v0.3.1; REQ-27 dopasowane do tego samego kryterium, mieści się w punkcie 6 zgody D-023)
- [x] Zamrożenie: reguła `StopFindService` w architekturze 4.1, wersje 1.0 i znaczniki w 6 plikach (F1-11, przyjęte; tag `contract-v1.0`)

## F0 – platforma: zamknięta 2026-12-15 (bramka PASS, uwagi z audytu poprawione)

Bramka F0:

- [x] CAPI zbudowane (sygnał ludzi 2026-12-15, P-007) (build, pack, instalacja SDK) – ludzie, zrobione
- [x] Klient `helloworld-cm` startuje na Machine1 (serwer jest tylko na Machine2, D-008) – PASS (F0-07): `kRunning` w logu, FG Driving/Off OK, `EMD exited with 0`. Uwaga: sample przy Off wisi na serwerze i dostaje SIGKILL po ExitTimeout 5 s – zachowanie sampla, nie platformy
- [x] Dwie nasze puste aplikacje (Provider, Consumer) wymieniają jeden event przez `ara::com` na Machine1 – PASS (F0-07): 15 różnych wartości w 15 s (próg 5), oba procesy kRunning i exit 0 po SIGTERM, build z -Werror bez ostrzeżeń. Sprawdzone przez Orkiestratora w `~/OpenBot/Shared/fcw_logs/f0/`

Bramkę sprawdza Orkiestrator komendą i logami, nie deklaracją.

## Zadania F0

| ID | Agent | Zadanie | Status |
|---|---|---|---|
| F0-00 | Orkiestrator | Struktura repo, AGENTS.md, dokumenty w docs/ | zrobione |
| F0-01 | Integrator CAPI | Rozpoznanie CAPI (tylko czytanie), szkic skilla capi-integration, propozycja montowania repo w kontenerze, plan pustych aplikacji | zrobione, przyjęte (SKILL.md, f0_plan.md) |
| F0-05 | Integrator CAPI | Przygotowanie smoke F0 w apps/f0_smoke/ + scripts/ (bez uruchamiania) | zrobione statycznie, nic nie uruchomione; sprawdzone przez Orkiestratora: bash -n 6/6, XML 11/11, clang-format i cpplint OK, ~/merit/capi czysty. Brak copyright w 8 plikach CMake → poprawka F0-05a zrobiona (sprawdzone grep). Przyjęte. 15 punktów [NIEPEWNE] do sprawdzenia przy pierwszym uruchomieniu |
| F0-02 | Architekt | Szkic wymagań REQ-xx w docs/requirements.md (bez ARXML) | zrobione: DRAFT v0.1, 27 REQ, 17 decyzji DEC-01…17 dla ludzi |
| F0-03 | Data engineer | Pobranie i rozpoznanie Open ACC, raport kolumn, propozycja wyliczeń | zrobione, merytorycznie przyjęte: 7/7 archiwów (870,8 MB), MD5 zgodne; sprawdzone przez Orkiestratora niezależnie: MD5, CRC, 44 207 wierszy Casale bez braków, odcinek 60 s z min. TTC 27,703 s. Do wykluczenia 3 wadliwe CSV: AstaZero `ASta_040719_platoon3.csv`, `…platoon7.csv`, Cherasco `JRC-Cher_240918_rec1_part2_highway.csv` |
| F0-03a | Data engineer | Linia copyright w tools/scenario_gen/ (D-012) | zrobione; grep i `--help` → exit 0 (sprawdzone przez Orkiestratora) |
| F0-09 | Orkiestrator | docs/learning.md dla F0 | zrobione |
| F0-10 | Audytor | Przegląd po F0 (reports/audit.md) | zrobione, przyjęte: „zamknąć z uwagami”, 0 blokujących, 4 ważne, 6 drobnych. AUD-08, 09, 10 poprawione przez Orkiestratora; AUD-01 doprecyzowany (przebieg 2: oba Update po Subscribe doszły) |
| F0-11 | Architekt | Poprawki docs/requirements.md (AUD-01…05), DRAFT v0.1.4 | zrobione, przyjęte (diff sprawdzony przez Orkiestratora; 27 REQ, 17 DEC, decyzje DEC nadal czekają na ludzi) |
| F0-12 | Integrator CAPI | Poprawki skilla i komentarzy f0_smoke (AUD-01, AUD-06) | zrobione, przyjęte; `ci` → exit 0 (sprawdzone przez Orkiestratora). Komentarze w provider/src/main.cc przebuduje build F1-01; sekcja j skilla powstanie w F1-01 |
| F0-12a | Integrator CAPI | Pozostałe nieaktualne [NIEPEWNE] w f0_smoke/cmake i scripts/ | zrobione, przyjęte: 4 z 4 miejsc wyjaśnione, zmienione tylko komentarze (w commicie F1-01) |
| F0-14 | Integrator CAPI | SCHEDULING-POLICY RR → SCHED_OTHER w manifestach f0_smoke (emd odrzucał RR i ustawiał Other) | zrobione, przyjęte: 8 z 8 wpisów, 0 wystąpień „Invalid SchedulingPolicy” w nowych logach emd (wcześniej 38), `f0_run` PASS, `ci` → exit 0 |
| F0-13 | Build & Quality | Aktualizacja reports/static-analysis.md (AUD-07) | zrobione, przyjęte; `ci` → exit 0 (9 plików w format-check i cpplint). clang-tidy i `-fanalyzer` nie sprawdzają dziś żadnego pliku C++ (opisane w raporcie) |
| F0-04 | Build & Quality | .clang-format, .clang-tidy, CPPLINT.cfg, szkielet CMake dla fcw_core bez CAPI | zrobione; `cmake --workflow --preset ci` → exit 0 (sprawdzone przez Orkiestratora) |
| F0-04a | Build & Quality | Regex kodu generowanego na `/gen/`, uzgodnienie trybu z CAPI z Integratorem | zrobione; `ci` → exit 0 (sprawdzone przez Orkiestratora); clang 19 (D-013) |
| F0-04b | Build & Quality | Linia copyright w CMakeLists.txt, cmake/* (D-012, reguła obejmuje *.cmake) | zrobione; grep i `ci` → exit 0 (sprawdzone przez Orkiestratora) |
| F0-07 | Integrator CAPI | Uruchomienie bramki F0: recreate kontenera + SDK (D-007), (A) klient helloworld-cm na Machine1, (B) para f0_smoke przez ara::com; logi w ~/OpenBot/Shared/fcw_logs/f0/ | zrobione, przyjęte; bramka F0 PASS (logi sprawdzone przez Orkiestratora). 14 z 15 [NIEPEWNE] wyjaśnione, otwarte: zmienna `proxy=` ze STARTUP-CONFIG sampla |
| F0-06 | Integrator CAPI | Test w działaniu: (1) bity double z NaN/±inf/-0.0/subnormalną przez SOME/IP (REQ-13); (2) field notifier+getter: Update przed Offer, kolejne Update, późny subskrybent, Get (REQ-24, DEC-12) | zrobione, przyjęte (logi sprawdzone przez Orkiestratora): REQ-13 PASS (11 wartości bit w bit, 4/4), DEC-12 (c) PASS a–d (4/4). Finding: event subskrybowany przed fieldem gubi wartość początkową fieldu → reguła: fieldy przed eventami + Get() po Subscribe |
| F0-08 | Architekt | Wyniki F0-06 do docs/requirements.md (DRAFT v0.1.3): REQ-13 bez [ZALEŻY OD WERYFIKACJI CAPI], DEC-12 (c) potwierdzony, reguła subskrypcji | zrobione, przyjęte: DRAFT v0.1.3, REQ-13 bez oznaczenia weryfikacji, reguła subskrypcji jako uwaga w REQ-24 (27 REQ, 17 DEC bez zmian) |
| F0-04c | Build & Quality | Potwierdzenie gen/ w komentarzach i raporcie; fcw_quality.py pomija ukryte katalogi i drzewa buildu (ci wracał 1 po buildzie F0) | zrobione; `ci` → exit 0 (sprawdzone przez Orkiestratora) |

Pierwszy commit: `6b354b4` (szkielet, dokumenty, REQ DRAFT, skill capi-integration, konfiguracja jakości).

Przekazania na F2: bramka clang-tidy i `-fanalyzer` dla aplikacji z CAPI wg propozycji w `reports/static-analysis.md`, sekcja 5 (dziś pominęłaby je po cichu); reguły D-017 i D-018 w zleceniach Developerów; każdy cel musi mieć `fcw_target_defaults`, bez niego `analyze` tylko ostrzega; proponowany `libs/fcw_core/CMakeLists.txt` od B&Q dla Developera Consumer – treść w `docs/ai/prompts.md` (M-007). Z F1-08 (E2): w teście REQ-21 Tester sprawdza tylko dolny próg 190 publikacji, bez górnego (przy samych złych listach w degradacji mogą być do 2 publikacji na 50 ms).

Developerzy i Tester: bez zadań w F0.

## Zadania zaplanowane po F0: wykonane

| ID | Agent | Zadanie | Status |
|---|---|---|---|
| F1/F2 | Integrator CAPI | EXIT-TIMEOUT-VALUE w manifestach > 1 s (kShutdownTimeoutMs, REQ-26); aplikacje nie zgłaszają kTerminating (deprecated w R20-11) | zrobione w F2-01: 2.0 s w manifestach obu aplikacji, `kTerminating` nie występuje w kodzie aplikacji (audyt F2-19) |

## Notatki z F1 (historia) i przekazania na F3

Punkty bez dopisku „F2” albo „F3” są zamknięte.

- Kandydat do następnej wersji kontraktu, tylko za zgodą ludzi (Architekt, 2026-12-16): w `model/scenario_format.md`, sekcja 6, dopuścić `any` także dla ramki przyjętej 150 albo 200 ms po ostatniej przyjętej, gdy histereza i powrót z degradacji dają różny poziom, oraz w następnych ramkach, aż oba warianty się zrównają. To zmiana reguły, więc nie wchodzi w Q-009 (tam tylko opis znacznika). Na razie wystarcza D-025; Architekt niezależnie doszedł do tego samego.
- Architekt: propozycja odwzorowania Open ACC na kontrakt (`distance_m` = IVS, `rel_speed_mps` = lider − naśladowca, ujemna przy zbliżaniu) w `tools/scenario_gen/open_acc_report.md`; do ustalenia zapis TTC przy równej prędkości i oddalaniu.
- F1-01, Integrator CAPI (zrobione, przyjęte; percentyle przeliczone niezależnie przez Orkiestratora z CSV): 12000 z 12000 próbek. Odbiór przez handler: p99 ok. 1,2 ms, max 9,5 ms. Odpytywanie co 20 ms: p99 20,8 ms, ok. 95 % poniżej 20 ms. `Update()` bez zmiany wartości wysyła notyfikację (60 z 60). Szczegóły: skill capi-integration, sekcja j.
- F1-02, Architekt (zrobione, przyjęte; diff i liczby sprawdzone przez Orkiestratora z CSV): DRAFT v0.1.5. DEC-12 gotowa do decyzji ludzi: field, 20 ms, odbiór przez handler. Suma zmierzonych maksimów przesłania i wysłania ostrzeżenia to ok. 18,5 ms, bez obliczeń, które nie są jeszcze zmierzone.
- Tester, F3: w REQ-20 liczy się tylko pierwsza publikacja dla danej listy; wartość początkowa fieldu i powtórzenia niosą stary znacznik czasu.
- F1-03, Build & Quality (zrobione, przyjęte; podłożone błędy powtórzone przez Orkiestratora w kopii repo): `analyze` zawsze z -O0, „POMINIĘTE” przy 0 jednostek, `ci` → exit 0. Zasady: D-018.
- F1-05, Architekt (zrobione, przyjęte; 27 REQ, 17 DEC, treść wymagań bez zmian): DRAFT v0.1.6.
- F1-06, Architekt (zrobione, przyjęte jako szkic; Orkiestrator sprawdził poprawność XML, 13 z 13 odwołań oraz pola i typy względem docs/architecture.md; zgodności ze schematem AUTOSAR nie powtarzał): model/*.arxml, model/README.md.
- F1-07, Integrator CAPI (zrobione, przyjęte): kontrakt v0.1 generuje się i przesyła na Machine1, 64 z 64 list i 6 z 6 ostrzeżeń bez zmian. Orkiestrator porównał zapisy nadawcy i odbiorcy niezależnie od skryptu oceniającego i sprawdził na zepsutych kopiach, że skrypt wykrywa błędy (8 z 8). Nie sprawdzono: sieci między maszynami, IAM, wymuszonej kolejności startu, pracy pod obciążeniem.
- F1-08, Architekt (zrobione, przyjęte; w ARXML zmienił się tylko opis i komentarz, 27 REQ, 17 DEC, `ci` → exit 0): wymagania v0.3, architektura v0.4, format scenariuszy v0.4, `fcw_types.arxml` v0.2, README kontraktu v0.2.
- F1-09, Integrator CAPI (zrobione, przyjęte, M-030): `StartFindService` (REQ-23) z nadawcą przed i po odbiorcy oraz bez nadawcy; powtórka próby na bieżącym `model/`. Dotąd obie pary próbne używały `FindService` w pętli.
- Zrobione w F1-10 i F1-11 (poza znacznikami propozycji: AUD-11, Q-009), Architekt: REQ-13 „niezgodny z `model/scenario_format.md`” zamiast „nie da się sparsować składniowo” (format odrzuca też zły krok czasu, inny cykl i złą liczbę wierszy); znaczniki propozycji na zatwierdzone; status „zamrożone”.
- F3, Tester: przy samych złych listach w degradacji Consumer może publikować do 2 razy na 50 ms (REQ-21). Nie dodawać górnego limitu liczby publikacji.
- Ustalone w D-024 (Integrator CAPI, F2-01): projekt zbiorczy, który wdraża radar_provider i fcw_consumer razem (propozycja Integratora; układ sprawdza F2-01). Ścieżka scenariusza w manifeście musi być bezwzględna.
- F3, Tester: start w różnej kolejności (REQ-23). W F1-07 procesy startowały razem.
- F1-04, Architekt (zrobione, przyjęte jako szkic; twierdzenia o wątku handlera i kolejce sprawdzone w kodzie CAPI): docs/architecture.md, model/scenario_format.md.
- F1-04a, Architekt (zrobione, przyjęte; 27 REQ, 17 DEC, sens wymagań bez zmian): architektura v0.2, wymagania v0.1.7, format scenariuszy v0.2. Błąd pliku scenariusza niesie numer wiersza aż do logu.
- F1-04b, Architekt (zrobione, przyjęte; 27 REQ, 17 DEC): wymagania v0.2, architektura v0.3, format scenariuszy v0.3.
- Skutek D-022 (do wiadomości): gdy obiekt wyjdzie poza 200 m, ostrzeżenie gaśnie od razu, jak przy pustej liście. Dotyczy tylko zbliżania szybszego niż ok. 44 m/s, bo przy wolniejszym TTC na 200 m przekracza 4,5 s.
- Priorytet 12 przy SCHED_OTHER to nice 8 (`ps`), więc pod obciążeniem FCW dostanie mniej czasu procesora niż procesy z nice 0. Uwzględnić, jeśli REQ-20 będzie mierzone pod obciążeniem.
- F3, Tester z Integratorem: potrzebny testowy odbiorca DriverWarning (kod w `tests/`, manifest w `config/`). Bez niego nie da się sprawdzić REQ-20, REQ-21 i wartości początkowej `kUnavailable`.
- F3: powtórzyć pomiar opóźnienia na prawdziwej ObjectList, razem z obliczeniami i wysłaniem DriverWarning.

- Architekt: w propozycji formatu scenariuszy ustalić zapis NaN. Porównanie bitowe w teście REQ-13 jest możliwe tylko, gdy format pozwala zapisać bity; inaczej test sprawdza, że odebrana wartość jest NaN.

## Otwarte pytania między agentami

- Architekt → Integrator: odpowiedziane (b) i (c) z przeglądu kodu, wpisane do REQ v0.1.2; (a) i field w działaniu → F0-06.

- Build & Quality → Integrator: tryb z CAPI – odpowiedziane. (a) f0_smoke przez `build.sh -i` (nie przyjmuje dodatkowych argumentów CMake; `make install` konieczny), tryb CAPI FCW: bezpośredni cmake z toolchainem SDK, do ustalenia w F2; (b) f0_smoke to osobny projekt; (c) pip w kontenerze: nie teraz, zostaje D-010 (decyzja Orkiestratora); (d) `gen/` = `${PROJECT_BINARY_DIR}/gen/<exe>/{includes,net-bindings}` potwierdzone w flags.make po buildzie F0-07: `.build/<app>/gen/<exe>/{includes,net-bindings}` wyłącznie jako `-isystem`; build F0 przeszedł z `-Werror`, 0 ostrzeżeń. Wyjątek: `-I…/ara-sysroot/usr/include` z SDK zwykłym -I (do obsłużenia w FcwCapi.cmake, krok 3 planu).

## Blokady

- Brak. Sygnał „CAPI gotowe” od ludzi 2026-12-15 (P-007); blokada na `~/merit/capi` zdjęta, w kontenerze pracuje tylko Integrator (F0-07).

## Otwarte pytania do ludzi

- Brak.


Rozstrzygnięte: Q-009 → D-033, Q-008 → D-023, Q-007 → D-022, Q-004 → D-019 i D-020, Q-001 → D-007, Q-002 → D-008, Q-003 → pierwszy commit 2026-12-15, Q-005 → D-010 (venv zostaje), Q-006 → D-012 (copyright z nazwiskami).
