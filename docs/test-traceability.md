# Macierz weryfikacji wymagań FCW

Kontrakt 1.0, zadanie F2-07. Rodzaje weryfikacji pochodzą z sekcji 8
[architektury](architecture.md). Test może pokrywać kilka wymagań. Liczba
w wierszu dotyczy nazwanych testów GoogleTest, także gdy jeden test używa
tabeli danych. Testy są zarejestrowane w CTest z etykietą `unit`.

Nazwy w tabeli pomijają nazwę zestawu GoogleTest. Zestawy to
`TtcTest`, `ObjectValidatorTest`, `WarningLogicTest`, `ExpectedTest`
i `ExpectedDeathTest`.

| Wymaganie | Weryfikacja | Rodzaj | Liczba testów | Stan |
|---|---|---|---:|---|
| REQ-01 | `ComputesDistanceDividedByClosingSpeed`, `ComputesTtcJustBeyondMinimumClosingSpeed` | unit | 2 | zaliczone |
| REQ-02 | `OmitsTtcAtAndAboveMinimumClosingSpeedBoundary`, `ComputesTtcJustBeyondMinimumClosingSpeed` | unit | 2 | zaliczone |
| REQ-03 | `ZeroDistanceWhenClosingOrStationaryGivesZeroTtc`, `ZeroDistanceWhenSeparatingHasNoTtc` | unit | 2 | zaliczone |
| REQ-04 | Przegląd `WarningLevel` w [types.h](../libs/fcw_core/include/fcw_core/types.h) i `WarningLevelType` w [fcw_types.arxml](../model/fcw_types.arxml). Kody 0–3 dodatkowo sprawdza `WarningLevelValuesMatchContract`. | review, unit | 1 | zaliczone |
| REQ-05 | `EscalatesImmediatelyAtInclusiveThresholds`, `EscalatesFromPreliminaryAtCollisionThreshold` | unit | 2 | zaliczone |
| REQ-06 | `EscalatesFromPreliminaryAtCollisionThreshold`, `DeescalatesAtShiftedThresholdsWithoutRaisingLevel`, `ClearsCollisionImmediatelyWithoutThreat`, `ProcessingAtDeadlineBeforeTimeoutKeepsCollision`, `TimeoutAtDeadlineBeforeProcessingResetsHysteresis` | unit | 5 | zaliczone |
| REQ-07 | `FirstTimestampMayBeZeroAndUsesNoneAsPreviousLevel`, `TimeoutAtDeadlineBeforeProcessingResetsHysteresis` | unit | 2 | zaliczone |
| REQ-08 | `SelectsMinimumTtcRatherThanMinimumDistance`, `BreaksEqualTtcTieByDistanceBeforeId`, `BreaksEqualTtcAndDistanceTieByIdIncludingZero`, `IgnoresOutOfRangeObjectWithSmallerTtc`, `ExcludesInvalidObjectsAndCountsEachOnlyOnce`, `ClearsCollisionImmediatelyWithoutThreat` | unit | 6 | zaliczone |
| REQ-09 | `ClearsCollisionImmediatelyWithoutThreat`, `AcceptsOutOfRangeListsAndRefreshesTimeout`, `AcceptsMixedInvalidAndOutOfRangeList` | unit | 3 | zaliczone |
| REQ-10 | `RejectsNonFiniteAndNegativeDistances`, `ClassifiesDistancesAtAndAroundRangeLimit`, `AcceptsBothSignsAtRelativeSpeedLimit`, `RejectsNonFiniteAndExcessiveRelativeSpeeds`, `ReportsFirstErrorBeforeClassifyingRange`, `IgnoresOutOfRangeObjectWithSmallerTtc`, `ExcludesInvalidObjectsAndCountsEachOnlyOnce` | unit | 7 | zaliczone |
| REQ-11 | `ClassifiesQualityAtAndAroundLimits`, `ReportsFirstErrorBeforeClassifyingRange`, `ExcludesInvalidObjectsAndCountsEachOnlyOnce` | unit | 3 | zaliczone |
| REQ-12 | `FirstTimestampMayBeZeroAndUsesNoneAsPreviousLevel`, `AcceptsExactlyThirtyTwoObjectsIncludingOutOfRange`, `RejectionsPreserveLevelTimestampAndTimeoutDeadline`, `ReportsFirstListErrorInDocumentedOrder`, `AcceptsOutOfRangeListsAndRefreshesTimeout`, `AcceptsMixedInvalidAndOutOfRangeList`, `StartsDegradedUntilFirstAcceptedList`, `TimeoutDoesNotResetTimestampOrdering` | unit | 8 | zaliczone |
| REQ-12 | Degradacja przy ciągu niepoprawnych list | integration | | planowane |
| REQ-13 | Zgodność opublikowanej listy z plikiem i odrzucanie wadliwych plików | integration | | planowane |
| REQ-14 | `UsesLocalReceiveTimeAndEntersDegradationOnlyOnce`, `RejectionsPreserveLevelTimestampAndTimeoutDeadline`, `AcceptsOutOfRangeListsAndRefreshesTimeout`, `ProcessingAtDeadlineBeforeTimeoutKeepsCollision`, `TimeoutAtDeadlineBeforeProcessingResetsHysteresis` | unit | 5 | zaliczone |
| REQ-14 | Czas do `kUnavailable` po ustaniu publikacji | integration | | planowane |
| REQ-15 | `StartsDegradedUntilFirstAcceptedList`, `FirstTimestampMayBeZeroAndUsesNoneAsPreviousLevel`, `UsesLocalReceiveTimeAndEntersDegradationOnlyOnce`, `ProcessingAtDeadlineBeforeTimeoutKeepsCollision`, `TimeoutAtDeadlineBeforeProcessingResetsHysteresis`, `TimeoutDoesNotResetTimestampOrdering` | unit | 6 | zaliczone |
| REQ-15 | Start bez Providera i powrót po pierwszej poprawnej liście | integration | | planowane |
| REQ-16 | Użycie i sprawdzanie `ara::core::Result`, obsługa błędu aplikacji | review, integration | | planowane |
| REQ-17 | `HoldsValue`, `HoldsError`, `MovesAndExtractsMoveOnlyValue`, `MovesAndExtractsMoveOnlyError`, `AbortsOnUncheckedValueRead`, `AbortsOnUncheckedErrorRead`, `AbortsOnValueReadFromError`, `AbortsOnErrorReadFromValue`, `MustCheckAgainAfterMove`. Uzupełniają weryfikację zachowania `Expected` zgodnie z D-026. | unit | 9 | zaliczone |
| REQ-17 | Kontrola użycia wyjątków w kodzie projektu przez `lint` | review | | planowane dla całego projektu |
| REQ-18 | Niezależność `fcw_core` od `ara::` z buildem bez CAPI | review | | planowane |
| REQ-19 | Pomiar okresu publikacji ObjectList | analysis | | planowane |
| REQ-20 | Pomiar opóźnienia ObjectList → DriverWarning | analysis, integration | | planowane |
| REQ-21 | Publikacja DriverWarning w każdym cyklu | integration | | planowane |
| REQ-22 | Zgodność usługi ObjectList z kontraktem | integration, review | | planowane |
| REQ-23 | Wyszukanie i subskrypcja ObjectList | integration | | planowane |
| REQ-24 | Zgodność usługi DriverWarning z kontraktem | integration | | planowane |
| REQ-25 | Poziomy i ograniczanie częstotliwości logów | integration, review | | planowane |
| REQ-26 | Uruchomienie i zakończenie aplikacji | integration | | planowane |
| REQ-27 | Odtwarzanie, koniec scenariusza i odrzucenie wadliwego pliku | integration | | planowane |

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
