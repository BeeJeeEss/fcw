# Czego się uczymy – po każdej fazie

Prowadzi: Orkiestrator. Po zamknięciu fazy: co studenci mają rozumieć i umieć wyjaśnić na zaliczeniu, z odnośnikami do plików.

## F0 – platforma

Bramka F0 przeszła 2026-12-15 (F0-07). Ścieżki zaczynające się od `samples/`, `isoft/`, `com/`, `exec/` są względem `~/merit/capi`, pozostałe względem tego repo. Szczegóły i źródła: `.claude/skills/capi-integration/SKILL.md`.

### 1. Jak powstaje środowisko CAPI

Build (kompilacja źródeł do `build/`) → pack (jeden plik instalacyjny `SDK-*.run`) → instalacja SDK → build aplikacji → konfiguracja maszyny → uruchomienie.

- Wszystko dzieje się w kontenerze deweloperskim, żeby każdy miał ten sam kompilator (g++ 9.4.0, C++14).
- SDK leży w katalogu domowym kontenera, więc odtworzenie kontenera je kasuje. `build/` leży na dysku hosta i zostaje (D-007).
- Trzy skrypty SDK: `build.sh` buduje aplikację, `config.sh` zamienia modele ARXML w konfigurację maszyny, `run.sh` startuje platformę i przełącza stany. Nasze odpowiedniki: `scripts/f0_build.sh`, `f0_config.sh`, `f0_run.sh`.

### 2. Co opisuje ARXML, a co kod

Kod mówi, **co** aplikacja robi. ARXML mówi, **z kim** się łączy, **gdzie** i **kiedy** działa.

| Pytanie | Plik w `apps/f0_smoke/model/` |
|---|---|
| Jakie dane oferuje usługa? | `library_common/f0_service_interfaces.arxml` |
| Jak te dane idą po sieci (identyfikatory SOME/IP)? | `library_common/f0_service_interfaces_someip_deployments.arxml` |
| Jaki program ma jaki port (P-PORT oferuje, R-PORT korzysta)? | `app/f0_provider_design.arxml`, `app/f0_consumer_design.arxml` |
| W którym stanie i na której maszynie działa proces? | `library_for_machine1_integration/f0_provider_deployment.arxml` (i `f0_consumer_…`) |
| Która instancja usługi? | `library_for_machine1_integration/f0_service_instances_someip_deployments.arxml` |

Kod łączy się z modelem przez *instance specifier*, czyli tekst `<program>/<komponent>/<port>`, np. `f0_provider/provider/counter_PPort` (`apps/f0_smoke/provider/src/main.cc:34`). Literówka w nim psuje połączenie mimo poprawnej kompilacji.

### 3. Co robi `ara-gen`

Z interfejsu w ARXML generuje klasy C++: **skeleton** dla strony, która oferuje usługę, i **proxy** dla strony, która z niej korzysta. Pliki trafiają do `.build/<app>/gen/`. Nie edytujemy ich: zmieniamy ARXML i generujemy ponownie.

### 4. Jak dwie aplikacje wymieniają dane

```text
f0_provider                        f0_consumer
OfferService()   ── ogłoszenie ──> FindService()
                 <── zapis ─────── Subscribe(10)
counter.Send(n)  ── SOME/IP ─────> GetNewSamples()
```

- Provider: `apps/f0_smoke/provider/src/main.cc:75-121`. Consumer: `apps/f0_smoke/consumer/src/main.cc:61-111` i `:149-159`.
- Kolejność startu nie jest gwarantowana, dlatego Consumer szuka usługi w pętli.
- **Event** to wiadomość: kto podłączy się później, starszych nie dostanie. W naszym teście zginęła tak wartość 0.
- **Field** to wartość ze stanem: nowy odbiorca dostaje ją po podłączeniu, w teście po ok. 22 ms (F0-06; w tym do 20 ms czekania, bo testowy odbiorca sprawdzał nowe dane co 20 ms). To powód propozycji DEC-12. Przed `OfferService()` trzeba ją ustawić przez `Update()`.

