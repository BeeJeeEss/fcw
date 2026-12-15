#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F1-09: StartFindService przy roznej kolejnosci startu na Machine1 (REQ-23).
# Kolejnosc wymusza Execution Management: kolejne stany ContractProbeGroup,
# bez EXECUTION-DEPENDENCY i bez opoznien w programie.
# Na hoscie przechodzi do kontenera, potem kopiuje logi poza repo.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") [opcje] [-h|--help]

Para probna apps/f1_contract_probe, stany ContractProbeGroup:
  a  nadawca pierwszy:   ProviderOnly, 4 s, Both, Off
  b  odbiorca pierwszy:  ConsumerOnly, 4 s, Both, Off
  c  bez nadawcy:        ConsumerOnly, 4 s, Off (SIGTERM w czasie szukania)
  d  zamkniecie naraz:   Both, usluga znaleziona, Off; wiele cykli, bo
     StopFindService moze sie zakleszczyc, gdy w tej samej chwili znika
     nadawca (SKILL.md capi-integration, sekcja k)
Wynik: scripts/lib/f1_find_service_eval.py (czas od OfferService do handlera,
watek i liczba wywolan; kod wyjscia i czas zamkniecia odbiorcy).

Opcje:
  --clean           pelny build od zera
  --no-deploy       aplikacja jest juz wdrozona, bez builda
  --repeat N        ile razy powtorzyc a, b i c (domyslnie 1)
  --stop-cycles N   liczba cykli d (domyslnie 20; 0 = pomin)
  --boot-timeout S  limit czekania na emd (domyslnie 60)
  -h, --help        ta pomoc

Logi: apps/f1_contract_probe/.run/, z hosta takze
\${FCW_LOG_DIR}/f1/find_service (domyslnie fcw_logs/f1/find_service obok repo).

Kod wyjscia: 0 = PASS, 1 = FAIL lub blad.
EOF
}

clean=0
deploy=1
repeat=1
stop_cycles=20
boot_timeout=60
args=("$@")
while [[ $# -gt 0 ]]; do
  case "$1" in
    --clean) clean=1 ;;
    --no-deploy) deploy=0 ;;
    --repeat | --boot-timeout)
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || die "$1 wymaga liczby > 0"
      if [[ "$1" == --repeat ]]; then repeat="$2"; else boot_timeout="$2"; fi
      shift
      ;;
    --stop-cycles)
      [[ $# -ge 2 && "$2" =~ ^(0|[1-9][0-9]*)$ ]] || die "$1 wymaga liczby"
      stop_cycles="$2"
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
  host_log_dir="${FCW_LOG_DIR:-${FCW_ROOT}/../fcw_logs}/f1/find_service"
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
# Odstep miedzy startami; nadawca wysyla listy dopiero 8 s po swoim starcie
# (f1_contract_provider_order_config), wiec odbiorca zdazy na wszystkie.
start_gap=4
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

# run_case PRZYPADEK NUMER STAN_POCZATKOWY PIERWSZY_PROCES [STAN_KONCOWY]
run_case() {
  local name="$1_$2" first_state="$3" first="$4" second_state="${5:-}"
  local case_dir="${run_dir}/${name}" waited
  mkdir -p "${case_dir}"
  run_sudo rm -rf "${record_dir}"
  mkdir -p "${record_dir}"

  log "${name}: ContractProbeGroup.${first_state}"
  set_group_state "${first_state}" "${fg_log}" \
    || die "nie przelaczono ContractProbeGroup.${first_state}"
  sleep "${start_gap}"
  # Dowod, ze pierwszy proces przetrwa zmiane stanu (ten sam pid).
  cp "${record_dir}/${first}.txt" "${case_dir}/${first}_before.txt" \
    || die "${name}: proces ${first} nie zapisal rekordow"
  if [[ -n "${second_state}" ]]; then
    log "${name}: ContractProbeGroup.${second_state}, czekam na dane"
    set_group_state "${second_state}" "${fg_log}" \
      || die "nie przelaczono ContractProbeGroup.${second_state}"
    for ((waited = 0; waited < data_timeout; ++waited)); do
      [[ "$(done_count)" -lt 2 ]] || break
      sleep 1
    done
    # Czas na ewentualne nadmiarowe probki i wywolania handlera.
    sleep 1
  fi
  set_group_state Off "${fg_log}" \
    || die "nie przelaczono ContractProbeGroup.Off"
  wait_probe_stopped || warn "${name}: procesy nie zakonczyly sie w 10 s"
  cp "${record_dir}"/*.txt "${case_dir}/" || warn "brak plikow z rekordami"
}

# run_stop_cycle NUMER: oba procesy naraz w gore i w dol.
run_stop_cycle() {
  local name="d_$1" waited
  local case_dir="${run_dir}/${name}"
  mkdir -p "${case_dir}"
  run_sudo rm -rf "${record_dir}"
  mkdir -p "${record_dir}"
  set_group_state Both "${fg_log}" \
    || die "${name}: nie przelaczono ContractProbeGroup.Both"
  for ((waited = 0; waited < 50; ++waited)); do
    ! grep -qs '^E subscribed ' "${record_dir}/consumer.txt" || break
    sleep 0.2
  done
  set_group_state Off "${fg_log}" \
    || die "${name}: nie przelaczono ContractProbeGroup.Off"
  wait_probe_stopped || warn "${name}: procesy nie zakonczyly sie w 10 s"
  cp "${record_dir}"/*.txt "${case_dir}/" || warn "brak plikow z rekordami"
}

trap probe_cleanup EXIT
start_platform "${loader_log}" "${boot_timeout}"
for ((number = 1; number <= repeat; ++number)); do
  run_case a "${number}" ProviderOnly provider Both
  run_case b "${number}" ConsumerOnly consumer Both
  run_case c "${number}" ConsumerOnly consumer
done
log "d: ${stop_cycles} cykli Both -> Off"
for ((number = 1; number <= stop_cycles; ++number)); do
  run_stop_cycle "${number}"
done

eval_rc=0
python3 -I "${FCW_SCRIPTS_DIR}/lib/f1_find_service_eval.py" "${run_dir}" \
  --repeat "${repeat}" --stop-cycles "${stop_cycles}" \
  | tee "${summary}" || eval_rc=$?
if [[ "${eval_rc}" -ne 0 ]]; then
  die "FAIL (logi: ${run_dir})"
fi
log "PASS (podsumowanie: ${summary})"
