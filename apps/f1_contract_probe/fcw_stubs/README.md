<!-- Copyright 2026 Borys Strzeboński, Konrad Sawina -->
# Atrapy radar_provider i fcw_consumer (F2-01)

To nie jest kod FCW. Atrapy sprawdzaja wspolne wdrozenie z `config/fcw/`
bez prawdziwych aplikacji: te same nazwy exe, te same InstanceSpecifier i ten
sam wzorzec `apps/<exe>/CMakeLists.txt` co w `config/README.md`.

    scripts/fcw_run.sh --stubs --scenario <plik.csv>
    scripts/fcw_stop.sh

- `radar_provider`: sprawdza argumenty (`--scenario`, `--start-delay-ms`),
  oferuje ObjectList, raportuje kRunning, po opoznieniu wysyla co 100 ms
  liste z jednym obiektem.
- `fcw_consumer`: Update(kUnavailable) i OfferService DriverWarning,
  kRunning, szuka ObjectList przez StartFindService, subskrybuje i loguje
  liczbe odebranych list.
- Oba koncza sie kodem 0 po SIGTERM.