### 5. Kto uruchamia i zatrzymuje aplikacje

Robi to **Execution Management** (proces `emd`), nie człowiek z terminala.

- Proces jest przypisany do stanu *function group*, np. `F0Group.Running`. Zmiana stanu startuje lub zatrzymuje procesy.
- Aplikacja zgłasza `kRunning` przez `ara::exec` (`provider/src/main.cc:98`), żeby platforma wiedziała, że start się udał.
- Zatrzymanie to sygnał SIGTERM. Kto nie skończy w 5 s (domyślny limit), dostaje SIGKILL. Tak kończy klient `helloworld-cm`, który czeka na nieobecny serwer. Nasze aplikacje obsługują SIGTERM i kończą się kodem 0.

### 6. Błędy bez wyjątków

Funkcje `ara::` zwracają `ara::core::Result`: wartość albo błąd. Najpierw sprawdzamy `if (!result)`, dopiero potem bierzemy `Value()`. Błąd trzeba też zrozumieć: w CAPI `GetNewSamples()` zwraca `kMaxSamplesReached` także wtedy, gdy kolejka jest po prostu pusta (`consumer/src/main.cc:95-103`).

### 7. Dane Open ACC

- Dane pokazują zwykłą jazdę za liderem, bez etykiet „tu powinno być ostrzeżenie”. Oczekiwane wyniki policzymy z wymagań, nie z kodu.
- `rel_speed_mps = prędkość lidera − prędkość naśladowcy`, więc ujemna oznacza zbliżanie. `TTC = odległość / −rel_speed_mps`, tylko przy zbliżaniu. To propozycja, kontrakt zatwierdzimy w F1.
- Zgodne MD5 znaczy tylko „pobraliśmy to samo, co opublikowało JRC”. Trzy pliki CSV są uszkodzone już w opublikowanych archiwach. Szczegóły: `tools/scenario_gen/open_acc_report.md`.

### Sprawdź się

1. Czym różni się proxy od skeletonu i kto którego używa?
2. Co trzeba zmienić i uruchomić ponownie, żeby `counter` miał inny typ?
3. Dlaczego Consumer odebrał 15 wartości, a Provider wysłał 16?
4. Dlaczego poziom ostrzeżenia lepiej pasuje do fieldu niż do eventu?
5. Co się stanie, gdy aplikacja zignoruje SIGTERM?
6. Lider jedzie 20 m/s, my 25 m/s, odstęp to 30 m. Ile wynosi `rel_speed_mps`, a ile TTC? (−5 m/s, 6 s)

## F1 – wymagania i kontrakty

Bramka F1 przeszła 2026-12-16: kontrakt v1.0 zamrożony (D-023, tag `contract-v1.0`). Pliki: `docs/requirements.md`, `docs/architecture.md`, `model/`.

### 1. Po co zamrażamy kontrakt

W F2 cztery osoby (agenci) piszą kod jednocześnie: Provider, Consumer, Tester i Data engineer. Każda z nich opiera się na tych samych nazwach pól, typach, jednostkach i formacie pliku. Gdyby to zmieniało się w trakcie, części nie pasowałyby do siebie. Dlatego zmiana po zamrożeniu wymaga zgody ludzi i przechodzi tylko przez Architekta.

Kontrakt to trzy rzeczy:

| Część | Plik | Co ustala |
|---|---|---|
| Interfejsy i typy | `model/fcw_types.arxml`, `model/fcw_service_interfaces.arxml` | jakie dane płyną: ObjectList (event) i DriverWarning (field) |
| Format scenariusza | `model/scenario_format.md` | jak wygląda plik CSV, który odtwarza Provider |
| Wymagania | `docs/requirements.md` (27 REQ) | co system musi robić i jak to sprawdzimy |

Identyfikatory SOME/IP i porty (`config/someip/`) to wdrożenie, nie kontrakt: zmieniają się bez zmiany kodu aplikacji.

### 2. Wymaganie a decyzja

