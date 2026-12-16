# Format pliku scenariusza

| Pole | Wartość |
|---|---|
| Status | **ZAMROŻONE 2026-12-16 (D-023).** Zmiany tylko przez Architekta za zgodą ludzi. |
| Wersja dokumentu | 1.0.1 |
| Wersja formatu | 1 |
| Właściciel | Architekt |
| Data | 2026-12-16 |
| Zlecenie | F1-04, F1-04a, F1-04b, F1-05, F1-08, F1-11, F2-14 |
| Korzystają | `radar_provider` (odczyt), Data engineer (tworzenie), Tester (oczekiwane wyniki) |
| Powiązane | `docs/requirements.md` (REQ-10, REQ-12, REQ-13, REQ-19, REQ-27), `docs/architecture.md` |
| Zatwierdzenia | DEC-01…DEC-17 (D-019, D-020), reguła o obiektach poza zasięgiem (D-022); punkty spoza DEC (B1–B12 z F1-08), oznaczone [POZA DEC – zatwierdzone przy zamrożeniu (D-023)], zatwierdzone przy zamrożeniu (D-023); wersja dokumentu 1.0.1, tylko opisy (D-033) |

Decyzje DEC są zatwierdzone przez ludzi (D-019, D-020). Reguły tego formatu, których DEC nie obejmują, ludzie zatwierdzili przy zamrożeniu (D-023) i obowiązują tak samo jak DEC: **[POZA DEC – zatwierdzone przy zamrożeniu (D-023)]** dotyczy całych sekcji 2–7. Do wersji dokumentu 1.0 ten znacznik brzmiał [PROPOZYCJA – poza DEC]; historia zmian zostawia dawną nazwę. Zasady, według których Consumer przyjmuje albo odrzuca listę, nie należą do formatu. Ludzie zatwierdzili je w D-022 (REQ-10, REQ-12): lista z samymi niepoprawnymi obiektami jest odrzucona, a obiekt dalej niż 200 m jest poza zasięgiem i nie jest błędem.

## 1. Skrót

Plik CSV. Jeden wiersz to jeden obiekt w jednej chwili. Kolejne wiersze z tym samym `time_ms` tworzą jedną ramkę, czyli jedną ObjectList. Ramki są co 50 ms (`kCyclePeriodMs`, DEC-10).

**Przykład** (wymyślony, nie z danych pomiarowych; poprawny według tego dokumentu):

```text
# fcw_scenario_version: 1
# cycle_period_ms: 50
# row_count: 8
# source: synthetic, example for model/scenario_format.md
time_ms,id,distance_m,rel_speed_mps,quality_pct
0,1,40.0,-10.0,90
50,1,39.5,-10.0,90
50,2,60.0,2.0,80
100,,,,
150,1,nan,-10.0,90
150,2,38.0,-inf,90
200,1,25.0,-10.0,90
250,1,250.0,-10.0,90
```

Co z niego wynika według wymagań:

| `time_ms` | Zawartość | Wynik |
|---|---|---|
| 0 | TTC 4,0 s | `kPreliminary` (REQ-05, granica włącznie) |
| 50 | obiekt 1: TTC 3,95 s; obiekt 2 się oddala | `kPreliminary`, obiekt 1 |
| 100 | pusta lista | `kNone` (REQ-09) |
| 150 | oba obiekty niepoprawne | lista odrzucona, poziom bez zmian (REQ-12) |
| 200 | TTC 2,5 s | `kCollision` |
| 250 | jedyny obiekt jest poza zasięgiem (250 m) | lista przyjęta, jak pusta: `kNone` (REQ-09, REQ-10, REQ-12) |

## 2. Plik

- Rozszerzenie `.csv`, kodowanie UTF-8 bez BOM, koniec wiersza LF. Znak CR jest błędem.
- Ostatni wiersz też kończy się znakiem LF. Pozwala to wykryć plik ucięty w połowie wiersza.
- Kolejność: wiersze nagłówka (`# klucz: wartość`), wiersz nazw kolumn, wiersze danych.
- Puste wiersze i komentarze między wierszami danych są błędem.
- Separator to przecinek, bez spacji. Separator dziesiętny to kropka. Bez cudzysłowów.

### 2.1 Nagłówek

| Klucz | Wymagany | Wartość |
|---|---|---|
| `fcw_scenario_version` | tak, jako pierwszy wiersz | `1`; inna wartość = błąd |
| `cycle_period_ms` | tak | `50`; inna wartość = błąd. Chroni przed plikiem przygotowanym dla innego cyklu |
| `row_count` | tak | liczba wierszy danych; niezgodność = błąd. Wykrywa plik ucięty między wierszami |
| `source` | tak | skąd są dane |
| `license` | dla danych pochodnych | nazwa i adres licencji |
| `transform` | dla danych pochodnych | jak przetworzono dane |

