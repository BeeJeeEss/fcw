#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F3-13 (D-046): podglad FCW na zywo w terminalu (dodatek demonstracyjny poza
# REQ). Uruchamia przebieg scripts/fcw_probe_run.sh z odbiorca testowym i
# pokazuje duzy kolorowy poziom ostrzezenia z capture.csv odbiorcy. Aplikacje
# FCW sa bez zmian. Szczegoly: config/README.md, "Podglad na zywo".
set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "$0")/lib/capi_common.sh"
# shellcheck source=lib/fcw_live_common.sh
source "${FCW_SCRIPTS_DIR}/lib/fcw_live_common.sh"

usage() {
  cat <<EOF
Uzycie:
  $(basename "$0") --scenario PLIK.csv [opcje]
  $(basename "$0") --replay capture.csv [--speed X] [--dump]

Na zywo: wdraza pare z odbiorca testowym, gdy trzeba, uruchamia platforme
(scripts/fcw_probe_run.sh) i pokazuje poziom ostrzezenia z DriverWarning,
wiek ostatniej notyfikacji, liczbe obiektow i najblizszy obiekt (TTC tylko
do podgladu). Ctrl+C konczy podglad i zatrzymuje platforme zwyklym trybem
(fcw_stop.sh, kopia logow do \${FCW_LOG_DIR:-fcw_logs}/f3/NAZWA/...-live).

Opcje:
  --scenario PLIK     scenariusz CSV (np. data/scenarios/ccrs.csv)
  --state STAN        stan FcwGroup (domyslnie Running)
  --deploy            zawsze build i wdrozenie pary z odbiorca
  --no-deploy         bez wdrozenia (domyslnie: wdrozenie tylko, gdy brak
                      wdrozonej pary z odbiorca)
  --max S             najdluzszy czas obserwacji w s (domyslnie 300)
  --log N             N ostatnich wpisow logu ara pod poziomem (domyslnie 0)
  --log-level POZIOM  najnizszy poziom wpisow logu: Fatal, Error, Warn,
                      Info, Debug, Verbose (domyslnie Info)
  --log-task NAZWA    katalog wynikow (domyslnie live)
  --no-color          bez kolorow (tak samo NO_COLOR albo wyjscie nie do
                      terminala)
  --replay PLIK       odtworzenie zapisanego capture.csv, bez Machine1
  --speed X           tempo odtworzenia (domyslnie 1)
  --dump              z --replay: wiersz na kazda notyfikacje i GET, bez
                      ekranu (sprawdzenie wsadowe)
  -h, --help          ta pomoc

Na koniec w katalogu wynikow sa tez live.log (wyjscie przebiegu) i
screen.txt (zrzut tekstowy ekranu przy kazdej zmianie poziomu, bez kolorow).
Kod wyjscia: kod scripts/fcw_probe_run.sh (0 = przebieg OK).
EOF
}

scenario=""
state="Running"
deploy="auto"
max_s=300
log_n=0
log_level="Info"
log_task="live"
color="auto"
replay=""
speed="1"
dump=0
# Wewnetrzne: --stream PLIK STOP_REL (strumien pliku z kontenera, F3-13).
if [[ "${1:-}" == --stream && $# -eq 3 ]]; then
  fcw_live_stream "$2" "$3"
  exit 0
fi
while [[ $# -gt 0 ]]; do
  case "$1" in
    --scenario | --state | --max | --log | --log-level | --log-task | \
      --replay | --speed)
      [[ $# -ge 2 ]] || die "$1 wymaga argumentu"
      case "$1" in
        --scenario) scenario="$2" ;;
        --state) state="$2" ;;
        --max) max_s="$2" ;;
        --log) log_n="$2" ;;
        --log-level) log_level="$2" ;;
        --log-task) log_task="$2" ;;
        --replay) replay="$2" ;;
        *) speed="$2" ;;
      esac
      shift
      ;;
    --deploy) deploy=1 ;;
    --no-deploy) deploy=0 ;;
    --no-color) color="never" ;;
    --dump) dump=1 ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      die "nieznana opcja: $1"
      ;;
  esac
  shift
done

if [[ -n "${replay}" ]]; then
  [[ -f "${replay}" ]] || die "brak pliku: ${replay}"
  replay_args=(replay "${replay}" --speed "${speed}" --color "${color}")
  [[ "${dump}" -eq 0 ]] || replay_args+=(--dump)
  exec python3 "${fcw_live_view_py}" "${replay_args[@]}"
fi

[[ -n "${scenario}" ]] || die "brak --scenario PLIK albo --replay PLIK"
[[ -f "${scenario}" ]] || die "brak pliku scenariusza: ${scenario}"
[[ "${max_s}" =~ ^[1-9][0-9]*$ ]] || die "--max wymaga liczby > 0"
[[ "${log_n}" =~ ^[0-9]+$ ]] || die "--log wymaga liczby >= 0"
command -v python3 >/dev/null || die "brak python3"