- **REQ** mówi, co system musi zrobić, i ma sposób sprawdzenia (unit, integration, review). Wymaganie bez sposobu sprawdzenia to życzenie.
- **DEC** to wybór, którego nie rozstrzyga norma ani technika, np. próg 4,0 s. Takie wybory należą do ludzi (D-019, D-020, D-022). Agent może tylko zaproponować i uzasadnić.
- Skutki decyzji trzeba pokazać przed zgodą. Reguła o obiektach dalej niż 200 m wyszła dopiero przy szkicu architektury i wróciła do ludzi jako osobne pytanie (D-022).

### 3. Logika FCW w liczbach

| Stała | Wartość | Po co |
|---|---|---|
| `kPreliminaryTtcS`, `kCollisionTtcS` | 4,0 s i 3,0 s | progi ostrzeżenia wstępnego i kolizyjnego |
| `kTtcHysteresisS` | 0,5 s | ostrzeżenie nie miga, gdy TTC drga przy progu |
| `kMaxDistanceM` | 200 m | dalszy, poprawny obiekt jest „poza zasięgiem”, a nie błędny |
| `kMinQualityPct` | 50 % | niższa jakość = obiekt niepoprawny |
| `kDataTimeoutMs` | 150 ms | brak poprawnej listy przez 3 cykle → `kUnavailable` |

Najważniejsza zasada bezpieczeństwa: **brak danych albo złe dane nigdy nie mogą wyglądać jak „brak zagrożenia”**. Stąd `kUnavailable` przy timeoucie, odrzucenie listy z samymi złymi obiektami i traktowanie nieznanego poziomu jak `kUnavailable`.

### 4. Logika bez `ara::`

`fcw_core` i `scenario_reader` nie znają `ara::`, nie czytają zegara i nie tworzą wątków (`docs/architecture.md`, 2.1). Dzięki temu da się je testować na zwykłym komputerze, bez CAPI, z czasem podawanym przez test. Aplikacje tylko łączą tę logikę z platformą i zamieniają błędy bibliotek na `ara::core::Result` (2.2).

### 5. Sprawdzić kontrakt, zanim się go zamrozi

Próba F1-07 wygenerowała kod z naszego ARXML i przesłała dane między dwoma procesami. Wyszły z niej rzeczy, których nie było widać na papierze:

- Lista z 33 obiektami przechodzi przez `ara::com` bez błędu. Limit 32 musi więc pilnować aplikacja (REQ-12), nie platforma.
- `ara::com` nie sprawdza, czy wartość enuma mieści się w zakresie. Odbiorca musi to zrobić sam.
- Wygenerowane struktury nie mają wartości początkowych, więc w kodzie piszemy `ObjectListType list{};`.

### 6. Platforma też ma błędy

F1-09 sprawdziło `StartFindService`, czyli szukanie usługi z powiadomieniem zamiast odpytywania w pętli. Działa, ale `StopFindService` przy zamykaniu może się zakleszczyć z wątkiem CAPI, a wtedy `emd` zabija proces po limicie czasu. Przyczynę znaleziono w kodzie CAPI (`nsomeip_runtime.cpp`), a nie zgadując. Obejście: zatrzymać szukanie zaraz po znalezieniu usługi (`docs/architecture.md`, 4.1). Lekcja: błąd widoczny raz na wiele prób trzeba wywołać celowo (tu 150 cykli zamknięcia), inaczej nie wiadomo, czy poprawka działa.

### 7. Dwa wątki w Consumerze

Handler odbioru danych i handler `StartFindService` działają w wątku CAPI, a nie w `main`. Pętla główna pilnuje timeoutu, bo gdy Provider milczy, żaden handler się nie wywoła. Wspólne dane (ostatnia lista, czas, poziom) chroni mutex (`docs/architecture.md`, sekcja 5).

### Sprawdź się