Nieznany albo powtórzony klucz jest błędem. Provider sprawdza obecność `source`, a `license` i `transform` sprawdza Data engineer, bo Provider nie wie, czy dane są pochodne.

### 2.2 Kolumny

Wiersz nazw kolumn musi brzmieć dokładnie tak: `time_ms,id,distance_m,rel_speed_mps,quality_pct`.

| Kolumna | Jednostka | Zapis | Pole ObjectList |
|---|---|---|---|
| `time_ms` | ms od początku scenariusza | liczba całkowita ≥ 0 | – (tylko plik i logi, DEC-09) |
| `id` | – | liczba całkowita 0–4294967295 | `id` |
| `distance_m` | m | liczba rzeczywista, sekcja 4 | `distance_m` |
| `rel_speed_mps` | m/s, ujemna = zbliżanie (DEC-01) | liczba rzeczywista, sekcja 4 | `rel_speed_mps` |
| `quality_pct` | % | liczba całkowita 0–255 | `quality_pct` |

Zakresy `id` i `quality_pct` to zakresy typów z kontraktu. Wartość 101 w `quality_pct` jest więc poprawna składniowo, a dopiero Consumer uznaje obiekt za niepoprawny (REQ-11). Tak samo odległość ujemna. Odległość ponad 200 m też jest poprawna składniowo; Consumer uznaje taki obiekt za będący poza zasięgiem, a nie za błędny (REQ-10).

## 3. Czas i ramki

- Ramka `k` (od 0) ma `time_ms = k × 50`. Pierwsza ramka ma `time_ms = 0`. Luka, cofnięcie albo inny krok to błąd.
- Wiersze jednej ramki stoją obok siebie. Kolejność obiektów w liście jest taka jak w pliku.
- **Wiele obiektów:** kilka wierszy z tym samym `time_ms`. Format nie ogranicza ich liczby: 33 obiekty to poprawny plik, bo potrzebuje go test REQ-12. `id` może się powtarzać.
- **Pusta lista:** jeden wiersz z samym `time_ms` i czterema pustymi polami, np. `100,,,,`. W tej ramce nie może być innych wierszy. Wiersz z częścią pustych pól jest błędem.
- **Przerwa w danych:** plik nie może jej zawierać. Przerwę uzyskuje się przez koniec scenariusza (REQ-27) albo przez kolejne ramki z samymi niepoprawnymi obiektami (REQ-12). Obiekty poza zasięgiem się do tego nie nadają: wystarczy jeden, żeby lista była przyjęta.
- Plik musi mieć co najmniej jedną ramkę.
- `timestamp_ns` nie występuje w pliku. Provider wstawia czas wysłania (DEC-09), dlatego powtórzony lub cofnięty `timestamp_ns` (REQ-12) testuje tylko test jednostkowy.

## 4. Liczby rzeczywiste, NaN i nieskończoność

Dozwolone zapisy w `distance_m` i `rel_speed_mps`:

| Zapis | Przykład |
|---|---|
| `-?cyfry(.cyfry)?([eE][+-]?cyfry)?` | `40.0`, `-0.0`, `1e-05` |
| dokładnie `nan` | `nan` |
| dokładnie `inf` albo `-inf` | `-inf` |

Wszystko inne (`NaN`, `+1.0`, `.5`, `0x1p3`, `-nan`) jest błędem składni. Te zapisy odpowiadają temu, co daje `repr()` w Pythonie.

**Czy format zachowuje bity?**

| Wartość | Bity zachowane | Co porównuje test REQ-13 |
|---|---|---|
| skończona, także `-0.0` i subnormalna | **tak**, jeśli zapis pochodzi z `repr()` albo ma 17 cyfr znaczących | bity `double` |
| `inf`, `-inf` | **tak** | bity `double` |
| `nan` | **nie** | tylko to, że odebrana wartość jest NaN |

Plik zapisuje samo „NaN”, bez znaku i dodatkowych bitów. Provider wstawia wtedy zwykły (cichy) NaN. Transport przenosi bity NaN bez zmian (F0-06), ale plik ich nie określa, więc porównywanie bitów nie miałoby podstawy. Dla FCW nie ma to znaczenia: każdy NaN jest niepoprawny (REQ-10).

Liczba zbyt duża dla `double`, np. `1e999`, jest błędem, a nie nieskończonością.

Wskazówka dla Developera: `std::stod` odpada, bo rzuca wyjątki (REQ-17). `std::strtod` ustawia `ERANGE` także dla niektórych bardzo małych liczb, więc o przepełnieniu świadczy wynik nieskończony, a nie sam `ERANGE`. Zapis trzeba sprawdzić przed konwersją, bo `strtod` przyjmuje też zapisy tu zabronione.

## 5. Błędy i koniec pliku

