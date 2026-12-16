# Kontrakt FCW w ARXML

| Pole | Wartość |
|---|---|
| Status | **ZAMROŻONE 2026-12-16 (D-023).** Zmiany tylko przez Architekta za zgodą ludzi. |
| Wersja | 1.0.1 |
| Zatwierdzenia | DEC-01…DEC-17 (D-019, D-020), reguła o obiektach poza zasięgiem (D-022); punkty spoza DEC (B1–B12 z F1-08), oznaczone [POZA DEC – zatwierdzone przy zamrożeniu (D-023)], zatwierdzone przy zamrożeniu (D-023); wersja 1.0.1, tylko opis znacznika (D-033) |
| Właściciel | Architekt |
| Data | 2026-12-16 |
| Zlecenie | F1-06, F1-08, F1-11, F2-14 |
| Źródło nazw, typów i jednostek | `docs/architecture.md`, sekcja 3 |

Decyzje DEC użyte tutaj są zatwierdzone (D-019, D-020), tak samo reguła o obiektach poza zasięgiem (D-022). **[POZA DEC – zatwierdzone przy zamrożeniu (D-023)]** = rzecz, której żadna decyzja DEC nie obejmuje; ludzie zatwierdzili ją przy zamrożeniu (D-023) i obowiązuje tak samo jak DEC. Do wersji 1.0 ten znacznik brzmiał [PROPOZYCJA – poza DEC]; historia zmian zostawia dawną nazwę.

## 1. Pliki

| Plik | Zawartość |
|---|---|
| `fcw_types.arxml` | typy danych, pakiet `/Fcw/Types` |
| `fcw_service_interfaces.arxml` | interfejsy `/Fcw/Interfaces/ObjectList` i `/Fcw/Interfaces/DriverWarning`, wersja 1.0 |
| `scenario_format.md` | format pliku scenariusza |

`ara-gen` przyjmuje oba pliki ARXML bez ostrzeżeń, a wygenerowane nagłówki kompilują się w C++14 z `-Wall -Wextra -Wpedantic -Werror` (F1-07, szczegóły w sekcji 4). Po tej próbie w `fcw_types.arxml` zmienił się tylko opis pola `distance_m` i komentarz z wersją.

## 2. Jak zapisane są typy i co generuje `ara-gen`

Ścieżki względem `~/merit/capi`. **G** = `isoft/ara-gen/generator`, **N** = `com/com/src/nsomeip/include/ara/com/internal/nsomeip`, **B** = `build/.build/apall/.build` (kod wygenerowany przy budowie CAPI).

| Co | Zapis w ARXML i wzór | Kod z `ara-gen` | Gdzie sprawdzono |
|---|---|---|---|
| lista `RadarObjectVectorType` | `CATEGORY` `VECTOR` i `TEMPLATE-TYPE-REF`; wzór `isoft/arxmls/models/platform_components/ucm/service_interface/common.arxml:1253-1279` | `using X = ara::core::Vector<::ns::Elem>;` | `G/templates/type/vector_impl_type_h.j2:38`; przykład `B/ara-ucm-daemon-prefix/src/ara-ucm-daemon-build/gen/ucmd/includes/ara/ucm/pkgmgr/impl_type_swclusterinfovectortype.h` |
| struktury `ObjectListType`, `RadarObjectType`, `DriverWarningType` | `CATEGORY` `STRUCTURE` i `SUB-ELEMENTS`; wzór `apps/f0_smoke/model/library_common/f0_probe_service_interfaces.arxml` (w tym repo) | zwykły `struct` z polami o nazwach z `SHORT-NAME`, w kolejności z ARXML, i metodą `enumerate()` | `G/templates/type/struct_impl_type_h.j2`; wynik z F0-06: `impl_type_f0warningtype.h` |
| enum `WarningLevelType` | `CATEGORY` `TYPE_REFERENCE` do `uint8_t` i osobny `COMPU-METHOD` `TEXTTABLE` z wartościami; wzór `isoft/arxmls/models/platform_components/nm/service_interface/common.arxml` (`NetworkStateType`) | `enum class X : std::uint8_t { kA = 0U, ... };` i zamiana wartości na tekst do logów | `G/parser/cpp_impltypes.py:52-108`, `G/templates/type/enum_impl_type_h.j2`; przykład `B/ara-sm-prefix/src/ara-sm-build/gen/smd/includes/ara/nm/impl_type_networkstatetype.h` |
| typy podstawowe | odwołanie do `/AUTOSAR/StdTypes/...` | `std::uint8_t`, `double` itd. | `isoft/arxmls/models/common/AUTOSAR_MOD_StandardTypes.arxml` |

