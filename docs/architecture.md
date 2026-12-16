# Architektura systemu FCW

| Pole | Wartość |
|---|---|
| Status | **ZAMROŻONE 2026-12-16 (D-023), wersja 1.1 zatwierdzona przez ludzi (D-040).** Zmiany tylko przez Architekta za zgodą ludzi. |
| Wersja | 1.1.1 (tylko opisy; kontrakt bez zmian, nadal v1.1) |
| Zatwierdzenia | DEC-01…DEC-17 (D-019, D-020), reguła o obiektach poza zasięgiem (D-022); punkty spoza DEC (B1–B12 z F1-08), oznaczone [POZA DEC – zatwierdzone przy zamrożeniu (D-023)], zatwierdzone przy zamrożeniu (D-023); wersja 1.0.1, tylko opisy: wyjątki z D-031 i D-032 w sekcjach 2.3, 5 i 7 (D-033); wersja 1.1: wznawianie po awarii, REQ-28, DEC-18, DEC-19 (D-040); wersja 1.1.1, tylko opisy: stan po F2 i F3 (D-047) |
| Właściciel | Architekt |
| Data | 2026-12-16 |
| Zlecenie | F1-04, F1-04a, F1-04b, F1-05, F1-06, F1-08, F1-11, F2-14, F2-17, F3-11 |
| Wymagania | `docs/requirements.md` v1.1 |
| Powiązane | `model/scenario_format.md`, `model/README.md`, `docs/decisions.md` |

## 1. Jak czytać ten dokument

- Wszystkie 19 decyzji DEC jest zatwierdzonych przez ludzi: DEC-01–DEC-17 w D-019 i D-020 (2026-12-15), DEC-18 i DEC-19 w D-040 (2026-12-16). Ich treść: `docs/requirements.md`, sekcja 4. Tu przywołujemy tylko numery. Ludzie zatwierdzili też regułę spoza listy DEC: obiekty poza zasięgiem i odrzucanie listy (D-022).
- **[POZA DEC – zatwierdzone przy zamrożeniu (D-023)]** = rozwiązanie albo liczba, której żadna decyzja DEC nie obejmuje; ludzie zatwierdzili je przy zamrożeniu (D-023) i obowiązuje tak samo jak DEC. Do wersji 1.0 ten znacznik brzmiał [PROPOZYCJA – poza DEC]; historia zmian zostawia dawną nazwę. Pełna lista: sekcja 10.
- **[ANALIZA]** = wynik obliczenia z podanych danych. **[NIEPEWNE]** = niesprawdzone w CAPI.
- Skróty ścieżek CAPI (względem `~/merit/capi`): **P** = `com/com/src/com/include/ara/com/internal`, **N** = `com/com/src/nsomeip/include/ara/com/internal/nsomeip`.

## 2. Komponenty

```mermaid
flowchart LR
    F[("plik scenariusza")] --> SR
    subgraph PP["proces radar_provider"]
        SR["scenario_reader<br/>bez ara::"] --> PA["provider_app"]
    end
    PA -- "ObjectList: event object_list" --> R
    subgraph CP["proces fcw_consumer"]
        R["object_list_receiver"] --> CA["consumer_app<br/>pętla główna"]
        CA <--> L["fcw_core<br/>bez ara::"]
        CA --> W["warning_publisher"]
    end
    W -- "DriverWarning: field driver_warning" --> T["odbiorca albo test"]
    EM["emd (ara::exec)"] -. "start, SIGTERM" .-> PP
    EM -. "start, SIGTERM" .-> CP
```

| Komponent | Odpowiada za | Nie robi |
|---|---|---|
| `radar_provider` | wczytanie i sprawdzenie całego pliku scenariusza, publikację jednej ObjectList na cykl, `timestamp_ns` | nie filtruje wartości (REQ-13), nie liczy TTC |
| `fcw_consumer` | wyszukanie usługi, odbiór, zegar, publikację DriverWarning, logi, zamianę typów i błędów | nie zawiera reguł FCW |
| `fcw_core` | TTC, walidację obiektów i list, wybór obiektu, poziomy z histerezą, logikę timeoutu | nie zna `ara::`, nie czyta zegara, nie loguje, nie tworzy wątków |
| `scenario_reader` (D-021) | zamianę pliku na listę ramek albo błąd z kodem i numerem wiersza | nie zna `ara::`, nie publikuje |

### 2.1 Granica `fcw_core`

`fcw_core` to biblioteka C++14 budowana z `-fno-exceptions` (REQ-17, REQ-18). Przestrzeń nazw: `fcw::core`. Czas dostaje jako argument, więc testy jednostkowe podają własny zegar.

| Element | Wejście | Wynik | REQ |
|---|---|---|---|
| `ComputeTtc` | odległość, prędkość względna | `Ttc`: znacznik „jest TTC” i wartość w sekundach (bez `std::optional`, bo to C++17) | 01–03 |
| `ValidateObject` | jeden obiekt | `Expected<ObjectRange, FcwError>`; `ObjectRange` to `kInRange` albo `kOutOfRange` | 10, 11 |
| `WarningLogic::ProcessList` | lista obiektów, czas bieżący | `Expected<WarningDecision, FcwError>` | 04–12, 15 |
| `WarningLogic::CheckTimeout` | czas bieżący | czy system jest w degradacji i czy właśnie w nią wszedł | 14, 15 |

`WarningDecision` zawiera: nowy i poprzedni poziom, `id` i TTC najgroźniejszego obiektu (jeśli jest), `timestamp_ns` przyjętej listy, liczbę niepoprawnych obiektów według rodzaju błędu oraz, osobno, liczbę obiektów poza zasięgiem. To wystarcza Consumerowi do publikacji i do logów z REQ-25.

`WarningLogic` pamięta: poprzedni poziom, `timestamp_ns` ostatniej przyjętej listy, czas jej przyjęcia i stan degradacji. Lista odrzucona nie zmienia żadnego z tych pól (REQ-12). Po starcie logika jest w degradacji (REQ-15).

### 2.2 Błędy: biblioteki bez `ara::` a `ara::core::Result`

Aplikacje zwracają błędy przez `ara::core::Result`, a biblioteki bez `ara::` przez własny typ (DEC-14, AGENTS.md):

1. `fcw_core` udostępnia szablon `Expected<T, E>` (`expected.h`): albo wartość `T`, albo błąd `E`. Nie rzuca wyjątków. Odczyt wartości bez sprawdzenia to błąd programisty i kończy się asercją.
2. `fcw_core` zwraca `Expected<T, FcwError>`. `FcwError` to enum: sam kod.
3. `scenario_reader` zwraca `Expected<Scenario, ScenarioError>`. `ScenarioError` to struktura: kod i numer wiersza. `Scenario` to lista ramek.
4. Każda aplikacja zamienia błąd swojej biblioteki na `FcwErrorDomain` w jednym miejscu i dalej używa `ara::core::Result<T>` (REQ-16, REQ-18). Zamiana kodu to `switch` bez gałęzi `default`, żeby kompilator ostrzegł o brakującym kodzie.

```mermaid
flowchart LR
    FC["fcw_core<br/>Expected&lt;T, FcwError&gt;"] -- "type_conversion (fcw_consumer)" --> D["FcwErrorDomain<br/>ara::core::Result&lt;T&gt;"]
    SR["scenario_reader<br/>Expected&lt;Scenario, ScenarioError&gt;"] -- "error_conversion (radar_provider)" --> D
```

**Błędy `fcw_core`** (`FcwError`):

