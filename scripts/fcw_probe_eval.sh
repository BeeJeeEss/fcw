#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F3-04, F3-07: konwersja i ocena katalogu przebiegu z scripts/fcw_probe_run.sh
# (na hoscie, poza repo). Nie zmienia wynikow oceny; zapisuje je w
# KATALOG/eval.txt.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") KATALOG [--utc-offset +HHMM]

  1. tests/integration/extract_logs.py KATALOG/ara_loader.log KATALOG/extract
     --utc-offset OFFSET --operator-events KATALOG/operator.csv
     (bez --max-log-lag-ns: clock.csv z pomiaru fcw_clock.py, M-070 B5)
  2. KATALOG/clock.csv -> KATALOG/extract/clock.csv
  3. gdy jest KATALOG/scenario.expected.csv i capture.csv:
     tests/integration/evaluate.py sequence capture.csv scenario.csv
     scenario.expected.csv --updates extract/updates.csv
  4. scripts/lib/fcw_frame_lag.py ara_loader.log capture*.csv (spoznienia
     ramek > 5 ms), gdy sa listy w logu
  5. scripts/lib/fcw_operator_check.py extract/events.csv: zgodnosc
     operator.csv (signal, request, observe) z logiem EMD
Kazda komenda z kodem wyjscia w KATALOG/eval.txt (PASS 0, FAIL 1,
INCONCLUSIVE 2 dla evaluate.py).
OFFSET domyslnie +0000 (strefa kontenera CAPI: UTC).
Kod wyjscia: 0 = wszystkie komendy z kodem 0, 1 = inaczej.
EOF
}

[[ $# -ge 1 && "$1" != -h && "$1" != --help ]] || {
  usage
  [[ $# -ge 1 ]] && exit 0 || exit 1
}
dir="$(realpath -e -- "$1")" || die "brak katalogu $1"
shift
utc_offset="+0000"
if [[ $# -ge 2 && "$1" == --utc-offset ]]; then
  utc_offset="$2"
  shift 2
fi
[[ $# -eq 0 ]] || die "nieznana opcja: $1"
[[ -f "${dir}/ara_loader.log" ]] || die "brak ${dir}/ara_loader.log"

tests="${FCW_ROOT}/tests/integration"
out="${dir}/eval.txt"
rc_all=0
: >"${out}"

# run_step OPIS KOMENDA...: zapis komendy, wyjscia i kodu w eval.txt.
run_step() {
  local name="$1" rc=0
  shift
  {
    echo "== ${name}"
    echo "\$ $*"
  } >>"${out}"
  (cd "${dir}" && "$@") >>"${out}" 2>&1 || rc=$?
  echo "kod ${rc}" >>"${out}"
  log "${name}: kod ${rc}"
  [[ "${rc}" -eq 0 ]] || rc_all=1
}

mkdir -p "${dir}/extract"
ops=()
[[ ! -f "${dir}/operator.csv" ]] || ops=(--operator-events operator.csv)
run_step extract_logs python3 -B "${tests}/extract_logs.py" ara_loader.log \
  extract --utc-offset "${utc_offset}" ${ops[@]+"${ops[@]}"}
if [[ -f "${dir}/clock.csv" ]]; then
  cp -- "${dir}/clock.csv" "${dir}/extract/clock.csv"
  echo "== clock.csv z pomiaru -> extract/clock.csv: $(tail -n 1 "${dir}/clock.csv")" \
    >>"${out}"
fi
if [[ -f "${dir}/scenario.expected.csv" && -f "${dir}/capture.csv" ]]; then
  run_step "sequence --updates" python3 -B "${tests}/evaluate.py" sequence \
    capture.csv scenario.csv scenario.expected.csv --updates extract/updates.csv
fi
captures=()
for f in "${dir}"/capture.csv "${dir}"/capture2.csv; do
  [[ ! -f "${f}" ]] || captures+=("$(basename "${f}")")
done
if grep -q 'RADP RADP [A-Za-z]* \[ Cykl, ramka' "${dir}/ara_loader.log" </dev/null; then
  run_step frame_lag python3 -I "${FCW_SCRIPTS_DIR}/lib/fcw_frame_lag.py" \
    ara_loader.log ${captures[@]+"${captures[@]}"}
else
  echo "== frame_lag: brak ramek RADP w logu, pominiete" >>"${out}"
fi
if [[ -f "${dir}/extract/events.csv" && -f "${dir}/operator.csv" ]]; then
  run_step operator_check python3 -I "${FCW_SCRIPTS_DIR}/lib/fcw_operator_check.py" \
    extract/events.csv
fi
log "ocena: ${out}"
exit "${rc_all}"