1. Dlaczego zmiana portu SOME/IP nie jest zmianą kontraktu, a zmiana typu `distance_m` jest?
2. Jedyny obiekt jest 250 m przed nami i ma poprawne dane. Jaki poziom zgłosi system? (`kNone`: lista przyjęta, działa jak pusta, REQ-09, REQ-10) A gdy ten obiekt ma jakość 30 %, a poprzedni poziom to `kPreliminary`? (lista odrzucona, zostaje `kPreliminary`; po 150 ms bez poprawnej listy `kUnavailable`, REQ-11, REQ-12, REQ-14)
3. Poziom to `kCollision`, a TTC rośnie do 3,4 s. Co zgłosi system i dlaczego?
4. Provider przestaje wysyłać dane. Najpóźniej po ilu ms od ostatniej poprawnej listy pojawi się `kUnavailable`? (150 ms + jeden cykl 50 ms = 200 ms, REQ-14)
5. Dlaczego `fcw_core` nie może sam czytać zegara?
6. Czemu nie wystarczy, że próba przeszła raz, gdy szukamy błędu przy zamykaniu?

## F2 – implementacja

Stan na 2026-12-16: obie aplikacje działają razem na Machine1, testy jednostkowe przechodzą (66, w tym jeden pomijany bez polskiego locale), faza zamknięta po audycie F2-19. Kontrakt w wersji 1.1 (D-040). Pliki: `apps/radar_provider/`, `apps/fcw_consumer/`, `libs/`.

### 1. Droga jednej ramki

```text
plik CSV -> scenario_reader -> radar_provider --ObjectList--> fcw_consumer -> fcw_core -> DriverWarning
            (sprawdza plik)    (co 50 ms)      (event)        (odbiór)       (TTC, poziom)   (field)
```

| Krok | Gdzie w kodzie |
|---|---|
| Wczytanie i sprawdzenie całego pliku przed `kRunning` | `apps/radar_provider/main.cc:60-64` |
| Wysłanie ramki w jej terminie | `apps/radar_provider/provider_app.cc:119-129` |
| Pobranie list z kolejki CAPI | `apps/fcw_consumer/object_list_receiver.cc:109-134` |
| Sprawdzenie listy, TTC i poziom | `libs/fcw_core/src/warning_logic.cc:73-127` |
| Publikacja ostrzeżenia | `apps/fcw_consumer/consumer_app.cc:124-142` |

Termin ramki k to `początek + k × 50 ms`, a nie „poprzednia ramka + 50 ms”. Dzięki temu małe opóźnienia się nie sumują (REQ-19).

### 2. Pętla Consumera

Pętla (`consumer_app.cc:66-75`) robi zawsze to samo: czeka, sprawdza połączenie, przetwarza listy, sprawdza timeout.

- Handler w wątku CAPI tylko ustawia znacznik i budzi pętlę (`object_list_receiver.cc:195-201`). Obliczenia robi `main`, więc logika nie potrzebuje blokad.
- Listy są przetwarzane **przed** timeoutem. Inaczej świeża lista mogłaby zostać przykryta przez `kUnavailable`.
- Najpierw publikacja, potem wpis do logu, żeby log nie opóźniał ostrzeżenia (REQ-20).
- `NextDeadlineNs` ogranicza czekanie do 50 ms, dlatego SIGTERM działa szybko.

### 3. Histereza w kodzie

`NextLevel` (`warning_logic.cc:35-48`) ma dwa zestawy progów: wejście (3,0 s i 4,0 s) i wyjście (3,5 s i 4,5 s). Wyższy poziom włącza się od razu po progu wejścia, a niższy dopiero po przekroczeniu progu wyjścia. Histereza może podtrzymać poziom, ale nie może go podnieść. Przebieg krok po kroku: `data/scenarios/hysteresis.expected.csv`.

### 4. Niezależne sprawdzenie

- Tester dostał wymagania, a nie kod. Gdyby pisał testy na podstawie kodu, powtórzyłby jego błędy.
- Oczekiwane wyniki scenariuszy policzył Data engineer osobnym programem w Pythonie. Porównanie z `fcw_core`: 2643 ramki, 0 różnic.
- Zestaw `sanitizers` uruchamia te same testy z wykrywaniem błędów pamięci i niezdefiniowanego zachowania.
- Narzędzie też trzeba sprawdzić: skrypty oceniające logi dostają celowo zepsute kopie i muszą je odrzucić. Skrypt, który zawsze mówi PASS, niczego nie dowodzi.
- Testy jednostkowe nie uruchamiają `ara::com`. Błąd przy zamykaniu (punkt 5) wyszedł dopiero na prawdziwej parze.