| `FcwError` | Kiedy | Skutek |
|---|---|---|
| `kInvalidDistance` | `distance_m` NaN, ±∞ albo < 0 | obiekt pominięty |
| `kInvalidRelSpeed` | NaN, ±∞, moduł > `kMaxRelSpeedMps` | obiekt pominięty |
| `kInvalidQuality` | `quality_pct` > 100 | obiekt pominięty |
| `kLowQuality` | `quality_pct` < `kMinQualityPct` | obiekt pominięty |
| `kTooManyObjects` | więcej niż `kMaxObjects` obiektów | lista odrzucona |
| `kStaleTimestamp` | `timestamp_ns` nie większy niż w ostatniej przyjętej liście | lista odrzucona |
| `kAllObjectsInvalid` (D-022) | co najmniej 1 obiekt i wszystkie niepoprawne, czyli każdy ma jeden z czterech pierwszych błędów | lista odrzucona |

Kolejność sprawdzania jest taka jak w tabeli, osobno dla obiektu i dla listy; zwracany jest pierwszy błąd. Dzięki temu test ma jeden oczekiwany wynik.

**Obiekt poza zasięgiem (D-022, REQ-10)** nie jest błędem, więc nie ma kodu w `FcwError` ani w `FcwErrorDomain`. `ValidateObject` najpierw sprawdza wszystkie błędy, a dopiero potem zasięg:

```mermaid
flowchart TD
    O["obiekt z listy"] --> E{"błąd odległości, prędkości<br/>albo jakości?"}
    E -- "tak" --> I["FcwError<br/>niepoprawny, pominięty"]
    E -- "nie" --> Z{"distance_m > kMaxDistanceM?"}
    Z -- "tak" --> X["kOutOfRange<br/>poza zasięgiem, pominięty"]
    Z -- "nie" --> U["kInRange<br/>bierze udział w wyborze (REQ-08)"]
```

`ProcessList` liczy obiekty niepoprawne i obiekty poza zasięgiem osobno. Po sprawdzeniu limitu i znacznika czasu lista jest odrzucona tylko wtedy, gdy ma co najmniej 1 obiekt, a liczba niepoprawnych jest równa liczbie wszystkich (REQ-12):

| Obiekty na liście | Wynik `ProcessList` |
|---|---|
| brak | przyjęta, `t` = +∞ (REQ-09) |
| tylko poza zasięgiem | przyjęta, jak pusta lista |
| poza zasięgiem i niepoprawne, żadnego w zasięgu | przyjęta, jak pusta lista |
| co najmniej jeden w zasięgu | przyjęta, wybór spośród obiektów w zasięgu |
| tylko niepoprawne | odrzucona, `kAllObjectsInvalid` |

Każda przyjęta lista odświeża czas dla timeoutu, przechodzi przez histerezę i kończy degradację (REQ-06, REQ-14, REQ-15). Limit `kMaxObjects` liczy wszystkie obiekty, także poza zasięgiem. Liczba obiektów poza zasięgiem w `WarningDecision` pozwala testom odróżnić taką listę od pustej; Consumer nie robi z niej wpisu Warn (REQ-25).

**Błędy pliku scenariusza** (`ScenarioError`). Pola: `code` (`ScenarioErrorCode`) i `line` (numer wiersza pliku od 1, razem z nagłówkiem; 0 = błąd nie dotyczy wiersza). Reguły: `model/scenario_format.md`.

| `ScenarioErrorCode` | Kiedy | `line` |
|---|---|---|
| `kFileOpenFailed` | pliku nie da się otworzyć | 0 |
| `kFileReadFailed` | błąd odczytu w trakcie | 0 |
| `kInvalidText` | BOM, znak CR, brak LF na końcu ostatniego wiersza | ten wiersz |
| `kInvalidHeader` | klucz nieznany, powtórzony, w złym miejscu albo ze złą wartością (także inna wersja formatu i inny cykl); brak wymaganego klucza | ten wiersz; przy braku klucza: wiersz nazw kolumn |
| `kInvalidColumns` | wiersz nazw kolumn inny niż wymagany albo go brak | ten wiersz; przy braku: ostatni wiersz pliku, w pustym pliku 0 |
| `kInvalidRow` | zła liczba pól, pusty wiersz, komentarz między danymi, część pól pusta, pusta lista razem z obiektami w jednej ramce | ten wiersz |
| `kInvalidNumber` | pole nie pasuje do zapisu liczby albo wykracza poza zakres typu (np. `1e999`, `quality_pct` = 256) | ten wiersz |
| `kInvalidFrameTime` | pierwsza ramka nie ma `time_ms` = 0 albo krok jest inny niż 50 ms | ten wiersz |
| `kRowCountMismatch` | liczba wierszy danych inna niż `row_count` | wiersz z `row_count` |
| `kNoFrames` | `row_count` = 0 i brak wierszy danych | wiersz nazw kolumn |

Plik jest czytany od początku; zwracany jest pierwszy napotkany błąd. W jednym wierszu obowiązuje kolejność z tabeli. Dwa ostatnie kody są sprawdzane po przeczytaniu całego pliku.

**Zamiana w `radar_provider`** (`error_conversion.{h,cc}`):

| Z `scenario_reader` | Do `ara::core::ErrorCode` |
|---|---|
| `code` | kod `FcwErrc` o tej samej nazwie z przedrostkiem `kScenario`, np. `kInvalidRow` → `kScenarioInvalidRow` |
| `line` | `SupportData` (typ `std::int32_t`, `core/src/core-types/include/ara/core/error_domain.h:70`) |

```mermaid
sequenceDiagram
    participant M as main.cc
    participant A as provider_app
    participant E as error_conversion
    participant S as scenario_reader
    M->>A: wczytaj scenariusz (ścieżka)
    A->>S: ReadScenario(ścieżka)
    S-->>A: ScenarioError {kInvalidRow, 12}
    A->>E: zamień błąd
    E-->>A: ErrorCode {kScenarioInvalidRow, SupportData 12}
    A-->>M: ara::core::Result z błędem
    M->>M: Error: ścieżka, wiersz 12, powód z Message()
    M->>M: Deinitialize, EXIT_FAILURE
```

Numer wiersza dociera więc do logu bez osobnego kanału (REQ-27). Powód jest stałym tekstem z `FcwErrorDomain::Message()`. Treści wiersza nie logujemy.

**Domena błędów.** `FcwErrorDomain` zależy tylko od `ara::core`. Jej kody `FcwErrc` to:

| Grupa | Kody |
|---|---|
| z `fcw_core` | te same nazwy co w `FcwError` |
| z pliku scenariusza | nazwy z `ScenarioErrorCode` z przedrostkiem `kScenario` |
| własne aplikacji | `kMissingArgument`, `kInvalidArgument` |

Klasa bazowa `ara::core::ErrorDomain` (`core/src/core-types/include/ara/core/error_domain.h`) wymaga metody `ThrowAsException`. REQ-17 zabrania `throw`, więc w `FcwErrorDomain` ta metoda woła `ara::core::Abort` (`core/src/core-types/include/ara/core/abort.h:90`). Nasz kod nigdy jej nie woła. Wzorzec domeny: `com/com/src/com/include/ara/com/com_error_domain.h:101-207`. Numer domeny nie może powtarzać numerów CAPI (np. `com_error_domain.h:105`, `core_error_domain.h:94`); reguła, że własne numery mają wyzerowany najwyższy bit, jest [NIEPEWNE].

### 2.3 Pliki i D-017

D-017: `ara/core/initialization.h` dołącza tylko `main.cc`.

