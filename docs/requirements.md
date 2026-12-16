# Wymagania systemu FCW

| Pole | Wartość |
|---|---|
| Status | **ZAMROŻONE 2026-12-16 (D-023), wersja 1.1 zatwierdzona przez ludzi (D-040).** Zmiany tylko przez Architekta za zgodą ludzi. |
| Wersja | 1.1 |
| Zatwierdzenia | DEC-01…DEC-17 (D-019, D-020), reguła o obiektach poza zasięgiem i odrzucaniu listy (D-022); punkty spoza DEC (B1–B12 z F1-08), oznaczone [POZA DEC – zatwierdzone przy zamrożeniu (D-023)], zatwierdzone przy zamrożeniu, tak samo poprawka REQ-13 (D-023); wersja 1.0.1, tylko opisy: wyjątek D-031 w REQ-25 i odsyłacz w REQ-16 (D-033); wersja 1.1: REQ-28, DEC-18, DEC-19 i stałe `kRestartTimeoutMs`, `kRestartDelayMs` (D-040) |
| Właściciel | Architekt |
| Data | 2026-12-16 |
| Zlecenie | F0-02, F0-08, F0-11, F1-02, F1-04a, F1-04b, F1-05, F1-06, F1-08, F1-10, F1-11, F2-14, F2-17 |
| Platforma | CAPI 1.0 (AUTOSAR Adaptive R20-11), jedna maszyna Machine1 |

## 1. Konwencje

- **„System musi…”** = wymaganie obowiązkowe (odpowiednik *shall*).
- Każde wymaganie ma: ID `REQ-xx`, tytuł, treść, uzasadnienie, sposób weryfikacji, źródło.
- Sposoby weryfikacji: **unit** (test jednostkowy `fcw_core`, bez CAPI), **integration** (test na Machine1 z CAPI, Provider + Consumer), **review** (przegląd kodu/konfiguracji, także automatyczny: grep, clang-tidy), **analysis** (obliczenie lub pomiar z logów).
- Każda liczba ma źródło albo odsyłacz do decyzji z sekcji 4 (`DEC-xx`). Liczby i reguły, których żadna decyzja DEC nie obejmuje, ludzie zatwierdzili przy zamrożeniu (D-023). Mają oznaczenie **[POZA DEC – zatwierdzone przy zamrożeniu (D-023)]** i obowiązują tak samo jak DEC. Do wersji 1.0 ten znacznik brzmiał [PROPOZYCJA – poza DEC]; historia zmian zostawia dawną nazwę. Wartości nazywamy stałymi (`kNazwa`), żeby kod i testy odwoływały się do tej samej nazwy, a nie do liczby.
- **[ZATWIERDZONE – ludzie, 2026-12-15, D-019]** albo **D-020**, w wersji 1.1 **[ZATWIERDZONE – ludzie, 2026-12-16, D-040]** = decyzję DEC zatwierdzili ludzie (`docs/decisions.md`). **D-022** = reguła spoza listy DEC, także zatwierdzona przez ludzi. Zatwierdzenie decyzji nie jest zamrożeniem wymagań ani kontraktów.
- **[NIEPEWNE]** = rzecz niesprawdzona w CAPI lub w źródle. **[BRAK DANYCH]** = źródło istnieje, ale treść nie była dostępna. **[ZALEŻY OD WERYFIKACJI CAPI]** = wymaga uruchomienia CAPI, odpowiedź po buildzie.
- Nazwy pól, typy i jednostki są takie jak w kontrakcie: ARXML i format scenariuszy w `model/`, opis w `docs/architecture.md`, sekcja 3.

### 1.1 Konwencja znaku prędkości względnej

Za ISO 15623:2013, 3.16: `rel_speed_mps = v_TV − v_SV` (prędkość obiektu minus prędkość pojazdu własnego).
**Wartość ujemna = zbliżanie się**, dodatnia = oddalanie. DEC-01 [ZATWIERDZONE – ludzie, 2026-12-15, D-019].

### 1.2 Stałe użyte w wymaganiach

