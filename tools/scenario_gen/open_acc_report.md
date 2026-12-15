# Open ACC · rozpoznanie F0-03

Open ACC zawiera gotowy odstęp między zderzakami kolejnych pojazdów w kolumnie. Pliki Casale pozwalają wybrać zarówno spokojne odcinki jazdy za liderem, jak i odcinki ze znacznie krótszym czasem do kolizji.

## Źródło i wielkość wydania

**Cytowanie JRC:** European Commission, Joint Research Centre (2020): *Open ACC Database*. [Dataset], DOI `10.2905/JRC.KMH3D00`, PID `http://data.europa.eu/89h/9702c950-c80f-4d2f-982f-44d06ea0009f`. Rekord dystrybucji JRC jest w wersji **5.0.0**. Pole `metadata.rights` w metadanych dystrybucji podaje **CC BY 4.0**. W metadanych plików pochodnych należy podać źródło, odnośnik do licencji i opisać przekształcenia. [Katalog JRC](https://doi.org/10.2905/JRC.KMH3D00), [dystrybucja](https://research-data.ec.europa.eu/records/6d3ph-ha394), [metadane JSON](https://research-data.ec.europa.eu/api/records/6d3ph-ha394), [licencja](https://creativecommons.org/licenses/by/4.0/).

Rozmiary to wartości `size` z katalogu plików JRC. Łącznie **870 782 059 B** (870,8 MB), czyli poniżej progu 5 GB.

| Kampania | Archiwum | Rozmiar (B) | CSV z pomiarami |
|---|---|---:|---:|
| AstaZero | `open_acc_database_astazero.zip` | 100 489 003 | 10 |
| Casale | `open_acc_database_casale.zip` | 11 782 841 | 9 |
| Cherasco | `open_acc_database_cherasco.zip` | 69 941 472 | 11 |
| JRC Low Speed | `open_acc_database_jrc_low_speed.zip` | 21 554 807 | 24 |
| One Vehicle Multiple Drivers on Road | `open_acc_database_one_vehicle_multiple_drivers_on_road_campaign.zip` | 345 132 287 | 438 |
| Vicolungo | `open_acc_database_vicolungo.zip` | 76 336 617 | 12 |
| ZalaZONE | `open_acc_database_zalazone.zip` | 245 545 032 | 73 |

Archiwa zapisujemy w `~/OpenBot/Shared/fcw_data/open_acc/`. Poniższe polecenia uruchomiono z katalogu głównego repozytorium FCW.

```bash
python3 tools/scenario_gen/download_open_acc.py --help
python3 tools/scenario_gen/download_open_acc.py --list
python3 tools/scenario_gen/download_open_acc.py \
  --output-dir ~/OpenBot/Shared/fcw_data/open_acc \
  --file open_acc_database_casale.zip
```

```text
Open ACC 5.0.0, razem: 870782059 B
Pobrano open_acc_database_casale.zip (11782841 B, md5:a28966a3fe9471caad396f11cad95ab2)
```

Opcja `--all` pobiera całe wydanie. Powtórzenie `--file` wybiera kilka archiwów. Skrypt porównuje istniejący plik z rozmiarem i sumą kontrolną JRC, jeśli jest dostępna. Udostępnia nowe archiwum pod docelową nazwą po weryfikacji.

**Wynik pobrania.** W katalogu docelowym jest **7 z 7 archiwów** o łącznym rozmiarze **870 782 059 B**. Polecenie `python3 tools/scenario_gen/download_open_acc.py --all` potwierdziło zgodność rozmiarów i MD5 wszystkich siedmiu archiwów i wypisało dla każdego `Już jest`. Polecenie `git status --short --untracked-files=all` nie wykazało surowych danych w repozytorium.

## Porównanie kampanii

Z katalogu JRC odczytano nagłówek i początkowe próbki po jednym CSV z każdej kampanii. W tabeli krok to mediana różnic `Time` z tych próbek, zaokrąglona do 0,1 s. Pełne zakresy i zliczenia braków poniżej dotyczą Casale.

| Kampania | Sprawdzony plik | Pojazdy w próbce | Pola istotne dla FCW | Częstotliwość (Hz) |
|---|---|---:|---|---:|
| AstaZero | `ASta_040719_platoon10.csv` | 5 | `Speed1…5`, `IVS1…4`, `Driver1…5` | 10 |
| Casale | `part6.csv` | 2 | `Speed1…2`, `IVS1`, `Driver2` | 10 |
| Cherasco | `Cher-JRC_240918_rec1_part1_highway.csv` | 3 | `Speed1…3`, `IVS1…2`, `Driver1…3` | 10 |
| JRC Low Speed | `part1.csv` | 2 | `Speed1…2`, `IVS1`, brak `Driver` w tym pliku | 10 |
| One Vehicle Multiple Drivers on Road | `D10_part5.csv` | 1 | `Time,Speed,Engine Speed,Gear` | 10 |
| Vicolungo | `JRC-VC_260219_part2.csv` | 5 | `Speed1…5`, `IVS1…4`, `Driver1…5` oraz składowe `VE/VN/VU` | 10 |
| ZalaZONE | `dynamic_part1.csv` | 6 | `Speed1…6`, `IVS1…5`, brak `Driver` w tym pliku | 10 |

Przykładowy odczyt początku pliku z oficjalnego podglądu JRC.

```bash
python3 - <<'PY'
import csv
from itertools import islice, pairwise
from statistics import median
from urllib.request import urlopen

url = ("https://research-data.ec.europa.eu/api/records/6d3ph-ha394/files/"
       "open_acc_database_cherasco.zip/container/Cher-JRC_240918_rec1_part1_highway.csv")
with urlopen(url, timeout=30) as stream:
    rows = csv.reader(line.decode("utf-8-sig") for line in stream)
    header = next(row for row in rows if row and row[0] == "Time")
    times = [float(row[0]) for row in islice(rows, 20)]
print(",".join(header))
print(round(median(after - before for before, after in pairwise(times)), 6))
PY
```

```text
Time,Speed1,Lat1,Lon1,E1,N1,Speed2,Lat2,Lon2,E2,N2,Speed3,Lat3,Lon3,E3,N3,IVS1,IVS2,Driver1,Driver2,Driver3
0.1
```

- **AstaZero.** W `ASta_040719_platoon10.csv` kolejność to Audi A8 → Audi A6 → BMW X5 → Mercedes A-Class → Tesla Model 3. Pierwsze IVS, po zaokrągleniu, to kolejno 5,122, 4,397, 4,671 i 2,933 m. Notatka przypisuje je do czterech sąsiednich par. JRC zmniejszyło częstotliwość pomiarów OxTS z ponad 100 Hz do 10 Hz. [Notatka AstaZero](https://research-data.ec.europa.eu/api/records/6d3ph-ha394/files/open_acc_database_astazero.zip/container/AstaZero_notes.txt).
- **Cherasco i Vicolungo.** JRC interpolowało pomiary drogowe z około 3–5 Hz do 10 Hz. Dokumentacja wskazuje konkretne pliki z ujemnymi IVS. [Notatka Cherasco](https://research-data.ec.europa.eu/api/records/6d3ph-ha394/files/open_acc_database_cherasco.zip/container/Cherasco_notes.txt), [notatka Vicolungo](https://research-data.ec.europa.eu/api/records/6d3ph-ha394/files/open_acc_database_vicolungo.zip/container/Vicolungo_notes.txt).
- **JRC Low Speed.** W notatce opisano częściowe braki pomiarów i interpolację luk do 1 s. Pole `Driver` zależy od pokrycia OBD. W `part1.csv` wiersz metadanych `ACC` ma pustą wartość. [Notatka JRC Low Speed](https://research-data.ec.europa.eu/api/records/6d3ph-ha394/files/open_acc_database_jrc_low_speed.zip/container/JRC_tests_notes.txt).
- **One Vehicle Multiple Drivers on Road.** Jeden samochód prowadzony ręcznie przez różnych kierowców. Same prędkość ego, obroty silnika (obr./min) i bieg nie pozwalają wyznaczyć pary. [Notatka kampanii](https://research-data.ec.europa.eu/api/records/6d3ph-ha394/files/open_acc_database_one_vehicle_multiple_drivers_on_road_campaign.zip/container/One_vehicle_multiple_drivers_on_road_campaign.txt).
- **ZalaZONE.** JRC ostrzega, że pozycja w `Vehicle_order` może być zachowana mimo braku danych pojazdu, np. braku `Speed2`, a w niektórych plikach IVS jest ujemne. Gdy brakuje pojazdu na pozycji `i`, pominąć pary wymagające jego danych i zachować oryginalną numerację pozostałych. [Notatka ZalaZONE](https://research-data.ec.europa.eu/api/records/6d3ph-ha394/files/open_acc_database_zalazone.zip/container/Zala_notes.txt).

### Integralność plików ZIP

`md5sum ~/OpenBot/Shared/fcw_data/open_acc/open_acc_database_astazero.zip` dało `ae59ffba3f7b900fd28dbc9cab811417`, zgodnie z JRC. `unzip -t` zgłosiło błędne CRC (wewnętrzną sumę kontrolną ZIP) w dwóch plikach opublikowanego archiwum. W odczycie tych plików występują też uszkodzone wartości liczbowe. Osiem pozostałych plików trajektorii i oba pliki pomocnicze przeszły kontrolę CRC.

```text
ASta_040719_platoon3.csv   bad CRC 9a6ae9d2  (should be bcc0620c)
ASta_040719_platoon7.csv   bad CRC 4e3eb5ed  (should be a42c01d4)
```

W ośmiu poprawnych plikach pomiarowych wszystkie kroki czasu to 0,1 s z tolerancją 1 µs. W `Speed*` i `IVS*` nie znaleziono pustych pól, NaN ani nieskończoności. Wszystkie IVS w tej części pomiarów są dodatnie. Do przetwarzania dopuszczać osobno zweryfikowane pliki wewnątrz ZIP. Dwa uszkodzone pliki wykluczyć.

Archiwum Cherasco też ma MD5 zgodne z JRC (`cddcbf045651f1c7be2ec0ed2a68dca4`). Kontrola `unzip -tq` wykazała błąd CRC w `JRC-Cher_240918_rec1_part2_highway.csv` (`367c664c` zamiast `e0ceb342`). Casale, JRC Low Speed, One Vehicle Multiple Drivers on Road, Vicolungo i ZalaZONE przeszły tę kontrolę w całości.

## Zawartość Casale

Kampania odbyła się 27.10.2020 na drogach publicznych między Ispra i Casale Monferrato. JRC usunęło fragmenty przy bramkach i w tunelach, a próbki sprowadziło do 10 Hz za pomocą interpolacji splajnami sześciennymi. Źródła pomiarów to GNSS Ublox 9 oraz OBD, czyli dane diagnostyczne pojazdu. [Notatka kampanii](https://research-data.ec.europa.eu/api/records/6d3ph-ha394/files/open_acc_database_casale.zip/container/Casale_notes.txt).

| Plik w ZIP | Rozmiar bez kompresji (B) | Wiersze pomiarów | Krok czasu (s) |
|---|---:|---:|---:|
| `Casale_notes.txt` | 2 167 | — | — |
| `Veh_specifications.csv` | 237 | — | — |
| `part3.csv` | 675 781 | 2 530 | 0,1 |
| `part4.csv` | 304 950 | 1 151 | 0,1 |
| `part5.csv` | 280 178 | 1 051 | 0,1 |
| `part6.csv` | 4 009 880 | 15 061 | 0,1 |
| `part7.csv` | 4 055 840 | 15 230 | 0,1 |
| `part8.csv` | 266 595 | 1 001 | 0,1 |
| `part9.csv` | 411 616 | 1 551 | 0,1 |
| `part10.csv` | 900 973 | 3 371 | 0,1 |
| `part11.csv` | 873 524 | 3 261 | 0,1 |

Sprawdzono każdy krok wewnątrz pliku z tolerancją 1 µs. Wszystkie **44 207** wierszy pomiarów miały po 15 pól. W kolumnach liczbowych było **0 pustych pól, 0 NaN i 0 nieskończoności**. W `Driver2` wszystkie wiersze miały wartość `ACC`. Każdy plik opisuje osobny przedział czasu. Między przejazdami są luki.

### Nagłówek odczytany z pliku

```bash
python3 - <<'PY'
from itertools import islice
from pathlib import Path
from zipfile import ZipFile

path = Path.home() / "OpenBot/Shared/fcw_data/open_acc/open_acc_database_casale.zip"
with ZipFile(path) as archive, archive.open("part6.csv") as stream:
    for line in islice(stream, 6):
        print(line.decode("utf-8-sig").strip())
PY
```

```text
Date,27,10,2020
Vehicle_order,Rexton,Hyundai
Number_of_vehicles,2
ACC,1
Distance_setting,min
Time,Speed1,Lat1,Lon1,E1,N1,Speed2,Lat2,Lon2,Alt2,E2,N2,U2,IVS1,Driver2
```

Pięć pierwszych wierszy to metadane odcinka o zmiennej liczbie pól. Wiersz zaczynający się od `Time` jest nagłówkiem pomiarów. `Vehicle_order` podaje kolejność od przodu, a sufiks kolumny wskazuje pozycję pojazdu w pliku, licząc od 1. `Vehicle_order,Rexton,Hyundai` oznacza więc prowadzącego SsangYong Rexton i jadącego za nim Hyundai Nexo. `Distance_setting,min` to ustawienie odstępu w ACC. Wg notatki `ACC` w nagłówku opisuje tryb odcinka (`0` ręczny, `1` ACC, `2` mieszany), a `Driver2` opisuje tryb naśladowcy dla danej próbki.

### Jednostki i zaobserwowane zakresy

Jednostki według `Casale_notes.txt` i tabeli 5 publikacji. Zakresy ze wszystkich dziewięciu plików Casale, zaokrąglone. `E/N/U` to współrzędne w lokalnym układzie o osiach wschód, północ i góra. Dla lidera w Casale brak kolumn `Alt1` i `U1` z powodu innego protokołu pomiaru. `VE/VN/VU` występują w opisie ogólnym publikacji jako składowe prędkości w m/s. W Casale dostępne są pola z poniższej tabeli. [Notatka kampanii](https://research-data.ec.europa.eu/api/records/6d3ph-ha394/files/open_acc_database_casale.zip/container/Casale_notes.txt), [publikacja metodyczna, tabela 5](https://doi.org/10.1016/j.trc.2021.103047).

| Kolumna | Znaczenie i jednostka | Zakres / wartości |
|---|---|---|
| `Time` | wspólny czas pojazdów (s) | 55 287,1 do 60 845,0 |
| `Speed1` | prędkość lidera (m/s) | 0,0005 do 40,104 |
| `Speed2` | prędkość naśladowcy (m/s) | 0,0010 do 41,208 |
| `Lat1`, `Lat2` | szerokość geograficzna (rad) | 0,788270–0,798824 / 0,788273–0,798825 |
| `Lon1`, `Lon2` | długość geograficzna (rad) | 0,146642–0,151506 / 0,146642–0,151506 |
| `E1`, `E2` | współrzędna wschodnia (m) | 0,51–21 693,65 / ok. 0–21 694,80 |
| `N1`, `N2` | współrzędna północna (m) | 306,22–67 543,58 / 325,19–67 556,37 |
| `Alt2` | wysokość naśladowcy (m) | 150,77 do 377,45 |
| `U2` | lokalna współrzędna pionowa (m) | −233,35 do 7,52 |
| `IVS1` | odstęp między zderzakami (m) | 1,463 do 137,721 |
| `Driver2` | tryb prowadzenia naśladowcy | `ACC` |

Pierwsze trzy próbki z `part6.csv`, z wybranymi kolumnami i zaokrągleniem.

| `Time` (s) | `Speed1` (m/s) | `Speed2` (m/s) | `IVS1` (m) | `Driver2` |
|---:|---:|---:|---:|---|
| 56 388,0 | 32,216 | 30,588 | 39,249 | ACC |
| 56 388,1 | 32,201 | 30,612 | 39,352 | ACC |
| 56 388,2 | 32,236 | 30,563 | 39,435 | ACC |

## Propozycja dla kontraktu Architekta

1. Dla każdej sąsiedniej pary w `Vehicle_order` pozycja `i` to lider, a `i+1` to naśladowca (pojazd z FCW). Dla danego wiersza czasu użyć `distance_m = IVS{i}`. JRC wyliczyło IVS z pozycji GNSS po korekcie do zderzaków. Dla Casale jest to `IVS1`.
2. Jeśli wariant pliku nie ma udokumentowanego IVS, odstęp można oszacować z różnicy pozycji podłużnych na wspólnym torze jazdy, z korektą od punktu pomiaru lidera do jego tylnego zderzaka oraz od punktu pomiaru naśladowcy do jego przedniego zderzaka. Gdy pozycje oznaczają środki pojazdów, korektą jest suma połówek ich długości. Gdy pozycje pochodzą z anten GNSS, potrzebne są ich rzeczywiste odsadzenia. Bez rozpoznania punktów odniesienia i zweryfikowanej geometrii para wymaga odrzucenia. Na łuku lub podczas zmiany pasa prosta odległość między punktami GNSS może być myląca.
3. `rel_speed_mps = Speed{i} - Speed{i+1}`. Wartość ujemna oznacza zbliżanie, dodatnia oddalanie, a zero równą prędkość. Dla skończonych danych, dodatniego odstępu i ujemnej prędkości względnej `TTC_s = distance_m / (-rel_speed_mps)`. TTC jest czasem do kolizji przy założeniu utrzymania bieżących prędkości. Dla równej prędkości i oddalania nie ma skończonego TTC. Sposób zapisu takiego przypadku oraz ewentualny próg dla prędkości bliskiej zera pozostają do ustalenia w kontrakcie.
4. Zachować identyfikator kampanii, plik, kolejność i przedział `Time`. W obrębie odcinka można użyć `time_s = Time - Time_początkowy`. Przed nadaniem wyniku oczekiwanego sprawdzić dodatni odstęp, skończone prędkości, ciągłość czasu i faktyczne pozostawanie w tym samym pasie lub torze ruchu.

## Statystyki pary w Casale

Rexton → Hyundai, cały `part6.csv`, 15 061 próbek.

| Miara | Wynik |
|---|---:|
| Min–maks odstępu | 17,042–92,330 m |
| Min–maks prędkości względnej | −3,529 do +3,615 m/s |
| Próbki ze zbliżaniem | 8 184 |
| Min / mediana / maks TTC przy zbliżaniu | 6,821 / 99,424 / 878 772,664 s |

Minimum TTC wypada przy `Time ≈ 57 383,2 s`, odstępie 22,899 m i prędkości względnej −3,357 m/s. Bardzo duże TTC wynika z dzielenia przez prędkość zbliżania bliską zera.

```bash
python3 - <<'PY'
import csv
from itertools import islice
from pathlib import Path
from statistics import median
from zipfile import ZipFile

path = Path.home() / "OpenBot/Shared/fcw_data/open_acc/open_acc_database_casale.zip"
with ZipFile(path) as archive, archive.open("part6.csv") as stream:
    rows = csv.DictReader(line.decode("utf-8-sig") for line in islice(stream, 5, None))
    pairs = [(float(row["IVS1"]), float(row["Speed1"]) - float(row["Speed2"]))
             for row in rows]
distances, relative_speeds = zip(*pairs)
ttc = [distance / -speed for distance, speed in pairs if distance > 0 and speed < 0]
print(len(pairs), round(min(distances), 3), round(max(distances), 3))
print(round(min(relative_speeds), 3), round(max(relative_speeds), 3))
print(len(ttc), *(round(value, 3) for value in (min(ttc), median(ttc), max(ttc))))
PY
```

```text
15061 17.042 92.33
-3.529 3.615
8184 6.821 99.424 878772.664
```

### Przydatność do testów negatywnych

Pierwsze 60 s pliku `part6.csv` to kandydat na test normalnej jazdy za liderem. Odcinek `[56 388, 56 448)` ma 600 próbek, odstęp 38,797–55,410 m i minimalny TTC 27,703 s. Wybór wymaga potwierdzenia ciągłości śledzenia tej samej pary i oceny względem zatwierdzonych wymagań FCW, w tym progów, histerezy i timeoutu. W `part11.csv` minimum TTC wynosi już około 1,642 s przy odstępie 1,810 m. Sama flaga ACC nie daje etykiety oczekiwanego ostrzeżenia.

Ograniczenia obejmują szum GNSS, różne czujniki i przetwarzanie między kampaniami oraz możliwe zmiany pasa i wjazdy innych aut na drogach publicznych. Źródło dostarcza trajektorie i tryb jazdy, więc oczekiwane poziomy ostrzeżeń trzeba wyprowadzić z wymagań FCW. Dane są materiałem do odtwarzania ruchu. Charakterystyki radaru, w tym utrata śledzenia, wymagają osobnych przypadków testowych. [Publikacja metodyczna, sekcje 3.1–3.2](https://doi.org/10.1016/j.trc.2021.103047).