Provider czyta i sprawdza **cały plik przed `OfferService()`**.

| Sytuacja | Zachowanie |
|---|---|
| nie da się otworzyć pliku | wpis Error ze ścieżką, `EXIT_FAILURE` |
| błąd w dowolnym wierszu albo w nagłówku | cały plik odrzucony, wpis Error z numerem wiersza i powodem, `EXIT_FAILURE`, **żadna lista nie jest publikowana** (REQ-13, REQ-27) |
| wartość poprawna składniowo, ale zła dla FCW (NaN, −5 m, jakość 101) albo poza zasięgiem (250 m) | publikowana bez zmian (REQ-13) |
| koniec pliku po poprawnej ramce | Provider przestaje publikować, dalej oferuje usługę, wpis Info „koniec scenariusza” (DEC-17) |

Wiersze liczymy od 1, razem z nagłówkiem. Zgłaszany jest pierwszy błąd w pliku. Kody błędów: `docs/architecture.md`, sekcja 2.2.

Nie pomijamy pojedynczych błędnych wierszy: test na po cichu skróconych danych mógłby przejść bez powodu.

## 6. Oczekiwane wyniki

Oczekiwane wyniki są w osobnym pliku `<nazwa>.expected.csv`. Provider go nie czyta. Data engineer liczy go z wymagań, nie z kodu (AGENTS.md).

Kolumny: `time_ms,list,level,object_id,ttc_s`, jeden wiersz na ramkę.

| Kolumna | Wartości |
|---|---|
| `list` | `ok` albo `rejected` (REQ-12); lista z obiektem poza zasięgiem to `ok`, jeśli nie ma za dużo obiektów |
| `level` | `kNone`, `kPreliminary`, `kCollision`, `kUnavailable`, `any` |
| `object_id` | `id` najgroźniejszego obiektu albo puste |
| `ttc_s` | liczba w sekundach; `no_ttc`, gdy lista jest przyjęta, ale nie ma najgroźniejszego obiektu (REQ-08); puste, gdy lista jest odrzucona |

**Przykład** do scenariusza z sekcji 1:

```text
time_ms,list,level,object_id,ttc_s
0,ok,kPreliminary,1,4.0
50,ok,kPreliminary,1,3.95
100,ok,kNone,,no_ttc
150,rejected,kNone,,
200,ok,kCollision,1,2.5
250,ok,kNone,,no_ttc
```

`level` to poziom po przetworzeniu tej ramki. Lista odrzucona nie zmienia poziomu (REQ-12).

**Kiedy `any`.** Gdy kilka ramek z rzędu jest odrzuconych, degradacja zaczyna się między 150 a 200 ms po ostatniej przyjętej liście (REQ-14: `kDataTimeoutMs`, potem najwyżej `kCyclePeriodMs`). Trzecia i czwarta odrzucona ramka przypadają dokładnie na te granice, więc na prawdziwej maszynie poziom może być jeszcze stary albo już `kUnavailable`. Plik podaje tam `any`, a test tych ramek nie porównuje. Od piątej odrzuconej ramki obowiązuje `kUnavailable`. Czas wejścia w degradację sprawdza osobny test REQ-14.

Po wyjściu z degradacji poziom poprzedni to `kNone` (REQ-07, REQ-15).

## 7. Dane Open ACC

Źródło i licencja: `tools/scenario_gen/open_acc_report.md`. Surowe dane zostają poza repo (D-004, D-016). Plik scenariusza z tych danych jest danymi pochodnymi, więc `source`, `license` i `transform` są obowiązkowe.

### 7.1 Odwzorowanie kolumn

Dla sąsiedniej pary pojazdów `i` (lider) i `i+1` (pojazd z FCW):

| Kolumna | Wzór | Uwaga |
|---|---|---|
| `distance_m` | `IVS{i}` | odstęp między zderzakami policzony przez JRC |
| `rel_speed_mps` | `Speed{i} − Speed{i+1}` | ujemna = zbliżanie (DEC-01) |
| `id` | `1` | jeden obiekt przed pojazdem |
| `quality_pct` | `100` | Open ACC nie ma jakości, więc to wartość przyjęta, a nie zmierzona; trzeba to zapisać w `transform` |

TTC nie jest kolumną scenariusza. Występuje tylko w oczekiwanych wynikach:

| Sytuacja | `ttc_s` | Podstawa |
|---|---|---|
| zbliżanie szybsze niż 0,1 m/s | `distance_m / (−rel_speed_mps)` | REQ-01 |
| równa prędkość | `no_ttc` | REQ-02 |
| oddalanie | `no_ttc` | REQ-02 |
| zbliżanie najwyżej 0,1 m/s | `no_ttc` | REQ-02, DEC-05 |

