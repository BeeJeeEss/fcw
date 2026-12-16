#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F2-01: buduje, wdraza i uruchamia pare FCW (radar_provider + fcw_consumer)
# na Machine1 jedna komenda (D-024). Zatrzymanie: scripts/fcw_stop.sh.
# Na hoscie przechodzi do kontenera CAPI, potem kopiuje logi poza repo.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"
# shellcheck source=lib/fcw_run_common.sh
source "${FCW_SCRIPTS_DIR}/lib/fcw_run_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") --scenario PLIK [opcje]

  1. scripts/fcw_deploy.sh fcw (build z CAPI i -Werror, wdrozenie Machine1)
  2. PLIK -> ${fcw_scenario_file} (argument --scenario Providera w
     manifescie, D-021)
  3. start platformy (run.sh -R), ${fcw_group}.STAN
  4. czeka, az procesy stanu zglosza kRunning (log EMD)
Platforma dziala dalej; zatrzymanie: scripts/fcw_stop.sh (albo --duration).

Opcje:
  --scenario PLIK   plik scenariusza .csv w repo (np. data/scenarios/x.csv),
                    sciezka wzgledna albo bezwzgledna; wymagane
  --state STAN      Running (oba procesy, domyslnie), ProviderOnly,
                    ConsumerOnly
  --stubs           atrapy z apps/f1_contract_probe/fcw_stubs zamiast apps/
  --clean           pelny build od zera
  --no-deploy       pomin krok 1 (para jest juz wdrozona)
  --duration S      po S s od kRunning wywolaj fcw_stop.sh (wynik w kodzie)
  --boot-timeout S  limit czekania na emd (domyslnie 60)
  --run-timeout S   limit czekania na kRunning (domyslnie 30)
  --log-on-disk     log konsoli od razu w .run (przebieg porownawczy);
                    domyslnie w /dev/shm/fcw_run, kopia przy fcw_stop.sh
                    (D-042)
  -h, --help        ta pomoc

Logi: config/fcw/.run/ (build.log, config.log, ara_loader.log, fg.log,
state.txt), z hosta kopia w \${FCW_LOG_DIR:-fcw_logs}/f2/<czas>-<STAN>.
Kod wyjscia: 0 = procesy dzialaja (albo, z --duration, zatrzymane z kodem 0),
1 = blad.
EOF
}

scenario=""
state="Running"
stubs=0
clean=0
deploy=1
duration=""
boot_timeout=60
run_timeout=30
args=("$@")
while [[ $# -gt 0 ]]; do
  case "$1" in
    --scenario)
      [[ $# -ge 2 ]] || die "--scenario wymaga pliku"
      scenario="$2"
      shift
      ;;
    --state)
      [[ $# -ge 2 ]] || die "--state wymaga nazwy"
      state="$2"
      shift
      ;;
    --stubs) stubs=1 ;;
    --clean) clean=1 ;;
    --no-deploy) deploy=0 ;;
    --log-on-disk) fcw_log_on_disk=1 ;;
    --duration | --boot-timeout | --run-timeout)
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || die "$1 wymaga liczby > 0"
      case "$1" in
        --duration) duration="$2" ;;
        --boot-timeout) boot_timeout="$2" ;;
        *) run_timeout="$2" ;;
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
procs="$(fcw_state_procs "${state}")" \
  || die "--state: Running, ProviderOnly albo ConsumerOnly, jest '${state}'"
[[ -n "${scenario}" ]] || die "brak --scenario PLIK"

# Plik musi byc w repo: tylko repo jest widoczne w kontenerze
# (${FCW_IN_CONTAINER}). Na hoscie i w kontenerze ta sama regula.
scenario_abs="$(realpath -e -- "${scenario}" 2>/dev/null)" \
  || die "brak pliku scenariusza: ${scenario}"
[[ -f "${scenario_abs}" && "${scenario_abs}" == "${FCW_ROOT}/"* ]] \
  || die "scenariusz musi byc plikiem w repo ${FCW_ROOT}: ${scenario_abs}"
scenario_rel="${scenario_abs#"${FCW_ROOT}"/}"

# Host: reszta w kontenerze (podpowloka, bo reexec robi exec), potem kopia.
if ! in_capi_container; then
  container_args=("${args[@]}")
  # Sciezka scenariusza jako bezwzgledna w kontenerze.
  for i in "${!container_args[@]}"; do
    if [[ "${container_args[i]}" == "--scenario" ]]; then
      container_args[i + 1]="${FCW_IN_CONTAINER}/${scenario_rel}"
    fi
  done
  rc=0
  (reexec_in_container "${container_args[@]}") || rc=$?
  if [[ -d "${fcw_host_run_dir}" ]]; then
    name="$(date -u +%Y%m%dT%H%M%SZ)-${state}"
    [[ "${stubs}" -eq 0 ]] || name="${name}-stubs"
    # Zostaje w .run, zeby fcw_stop.sh dopisal logi do tego samego katalogu.
    printf '%s\n' "${name}" >"${fcw_host_run_dir}/log_name"
    fcw_copy_logs
  fi
  exit "${rc}"
fi
require_container_env

