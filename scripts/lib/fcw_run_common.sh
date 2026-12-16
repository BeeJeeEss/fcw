#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F2-01: wspolne stale i kroki scripts/fcw_run.sh i scripts/fcw_stop.sh
# (wdrozenie FCW z config/fcw, D-024). Do source po lib/capi_common.sh.

# Nazwy z config/fcw/model (function group i procesy).
fcw_group="FcwGroup"
fcw_provider_proc="radar_provider_process"
fcw_consumer_proc="fcw_consumer_process"
# Ten sam plik co PROCESS-ARGUMENT --scenario w
# config/fcw/model/machine1/radar_provider_deployment.arxml.
fcw_scenario_dir="/tmp/fcw_run"
fcw_scenario_file="${fcw_scenario_dir}/scenario.csv"
# Logi uruchomienia w repo (config/fcw/.gitignore) i poza repo na hoscie.
fcw_host_run_dir="${FCW_ROOT}/config/fcw/.run"
fcw_run_dir="${FCW_IN_CONTAINER}/config/fcw/.run"
fcw_loader_log="${fcw_run_dir}/ara_loader.log"
fcw_fg_log="${fcw_run_dir}/fg.log"
fcw_host_log_root="$(realpath -m "${FCW_LOG_DIR:-${FCW_ROOT}/../fcw_logs}/f2")"

# Procesy uruchamiane w stanie: fcw_state_procs STAN
fcw_state_procs() {
  case "$1" in
    Running) echo "${fcw_provider_proc} ${fcw_consumer_proc}" ;;
    ProviderOnly) echo "${fcw_provider_proc}" ;;
    ConsumerOnly) echo "${fcw_consumer_proc}" ;;
    *) return 1 ;;
  esac
}

fcw_process_alive() {
  local stat
  stat="$(ps -o stat= -p "$1" 2>/dev/null)" || return 1
  [[ -n "${stat}" && "${stat}" != Z* ]]
}

# Host: kopiuje .run do fcw_logs/f2/<nazwa z .run/log_name>.
fcw_copy_logs() {
  local name dest
  [[ -d "${fcw_host_run_dir}" ]] || return 0
  name="$(cat "${fcw_host_run_dir}/log_name" 2>/dev/null || true)"
  [[ "${name}" =~ ^[A-Za-z0-9_.-]+$ ]] \
    || name="unknown-$(date -u +%Y%m%dT%H%M%SZ)"
  dest="${fcw_host_log_root}/${name}"
  mkdir -p "${dest}"
  cp -r "${fcw_host_run_dir}/." "${dest}/"
  log "logi: ${dest}"
}

# fcw_set_state STAN: kilka prob, jak w F0-06 (shell_request_client nie
# zawsze przyjmuje zadanie od razu po starcie emd). Blad samego przejscia
# (np. proces stanu skonczyl sie przed kRunning) bez ponawiania: kolejna
# proba uruchomilaby proces jeszcze raz i ukryla przyczyne (F2-13).
fcw_set_state() {
  local attempt out
  for attempt in 1 2 3 4 5; do
    if out="$(run_sudo "${ARA_SYSROOT}/run.sh" -c "${fcw_group}.$1" 2>&1)"; then
      printf '%s\n' "${out}" >>"${fcw_fg_log}"
      return 0
    fi
    printf '%s\n' "${out}" >>"${fcw_fg_log}"
    # F2-16: FcwGroup ma wlasna maszyne FcwSM, wiec SMD zwraca blad
    # (kAlreadyInState), gdy grupa jest juz w zadanym stanie. Cel osiagniety.
    if [[ "${out}" == *"already in requested state"* ]]; then
      return 0
    fi
    if [[ "${out}" == *"During transition to the requested state"* ]]; then
      warn "run.sh -c ${fcw_group}.$1: blad przejscia, bez ponawiania" \
        "(${fcw_fg_log})"
      return 1
    fi
    warn "run.sh -c ${fcw_group}.$1: proba ${attempt} nieudana"
    sleep 2
  done
  return 1
}

# fcw_start_platform LIMIT_S: run.sh -R w tle (log ${fcw_loader_log}),
# czeka na emd. Ustawia fcw_loader_pid. Przy bledzie konczy skrypt (die).
fcw_start_platform() {
  local limit="$1" waited=0
  log "start: sudo run.sh -R (log: ${fcw_loader_log})"
  setsid sudo -n "${ARA_SYSROOT}/run.sh" -R >"${fcw_loader_log}" 2>&1 \
    </dev/null &
  fcw_loader_pid=$!
  until emd_running; do
    fcw_process_alive "${fcw_loader_pid}" \
      || die "run.sh -R zakonczyl sie przed startem emd (log: ${fcw_loader_log})"
    [[ "${waited}" -lt "${limit}" ]] || die "emd nie wystartowal w ${limit} s"
    sleep 1
    waited=$((waited + 1))
  done
  log "emd dziala (po ${waited} s)"
}

# fcw_log_count REGEX: liczba trafien w logu EMD (linie bywaja sklejone,
# wiec grep -o, nie grep -c).
fcw_log_count() {
  { grep -oE "$1" "${fcw_loader_log}" 2>/dev/null || true; } | wc -l
}

# fcw_wait_log REGEX N LIMIT_S: czeka na co najmniej N trafien REGEX.
fcw_wait_log() {
  local regex="$1" count="$2" limit="$3" waited=0
  until [[ "$(fcw_log_count "${regex}")" -ge "${count}" ]]; do
    [[ "${waited}" -lt $((limit * 10)) ]] || return 1
    sleep 0.1
    waited=$((waited + 1))
  done
}