### 2.1 Limit 32 obiektów

**Limitu nie pilnuje ani ARXML, ani `ara-gen`.** Dla `VECTOR` parser czyta tylko typ elementu (`G/parser/cpp_impltypes.py:295-306`). Schemat ma element `ARRAY-SIZE`, ale parser używa go tylko dla tablic i napisów o stałej długości. Wpisanie go tutaj sugerowałoby ochronę, której nie ma. Dlatego limit jest w opisie typu, a dłuższą listę odrzuca `fcw_core` (REQ-12).

Tablica o stałej długości 32 odpada: pusta lista (REQ-09) wymagałaby dodatkowego licznika, a testu z 33 obiektami nie dałoby się wysłać. W F1-07 lista 33 obiektów przeszła bez błędu, więc limitu naprawdę pilnuje tylko aplikacja.

### 2.2 Enum na łączu

Enum jest wysyłany jako jeden bajt, tak jak `uint8_t` (`N/nsomeip_serialize_base.h:266`, `N/nsomeip_serialize.h:214`). Przy odbiorze **nie ma sprawdzenia zakresu** (`N/nsomeip_serialize_stream.h:1303-1315`). Odbiorca DriverWarning może więc teoretycznie dostać wartość spoza 0–3. Powinien ją traktować jak `kUnavailable` [POZA DEC – zatwierdzone przy zamrożeniu (D-023)] (`docs/architecture.md`, sekcja 3.2; uwaga dla odbiorców w REQ-24).

### 2.3 Nazwy w kodzie

Potwierdzone w F1-07 (`.claude/skills/capi-integration/SKILL.md`, sekcja k):

| Interfejs | Nagłówki | Klasy | Składowa |
|---|---|---|---|
| `ObjectList` | `fcw/service/objectlist_skeleton.h`, `objectlist_proxy.h` | `fcw::service::skeleton::ObjectListSkeleton`, `fcw::service::proxy::ObjectListProxy` | `object_list` |
| `DriverWarning` | `fcw/service/driverwarning_skeleton.h`, `driverwarning_proxy.h` | `fcw::service::skeleton::DriverWarningSkeleton`, `fcw::service::proxy::DriverWarningProxy` | `driver_warning` |

Program dostaje tylko nagłówki tej strony, której używa: skeleton albo proxy.

**Pola wygenerowanych struktur nie mają wartości początkowych.** Bez nawiasów klamrowych zawierają przypadkowe dane, dlatego w kodzie piszemy:

```cpp
ObjectListType list{};
```

To samo dotyczy `RadarObjectType` i `DriverWarningType`.

## 3. Wdrożenie: co jest gotowe, a co zostaje na F2

Szczegóły: `config/README.md` i `.claude/skills/capi-integration/SKILL.md`, sekcja k.

**Gotowe (F1-07):**

| Co | Gdzie |
|---|---|
| wdrożenie SOME/IP obu interfejsów, wersja 1.0: ID usług, eventu, notyfikacji i metody GET, osobne grupy eventów, UDP, bez SET | `config/someip/fcw_someip_deployments.arxml` |
| instancje usług i porty UDP | `config/machine1/fcw_someip_instances.arxml` |
| uprawnienia IAM (Machine1 ich nie egzekwuje) | `config/machine1/fcw_iam_grants.arxml` |
| domyślna serializacja: pole długości listy 4 B, struktury bez pola długości i bez TLV; 32 obiekty to 700 B z nagłówkiem SOME/IP | `config/README.md` |
| złożenie `model/`, `config/` i modelu aplikacji w jedno wdrożenie, bez drugiej kopii kontraktu w repo | `scripts/fcw_deploy.sh` |

