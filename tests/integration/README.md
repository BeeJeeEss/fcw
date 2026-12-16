# Próby integracyjne FCW na Machine1

Plan F3-02 według [kontraktu v1.1](../../docs/requirements.md),
[architektury](../../docs/architecture.md) i
[macierzy](../../docs/test-traceability.md). Wyniki zbieramy z prawdziwej pary
`radar_provider` i `fcw_consumer`. Na każdą próbę osobny katalog poza repo
z CSV, scenariuszem, wzorcem, logiem EMD i aplikacji, wersją buildu oraz
znacznikami czasu i poleceniami sterującymi. Fazę pomiarową zaczynamy po
potwierdzeniu odpowiednich subskrypcji. Dla próby od ramki 0 ustawiamy
opóźnienie Providera tak, by obie subskrypcje odbiorcy i subskrypcja
Consumera były gotowe przed pierwszym wysłaniem.

## Przebiegi bez sztucznego obciążenia

| Wymaganie | Stan i scenariusz | Pomiar i warunek zaliczenia |
|---|---|---|
| REQ-13, REQ-22 | `Running`, `invalid_objects.csv`, następnie `empty_list.csv`, `multi_object.csv` i `object_limit.csv` | Proxy odbiera event ObjectList. Dokładnie jedna lista na ramkę, wszystkie obiekty w tej samej kolejności, `id` i `quality_pct` równe, `timestamp_ns` rośnie. Bity skończonych `double` (w tym −0 i liczba podnormalna) oraz ±∞ zgodne z plikiem. Dla zapisu `nan` sprawdzamy, czy odebrano NaN, bo format nie określa jego pozostałych bitów. `sequence`. |
| REQ-13, REQ-27 | `Running`, niezgodny `invalid/invalid_header.csv` oraz osobna próba z nieistniejącym plikiem | Od pierwszej próby startu zero ObjectList, Error z powodem (dla wadliwego pliku także właściwy numer wiersza wg `invalid/index.csv`), wyjście `EXIT_FAILURE` przed `kRunning`. Jeśli EMD ponawia start, każde ponowienie spełnia te same warunki. `invalid`. Nieistniejącą ścieżkę musi dostać sam proces, bo walidacja ścieżki przez skrypt wdrożeniowy nie jest tym testem. |
| REQ-15 | Najpierw `ConsumerOnly`, potem `Running` z `startup.csv`; osobno `Running` z `degradation_recovery.csv` | Przed pierwszą przyjętą listą `kUnavailable/0`; pierwsza przyjęta lista przy starcie i po degradacji daje poziom ze wzorca w tym samym cyklu, ≤20 ms od wysłania. `sequence --startup --updates`. Na granicach 150 i 200 ms wzorzec `any` dopuszcza poprzedni poziom lub `kUnavailable` zgodnie z REQ-14 i D-025. |
| REQ-19 | `Running`, długi scenariusz opisany poniżej | Okno 60 s od pierwszego `timestamp_ns`. Liczymy różnice, których początek wpada w okno. Potrzeba scenariusza z ≥1201 nominalnymi ramkami i co najmniej jednej odebranej listy na końcu okna lub po nim. ≥99% różnic w przedziale 40–60 ms włącznie. `period`. |
| REQ-20 | `Running`, długi scenariusz do 32 obiektów na listę | Wszystkie listy wysłane w tym samym oknie 60 s mają być przyjęte. Od pola `timestamp_ns` do powrotu z pierwszego udanego `Update()` dla tego `source_timestamp_ns`. ≥99% cykli w ≤20 ms. `latency`. |
| REQ-21 | `Running`, długi scenariusz ze stałym poziomem; `ConsumerOnly`, bez danych przez co najmniej 10 s po ustaleniu subskrypcji | W każdym pełnym oknie 10 s wyciętego, ciągłego trybu co najmniej 190 notyfikacji, także przy powtarzającym się poziomie. Bez górnego limitu. Okno zaczyna się po pierwszej notyfikacji, poza odczytem stanu początkowego. `rate ... normal` i `rate ... degraded`. Osobne `sequence` sprawdza publikację z identyfikatorem każdej przyjętej ramki i szuka powiadomienia z poprzednim identyfikatorem w cyklu ramki odrzuconej. |
| REQ-24 | `ConsumerOnly`, a potem `Running`, scenariusze i wzorce repo (m.in. `startup.csv`, `hysteresis.csv`, `ccrs.csv`); osobno późny start w `Running` w długim odcinku stałego `kCollision` | Wartość początkowa: pierwszy notifier i `Get()` dają `kUnavailable/0`. Zgodność bieżących poziomów z wzorcem: `sequence`. Późny odbiorca po zadanym opóźnieniu dostaje tę samą bieżącą wartość z notyfikacji i `Get()` w przedziale stałego poziomu, przed następną zmianą. `late` na rekordach po `warning_subscribe`. Gdy notyfikacja i `Get` trafią w dwa kolejne cykle o tym samym poziomie, każdy może mieć inny poprawny czas źródłowy. Ustaw `--source-ns 0` dla próby stanu przed danymi. |
| REQ-25 | `Running`, 80 kolejnych ramek z jednym poprawnym obiektem dającym `kCollision` i jednym obiektem z ujemną odległością; osobno ten sam układ z błędnym obiektem co trzecią ramkę; osobno 200 ramek z poprawnym obiektem i dwoma poza zasięgiem (200,01 m i 5000 m), z dodatkowym obiektem NaN w ostatnich 10 | Ostrzeżenia tego samego rodzaju co najmniej 1 s od siebie, licząc od decyzji o wpisie: `przyjeto_ns` z wpisu „Publikacja” z `przyczyna=lista` tuż przed danym Warn (D-044). Znacznik czasu w logu ma rozdzielczość 1 ms i przy błędzie w każdej ramce nie rozstrzyga progu. Metoda nie obejmuje Warn o odrzuconej liście, bo `przyjeto_ns` jest wtedy z poprzedniej przyjętej. Od drugiej ramki, przy stałym poziomie, sprawdzić brak wpisów Info lub wyższych w każdym cyklu (poza Warn o błędnym obiekcie). Sprawdzić również wpisy eskalacji i timeoutu. Przy obiektach poza zasięgiem wszystkie listy przyjęte i zero Warn o obiektach do pierwszej ramki z NaN, a potem Warn z liczbą 1 (kontrola, że wpis byłby widoczny). |
| REQ-27, REQ-14 | `Running`, np. `ccrs.csv` zakończony przyjętą listą | Dokładnie N list w kolejności z pliku, zero następnych do końca obserwacji, jedno Info o końcu i usługa dostępna przy kontroli po końcu. `eof` plus `timeout`. |
| REQ-14 | `Running`, długi scenariusz, przejście do `ConsumerOnly` podczas publikacji; osobny pomiar po naturalnym końcu | Consumer emituje `kUnavailable` z czasem ostatniej przyjętej listy. Przejście do degradacji w 150–200 ms od **przyjęcia** tej listy przez Consumera. `timeout --source-ns` z ostatnim `timestamp_ns`. |