run_sudo true || die "sudo wymaga hasla; skrypt potrzebuje sudo -n"
if emd_running; then
  die "emd juz dziala; najpierw scripts/fcw_stop.sh"
fi
# Od tego miejsca blad sprzata ${fcw_scenario_dir} (F2-13a).
platform_started=0
stop_on_exit=1
keep_scenario=0
cleanup() {
  local rc=$?
  if [[ "${platform_started}" -eq 1 && "${stop_on_exit}" -eq 1 ]]; then
    log "zatrzymuje platforme po bledzie"
    bash "${FCW_SCRIPTS_DIR}/fcw_stop.sh" --state "${state}" \
      || warn "fcw_stop.sh nieudany"
  fi
  # Platforma dzialajaca po wyjsciu potrzebuje pliku scenariusza (start
  # Providera); wtedy usuwa go scripts/fcw_stop.sh.
  [[ "${keep_scenario}" -eq 1 ]] || rm -rf "${fcw_scenario_dir}"
  exit "${rc}"
}
trap cleanup EXIT

# Stare logi nie moga udawac nowych.
rm -rf "${fcw_run_dir}"
mkdir -p "${fcw_run_dir}"
state_file="${fcw_run_dir}/state.txt"

if [[ "${deploy}" -eq 1 ]]; then
  deploy_args=(fcw)
  [[ "${clean}" -eq 0 ]] || deploy_args+=(--clean)
  [[ "${stubs}" -eq 0 ]] \
    || deploy_args+=(--apps-dir apps/f1_contract_probe/fcw_stubs)
  bash "${FCW_SCRIPTS_DIR}/fcw_deploy.sh" "${deploy_args[@]}" \
    || die "build albo wdrozenie nieudane (logi: ${fcw_run_dir})"
fi
[[ -d "${ARA_SYSROOT}/ara/swcls/Fcw" ]] \
  || die "para FCW nie jest wdrozona; uruchom bez --no-deploy"
apps_mark="${FCW_IN_CONTAINER}/config/fcw/.build/fcw_apps_dir.txt"
apps_dir="$(cat "${apps_mark}" 2>/dev/null || echo '?')"
if [[ "${stubs}" -eq 1 && "${apps_dir}" != */fcw_stubs ]]; then
  die "--stubs, ale wdrozone sa aplikacje z ${apps_dir}; uruchom bez --no-deploy"
fi
if [[ "${stubs}" -eq 0 && "${apps_dir}" == */fcw_stubs ]]; then
  die "wdrozone sa atrapy; uruchom bez --no-deploy albo z --stubs"
fi
{
  echo "state ${state}"
  echo "apps_dir ${apps_dir}"
  echo "scenario ${scenario_rel}"
  echo "log $([[ "${fcw_log_on_disk}" -eq 1 ]] && echo disk || echo memory)"
  echo "scenario_sha256 $(sha256sum "${scenario_abs}" | cut -d' ' -f1)"
} >"${state_file}"

# Provider czyta plik jako root z argumentu manifestu (stala sciezka), wiec
# kopia, a nie zmiana manifestu przy kazdym scenariuszu.
mkdir -p "${fcw_scenario_dir}"
cp "${scenario_abs}" "${fcw_scenario_file}"
chmod 0644 "${fcw_scenario_file}"

platform_started=1
fcw_start_platform "${boot_timeout}"

fcw_set_state "${state}" || die "nie przelaczono ${fcw_group}.${state}"
log "${fcw_group}.${state}; czekam na kRunning: ${procs}"

absent=()
for proc in "${fcw_provider_proc}" "${fcw_consumer_proc}"; do
  [[ " ${procs} " == *" ${proc} "* ]] || absent+=("${proc}")
done
eval_running() {
  local -a cmd
  read -r -a cmd <<<"${procs}"
  [[ "${#absent[@]}" -eq 0 ]] || cmd+=(--absent "${absent[@]}")
  python3 -I "${FCW_SCRIPTS_DIR}/lib/fcw_emd_log.py" running \
    "${fcw_loader_log}" "${cmd[@]}"
}
ok=0
for ((waited = 0; waited < run_timeout; ++waited)); do
  if eval_running >/dev/null; then
    ok=1
    break
  fi
  # Zakonczony proces nie wroci do Running (PROCESS-IS-NOT-SELF-TERMINATING).
  if grep -qE "(${procs// /|}) \{ [0-9]+ \} Terminated with exit code" \
    "${fcw_loader_log}"; then
    break
  fi
  sleep 1
done
eval_running | tee -a "${state_file}" || true
[[ "${ok}" -eq 1 ]] \
  || die "procesy nie osiagnely kRunning albo sie zakonczyly" \
    "(log: ${fcw_loader_log})"
log "kRunning: ${procs}"

if [[ -z "${duration}" ]]; then
  stop_on_exit=0
  keep_scenario=1
  log "dziala; zatrzymanie: scripts/fcw_stop.sh"
  exit 0
fi
log "czekam ${duration} s"
sleep "${duration}"
stop_on_exit=0
bash "${FCW_SCRIPTS_DIR}/fcw_stop.sh" --state "${state}"
