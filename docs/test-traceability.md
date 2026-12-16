# Macierz weryfikacji wymagań FCW

Kontrakt v1.1 (D-040), zadania F2-07, F2-08 i F2-20. Rodzaje
weryfikacji pochodzą z sekcji 8 [architektury](architecture.md).
Każdy wiersz ocenia wskazany sposób weryfikacji. Wymaganie z kilkoma
wierszami jest w pełni zaliczone, gdy zaliczono je wszystkie.

Ścieżki logów są względne wobec `~/OpenBot/Shared/fcw_logs/f2/`.
Sekcje audytu oznaczają sekcje [Audytu F2](../reports/audit.md#audyt-f2).
Logi aplikacji pokazują poziom zgłoszony przez Consumera. Odbiór tego
poziomu i znacznika czasu przez niezależnego klienta wymaga próby w F3.

Liczby w kolumnie „Liczba testów” dotyczą nazwanych testów GoogleTest
z etykietą CTest `unit`. Jeden test może pokrywać kilka wymagań
i zawierać tabelę przypadków. Nazwy w tabeli pomijają nazwę zestawu.
Zestawy to `TtcTest`, `ObjectValidatorTest`, `WarningLogicTest`,
`ExpectedTest`, `ExpectedDeathTest`, `ScenarioReaderFileTest`
i `ScenarioReaderRepositoryTest`. Dowód zbiorczy dla wierszy `unit`
to `f2-10b_repo_ci.log` i `f2-10b_repo_sanitizers.log` w katalogu
głównym logów F2. Oba przebiegi miały 66 zarejestrowanych testów,
65 zaliczonych i jeden pominięty z powodu braku odpowiedniego locale.
Test locale zaliczono w osobnym przebiegu F2-08 opisanym poniżej.
`f2-10b_repo_rc.log` podaje kod 0 dla obu przebiegów F2-10b.

| Wymaganie | Weryfikacja | Rodzaj | Liczba testów | Stan |
|---|---|---|---:|---|
| REQ-01 | `ComputesDistanceDividedByClosingSpeed`, `ComputesTtcJustBeyondMinimumClosingSpeed` | unit | 2 | zaliczone w F2 |
| REQ-02 | `OmitsTtcAtAndAboveMinimumClosingSpeedBoundary`, `ComputesTtcJustBeyondMinimumClosingSpeed` | unit | 2 | zaliczone w F2 |
| REQ-03 | `ZeroDistanceWhenClosingOrStationaryGivesZeroTtc`, `ZeroDistanceWhenSeparatingHasNoTtc` | unit | 2 | zaliczone w F2 |
| REQ-04 | Przegląd `WarningLevel` w [types.h](../libs/fcw_core/include/fcw_core/types.h) i `WarningLevelType` w [fcw_types.arxml](../model/fcw_types.arxml). Kody 0–3 dodatkowo sprawdza `WarningLevelValuesMatchContract`. | review, unit | 1 | zaliczone w F2 |
| REQ-05 | `EscalatesImmediatelyAtInclusiveThresholds`, `EscalatesFromPreliminaryAtCollisionThreshold` | unit | 2 | zaliczone w F2 |
| REQ-06 | `EscalatesFromPreliminaryAtCollisionThreshold`, `DeescalatesAtShiftedThresholdsWithoutRaisingLevel`, `ClearsCollisionImmediatelyWithoutThreat`, `ProcessingAtDeadlineBeforeTimeoutKeepsCollision`, `TimeoutAtDeadlineBeforeProcessingResetsHysteresis` | unit | 5 | zaliczone w F2 |
| REQ-07 | `FirstTimestampMayBeZeroAndUsesNoneAsPreviousLevel`, `TimeoutAtDeadlineBeforeProcessingResetsHysteresis` | unit | 2 | zaliczone w F2 |
| REQ-08 | `SelectsMinimumTtcRatherThanMinimumDistance`, `BreaksEqualTtcTieByDistanceBeforeId`, `BreaksEqualTtcAndDistanceTieByIdIncludingZero`, `IgnoresOutOfRangeObjectWithSmallerTtc`, `ExcludesInvalidObjectsAndCountsEachOnlyOnce`, `ClearsCollisionImmediatelyWithoutThreat` | unit | 6 | zaliczone w F2 |
| REQ-09 | `ClearsCollisionImmediatelyWithoutThreat`, `AcceptsOutOfRangeListsAndRefreshesTimeout`, `AcceptsMixedInvalidAndOutOfRangeList` | unit | 3 | zaliczone w F2 |
| REQ-10 | `RejectsNonFiniteAndNegativeDistances`, `ClassifiesDistancesAtAndAroundRangeLimit`, `AcceptsBothSignsAtRelativeSpeedLimit`, `RejectsNonFiniteAndExcessiveRelativeSpeeds`, `ReportsFirstErrorBeforeClassifyingRange`, `IgnoresOutOfRangeObjectWithSmallerTtc`, `ExcludesInvalidObjectsAndCountsEachOnlyOnce` | unit | 7 | zaliczone w F2 |
| REQ-11 | `ClassifiesQualityAtAndAroundLimits`, `ReportsFirstErrorBeforeClassifyingRange`, `ExcludesInvalidObjectsAndCountsEachOnlyOnce` | unit | 3 | zaliczone w F2 |
| REQ-12 | `FirstTimestampMayBeZeroAndUsesNoneAsPreviousLevel`, `AcceptsExactlyThirtyTwoObjectsIncludingOutOfRange`, `RejectionsPreserveLevelTimestampAndTimeoutDeadline`, `ReportsFirstListErrorInDocumentedOrder`, `AcceptsOutOfRangeListsAndRefreshesTimeout`, `AcceptsMixedInvalidAndOutOfRangeList`, `StartsDegradedUntilFirstAcceptedList`, `TimeoutDoesNotResetTimestampOrdering` | unit | 8 | zaliczone w F2 |
| REQ-12 | Ciąg niepoprawnych list. W `20261216T084717Z-Running/ara_loader.log` po zaakceptowaniu ramki 1 wystąpiło odrzucenie listy z samymi błędnymi obiektami i przejście z `kCollision` do `kUnavailable` po 150 ms, podczas gdy Provider nadal wysyłał ramki. Późniejsze poprawki dotyczyły wznawiania i zamykania, a ten przebieg dotyczy walidacji podczas pracy. | integration | | zaliczone w F2 |
| REQ-13 | [Testy czytnika scenariuszy](#testy-czytnika-scenariuszy) | unit | 24 | zaliczone w F2 |
| REQ-13 | W `20261216T111540Z-Running/ara_loader.log` Provider odrzucił `invalid_header.csv` z Error w wierszu 2 i kodem 1, bez wpisu cyklu lub `kRunning`. W F3 niezależny Proxy ma porównać obiekty i bity pól z poprawnym plikiem zawierającym wartości specjalne oraz potwierdzić brak eventów przy odrzuceniu pliku. | integration | | częściowo w F2, reszta w F3 |
| REQ-14 | `UsesLocalReceiveTimeAndEntersDegradationOnlyOnce`, `RejectionsPreserveLevelTimestampAndTimeoutDeadline`, `AcceptsOutOfRangeListsAndRefreshesTimeout`, `ProcessingAtDeadlineBeforeTimeoutKeepsCollision`, `TimeoutAtDeadlineBeforeProcessingResetsHysteresis`, `EarlierLocalTimePreservesCollisionWarning` | unit | 6 | zaliczone w F2 |
| REQ-14 | W `f2-16/20261216T111358Z-kill/` (`summary.txt`, `ara_loader.log`) Consumer przeszedł do `kUnavailable` po 150 ms od ostatniej listy przed utratą Providera oraz po 151 ms od ostatniej listy po końcu odtwarzania. Oba wyniki mieszczą się w 200 ms. | integration | | zaliczone w F2 |
| REQ-15 | `StartsDegradedUntilFirstAcceptedList`, `FirstTimestampMayBeZeroAndUsesNoneAsPreviousLevel`, `UsesLocalReceiveTimeAndEntersDegradationOnlyOnce`, `ProcessingAtDeadlineBeforeTimeoutKeepsCollision`, `TimeoutAtDeadlineBeforeProcessingResetsHysteresis`, `TimeoutDoesNotResetTimestampOrdering` | unit | 6 | zaliczone w F2 |
| REQ-15 | W `f2-16/20261216T111443Z-consumer-first/` Consumer czekał bez Providera do 5116 ms (`summary.txt`). W pierwszym cyklu wpis `kUnavailable → kPreliminary` jest 1 ms po logu pierwszej ramki (`ara_loader.log`). Audyt F2 §2 potwierdza ustawienie początkowej wartości przed ofertą. W F3 sprawdzić u odbiorcy wartość początkową, poziom pierwszej decyzji i jej opóźnienie względem `timestamp_ns`. | integration | | częściowo w F2, reszta w F3 |
| REQ-16 | Audyt F2 §3 potwierdza sprawdzanie `HasValue()`. `f2-10b_repo_ci.log` wykazał 0 nieudanych jednostek clang-tidy przy 21 analizowanych, w tym 12 z CAPI. Konfiguracja i ograniczenia kontroli są w [raporcie analizy](../reports/static-analysis.md#2-konfiguracja). Próba błędu dała Error w wierszu 2 i kod 1 w `20261216T111540Z-Running/ara_loader.log`. | review, integration | | zaliczone w F2 |
| REQ-17 | `HoldsValue`, `HoldsError`, `MovesAndExtractsMoveOnlyValue`, `MovesAndExtractsMoveOnlyError`, `AbortsOnUncheckedValueRead`, `AbortsOnUncheckedErrorRead`, `AbortsOnValueReadFromError`, `AbortsOnErrorReadFromValue`, `MustCheckAgainAfterMove`. Uzupełniają weryfikację zachowania `Expected` zgodnie z D-026. | unit | 9 | zaliczone w F2 |
| REQ-17 | Zwracanie kodu i wiersza w `Expected` przy błędzie odczytu lub formatu. Przypadki błędów w [testach czytnika scenariuszy](#testy-czytnika-scenariuszy). | unit | 17 | zaliczone w F2 |
| REQ-17 | Cel `lint` w przebiegu `ci` uruchomił `no-exceptions`. `f2-10b_repo_ci.log` podaje 49 plików, OK. Przegląd uzupełniający w audycie F2 §3 i zakres reguły w [raporcie analizy](../reports/static-analysis.md#2-konfiguracja). | review | | zaliczone w F2 |
| REQ-18 | Audyt F2 §3 potwierdza brak nagłówków `ara/` w `fcw_core`. `f2-10b_repo_ci.log` potwierdza `FCW_WITH_CAPI=OFF`, 65 zaliczonych testów i pominięty test locale. | review | | zaliczone w F2 |
| REQ-19 | W `f2-16/b-b-v5b-20261216T105808Z/ara_loader.log` wpisy cykli Providera obejmują 59 900 ms. 1186 z 1198 odstępów wpisów mieści się w 40–60 ms, skrajne to 35 i 65 ms. To około 98,998% dla rozdzielczości logu 1 ms. W F3 zmierzyć odchyłkę na kolejnych `timestamp_ns` w pełnych 60 s i sprawdzić próg 99%. | analysis | | częściowo w F2, reszta w F3 |
| REQ-20 | Przez 60 s na Machine1 mierzyć czas od znacznika `timestamp_ns` rzeczywistej ObjectList do powrotu z pierwszego `Update()` dla tej listy. Sprawdzić limit `kMaxLatencyMs` w co najmniej 99% cykli. Wpis zmiany poziomu nie daje pomiaru dla wszystkich list. | analysis, integration | | F3 |
| REQ-21 | Potrzebny licznik u subskrybenta DriverWarning również przy niezmienionym poziomie. Minimum to 190 publikacji w 10 s pracy normalnej oraz 190 w 10 s degradacji. | integration | | F3 |
| REQ-22 | W `f2-16/20261216T111443Z-consumer-first/` rzeczywisty Consumer zasubskrybował ObjectList i ocena scenariusza `ccrs.csv` przeszła w 3/3 cyklach (`summary.txt`, `ara_loader.log`). `f2-16/20261216T111358Z-kill/build.log` pokazuje cele generowania obu aplikacji, a `git ls-files -- ':(glob)**/gen/**'` nie zwraca wersjonowanych artefaktów. W F3 potwierdzić odbiór eventów i pól przez testowy Proxy. | integration, review | | częściowo w F2, reszta w F3 |
| REQ-23 | 3/3 ocen dla każdej kolejności startu w `f2-16/20261216T110734Z-provider-first/summary.txt` i `f2-16/20261216T111443Z-consumer-first/summary.txt`. Ocena dotyczy odebranych ramek. `ara_loader.log` w drugim katalogu pokazuje `StartFindService` i `Subscribe`. Zatrzymanie Consumera oczekującego bez Providera po D-038 dało kod 0 w 109 ms (`20261216T102434Z-ConsumerOnly/stop.txt`). Odczyt stanu w oczekiwaniu u niezależnego odbiorcy pozostaje w REQ-15 i REQ-24. | integration | | zaliczone w F2 |
| REQ-24 | Audyt F2 §2 potwierdza pierwsze `Update(kUnavailable)` przed `OfferService`. Log Consumera w `f2-16/20261216T111443Z-consumer-first/ara_loader.log` potwierdza zmianę z `kUnavailable` na `kPreliminary` przy TTC 4,0 s. W F3 porównać powiadomienia z wzorcem, dołączyć późnego subskrybenta i odczytać bieżący poziom przez `Get()`. | integration | | częściowo w F2, reszta w F3 |
| REQ-25 | W `20261216T093805Z-Running/ara_loader.log` są wpisy Info o zmianach poziomu i Warn o błędach oraz degradacji po 150 ms. `20261216T111540Z-Running/ara_loader.log` ma Error z wierszem 2. Audyt F2 §3 obejmuje limit ostrzeżeń i błąd `Initialize()`. Wyszukanie `std::cout` i wywołań `printf` w obu aplikacjach nie dało trafień. W F3 uzupełnić próbę ograniczenia częstości z powtórzeniami, brak Warn dla obiektu poza zasięgiem i przegląd ścieżki błędu `Deinitialize()` według D-031. | integration, review | | częściowo w F2, reszta w F3 |
| REQ-26 | Na konfiguracji z F2-16 obie aplikacje zgłosiły `kRunning`, a po SIGTERM zakończyły się kodem 0 w 83 ms (Provider) i 223 ms (Consumer), bez SIGKILL (`ara_loader.log` i `stop.txt` w `f2-16/20261216T111443Z-consumer-first/`). Próby po D-038 w `f2-18/20261216T102252Z-term/summary.txt`: 40/40, maks. 267 ms dla Consumera. | integration | | zaliczone w F2 |
| REQ-27 | [Testy czytnika scenariuszy](#testy-czytnika-scenariuszy) | unit | 24 | zaliczone w F2 |
| REQ-27 | Po 80 cyklach Providera log pokazał koniec scenariusza, `kUnavailable` po 150–151 ms i działającego Providera do SIGTERM (`f2-16/20261216T111443Z-consumer-first/`: `ara_loader.log`, `summary.txt`, `stop.txt`). Błędny plik dał Error w wierszu 2 i kod 1 (`20261216T111540Z-Running/ara_loader.log`). W F3 niezależny subskrybent ma potwierdzić dokładnie N list we właściwej kolejności, brak nadawania po końcu i odbiór `kUnavailable`. | integration | | częściowo w F2, reszta w F3 |
| REQ-28 | [Próby wznawiania na Machine1](#próby-wznawiania-na-machine1) z rozpisaniem punktów 1–7 kontraktu | integration | | częściowo w F2, reszta w F3 |
| REQ-28 | Audyt F2 §2 i §5 potwierdza wznawianie przez konfigurację platformy. Wyszukanie `ara/sm/` oraz wywołań tworzenia i uruchamiania procesów w obu aplikacjach nie dało trafień. `f2-16/b-a-v5b-20261216T104831Z/steps.txt` pokazuje wdrożenie przerwy 1 s w automacie platformy. | review | | zaliczone w F2 |

## Próby wznawiania na Machine1

W `f2-13/20261216T090753Z-kill/summary.txt` Provider wrócił dopiero
po ręcznym żądaniu `Running`, więc przebieg opisuje stan sprzed F2-16.
`f2-13a/20261216T095315Z-consumer-first/summary.txt` dokumentuje porażkę
zamykania z sygnałem 11, którą objęło F2-18. Oba wyniki służą
porównaniu przed poprawkami.

| Punkt REQ-28 | Dowód z F2 | Do sprawdzenia |
|---|---|---|
| 1. Awaria pojedynczego procesu | `f2-16/odbior-20261216T111010Z/` (`steps.txt`, `ara_loader.log`): sześć wznowień po sygnałach 6, 9, 11 i zewnętrznym SIGTERM. Od wpisu EMD o końcu do `kRunning` mija 1021–1024 ms. Przy awariach pojedynczych partner zachował PID. `f2-16/20261216T111358Z-kill/summary.txt` mierzy 1023 ms od SIGKILL Providera. `f2-16/20261216T105808Z-term-direct/summary.txt` wykazuje 32/32 wznowienia Consumera po zewnętrznym SIGTERM. | Brakuje próby SIGABRT Providera oraz pomiaru od wysłania sygnału dla pełnej macierzy aplikacja × sygnał. |
| 2. Degradacja, powrót i stan po wznowieniu | `f2-16/20261216T111358Z-kill/`: ten sam Consumer wszedł w degradację po 150 ms, a po pierwszej ramce nowego Providera przeszedł z `kUnavailable` do `kPreliminary` ok. 2 ms po wpisie cyklu tej ramki (`summary.txt`, `ara_loader.log`). `f2-16/b-b-v5b-20261216T105808Z/ana.txt`: pierwsze listy dla wznawianego Consumera 57–85 ms po `kRunning`. | Odbiorca DriverWarning ma potwierdzić wartość początkową po wznowieniu Consumera i odbiór od nowego procesu przez wcześniej działające proxy (architektura §4.6). |
| 3. Serie awarii | `f2-16/b-a-v5b-20261216T104831Z/ana.txt` i `f2-16/b-b-v5b-20261216T105808Z/ana.txt`: po 5 kolejnych SIGKILL tej samej aplikacji, od końca do `kRunning` 1021–1024 ms dla Providera i 1018–1022 ms dla Consumera. W mieszanej serii z punktu 1 również wznowiono wszystkie procesy. | Powtórzyć osobną serię 5 awarii ściśle na zmianę z pomiarem od sygnału. |
| 4. Awarie nakładające się | `f2-16/b-d-v5b-20261216T105109Z/` (`steps.txt`, `ana.txt`, `ara_loader.log`): przy jednoczesnym SIGKILL oba procesy wróciły do `kRunning` po 1023–1024 ms od wpisów końca. Gdy drugi proces zakończył się 4 ms po pierwszym, oba zgłosiły `kRunning` po 1020–1024 ms od swoich końców. | Powtórzyć z wymuszonym trafieniem w fazę wznawiania pierwszej aplikacji i mierzyć od każdego sygnału. |
| 5. Zły plik, zwłoka i koniec pętli | Log `20261216T111540Z-Running/ara_loader.log` pokazuje 31 startów w ciągu 32,411 s od pierwszego do ostatniego, 31 wpisów Error z wierszem 2 i 31 wyjść z kodem 1 przed `kRunning`. Odstępy między startami wynoszą 1051–1103 ms, od końca do następnego startu 996–1024 ms. Ostatni start nastąpił po przejściu grupy do `Off`. Żądanie `Off` odnotowano 437 ms po poprzednim końcu, w oknie wznowienia. W osobnej próbie `f2-16/b-e2-v5b-20261216T105322Z/steps.txt` nie było procesów 5 s po `Off`, po próbie ze złym plikiem trwającej ok. 10 s. | Jeden pełny protokół z pętlą dłuższą niż 15 s, ewentualnym ponowieniem `Off` i obserwacją braku startów przez 5 s. |
| 6. Zatrzymanie na żądanie po oknie wznawiania | `f2-16/b-f-v5b-20261216T105959Z/`: po awariach potwierdzono `Off`, oba kody 0 i brak obu procesów po 6 s (`steps.txt`, `ana.txt`). `f2-16/b-g-v5b-20261216T110215Z/`: przejścia do `ProviderOnly` i `ConsumerOnly` zakończyły zatrzymany proces kodem 0, lecz następny celowy sygnał nastąpił przed upływem 5 s. | Potwierdzić brak wznowienia przez 5 s po osobnym zatrzymaniu każdej aplikacji. |
| 7. Zatrzymanie w oknie wznawiania | `f2-16/b-o-20261216T105557Z/steps.txt`: pierwsze `Off` nadpisane, po drugim poleceniu brak obu procesów po 3 s. `f2-16/odbior-20261216T111010Z/`: przy natychmiastowym `fcw_stop` para wróciła, skrypt miał kod 1, a potem procesy i EMD zniknęły. Brak osobnego drugiego `fcw_stop` w krokach tego przebiegu. | Sprawdzić całe FCW i każdą aplikację osobno w pierwszej sekundzie po awarii, ponowić żądanie po wznowieniu, jeżeli zostało nadpisane, i obserwować 5 s. Zatrzymanie jednej aplikacji w tym oknie ma status [NIEPEWNE] w architekturze §4.6. |

## Do zrobienia w F3

Plan prób Machine1, kod niezależnego odbiorcy i ocena CSV są w
[tests/integration/README.md](../tests/integration/README.md). Zaliczenie
przypadków integracyjnych wymaga uruchomienia sondy na platformie i
zachowania wskazanego śladu pomiarowego. Do REQ-20 potrzebne są znaczniki
przed i po pierwszym udanym `Update()` dla każdej mierzonej listy.

- Uruchomić niezależne Proxy ObjectList i odbiorcę DriverWarning. Porównać
  pola i liczbę ramek, sprawdzić scenariusz i stan początkowy, późną
  subskrypcję oraz `Get()` (REQ-13, REQ-15, REQ-22, REQ-24, REQ-27).
  Zliczyć powiadomienia w pracy normalnej i w degradacji. Obowiązuje
  tylko minimum 190 w każdym oknie 10 s (REQ-21).
- Zmierzyć okres z `timestamp_ns` i opóźnienie do powrotu z pierwszego
  `Update()` w 60-sekundowych przebiegach na Machine1. Sprawdzić
  kryterium 99% cykli (REQ-19, REQ-20).
- Powtórzyć pomiary i wspólne zamykanie pod obciążeniem, w tym sprawdzić
  obejście D-038. Domknąć przegląd ścieżek logowania REQ-25.
- Domknąć punkty REQ-28 z tabeli, zwłaszcza próbę pętli dłuższej niż 15 s
  z kontrolą przez 5 s po zatrzymaniu oraz `Off`, `ProviderOnly`
  i `ConsumerOnly` w pierwszej sekundzie po awarii. Próba wznawiania pod
  obciążeniem uzupełnia dowody, bo ten warunek jest poza zakresem REQ-28.

## Testy czytnika scenariuszy

| Zakres | Testy w [scenario_reader_test.cc](../tests/scenario_reader_test.cc) | Liczba |
|---|---|---:|
| Odczyt poprawnych danych | `ReadsContractExampleFieldByField`, `ReadsOneFrameWithAnEmptyList`, `KeepsAllThirtyThreeObjectsInInputOrder`, `PreservesFloatingPointAndIntegerBoundaries`, `AcceptsUtf8AndOptionalMetadata`, `ReadsDecimalDotWithDecimalCommaLocale`, `AcceptsAllRepositoryScenarios` | 7 |
| Błędy otwarcia, odczytu i tekstu | `ReportsMissingFileAtLineZero`, `ReportsDirectoryAsReadFailureAtLineZero`, `RejectsInvalidUtf8AndBomAtTheOffendingLine`, `RejectsCarriageReturnAndMissingFinalLineFeed` | 4 |
| Nagłówek i kolumny | `RequiresExactMetadataSyntaxAndNonemptyValue`, `RequiresExactVersionAndCycleValues`, `RejectsUnknownDuplicateAndMisplacedKeys`, `ReportsMissingMetadataBeforeBadColumns`, `RejectsMissingOrIncorrectColumns` | 5 |
| Wiersze, liczby, ramki i liczba wierszy | `RejectsOutOfRangeAndNonAsciiIntegers`, `RejectsInvalidRowsAndEmptyListConflicts`, `RejectsInvalidRealGrammarAndOverflow`, `RejectsNonzeroStartAndBrokenFrameSequence`, `ChecksRowCountAndRequiresAtLeastOneFrame` | 5 |
| Pierwszeństwo błędów i indeks wzorców | `PrefersEarlierErrorCodeInTheSameLine`, `ReportsFirstBadLineBeforeLaterErrors`, `RejectsIndexedFilesWithExpectedCodeAndLine` | 3 |

Zestaw obejmuje dziesięć kodów `ScenarioErrorCode` z numerem wiersza
i jedenaście punktów D-027. Testy repozytorium wyszukują poprawne
scenariusze w `data/scenarios/` i sprawdzają pliki odrzucone według
[invalid/index.csv](../data/scenarios/invalid/index.csv). W F2-08
sprawdzono 21 poprawnych plików i 12 pozycji indeksu.

## Wyniki F2-07

- `cmake --workflow --preset ci` oraz `cmake --workflow --preset sanitizers`
  zakończyły się kodem 0. CTest zgłosił 41/41 zaliczonych testów w obu
  przebiegach.
- D-025 sprawdzono w obu kolejnościach przy 150 ms od ostatniej przyjętej
  listy. Po `kCollision` nowa lista z TTC 3,4 s zachowuje `kCollision`, gdy
  `ProcessList` jest pierwsze. Gdy pierwsze jest `CheckTimeout`, wykrywa
  degradację, a kolejna decyzja ma `kPreliminary` oraz
  `exited_degradation == true`.
- Próba kontrolna REQ-05 w tymczasowej kopii repozytorium dała 1/1
  zaliczony test przed zmianą progu `kCollisionTtcS` z 3,0 s na 2,9 s.
  Po zmianie `EscalatesImmediatelyAtInclusiveThresholds` wykrył
  `kPreliminary` zamiast `kCollision` przy 3,0 s i 2,99 s. CTest zakończył
  się oczekiwanym kodem 8.

## Wyniki F2-08

- `cmake --workflow --preset ci` oraz `cmake --workflow --preset sanitizers`
  zakończyły się kodem 0 i wynikiem 66/66. Test przecinka dziesiętnego
  zaliczono z tymczasowym locale `pl_PL.UTF-8` wskazanym przez `LOCPATH`.
  Przy braku odpowiedniego locale GoogleTest podaje powód pominięcia.
- `EarlierLocalTimePreservesCollisionWarning` potwierdza, że cofnięcie
  czasu wejściowego o 1 ns względem odbioru ostatniej poprawnej listy
  zachowuje poziom `kCollision` i nie uruchamia degradacji.
- Trzy niezależne zmiany w kopii repozytorium polegały na przyjmowaniu
  przepełnionych liczb rzeczywistych, dopuszczaniu pierwszej ramki po 0 ms
  oraz ignorowaniu brakujących wierszy danych. Każda zmiana spowodowała
  porażkę odpowiedniego testu i kod 8 w CTest. Przed zmianami wszystkie
  trzy testy przeszły.
- F2-08a dodało siedem przypadków do istniejących testów czytnika: trzy niepoprawne sekwencje UTF-8, dwa powtórzone klucze nagłówka, komentarz z pięcioma polami i pustą jakość. Przebiegi `ci` i `sanitizers` zaliczyły po 66/66 testów z kodem 0.