| Katalog | Plik | Zawartość |
|---|---|---|
| `apps/radar_provider/` | `main.cc` | `Initialize`/`Deinitialize`, logger, handler SIGTERM, kod wyjścia |
| | `provider_app.{h,cc}` | argumenty, wczytanie scenariusza, pętla odtwarzania, zatrzymanie; bez `ara::com` |
| | `object_list_host.{h,cc}` | Skeleton ObjectList, `kRunning`, `Send`, `StopOfferService` (plik dodany według D-030 i D-032) |
| | `frame_conversion.{h,cc}` | ramka scenariusza → typ z `ara-gen` |
| | `error_conversion.{h,cc}` | `ScenarioError` → `FcwErrorDomain` |
| `apps/fcw_consumer/` | `main.cc` | jak wyżej |
| | `consumer_app.{h,cc}` | pętla główna, timeout, kolejność startu i zatrzymania |
| | `object_list_receiver.{h,cc}` | wyszukanie usługi, proxy, subskrypcja, pobranie próbek |
| | `warning_publisher.{h,cc}` | Skeleton DriverWarning, wartość początkowa, `Update()` |
| | `type_conversion.{h,cc}` | typy z `ara-gen` ↔ `fcw_core`, `FcwError` → `FcwErrorDomain` |
| | `rate_limited_log.{h,cc}` | najwyżej 1 wpis na rodzaj błędu na `kLogRateLimitS` (DEC-16) |
| `libs/fcw_core/` | `expected.h`, `types.h`, `constants.h`, `ttc.{h,cc}`, `object_validator.{h,cc}`, `warning_logic.{h,cc}` | sekcja 2.1 |
| `libs/scenario_reader/` (D-021) | `scenario_reader.{h,cc}`, `scenario_error.h` | parser formatu z `model/scenario_format.md`; używa `expected.h` z `fcw_core` |
| `libs/fcw_error_domain/` (D-021, D-029) | `fcw_error_domain.{h,cc}` | `FcwErrorDomain` wspólna dla obu aplikacji |

Właściciele (AGENTS.md): `libs/scenario_reader/` – Developer Provider; `libs/fcw_core/` i `libs/fcw_error_domain/` – Developer Consumer.

W katalogu aplikacji wolno dodać plik spoza tej listy, gdy wymaga tego D-030: logika aplikacji leży wtedy w osobnym pliku `.cc` bez nagłówków `ara::com` i `initialization.h` (D-032).

### 2.4 Odbiorca testowy na Machine1

`fcw_test_receiver` (`tests/integration/receiver.cc`) to sonda do prób F3, nie część produktu. Subskrybuje ObjectList i DriverWarning i zapisuje odebrane dane z czasem do CSV w `/dev/shm/fcw_test/`.

- **Tylko we wdrożeniu testowym:** trafia na Machine1 wyłącznie przez `scripts/fcw_deploy.sh fcw --test-receiver`. Zwykłe wdrożenie (`scripts/fcw_deploy.sh fcw`, także w `scripts/fcw_run.sh`) jej nie zawiera.
- **Osobno od pary:** ma własny software cluster `FcwTest` i własne grupy `FcwTestGroup` i `FcwTestGroup2` (druga sonda) ze stanami `Off` i `Capture`. `FcwSM` jej nie obsługuje, więc awaria sondy nie uruchamia wznawiania (4.6) i nie zmienia pracy pary.
- **Szczegóły:** konfiguracja w `config/README.md`, sekcja „Odbiorca testowy na Machine1”; próby w `tests/integration/README.md`.

## 3. Interfejsy

Nazwy w tej sekcji są takie same jak w ARXML (`model/fcw_types.arxml`, `model/fcw_service_interfaces.arxml`). Przestrzeń nazw kodu wygenerowanego: `fcw::service`. Wersja obu interfejsów: 1.0.

### 3.1 ObjectList

Usługa Providera. Jeden **event** `object_list` typu `ObjectListType`. Event, a nie field, bo lista jest próbką pomiaru, a nie stanem: spóźniony odbiorca nie powinien dostać starej listy (REQ-12, REQ-14).

`ObjectListType`:

| Pole | Typ | Jednostka | Zakres poprawny | Źródło |
|---|---|---|---|---|
| `timestamp_ns` | `uint64_t` | ns | większy niż w poprzedniej przyjętej liście; czas wysłania z `ara::core::SteadyClock` Providera | DEC-09, REQ-12, REQ-27 |
| `objects` | `RadarObjectVectorType` | – | 0–32 obiekty (`kMaxObjects`) | DEC-09, REQ-09, REQ-12 |

`RadarObjectType` (element listy):

| Pole | Typ | Jednostka | Zakres poprawny | Źródło |
|---|---|---|---|---|
| `id` | `uint32_t` | – | dowolny; nie musi być unikalny | REQ-08, REQ-22 |
| `distance_m` | `double` | m | skończona, ≥ 0; obiekt używany do 200 włącznie (`kMaxDistanceM`), dalej jest poza zasięgiem, co nie jest błędem | DEC-07, D-022, REQ-10 |
| `rel_speed_mps` | `double` | m/s | −50…50 (`kMaxRelSpeedMps`); ujemna = zbliżanie | DEC-01, DEC-07, REQ-10 |
| `quality_pct` | `uint8_t` | % | 0–100; obiekt używany od 50 (`kMinQualityPct`) | DEC-08, REQ-11 |

- „Zakres poprawny” sprawdza Consumer. Interfejs przenosi też wartości spoza zakresu, bo Provider nie filtruje (REQ-13).
- Lista ma zmienną długość (`ara::core::Vector`). Limit 32 nie jest zapisany w typie: ARXML i `ara-gen` go nie wymuszają (`model/README.md`), a test REQ-12 musi móc wysłać 33 obiekty. W F1-07 taka lista przeszła bez błędu, więc limitu pilnuje tylko Consumer.
- `double` zamiast `float`: REQ-01 wymaga błędu względnego ≤ 1e-9, a wartości z pliku mają przejść bez zmian (REQ-13). Potwierdzone w F1-07: pola `double` na liście dochodzą bit w bit, także NaN i ±∞.

**Rozmiar (F1-07).** Zmierzone dane listy 32 obiektów to 684 B, z nagłówkiem SOME/IP 700 B. Zgadza się to z wyliczeniem. Obiekt: 4 + 8 + 8 + 1 = 21 B. Lista: 32 × 21 + 8 (`timestamp_ns`) + 4 (pole długości listy, domyślne w `N/nsomeip_serialize_base.h:157`) + 16 (nagłówek SOME/IP) = 700 B. Struktury domyślnie nie mają pola długości (`:190`). To mniej niż 1400 B, powyżej których nsomeip dzieli wiadomość UDP (`isoft/nsomeip/src/nsomeip/net/nsi_endpoint_dgram.c:164-167`). To, czy 1400 B obejmuje nagłówki, jest [NIEPEWNE], ale zapas jest dwukrotny. Samego wysyłania przez UDP nie sprawdziliśmy: na jednej maszynie dane idą przez gniazdo uniksowe.

### 3.2 DriverWarning

Usługa Consumera. Jeden **field** `driver_warning` typu `DriverWarningType`, z notifierem i getterem, bez settera (DEC-12).

`DriverWarningType`:

| Pole | Typ | Jednostka | Zakres poprawny | Źródło |
|---|---|---|---|---|
| `level` | `WarningLevelType` (na `uint8_t`) | – | 0–3, tabela niżej | DEC-02, REQ-04 |
| `source_timestamp_ns` | `uint64_t` | ns | `timestamp_ns` ostatniej przyjętej ObjectList; 0, gdy żadnej jeszcze nie było | DEC-12, REQ-20 |

`WarningLevelType`:

| Wartość | Nazwa | Znaczenie |
|---|---|---|
| 0 | `kNone` | brak ostrzeżenia |
| 1 | `kPreliminary` | ostrzeżenie wstępne |
| 2 | `kCollision` | ostrzeżenie kolizyjne |
| 3 | `kUnavailable` | funkcja niedostępna (degradacja) |

Co publikuje Consumer:

