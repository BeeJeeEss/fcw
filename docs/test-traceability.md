# Macierz weryfikacji wymagań FCW

Kontrakt v1.1 (D-040), zadania F2-07, F2-08, F2-20, F3-06 i F3-08. Rodzaje
weryfikacji pochodzą z sekcji 8 [architektury](architecture.md).
Każdy wiersz ocenia wskazany sposób weryfikacji. Wymaganie z kilkoma
wierszami jest w pełni zaliczone, gdy zaliczono je wszystkie.

Ścieżki logów F2 są względne wobec `~/OpenBot/Shared/fcw_logs/f2/`.
Dowody w sekcji [F3-06](#wyniki-f3-06) są względne wobec
`~/OpenBot/Shared/fcw_logs/f3/f3-06/`.
Sekcje audytu oznaczają sekcje [Audytu F2](../reports/audit.md#audyt-f2).
Logi aplikacji pokazują poziom zgłoszony przez Consumera, a CSV sondy
w F3 potwierdzają odebrany poziom i znacznik czasu.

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
| REQ-13 | F3-06: cztery przebiegi `sequence` potwierdziły wszystkie obiekty i ich kolejność, bity pól skończonych i ±∞ oraz odebranie NaN. W F2 w `20261216T111540Z-Running/ara_loader.log` błędny nagłówek dał Error w wierszu 2 i kod 1 przed `kRunning`. Niezależny pomiar braku eventów dla odrzuconego pliku pozostaje otwarty. | integration | | częściowo, F3-06 PASS dla poprawnych plików |
| REQ-14 | `UsesLocalReceiveTimeAndEntersDegradationOnlyOnce`, `RejectionsPreserveLevelTimestampAndTimeoutDeadline`, `AcceptsOutOfRangeListsAndRefreshesTimeout`, `ProcessingAtDeadlineBeforeTimeoutKeepsCollision`, `TimeoutAtDeadlineBeforeProcessingResetsHysteresis`, `EarlierLocalTimePreservesCollisionWarning` | unit | 6 | zaliczone w F2 |
| REQ-14 | F3-06: od przyjęcia ostatniej poprawnej listy do `Update(kUnavailable)` 150,227–150,431 ms po końcu `ccrs` i 150,108–150,324 ms po przejściu w `ConsumerOnly`. Sonda odebrała degradację z czasem ostatniej listy w obu próbach (limit 200 ms). | integration | | zaliczone w F3 |
| REQ-15 | `StartsDegradedUntilFirstAcceptedList`, `FirstTimestampMayBeZeroAndUsesNoneAsPreviousLevel`, `UsesLocalReceiveTimeAndEntersDegradationOnlyOnce`, `ProcessingAtDeadlineBeforeTimeoutKeepsCollision`, `TimeoutAtDeadlineBeforeProcessingResetsHysteresis`, `TimeoutDoesNotResetTimestampOrdering` | unit | 6 | zaliczone w F2 |
| REQ-15 | F3-06, `startup` i `recovery`: przed pierwszą przyjętą listą sonda odebrała tylko `kUnavailable/0`. Pierwsza przyjęta lista dała poziom ze wzorca w tym samym cyklu, do powrotu z `Update()` najwyżej 1,089 ms po starcie oraz 1,321 i 0,847 ms w próbie wyjścia z degradacji (limit 20 ms). Audyt F2 §2 potwierdza ustawienie wartości początkowej przed ofertą. | integration | | zaliczone w F3 |
| REQ-16 | Audyt F2 §3 potwierdza sprawdzanie `HasValue()`. `f2-10b_repo_ci.log` wykazał 0 nieudanych jednostek clang-tidy przy 21 analizowanych, w tym 12 z CAPI. Konfiguracja i ograniczenia kontroli są w [raporcie analizy](../reports/static-analysis.md#2-konfiguracja). Próba błędu dała Error w wierszu 2 i kod 1 w `20261216T111540Z-Running/ara_loader.log`. | review, integration | | zaliczone w F2 |
| REQ-17 | `HoldsValue`, `HoldsError`, `MovesAndExtractsMoveOnlyValue`, `MovesAndExtractsMoveOnlyError`, `AbortsOnUncheckedValueRead`, `AbortsOnUncheckedErrorRead`, `AbortsOnValueReadFromError`, `AbortsOnErrorReadFromValue`, `MustCheckAgainAfterMove`. Uzupełniają weryfikację zachowania `Expected` zgodnie z D-026. | unit | 9 | zaliczone w F2 |
| REQ-17 | Zwracanie kodu i wiersza w `Expected` przy błędzie odczytu lub formatu. Przypadki błędów w [testach czytnika scenariuszy](#testy-czytnika-scenariuszy). | unit | 17 | zaliczone w F2 |
| REQ-17 | Cel `lint` w przebiegu `ci` uruchomił `no-exceptions`. `f2-10b_repo_ci.log` podaje 49 plików, OK. Przegląd uzupełniający w audycie F2 §3 i zakres reguły w [raporcie analizy](../reports/static-analysis.md#2-konfiguracja). | review | | zaliczone w F2 |
| REQ-18 | Audyt F2 §3 potwierdza brak nagłówków `ara/` w `fcw_core`. `f2-10b_repo_ci.log` potwierdza `FCW_WITH_CAPI=OFF`, 65 zaliczonych testów i pominięty test locale. | review | | zaliczone w F2 |
| REQ-19 | F3-06, różnice kolejnych `timestamp_ns` w oknie 60 s, trzy przebiegi: 1201/1201, 1201/1201 i 1200/1200 okresów w 40–60 ms (100%, próg 99%). Skrajne wartości: 47,976 i 52,015 ms. | analysis | | zaliczone w F3 |
| REQ-20 | F3-06, listy po 32 obiekty, od `timestamp_ns` do powrotu z pierwszego `Update()`, trzy przebiegi: 1201/1201, 1201/1201 i 1200/1200 cykli w 20 ms (100%, próg 99%). Maksima 1,683, 2,644 i 1,910 ms, niepewność pojedynczego cyklu najwyżej 0,568 ms. | analysis, integration | | zaliczone w F3 |
| REQ-21 | F3-06, powiadomienia odebrane przez sondę przy stałym poziomie. Najmniej w dowolnym oknie 10 s: 199 w każdym z trzech przebiegów normalnych i 199 w każdym z trzech w degradacji (próg 190). `sequence --updates` potwierdza publikację po każdej liście, także odrzuconej. | integration | | zaliczone w F3 |
| REQ-22 | F3-06: niezależny Proxy odebrał 12/12 list z czterech scenariuszy, z polami zgodnymi z plikami. `f2-16/20261216T111358Z-kill/build.log` pokazuje cele generowania obu aplikacji, a `git ls-files -- ':(glob)**/gen/**'` nie zwraca wersjonowanych artefaktów. | integration, review | | zaliczone w F3 |
| REQ-23 | 3/3 ocen dla każdej kolejności startu w `f2-16/20261216T110734Z-provider-first/summary.txt` i `f2-16/20261216T111443Z-consumer-first/summary.txt`. Ocena dotyczy odebranych ramek. `ara_loader.log` w drugim katalogu pokazuje `StartFindService` i `Subscribe`. Zatrzymanie Consumera oczekującego bez Providera po D-038 dało kod 0 w 109 ms (`20261216T102434Z-ConsumerOnly/stop.txt`). Odczyt stanu w oczekiwaniu u niezależnego odbiorcy pozostaje w REQ-15 i REQ-24. | integration | | zaliczone w F2 |
| REQ-24 | F3-06: pierwsza notyfikacja i `Get()` dały `kUnavailable/0` w `startup` i trzech przebiegach w degradacji. Poziomy odebrane przez sondę są zgodne ze wzorcem w każdej próbie `sequence`. Audyt F2 §2 potwierdza pierwsze `Update(kUnavailable)` przed `OfferService`. Odbiorca dołączający przy innym poziomie niż początkowy pozostaje otwarty. | integration | | częściowo, F3-06 PASS bez późnego odbiorcy |
| REQ-25 | F3-06: jedna eskalacja, jeden timeout i zero wpisów Info, Error lub Fatal od ramki 2 do końca odtwarzania (80 ramek). Częstość Warn liczona od decyzji o wpisie, czyli `przyjeto_ns` z tego samego cyklu (D-044): przy błędzie w każdej ramce najmniejszy odstęp 1000,054 ms, przy błędzie co trzecią ramkę 1048,803 ms. Sam znacznik czasu w logu nie rozstrzyga progu przy błędzie w każdej ramce (dolne granice 999,818 i 999,866 ms). [F3-08](#wyniki-f3-08): 190 przyjętych list z 380 obiektami poza zasięgiem i zero Warn o obiektach, kontrolny obiekt NaN w tym samym przebiegu dał Warn. Przegląd F3-08: nieudane `Initialize()` i `Deinitialize()` dają `EXIT_FAILURE` bez wpisu (D-031), w `apps/` i `libs/` nie ma `std::cout`, `std::cerr` ani `printf`. Z F2: `20261216T111540Z-Running/ara_loader.log` ma Error z wierszem 2. | integration, review | | zaliczone w F3 |
| REQ-26 | Na konfiguracji z F2-16 obie aplikacje zgłosiły `kRunning`, a po SIGTERM zakończyły się kodem 0 w 83 ms (Provider) i 223 ms (Consumer), bez SIGKILL (`ara_loader.log` i `stop.txt` w `f2-16/20261216T111443Z-consumer-first/`). Próby po D-038 w `f2-18/20261216T102252Z-term/summary.txt`: 40/40, maks. 267 ms dla Consumera. | integration | | zaliczone w F2 |
| REQ-27 | [Testy czytnika scenariuszy](#testy-czytnika-scenariuszy) | unit | 24 | zaliczone w F2 |
| REQ-27 | F3-06: `ccrs.csv` dał 80/80 list w kolejności z pliku, zero następnych do końca obserwacji, jedno Info i zachowaną ofertę ObjectList. Sonda odebrała `kUnavailable` z czasem ostatniej listy. Błędny plik w F2 dał Error w wierszu 2 i kod 1 (`20261216T111540Z-Running/ara_loader.log`). Niezależna próba odrzuconego i nieistniejącego pliku pozostaje otwarta. | integration | | częściowo, F3-06 PASS dla odtwarzania i EOF |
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
[tests/integration/README.md](../tests/integration/README.md).

- Odrzucony i nieistniejący plik u Providera z kontrolą zera list przez
  sondę (REQ-13, REQ-27) oraz późny odbiorca z `Get()` (REQ-24), po
  rozszerzeniu skryptu uruchamiającego (F3-07).
- Powtórzyć pomiary i wspólne zamykanie pod obciążeniem, w tym sprawdzić
  obejście D-038.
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

## Wyniki F3-06

Wszystkie przebiegi użyły tego samego buildu (`analysis/build.sha256`,
wersja w `analysis/revision.txt`). Polecenia uruchomienia są w
`analysis/PRÓBA.log`, a wyniki z poleceniami oceny w `analysis/results.txt`.
Ocenę odtwarza, uruchomione z katalogu repo,
`python3 -B ../fcw_logs/f3/f3-06/analysis/measure.py PRÓBA ../fcw_logs/f3/f3-06/KATALOG`.

| Próba | Katalog | Wymagania | Wynik |
|---|---|---|---|
| `invalid_objects` | `20261216T133256Z-Running` | REQ-13, REQ-22 | PASS, 1/1 lista |
| `empty_list` | `20261216T133309Z-Running` | REQ-13, REQ-22 | PASS, 3/3 listy |
| `multi_object` | `20261216T133322Z-Running` | REQ-13, REQ-22 | PASS, 4/4 listy |
| `object_limit` | `20261216T133335Z-Running` | REQ-13, REQ-22 | PASS, 4/4 listy |
| `ccrs` | `20261216T133538Z-Running` | REQ-14, REQ-24, REQ-27 | PASS, 80/80 list, degradacja po 150,227–150,431 ms |
| `loss` | `20261216T133555Z-Running` | REQ-14 | PASS, degradacja po 150,108–150,324 ms, 84 zgodne listy przed zatrzymaniem |
| `startup` | `20261216T133612Z-ConsumerOnly` | REQ-15, REQ-24 | PASS, najwyżej 1,089 ms |
| `recovery` | `20261216T133625Z-Running` | REQ-15, REQ-24 | PASS, najwyżej 1,321 ms |
| `hysteresis` | `20261216T133638Z-Running` | REQ-24 | PASS, 10/10 list |
| `repeated_invalid` | `20261216T134411Z-Running` | REQ-25 | PASS, odstęp od decyzji najmniej 1000,054 ms (D-044); ze znacznika logu INCONCLUSIVE |
| `every_third_invalid` | `20261216T134821Z-Running` | REQ-25 | PASS, odstęp od decyzji najmniej 1048,803 ms |
| `normal1` | `20261216T133805Z-Running` | REQ-19, REQ-20, REQ-21 | PASS, 49,730–50,227 ms; maks. 1,683 ms; 199 |
| `normal2` | `20261216T133916Z-Running` | REQ-19, REQ-20, REQ-21 | PASS, 47,976–52,015 ms; maks. 2,644 ms; 199 |
| `normal3` | `20261216T134113Z-Running` | REQ-19, REQ-20, REQ-21 | PASS, 49,723–50,276 ms; maks. 1,910 ms; 199 |
| `degraded1` | `20261216T134503Z-ConsumerOnly` | REQ-21, REQ-24 | PASS, 199 |
| `degraded2` | `20261216T134556Z-ConsumerOnly` | REQ-21, REQ-24 | PASS, 199 |
| `degraded3` | `20261216T134654Z-ConsumerOnly` | REQ-21, REQ-24 | PASS, 199 |
| `disk` (informacyjnie, log na dysku) | `20261216T134310Z-Running-disk` | REQ-19, REQ-20, REQ-21 | PASS, 49,194–50,749 ms; maks. 1,883 ms; 199 |

- Automatyczna ocena po `loss` i `degraded1–3` kończy się kodem 1, bo
  `sequence` oczekuje pełnego scenariusza. Te próby celowo go nie odtwarzają.
- `20261216T133653Z-Running` nie jest dowodem dla REQ-25: w pliku próby
  brakowało metadanej `source` i Provider odrzucił go w wierszu 4.
  Poprawiony plik ma osobny przebieg `repeated_invalid`.

## Wyniki F3-08

Ścieżki są względne wobec `~/OpenBot/Shared/fcw_logs/f3/f3-08/`. Build
aplikacji i sondy był ten sam co w F3-06 (`analysis/build_check.txt`).
Wyniki są w `analysis/results.txt`, a polecenie przebiegu
w `analysis/out_of_range.log`. Ocenę odtwarzają, z katalogu repo:

- `python3 -B ../fcw_logs/f3/f3-08/analysis/warn_rate.py LOG...` (częstość),
- `python3 -B ../fcw_logs/f3/f3-08/analysis/out_of_range.py KATALOG` (zasięg).

| Część REQ-25 | Dowód | Wynik |
|---|---|---|
| Częstość Warn, błąd w każdej ramce | `../f3-06/20261216T134411Z-Running` | PASS, odstępy 1049,229, 1000,080 i 1000,054 ms |
| Częstość Warn, błąd co trzecią ramkę | `../f3-06/20261216T134821Z-Running` | PASS, odstępy 1048,803, 1050,185 i 1050,276 ms |
| Brak Warn dla obiektu poza zasięgiem | `20261216T135834Z-Running` | PASS, 0 wpisów w ramkach 0–189 |
| Nieudane `Initialize()` i `Deinitialize()` | `apps/radar_provider/main.cc:87-97`, `apps/fcw_consumer/main.cc:45-54` | PASS (przegląd) |

- `ProcessList` w `apps/fcw_consumer/consumer_app.cc:124-142` zapisuje ten
  sam `now_ns` jako `accepted_at_ns_` (pole `przyjeto_ns`) i przekazuje go
  do limitera. Dotyczy to tylko przyjętej listy. Przy odrzuconej
  `przyjeto_ns` pozostaje z poprzedniej przyjętej, więc tą metodą nie da
  się zmierzyć odstępów Warn o odrzuconych listach. Ten przypadek
  ogranicza ten sam kod, ale nie ma osobnego pomiaru na Machine1.
- W próbie zasięgu każda z 200 ramek ma obiekt poprawny (25 m) i dwa
  obiekty poza zasięgiem (200,01 m i 5000 m). Ramki 190–199 mają też
  obiekt z NaN. Dał on jeden Warn z liczbą 1, więc obiekty poza
  zasięgiem nie są wliczane. Pozostałe dwa Warn to wyjście z degradacji
  na starcie i wejście w nią po końcu pliku.
- Nie wymuszono błędu `Initialize()` ani `Deinitialize()` w działającym
  procesie. Dowodem jest przegląd kodu, zgodnie z REQ-25.
