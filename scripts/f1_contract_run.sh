#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F1-07: proba kontraktu FCW (model/*.arxml) przez ara::com na Machine1,
# jedna komenda od builda do wyniku. Para probna: apps/f1_contract_probe.
# Na hoscie przechodzi do kontenera, potem kopiuje logi poza repo.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") [opcje] [-h|--help]

  1. scripts/fcw_deploy.sh f1_contract_probe (build z -Werror, wdrozenie)
  2. start platformy, ContractProbeGroup.Running, ok. 15 s wymiany danych
  3. ContractProbeGroup.Off, stop platformy
  4. wynik kazdego przypadku: scripts/lib/f1_contract_eval.py

Po probie na Machine1 zostaje wdrozone f1_contract_probe. Powrot do F0:
scripts/f0_config.sh.

Opcje:
  --clean           pelny build od zera
  --no-deploy       pomin krok 1 (aplikacja jest juz wdrozona)
  --boot-timeout S  limit czekania na emd (domyslnie 60)
  -h, --help        ta pomoc

Logi: apps/f1_contract_probe/.run/, z hosta takze
\${FCW_LOG_DIR}/f1/contract (domyslnie fcw_logs/f1/contract obok repo).

Kod wyjscia: 0 = PASS, 1 = FAIL lub blad.
EOF
}

clean=0
deploy=1
boot_timeout=60
args=("$@")
while [[ $# -gt 0 ]]; do
  case "$1" in
    --clean) clean=1 ;;
    --no-deploy) deploy=0 ;;
    --boot-timeout)
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || die "$1 wymaga liczby > 0"
      boot_timeout="$2"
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

# Host: proba w kontenerze (podpowloka, bo reexec robi exec), potem kopia.
if ! in_capi_container; then
  host_run_dir="${FCW_ROOT}/apps/f1_contract_probe/.run"
  host_log_dir="${FCW_LOG_DIR:-${FCW_ROOT}/../fcw_logs}/f1/contract"
  rc=0
  (reexec_in_container ${args[@]+"${args[@]}"}) || rc=$?
  if [[ -d "${host_run_dir}" ]]; then
    rm -rf "${host_log_dir}"
    mkdir -p "${host_log_dir}"
    cp -r "${host_run_dir}/." "${host_log_dir}/"
    log "logi skopiowane do ${host_log_dir}"
  fi
  exit "${rc}"
fi
require_container_env

run_dir="${FCW_IN_CONTAINER}/apps/f1_contract_probe/.run"
# Ta sama sciezka co kRecordDir w common/probe_common.h.
record_dir="/tmp/fcw_f1_contract"
loader_log="${run_dir}/ara_loader.log"
fg_log="${run_dir}/fg.log"
summary="${run_dir}/summary.txt"
run_sh="${ARA_SYSROOT}/run.sh"
# Dane sa gotowe po ok. 13 s: spozniony odbiorca startuje po 12 s.
data_timeout=40

run_sudo true || die "sudo wymaga hasla; skrypt potrzebuje sudo -n"
if emd_running; then
  die "emd juz dziala; najpierw scripts/f0_stop.sh"
fi
# Stare wyniki nie moga udawac nowych.
rm -rf "${run_dir}"
mkdir -p "${run_dir}"

if [[ "${deploy}" -eq 1 ]]; then
  deploy_args=(f1_contract_probe)
  [[ "${clean}" -eq 0 ]] || deploy_args+=(--clean)
  bash "${FCW_SCRIPTS_DIR}/fcw_deploy.sh" "${deploy_args[@]}" \
    || die "FAIL: build albo wdrozenie (logi: ${run_dir})"
fi
[[ -d "${ARA_SYSROOT}/ara/swcls/FcwContractProbe" ]] \
  || die "f1_contract_probe nie jest wdrozone; uruchom bez --no-deploy"

process_alive() {
  local stat
  stat="$(ps -o stat= -p "$1" 2>/dev/null)" || return 1
  [[ -n "${stat}" && "${stat}" != Z* ]]
}

platform_started=0
cleanup() {
  local rc=$?
  if [[ "${platform_started}" -eq 1 ]]; then
    bash "${FCW_SCRIPTS_DIR}/f0_stop.sh" --group ContractProbeGroup \
      || warn "f0_stop.sh nieudany"
  fi
  run_sudo rm -rf "${record_dir}"
  exit "${rc}"
}
trap cleanup EXIT

set_group_state() {
  local state="$1" attempt
  for attempt in 1 2 3 4 5; do
    if run_sudo "${run_sh}" -c "ContractProbeGroup.${state}" \
      >>"${fg_log}" 2>&1; then
      return 0
    fi
    warn "run.sh -c ContractProbeGroup.${state}: proba ${attempt} nieudana"
    sleep 2
  done
  return 1
}

run_sudo rm -rf "${record_dir}"
mkdir -p "${record_dir}"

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

set_group_state Running || die "nie przelaczono ContractProbeGroup.Running"
log "ContractProbeGroup.Running, czekam na dane"
for ((waited = 0; waited < data_timeout; ++waited)); do
  done_count="$(cat "${record_dir}"/*.txt 2>/dev/null | grep -c '^E done ' \
    || true)"
  [[ "${done_count}" -lt 3 ]] || break
  sleep 1
done
# Czas na ewentualne nadmiarowe probki po ostatnim Get().
sleep 1
set_group_state Off || die "nie przelaczono ContractProbeGroup.Off"
for ((waited = 0; waited < 10; ++waited)); do
  pgrep -f 'bin/f1_contract_' >/dev/null || break
  sleep 1
done

cp "${record_dir}"/*.txt "${run_dir}/" || warn "brak plikow z rekordami"
eval_rc=0
python3 -I "${FCW_SCRIPTS_DIR}/lib/f1_contract_eval.py" "${run_dir}" \
  | tee "${summary}" || eval_rc=$?
if [[ "${eval_rc}" -ne 0 ]]; then
  die "FAIL (logi: ${run_dir})"
fi
log "PASS (podsumowanie: ${summary})"