| Sytuacja | `level` | `source_timestamp_ns` |
|---|---|---|
| przed `OfferService()` (REQ-24) | `kUnavailable` | 0 |
| lista przyjęta | nowy poziom | czas z tej listy |
| lista odrzucona, system nie jest w degradacji | poziom bez zmian | czas z ostatniej przyjętej listy |
| degradacja: co `kCyclePeriodMs` i po każdej odrzuconej liście (REQ-21) | `kUnavailable` | czas z ostatniej przyjętej listy albo 0 |

Pomiar REQ-20 liczy tylko pierwszą publikację z danym `source_timestamp_ns`, więc powtórzenia go nie psują.

**Reguła dla odbiorców [POZA DEC – zatwierdzone przy zamrożeniu (D-023)]:** wartość `level` spoza 0–3 odbiorca traktuje jak `kUnavailable`. Powód: `ara::com` przy odbiorze nie sprawdza zakresu enuma (`model/README.md`, sekcja 2.2), a nieznany poziom nie może wyglądać jak brak zagrożenia. To nie jest wymaganie wobec Consumera, który publikuje tylko 0–3 (REQ-04).

Sprawdzone w F1-07: cztery poziomy i `source_timestamp_ns` dochodzą bez zmian w notyfikacji i w `Get()`, a spóźniony odbiorca dostaje bieżącą wartość.

### 3.3 Kolejność subskrypcji (F0-06)

Odbiorca, który subskrybuje kilka elementów jednej usługi: **najpierw fieldy, potem eventy, a po `Subscribe` fielda raz `Get()`**. W innej kolejności wartość bieżąca fielda nie przyszła w 2 z 2 przebiegów (`.claude/skills/capi-integration/SKILL.md`, sekcja i).

Obie nasze usługi mają po jednym elemencie, więc sama kolejność nie ma w nich znaczenia. Testowy odbiorca DriverWarning i tak woła `Get()` po `Subscribe`. ObjectList nie ma fielda, więc `fcw_consumer` nie woła `Get()`.

## 4. Sekwencje

### 4.1 Start

```mermaid
sequenceDiagram
    participant EM as emd
    participant P as radar_provider
    participant C as fcw_consumer
    participant T as odbiorca DriverWarning
    EM->>C: start procesu
    C->>C: Initialize, logger, handler SIGTERM
    C->>C: Create DriverWarning, Update(kUnavailable, 0)
    C->>T: OfferService DriverWarning
    C->>EM: kRunning
    C->>C: StartFindService(ObjectList)
    loop co 50 ms, dopóki nie ma poprawnej listy
        C->>T: Update(kUnavailable)
    end
    EM->>P: start procesu
    P->>P: Initialize, logger, handler SIGTERM
    P->>P: wczytanie i sprawdzenie całego pliku
    alt plik błędny
        P->>P: wpis Error z numerem wiersza, Deinitialize
        P-->>EM: EXIT_FAILURE, nic nie opublikowano
    else plik poprawny
        P->>C: OfferService ObjectList
        P->>EM: kRunning
        C->>C: uchwyt usługi trafia do pętli głównej
        C->>C: StopFindService (pętla główna, obieg później)
        C->>P: Create proxy, SetReceiveHandler, Subscribe
        P->>P: opóźnienie startu odtwarzania
        P->>C: pierwsza ramka
    end
```

- Kolejność startu procesów jest dowolna (REQ-23).
- **Szukanie usługi (F1-09, REQ-23 bez zmian).** Handler `StartFindService` tylko zapisuje uchwyt pod mutexem aplikacji (sekcja 5), nie robi nic więcej. `StopFindService` woła pętla główna zaraz po znalezieniu usługi (w F1-09: w następnym obiegu po pierwszym zgłoszeniu, gdy wątek CAPI skończył jego obsługę). Przy zamykaniu (4.5) woła je tylko wtedy, gdy usługi nie znaleziono. Powód: `StopFindService` przy zamykaniu może się zakleszczyć z wątkiem CAPI, gdy nadawca znika w tej samej chwili, a wtedy `emd` zabija proces po `ExitTimeout`. Źródło: `.claude/skills/capi-integration/SKILL.md`, sekcja k, „Szukanie usługi: StartFindService (F1-09)”.
- Odwrotna kolejność `kRunning` i sprawdzenia pliku ukryłaby błąd scenariusza przed `emd`. Wyjście procesu przed `kRunning` platforma traktuje jak awarię i uruchamia proces ponownie co ok. 1 s, aż do zatrzymania na żądanie; przy złym pliku każda próba kończy się tak samo (4.6, REQ-28, F2-16).
- **Opóźnienie startu odtwarzania** `kStartDelayMs` = 3000 ms, zmieniane argumentem (D-021). Powód: Skeleton nie daje Providerowi informacji o subskrybentach (w `P/skeleton/` nie ma takiej funkcji), a próbki wysłane przed subskrypcją przepadają. W F0-06 (przebieg 2) subskrypcja przyszła ok. 1,3 s po pierwszym `Update`, w F1-01 przyjęto 8 s (`apps/f0_smoke/probe_provider/src/latency_provider.cc:27`). Bez opóźnienia test „N ramek → N list” (REQ-27) będzie czasem gubił początek.

### 4.2 Normalny cykl

```mermaid
sequenceDiagram
    participant P as radar_provider
    participant H as wątek CAPI (handler)
    participant M as pętla główna Consumera
    participant L as fcw_core
    participant T as odbiorca DriverWarning
    P->>P: sleep_until(start + k × 50 ms)
    P->>P: timestamp_ns = SteadyClock
    P->>H: Send(ObjectList)
    H->>M: znacznik „są dane”, obudzenie
    M->>M: GetNewSamples
    M->>L: ProcessList(lista, teraz)
    L-->>M: WarningDecision albo FcwError
    M->>T: Update(level, source_timestamp_ns)
    M->>M: log, jeśli zmienił się poziom albo był błąd
    Note over P,T: od timestamp_ns do końca Update najwyżej 20 ms (REQ-20)
```

Provider liczy terminy bezwzględnie (od startu odtwarzania), więc odchyłki nie sumują się (REQ-19).

### 4.3 Brak danych i timeout (REQ-14)

```mermaid
sequenceDiagram
    participant P as radar_provider
    participant M as pętla główna Consumera
    participant L as fcw_core
    participant T as odbiorca DriverWarning
    P->>M: ostatnia poprawna lista, czas t0
    M->>T: Update(poziom)
    Note over P: Provider milczy albo listy są odrzucane
    M->>M: czeka najwyżej do t0 + 150 ms
    M->>M: najpierw sprawdza, czy są nowe dane
    M->>L: CheckTimeout(teraz)
    L-->>M: wejście w degradację
    M->>T: Update(kUnavailable), najpóźniej t0 + 200 ms
    M->>M: wpis Warn
    loop co 50 ms
        M->>T: Update(kUnavailable)
    end
    P->>M: poprawna lista
    M->>L: ProcessList, poziom poprzedni = kNone
    M->>T: Update(poziom)
    M->>M: wpis Warn o wyjściu z degradacji
```

### 4.4 Koniec scenariusza (REQ-27, DEC-17)

```mermaid
sequenceDiagram
    participant P as radar_provider
    participant C as fcw_consumer
    participant T as odbiorca DriverWarning
    P->>C: ostatnia ramka
    C->>T: Update(poziom)
    P->>P: wpis Info „koniec scenariusza”
    Note over P: usługa nadal oferowana, brak nowych list
    C->>T: Update(kUnavailable) po 150–200 ms
    P->>P: czeka na SIGTERM
```

### 4.5 Zatrzymanie przez SIGTERM (REQ-26)