**Scenariusz do pomiarów i awarii.** Wygeneruj poza repo 1260 ramek od
0 do 62950 ms, krok 50 ms, po 32 obiekty w każdej. Obiekt `id=1` ma
odległość 25 m, pozostałe `id=2…32` mają 45 m, wszystkie mają prędkość
względną −10 m/s i jakość 100. Nagłówek formatu v1 ma
`row_count: 40320`; wzorzec na każdą ramkę to `time_ms,ok,kCollision,1,2.5`.
Inny wariant, z powtarzalną rampą odległości obiektu 1 od 25 do 26 m,
daje jednoznaczne odróżnienie pierwszej ramki od ramek otaczających
awarię Providera. Na długi przebieg awarii wydłuż scenariusz tak, by
nie skończył się przed ostatnią indukowaną awarią. `open_acc_normal.csv`
ma 1199 ramek i może służyć próbie porównawczej, ale sam nie wystarczy do
pomiaru pełnego okna z następną listą.

### REQ-28

Awarie wymuszamy po potwierdzonym `kRunning` obu aplikacji, przed końcem
długiego scenariusza. Zapisujemy czas wysłania sygnału oraz parę
aplikacja/PID. Początek limitu wymagania mierzymy od tego znacznika,
a przy pętli ze złym plikiem od końca poprzedniej próby z EMD. Nie liczymy
wznowień uruchamianych komendą operatora.

