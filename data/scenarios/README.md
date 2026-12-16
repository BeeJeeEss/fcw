# Scenariusze testowe FCW

Każdy scenariusz CSV ma osobny plik `*.expected.csv` z wynikami po ramkach.
Niezgodne z formatem pliki i ich kody zawiera [indeks invalid](invalid/index.csv).
Ten komplet pokrywa dane wejściowe błędów treści dla REQ-13 i REQ-27.

| Scenariusz | Opis | Źródło | Parametry | Czas (s) | Wymagania |
|---|---|---|---|---:|---|
| [contract_example](contract_example.csv) | Przykład z sekcji 1 i 6 kontraktu | synthetic, example for model/scenario_format.md | 6 kolejnych ramek | 0.25 | REQ-01, REQ-04, REQ-05, REQ-08, REQ-09, REQ-10, REQ-12, REQ-13, REQ-27 |
| [ccrs](ccrs.csv) | Dojazd do stojącego pojazdu | synthetic, parametry z Euro NCAP AEB Car-to-Car Test Protocol v4.3.1, §4.1 i §8.2.2, https://cdn.euroncap.com/cars/assets/euro_ncap_aeb_c2c_test_protocol_v431_532926aad1.pdf | ego 60 km/h, cel 0 km/h, początkowy TTC 4 s | 3.95 | REQ-01, REQ-05, REQ-27 |
| [ccrm](ccrm.csv) | Dojazd do jadącego pojazdu | synthetic, parametry z Euro NCAP AEB Car-to-Car Test Protocol v4.3.1, §4.1 i §8.2.2, https://cdn.euroncap.com/cars/assets/euro_ncap_aeb_c2c_test_protocol_v431_532926aad1.pdf | ego 65 km/h, cel 20 km/h, początkowy TTC 4 s | 3.95 | REQ-01, REQ-05, REQ-27 |
| [ccrb](ccrb.csv) | Hamowanie pojazdu z przodu | synthetic, parametry z Euro NCAP AEB Car-to-Car Test Protocol v4.3.1, §4.1 i §8.2.2, https://cdn.euroncap.com/cars/assets/euro_ncap_aeb_c2c_test_protocol_v431_532926aad1.pdf | oba 50 km/h, 12 m, cel −6 m/s² od 1 s z własną rampą 0,5 s | 3.2 | REQ-01, REQ-02, REQ-05, REQ-27 |
| [cut_in](cut_in.csv) | Dołączenie nowego obiektu | synthetic, test wymagań FCW v1.0 | po 1 s, 18 m, −10 m/s | 2 | REQ-01, REQ-05, REQ-08, REQ-09 |
| [multi_object](multi_object.csv) | Wybór celu i oba rozstrzygnięcia remisu | synthetic, test wymagań FCW v1.0 | minimum TTC, potem odległość, potem id | 0.15 | REQ-01, REQ-08, REQ-10 |
| [hysteresis](hysteresis.csv) | Wejście, utrzymanie i zejście na obu progach | synthetic, test wymagań FCW v1.0 | TTC 5 → 4 → 4,25 → 4,5 → 4,51 → 3 → 3,4 → 3,5 → 3,6 → 4,51 s | 0.45 | REQ-01, REQ-04, REQ-05, REQ-06 |
| [closing_speed](closing_speed.csv) | Oddalanie, równa prędkość i minimalne zbliżanie | synthetic, test wymagań FCW v1.0 | 20 m, +5 / 0 / −0,05 / −0,1 / −0,1001 m/s | 0.2 | REQ-01, REQ-02, REQ-09 |
| [zero_distance](zero_distance.csv) | Kontakt i rozchodzenie się | synthetic, test wymagań FCW v1.0 | 0 m przy −5, 0, +5 m/s | 0.1 | REQ-03, REQ-05, REQ-09, REQ-13 |
| [empty_list](empty_list.csv) | Wygaszenie ostrzeżenia po pustej liście | synthetic, test wymagań FCW v1.0 | 2,5 s TTC → pusta lista | 0.1 | REQ-05, REQ-06, REQ-09, REQ-12, REQ-27 |
| [object_limit](object_limit.csv) | Dokładnie 32 i 33 obiekty | synthetic, test wymagań FCW v1.0 | limit obejmuje dalekie cele | 0.15 | REQ-08, REQ-10, REQ-12, REQ-13 |
| [range_200](range_200.csv) | Wejście w zasięg z ruchem jednostajnym i lista mieszana | synthetic, test wymagań FCW v1.0 | 201 → 200 → 199 m, −10 m/s, potem 6 ramek poza zasięgiem + NaN | 0.5 | REQ-08, REQ-09, REQ-10, REQ-12 |
| [quality](quality.csv) | Granica jakości i wartość poza zakresem | synthetic, test wymagań FCW v1.0 | 49, 50, 101; obok poprawnego celu i w listach jednego celu | 0.25 | REQ-08, REQ-10, REQ-11, REQ-12, REQ-13 |
| [invalid_objects](invalid_objects.csv) | Uszkodzone pola obok poprawnych obiektów | synthetic, test wymagań FCW v1.0 | NaN, ±inf, −1 m, ±50 i ±50,01 m/s, −0,0 i skrajne double | 0 | REQ-02, REQ-08, REQ-10, REQ-11, REQ-12, REQ-13 |
| [startup](startup.csv) | Stan przed pierwszą przyjętą ramką i pierwsze ostrzeżenie | synthetic, test wymagań FCW v1.0 | odrzucenie po starcie, potem TTC 3,4 → 2,9 → 3,4 s | 0.15 | REQ-04, REQ-05, REQ-06, REQ-07, REQ-12, REQ-15 |
| [degradation_recovery](degradation_recovery.csv) | Odrzucone ramki, degradacja i powrót | synthetic, test wymagań FCW v1.0 | start TTC 2,5 s, 6 odrzuceń, powrót z TTC 3,4 s | 0.4 | REQ-04, REQ-05, REQ-07, REQ-10, REQ-11, REQ-12, REQ-14, REQ-15, REQ-27 |
| [noise](noise.csv) | Zaszumiony odstęp w paśmie histerezy | synthetic, test wymagań FCW v1.0 | TTC start 4 s, potem 44 m ±0,2 m, −10 m/s, seed 20261216 | 1.1 | REQ-04, REQ-05, REQ-06 |
| [open_acc_normal](open_acc_normal.csv) | Jazda za liderem | European Commission, Joint Research Centre (2020), Open ACC 5.0.0, DOI 10.2905/JRC.KMH3D00, casale/part6.csv | part6.csv, para 1→2, próbki 0–599 | 59.9 | REQ-01, REQ-02, REQ-05, REQ-08, REQ-09, REQ-27 |
| [open_acc_low_ttc](open_acc_low_ttc.csv) | Mały TTC pod koniec przejazdu | European Commission, Joint Research Centre (2020), Open ACC 5.0.0, DOI 10.2905/JRC.KMH3D00, casale/part11.csv | part11.csv, para 1→2, próbki 3061–3260 | 19.9 | REQ-01, REQ-02, REQ-05, REQ-06, REQ-08, REQ-09, REQ-27 |
| [open_acc_range](open_acc_range.csv) | Wyjście z zasięgu 200 m i powrót | European Commission, Joint Research Centre (2020), Open ACC 5.0.0, DOI 10.2905/JRC.KMH3D00, vicolungo/JRC-VC_260219_part2.csv | JRC-VC_260219_part2.csv, para 4→5, próbki 562–836 | 27.4 | REQ-01, REQ-02, REQ-08, REQ-09, REQ-10, REQ-12, REQ-27 |
| [open_acc_braking](open_acc_braking.csv) | Hybryda z wstrzykniętym hamowaniem lidera | European Commission, Joint Research Centre (2020), Open ACC 5.0.0, DOI 10.2905/JRC.KMH3D00, casale/part6.csv | part6.csv, para 1→2, próbki 0–70, dodatkowe −6 m/s² od 4 s do końca | 7 | REQ-01, REQ-02, REQ-05, REQ-08, REQ-09, REQ-27 |