| Stała | Wartość | Status |
|---|---|---|
| `kPreliminaryTtcS` | 4.0 s | [ZATWIERDZONE – ludzie, 2026-12-15, D-019], DEC-03 |
| `kCollisionTtcS` | 3.0 s | [ZATWIERDZONE – ludzie, 2026-12-15, D-019], DEC-03 |
| `kTtcHysteresisS` | 0.5 s | [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-04 |
| `kMinClosingSpeedMps` | 0.1 m/s | [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-05; ISO 15623 5.3.2 wymaga ≤ 4.2 m/s |
| `kMaxDistanceM` | 200 m | [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-07; większa odległość = obiekt poza zasięgiem (D-022, REQ-10) |
| `kMaxRelSpeedMps` | 50 m/s | [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-07; ISO 15623 5.3.2 wymaga ≥ 20 m/s |
| `kMinQualityPct` | 50 % | [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-08 |
| `kMaxObjects` | 32 | [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-09 |
| `kCyclePeriodMs` | 50 ms (20 Hz) | [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-10 |
| `kDataTimeoutMs` | 150 ms (3 × cykl) | [ZATWIERDZONE – ludzie, 2026-12-15, D-019], DEC-11 |
| `kMaxLatencyMs` | 20 ms | [ZATWIERDZONE – ludzie, 2026-12-15, D-019], DEC-12; transport zmierzony w F1-01, całość do pomiaru w F3 |
| `kShutdownTimeoutMs` | 1000 ms | [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-15 |
| `kLogRateLimitS` | 1 s | [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-16 |
| `kRestartTimeoutMs` | 2000 ms | [ZATWIERDZONE – ludzie, 2026-12-16, D-040], DEC-18; REQ-28; stała platformy, nie kodu aplikacji |
| `kRestartDelayMs` | 1000 ms | [ZATWIERDZONE – ludzie, 2026-12-16, D-040], DEC-19; REQ-28; stała platformy, nie kodu aplikacji |

## 2. Kontekst (skrót)

```mermaid
flowchart LR
    S[(Plik scenariusza)] --> P[radar_provider]
    P -- "ara::com: ObjectList (event)" --> C[fcw_consumer]
    C --> L[[libs/fcw_core<br/>bez ara::]]
    C -- "ara::com: DriverWarning" --> T[Odbiorca / test]
    EM[ara::exec: emd] -. start/stop .-> P
    EM -. start/stop .-> C
```

Szczegóły komponentów i sekwencji: `docs/architecture.md` (F1).

## 3. Wymagania

### 3.1 Liczenie TTC

#### REQ-01 – TTC przy zbliżaniu

- **Treść:** Dla obiektu z `distance_m > 0` i `rel_speed_mps < −kMinClosingSpeedMps` system musi wyznaczyć `ttc_s = distance_m / (−rel_speed_mps)`, z błędem względnym ≤ 1e-9 względem tego wzoru (arytmetyka `double`; tolerancja [POZA DEC – zatwierdzone przy zamrożeniu (D-023)]).
- **Uzasadnienie:** Definicja TTC przy stałej prędkości względnej; podstawa poziomów ostrzeżeń.
- **Weryfikacja:** unit – tabela przypadków, np. 40 m / −10 m/s → 4.0 s; 30 m / −20 m/s → 1.5 s.
- **Źródło:** ISO 15623:2013, 3.20 (`TTC = −x_c(t) / v_r(t)`); Euro NCAP AEB C2C Test Protocol v4.3, 2.1 (definicja TTC).

#### REQ-02 – Brak TTC przy oddalaniu i zerowej prędkości względnej

- **Treść:** Dla obiektu z `distance_m > 0` i `rel_speed_mps ≥ −kMinClosingSpeedMps` (oddalanie, zerowa lub pomijalnie mała prędkość zbliżania) system musi zwrócić wynik „brak TTC” (kolizja nieprzewidywana), a nie wartość liczbową, i nie może dzielić przez zero. Na potrzeby porównań z progami „brak TTC” jest traktowany jak TTC = +∞.
- **Uzasadnienie:** Wzór z REQ-01 daje dla `rel_speed_mps → 0` dzielenie przez zero, a dla wartości dodatnich ujemny TTC bez sensu fizycznego.
- **Weryfikacja:** unit – przypadki: `rel_speed_mps` = +5.0, 0.0, −0.05, −0.1 (granica: brak TTC), −0.1001 (TTC liczony).
- **Źródło:** ISO 15623:2013, 3.16 (znak prędkości względnej), 5.3.2 (`Vrel_min` ≤ 4.2 m/s, więc próg musi być ≤ 4.2 m/s); `kMinClosingSpeedMps` [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-05.

#### REQ-03 – TTC przy odległości zero

- **Treść:** Dla obiektu z `distance_m == 0` i `rel_speed_mps ≤ 0` system musi przyjąć `ttc_s = 0`. Dla `distance_m == 0` i `rel_speed_mps > 0` system musi zwrócić „brak TTC”.
- **Uzasadnienie:** Zerowa odległość oznacza kontakt; wzór z REQ-01 przy `rel_speed_mps == 0` dałby 0/0.
- **Weryfikacja:** unit – (0 m, −5 m/s) → 0 s; (0 m, 0 m/s) → 0 s; (0 m, +5 m/s) → brak TTC.
- **Źródło:** Analiza wzoru ISO 15623:2013, 3.20; reguła [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-06.

### 3.2 Poziomy ostrzeżeń, progi i histereza

#### REQ-04 – Zbiór poziomów ostrzeżenia

- **Treść:** System musi wyznaczać dokładnie jeden z poziomów: `kNone` (brak ostrzeżenia), `kPreliminary` (ostrzeżenie wstępne), `kCollision` (ostrzeżenie kolizyjne), `kUnavailable` (funkcja niedostępna, stan degradacji). Porządek ważności: `kNone < kPreliminary < kCollision`; `kUnavailable` jest poza tym porządkiem.
- **Uzasadnienie:** ISO 15623 rozróżnia ostrzeżenie wstępne i kolizyjne; `kUnavailable` informuje odbiorcę, że brak ostrzeżenia nie oznacza braku zagrożenia.
- **Weryfikacja:** review – typ wyliczeniowy w `fcw_core` i w kontrakcie `DriverWarning` ma te 4 wartości.
- **Źródło:** ISO 15623:2013, 3.1 (*collision warning*), 3.6 (*preliminary collision warning*); liczba poziomów i sposób kodowania `kUnavailable` [ZATWIERDZONE – ludzie, 2026-12-15, D-019], DEC-02.

#### REQ-05 – Progi wejścia na poziom (eskalacja)

- **Treść:** Niech `t` = TTC najgroźniejszego obiektu (REQ-08), +∞ gdy brak. Poziom „surowy” to: `kCollision` gdy `t ≤ kCollisionTtcS`; inaczej `kPreliminary` gdy `t ≤ kPreliminaryTtcS`; inaczej `kNone`. Jeżeli poziom surowy jest wyższy lub równy poprzedniemu, system musi przyjąć go w tym samym cyklu przetwarzania (bez opóźnienia, także z pominięciem poziomu, np. `kNone → kCollision`).
- **Uzasadnienie:** Ostrzeżenie o rosnącym zagrożeniu nie może czekać; histereza dotyczy tylko wygaszania.
- **Weryfikacja:** unit – sekwencje TTC: 5.0 → 4.0 daje `kPreliminary` (granica włącznie), 5.0 → 3.0 daje `kCollision`, 5.0 → 2.0 daje `kCollision` w pierwszym kroku.
- **Źródło:** Progi [ZATWIERDZONE – ludzie, 2026-12-15, D-019], DEC-03 (wyprowadzenie z modelu kierowcy Euro NCAP AEB C2C Test Protocol v4.3, Annex A.3.2 i A.4).

#### REQ-06 – Histereza przy wygaszaniu (deeskalacja)

- **Treść:** Jeżeli poziom surowy (REQ-05) jest niższy niż poprzedni, system musi wyznaczyć poziom z progów przesuniętych o `kTtcHysteresisS`: `kCollision` gdy `t ≤ kCollisionTtcS + kTtcHysteresisS`; inaczej `kPreliminary` gdy `t ≤ kPreliminaryTtcS + kTtcHysteresisS`; inaczej `kNone`. Wynikiem jest mniejszy z: poziomu poprzedniego i poziomu z progów przesuniętych.
- **Uzasadnienie:** Bez histerezy szum TTC wokół progu powoduje migotanie ostrzeżenia (fałszywe i uciążliwe alarmy, ISO 15623 5.1).
- **Weryfikacja:** unit – przy progach 4.0/3.0 i histerezie 0.5: z `kCollision` przy TTC 3.4 → zostaje `kCollision`; TTC 3.6 → `kPreliminary`; z `kPreliminary` przy TTC 4.5 → zostaje (granica włącznie), 4.51 → `kNone`; „brak TTC” → `kNone` od razu.
- **Źródło:** ISO 15623:2013, 5.1 (unikanie alarmów uciążliwych/fałszywych), 5.3.1.2 (histereza w przejściach stanów); `kTtcHysteresisS` [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-04.

#### REQ-07 – Stan początkowy logiki poziomów

- **Treść:** Po starcie i po wyjściu ze stanu degradacji (REQ-15) system musi przyjąć jako poziom poprzedni `kNone`, tak że pierwszy wynik zależy wyłącznie od progów REQ-05.
- **Uzasadnienie:** Jednoznaczne oczekiwane wyniki dla Testera i Data engineera.
- **Weryfikacja:** unit – nowy obiekt logiki, TTC 3.4 → `kPreliminary` (nie `kCollision`).
- **Źródło:** Analiza (deterministyczność testów).

### 3.3 Wybór najgroźniejszego obiektu

#### REQ-08 – Kryterium wyboru

- **Treść:** Spośród obiektów poprawnych (REQ-10, REQ-11) i będących w zasięgu (REQ-10) z jednej listy system musi wybrać obiekt o najmniejszym TTC. Przy równym TTC wygrywa mniejsze `distance_m`, a przy dalszym remisie mniejsze `id`. Jeżeli żaden z tych obiektów nie ma TTC albo nie ma ani jednego takiego obiektu, najgroźniejszego obiektu nie ma (`t` = +∞).
- **Uzasadnienie:** Poziom ostrzeżenia ma odpowiadać najpilniejszemu zagrożeniu; reguła remisów daje wynik deterministyczny.
- **Weryfikacja:** unit – lista {id 1: 50 m / −10 m/s (5.0 s), id 2: 20 m / −2 m/s (10.0 s), id 3: 30 m / −10 m/s (3.0 s)} → id 3; remis TTC → mniejsza odległość; remis pełny → mniejsze id; lista {id 1: 200.01 m / −50 m/s (poza zasięgiem), id 2: 100 m / −10 m/s (10.0 s)} → id 2, choć obiekt 1 miałby mniejszy TTC.
- **Źródło:** ISO 15623:2013, 3.19 (TV = najbliższy pojazd w torze jazdy); wybór „min TTC” zamiast „najbliższy” [ZATWIERDZONE – ludzie, 2026-12-15, D-019], DEC-13.

#### REQ-09 – Pusta lista i brak zagrożenia

- **Treść:** Przyjęta (REQ-12) lista bez obiektów albo lista, w której żaden obiekt poprawny i będący w zasięgu nie ma TTC, musi dać `t` = +∞, czyli poziom wg REQ-05/REQ-06 (w praktyce `kNone` po wygaszeniu). Dotyczy to też listy, w której wszystkie obiekty są poza zasięgiem (REQ-10): działa ona tak samo jak pusta lista. Taka lista nie jest stanem degradacji.
- **Uzasadnienie:** Brak obiektów przed pojazdem, także w zasięgu 200 m, to normalna sytuacja drogowa.
- **Weryfikacja:** unit – pusta lista → `kNone`; lista z samymi obiektami oddalającymi się → `kNone`; lista z samym obiektem 200.01 m / −50 m/s → `kNone`, także gdy poprzedni poziom to `kCollision`.
- **Źródło:** Analiza; obiekty poza zasięgiem [ZATWIERDZONE – ludzie, 2026-12-15, D-022].

### 3.4 Walidacja danych

#### REQ-10 – Walidacja pól obiektu

- **Treść:**
  - **Niepoprawny:** system musi uznać obiekt za niepoprawny i pominąć go przy wyborze (REQ-08), jeżeli: `distance_m` lub `rel_speed_mps` jest NaN albo ±∞; `distance_m < 0`; `|rel_speed_mps| > kMaxRelSpeedMps`.
  - **Poza zasięgiem:** obiekt ze skończoną `distance_m > kMaxDistanceM`, który poza tym jest poprawny (także według REQ-11), system musi uznać za będący poza zasięgiem i pominąć przy wyborze (REQ-08). To nie jest błąd i taki obiekt nie liczy się jako niepoprawny (REQ-12).
  - Błędy mają pierwszeństwo: obiekt dalej niż `kMaxDistanceM`, który ma złą prędkość albo jakość, jest niepoprawny.
  - Funkcja walidacji w `fcw_core` musi zwracać rodzaj błędu (np. `kInvalidDistance`, `kInvalidRelSpeed`), a dla obiektu poprawnego informację, czy jest w zasięgu, a nie tylko wartość logiczną.
- **Uzasadnienie:** Dane z czujnika mogą być uszkodzone; NaN w porównaniach daje fałsz i może ukryć zagrożenie. Daleki obiekt nie oznacza natomiast awarii czujnika, więc nie powinien prowadzić do `kUnavailable`.
- **Weryfikacja:** unit – po jednym przypadku dla NaN, +∞, −∞ w każdym polu, `distance_m` = −0.01 (niepoprawny), 200.0 (używany), 200.01 (poza zasięgiem, nie niepoprawny), `rel_speed_mps` = ±50.0 (poprawne), ±50.01 (niepoprawne); pierwszeństwo błędów przy `distance_m` = 200.01: prędkość NaN albo 50.01 → niepoprawny (`kInvalidRelSpeed`), jakość 49 → niepoprawny (`kLowQuality`).
- **Źródło:** ISO 15623:2013, 5.3.2 (`Vrel_max` ≥ 20 m/s, więc `kMaxRelSpeedMps` musi być ≥ 20 m/s); zasięg `dmax` w ISO 15623 5.7 [BRAK DANYCH – treść poza podglądem normy]; wartości [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-07; obiekt poza zasięgiem nie jest błędem [ZATWIERDZONE – ludzie, 2026-12-15, D-022].

#### REQ-11 – Jakość obiektu

- **Treść:** System musi uznać za niepoprawny i pominąć obiekt, którego jakość jest poniżej `kMinQualityPct` albo spoza zakresu 0–100 %.
- **Uzasadnienie:** Radar podaje pewność detekcji; obiekty niepewne powodują fałszywe alarmy.
- **Weryfikacja:** unit – jakość 49 → niepoprawny (`kLowQuality`), 50 → uwzględniony, 101 → niepoprawny (`kInvalidQuality`).
- **Źródło:** Wymaganie projektu (pole `quality_pct` w ObjectList); reprezentacja i próg [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-08.

#### REQ-12 – Walidacja całej listy

- **Treść:** System musi odrzucić całą listę (nie zmienia poziomu i nie zeruje licznika timeoutu z REQ-14), jeżeli: liczba obiektów > `kMaxObjects` (liczą się wszystkie obiekty na liście, także poza zasięgiem); `timestamp_ns` nie jest większy niż w ostatniej przyjętej liście; lista zawiera ≥ 1 obiekt i wszystkie są niepoprawne (REQ-10, REQ-11). Każdą inną listę system musi przyjąć. Obiekt poza zasięgiem (REQ-10) nie jest niepoprawny, dlatego:
  - lista, w której są tylko obiekty poza zasięgiem, jest przyjęta: daje wynik jak pusta lista (REQ-09) i zeruje licznik timeoutu;
  - lista mieszana, np. jeden obiekt poza zasięgiem i jeden z NaN, też jest przyjęta, bo nie wszystkie obiekty są niepoprawne. Jeżeli nie ma w niej obiektu w zasięgu, wynik jest jak dla pustej listy.
- **Uzasadnienie:** Dane przestarzałe lub w całości uszkodzone nie mogą udawać „braku zagrożenia” ani podtrzymywać ważności danych. Lista z dalekim, poprawnym obiektem jest dowodem, że czujnik działa.
- **Weryfikacja:** unit – lista 33 obiektów; powtórzony i cofnięty `timestamp_ns`; lista 2 obiektów z NaN, lista 2 obiektów z jakością 49 oraz lista {NaN, jakość 49} → odrzucone, poziom i licznik bez zmian; sam obiekt 200.01 m → przyjęta, poziom jak dla pustej listy, licznik timeoutu wyzerowany (takie listy co `kCyclePeriodMs` dłużej niż `kDataTimeoutMs` nie dają `kUnavailable`); lista mieszana {200.01 m, NaN} → przyjęta, poziom jak dla pustej listy; 33 obiekty, wszystkie 200.01 m → odrzucona (`kTooManyObjects`). integration – scenariusz z samymi uszkodzonymi danymi dłużej niż `kDataTimeoutMs` kończy się `kUnavailable`.
- **Źródło:** Analiza; `kMaxObjects` [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-09; reguła „wszystkie obiekty niepoprawne = lista odrzucona” i przyjmowanie list z obiektami poza zasięgiem [ZATWIERDZONE – ludzie, 2026-12-15, D-022].

#### REQ-13 – Provider nie filtruje danych

- **Treść:** Provider musi publikować wartości obiektów dokładnie takie, jak w pliku scenariusza (także NaN, ±∞, wartości ujemne), a odrzucać tylko plik niezgodny z `model/scenario_format.md` (format w wersji 1; rodzaje błędów: `docs/architecture.md`, sekcja 2.2, tabela „Błędy pliku scenariusza”). Wartości obiektów zapisane zgodnie z formatem, także NaN, ±∞ i wartości ujemne, nie są powodem odrzucenia pliku.
- **Uzasadnienie:** Walidacja należy do Consumera (REQ-10–REQ-12); tylko tak da się ją przetestować przez `ara::com`.
- **Weryfikacja:** integration – (1) plik scenariusza z NaN, +∞, −∞ i wartościami ujemnymi w `distance_m` i `rel_speed_mps`; testowy subskrybent ObjectList zapisuje odebrane wartości, a test porównuje je z wartościami z pliku: bitowo tam, gdzie zapis w pliku jednoznacznie określa bity `double` (wartości skończone, ±∞), a dla NaN bitowo tylko wtedy, gdy format pliku pozwala zapisać bity, inaczej odebrana wartość musi być NaN; żaden obiekt nie może zniknąć ani zmienić wartości; (2) plik niezgodny z `model/scenario_format.md` (dowolny błąd z tabeli „Błędy pliku scenariusza”, `docs/architecture.md`, sekcja 2.2) → Provider go odrzuca i nie publikuje żadnej listy (wpis Error i kod wyjścia wg REQ-27). Odrzucanie takich wartości przez Consumera sprawdza REQ-10, nie to wymaganie.
- **Źródło:** Analiza (testowalność); test F0-06 (2026-12-15; dotyczy samej serializacji, nie odtwarzania pliku przez Providera): serializacja `ara::com` (SOME/IP, nsomeip) na Machine1 przenosi `double` bit w bit, 4/4 przebiegi, dla 11 wartości: `0.0`, `-0.0`, `1.5`, `-123.25`, `DBL_MAX`, `DBL_MIN`, subnormalna (`0x0000000000000001`), `+inf`, `-inf`, quiet NaN (`0x7ff8000000000000`) i NaN z payloadem `0x7ff8000000000abc` (porównanie bitów po `memcpy` do `uint64_t`; `.claude/skills/capi-integration/SKILL.md`, sekcja i). Zgodne z przeglądem kodu Integratora (`com/com/src/nsomeip/include/ara/com/internal/nsomeip/nsomeip_serialize_stream.h:1171-1188`, `:1303-1313`).

### 3.5 Timeout danych i stan degradacji

#### REQ-14 – Wykrycie timeoutu

- **Treść:** Jeżeli przez `kDataTimeoutMs` (zegar monotoniczny Consumera, `ara::core::SteadyClock`) nie przyjęto żadnej poprawnej listy (REQ-12), system musi przejść do stanu degradacji i opublikować `kUnavailable` najpóźniej po `kDataTimeoutMs + kCyclePeriodMs` od ostatniej przyjętej listy.
- **Uzasadnienie:** Brak danych nie może być raportowany jako „brak zagrożenia”.
- **Weryfikacja:** integration – zatrzymanie Providera (albo koniec scenariusza, REQ-27) i pomiar czasu do `kUnavailable` (≤ 200 ms). unit – logika timeoutu z wstrzykiwanym zegarem.
- **Uwaga do architektury:** upływ czasu musi być sprawdzany niezależnie od nadejścia danych (np. w pętli głównej), bo handler odbioru nie jest wywoływany, gdy Provider milczy. Odbiór jest przez `SetReceiveHandler` (DEC-12). Handler działa w wątku CAPI, a nie w `main` (F1-01), więc czas ostatniej przyjętej listy, poprzedni poziom i publikacja DriverWarning są współdzielone przez dwa wątki i wymagają synchronizacji. W szczególności `kUnavailable` z timeoutu nie może nadpisać poziomu z listy przyjętej w tej samej chwili. Rozwiązanie: `docs/architecture.md` (F1).
- **Źródło:** ISO 15623:2013, 5.3.1.1 (przy błędzie systemu stan bez ostrzeżeń); `ara::core::SteadyClock` w CAPI (`core/src/core-types/include/ara/core/steady_clock.h`); `kDataTimeoutMs` [ZATWIERDZONE – ludzie, 2026-12-15, D-019], DEC-11; `kCyclePeriodMs` [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-10.

#### REQ-15 – Stan po starcie i wyjście z degradacji

- **Treść:** Od startu Consumera do przyjęcia pierwszej poprawnej listy system musi publikować `kUnavailable`. Po przyjęciu poprawnej listy w stanie degradacji system musi wyjść z degradacji w tym samym cyklu i wyznaczyć poziom wg REQ-05–REQ-07.
- **Uzasadnienie:** Jednoznaczne zachowanie przy starcie i po przerwie w danych.
- **Weryfikacja:** integration – start Consumera bez Providera → `kUnavailable`; start Providera → poziom zgodny z danymi w ≤ `kMaxLatencyMs` od pierwszej listy. unit – przejście degradacja → normalna praca.
- **Źródło:** Analiza; liczba list potrzebnych do wyjścia (1) [ZATWIERDZONE – ludzie, 2026-12-15, D-019], DEC-11.

### 3.6 Obsługa błędów

#### REQ-16 – `ara::core::Result` w aplikacjach

- **Treść:** W `radar_provider` i `fcw_consumer` każda własna funkcja, która może się nie udać, musi zwracać `ara::core::Result<T>` z kodem błędu z domeny błędów FCW (np. `FcwErrorDomain`). Każdy `Result` zwrócony przez API `ara::` (m.in. `ara::core::Initialize`, `ExecutionClient::ReportExecutionState`, `Subscribe`, `Allocate`, `Create`) musi być sprawdzony (`HasValue()`) przed użyciem `Value()`, a błąd zalogowany (REQ-25) z określoną reakcją. Wyjątek od wpisu w logu dla `ara::core::Initialize()` i `ara::core::Deinitialize()`: REQ-25 (D-031); sprawdzenie `HasValue()` obowiązuje także dla nich.
- **Uzasadnienie:** Wymóg projektu (AGENTS.md); przykład `helloworld-cm` wywołuje `.Value()` bez sprawdzenia, czego nie powielamy.
- **Weryfikacja:** review – przegląd kodu i clang-tidy (`bugprone-unused-return-value` lub równoważna reguła, konfiguracja: Build & Quality); integration – test błędu (np. brak pliku scenariusza → wpis Error i kod wyjścia ≠ 0).
- **Źródło:** AGENTS.md (Zasady); CAPI: `core/src/core-types/include/ara/core/result.h` (`HasValue`, `FromError`), `exec/.../execution_client.h:173` (`Result<void> ReportExecutionState(...)`), `core/src/core/include/ara/core/initialization.h:67` (`Result<void> Initialize()`).

#### REQ-17 – Brak wyjątków w kodzie projektu

- **Treść:** Kod projektu (`apps/`, `libs/`) nie może zawierać `throw`, `try`, `catch` ani wywołań API, które zgłaszają wyjątek przy błędzie (np. `ValueOrThrow`).
- **Uzasadnienie:** Wymóg projektu; przewidywalny przepływ sterowania.
- **Weryfikacja:** review – automatyczne wyszukiwanie wzorców w celu `lint` (Build & Quality). Kod CAPI kompiluje się bez wyjątków (`isoft-cmake-common.cmake`), ale nagłówki `ara::core` zawierają `throw`, dlatego `-fno-exceptions` jest wymuszone tylko dla `fcw_core` (ustalenie Build & Quality); w aplikacjach wymaganie dotyczy kodu, nie flag kompilatora.
- **Źródło:** AGENTS.md (Zasady: „Bez wyjątków”).

#### REQ-18 – Niezależność `fcw_core` od `ara::`

- **Treść:** `libs/fcw_core` nie może dołączać nagłówków `ara/` ani linkować bibliotek CAPI. Błędy zwraca własnym typem (kod błędu + wartość). Consumer mapuje te kody 1:1 na kody domeny błędów FCW (REQ-16).
- **Uzasadnienie:** Logikę FCW da się wtedy budować i testować bez CAPI (szybkie testy jednostkowe, przenośność).
- **Weryfikacja:** review – brak `#include <ara/` w `libs/fcw_core`; build „bez CAPI” (komenda z AGENTS.md) przechodzi wraz z testami jednostkowymi.
- **Źródło:** AGENTS.md (Projekt, Zasady); typ błędu `fcw_core` [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-14.

### 3.7 Cykl i opóźnienie

#### REQ-19 – Okres publikacji ObjectList

- **Treść:** Provider musi publikować ObjectList z okresem `kCyclePeriodMs`; odchyłka pojedynczego okresu na Machine1 ≤ 10 ms w ≥ 99 % cykli w teście 60 s.
- **Uzasadnienie:** Stały rytm danych jest podstawą timeoutu (REQ-14) i odtwarzalności scenariuszy.
- **Weryfikacja:** analysis – różnice `timestamp_ns` kolejnych list z logu testu integracyjnego.
- **Źródło:** `kCyclePeriodMs` [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-10; tolerancja 10 ms, odsetek 99 % i czas testu 60 s [POZA DEC – zatwierdzone przy zamrożeniu (D-023)].

#### REQ-20 – Opóźnienie przetwarzania

- **Treść:** Consumer musi opublikować DriverWarning wyznaczony z danej ObjectList najpóźniej `kMaxLatencyMs` po wysłaniu tej listy przez Providera (`timestamp_ns`), w ≥ 99 % cykli w teście 60 s na Machine1.
- **Uzasadnienie:** Opóźnienie zjada czas reakcji kierowcy; przy 20 ms i zbliżaniu 22 m/s (80 km/h) to ok. 0.44 m drogi.
- **Weryfikacja:** analysis/integration – różnica czasu wysłania DriverWarning i `source_timestamp_ns` (DEC-12) albo znaczników z logów obu aplikacji (ten sam zegar monotoniczny na Machine1). Koniec pomiaru = powrót z `Update()`/`Send()` ostrzeżenia w Consumerze. Liczy się tylko pierwsza publikacja dla danej listy: wartość początkowa fieldu i powtórzenia w degradacji niosą stary znacznik czasu i zawyżyłyby wynik. Pomiar wykonujemy w F3 na prawdziwej ObjectList (do `kMaxObjects` obiektów); F1-01 go nie zastępuje.
- **Źródło:** `kMaxLatencyMs` [ZATWIERDZONE – ludzie, 2026-12-15, D-019], DEC-12; odsetek 99 % i czas testu 60 s [POZA DEC – zatwierdzone przy zamrożeniu (D-023)]. Pomiar F1-01 (2026-12-15, Integrator CAPI; `.claude/skills/capi-integration/SKILL.md`, sekcja j) obejmuje jedno przesłanie Provider → Consumer: z odbiorem przez handler p99 ok. 1,2 ms, max 9,5 ms, 0 z 6000 próbek powyżej 20 ms; przy odpytywaniu co 20 ms w limicie 20 ms mieści się tylko ok. 95 % próbek, więc ten sposób nie spełnia wymagania przy limicie 20 ms. Budżet i ograniczenia pomiaru: sekcja 4, „Budżet opóźnienia”.

#### REQ-21 – Publikacja DriverWarning w każdym cyklu

- **Treść:** Consumer musi publikować DriverWarning po przetworzeniu każdej ObjectList, a w stanie degradacji co `kCyclePeriodMs` (także gdy poziom się nie zmienił).
- **Uzasadnienie:** Odbiorca może wykryć awarię Consumera po braku publikacji; nowy subskrybent szybko dostaje aktualny stan.
- **Weryfikacja:** integration – testowy subskrybent liczy publikacje: w 10 s pracy normalnej ≥ 190 (przy 20 Hz), w 10 s degradacji ≥ 190.
- **Źródło:** Analiza; wybór fielda [ZATWIERDZONE – ludzie, 2026-12-15, D-019], DEC-12. Dla fielda: `Update()` z niezmienioną wartością wysyła notyfikację, 60 z 60 w teście F1-01 (`SKILL.md`, sekcja j). Zależy to od opcji `ARA_ENABLE_COM_EVENT_SEND_TRIGGER`, która w naszym buildzie CAPI jest wyłączona (`build/.build/apall/.build/CMakeCache.txt:51`: `OFF`); kod pomijający takie same wartości jest tylko pod `HAS_COM_EVENT_SEND_TRIGGER` (`skeleton/field.h:682-734`). Po włączeniu tej opcji trzeba to sprawdzić ponownie.

### 3.8 Platforma: `ara::com`, `ara::exec`, `ara::log`

#### REQ-22 – Usługa ObjectList (`ara::com`)

- **Treść:** Provider musi oferować usługę ObjectList przez `ara::com` (Skeleton, `OfferService()`) z eventem zawierającym listę obiektów (`id`, `distance_m`, `rel_speed_mps`, `quality_pct`) i `timestamp_ns`. Interfejs jest zdefiniowany w ARXML w `model/`, a kod Proxy/Skeleton generuje `ara-gen`.
- **Uzasadnienie:** Wymóg projektu; ten sam wzorzec co `samples/helloworld-cm` (event `testEvent`, `OfferService`).
- **Weryfikacja:** integration – testowy Proxy odbiera eventy; review – kod wygenerowany nie jest edytowany ręcznie.
- **Źródło:** CAPI `docs/software_architecture.rst` (ara::com, *Communication flow* 1–4); `samples/helloworld-cm/server/src/main.cpp`; nazwy i typy pól – kontrakt F1.

#### REQ-23 – Wykrywanie usługi i subskrypcja w Consumerze

- **Treść:** Consumer musi wyszukiwać ObjectList asynchronicznie (`StartFindService`), subskrybować event (`Subscribe`) i działać poprawnie niezależnie od kolejności startu aplikacji. W czasie oczekiwania na usługę musi publikować `kUnavailable` (REQ-15) i reagować na SIGTERM (REQ-26), czyli nie może blokować się bezterminowo (np. na `future.get()` jak w `helloworld-cm`).
- **Uzasadnienie:** Kolejność startu przez `ara::exec` nie musi być gwarantowana; zawieszony proces nie da się poprawnie zatrzymać.
- **Weryfikacja:** integration – dwa przebiegi: Consumer przed Providerem i odwrotnie; w obu poziom zgodny ze scenariuszem; SIGTERM w czasie oczekiwania → zakończenie w ≤ `kShutdownTimeoutMs`.
- **Źródło:** CAPI `docs/software_architecture.rst` (`StartFindService`, `Subscribe`); `com/com/src/com/include/ara/com/internal/proxy/event.h` (`Subscribe`, `SetReceiveHandler`, `GetNewSamples`); `samples/helloworld-cm/client/src/main.cpp`.

#### REQ-24 – Usługa DriverWarning (`ara::com`)

- **Treść:** Consumer musi oferować usługę DriverWarning przez `ara::com` z poziomem ostrzeżenia (REQ-04), zdefiniowaną w ARXML w `model/`. DriverWarning jest fieldem (DEC-12). Przed `OfferService()` Consumer musi ustawić wartość początkową `kUnavailable` przez `Update()` (bez niej `OfferService()` zwraca `kFieldValueIsNotValid`), a nowy subskrybent i wywołanie `Get` muszą zwracać bieżący poziom.
- **Uwaga dla odbiorców DriverWarning** (testowy subskrybent Testera, ewentualny HMI; nie jest to wymaganie wobec Consumera): jeśli proxy subskrybuje kilka elementów usługi, fieldy subskrybuje **przed** eventami, a po `Subscribe` fielda wywołuje raz `Get()`. Powód: w F0-06, gdy ten sam proxy subskrybował najpierw event, a zaraz potem field, wartość bieżąca fieldu nie przyszła (2/2 przebiegi); field subskrybowany sam (4/4) albo przed eventem (2/2) ją dostawał. Przyczyna [NIEPEWNE]: logika initial events w nsomeip (`isoft/nsomeip/src/nsomeip/core/nsi_service.c:2502-2575`). Wartość `level` spoza 0–3 odbiorca traktuje jak `kUnavailable` [POZA DEC – zatwierdzone przy zamrożeniu (D-023)], bo `ara::com` nie sprawdza zakresu przy odbiorze (`docs/architecture.md`, sekcja 3.2).
- **Uzasadnienie:** Wymóg projektu; odbiorca ostrzeżeń (HMI, test) jest poza Consumerem.
- **Weryfikacja:** integration – testowy subskrybent (zgodnie z uwagą wyżej) odbiera poziomy zgodne z oczekiwanymi wynikami scenariusza; dla fielda dodatkowo: subskrybent startujący po Consumerze dostaje bieżący poziom bez czekania na zmianę, a `Get` zwraca bieżący poziom.
- **Źródło:** Wymaganie projektu; CAPI wspiera eventy i pola (`com/com/src/com/include/ara/com/internal/skeleton/event.h`, `.../skeleton/field.h`); wybór fielda [ZATWIERDZONE – ludzie, 2026-12-15, D-019], DEC-12. Field według Integratora CAPI: `ara-gen` generuje notifier/getter/setter, `OfferService` sprawdza wartość początkową (`.../skeleton/field.h:958-977`), wzorzec w drzewie CAPI: UCM `CurrentStatus` (`ucm/service_interface/package_management.arxml:57-63`). Field (notifier + getter, bez settera) sprawdzony w działaniu w teście F0-06 (4 przebiegi), wyniki osobno: `OfferService()` bez `Update()` zwraca `ComError:6` (`kFieldValueIsNotValid`, `com_error_domain.h:63`) – 4/4; każdy `Update` wykonany po `Subscribe` dociera do subskrybenta – 4/4; spóźniony subskrybent dostaje bieżącą wartość – 4/4; `Get` zwraca bieżącą wartość bez `RegisterGetHandler` po stronie skeletonu (`skeleton/field.h:1030`) – 4/4. Przebieg 2 jest w logu zapisany jako FAIL według kryterium skryptu „poziomy 1..4”: subskrypcja zaczęła się po `Update` 2, więc doszły tylko poziomy 3 i 4 (oba wysłane po `Subscribe`), a wartość początkowa nie przyszła (event subskrybowany przed fieldem, zob. uwaga wyżej). Czas do pierwszej wartości fieldu 21–23 ms to czas zmierzony przez konsumenta, który odpytuje co 20 ms (`apps/f0_smoke/probe_consumer/src/main.cc`, `kPollPeriod`), a nie czas transportu: w logach przebiegów 2 i 4 od `Update` do `OnNotification` w kliencie mija 0–1 ms (rozdzielczość logu 1 ms), resztę daje odpytywanie. Właściwy pomiar przesłania to F1-01 (REQ-20). Szczegóły: `.claude/skills/capi-integration/SKILL.md`, sekcje g i i.

#### REQ-25 – Logowanie (`ara::log`)

- **Treść:** Obie aplikacje muszą logować wyłącznie przez `ara::log` (logger z `CreateLogger(ctx_id, opis, poziom)`, osobny 4-znakowy identyfikator kontekstu na aplikację), bez `std::cout`/`printf`. Minimalny zestaw wpisów:
  - Info: start i stop aplikacji, zgłoszenie `kRunning`, znalezienie usługi, każda **zmiana** poziomu ostrzeżenia (stary i nowy poziom, TTC, `id` obiektu);
  - Warn: wejście w degradację i wyjście z niej, niepoprawny obiekt lub odrzucona lista (rodzaj błędu), najwyżej 1 wpis na rodzaj błędu na `kLogRateLimitS`. Obiekt poza zasięgiem (REQ-10) nie jest błędem i nie daje wpisu Warn;
  - Error: każdy błąd z `ara::core::Result`, który zmienia przebieg programu. **Wyjątek (D-031):** nieudane `ara::core::Initialize()` albo `ara::core::Deinitialize()` kończy aplikację kodem `EXIT_FAILURE` bez wpisu w logu i bez wpisu zastępczego (np. `std::cerr`). Po nieudanym `Initialize()` aplikacja nie tworzy loggera i nie woła `Deinitialize()`.
  W pracy normalnej bez zmian poziomu aplikacja nie może logować na poziomie Info lub wyższym w każdym cyklu.
- **Uzasadnienie:** Logi są głównym dowodem w testach integracyjnych i audycie; ograniczenie częstości chroni przed zalaniem logu. Wyjątek D-031: poza okresem między `Initialize()` i `Deinitialize()` `ara::log` nie ma gwarancji działania, a jedynym pewnym sygnałem błędu jest `Result`; przyczynę widać po kodzie wyjścia w logu `emd`.
- **Weryfikacja:** integration – wpisy po scenariuszu z jedną eskalacją i jednym timeoutem; review – brak `std::cout`/`printf` w `apps/`; review – ścieżka błędu `Initialize()` i `Deinitialize()` w `main.cc` zwraca `EXIT_FAILURE` bez wywołań `ara::log` i `std::cerr`.
- **Źródło:** CAPI `log/src/log_lib/include/ara/log/logger_api.h:88` (`CreateLogger(cid, des, level)`), `log/src/log_lib/include/ara/log/common.h:69` (`LogLevel`), `core/src/core/include/ara/core/initialization.h:48-67`, `147-165` (wyjątek); `kLogRateLimitS` [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-16; obiekt poza zasięgiem nie jest błędem: D-022; wyjątek dla `Initialize()` i `Deinitialize()`: D-031.

#### REQ-26 – Cykl życia procesu (`ara::exec`)

- **Treść:** Każda aplikacja musi: wywołać `ara::core::Initialize()` i przy błędzie zakończyć się kodem `EXIT_FAILURE`; po udanej inicjalizacji i `OfferService()` (Provider, oraz DriverWarning w Consumerze) zgłosić `ExecutionState::kRunning` przez `ara::exec::ExecutionClient`; po SIGTERM przestać oferować usługi, wywołać `ara::core::Deinitialize()` i zakończyć się kodem `EXIT_SUCCESS` w ≤ `kShutdownTimeoutMs`. Aplikacja nie zgłasza `kTerminating` (oznaczone w R20-11 jako *deprecated*) i musi obsłużyć SIGTERM własnym handlerem, bo zakończenie domyślną akcją sygnału `emd` traktuje jako nienormalne. Obie aplikacje są uruchamiane przez Execution Manager (`emd`) na podstawie manifestów w `config/`.
- **Uzasadnienie:** Wymóg projektu; wzorzec z `samples/helloworld-cm`.
- **Weryfikacja:** integration – start przez skrypt Integratora, w logu `kRunning`; wysłanie SIGTERM i pomiar czasu do zakończenia procesu oraz kodu wyjścia.
- **Źródło:** CAPI `docs/software_architecture.rst` (ara::exec: `ExecutionClient`, `ReportExecutionState(kRunning/kTerminating)`); `exec/execution-manager/src/execution-client/include/ara/exec/execution_client.h:65-86` (`kRunning`; `kTerminating` „deprecated in (R20-11)”); `samples/helloworld-cm/*/src/main.cpp` (obsługa SIGTERM). Ustalenia Integratora CAPI z przeglądu kodu (bez uruchomienia): `emd` ignoruje stany inne niż `kRunning` (`emd/src/execution_manager.cpp:1267-1271`); przy zatrzymaniu wysyła SIGTERM i uruchamia timer (`emd/src/process.cpp:648-673`), a po `EXIT-TIMEOUT-VALUE` z manifestu procesu (np. 5.0 s w `isoft/arxmls/.../machine.arxml`) wysyła SIGKILL (`emd/src/process.cpp:700`, `Process::Kill`). `kShutdownTimeoutMs` [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-15, musi być mniejsze niż `EXIT-TIMEOUT-VALUE` w naszym manifeście.

### 3.9 Provider – odtwarzanie scenariusza

#### REQ-27 – Odtwarzanie i koniec scenariusza

- **Treść:** Provider musi odtwarzać ramki pliku scenariusza w kolejności, po jednej ObjectList na cykl `kCyclePeriodMs`, wypełniając `timestamp_ns` czasem wysłania z `ara::core::SteadyClock`. Po ostatniej ramce musi przestać publikować ObjectList, nadal oferować usługę i zalogować Info „koniec scenariusza”. Plik, którego nie da się otworzyć albo który jest niezgodny z `model/scenario_format.md` (REQ-13), musi skończyć się wpisem Error i kodem wyjścia `EXIT_FAILURE`.
- **Uzasadnienie:** Deterministyczne odtwarzanie dla testów; zatrzymanie publikacji po końcu scenariusza pozwala testować timeout (REQ-14) bez zabijania procesu.
- **Weryfikacja:** integration – scenariusz N ramek → dokładnie N list u testowego subskrybenta, potem `kUnavailable` u Consumera; plik uszkodzony → kod wyjścia ≠ 0.
- **Źródło:** Wymaganie projektu (Provider emuluje radar z pliku); format pliku – kontrakt F1; zachowanie na końcu [ZATWIERDZONE – ludzie, 2026-12-15, D-019], DEC-17; znaczenie `timestamp_ns` [ZATWIERDZONE – ludzie, 2026-12-15, D-020], DEC-09.

### 3.10 Wznawianie po awarii

#### REQ-28 – Wznowienie aplikacji po nieoczekiwanym końcu procesu [ZATWIERDZONE – ludzie, 2026-12-16, D-040]

- **Treść:**
  - **Kiedy:** w pracy normalnej, w której platforma ma uruchomione obie aplikacje, proces `radar_provider` albo `fcw_consumer` kończy się nieoczekiwanie. Nieoczekiwany koniec to każde zakończenie procesu, o które platforma nie prosiła: zabicie dowolnym sygnałem (także SIGTERM wysłanym spoza platformy), wyjście z dowolnym kodem, także 0, i wyjście przed zgłoszeniem `kRunning`.
  - **Co i w jakim czasie:** platforma, bez udziału operatora i bez kodu w aplikacjach, musi uruchomić tę aplikację ponownie. Nowy proces musi zgłosić `kRunning` najpóźniej `kRestartTimeoutMs` po końcu poprzedniego. To samo dotyczy awarii obu aplikacji naraz i awarii jednej w czasie wznawiania drugiej: wracają obie, każda w tym limicie liczonym od własnego końca.
  - **Druga aplikacja:** aplikacja bez awarii musi pracować dalej w tym samym procesie, bez restartu. W przerwie w danych Consumer przechodzi w degradację (REQ-14), a po wznowieniu Providera wychodzi z niej przy pierwszej poprawnej liście (REQ-15), bez własnego restartu.
  - **Stan po wznowieniu:** wznowiona aplikacja zaczyna jak po zwykłym starcie i nie przenosi stanu sprzed awarii: Provider odtwarza scenariusz od pierwszej ramki (REQ-27), Consumer zaczyna od `kUnavailable` (REQ-15).
  - **Ponawianie:** jeżeli wznowiona aplikacja znów kończy się nieoczekiwanie, także przed `kRunning` (np. zły plik scenariusza, REQ-27), platforma musi ponawiać uruchomienie według tych samych reguł, bez limitu prób, aż do zatrzymania systemu na żądanie. Aplikację, która kończy się zaraz po każdym starcie, platforma uruchamia nie częściej niż raz na `kRestartDelayMs`.
  - **Zatrzymanie na żądanie:** zatrzymanie całego systemu albo jednej aplikacji na żądanie operatora nie może wywołać wznowienia. Wyjątek: żądanie zatrzymania całego systemu albo jednej aplikacji wysłane w ciągu `kRestartDelayMs` po nieoczekiwanym końcu może zostać nadpisane przez wznowienie; wtedy to samo żądanie wysłane ponownie po wznowieniu musi zadziałać.
  - **Nie obejmuje:** awarii procesów samej platformy CAPI (m.in. Execution Manager i State Management); zawieszenia aplikacji, której proces działa dalej; wznawiania przy pracy z jedną aplikacją (tryb do testów): awaria kończy się wtedy uruchomieniem obu aplikacji; limitu prób; pracy pod obciążeniem.
- **Uzasadnienie:** Prośba ludzi (P-013): bez wznawiania jedna awaria wyłącza FCW do ręcznego restartu, a Consumer w tym czasie podaje tylko `kUnavailable` (D-036). `kRestartTimeoutMs` = 2000 ms: zmierzone 1018–1027 ms, z czego ok. 1000 ms to celowa przerwa `kRestartDelayMs`, a sam start do `kRunning` trwa 16–22 ms. Zapas ok. 970 ms, ponad 40 razy więcej niż zmierzony start, pokrywa obciążenie, build Debug i dłuższe wczytywanie pliku scenariusza. Limit jest krótszy niż opóźnienie startu odtwarzania Providera (3000 ms, D-021), więc o przerwie w danych po awarii Providera decyduje to opóźnienie, a nie wznowienie. `kRestartDelayMs` chroni przed pętlą restartów: bez przerwy platforma robiła 89 prób w 15 s, a z nią przy złym pliku powstaje najwyżej ok. 1 wpis Error na sekundę, tyle co `kLogRateLimitS`. Brak limitu prób: platforma nie liczy prób, a limit wymagałby osobnego nadzorcy (odrzucony w D-039); pętlę przerywa żądanie zatrzymania.
- **Weryfikacja:** integration, z analizą logów `emd` i aplikacji (REQ-25); czasy z jednego zegara Machine1; czas awarii = chwila wysłania sygnału przez skrypt testu; scenariusz dłuższy niż przebieg.
  1. Dla każdej aplikacji osobno, w pracy normalnej: SIGKILL, SIGSEGV, SIGABRT i SIGTERM spoza platformy, po jednym przebiegu na sygnał → nowy proces (inny pid) zgłasza `kRunning` najpóźniej `kRestartTimeoutMs` po sygnale; druga aplikacja ma przez cały przebieg ten sam pid i nie zapisuje wpisów stopu ani startu.
  2. Po awarii Providera Consumer zapisuje Warn o wejściu w degradację (REQ-14), a po pierwszej liście nowego Providera Warn o wyjściu z niej (REQ-15).
  3. 5 awarii z rzędu tej samej aplikacji, każda po `kRunning` poprzedniego wznowienia, oraz 5 awarii na zmianę obu aplikacji → każda wznowiona w limicie z punktu 1.
  4. Awaria obu naraz oraz awaria drugiej aplikacji przed `kRunning` wznawianej pierwszej → wracają obie, każda w limicie liczonym od własnego sygnału.
  5. Provider z plikiem niezgodnym z formatem przez 15 s: każda próba kończy się wpisem Error i `EXIT_FAILURE` (REQ-27); kolejne starty są co najmniej `kRestartDelayMs` od siebie, a każdy następuje najpóźniej `kRestartTimeoutMs` po końcu poprzedniej próby; po żądaniu zatrzymania (powtórzonym jak w punkcie 7, jeśli procesy wrócą) przez 5 s nie startuje żaden proces.
  6. Zatrzymanie na żądanie całego systemu i każdej aplikacji osobno, ponad `kRestartDelayMs` po ostatniej awarii → zatrzymane procesy kończą się kodem 0 i przez 5 s żaden z nich nie startuje ponownie.
  7. Żądanie zatrzymania w ciągu `kRestartDelayMs` po awarii, w osobnych przebiegach: całego systemu, samego Consumera (praca tylko z Providerem) i samego Providera (praca tylko z Consumerem); jeśli wznowienie je nadpisze, to samo żądanie powtórzone po wznowieniu → procesy objęte żądaniem zatrzymane i przez 5 s żaden z nich nie startuje ponownie.
  - review: kod w `apps/` nie dołącza nagłówków `ara/sm/` i nie uruchamia procesów.
- **Źródło:** Prośba ludzi P-013 i decyzja D-037; mechanizm w konfiguracji platformy: D-039; próby F2-16 (Machine1, WSL2, bez obciążenia; `.claude/skills/capi-integration/SKILL.md`, sekcja „Wznawianie FcwGroup po awarii procesu”): nowy proces 1003–1008 ms po SIGKILL, `kRunning` po 1018–1027 ms, ponawianie co ok. 1,07–1,2 s bez limitu, State Management bez licznika prób, nadpisanie zatrzymania w ciągu 1 s po awarii. Wartości `kRestartTimeoutMs` i `kRestartDelayMs`: DEC-18 i DEC-19 [ZATWIERDZONE – ludzie, 2026-12-16, D-040].

### 3.11 Podsumowanie

| Obszar | Wymagania | Liczba |
|---|---|---|
| Liczenie TTC | REQ-01 – REQ-03 | 3 |
| Poziomy, progi, histereza | REQ-04 – REQ-07 | 4 |
| Wybór najgroźniejszego obiektu | REQ-08 – REQ-09 | 2 |
| Walidacja danych | REQ-10 – REQ-13 | 4 |
| Timeout i degradacja | REQ-14 – REQ-15 | 2 |
| Obsługa błędów | REQ-16 – REQ-18 | 3 |
| Cykl i opóźnienie | REQ-19 – REQ-21 | 3 |
| `ara::com` | REQ-22 – REQ-24 | 3 |
| `ara::log` | REQ-25 | 1 |
| `ara::exec` | REQ-26 | 1 |
| Provider (scenariusz) | REQ-27 | 1 |
| Wznawianie po awarii | REQ-28 | 1 |
| **Razem** | | **28** |

Wstępny przydział do komponentów i rodzaj testu (pełna macierz REQ → komponent → test: `docs/architecture.md`, F1):

| REQ | Komponent | Weryfikacja |
|---|---|---|
| 01–11 | `fcw_core` | unit |
| 12 | `fcw_core` | unit + integration |
| 13 | `radar_provider` | integration |
| 14–15 | `fcw_core` (logika) + `fcw_consumer` (zegar, publikacja) | unit + integration |
| 16 | `radar_provider`, `fcw_consumer` | review + integration |
| 17 | `radar_provider`, `fcw_consumer`, biblioteki | review |
| 18 | `fcw_core` | review + build |
| 19 | `radar_provider` | analysis |
| 20 | `fcw_consumer` | analysis + integration |
| 21 | `fcw_consumer` | integration |
| 22 | `radar_provider` | integration + review |
| 27 | `radar_provider` | integration |
| 23–24 | `fcw_consumer` | integration |
| 25 | `radar_provider`, `fcw_consumer` | integration + review |
| 26 | `radar_provider`, `fcw_consumer` | integration |
| 28 | platforma (konfiguracja EM i State Management), obie aplikacje jako obiekt testu | integration + review |

## 4. Decyzje ludzi

Każda decyzja: alternatywy, rekomendacja Architekta, status. Zapis decyzji: `docs/decisions.md`. Ludzie zatwierdzili rekomendacje we wszystkich 19 decyzjach: 17 w dniu 2026-12-15 (siedem w D-019, dziesięć w D-020) oraz DEC-18 i DEC-19 w dniu 2026-12-16 (D-040, wersja 1.1, REQ-28). Zatwierdzenie nie jest zamrożeniem.

### Wyprowadzenie progów TTC (podstawa DEC-03)

Ani podgląd ISO 15623:2013 (rozdziały 1–5.4, bez 5.5 „Warning elements requirements”), ani Euro NCAP v4.3 nie podają gotowego progu TTC dla ostrzeżenia. Euro NCAP podaje natomiast model kierowcy w teście FCW: zwolnienie gazu w `T_FCW + 1 s`, hamowanie od `T_FCW + 1.2 s` (Annex A.4) ze średnim opóźnieniem ok. 4 m/s² (Annex A.3.2). Ostrzeżenie pozwala uniknąć zderzenia z obiektem stojącym, gdy:

`TTC_warn ≥ T_r + v_r / (2·a)`, gdzie `T_r = 1.2 s`, `a = 4 m/s²`, `v_r` = prędkość zbliżania.

```chart
type: bar
title: Minimalne TTC ostrzeżenia, model kierowcy Euro NCAP (T_r 1.2 s, a 4 m/s²) [ANALIZA]
unit: s
v_r,TTC_min
30 km/h,2.24
50 km/h,2.94
55 km/h,3.11
80 km/h,3.98
```

Uproszczenie: pomija narastanie siły hamowania (ok. 0.2 s wg A.4), więc rzeczywiste minimum jest nieco wyższe. Euro NCAP Assessment Protocol SA Collision Avoidance v10.4.1, 3.3.6 przyznaje punkt za dodatkowe ostrzeżenie dopiero przy TTC > 1.2 s – ostrzeżenie później jest uznawane za zbyt późne.

### Budżet opóźnienia (podstawa DEC-12)

REQ-20 liczy czas od wysłania ObjectList do końca wysłania DriverWarning. Składniki, odbiór przez `SetReceiveHandler`:

| Składnik | Mediana | p99 | Max | > 2 ms | Skąd |
|---|---|---|---|---|---|
| Transport ObjectList do kodu Consumera | 0,6 ms | 1,2 ms (field), 1,1 ms (event) | 9,5 ms | 13 z 6000 | zmierzone, F1-01 |
| Obliczenia `fcw_core` (do 32 obiektów) i ewentualne przekazanie między wątkami | – | – | – | – | **niezmierzone**, kod powstaje w F2 |
| `Update()` ostrzeżenia | 0,2 ms | 0,5 ms | 9,0 ms | 3 z 3000 | zmierzone w F1-01 na `Update()` fieldu po stronie nadawcy |

- **Typowo [ANALIZA]:** transport i `Update()` przekraczają po 2 ms łącznie w najwyżej ok. 0,3 % cykli, więc w ponad 99 % cykli zajmują razem do 4 ms. Przy limicie 20 ms na obliczenia zostaje co najmniej 16 ms, przy 10 ms co najmniej 6 ms.
- **Najgorszy zmierzony przypadek [ANALIZA]:** suma obu maksimów to ok. 18,5 ms. Mieści się w 20 ms z zapasem ok. 1,5 ms, a nie mieści się w 10 ms.
- **Odpytywanie co 20 ms:** p99 20,8 ms (field) i 20,7 ms (event), max 29,5 ms; powyżej 20 ms 147 i 140 z 3000 próbek, jeszcze przed obliczeniami i `Update()`.

**Ograniczenia pomiaru:** WSL2 bez gwarancji czasu rzeczywistego, bez obciążenia; ładunek 8–12 B zamiast listy obiektów; jedna maszyna, dane idą przez lokalne gniazdo demona `nsomeipd`, a nie przez Ethernet; SDK z buildu Debug. Wynik potwierdza, że 20 ms jest osiągalne dla transportu, ale nie potwierdza REQ-20 w całości. **Pomiar trzeba powtórzyć na prawdziwej ObjectList w F3**; jeśli limit nie będzie spełniony, DEC-12 wraca do ludzi.

### Lista decyzji

| ID | Temat | Alternatywy | Rekomendacja | Uzasadnienie | Status |
|---|---|---|---|---|---|
| DEC-01 | Znak `rel_speed_mps` | (a) `v_TV − v_SV`, ujemny = zbliżanie (ISO 15623 3.16); (b) prędkość zbliżania, dodatnia = zbliżanie | **(a)** | Zgodność z normą i z danymi typu Open ACC (prędkości pojazdów) | **zatwierdzone** 2026-12-15 (D-019) |
| DEC-02 | Liczba poziomów i kodowanie niedostępności | (a) 3 poziomy + `kUnavailable` w tym samym enumie; (b) 3 poziomy + osobne pole `status`; (c) 2 poziomy (tylko kolizyjne) + `kUnavailable` | **(a)** | ISO 15623 zna 2 rodzaje ostrzeżeń (3.1, 3.6); jedno pole = prostszy kontrakt | **zatwierdzone** 2026-12-15 (D-019) |
| DEC-03 | Progi TTC `kPreliminaryTtcS` / `kCollisionTtcS` | (a) stałe 4.0 / 3.0 s; (b) stałe 3.0 / 2.0 s; (c) zależne od prędkości: `kCollision` gdy `TTC ≤ 1.2 + v_r/8`, `kPreliminary` gdy `TTC ≤ 2.2 + v_r/8` | **(a)** | (a) pokrywa wg analizy unikanie do ok. 50 km/h ostrzeżeniem kolizyjnym i do 80 km/h wstępnym, łatwe testy; (b) mniej fałszywych alarmów, ale ostrzeżenie kolizyjne wystarcza tylko do ok. 23 km/h; (c) najlepsze fizycznie, ale trudniejsze do testów i wyjaśnienia | **zatwierdzone** 2026-12-15 (D-019) |
| DEC-04 | Histereza `kTtcHysteresisS` | (a) 0.2 s; (b) 0.5 s; (c) 0.5 s + minimalny czas trwania poziomu 1 s | **(b)** | (a) może migotać przy szumie danych rzeczywistych; (c) dodaje drugi licznik czasu i więcej przypadków testowych | **zatwierdzone** 2026-12-15 (D-020) |
| DEC-05 | `kMinClosingSpeedMps` | (a) 0 m/s (dokładnie); (b) 0.1 m/s; (c) 0.5 m/s | **(b)** | Chroni przed dzieleniem przez prawie zero i TTC rzędu tysięcy sekund; mieści się w limicie ISO (≤ 4.2 m/s) | **zatwierdzone** 2026-12-15 (D-020) |
| DEC-06 | Odległość 0 | (a) `ttc_s = 0` gdy `rel_speed_mps ≤ 0`, brak TTC gdy > 0; (b) zawsze `ttc_s = 0`; (c) odległość 0 = obiekt niepoprawny | **(a)** | Kontakt i zbliżanie = najwyższe zagrożenie; oddalanie po kontakcie nie jest kolizją z przodu | **zatwierdzone** 2026-12-15 (D-020) |
| DEC-07 | Zakresy walidacji | `kMaxDistanceM`: 150 / **200** / 250 m; `kMaxRelSpeedMps`: 20 (min. ISO) / **50** / 100 m/s | **200 m, 50 m/s** | 200 m obejmuje odległość dla TTC 4 s przy 180 km/h; 50 m/s = 180 km/h zbliżania, powyżej ISO minimum 20 m/s. Zasięg `dmax` z ISO 15623 5.7 [BRAK DANYCH]. Co oznacza przekroczenie 200 m, ustala osobno D-022 (REQ-10) | **zatwierdzone** 2026-12-15 (D-020) |
| DEC-08 | Jakość obiektu (pole `quality_pct`) | (a) `quality_pct` 0–100, próg 50; (b) enum `kInvalid/kLow/kHigh`, odrzucamy `kInvalid`; (c) bool `is_valid` | **(a)** | Liczba pozwala Data engineerowi testować próg. Reguła „wszystkie obiekty niepoprawne = lista odrzucona” (REQ-12) nie należy do tej decyzji, ludzie zatwierdzili ją osobno (D-022) | **zatwierdzone** 2026-12-15 (D-020) |
| DEC-09 | Limit obiektów i znaczenie `timestamp_ns` | `kMaxObjects`: 16 / **32** / 64; `timestamp_ns`: (a) czas wysłania z `SteadyClock` Providera; (b) czas ze scenariusza | **32, (a)** | Jedna maszyna = wspólny zegar monotoniczny, więc (a) daje pomiar opóźnienia (REQ-20); czas scenariusza zostaje w pliku i logach | **zatwierdzone** 2026-12-15 (D-020) |
| DEC-10 | Okres cyklu `kCyclePeriodMs` | 20 ms (50 Hz) / **50 ms (20 Hz)** / 100 ms (10 Hz) | **50 ms** | Kompromis: 20 ms mnoży dane i logi 2.5 raza; 100 ms to 2.2 m drogi przy 80 km/h między odczytami. Częstotliwość prawdziwego radaru: [BRAK DANYCH] | **zatwierdzone** 2026-12-15 (D-020) |
| DEC-11 | Timeout i wyjście z degradacji | `kDataTimeoutMs`: 100 (2 cykle) / **150 (3 cykle)** / 500 ms; wyjście po **1** / 3 poprawnych listach | **150 ms, 1 lista** | 3 cykle tolerują pojedyncze zgubienie bez fałszywej degradacji; 1 lista upraszcza logikę i testy | **zatwierdzone** 2026-12-15 (D-019) |
| DEC-12 | DriverWarning: rodzaj i zawartość, limit opóźnienia, sposób odbioru ObjectList | **Rodzaj:** (a) event, pola `level` + `source_timestamp_ns`; (b) event, tylko `level`; (c) field (notifier + getter), pola `level` + `source_timestamp_ns`. **`kMaxLatencyMs`:** 10 / **20** / 50 ms. **Odbiór ObjectList:** (h) `SetReceiveHandler`; (p) odpytywanie co 20 ms | **(c)**; **20 ms**; **(h)** | **Rodzaj:** Field pasuje do „bieżącego poziomu”: nowy subskrybent i `Get` dostają aktualną wartość, a wymagana wartość początkowa to naturalnie `kUnavailable` (REQ-15). `ara-gen` i binding obsługują field – sprawdzone w działaniu w teście F0-06: wymóg `Update` przed `OfferService` 4/4, każdy `Update` po `Subscribe` dociera 4/4, wartość dla spóźnionego subskrybenta 4/4, `Get` 4/4; przebieg 2 ma w logu FAIL według kryterium „1..4”, bo subskrypcja zaczęła się po `Update` 2 (szczegóły: REQ-24, Źródło). Pułapka po stronie odbiorcy (kolejność subskrypcji event/field) jest opisana w REQ-24 jako uwaga dla odbiorców; DriverWarning w (c) ma tylko jeden field, więc w samej usłudze ten przypadek nie zachodzi. `source_timestamp_ns` umożliwia pomiar REQ-20 bez parsowania logów. Opóźnienie nie rozstrzyga między fieldem a eventem: w F1-01 p99 różni się o mniej niż 0,1 ms (1172 i 1108 µs, odbiór przez handler). **Limit:** 20 ms mieści zmierzony transport i `Update()` z zapasem na niezmierzone obliczenia; 10 ms przekracza już suma zmierzonych maksimów; 50 ms to cały cykl i ok. 1,1 m drogi przy 80 km/h (zob. „Budżet opóźnienia”). **Odbiór:** jest częścią tej decyzji, a nie treścią REQ-20, bo zależy od limitu: przy 20 ms (p) nie spełnia 99 %, przy 50 ms byłoby dopuszczalne i prostsze. Koszt (h): handler działa w wątku CAPI, więc dane wspólne z pętlą główną i timeoutem wymagają synchronizacji (REQ-14, szczegóły w `docs/architecture.md`) | **zatwierdzone** 2026-12-15 (D-019) |
| DEC-13 | Kryterium najgroźniejszego obiektu | (a) min TTC; (b) najbliższy obiekt (ISO 15623 3.19); (c) max wymagane opóźnienie `A_req` (ISO 15623 3.17) | **(a)** | Spójne z progami TTC; (b) pomija szybko zbliżający się dalszy obiekt; (c) wymaga przyspieszeń, których nie mamy | **zatwierdzone** 2026-12-15 (D-019) |
| DEC-14 | Typ błędu w `fcw_core` | (a) własny `Expected<T, FcwError>`-podobny typ; (b) kod błędu + parametr wyjściowy; (c) **niedostępny**: `std::optional` + osobny kod | **(a)** | Ten sam styl co `ara::core::Result`, prosta konwersja w Consumerze. (c) odpada: `std::optional` jest z C++17, a projekt używa C++14 (D-005); wybór między (a) i (b) | **zatwierdzone** 2026-12-15 (D-020) |
| DEC-15 | `kShutdownTimeoutMs` | 500 / **1000** / 3000 ms | **1000 ms** | Pętla `helloworld-cm` śpi 1000 ms; nasza pętla cyklu 50 ms mieści się z zapasem | **zatwierdzone** 2026-12-15 (D-020) |
| DEC-16 | `kLogRateLimitS` | brak limitu / **1 s** / 5 s | **1 s** | Przy 20 Hz bez limitu uszkodzony scenariusz daje 20 wpisów/s | **zatwierdzone** 2026-12-15 (D-020) |
| DEC-17 | Koniec scenariusza w Providerze | (a) stop publikacji, usługa nadal oferowana; (b) zapętlenie; (c) zakończenie procesu | **(a)** | Daje test timeoutu bez zabijania procesu; (c) myli koniec scenariusza z awarią w `ara::exec` | **zatwierdzone** 2026-12-15 (D-019) |
| DEC-18 | Limit czasu wznowienia `kRestartTimeoutMs` (REQ-28) | 1500 / **2000** / 3000 ms | **2000 ms** | Zmierzone 1018–1027 ms, w tym 1000 ms celowej przerwy; 2000 ms daje ok. 970 ms zapasu na obciążenie i build Debug. 1500 ms zostawia ok. 470 ms i może zawieść pod obciążeniem bez awarii systemu; 3000 ms nic nie daje testom, a zrównuje się z opóźnieniem startu odtwarzania (D-021) | **zatwierdzone** 2026-12-16 (D-040) |
| DEC-19 | Ponawianie wznowień (REQ-28) | (a) bez limitu prób, przerwa `kRestartDelayMs` = 1000 ms przed każdą próbą; (b) limit prób (np. 5), potem system zatrzymany z wpisem Error; (c) rosnąca przerwa między próbami | **(a)** | (a) działa samą konfiguracją platformy i jest sprawdzone w F2-16; zły plik daje ok. 1 wpis Error na sekundę, aż do zatrzymania na żądanie. (b) wymaga osobnego nadzorcy, bo State Management nie liczy prób (odrzucone w D-039). (c) samą konfiguracją sprawdzoną w F2-16 się nie da [NIEPEWNE] | **zatwierdzone** 2026-12-16 (D-040) |

## 5. Poza zakresem

- Hamowanie automatyczne (AEB), hamowanie ostrzegawcze (ISO 15623 3.22) i jakiekolwiek sterowanie pojazdem.
- HMI: dźwięk, obraz, haptyka. System publikuje tylko poziom ostrzeżenia.
- Prędkość pojazdu własnego, bieg i stany Off/StandBy z ISO 15623 5.3 (zakres `Vmin`–`Vmax`). Nie mamy tych danych w ObjectList; stan „Active” odpowiada pracy normalnej, a stan błędu – degradacji (REQ-14).
- Wyznaczanie toru jazdy, przesunięcia bocznego, zakrętów (ISO 15623 5.8, Annex B), obiektów wjeżdżających z boku. Zakładamy, że każdy obiekt z listy jest w torze jazdy.
- Śledzenie obiektów, fuzja czujników, filtracja szumu w `fcw_core`, ETTC z przyspieszeniami (ISO 15623 3.21).
- Unikalność `id` obiektów – `id` służy tylko do logów i rozstrzygania remisów.
- Dwie maszyny (`capi_demo`), E2E, SecOC, bezpieczeństwo, ISO 26262 (ASIL).
- Moduły opcjonalne `ara::per`, `ara::phm`, CARLA – decyzja ludzi (AGENTS.md). API `ara::sm` w aplikacjach też jest poza zakresem; wznawianie po awarii (REQ-28) daje sama konfiguracja State Management w platformie (D-037, D-039, D-040).
- Wydajność na docelowym sprzęcie samochodowym; wymagania czasowe dotyczą tylko Machine1.

## 6. Słownik

| Termin | Znaczenie |
|---|---|
| FCW | *Forward Collision Warning* – ostrzeganie przed kolizją z przodu |
| FVCWS | *Forward Vehicle Collision Warning System* – nazwa systemu FCW w ISO 15623 |
| SV / TV | *Subject Vehicle* (pojazd własny) / *Target Vehicle* (obiekt przed nim) |
| TTC | *Time To Collision* – czas do zderzenia przy stałej prędkości względnej, `distance_m / (−rel_speed_mps)` |
| `rel_speed_mps` | Prędkość względna `v_TV − v_SV` w m/s; ujemna = zbliżanie |
| Ostrzeżenie wstępne | `kPreliminary` – wczesny etap potencjalnie groźnej sytuacji (ISO 15623 3.6) |
| Ostrzeżenie kolizyjne | `kCollision` – potrzebne pilne działanie kierowcy (ISO 15623 3.1) |
| Histereza | Różnica progu włączenia i wyłączenia poziomu, chroni przed migotaniem |
| Najgroźniejszy obiekt | Poprawny obiekt w zasięgu o najmniejszym TTC (REQ-08) |
| Obiekt niepoprawny | Obiekt z uszkodzonymi danymi albo złą lub niską jakością (REQ-10, REQ-11) |
| Obiekt poza zasięgiem | Poprawny obiekt dalej niż `kMaxDistanceM`; pomijany, ale nie jest błędem (REQ-10) |
| Degradacja | Stan, w którym system nie ma aktualnych danych i publikuje `kUnavailable` |
| Timeout danych | Przekroczenie `kDataTimeoutMs` bez poprawnej ObjectList |
| ObjectList | Usługa `ara::com` Providera: lista obiektów z radaru |
| DriverWarning | Usługa `ara::com` Consumera: poziom ostrzeżenia |
| Provider / Consumer | `radar_provider` (emulacja radaru) / `fcw_consumer` (logika FCW przez `fcw_core`) |
| Skeleton / Proxy | Strona oferująca / korzystająca z usługi `ara::com` (kod z `ara-gen`) |
| Event / Field | Rodzaje elementów usługi `ara::com`: zdarzenie / wartość z powiadomieniem |
| `ara::core::Result` | Typ wyniku z wartością albo kodem błędu (`ErrorCode`), zamiast wyjątków |
| EM, `emd` | Execution Manager – proces CAPI uruchamiający i zatrzymujący aplikacje |
| SM, `smd` | State Management – proces CAPI, który zmienia stany grup procesów; jego konfiguracja wznawia aplikacje po awarii (REQ-28) |
| Nieoczekiwany koniec procesu | Zakończenie procesu aplikacji, o które platforma nie prosiła (REQ-28) |
| `ExecutionState` | Stan zgłaszany przez aplikację do EM (`kRunning`, `kTerminating`) |
| DLT | *Diagnostic Log and Trace* – protokół logów `ara::log` |
| Cykl | Okres publikacji ObjectList (`kCyclePeriodMs`) |
| Machine1 | Jedyna maszyna wykonawcza projektu |

## 7. Źródła

| Źródło | Wersja | Licencja | Użyte fragmenty |
|---|---|---|---|
| ISO 15623:2013 *Intelligent transport systems — Forward vehicle collision warning systems — Performance requirements and test procedures* | 2nd ed., 2013-07-15 | © ISO, wszystkie prawa zastrzeżone; czytany bezpłatny podgląd (standards.iteh.ai, sis.se), str. 1–6 | 1 (zakres, R > 125 m), 3.1, 3.6, 3.16, 3.17, 3.19, 3.20, 3.21, 5.1, 5.3, 5.3.2. **[BRAK DANYCH]** 5.4.2+, 5.5 (kryteria czasu ostrzeżeń), 5.7 (zasięg detekcji) – płatna część normy |
| Euro NCAP *Test Protocol – AEB Car-to-Car systems* | v4.3, grudzień 2023 (aktualna: v4.3.1) | © Euro NCAP; dozwolone udostępnianie niekomercyjne/edukacyjne z informacją o prawach | 2.1 (TTC, T_FCW), 4.1 (≥ 100 Hz, T0 = TTC 4 s), 8.2.2 (CCRs FCW 55–80 km/h, CCRb 50 km/h, −2/−6 m/s², 12/40 m), Annex A.3.2, A.4 (model kierowcy) |
| Euro NCAP *Assessment Protocol – Safety Assist, Collision Avoidance* | v10.4.1, luty 2024 | jw. | 3.3.6 (dodatkowe ostrzeżenie FCW przy TTC > 1.2 s) |
| CAPI 1.0 (AUTOSAR Adaptive R20-11) | lokalny klon `~/merit/capi` | zob. `~/merit/capi/LICENSE`, `LICENSES/` | `docs/software_architecture.rst`; `samples/helloworld-cm`; nagłówki `ara/core/result.h`, `steady_clock.h`, `initialization.h`, `ara/exec/execution_client.h`, `ara/log/logger_api.h`, `common.h`, `ara/com/internal/{proxy,skeleton}/{event,field}.h` |

Nie użyto: NHTSA *FCW System Confirmation Test* (2013) – dokument niedostępny do odczytu, wartości nie zweryfikowane.

## 8. Historia zmian

| Wersja | Data | Zmiana |
|---|---|---|
| 0.1 | 2026-12-15 | Pierwszy szkic (F0-02) |
| 0.1.1 | 2026-12-15 | REQ-13 oznaczone [ZALEŻY OD WERYFIKACJI CAPI]; REQ-17 uzupełnione o ustalenie o `-fno-exceptions` (tylko `fcw_core`) |
| 0.1.2 | 2026-12-15 | Odpowiedzi Integratora CAPI: REQ-13 (NaN/±∞ przechodzą wg kodu, test po buildzie), REQ-26 (bez `kTerminating`, własny handler SIGTERM, limit `EXIT-TIMEOUT-VALUE`), REQ-24 i DEC-12 (rekomendacja zmieniona z eventu na field, event jako zapas) |
| 0.1.3 | 2026-12-15 | Wyniki testu F0-06 (F0-08): REQ-13 – zdjęte [ZALEŻY OD WERYFIKACJI CAPI], `double` (w tym NaN/±∞) przechodzi bit w bit; REQ-24 i DEC-12 – wariant (c) field potwierdzony w działaniu, dodana uwaga dla odbiorców DriverWarning (fieldy przed eventami, raz `Get()` po `Subscribe`). DEC-12 nadal czeka na decyzję ludzi (Q-004) |
| 0.1.4 | 2026-12-15 | Poprawki po audycie F0 (F0-11): AUD-01 – REQ-24 i DEC-12, wyniki F0-06 rozpisane osobno, opisany FAIL przebiegu 2; AUD-02 – `kMaxLatencyMs` (1.2, REQ-20, DEC-12) niepotwierdzone pomiarem, decyzja po F1-01, 21–23 ms opisane jako czas z odpytywaniem; AUD-03 – DEC-14 (c) niedostępny w C++14; AUD-04 – REQ-13 sprawdza Providera (plik → subskrybent), nie Consumera; AUD-05 – REQ-26, odnośnik do SIGKILL. Żadna decyzja DEC nie jest zatwierdzona |
| 0.1.5 | 2026-12-15 | Wynik pomiaru F1-01 (F1-02): nowa podsekcja „Budżet opóźnienia”; `kMaxLatencyMs` – rekomendacja 20 ms, powtórka pomiaru w F3 (1.2, REQ-20, DEC-12); DEC-12 – dodany sposób odbioru ObjectList (rekomendacja: `SetReceiveHandler`), opóźnienie nie rozstrzyga field/event; REQ-14 – uwaga o wątkach; REQ-20 – doprecyzowany koniec pomiaru; REQ-21 – `Update()` bez zmiany wartości wysyła notyfikację. Żadna decyzja DEC nie jest zatwierdzona |
| 0.1.6 | 2026-12-15 | Zgoda ludzi na wszystkie 17 decyzji DEC zgodnie z rekomendacjami (F1-05). D-019: DEC-01, 02, 03, 11, 12, 13, 17. D-020: DEC-04 (b) 0,5 s, DEC-05 (b) 0,1 m/s, DEC-06 (a), DEC-07 200 m i 50 m/s, DEC-08 (a) próg 50, DEC-09 32 obiekty i czas wysłania, DEC-10 50 ms, DEC-14 (a), DEC-15 1000 ms, DEC-16 1 s. Oznaczone w 1.1, 1.2, źródłach REQ i w tabeli DEC (nowa kolumna Status). Liczby, których DEC nie obejmują (REQ-01, 19, 20), mają znacznik [PROPOZYCJA – poza DEC]. Treść wymagań bez zmian, dokument nie jest zamrożony |
| 0.1.7 | 2026-12-15 | Poprawki redakcyjne (F1-04a): REQ-14 i REQ-24 opisują wprost wybrany wariant DEC-12 (odbiór przez `SetReceiveHandler`, DriverWarning jako field); REQ-12 i DEC-08 – reguła „wszystkie obiekty niepoprawne = lista odrzucona” ma znacznik [PROPOZYCJA – poza DEC], `quality_pct` i próg 50 pozostają zatwierdzone (D-020). Sens wymagań bez zmian, dokument nie jest zamrożony |
| 0.2 | 2026-12-15 | Decyzja ludzi D-022 (F1-04b): skończona odległość ponad 200 m to obiekt poza zasięgiem, a nie błąd; lista z takimi obiektami jest przyjęta, a lista z samymi niepoprawnymi odrzucona (REQ-10, REQ-12, w ślad za tym REQ-08, REQ-09, REQ-25, DEC-07, DEC-08, słownik). REQ-11: niska jakość nazwana wprost obiektem niepoprawnym, zgodnie z REQ-12. Dokument nie jest zamrożony |
| 0.3 | 2026-12-15 | Przegląd przed pytaniem o zamrożenie (F1-08): REQ-24 – w uwadze dla odbiorców `level` spoza 0–3 traktowany jak `kUnavailable` [PROPOZYCJA – poza DEC]; nazwa `quality_pct` wszędzie jak w kontrakcie (REQ-11, REQ-22, DEC-08); tabela w 3.10 zgodna z weryfikacją przy każdym REQ; usunięte słowo „robocze” przy zatwierdzonych wartościach. Sens wymagań bez zmian, dokument nie jest zamrożony |
| 0.3.1 | 2026-12-16 | Poprawka REQ-13 przed zamrożeniem (F1-10, zgoda ludzi D-023): w treści i weryfikacji (2) „plik niepoprawny składniowo” zastąpiony plikiem niezgodnym z `model/scenario_format.md` (format w wersji 1), z odnośnikiem do tabeli błędów pliku scenariusza w `docs/architecture.md`, 2.2; REQ-27 – to samo kryterium dla wpisu Error i `EXIT_FAILURE` zamiast „nie da się sparsować”. Wartości obiektów nadal przechodzą bez filtrowania. Dokument nie jest zamrożony |
| 1.0 | 2026-12-16 | Zamrożenie (F1-11, D-023): wersja 1.0, status ZAMROŻONE w nagłówku, wiersz „Zatwierdzenia”. Treść wymagań bez zmian względem 0.3.1 |
| 1.0.1 | 2026-12-16 | Tylko opisy (F2-14, zgoda ludzi D-033). AUD-11: znacznik [PROPOZYCJA – poza DEC] zmieniony na [POZA DEC – zatwierdzone przy zamrożeniu (D-023)] w definicji (1), w nagłówku i w REQ-01, 19, 20, 24. REQ-25: wyjątek D-031 – nieudane `Initialize()` albo `Deinitialize()` daje `EXIT_FAILURE` bez wpisu w logu, z uzasadnieniem, weryfikacją review i źródłem. REQ-16: odsyłacz do tego wyjątku, `HasValue()` obowiązuje nadal. Progi, liczby, numeracja REQ i status ZAMROŻONE bez zmian |
| 1.1 | 2026-12-16 | **Zatwierdzone przez ludzi (D-040)**, F2-17, na podstawie D-037 i D-039. Nowa sekcja 3.10 z REQ-28 (wznowienie aplikacji po nieoczekiwanym końcu procesu), dawne Podsumowanie to teraz 3.11 (28 wymagań, wiersz 28 w przydziale). Nowe stałe `kRestartTimeoutMs` 2000 ms i `kRestartDelayMs` 1000 ms (1.2) oraz decyzje DEC-18 i DEC-19 (4). Poza zakresem: `ara::sm` jako API aplikacji, a konfiguracja State Management jest używana. Słownik: SM i nieoczekiwany koniec procesu. Znacznik [ZATWIERDZONE – ludzie, 2026-12-16, D-040] przy REQ-28, DEC-18, DEC-19 i nowych stałych; status ZAMROŻONE z zatwierdzeniem wersji 1.1. Poprawka przy zatwierdzeniu: wyjątek „Zatrzymanie na żądanie” w REQ-28 obejmuje żądanie zatrzymania całego systemu albo jednej aplikacji, a punkt 7 weryfikacji także przypadki z jedną aplikacją. REQ-01–REQ-27, ich stałe i decyzje DEC-01–DEC-17 bez zmian; REQ-14, 15, 26 i 27 sprawdzone, nie przeczą REQ-28 |