| Punkt | Stan i przypadek | Pomiar i warunek zaliczenia |
|---|---|---|
| 1 | `Running`, dla każdego procesu osobno SIGKILL, SIGSEGV, SIGABRT i zewnętrzny SIGTERM (8 przebiegów) | Nowy PID zgłasza `kRunning` ≤2000 ms od swojego sygnału. Partner zachowuje PID, bez wpisu końca ani startu. `restart ... single --app ... --signal ...`. |
| 2 | `Running`, awaria Providera, długi scenariusz z rozpoznawalną ramką 0; osobno awaria Consumera | Warn wejścia w degradację i `kUnavailable` 150–200 ms od ostatniej przyjętej listy (`timeout`). Po wznowieniu Providera oczekujemy ramki 0 oraz notyfikacji z poziomem tej ramki, ≤20 ms do powrotu z `Update()`, wraz z Warn o wyjściu z degradacji. `recovery ... radar_provider --updates`. Po wznowieniu Consumera sprawdzamy, czy działający wcześniej proxy znów dostaje notyfikacje. W powtórzeniu z wciąż działającym, lecz już milczącym Providerem (po EOF), dodatkowy odbiorca startuje po awarii i osobnym `Get()` odczytuje `kUnavailable/0` nowego Consumera przed nadejściem danych. `recovery ... fcw_consumer --peer-capture`. Przy próbie z ciągłym nadawaniem okno na ten odczyt może być krótsze niż ustanawianie subskrypcji. |
| 3 | `Running`, pięć awarii z rzędu Providera, osobno pięć Consumera, osobno pięć ściśle naprzemiennych | Następny sygnał po `kRunning` poprzedniego wznowienia. Każda awaria ma znacznik i nowy PID w ≤2000 ms, drugi proces podczas danej pojedynczej awarii pracuje dalej. `restart ... same` i `restart ... alternating`. |
| 4 | `Running`, oba sygnały w jednej operacji; osobny przebieg z drugim sygnałem po końcu pierwszego procesu i przed `kRunning` jego następcy | Każdy nowy PID w ≤2000 ms od sygnału dla własnego procesu. Zachowujemy osobne czasy dla obu sygnałów i dowód położenia drugiego sygnału w fazie wznowienia. `restart ... both` i `restart ... overlap`. |
| 5 | `Running`, plik z błędnym nagłówkiem przez ponad 15 s, potem `Off` | Zero list. Każda próba ma Error i `EXIT_FAILURE` przed `kRunning`. Kolejne starty ≥1000 ms od siebie i ≤2000 ms od końca poprzedniej próby. Po skutecznym `Off` (jeśli nadpisany, powtarzamy po wznowieniu) przez ≥5 s nie ma nowych startów. `invalid ... --retry`. Ograniczony przebieg sprawdza ciągłość ponawiania w obserwowanym przedziale. |
| 6 | Z `Running` osobno do `Off`, `ProviderOnly` i `ConsumerOnly`, ponad 1000 ms od ostatniej awarii | Każdy proces objęty żądaniem kończy się kodem 0 i ma zero nowych startów przez 5 s po osiągnięciu stanu i zakończeniu. `stop ... after STAN`. |
| 7 | Z `Running` osobno żądania `Off`, `ProviderOnly` (stop Consumera), `ConsumerOnly` (stop Providera) w pierwszej sekundzie po nieoczekiwanym końcu | Żądanie może zadziałać od razu albo zostać nadpisane przez `Running`; wtedy ponawiamy po `kRunning`. Żądany stan osiągnięty, zatrzymywane procesy nie wznawiają się przez 5 s. Z osobnych PID-ów/logów potwierdzamy, że proces pozostawiony przez wybrany stan dalej działa. `stop ... during STAN`. |
| Tryb pojedynczy | Osobno `ProviderOnly` i `ConsumerOnly`, awaria jedynego procesu FCW | Po nominowanym teście z jedną aplikacją oczekujemy `Running` i startu obu procesów. `restart ... solo` raportuje czas bez progu. Wynik dokumentujemy jako kontrolę zachowania opisanego poza zakresem REQ-28. |