**Zostaje na F2:**

1. Jedno wdrożenie z `radar_provider` i `fcw_consumer` naraz. Propozycja Integratora: projekt zbiorczy; tego układu nikt jeszcze nie sprawdził.
2. Model aplikacji: exe, procesy, function group, software cluster, mapowania portów, kanały logów.
3. Ścieżki InstanceSpecifier. Propozycje Integratora:
   - `radar_provider/provider/object_list_PPort`
   - `fcw_consumer/consumer/object_list_RPort`
   - `fcw_consumer/consumer/driver_warning_PPort`
   - testowy odbiorca ma własne porty.
4. Manifesty procesów: brak zależności startu między procesami (REQ-23), argumenty `radar_provider` (bezwzględna ścieżka scenariusza; opóźnienie startu, domyślnie 3000 ms, D-021), `EXIT-TIMEOUT-VALUE` większe niż 1.0 s (DEC-15; propozycja Integratora: 2.0 s).

## 4. Wynik próby F1-07

Próba na Machine1, para `apps/f1_contract_probe/`. Źródło: `.claude/skills/capi-integration/SKILL.md`, sekcja k.

| Nr | Co | Wynik |
|---|---|---|
| 1 | nazwy plików i klas z sekcji 2.3 | potwierdzone |
| 2 | `double` jako pole struktury | potwierdzone: bit w bit, także NaN i ±∞ |
| 3 | lista struktur z `double` przesłana przez `ara::com`: 0, 1, 32 i 33 obiekty | potwierdzone: 64 z 64 list w każdym przebiegu, wszystkie pola bez zmian |
| 4 | enum jako pole struktury w fieldzie, także `Get()` | potwierdzone: 4 poziomy i `source_timestamp_ns` zgodne w notyfikacji i w `Get()` |

**Nie sprawdzono:** przesyłania przez sieć (na jednej maszynie dane idą przez gniazdo uniksowe, nie przez UDP), egzekwowania IAM, wymuszonej kolejności startu, wartości `level` spoza 0–3, pracy pod obciążeniem.

## 5. Sprawdzenie plików

Poprawność XML:

```bash
python3 -c "import sys,xml.etree.ElementTree as E;[print(f,'OK',E.parse(f).getroot().tag) for f in sys.argv[1:]]" model/*.arxml
```

`ara-gen` sprawdza też zgodność ze schematem `G/common/schema/AUTOSAR_00049.xsd` (`G/common/lxml_preparser.py:61`).

## 6. Historia zmian

| Wersja | Data | Zmiana |
|---|---|---|
| 0.1 | 2026-12-15 | Pierwszy szkic (F1-06). Nie zamrożony |
| 0.2 | 2026-12-15 | F1-08: wyniki próby F1-07 (sekcje 1, 2, 4), podział na gotowe i zostające na F2 (3), zapis `{}` przy strukturach (2.3), opis `distance_m` w `fcw_types.arxml` v0.2 zgodny z D-022. Nie zamrożony |
| 1.0 | 2026-12-16 | Zamrożenie (F1-11, D-023): wersja 1.0, status ZAMROŻONE w nagłówku i w komentarzach obu plików .arxml (oba v1.0, interfejsy nadal 1.0), wiersz „Zatwierdzenia”. Treść bez zmian względem 0.2 |
| 1.0.1 | 2026-12-16 | Tylko opisy (F2-14, zgoda ludzi D-033). AUD-11: znacznik [PROPOZYCJA – poza DEC] zmieniony na [POZA DEC – zatwierdzone przy zamrożeniu (D-023)] w definicji, w nagłówku i w 2.2. Pliki .arxml bez zmian (nadal v1.0, interfejsy 1.0) |
