#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# Wspolne kroki prob apps/f1_contract_probe (f1_contract_run.sh,
# f1_find_service_run.sh): start i stop platformy, stan ContractProbeGroup.
# Do source po lib/capi_common.sh, tylko w kontenerze.

# Ta sama sciezka co kRecordDir w common/probe_common.h.
record_dir="/tmp/fcw_f1_contract"
platform_started=0

process_alive() {
  local stat
  stat="$(ps -o stat= -p "$1" 2>/dev/null)" || return 1
  [[ -n "${stat}" && "${stat}" != Z* ]]
}

# Dla `trap probe_cleanup EXIT`.
probe_cleanup() {
  local rc=$?
  if [[ "${platform_started}" -eq 1 ]]; then
    bash "${FCW_SCRIPTS_DIR}/f0_stop.sh" --group ContractProbeGroup \
      || warn "f0_stop.sh nieudany"
  fi
  run_sudo rm -rf "${record_dir}"
  exit "${rc}"
}

# set_group_state STAN LOG
set_group_state() {
  local state="$1" log_file="$2" attempt
  for attempt in 1 2 3 4 5; do
    if run_sudo "${ARA_SYSROOT}/run.sh" -c "ContractProbeGroup.${state}" \
      >>"${log_file}" 2>&1; then
      return 0
    fi
    warn "run.sh -c ContractProbeGroup.${state}: proba ${attempt} nieudana"
    sleep 2
  done
  return 1
}

# start_platform LOG LIMIT_S
start_platform() {
  local log_file="$1" limit="$2" waited=0 loader_pid
  log "start: sudo ${ARA_SYSROOT}/run.sh -R (log: ${log_file})"
  setsid sudo -n "${ARA_SYSROOT}/run.sh" -R >"${log_file}" 2>&1 </dev/null &
  loader_pid=$!
  platform_started=1
  until emd_running; do
    process_alive "${loader_pid}" \
      || die "run.sh -R zakonczyl sie przed startem emd (log: ${log_file})"
    [[ "${waited}" -lt "${limit}" ]] \
      || die "emd nie wystartowal w ${limit} s (log: ${log_file})"
    sleep 1
    waited=$((waited + 1))
  done
  log "emd dziala (po ${waited} s)"
}

# Ile procesow zapisalo zdarzenie "done".
done_count() {
  cat "${record_dir}"/*.txt 2>/dev/null | grep -c '^E done ' || true
}

# Czeka do 10 s, az znikna procesy proby.
wait_probe_stopped() {
  local waited
  for ((waited = 0; waited < 50; ++waited)); do
    pgrep -f 'bin/f1_contract_' >/dev/null || return 0
    sleep 0.2
  done
  return 1
}