### Przebiegi informacyjne pod obciążeniem

Powtórzyć okres, opóźnienie, oba tryby zliczania notyfikacji, zamykanie
obu aplikacji i wybrane awarie z REQ-28. Zarejestrować rodzaj i rozmiar
obciążenia, rozkład czasów (w tym min/maks i odsetek w progu), minima
notyfikacji, czasy powrotu i kody wyjść. Zestawić z wynikami bazowymi.
REQ-28 wyłącza obciążenie z zakresu, a pozostałe wymagania nie określają
warunków obciążenia ani osobnych progów dla tej serii.

## Pomiar opóźnienia i ograniczenia dowodu

Obliczenie `receive_ns - source_timestamp_ns` w sondzie obejmuje przekazanie
powiadomienia i oczekiwanie na odczyt z bufora. Handlery obu usług tylko
ustawiają znaczniki. Pętla odczytuje próbki po znaczniku i zeruje go przed
`GetNewSamples()`. Pusta kolejka sygnalizowana przez `kMaxSamplesReached`
oznacza brak danych w tej iteracji. Pozostałe błędy są zgłaszane.
Pętla budzi się co 2 ms, ale planista może ją opóźnić, a powiadomienie może
być dostępne już przed powrotem z `Update()`. Różnica ma nieznany błąd
względem końca REQ-20 i służy diagnostyce.

Do oceny REQ-20 potrzebujemy dwóch znaczników `ara::core::SteadyClock`
w Consumerze, bezpośrednio przed wywołaniem i bezpośrednio po powrocie
z `Update()`. Po pobraniu obu zapisujemy `source_timestamp_ns` i poziom.
Bierzemy pierwszy udany `Update()` z danym niezerowym znacznikiem. Czas
wysłania jest polem z ObjectList. Przy wspólnym zegarze na Machine1
wynik z timestampem po wywołaniu jest górnym ograniczeniem, a z
timestampem przed wywołaniem dolnym. Dla cyklu niepewność wynosi najwyżej
`update_return_ns - update_begin_ns` plus rozdzielczość zegara. Raport
podaje największą zmierzoną szerokość tego przedziału. Szerokość obejmuje
również możliwe wywłaszczenie wątku przy odczytach. Nie ustawiamy arbitralnego
marginesu. PASS wymaga ≥99% cykli z górnym końcem ≤20 ms, FAIL jest
rozstrzygnięty, gdy nawet zaliczenie wszystkich niepewnych cykli nie daje
99%, a pozostały wynik jest nierozstrzygnięty. Brak zapisu cyklu nie
powiększa licznika zaliczeń.

Po każdym `Update()` w pętli Consumer zapisuje jeden wpis Debug
`Publikacja` (D-041). Początkowe `Update()` ustawia `kUnavailable` z
`source_timestamp_ns = 0` przed `OfferService()` (REQ-24) i nie ma wpisu
`Publikacja` ani odpowiadającego wiersza w `updates.csv`. Wartość początkową
sprawdzamy przez `Get()` i pierwszą notyfikację w próbie bez danych, a
kolejność `Update()` i `OfferService()` przez przegląd kodu.
Do REQ-14 potrzebny jest również czas przyjęcia ostatniej poprawnej
listy po stronie Consumera. Wpływ zapisu śladu można określić przez porównanie
z przebiegiem bez śladu.

W ramce odrzuconej `source_timestamp_ns` się nie zmienia, a w degradacji
równolegle przychodzą notyfikacje okresowe. Po podaniu śladu
`sequence --updates updates.csv` dodatkowo wymaga udanego `Update()` z
przyczyną `odrzucona`, identyfikatorem tej ramki, właściwym poziomem i
czasem ostatniej zaakceptowanej listy. Bez śladu ten wariant ocenia jedynie
strumień powiadomień. Warianty D-025 testujemy na poziomie i czasie.

### Kolejność zdarzeń z różnych zegarów

`events.csv` z konwertera zachowuje czas ścienny jako ns od epoki UTC.
Progi dla czasów procesów liczymy wyłącznie między znacznikami tego samego
zegara. Log EMD podaje milisekundy, dlatego wynik tuż przy progu trzeba
interpretować z tą rozdzielczością. Progi dotyczące `Update()`, ramki i
degradacji korzystają z zegara monotonicznego.

