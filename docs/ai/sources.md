# Źródła

Prowadzi: Orkiestrator. Agenci przekazują źródła (nazwa, wersja, licencja, cytowanie, do czego użyte).

| Źródło | Wersja | Licencja | Cytowanie / link | Do czego | Zgłosił |
|---|---|---|---|---|---|
| CAPI 1.0 (AUTOSAR Adaptive R20-11) | lokalny klon `~/merit/capi` | zob. `~/merit/capi/LICENSE`, `LICENSES/` | – | Platforma, `ara::com`, `ara::exec`, `ara::log`, `ara-gen` | Orkiestrator |
| Google C++ Style Guide | bieżąca | CC-BY 3.0 | https://google.github.io/styleguide/cppguide.html | Styl kodu | Orkiestrator |
| ISO 15623:2013 Intelligent transport systems – Forward vehicle collision warning systems | 2nd ed., 2013-07-15 | © ISO, wszelkie prawa zastrzeżone; użyty tylko bezpłatny podgląd str. 1–6 | https://standards.iteh.ai/catalog/standards/iso/93fb1fb3-da93-4d38-82c4-a9a36d3f238a/iso-15623-2013 | Definicje (3.1, 3.6, 3.16, 3.17, 3.19, 3.20 TTC), 5.1, 5.3, 5.3.2 (Vrel_min ≤ 4.2 m/s, Vrel_max ≥ 20 m/s). Pkt 5.5 i 5.7 niedostępne – [BRAK DANYCH] | Architekt (F0-02) |
| Euro NCAP Test Protocol – AEB Car-to-Car systems | v4.3, XII 2023 (aktualna v4.3.1) | © Euro NCAP, użycie niekomercyjne/edukacyjne z informacją o prawach | https://cdn.euroncap.com/cars/assets/euro_ncap_aeb_c2c_test_protocol_v43_1e6ed06def.pdf | 2.1 (TTC, T_FCW), 4.1, 8.2.2, Annex A.3.2, A.4 (model kierowcy) → wyprowadzenie progów DEC-03 | Architekt (F0-02) |
| Euro NCAP Test Protocol – AEB Car-to-Car systems | v4.3.1, II 2024 | jw. (warunki udostępniania na s. 2) | https://cdn.euroncap.com/cars/assets/euro_ncap_aeb_c2c_test_protocol_v431_532926aad1.pdf | §4.1, §8.2.2, rys. 8-2: parametry własnych przebiegów CCRs, CCRm, CCRb w `data/scenarios/` | Data engineer (F2-04) |
| Euro NCAP Assessment Protocol – SA Collision Avoidance | v10.4.1, II 2024 | jw. | https://cdn.euroncap.com/cars/assets/euro_ncap_assessment_protocol_sa_collision_avoidance_v1041_fafe1dd418.pdf | 3.3.6 (ostrzeżenie FCW liczone przy TTC > 1.2 s) | Architekt (F0-02) |
| Open ACC Database (JRC) | dystrybucja 5.0.0 | CC BY 4.0 (podać źródło, link do licencji i opis przekształceń) | European Commission, Joint Research Centre (2020): Open ACC Database [Dataset], doi:10.2905/JRC.KMH3D00, PID http://data.europa.eu/89h/9702c950-c80f-4d2f-982f-44d06ea0009f, https://research-data.ec.europa.eu/records/6d3ph-ha394 | Dane jazdy za liderem, kandydaci do testów negatywnych; od F2-04 cztery scenariusze `open_acc_*` (Casale, Vicolungo), przekształcenia opisane w nagłówkach CSV | Data engineer (F0-03, F2-04) |
| Publikacja metodyczna Open ACC, Transportation Research Part C (2021) | – | prawa wydawcy; tylko cytowanie | https://doi.org/10.1016/j.trc.2021.103047 | Opis kolumn i jednostek (tab. 5), ograniczenia pomiarów (sekcje 3.1–3.2) | Data engineer (F0-03) |
| GoogleTest | v1.14.0 (D-009) | BSD-3-Clause | https://github.com/google/googletest | Testy jednostkowe na hoście, pobierany przez CMake FetchContent z SHA256 | Build & Quality (F0-04) |
| clang-format / clang-tidy (pakiety pip) | 19.1.7 / 19.1.0.1 (D-013) | wg metadanych pakietów: Apache 2.0 (projekt LLVM: Apache 2.0 z wyjątkiem LLVM) | https://clang.llvm.org | Formatowanie i analiza statyczna | Build & Quality (F0-04a) |
| cpplint | 2.0.2 | BSD-3-Clause | https://github.com/cpplint/cpplint | Kontrola Google C++ Style | Build & Quality (F0-04) |