```mermaid
sequenceDiagram
    participant EM as emd
    participant S as handler SIGTERM
    participant M as pętla główna
    participant A as ara::com
    EM->>S: SIGTERM
    S->>S: ustawia znacznik, nic więcej
    M->>M: widzi znacznik najpóźniej po 50 ms
    alt fcw_consumer
        opt usługi nie znaleziono (4.1)
            M->>A: StopFindService
        end
        M->>A: UnsetReceiveHandler
        M->>M: czeka 150 ms (D-038)
        M->>A: Unsubscribe
        M->>A: StopOfferService(DriverWarning)
    else radar_provider
        M->>A: StopOfferService(ObjectList)
    end
    M->>M: zniszczenie proxy i skeletonu
    M->>A: ara::core::Deinitialize
    M-->>EM: EXIT_SUCCESS, łącznie najwyżej 1000 ms
```

- Handler sygnału nie woła `ara::` ani nie budzi pętli, bo w handlerze sygnału wolno niewiele. Pętla i tak budzi się najpóźniej co `kCyclePeriodMs`.
- Opóźnienie startu i czekanie po końcu scenariusza też są dzielone na odcinki po najwyżej `kCyclePeriodMs`.
- **Przerwa 150 ms w Consumerze (D-038):** gdy obie aplikacje kończą się naraz, spóźniona odpowiedź Providera na subskrypcję trafia w błąd CAPI (`nsi_service_subscribe_ack`) i kończy Consumera sygnałem 11. Dlatego Consumer czeka między `UnsetReceiveHandler` a `Unsubscribe`, żeby ta odpowiedź zdążyła przyjść. To obejście w aplikacji, CAPI bez zmian. Po nim 40 z 40 zamknięć skończyło się kodem 0, najdłuższe w 267 ms (F2-18). Serii zamknięć pod obciążeniem CPU nie sprawdzono (D-045).
- `EXIT-TIMEOUT-VALUE` w manifeście musi być większe niż `kShutdownTimeoutMs` (1000 ms, DEC-15), bo potem `emd` wysyła SIGKILL.
- SIGTERM spoza `emd` aplikacja obsługuje tak samo, ale dla platformy to nieoczekiwany koniec: proces startuje ponownie (4.6, REQ-28).

### 4.6 Wznowienie po awarii (REQ-28, D-039, D-040)

Przykład: awaria Providera w pracy normalnej. Awaria Consumera przebiega tak samo, z rolami zamienionymi jak w opisie niżej.

```mermaid
sequenceDiagram
    participant EM as emd
    participant SM as smd (FcwSM)
    participant P as radar_provider
    participant C as fcw_consumer
    Note over P: awaria: sygnał albo wyjście bez żądania
    P--xEM: koniec procesu, o który EM nie prosił
    EM->>EM: FcwGroup w Undefined
    EM->>SM: błąd wykonania FcwGroup
    SM->>SM: FcwSM: Initial → Recover, Sleep 1 s
    C->>C: brak list, kUnavailable po 150–200 ms (4.3)
    SM->>EM: SetFunctionGroupState FcwGroup Running
    SM->>SM: FcwSM wraca do Initial, potem Sync
    EM->>P: start tylko brakującego procesu
    P->>EM: kRunning, ok. 1,1 s po awarii
    P->>C: OfferService, po 3 s pierwsza ramka scenariusza
    C->>C: ten sam proxy, wyjście z degradacji (REQ-15)
```

- **Kto wykrywa:** `emd`. Proces, który kończy się bez żądania (dowolny sygnał, dowolny kod wyjścia, także 0, także przed `kRunning`), przełącza FcwGroup w Undefined, a `emd` zgłasza błąd wykonania do `smd`. Inne grupy i procesy platformy się nie zmieniają. Aplikacje nic nie wykrywają, nie wołają `ara::sm` i nie mają kodu wznawiania.
- **Kto uruchamia:** maszyna stanów `FcwSM` w `smd`. Każdy błąd z FcwGroup przełącza ją do Recover, a lista Recover to: Sleep 1 s (`kRestartDelayMs`), `FcwGroup.Running`, powrót `FcwSM` do Initial, `Sync`. `emd` uruchamia tylko brakujący proces. Powrót do Initial przed `Sync` sprawia, że nieudane wznowienie nie blokuje następnych. Konfiguracja: `config/fcw/model/machine1/fcw_state_machine.arxml`; Sleep i powrót do Initial dopisuje `scripts/fcw_deploy.sh` (`scripts/lib/fcw_sm_patch.py`), bo `ara-gen` nie przenosi ich z ARXML. Właściciel: Integrator CAPI. Szczegóły: `.claude/skills/capi-integration/SKILL.md`, „Wznawianie FcwGroup po awarii procesu”.
- **Co widzi druga aplikacja po awarii Providera:** Consumer pracuje dalej w tym samym procesie. Proxy zostaje (sekcja 5, D-032), a `kUnavailable` daje zwykły timeout (4.3). Nowy Provider oferuje usługę i po `kStartDelayMs` (D-021) nadaje scenariusz od pierwszej ramki. Ten sam proxy dostaje listy, a Consumer wychodzi z degradacji przy pierwszej z nich (F2-16). `timestamp_ns` rośnie dalej, bo zegar jest wspólny dla maszyny (DEC-09), więc REQ-12 przyjmuje listy nowego Providera.
- **Co widzi druga aplikacja po awarii Consumera:** Provider nadaje dalej; próbki bez odbiorcy przepadają. Nowy Consumer startuje jak w 4.1: `kUnavailable`, wyszukanie usługi, subskrypcja. Pierwszą listę dostaje 57–98 ms po `kRunning`, gdy Provider nadaje. Odbiorcy DriverWarning przez ok. 1 s nie dostają publikacji. Potem istniejący proxy odbiorcy znów dostaje wartości, już od nowego Consumera, a `Get()` daje najpierw `kUnavailable` (sprawdzone sondą w F3-09).
- **Awaria obu naraz i awaria w czasie wznawiania:** wracają obie aplikacje (F2-16, F3-09).
- **Zmierzone czasy:** w F3 33 wznowienia trwały 688–1248 ms od sygnału do `kRunning` (limit `kRestartTimeoutMs` = 2000 ms). W F2-16 było to 1018–1027 ms. Najkrótsze czasy w F3 daje awaria drugiej aplikacji w trakcie trwającej już przerwy 1 s. Wyniki: `docs/test-traceability.md`, „Wyniki F3-09”.

**Ograniczenia:**

- Żądanie zatrzymania wysłane w ciągu 1 s po awarii zostaje nadpisane przez `Running` z listy Recover, bo lista wysyła `Running` bez względu na wcześniej żądany stan: oba procesy startują ponownie. To samo żądanie wysłane po wznowieniu działa (REQ-28, wyjątek przy zatrzymaniu). Sprawdzone dla `Off`, `ProviderOnly` i `ConsumerOnly`: żądanie 300 ms po awarii zostało nadpisane, drugie zadziałało (F3, punkt 7 weryfikacji REQ-28).
- Awaria w `ProviderOnly` albo `ConsumerOnly` kończy się stanem `Running`: startuje też druga aplikacja, bo lista Recover zna tylko `Running`.
- Brak limitu prób (DEC-19): przy złym pliku scenariusza Provider co ok. 1,07 s zapisuje Error i kończy się `EXIT_FAILURE` (REQ-27), aż do `FcwGroup.Off`.
- Awarii `emd` i `smd` nic nie wznawia. Zawieszenia aplikacji, której proces działa dalej, platforma nie wykrywa (bez `ara::phm`).
- Wznowiony Provider zaczyna scenariusz od początku, więc oczekiwane wyniki scenariusza (`model/scenario_format.md`) nie obowiązują w przebiegu z awarią Providera.
- Awaria procesu w trakcie zatrzymania na żądanie mogłaby wywołać zbędne wznowienie (D-038) [NIEPEWNE: niesprawdzone].
- Serii zamknięć i wznowień przy pełnym obciążeniu CPU nie sprawdzono (D-045). Jest tylko jeden krótki przebieg informacyjny pod obciążeniem, bez awarii (F3-09). Najdłuższa sprawdzona pętla wznowień to 31 startów w 32,4 s (F2).

