# Kontrakt FCW w ARXML

| Pole | Wartość |
|---|---|
| Status | **DRAFT v0.1** – szkic do przeglądu przez ludzi, nie zamrożony |
| Właściciel | Architekt |
| Data | 2026-12-15 |
| Zlecenie | F1-06 |
| Źródło nazw, typów i jednostek | `docs/architecture.md`, sekcja 3 |

Decyzje DEC użyte tutaj są zatwierdzone (D-019, D-020). **[NIEPEWNE]** = niesprawdzone w źródłach CAPI ani w działaniu.

## 1. Pliki

| Plik | Zawartość |
|---|---|
| `fcw_types.arxml` | typy danych, pakiet `/Fcw/Types` |
| `fcw_service_interfaces.arxml` | interfejsy `/Fcw/Interfaces/ObjectList` i `/Fcw/Interfaces/DriverWarning`, wersja 1.0 |
| `scenario_format.md` | format pliku scenariusza |

Tych plików nie przepuszczono jeszcze przez `ara-gen`. Próbę robi Integrator.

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

Tablica o stałej długości 32 odpada: pusta lista (REQ-09) wymagałaby dodatkowego licznika, a testu z 33 obiektami nie dałoby się wysłać.

### 2.2 Enum na łączu

Enum jest wysyłany jako jeden bajt, tak jak `uint8_t` (`N/nsomeip_serialize_base.h:266`, `N/nsomeip_serialize.h:214`). Przy odbiorze **nie ma sprawdzenia zakresu** (`N/nsomeip_serialize_stream.h:1303-1315`). Odbiorca DriverWarning może więc teoretycznie dostać wartość spoza 0–3. Propozycja: traktować ją jak `kUnavailable`.

### 2.3 Nazwy w kodzie

Według wzoru z F0-06 (`fcw/f0/f0probeservice_skeleton.h`):

| Interfejs | Nagłówki | Klasy | Składowa |
|---|---|---|---|
| `ObjectList` | `fcw/service/objectlist_skeleton.h`, `objectlist_proxy.h` | `fcw::service::skeleton::ObjectListSkeleton`, `fcw::service::proxy::ObjectListProxy` | `object_list` |
| `DriverWarning` | `fcw/service/driverwarning_skeleton.h`, `driverwarning_proxy.h` | `fcw::service::skeleton::DriverWarningSkeleton`, `fcw::service::proxy::DriverWarningProxy` | `driver_warning` |

Dokładne nazwy są [NIEPEWNE] do czasu próby `ara-gen`.

## 3. Czego potrzebujemy od Integratora (`config/`)

1. **Próba `ara-gen`** na obu plikach i kompilacja wygenerowanych nagłówków w C++14.
2. **Wdrożenie SOME/IP** obu interfejsów, wersja 1.0:
   - `/Fcw/Interfaces/ObjectList`: ID usługi, ID eventu `object_list`, grupa eventów, UDP;
   - `/Fcw/Interfaces/DriverWarning`: ID usługi, ID metody GET i ID eventu NOTIFIER dla `driver_warning`, osobna grupa eventów. Bez SET.
3. **Domyślna serializacja:** pole długości listy 4 B, struktury bez pola długości i bez TLV. Na tym opiera się wyliczenie 700 B dla 32 obiektów (`docs/architecture.md`, sekcja 3.1).
4. **Instancje i porty:** `radar_provider` oferuje ObjectList, `fcw_consumer` jej szuka i oferuje DriverWarning. Testowy odbiorca potrzebuje portów do obu usług.
5. **Ścieżki InstanceSpecifier** wszystkich portów; aplikacje ich potrzebują.
6. **Manifesty procesów:** start w dowolnej kolejności (REQ-23), argumenty `radar_provider` (plik scenariusza; opóźnienie startu, domyślnie 3000 ms, D-021), `EXIT-TIMEOUT-VALUE` większe niż 1000 ms (DEC-15).
7. **Dostęp do `model/`:** `config.sh` bierze ARXML tylko z `<-a>/model` i wdraża jedną aplikację naraz (`.claude/skills/capi-integration/SKILL.md`). Trzeba ustalić, jak oba procesy i te pliki trafią do jednego wdrożenia, bez drugiej kopii kontraktu w repo.
8. Deklaracje uprawnień IAM, tak jak w F0.

## 4. Do sprawdzenia w próbie

| Nr | Co | Stan |
|---|---|---|
| 1 | nazwy plików i klas z sekcji 2.3 | [NIEPEWNE] |
| 2 | `double` jako pole struktury | [NIEPEWNE]: w kodzie generatora wygląda poprawnie, ale F0-06 sprawdziło `double` tylko jako cały event |
| 3 | lista struktur z `double` przesłana przez SOME/IP: 0, 1, 32 i 33 obiekty | [NIEPEWNE]: nikt jej jeszcze nie uruchomił |
| 4 | enum jako pole struktury w fieldzie, także `Get()` | [NIEPEWNE]: F0-06 użyło `uint32_t` |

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