### 5. Awaria, która zdarza się czasem

Przy wspólnym zamykaniu Consumer w 6 z 23 prób kończył się sygnałem 11 (odwołanie do złego adresu pamięci). Przyczyna jest w CAPI: odpowiedź Providera przychodziła po usunięciu subskrypcji. Źródeł CAPI nie zmieniamy, więc Consumer czeka 150 ms między `UnsetReceiveHandler` a `Unsubscribe` (`object_list_receiver.cc:149-153`, D-038). Po zmianie: 60 z 60 zamknięć z kodem 0.

To **obejście, a nie naprawa**: zależy od czasu. Pod dużym obciążeniem odpowiedź może przyjść później niż po 150 ms. Sprawdzimy to w F3.

### 6. Wznawianie po awarii

Na Waszą prośbę (P-013) platforma sama uruchamia aplikację, która padła (REQ-28, `docs/architecture.md`, 4.6).

```text
awaria -> emd zgłasza błąd -> smd czeka 1 s -> żądanie Running -> emd uruchamia brakujący proces
```

- **emd** uruchamia procesy i zauważa ich koniec. **smd** decyduje, w jakim stanie ma być grupa. Nasze aplikacje nie mają kodu wznawiania, robi to konfiguracja.
- Druga aplikacja pracuje dalej. Consumer podaje w tym czasie `kUnavailable` i sam wraca przy pierwszej poprawnej liście.
- Limit to 2 s, zmierzono ok. 1 s. Celowa przerwa 1 s chroni przed pętlą szybkich restartów.
- Wyjście z kodem 0 bez żądania platformy też jest awarią: liczy się to, czy platforma o koniec prosiła.
- Nie działa przy awarii samej platformy ani gdy aplikacja się zawiesi, ale jej proces nadal istnieje.

### Sprawdź się

1. Dlaczego handler odbioru nie liczy TTC sam? (działa w wątku CAPI, więc tylko budzi pętlę w `main`; jeden wątek liczy wszystko i timeout działa także wtedy, gdy żadna lista nie przychodzi)
2. Poprzedni poziom to `kCollision`, a TTC rośnie do 3,6 s. Co zgłosi system? (`kPreliminary`: 3,6 s jest powyżej progu wyjścia 3,5 s, ale poniżej 4,5 s)
3. Provider spóźnił się z jedną ramką o 10 ms. Kiedy wyśle następną? (w jej zwykłym terminie, bo terminy liczone są od początku)
4. Provider pada podczas ostrzeżenia. Co widzi kierowca i kiedy ostrzeżenia wracają? (po 150–200 ms od ostatniej poprawnej listy `kUnavailable`; Provider wraca po ok. 1 s i zaczyna nadawać po kolejnych 3 s, czyli ok. 4 s po awarii)
5. Dlaczego czekanie 150 ms przy zamykaniu nie jest pełną naprawą?
6. Scenariusz ma błąd w wierszu 7. Co się stanie po uruchomieniu i jak to zatrzymać? (wpis Error z numerem wiersza i kod błędu przy każdej próbie co ok. 1 s; trzeba zatrzymać system)
7. Wszystkie testy jednostkowe przechodzą. Dlaczego to nie wystarcza do zaliczenia F2?

## F3 – test integracyjny, analiza statyczna, dokumentacja

Stan na 2026-12-16: wszystkie REQ-01–REQ-28 zaliczone z dowodem (`docs/test-traceability.md`), `ci` i `sanitizers` → 68 z 68 testów, audyt końcowy F3-16 „zamknąć z uwagami”, uwagi poprawione (F3-11c, F3-15a, F3-17, F3-18). Pliki: `tests/integration/`, `scripts/fcw_probe_run.sh`, `reports/static-analysis.md`, `README.md`.