# Jedno uzycie kontenera naraz: blokada przez caly przebieg (dziedzicza ja
# procesy przebiegu, wiec nie zwalnia sie przed ich koncem).
lock="${FCW_ROOT}/build/container.lock"
mkdir -p "${FCW_ROOT}/build"
exec 9>"${lock}"
if ! flock -n 9; then
  log "czekam na build/container.lock (trwa inny przebieg albo build)"
  flock 9
fi

stop_rel="${fcw_live_dir_rel}/stop"
stop_host="${FCW_ROOT}/${stop_rel}"
mkdir -p "${FCW_ROOT}/${fcw_live_dir_rel}"
rm -f "${stop_host}"
tmp="$(mktemp -d)"
run_log="${tmp}/run.log"
screen_log="${tmp}/screen.txt"
: >"${tmp}/capture.csv"
: >"${tmp}/ara.log"
probe_pid=""
feeder_pids=()

cleanup() {
  local pid i
  trap '' INT TERM HUP
  touch "${stop_host}" 2>/dev/null || true
  if [[ -n "${probe_pid}" ]] && kill -0 "${probe_pid}" 2>/dev/null; then
    log "zatrzymuje przebieg (fcw_stop.sh, kopia logow)..."
    wait "${probe_pid}" 2>/dev/null || true
  fi
  for pid in "${feeder_pids[@]}"; do
    for i in $(seq 1 30); do
      kill -0 "${pid}" 2>/dev/null || break
      sleep 0.2
    done
    kill -TERM -- "-${pid}" 2>/dev/null || true
  done
  rm -f "${stop_host}"
  rm -rf "${tmp}"
}
trap cleanup EXIT

if [[ "${deploy}" == auto ]]; then
  apps_dir="$(cat "${FCW_ROOT}/config/fcw/.build/fcw_apps_dir.txt" 2>/dev/null || true)"
  deploy=1
  if [[ "${apps_dir}" == "${FCW_IN_CONTAINER}/apps" ]] \
    && fcw_container_sh '[ -d "$ARA_SYSROOT/ara/swcls/Fcw" ] && [ -d "$ARA_SYSROOT/ara/swcls/FcwTest" ]' \
      </dev/null >/dev/null 2>&1; then
    deploy=0
  fi
fi
probe_args=(--scenario "${scenario}" --state "${state}" --observe "${max_s}"
  --stop-file "${stop_rel}" --log-task "${log_task}")
if [[ "${deploy}" -eq 0 ]]; then
  probe_args+=(--no-deploy)
  log "para z odbiorca jest wdrozona; start platformy"
else
  log "build i wdrozenie pary z odbiorca, potem start platformy"
fi

setsid bash "${FCW_SCRIPTS_DIR}/fcw_probe_run.sh" "${probe_args[@]}" \
  </dev/null >"${run_log}" 2>&1 &
probe_pid=$!

setsid bash "${FCW_SCRIPTS_DIR}/fcw_live.sh" --stream /dev/shm/fcw_test/capture.csv "${stop_rel}" \
  </dev/null >>"${tmp}/capture.csv" 2>/dev/null &
feeder_pids+=($!)
view_args=(view --capture "${tmp}/capture.csv" --status-file "${run_log}"
  --watch-pid "${probe_pid}" --screen-log "${screen_log}" --color "${color}")
if [[ "${log_n}" -gt 0 ]]; then
  setsid bash "${FCW_SCRIPTS_DIR}/fcw_live.sh" --stream /dev/shm/fcw_run/ara_loader.log "${stop_rel}" \
    </dev/null >>"${tmp}/ara.log" 2>/dev/null &
  feeder_pids+=($!)
  view_args+=(--log "${tmp}/ara.log" --log-lines "${log_n}" --log-level "${log_level}")
fi

# Podglad na pierwszym planie; Ctrl+C trafia do niego, skrypt czeka dalej.
trap ':' INT
view_rc=0
python3 "${fcw_live_view_py}" "${view_args[@]}" || view_rc=$?
trap '' INT TERM HUP
[[ "${view_rc}" -eq 0 ]] || warn "podglad zakonczony kodem ${view_rc}"

touch "${stop_host}"
if kill -0 "${probe_pid}" 2>/dev/null; then
  log "zatrzymuje przebieg (fcw_stop.sh, kopia logow)..."
fi
rc=0
wait "${probe_pid}" || rc=$?
probe_pid=""
dest="$(grep -o 'logi: .*' "${run_log}" </dev/null | tail -n 1 | cut -c7- || true)"
if [[ -n "${dest}" && -d "${dest}" ]]; then
  cp -- "${run_log}" "${dest}/live.log"
  [[ ! -f "${screen_log}" ]] || cp -- "${screen_log}" "${dest}/screen.txt"
  log "logi: ${dest}"
else
  warn "brak katalogu wynikow; wyjscie przebiegu:"
  tail -n 20 "${run_log}" >&2 || true
fi
if [[ "${rc}" -eq 0 ]]; then
  log "przebieg OK"
else
  log "przebieg: BLAD (kod ${rc}); szczegoly: ${dest:-${run_log}}/live.log"
fi
exit "${rc}"
