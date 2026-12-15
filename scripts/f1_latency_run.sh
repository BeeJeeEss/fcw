#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F1-01: pomiar opoznienia SOME/IP na Machine1 (DEC-12, REQ-20, REQ-21).
# Nadawca apps/f0_smoke/probe_provider (tryb --latency), odbiorca
# apps/f0_smoke/probe_consumer w dwoch wariantach:
#   handler = SetReceiveHandler      (stan F0Group.LatencyHandler),
#   poll    = GetNewSamples co 20 ms (stan F0Group.LatencyPoll).
# Na hoscie przechodzi do kontenera, potem kopiuje logi poza repo.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") [opcje] [-h|--help]

Wymaga zbudowanej i wdrozonej aplikacji: scripts/f0_build.sh, potem
scripts/f0_config.sh. Dalej jedna komenda:
  1. start platformy (run.sh -R)
  2. dla kazdego wariantu i przebiegu: F0Group.Off -> Latency*, czeka na CSV
     (ok. 65 s: 1000 probek fieldu i 1000 eventu po 20 Hz)
  3. tabela: wyslane, odebrane, min, mediana, p95, p99, max
  4. stop platformy

Opcje:
  --runs N          przebiegow na wariant (domyslnie 3)
  --boot-timeout S  limit czekania na emd (domyslnie 60)
  -h, --help        ta pomoc

Logi: apps/f0_smoke/.run/f1/, z hosta takze \${FCW_LOG_DIR}/f1 (domyslnie
fcw_logs/f1 obok repo).

Kod wyjscia: 0 = doszly wszystkie probki, 1 = FAIL lub blad.
EOF
}

runs=3
boot_timeout=60
args=("$@")
while [[ $# -gt 0 ]]; do
  case "$1" in
    --runs | --boot-timeout)
      [[ $# -ge 2 ]] || die "$1 wymaga argumentu"
      [[ "$2" =~ ^[1-9][0-9]*$ ]] || die "$1: oczekiwano liczby > 0, jest '$2'"
      case "$1" in
        --runs) runs="$2" ;;
        --boot-timeout) boot_timeout="$2" ;;
      esac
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

# Host: pomiar w kontenerze (podpowloka, bo reexec robi exec), potem kopia.
if ! in_capi_container; then
  host_run_dir="${FCW_ROOT}/apps/f0_smoke/.run/f1"
  host_log_dir="${FCW_LOG_DIR:-${FCW_ROOT}/../fcw_logs}/f1"
  rc=0
  (reexec_in_container ${args[@]+"${args[@]}"}) || rc=$?
  if [[ -d "${host_run_dir}" ]]; then
    mkdir -p "${host_log_dir}"
    cp -r "${host_run_dir}/." "${host_log_dir}/"
    log "logi skopiowane do ${host_log_dir}"
  fi
  exit "${rc}"
fi
require_container_env

run_sh="${ARA_SYSROOT}/run.sh"
[[ -x "${run_sh}" ]] || die "brak ${run_sh}; uruchom scripts/f0_config.sh"
run_sudo true || die "sudo wymaga hasla; skrypt potrzebuje sudo -n"
if emd_running; then
  die "emd juz dziala; najpierw scripts/f0_stop.sh"
fi

run_dir="${F0_APP_DIR_IN_CONTAINER}/.run/f1"
# Ta sama sciezka co w probe_common/latency_common.h.
csv_dir="/tmp/fcw_f1_latency"
rm -rf "${run_dir}"
mkdir -p "${run_dir}"
loader_log="${run_dir}/ara_loader.log"
fg_log="${run_dir}/fg.log"
summary="${run_dir}/summary.txt"
# Przebieg: 8 s na start + 50 s wysylki + ok. 5 s powtorzen i ciszy.
csv_timeout=110

process_alive() {
  local stat
  stat="$(ps -o stat= -p "$1" 2>/dev/null)" || return 1
  [[ -n "${stat}" && "${stat}" != Z* ]]
}

platform_started=0
cleanup() {
  local rc=$?
  if [[ "${platform_started}" -eq 1 ]]; then
    log "zatrzymuje platforme"
    bash "${FCW_SCRIPTS_DIR}/f0_stop.sh" || warn "f0_stop.sh nieudany"
  fi
  run_sudo rm -rf "${csv_dir}"
  exit "${rc}"
}
trap cleanup EXIT

set_group_state() {
  local state="$1" attempt
  for attempt in 1 2 3 4 5; do
    if run_sudo "${run_sh}" -c "F0Group.${state}" >>"${fg_log}" 2>&1; then
      return 0
    fi
    warn "run.sh -c F0Group.${state}: proba ${attempt} nieudana"
    sleep 2
  done
  return 1
}

wait_probe_exit() {
  local waited
  for ((waited = 0; waited < 15; ++waited)); do
    pgrep -f 'f0_probe_(provider|consumer)' >/dev/null || return 0
    sleep 1
  done
  return 1
}

log "start: sudo ${run_sh} -R (log: ${loader_log})"
setsid sudo -n "${run_sh}" -R >"${loader_log}" 2>&1 </dev/null &
loader_pid=$!
platform_started=1
waited=0
until emd_running; do
  process_alive "${loader_pid}" \
    || die "run.sh -R zakonczyl sie przed startem emd (log: ${loader_log})"
  [[ "${waited}" -lt "${boot_timeout}" ]] \
    || die "emd nie wystartowal w ${boot_timeout} s (log: ${loader_log})"
  sleep 1
  waited=$((waited + 1))
done
log "emd dziala (po ${waited} s)"

# measure WARIANT STAN NR: jeden przebieg, CSV do ${run_dir}/<wariant>_<nr>.
measure() {
  local variant="$1" state="$2" number="$3"
  local out="${run_dir}/${variant}_${number}" waited
  run_sudo rm -rf "${csv_dir}"
  mkdir -p "${csv_dir}" "${out}"
  set_group_state "${state}" || die "nie przelaczono F0Group.${state}"
  log "${variant}, przebieg ${number}/${runs}"
  for ((waited = 0; waited < csv_timeout; ++waited)); do
    if [[ -s "${csv_dir}/provider.csv" && -s "${csv_dir}/consumer.csv" ]]; then
      break
    fi
    sleep 1
  done
  # Off konczy oba procesy, wiec pliki sa juz zamkniete.
  set_group_state Off || die "nie przelaczono F0Group.Off"
  wait_probe_exit || warn "procesy probe nadal dzialaja po F0Group.Off"
  cp "${csv_dir}"/*.csv "${out}/" || warn "brak CSV po ${waited} s"
}

for ((number = 1; number <= runs; ++number)); do
  measure handler LatencyHandler "${number}"
  measure poll LatencyPoll "${number}"
done

eval_rc=0
python3 -I "${FCW_SCRIPTS_DIR}/lib/f1_latency_eval.py" "${run_dir}" \
  --runs "$((2 * runs))" | tee "${summary}" || eval_rc=$?
if [[ "${eval_rc}" -eq 0 ]]; then
  log "PASS (podsumowanie: ${summary})"
  exit 0
fi
die "FAIL (logi: ${run_dir})"