### 1. Niezależny odbiorca testowy

```text
radar_provider --ObjectList--> fcw_consumer --DriverWarning--> (kierowca)
       \                                \
        `--ObjectList--> fcw_test_receiver <--DriverWarning--'
                               |
                         capture.csv (/dev/shm) -> evaluate.py -> PASS/FAIL
```

- Odbiorca (`tests/integration/receiver.cc`) to trzecia aplikacja `ara::com`. Subskrybuje **obie** usługi tak jak prawdziwy klient i zapisuje każdą próbkę z czasem odbioru.
- Nie zagląda do środka aplikacji. Ocenia to, co widać z zewnątrz, czyli jak kierowca, a nie jak autor kodu.
- Ocenę robi osobny skrypt (`tests/integration/evaluate.py`). Ma własne testy z celowo zepsutymi danymi, bo skrypt, który zawsze mówi PASS, niczego nie dowodzi (F2, punkt 4).
- W zwykłym wdrożeniu odbiorcy nie ma. Dodaje go tylko `fcw_deploy.sh fcw --test-receiver`.

### 2. Co zmierzyliśmy

| Wymaganie | Próg | Wynik |
|---|---|---|
| REQ-19 okres ObjectList | 40–60 ms w ≥99% | 100%, skrajne 47,976 i 52,015 ms |
| REQ-20 lista → ostrzeżenie | ≤20 ms w ≥99% | 100%, najdłużej 2,644 ms |
| REQ-21 ostrzeżenia w 10 s | ≥190 | najmniej 199 |
| REQ-14 brak danych → `kUnavailable` | ≤200 ms | 150,1–150,4 ms |
| REQ-28 powrót po awarii | ≤2000 ms | 33 wznowienia w 688–1248 ms |

- **Gdzie kończy się pomiar.** REQ-20 kończy się na powrocie z `Update()` w Consumerze, a tego odbiorca nie widzi. Dlatego Consumer zapisuje na poziomie Debug wpis „Publikacja” z czasem przed i po `Update()` (D-041). Odbiorca daje tylko wynik pomocniczy.
- **Logi w pamięci (D-042).** Zapis logu na dysk w WSL2 potrafił zatrzymać proces na 4–15 ms, czyli zjadał do trzech czwartych limitu REQ-20. Podczas przebiegów log idzie do `/dev/shm` i jest kopiowany po zatrzymaniu. Wniosek: sposób pomiaru też wpływa na wynik.
- **Czas z właściwego miejsca (D-044).** Odstęp ostrzeżeń w REQ-25 liczymy z czasu decyzji zapisanego w ns, a nie ze znacznika logu o rozdzielczości 1 ms.

### 3. Błąd platformy znaleziony testem

Odbiorca, który dołączał późno, czasem dostawał od CAPI **dwa** uchwyty usługi zamiast jednego. W źródłach CAPI (`nsomeip_runtime.cpp`, `_verifyServiceAvailable`) wyszukiwanie porównuje wersję i instancję, ale nie identyfikator usługi. `ObjectList` i `DriverWarning` mają tę samą instancję 1 i wersję 1.0, więc są nie do odróżnienia.

- Źródeł CAPI nie zmieniamy. Odbiorca przyjmuje kilka uchwytów, jeśli wszystkie są równe (`receiver.cc:159-171`), i nie przerywa wyszukiwania, gdy usługa jest już znaleziona (`FoundButNotConnected`, `receiver.cc:184-186`).
- Ten sam błąd jest opisany w README w znanych ograniczeniach. Consumer go nie odczuwa, bo szuka tylko jednej usługi.
- Nauka: najpierw dowód w kodzie platformy, potem obejście. Na samo „u nas działa” się nie zgadzamy.

### 4. Analiza statyczna: co sprawdza, a czego nie

| Narzędzie | Zakres | Wynik |
|---|---|---|
| clang-tidy | 22 jednostki, w tym odbiorca testowy (D-043) | 0 zgłoszeń |
| GCC `-fanalyzer` | 16 jednostek | 10 skutecznych, 6 kończy się limitem pamięci (D-030), 76 ostrzeżeń nieblokujących |
| clang-format, cpplint | 55 plików | bez uwag |
| sprawdzenie wyjątków | 49 plików | brak `throw`/`try` |

Analiza statyczna nie obejmuje skryptów Pythona i powłoki. Dwa skrypty oceny mają testy w `ci`, a podgląd na żywo ma test ręczny. Raport mówi to wprost (`reports/static-analysis.md`, sekcja F3-18). Wynik „0 zgłoszeń” zawsze czytamy razem z zakresem.

### 5. Uczciwe ograniczenia

Nie wszystko da się albo warto sprawdzić. Ważne, żeby było to zapisane i uzasadnione:

- **D-045:** serii zamknięć pod pełnym obciążeniem procesora nie sprawdzono, na Waszą prośbę.
- **D-051:** podgląd na żywo pokazuje dane 5–10 s później, bo odbiorca zapisuje je porcjami.
- **D-053:** odbiorca raz na 91 przebiegów zawiesił się na starcie. Taki przebieg kończy się kodem 1 z pustym plikiem, więc nie daje fałszywego PASS, tylko trzeba go powtórzyć.
- **D-038:** przerwa 150 ms przy zamykaniu to nadal obejście błędu CAPI, nie naprawa.

Zasada: przebieg, który się nie udał, musi to **głośno** zgłosić (kod ≠ 0). Wtedy błąd narzędzia nie zamieni się w błędny wynik.

### 6. Licencje

- Nasz kod i dokumentacja: MIT (`LICENSE`, D-048).
- 53 pliki przerobione z przykładów CAPI (CMake i ARXML) mają oryginalny nagłówek AUTOSAR i notkę o źródle (D-052, D-054). Klasyfikację zrobił skrypt porównujący wspólne wiersze. Granicę (50%) ustalono przed liczeniem, a nie po wyniku.
- Scenariusze `open_acc_*`: CC BY 4.0, z opisem zmian w nagłówku każdego pliku.

### 7. Podgląd na żywo

`scripts/fcw_live.sh --scenario data/scenarios/ccrs.csv` pokazuje w terminalu duży kolorowy poziom `DriverWarning` (D-046). Wyświetlane TTC jest liczone tylko do podglądu. **Poziom zawsze pochodzi z `DriverWarning`**, a nie z podglądu. Inaczej pokazywalibyśmy działanie drugiej, nieprzetestowanej logiki. `--replay` odtwarza zapisany przebieg bez platformy, co przydaje się na pokazie.

### Sprawdź się

1. Po co trzecia aplikacja, skoro Consumer i tak odbiera `ObjectList`? (patrzy z zewnątrz jak klient: widzi oba strumienie i nie zależy od kodu, który sprawdza)
2. Dlaczego REQ-20 mierzymy wpisem w Consumerze, a nie czasem odbioru w odbiorcy? (wymaganie kończy się na powrocie z `Update()`, a odbiorca widzi notyfikację później i z nieznanym opóźnieniem)
3. Co by się stało z wynikami REQ-20, gdyby logi szły na dysk? (pojedyncze zapisy dziennika wstrzymywały proces na 4–15 ms; część cykli mogłaby przekroczyć 20 ms z powodu pomiaru, nie aplikacji)
4. Dlaczego późny odbiorca dostawał dwa uchwyty i dlaczego Consumer tego nie odczuwa?
5. clang-tidy daje 0 zgłoszeń. Czy kod jest wolny od błędów? (nie: to wynik w objętym zakresie i dla sprawdzanych reguł; `-fanalyzer` działa tylko w 10 z 16 jednostek, skrypty nie są analizowane)
6. Przebieg zakończył się kodem 1, a `capture.csv` ma tylko `capture_start`. Co robisz? (powtarzasz przebieg, D-053; to błąd narzędzia, nie wynik FCW)
7. Dlaczego podgląd nie wyznacza poziomu sam z TTC?
