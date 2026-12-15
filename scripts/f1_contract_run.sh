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
# shellcheck source=lib/f1_probe_common.sh
source "${FCW_SCRIPTS_DIR}/lib/f1_probe_common.sh"

run_dir="${FCW_IN_CONTAINER}/apps/f1_contract_probe/.run"
loader_log="${run_dir}/ara_loader.log"
fg_log="${run_dir}/fg.log"
summary="${run_dir}/summary.txt"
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

trap probe_cleanup EXIT

run_sudo rm -rf "${record_dir}"
mkdir -p "${record_dir}"

start_platform "${loader_log}" "${boot_timeout}"

set_group_state Running "${fg_log}" \
  || die "nie przelaczono ContractProbeGroup.Running"
log "ContractProbeGroup.Running, czekam na dane"
for ((waited = 0; waited < data_timeout; ++waited)); do
  [[ "$(done_count)" -lt 3 ]] || break
  sleep 1
done
# Czas na ewentualne nadmiarowe probki po ostatnim Get().
sleep 1
set_group_state Off "${fg_log}" \
  || die "nie przelaczono ContractProbeGroup.Off"
wait_probe_stopped || warn "procesy proby nie zakonczyly sie w 10 s"

cp "${record_dir}"/*.txt "${run_dir}/" || warn "brak plikow z rekordami"
eval_rc=0
python3 -I "${FCW_SCRIPTS_DIR}/lib/f1_contract_eval.py" "${run_dir}" \
  | tee "${summary}" || eval_rc=$?
if [[ "${eval_rc}" -ne 0 ]]; then
  die "FAIL (logi: ${run_dir})"
fi
log "PASS (podsumowanie: ${summary})"