## 5. Wątki i dane wspólne

Handler z `SetReceiveHandler` (DEC-12) działa w wątku CAPI (F1-01). Timeout musi działać, gdy danych nie ma, więc sprawdza go pętla główna.

**Rozwiązanie:** handler tylko budzi pętlę główną. Całą logikę, publikację i timeout wykonuje jeden wątek, `main`.

| Dane | Kto pisze | Kto czyta | Ochrona |
|---|---|---|---|
| znacznik „są nowe dane” | wątek CAPI | `main` | mutex i `std::condition_variable` |
| uchwyt znalezionej usługi | wątek CAPI (find handler) | `main` | ten sam mutex |
| znacznik SIGTERM | handler sygnału | `main` | atomowy znacznik bez blokad |
| `WarningLogic`, czas ostatniej listy, Skeleton DriverWarning | `main` | `main` | niepotrzebna |

Przebieg pętli głównej:

1. Czeka na obudzenie, najwyżej do najbliższego z terminów: timeout danych, kolejna publikacja w degradacji, `kCyclePeriodMs`.
2. Zeruje znacznik „są dane”, a **potem** woła `GetNewSamples`. Przy odwrotnej kolejności próbka, która przyszła pomiędzy, czekałaby na następne obudzenie.
3. Przetwarza wszystkie pobrane listy w kolejności, po każdej `Update()` (REQ-21).
4. Dopiero teraz woła `CheckTimeout`. Dlatego `kUnavailable` nie nadpisze poziomu z listy, która właśnie przyszła (uwaga w REQ-14).

Szczegóły sprawdzone w CAPI:

- **Głębokość kolejki:** `Subscribe(4)` [POZA DEC – zatwierdzone przy zamrożeniu (D-023)] = `kDataTimeoutMs / kCyclePeriodMs + 1`. Kolejka jest ograniczona, najstarsza próbka przepada bez błędu (`N/proxy/nsomeip_event.h:575-588`). Cztery listy to więcej, niż przychodzi do chwili timeoutu.
- **Pusta kolejka:** `GetNewSamples` zwraca wtedy `kMaxSamplesReached` i CAPI zapisuje Warn (`N/proxy/nsomeip_event.h:308-314`). Traktujemy to jako „brak danych”, nie jako błąd. Dlatego pętla woła `GetNewSamples` tylko po obudzeniu przez handler.
- **Handler po wyłączeniu:** CAPI kopiuje handler i woła go poza blokadą (`N/proxy/nsomeip_event.h:589-594`), więc może on zadziałać jeszcze chwilę po `UnsetReceiveHandler`. Handler trzyma `std::shared_ptr` na mały obiekt ze znacznikiem, a nie wskaźnik na aplikację.
- **Find handler:** bywa wołany od razu w wątku wywołującym albo w wątku CAPI pod blokadą CAPI (`com/com/src/nsomeip/src/nsomeip_runtime.cpp:2229,2492-2575`). Dlatego tylko przekazuje uchwyt. Proxy tworzy pętla główna.
- **Zniknięcie usługi (D-032):** po znalezieniu usługi pętla woła `StopFindService` (4.1), więc find handler nie zgłasza już zniknięcia nadawcy. Proxy zostaje i Consumer nie szuka usługi od nowa. Gdy nadawca znika, listy przestają przychodzić, a poziom `kUnavailable` ustawia zwykły timeout (4.3), bez osobnej ścieżki. Powrót nadawcy do tego samego proxy widziano w F1-09 tylko w jednym przebiegu: po restarcie nadawca znów wysyłał do tego proxy. Na prawdziwej parze `radar_provider` i `fcw_consumer` potwierdziły to próby wznawiania F2-16: po wznowieniu Providera Consumer wraca przy pierwszej liście, bez własnego restartu (4.6). Szukanie od nowa jest tylko po błędzie `Create` proxy, `SetReceiveHandler` albo `Subscribe` (sekcja 7). `timestamp_ns` po restarcie Providera dalej rośnie, bo zegar jest wspólny dla maszyny (DEC-09).

**Odrzucona możliwość:** liczenie w samym handlerze pod wspólnym mutexem. Oszczędza jedno przełączenie wątku, ale blokuje wątek CAPI na czas obliczeń i publikacji, a logika i timeout wymagają wtedy wspólnej blokady. Samego kosztu przełączenia nie mierzono osobno. Cała droga od `timestamp_ns` do powrotu z `Update()` trwała w F3 najwyżej 2,644 ms przy limicie 20 ms (REQ-20, F3-06). Budżet na obliczenia i przełączenie to co najmniej 16 ms w ponad 99 % cykli (`docs/requirements.md`, „Budżet opóźnienia”).

**Znane ograniczenie [NIEPEWNE]:** w bibliotece standardowej GCC 9 czekanie na `std::condition_variable` z zegarem monotonicznym może wewnętrznie używać zegara systemowego. Cofnięcie zegara systemowego w trakcie czekania mogłoby je wydłużyć. Nie sprawdziliśmy tego w kontenerze; testy nie zmieniają zegara.

## 6. Logi (REQ-25)

| Aplikacja | Identyfikator kontekstu [POZA DEC – zatwierdzone przy zamrożeniu (D-023)] | Info | Warn (najwyżej 1 na rodzaj na 1 s, DEC-16) | Error |
|---|---|---|---|---|
| `radar_provider` | `RADP` | start, `kRunning`, start odtwarzania, „koniec scenariusza”, stop | – | błąd pliku z numerem wiersza, błąd `ara::` |
| `fcw_consumer` | `FCWC` | start, `kRunning`, znalezienie usługi, zmiana poziomu (stary, nowy, TTC, `id`), stop | wejście w degradację i wyjście, niepoprawny obiekt, odrzucona lista; nie: obiekt poza zasięgiem | błąd `ara::` |

Ograniczenie częstości nie dotyczy wejścia w degradację i wyjścia z niej: każde takie przejście ma swój wpis.

- **Od czego liczymy 1 s (D-044):** od czasu decyzji o wpisie, nie od znacznika w logu. Dla przyjętej listy decyzja ma czas `przyjeto_ns` z wpisu „Publikacja” tego samego cyklu. Sam zapis następuje chwilę później, więc dwa wpisy w logu może dzielić o ułamki milisekundy mniej niż 1 s.
- **Wpisy Debug (D-041):** służą tylko do pomiarów, a REQ-25 ogranicza wpisy co cykl dopiero od poziomu Info. `fcw_consumer` po każdej publikacji z pętli głównej zapisuje „Publikacja”: przyczynę (`lista`, `odrzucona`, `timeout`, `okresowa`), `lista_ns`, `source_ns`, `przyjeto_ns`, `SteadyClock` przed `Update()` i po nim (`przed_ns`, `po_ns`), poziom i wynik. Wartość początkowa, ustawiana przed `OfferService` (4.1), nie ma takiego wpisu. `radar_provider` zapisuje w każdym cyklu „Cykl” z numerem ramki i liczbą obiektów.
- **Logi w pamięci (D-042):** w czasie przebiegu log konsoli powstaje w `/dev/shm/fcw_run/` w kontenerze, a przy zatrzymaniu, także po błędzie, skrypt kopiuje go do `config/fcw/.run/`. Pliki DLT są wyłączone. Powód: zapis na dysk w WSL2 wstrzymywał procesy na 4–15 ms, czyli zabierał do trzech czwartych limitu REQ-20. Wyniki F3 dotyczą więc logów w pamięci. Szczegóły i limit miejsca: `config/README.md`.
- **Język (D-035):** teksty wpisów są po polsku, bez znaków diakrytycznych.

