# Czego się uczymy – po każdej fazie

Prowadzi: Orkiestrator. Po zamknięciu fazy: co studenci mają rozumieć i umieć wyjaśnić na zaliczeniu, z odnośnikami do plików.

## F0 – platforma

Bramka F0 przeszła 2026-12-15 (F0-07). Ścieżki zaczynające się od `samples/`, `isoft/`, `com/`, `exec/` są względem `~/merit/capi`, pozostałe względem tego repo. Szczegóły i źródła: `.claude/skills/capi-integration/SKILL.md`.

### 1. Jak powstaje środowisko CAPI

Build (kompilacja źródeł do `build/`) → pack (jeden plik instalacyjny `SDK-*.run`) → instalacja SDK → build aplikacji → konfiguracja maszyny → uruchomienie.

- Wszystko dzieje się w kontenerze deweloperskim, żeby każdy miał ten sam kompilator (g++ 9.4.0, C++14).
- SDK leży w katalogu domowym kontenera, więc odtworzenie kontenera je kasuje. `build/` leży na dysku hosta i zostaje (D-007).
- Trzy skrypty SDK: `build.sh` buduje aplikację, `config.sh` zamienia modele ARXML w konfigurację maszyny, `run.sh` startuje platformę i przełącza stany. Nasze odpowiedniki: `scripts/f0_build.sh`, `f0_config.sh`, `f0_run.sh`.

### 2. Co opisuje ARXML, a co kod

Kod mówi, **co** aplikacja robi. ARXML mówi, **z kim** się łączy, **gdzie** i **kiedy** działa.

| Pytanie | Plik w `apps/f0_smoke/model/` |
|---|---|
| Jakie dane oferuje usługa? | `library_common/f0_service_interfaces.arxml` |
| Jak te dane idą po sieci (identyfikatory SOME/IP)? | `library_common/f0_service_interfaces_someip_deployments.arxml` |
| Jaki program ma jaki port (P-PORT oferuje, R-PORT korzysta)? | `app/f0_provider_design.arxml`, `app/f0_consumer_design.arxml` |
| W którym stanie i na której maszynie działa proces? | `library_for_machine1_integration/f0_provider_deployment.arxml` (i `f0_consumer_…`) |
| Która instancja usługi? | `library_for_machine1_integration/f0_service_instances_someip_deployments.arxml` |

Kod łączy się z modelem przez *instance specifier*, czyli tekst `<program>/<komponent>/<port>`, np. `f0_provider/provider/counter_PPort` (`apps/f0_smoke/provider/src/main.cc:34`). Literówka w nim psuje połączenie mimo poprawnej kompilacji.

### 3. Co robi `ara-gen`

Z interfejsu w ARXML generuje klasy C++: **skeleton** dla strony, która oferuje usługę, i **proxy** dla strony, która z niej korzysta. Pliki trafiają do `.build/<app>/gen/`. Nie edytujemy ich: zmieniamy ARXML i generujemy ponownie.

### 4. Jak dwie aplikacje wymieniają dane

```text
f0_provider                        f0_consumer
OfferService()   ── ogłoszenie ──> FindService()
                 <── zapis ─────── Subscribe(10)
counter.Send(n)  ── SOME/IP ─────> GetNewSamples()
```

- Provider: `apps/f0_smoke/provider/src/main.cc:75-121`. Consumer: `apps/f0_smoke/consumer/src/main.cc:61-111` i `:149-159`.
- Kolejność startu nie jest gwarantowana, dlatego Consumer szuka usługi w pętli.
- **Event** to wiadomość: kto podłączy się później, starszych nie dostanie. W naszym teście zginęła tak wartość 0.
- **Field** to wartość ze stanem: nowy odbiorca dostaje ją po podłączeniu, w teście po ok. 22 ms (F0-06; w tym do 20 ms czekania, bo testowy odbiorca sprawdzał nowe dane co 20 ms). To powód propozycji DEC-12. Przed `OfferService()` trzeba ją ustawić przez `Update()`.

### 5. Kto uruchamia i zatrzymuje aplikacje

Robi to **Execution Management** (proces `emd`), nie człowiek z terminala.

- Proces jest przypisany do stanu *function group*, np. `F0Group.Running`. Zmiana stanu startuje lub zatrzymuje procesy.
- Aplikacja zgłasza `kRunning` przez `ara::exec` (`provider/src/main.cc:98`), żeby platforma wiedziała, że start się udał.
- Zatrzymanie to sygnał SIGTERM. Kto nie skończy w 5 s (domyślny limit), dostaje SIGKILL. Tak kończy klient `helloworld-cm`, który czeka na nieobecny serwer. Nasze aplikacje obsługują SIGTERM i kończą się kodem 0.

### 6. Błędy bez wyjątków

Funkcje `ara::` zwracają `ara::core::Result`: wartość albo błąd. Najpierw sprawdzamy `if (!result)`, dopiero potem bierzemy `Value()`. Błąd trzeba też zrozumieć: w CAPI `GetNewSamples()` zwraca `kMaxSamplesReached` także wtedy, gdy kolejka jest po prostu pusta (`consumer/src/main.cc:95-103`).

### 7. Dane Open ACC

- Dane pokazują zwykłą jazdę za liderem, bez etykiet „tu powinno być ostrzeżenie”. Oczekiwane wyniki policzymy z wymagań, nie z kodu.
- `rel_speed_mps = prędkość lidera − prędkość naśladowcy`, więc ujemna oznacza zbliżanie. `TTC = odległość / −rel_speed_mps`, tylko przy zbliżaniu. To propozycja, kontrakt zatwierdzimy w F1.
- Zgodne MD5 znaczy tylko „pobraliśmy to samo, co opublikowało JRC”. Trzy pliki CSV są uszkodzone już w opublikowanych archiwach. Szczegóły: `tools/scenario_gen/open_acc_report.md`.

### Sprawdź się

1. Czym różni się proxy od skeletonu i kto którego używa?
2. Co trzeba zmienić i uruchomić ponownie, żeby `counter` miał inny typ?
3. Dlaczego Consumer odebrał 15 wartości, a Provider wysłał 16?
4. Dlaczego poziom ostrzeżenia lepiej pasuje do fieldu niż do eventu?
5. Co się stanie, gdy aplikacja zignoruje SIGTERM?
6. Lider jedzie 20 m/s, my 25 m/s, odstęp to 30 m. Ile wynosi `rel_speed_mps`, a ile TTC? (−5 m/s, 6 s)