Próby `eof`, `recovery` i `invalid` także porównują kolejność zdarzeń
z obu zegarów. `scripts/lib/fcw_clock.py` mierzy podczas przebiegu kolejno
MONOTONIC (`m1`), REALTIME (`r`) i MONOTONIC (`m2`). `clock.csv` podaje
najmniejsze `r − m2` i największe `r − m1` z próbek. Zakładamy ciągłą
pracę zegarów bez skoków pomiędzy próbkami. Dla czasu logu `T` i
przesunięcia `[lo, hi]` używamy przedziału `[T − hi, T + 999999 − lo]` w ns.
Szerokość uwzględnia pomiar przesunięcia i obcięcie znacznika logu do ms
(enkoder tekstowy CAPI). Jeśli zakres nie rozstrzyga kolejności, wynik to
`INCONCLUSIVE`.

Gdy koniec scenariusza wypada w tej samej milisekundzie co ostatnie
wysłanie, `eof` może potwierdzić tę kolejność przez wpis „Cykl, ramka”
po `Send` i późniejszy wpis „Koniec scenariusza” tego samego PID Providera.
Oba wpisy muszą mieć ten sam czas ścienny i numer ostatniej ramki.
Kontrola oferty przez sondę nadal musi przypadać po całym przedziale
czasu wpisu końca. `--event-clock steady` wybieramy tylko wtedy, gdy
`events.csv` powstał wprost z tego samego zegara co CSV sondy.

### Zawieszenie odbiorcy przy wykrywaniu usług (AUD-20)

Gdy `DriverWarning` i `ObjectList` zgłoszą się w odstępie kilku milisekund,
odbiorca może zawiesić się przy `StopFindService()`. W opisanym przebiegu log
pokazuje odstęp 4 ms. Odbiorca czeka jedno okrążenie pętli (2 ms,
`receiver.cc:39` i `:150–158`), a Consumer odczekuje 50 ms po zgłoszeniu
usługi (`apps/fcw_consumer/object_list_receiver.cc:34–37` i `:96–99`).

`capture.csv` zawiera wtedy tylko nagłówek i `capture_start`. Po `Exit Timeout`
platforma kończy odbiorcę sygnałem `SIGKILL`, a przebieg kończy się kodem 1.
Audyt F3 odnotował jeden przypadek na 91 przebiegów, poza przebiegami
dowodowymi. Dowód jest w katalogu `fcw_logs/f3/f3-13/proby/20261216T150940Z-Running-live-odbiorca-zawieszony/`.
**Jeśli przebieg zwróci kod 1, a `capture.csv` nie zawiera próbek, powtórz przebieg.**

Proponowana poprawka na później to odczekanie co najmniej 50 ms od ostatniej
zmiany listy uchwytów przed `StopFindService()`, tak jak w Consumerze.
Poprawkę odłożono, żeby nie obciążać Machine1 próbami potrzebnymi do jej
sprawdzenia (D-053).

## Pliki i komendy dla Integratora

- Cel i wykonywalny plik `fcw_test_receiver`, proponowany proces
  `fcw_test_receiver_process`. Projekt exe
  `/FcwTestReceiverApp/exe/fcw_test_receiver` znajduje się w
  [tests/integration/model](model/). CAPI generuje oba Proxy z
  udostępnionego modelu usług.
- Potrzebny manifest procesu z dwoma mapowaniami R-portów na Machine1.
  `fcw_test_receiver/receiver/object_list_RPort` → `RequiredObjectList`,
  `fcw_test_receiver/receiver/driver_warning_RPort` →
  `RequiredDriverWarning` z `/Fcw/SomeipInstances/`. Dodać oba
  uprawnienia do odczytu i oddzielny identyfikator logów w konfiguracji.
- Przekazać dokładne argumenty
  `--output /dev/shm/fcw_test/capture.csv --start-delay-ms 0`. Katalog nadrzędny
  ma istnieć i być zapisywalny przez proces odbiorcy; plik jest tworzony
  od nowa, więc każda próba i drugi odbiorca potrzebują osobnej ścieżki.
  Dla późnego startu argument opóźnia rozpoczęcie szukania usług od startu
  odbiorcy. Dobieramy go do potwierdzonego odcinka stałego poziomu.