## 7. Reakcja na błędy `ara::`

| Wywołanie | Reakcja |
|---|---|
| `Initialize` | `EXIT_FAILURE` bez wpisu w logu (D-031); aplikacja nie tworzy loggera i nie woła `Deinitialize` |
| `Create` Skeletonu, pierwsze `Update`, `OfferService`, `ReportExecutionState` | Error, sprzątanie, `EXIT_FAILURE` |
| `StartFindService`, także ponowne | Error, `EXIT_FAILURE` (Consumer bez wyszukiwania nie ma sensu) |
| `Create` proxy, `SetReceiveHandler`, `Subscribe` | Error, usunięcie proxy, ponowne `StartFindService` (D-032); poziom pozostaje `kUnavailable`. `StopFindService` według tej samej reguły co za pierwszym razem (4.1): woła je pętla główna po znalezieniu usługi, a przy zamykaniu tylko wtedy, gdy usługi jeszcze nie znaleziono |
| `GetNewSamples` z `kMaxSamplesReached` | brak danych, bez wpisu |
| `GetNewSamples` z innym błędem, `Send`, `Update` w pętli | Error z ograniczeniem częstości, praca trwa dalej |
| `Deinitialize` | `EXIT_FAILURE` bez wpisu w logu (D-031) |

Wyjątek D-031: poza okresem między `Initialize` i `Deinitialize` `ara::log` nie ma gwarancji działania, a jedynym pewnym sygnałem błędu jest `Result` (`core/src/core/include/ara/core/initialization.h:48-67`, `147-165`). REQ-25 zabrania innych wyjść, więc nie ma też wpisu na `std::cerr`. Przyczynę widać po kodzie wyjścia w logu `emd`. Sprawdzenie `HasValue()` obowiązuje nadal (REQ-16).

Każde `EXIT_FAILURE` z tej tabeli w pracy normalnej jest dla platformy nieoczekiwanym końcem: aplikacja startuje ponownie po ok. 1 s (4.6, REQ-28).

Konstruktory klas z `ara-gen` wołają `ValueOrThrow`, dlatego używamy tylko statycznych `Create()`, które zwracają `Result` (REQ-17).

## 8. Macierz REQ → komponent → test

Rodzaje testów jak w `docs/requirements.md`, sekcja 1.

| REQ | Temat | Komponent | Gdzie | Rodzaj testu |
|---|---|---|---|---|
| REQ-01 | TTC przy zbliżaniu | `fcw_core` | `ttc` | unit |
| REQ-02 | brak TTC | `fcw_core` | `ttc` | unit |
| REQ-03 | odległość zero | `fcw_core` | `ttc` | unit |
| REQ-04 | zbiór poziomów | `fcw_core`, kontrakt | `types.h`, `WarningLevelType` | review |
| REQ-05 | progi wejścia | `fcw_core` | `warning_logic` | unit |
| REQ-06 | histereza | `fcw_core` | `warning_logic` | unit |
| REQ-07 | stan początkowy | `fcw_core` | `warning_logic` | unit |
| REQ-08 | wybór obiektu | `fcw_core` | `warning_logic` | unit |
| REQ-09 | pusta lista | `fcw_core` | `warning_logic` | unit |
| REQ-10 | walidacja pól | `fcw_core` | `object_validator` | unit |
| REQ-11 | jakość | `fcw_core` | `object_validator` | unit |
| REQ-12 | walidacja listy | `fcw_core` | `warning_logic` | unit, integration |
| REQ-13 | Provider nie filtruje | `radar_provider` | `scenario_reader`, `frame_conversion` | integration |
| REQ-14 | timeout | `fcw_core`, `fcw_consumer` | `warning_logic`, `consumer_app` | unit, integration |
| REQ-15 | start i wyjście z degradacji | `fcw_core`, `fcw_consumer` | `warning_logic`, `warning_publisher` | unit, integration |
| REQ-16 | `ara::core::Result` | obie aplikacje | całość, `fcw_error_domain` | review, integration |
| REQ-17 | brak wyjątków | obie aplikacje, biblioteki | całość | review |
| REQ-18 | `fcw_core` bez `ara::` | `fcw_core` | całość | review (z buildem bez CAPI) |
| REQ-19 | okres ObjectList | `radar_provider` | `provider_app` | analysis |
| REQ-20 | opóźnienie | `fcw_consumer` | `consumer_app`, `warning_publisher` | analysis, integration |
| REQ-21 | publikacja w każdym cyklu | `fcw_consumer` | `consumer_app` | integration |
| REQ-22 | usługa ObjectList | `radar_provider` | `provider_app`, ARXML | integration, review |
| REQ-23 | wyszukiwanie i subskrypcja | `fcw_consumer` | `object_list_receiver` | integration |
| REQ-24 | usługa DriverWarning | `fcw_consumer` | `warning_publisher`, ARXML | integration |
| REQ-25 | logowanie | obie aplikacje | `main.cc`, `rate_limited_log` | integration, review |
| REQ-26 | cykl życia | obie aplikacje | `main.cc`, `*_app` | integration |
| REQ-27 | odtwarzanie scenariusza | `radar_provider` | `provider_app`, `scenario_reader` | integration |
| REQ-28 | wznowienie po awarii | platforma: `emd`, `smd` (`FcwSM`); obie aplikacje jako obiekt testu | `config/fcw/model/machine1/fcw_state_machine.arxml`, `scripts/fcw_deploy.sh` | integration, review |

Dodatkowo parser `scenario_reader` może mieć testy jednostkowe błędnych wierszy na hoście. Uzupełniają one REQ-13 i REQ-27, ale nie zastępują testów integracyjnych.

## 9. API `ara::` użyte w projekcie

| API | Plik w `~/merit/capi` |
|---|---|
| `ara::core::Initialize`, `Deinitialize` | `core/src/core/include/ara/core/initialization.h:67,165` |
| `ara::core::Result` | `core/src/core-types/include/ara/core/result.h` |
| `ara::core::InstanceSpecifier::Create` | `core/src/core-types/include/ara/core/instance_specifier.h:106` |
| `ara::core::SteadyClock::now` | `core/src/core-types/include/ara/core/steady_clock.h:73` |
| `ara::core::ErrorDomain`, `Abort` | `core/src/core-types/include/ara/core/error_domain.h`, `abort.h:90` |
| `ara::exec::ExecutionClient::ReportExecutionState` | `exec/execution-manager/src/execution-client/include/ara/exec/execution_client.h:173` |
| `ara::log::CreateLogger` | `log/src/log_lib/include/ara/log/logger_api.h:88` |
| Proxy: `Create`, `StartFindService`, `StopFindService` | `P/proxy/proxy.h:311,496,521` |
| Event w proxy: `Subscribe`, `Unsubscribe`, `SetReceiveHandler`, `UnsetReceiveHandler`, `GetNewSamples` | `P/proxy/event.h:209,221,254,296,418` |
| Field w proxy (test): `Subscribe`, `Get` | `P/proxy/field.h:436,762` |
| Skeleton: `Create`, `OfferService`, `StopOfferService` | `P/skeleton/skeleton.h:348,407,432` |
| Event w skeletonie: `Send` | `P/skeleton/event.h:342` |
| Field w skeletonie: `Update` | `P/skeleton/field.h:658` |

REQ-28 nie dodaje API: aplikacje nie wołają `ara::sm`, wznawianie daje konfiguracja `smd` (4.6).

## 10. Otwarte sprawy

Ustalone:

