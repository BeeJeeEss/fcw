# Wdrożenie FCW na Machine1

Właściciel: Integrator CAPI. Pliki z tego katalogu i kontrakt z `model/` są wspólne dla wszystkich wdrożeń; `scripts/fcw_deploy.sh` składa je w jeden model dla `config.sh`.

| Plik | Zawartość |
|---|---|
| `someip/fcw_someip_deployments.arxml` | wdrożenie SOME/IP obu usług, wersja 1.0 |
| `machine1/fcw_someip_instances.arxml` | instancje usług i porty UDP na Machine1 |
| `machine1/fcw_iam_grants.arxml` | uprawnienia IAM (Machine1 ich dziś nie egzekwuje) |

## Identyfikatory

| | ObjectList | DriverWarning |
|---|---|---|
| ID usługi | 3101 (0x0C1D) | 3102 (0x0C1E) |
| ID instancji | 1 | 1 |
| event lub notifier | `object_list`: 1 (na łączu 0x8001) | `driver_warning`: 2 (na łączu 0x8002) |
| metoda GET | brak | 16 (0x0010) |
| SET | brak | brak |
| grupa eventów | 1 | 2 |
| port UDP nadawcy | 5201 | 5202 |

Zajęte gdzie indziej: ID usług CAPI 30–120, `apps/f0_smoke` 3001 i 3002; porty UDP 5000, 5001, 5101, 5102, 13400, 30928, 32000, 32001.

Serializacja jest domyślna: lista ma pole długości 4 B, struktury nie mają pola długości ani TLV, kolejność bajtów big-endian. 32 obiekty to 684 B danych, z nagłówkiem SOME/IP 700 B.

Mapowania portów procesów (`SERVICE-INSTANCE-TO-PORT-PROTOTYPE-MAPPING`), function group, software cluster i kanały logów należą do modelu konkretnej aplikacji, np. `apps/f1_contract_probe/model/machine1/`.