Czas to przedział od pierwszej do ostatniej ramki. Provider wysyła jedną ramkę co 50 ms.

## Odtworzenie i kontrola

Z katalogu głównego repozytorium, z archiwami Open ACC obok niego w `fcw_data/open_acc/`.

```bash
python3 -B tools/scenario_gen/generate_scenarios.py
python3 -B tools/scenario_gen/validate_scenarios.py
```

Generator przyjmuje `--open-acc-dir`, `--output-dir` i `--seed`.
Do prób integracyjnych przydają się `ccrs`, `degradation_recovery` i `invalid/invalid_row.csv`.
Dla tego ostatniego poprawna pierwsza ramka też ma pozostać nieopublikowana.
Ramki 3 i 4 po ostatniej przyjętej liście mają `any` tylko wtedy, gdy są odrzucone.
Czas timeoutu i zachowanie na końcu pliku mierzy test integracyjny poza CSV.
Powtórzony lub cofnięty `timestamp_ns` (REQ-12) wymaga testu jednostkowego.
Błędy otwarcia lub odczytu pliku (REQ-27) wymagają warunków spoza treści CSV.
Dokładny zbiór poziomów (REQ-04) podlega również przeglądowi typu i kontraktu.

## Źródła i model ruchu

- [Euro NCAP AEB Car-to-Car Test Protocol v4.3.1](https://cdn.euroncap.com/cars/assets/euro_ncap_aeb_c2c_test_protocol_v431_532926aad1.pdf), luty 2024, §4.1 i §8.2.2.
  CCR to własne przebiegi ruchu podłużnego do testu FCW, z krokiem 50 ms.
  CCRs i CCRm kończą się przed kontaktem. CCRb używa jednej kombinacji z protokołu,
  ze stałym ruchem ego i własną rampą opóźnienia. CSV przedstawia listę obiektów,
  więc pomija geometrię nakładania i reakcję kierowcy lub AEB.
- [Open ACC Database, JRC, wydanie 5.0.0](https://doi.org/10.2905/JRC.KMH3D00),
  [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Numery próbek liczone od zera
  po nagłówku danych. W `transform` są przedziały źródłowe, sposób interpolacji i modyfikacje.
  Użyto plików z poprawnym CRC. Oryginały są poza repozytorium.
- Scenariusze warunków brzegowych zawierają celowo niezależne ramki lub uszkodzone pola.
  Kontrola kinematyki obejmuje CCR, cut-in i scenariusze Open ACC, z tolerancją na pomiar GNSS.