| Nr | Sprawa | Ustalenie | Decyzja |
|---|---|---|---|
| 1 | Opóźnienie startu odtwarzania (4.1) | 3000 ms, zmieniane argumentem | D-021 |
| 2 | Parser scenariusza i wspólna domena błędów (2.2, 2.3) | osobne biblioteki `libs/scenario_reader` (bez `ara::`) i `libs/fcw_error_domain` | D-021 |
| 3 | Reguły formatu scenariusza (`model/scenario_format.md`) | błędny wiersz odrzuca cały plik; bity NaN nie są zachowane; oczekiwane wyniki w osobnym pliku (sekcje 2–6) | D-023 |
| 4 | Dane Open ACC (`model/scenario_format.md`, sekcja 7): próbki co 0,1 s a cykl 50 ms; wybór odcinków | interpolacja liniowa w generatorze; bez górnej granicy 200 m, bo po D-022 nie jest potrzebna | D-023 |
| 5 | Kryteria testów bez DEC w REQ-01, 19, 20 | 1e-9, 10 ms, 99 %, 60 s | D-023 |
| 6 | Obiekty dalej niż 200 m i lista z samymi niepoprawnymi obiektami (2.2, REQ-10, REQ-12) | obiekt poza zasięgiem jest pomijany, a lista przyjęta; lista z samymi niepoprawnymi obiektami jest odrzucona | D-022 |
| 7 | Odbiorca DriverWarning dostaje `level` spoza 0–3 (3.2, uwaga w REQ-24) | traktuje go jak `kUnavailable` | D-023 |
| 8 | Głębokość kolejki ObjectList w Consumerze (5) | `Subscribe(4)` | D-023 |
| 9 | Identyfikatory kontekstu logów (6) | `RADP` i `FCWC` | D-023 |
| 10 | Wznawianie po awarii (4.6, REQ-28) | REQ-28 w wersji 1.1; `kRestartTimeoutMs` = 2000 ms (DEC-18); bez limitu prób, przerwa `kRestartDelayMs` = 1000 ms (DEC-19) | D-040 |

Punkty 3–5 i 7–9 są poza DEC; ludzie zatwierdzili je przy zamrożeniu kontraktów (D-023), a w tekście mają znacznik [POZA DEC – zatwierdzone przy zamrożeniu (D-023)]. Punkty 8 i 9 dotyczą tylko kodu aplikacji, nie kontraktu.

Do sprawdzenia w CAPI ([NIEPEWNE] w tekście): numer własnej domeny błędów (2.2), znaczenie 1400 B (3.1), czekanie z zegarem monotonicznym w GCC 9 (5).

## 11. Historia zmian

| Wersja | Data | Zmiana |
|---|---|---|
| 0.1 | 2026-12-15 | Pierwszy szkic (F1-04), na 17 zatwierdzonych decyzjach DEC (D-019, D-020); nazwy typów wspólne z ARXML (F1-06). Nie zamrożony |
| 0.2 | 2026-12-15 | F1-04a: `Expected<T, E>`, błędy pliku scenariusza i ich zamiana na `FcwErrorDomain` (2.2); ustalenia D-021 (2.3, 4.1, 10); `kAllObjectsInvalid` oznaczone [PROPOZYCJA – poza DEC]. Nie zamrożony |
| 0.3 | 2026-12-15 | F1-04b, decyzja D-022: `ValidateObject` zwraca `ObjectRange`, obiekt poza zasięgiem nie jest błędem i jest liczony osobno; `kInvalidDistance` bez górnej granicy; `kAllObjectsInvalid` zatwierdzone (2.1, 2.2, 3.1, 6, 10). Nie zamrożony |
| 0.4 | 2026-12-15 | F1-08: wyniki próby F1-07 (3.1, 3.2), w tym zmierzone 684 B danych listy 32 obiektów (700 B z nagłówkiem); reguła dla odbiorców: `level` spoza 0–3 jak `kUnavailable` [PROPOZYCJA – poza DEC] (3.2); pełna lista propozycji w sekcji 10 (dodane punkty 7–9); w tabeli publikacji dopisana lista odrzucona w degradacji, zgodnie z REQ-21. Nie zamrożony |
| 1.0 | 2026-12-16 | Zamrożenie (F1-11, D-023): wersja 1.0, status ZAMROŻONE w nagłówku, wiersz „Zatwierdzenia”. Reguła szukania usługi z F1-09 (4.1, diagramy 4.1 i 4.5): handler `StartFindService` tylko zapisuje uchwyt, `StopFindService` zaraz po znalezieniu, przy zamykaniu tylko bez znalezionej usługi. REQ-23 bez zmian. Poza tym treść bez zmian względem 0.4 |
| 1.0.1 | 2026-12-16 | Tylko opisy (F2-14, zgoda ludzi D-033). AUD-11: znacznik [PROPOZYCJA – poza DEC] zmieniony na [POZA DEC – zatwierdzone przy zamrożeniu (D-023)] w definicji (1), w nagłówku, w 3.2, 5 i 6; w sekcji 10 punkty 3–5 i 7–9 przeniesione do „Ustalone” z D-023. Sekcja 7: nieudane `Initialize` i `Deinitialize` to `EXIT_FAILURE` bez wpisu w logu (D-031), po błędzie `Create` proxy, `SetReceiveHandler` albo `Subscribe` ponowne `StartFindService` z tą samą regułą `StopFindService` (D-032). Sekcja 5, „Zniknięcie usługi”: proxy zostaje, `kUnavailable` daje zwykły timeout (D-032). Sekcja 2.3: plik spoza listy, gdy wymaga go D-030. Wymagania v1.0.1. Progi, liczby, interfejsy, diagramy i ARXML bez zmian |
| 1.1 | 2026-12-16 | **Zatwierdzone przez ludzi (D-040)**, F2-17, na podstawie D-037 i D-039. Nowa sekcja 4.6: sekwencja wznowienia po awarii (kto wykrywa, kto uruchamia, co widzi druga aplikacja) i ograniczenia. 4.1: wyjście przed `kRunning` wznawiane co ok. 1 s, z listy „Do sprawdzenia w CAPI” (10) usunięte. 4.5: SIGTERM spoza `emd` to nieoczekiwany koniec. Sekcja 5: powrót do tego samego proxy potwierdzony w F2-16. Sekcja 7: `EXIT_FAILURE` prowadzi do wznowienia. Macierz (8): REQ-28. Sekcja 9: bez nowego API. Sekcja 10: wznawianie (REQ-28, DEC-18, DEC-19) w „Ustalone” jako punkt 10. Poprawka przy zatwierdzeniu: ograniczenie w 4.6 obejmuje nadpisanie zatrzymania całego systemu i jednej aplikacji, przypadek jednej aplikacji jako [NIEPEWNE] do testu REQ-28 w F3. Status ZAMROŻONE z zatwierdzeniem wersji 1.1, wymagania v1.1. Interfejsy, ARXML interfejsów, format scenariusza i reakcje z sekcji 7 bez zmian |
| 1.1.1 | 2026-12-16 | Tylko opisy (F3-11, zgoda ludzi D-047), stan po F2 i F3. Nowa sekcja 2.4: odbiorca testowy. 2.3: `object_list_host.{h,cc}` i `fcw_error_domain.cc`, zgodnie z kodem (D-029, D-030, D-032). 4.5: przerwa 150 ms przy zamykaniu Consumera (D-038). 4.6: wyniki F3 (czasy, proxy odbiorcy, żądania w oknie wznawiania) zamiast dwóch znaczników [NIEPEWNE], ograniczenie D-045. 5: wynik REQ-20. 6: wpisy Debug (D-041), logi w pamięci (D-042), liczenie odstępu ostrzeżeń (D-044), język (D-035). Wymagania, DEC, progi, interfejsy i ARXML bez zmian. Po F3-11 (F3-11c, zgoda ludzi D-054): w `model/fcw_service_interfaces.arxml` doszedł tylko komentarz licencyjny AUTOSAR ze źródłem pliku, treść kontraktu v1.1 bez zmian |