- Odbiorca potrzebuje własnego sterowania stanem, niezależnego od
  `FcwGroup`. Ma pozostać uruchomiony podczas przejść
  `ConsumerOnly ↔ Running ↔ ProviderOnly`, wznowień i obserwacji po
  `Off`. Do odczytu nowego Consumera przy istniejącym proxy potrzeba
  dwóch niezależnych uruchomień sondy lub osobnego powtórzenia odczytu
  początkowego z zapisem drugiej sondy. Pliki dla polecenia `recovery ... --peer-capture` muszą pochodzić z tej samej próby. Bez zależności wykonania od pary
  FCW. Najpierw uruchamiamy sondę, potem wymagany stan pary. Dla kontroli
  końca scenariusza zatrzymujemy sondę, gdy Provider nadal oferuje usługę.
  Dla kontroli po `Off` zatrzymujemy sondę dopiero po oknie obserwacji.
- Po SIGTERM `capture_stop` kończy przedział odczytu próbek. Sonda
  zapisuje `object_available` albo `object_unavailable` według stanu
  subskrypcji ObjectList, jeśli ją wcześniej nawiązała, usuwa oba handlery,
  czeka 150 ms i wypisuje się z usług. Przy zamykaniu zatrzymuje szukanie
  każdej usługi, której nikt nie zgłosił. Wyszukiwania zgłoszonej usługi
  nie zatrzymuje (może się zakleszczyć).
  `capture_end` oznacza domknięcie zapisu po poprawnym czyszczeniu
  subskrypcji. Kod wyjścia 0 i brak wymuszonego kill nadal potwierdzamy z EMD.
- Build bez wdrażania, z C++14 i `-Werror`:

```bash
flock build/container.lock devcontainer exec --workspace-folder ~/merit/capi \
  bash -lc 'cd /workspaces/fcw && cmake -S tests/integration \
    -B build/capi-test-receiver -DCMAKE_TOOLCHAIN_FILE="$SDK_INST_DIR/toolchain/toolchain.cmake" \
    -DFCW_WERROR=ON && cmake --build build/capi-test-receiver \
    --target fcw_test_receiver -- -j2'
```

Włączenie celu i modelu testowego do wdrożenia Machine1, uruchomienie
procesu, eksport śladu i zachowanie dowodów należą do Integratora. Build
samodzielny nie wymaga zmian w `config/` ani `scripts/`.

Gotową konfigurację Machine1 uruchamia `fcw_probe_run.sh`. CSV sondy
jest kopiowany z `/dev/shm/fcw_test` po jej zatrzymaniu. Długi scenariusz
1260 ramek wymaga `--observe 66` dla pełnego zapisu. Użyj `--no-deploy`
w kolejnych przebiegach na tym samym buildzie.

```bash
flock build/container.lock scripts/fcw_probe_run.sh --scenario PLIK \
  --observe 66 --log-task f3-06 --evaluate
```

## Format danych i uruchomienie oceny

`capture.csv` ma kolumny
`kind,receive_ns,timestamp_ns,level,id,distance_bits,rel_speed_bits,quality_pct,object_count`.
Każdą listę reprezentuje rekord `object_list` z liczbą obiektów i zaraz
po nim dokładnie tyle rekordów `object` z tym samym czasem. Pola `double`
mają 16 cyfr szesnastkowych w porządku od najstarszego bitu. `warning` to
notyfikacja, `get` to odpowiedź GET. W obu `timestamp_ns` oznacza
`source_timestamp_ns`. Sonda zapisuje surowy poziom, również wartość
spoza zakresu. Dla HMI taki poziom oznacza `kUnavailable`. Raport
`late` podaje tę interpretację przy rozbieżności, a zgodność publikacji
Consumera weryfikuje po surowym poziomie. `receive_ns` to początek odczytu danej próbki
z bufora Proxy, przed zapisem do pliku. Zmiany stanu subskrypcji są osobnymi
wierszami, podobnie początek i koniec zapisu oraz końcowy stan
subskrypcji ObjectList. Jeśli `Get()` nie ma odpowiedzi w chwili nawiązania
subskrypcji, sonda wysyła je ponownie, bo pierwsze mogło trafić do
właśnie zabitego procesu. W pliku jest zawsze najwyżej jedno `get`.

