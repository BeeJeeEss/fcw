#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F2-01: zatrzymuje pare FCW uruchomiona przez scripts/fcw_run.sh:
# FcwGroup.Off (SIGTERM od EMD do procesow), sprawdzenie kodow wyjscia w logu
# EMD, potem stop platformy (f0_stop.sh). Na hoscie przechodzi do kontenera,
# potem dopisuje logi do katalogu uruchomienia w fcw_logs/f2/.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"
# shellcheck source=lib/fcw_run_common.sh
source "${FCW_SCRIPTS_DIR}/lib/fcw_run_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") [--state STAN] [--max-stop-ms MS] [--timeout S]

  1. sudo run.sh -c ${fcw_group}.Off
  2. czeka, az procesy FCW znikna
  3. w logu EMD: kod wyjscia 0 i czas od SIGTERM <= MS dla procesow STAN
  4. scripts/f0_stop.sh --group ${fcw_group} (stop emd)
  5. log konsoli z /dev/shm/fcw_run do config/fcw/.run/ara_loader.log (D-042)
Kroki 4 i 5 ida takze po bledzie wczesniej. Bez dzialajacego emd: tylko
krok 5, kod 0. Nieudana kopia logu: kod 1.

Opcje:
  --state STAN      stan z fcw_run.sh (domyslnie z config/fcw/.run/state.txt,
                    inaczej Running)
  --max-stop-ms MS  limit od SIGTERM do konca procesu (domyslnie 2000,
                    EXIT-TIMEOUT-VALUE, DEC-15)
  --timeout S       limit czekania na koniec procesow (domyslnie 10)
  -h, --help        ta pomoc

Logi: config/fcw/.run/stop.txt i ara_loader.log, z hosta kopia w
fcw_logs/f2/<uruchomienie>.
Kod wyjscia: 0 = zatrzymane z kodem 0 i log skopiowany, 1 = blad.
EOF
}

state=""
max_stop_ms=2000
timeout=10
args=("$@")
while [[ $# -gt 0 ]]; do
  case "$1" in
    --state)
      [[ $# -ge 2 ]] || die "--state wymaga nazwy"
      state="$2"
      shift
      ;;
    --max-stop-ms | --timeout)
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || die "$1 wymaga liczby > 0"
      if [[ "$1" == "--timeout" ]]; then
        timeout="$2"
      else
        max_stop_ms="$2"
      fi
      shift
      ;;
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

if ! in_capi_container; then
  rc=0
  (reexec_in_container ${args[@]+"${args[@]}"}) || rc=$?
  fcw_copy_logs
  exit "${rc}"
fi
require_container_env

# Plik scenariusza (fcw_run.sh) nie jest potrzebny po zatrzymaniu (F2-13a).
# Log z pamieci (D-042) trafia do .run takze po bledzie i bez dzialajacego
# emd; nieudana kopia daje kod 1.
stop_exit() {
  local rc=$?
  rm -rf "${fcw_scenario_dir}"
  fcw_save_log || rc=1
  exit "${rc}"
}
trap stop_exit EXIT
if ! emd_running; then
  log "emd nie dziala; nic do zatrzymania"
  exit 0
fi
state_file="${fcw_run_dir}/state.txt"
if [[ -z "${state}" ]]; then
  state="$(awk '$1 == "state" {print $2}' "${state_file}" 2>/dev/null || true)"
  state="${state:-Running}"
fi
procs="$(fcw_state_procs "${state}")" || die "--state: zly stan '${state}'"
stop_file="${fcw_run_dir}/stop.txt"
mkdir -p "${fcw_run_dir}"

rc=0
log "${fcw_group} -> Off"
if ! fcw_set_state Off; then
  warn "nie przelaczono ${fcw_group}.Off"
  rc=1
fi
waited=0
while pgrep -x 'radar_provider|fcw_consumer' >/dev/null; do
  if [[ "${waited}" -ge $((timeout * 5)) ]]; then
    warn "procesy FCW dzialaja nadal po ${timeout} s"
    rc=1
    break
  fi
  sleep 0.2
  waited=$((waited + 1))
done
read -r -a proc_list <<<"${procs}"
if [[ -f "${fcw_loader_log}" ]] \
  && python3 -I "${FCW_SCRIPTS_DIR}/lib/fcw_emd_log.py" stopped \
    "${fcw_loader_log}" "${proc_list[@]}" --max-stop-ms "${max_stop_ms}" \
    | tee "${stop_file}"; then
  log "zatrzymane z kodem 0: ${procs}"
else
  warn "nie wszystkie procesy zakonczyly sie kodem 0 w ${max_stop_ms} ms" \
    "(${stop_file}, ${fcw_loader_log})"
  rc=1
fi

bash "${FCW_SCRIPTS_DIR}/f0_stop.sh" --group "${fcw_group}" || rc=1
exit "${rc}"