Ostatni przypadek usuwa TTC rzędu setek tysięcy sekund, które wychodzą przy prawie równych prędkościach.

### 7.2 Próbki co 0,1 s a cykl 50 ms

Ustalenie (zatwierdzone przy zamrożeniu, D-023): **interpolacja liniowa w generatorze**. Każda oryginalna próbka zostaje bez zmian, a pomiędzy dwie sąsiednie trafia ich średnia, osobno dla `distance_m` i `rel_speed_mps`. Z N próbek powstaje 2N − 1 ramek.

| Sposób | Zalety | Wady |
|---|---|---|
| **interpolacja liniowa** | scenariusz trwa tyle co nagranie; wartości zmieniają się płynnie | co druga ramka jest wyliczona, a nie zmierzona |
| powtórzenie każdej próbki | same wartości z danych | schodki: odległość stoi, a potem skacze |
| odtwarzanie próbek co 50 ms bez zmian | najprostsze | ruch dwa razy szybszy niż w nagraniu, niezgodny z prędkością względną |

**Błąd interpolacji [ANALIZA]:** dla odległości najwyżej `a × h² / 8`, gdzie `h` = 0,1 s, a `a` = względne przyspieszenie. Dla założonych 10 m/s² (bardzo mocne hamowanie) to 0,0125 m.

JRC też interpolowało część tych danych, więc nawet oryginalne próbki nie są surowym pomiarem (`open_acc_report.md`).

### 7.3 Wybór odcinka

- Odcinek musi mieć stały krok 0,1 s. Przez lukę w czasie nie interpolujemy: odcinek trzeba tam podzielić.
- `Time` z danych przeliczamy na `time_ms` od zera.
- **Górna granica 200 m: bez niej** (zatwierdzone przy zamrożeniu, D-023). Po D-022 obiekt dalej niż 200 m nie psuje scenariusza: lista jest przyjęta, a wynik jest jak dla pustej listy. Odcinka nie trzeba więc przycinać, a przejście przez 200 m jest dobrym testem REQ-10 na prawdziwych danych. Wartości ponad 200 m zostają w pliku bez zmian, a oczekiwany wynik to `object_id` puste i `no_ttc`. Odcinki, które w całości leżą dalej niż 200 m, pomijamy, bo niczego więcej nie sprawdzają. Alternatywa: zostawić 0–200 m; jest prostsza, ale niepotrzebnie odrzuca dane.
- **Dolna granica zostaje:** odcinek nie może zawierać ujemnej odległości. W części plików Open ACC takie wartości są (`open_acc_report.md`), a przy jednym obiekcie każda oznacza odrzuconą listę (REQ-12).
- Brakujących wartości nie zamieniamy na `nan`. Wartości niepoprawne testują osobne scenariusze syntetyczne.

## 8. Historia zmian

| Wersja | Data | Zmiana |
|---|---|---|
| 0.1 | 2026-12-15 | Pierwszy szkic (F1-04), format w wersji 1. Nie zamrożony |
| 0.2 | 2026-12-15 | F1-04a: liczenie wierszy i odnośnik do kodów błędów; wskazane miejsca zależne od otwartej reguły REQ-12. Format bez zmian, nadal wersja 1. Nie zamrożony |
| 0.3 | 2026-12-15 | F1-04b, decyzja D-022: obiekt dalej niż 200 m jest poza zasięgiem, nie błędem; nowa ramka 250 ms w przykładzie (sekcje 1 i 6); w 7.3 propozycja rezygnacji z górnej granicy 200 m. Format bez zmian, nadal wersja 1. Nie zamrożony |
| 0.4 | 2026-12-15 | F1-08: znacznik [PROPOZYCJA – poza DEC] obejmuje też sekcję 6 (plik oczekiwanych wyników), tak jak lista w `docs/architecture.md`, sekcja 10. Format bez zmian, nadal wersja 1. Nie zamrożony |
| 1.0 | 2026-12-16 | Zamrożenie (F1-11, D-023): wersja dokumentu 1.0, status ZAMROŻONE w nagłówku, wiersz „Zatwierdzenia”. Format bez zmian, nadal wersja 1 |
| 1.0.1 | 2026-12-16 | Tylko opisy (F2-14, zgoda ludzi D-033). AUD-11: znacznik [PROPOZYCJA – poza DEC] zmieniony na [POZA DEC – zatwierdzone przy zamrożeniu (D-023)] w nagłówku i w zdaniu o sekcjach 2–7 („propozycja do przeglądu” skreślona); w 7.2 „Rekomendacja” i w 7.3 „propozycja” zastąpione ustaleniem zatwierdzonym przy zamrożeniu (D-023). Format bez zmian, nadal wersja 1 |

Zmiana reguł składni lub znaczenia kolumn po zamrożeniu = nowy numer `fcw_scenario_version`, za zgodą ludzi.