Konwerter zapisuje pliki do istniejącego katalogu przebiegu, poza repo.
Przekaż rzeczywisty offset strefy logu i ciągły log od startu pary. Nie
łącz różnych uruchomień platformy w jeden plik.

```bash
python3 -B tests/integration/extract_logs.py ara_loader.log KATALOG_WYNIKU \
  --utc-offset +0000 --operator-events operator.csv
```

- `updates.csv` zawiera kolumny
  `source_timestamp_ns,update_begin_ns,update_return_ns,level,cause,list_timestamp_ns,last_accept_ns,result`.
  Dla REQ-20 liczą się udane wpisy z przyczyną `lista` i tym samym czasem
  źródła i wejścia. Konwerter zachowuje również aktualizacje nieudane.
- `timeout.csv` zawiera
  `source_timestamp_ns,last_accept_ns,update_begin_ns,update_return_ns`
  dla udanych przejść z przyczyną `timeout` i poziomem `kUnavailable`.
  Przy wielu przejściach wskaż oceniane wejście przez `timeout --source-ns`.
- `events.csv` ma kolumny `kind,ns,app,pid,value`. Konwerter wydobywa z EMD
  `start`, `running`, `exit` (kod albo nazwa sygnału) i `group` (osiągnięty
  stan). Z RADP wydobywa `frame_sent` i `eof` z numerem ramki oraz `error`
  scenariusza z numerem wiersza. Zachowuje kolejność wpisów o tym samym czasie.
  Z FCWC wydobywa `degraded` i `recovered`. Do numeru PID w wpisach aplikacji
  używa zarejestrowanego w EMD startu z tej samej sesji.
- `operator.csv` ma taką samą strukturę jak `events.csv`. Dostarcza go
  Integrator. `signal` to **czas wysłania** sygnału, nazwa aplikacji, PID i
  nazwa sygnału. EMD loguje koniec procesu, z którego nie można odzyskać
  chwili wysłania sygnału. `request` to żądanie operatora ze stanem w
  `value`, odróżniane od automatycznych żądań State Management.
  `observe` to czas końca potwierdzonej obserwacji po kontroli braku
  wznowień w ciągłym logu. W `request` i `observe` pola `app` i `pid`
  pozostają puste. Podaj czasy ścienne w ns od epoki UTC z tej samej Machine1.
  `restart` rozlicza zdarzenia sprzed `observe` i pomija późniejsze
  wyłączenie po próbie.
- `clock.csv` zawiera `offset_min_ns,offset_max_ns` w jednym wierszu
  z pomiaru na Machine1. `fcw_probe_eval.sh` przenosi go z katalogu
  przebiegu do `extract/` po konwersji logów. Ręczna konwersja bez
  pomiaru daje sam nagłówek, dlatego do oceny wskaż zmierzony plik.

```bash
python3 -B tests/integration/extract_logs_test.py -v
python3 -B tests/integration/evaluate_test.py -v
python3 -B tests/integration/evaluate.py sequence capture.csv scenario.csv scenario.expected.csv --updates updates.csv
python3 -B tests/integration/evaluate.py latency capture.csv scenario.csv scenario.expected.csv updates.csv
python3 -B tests/integration/evaluate.py eof capture.csv scenario.csv events.csv --clock-map clock.csv
python3 -B tests/integration/evaluate.py restart events.csv single --app radar_provider --signal SIGKILL
```

`PASS` ma kod 0, `FAIL` ma kod 1, brak rozstrzygającego dowodu lub niepełne
dane mają kod 2. `sequence` ocenia pola dostępne w obu usługach.
`object_id` i `ttc_s` ze wzorca nie należą do DriverWarning. Przy `rate`
podajemy czasy początku i końca w ns z jednego trybu pracy oraz wybieramy
okno po początkowej wartości fieldu. `late` wymaga udokumentowanej fazy
stabilnego poziomu. Kody i logi procesów trzeba zachować obok CSV.
