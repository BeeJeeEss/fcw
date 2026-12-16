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
fcw_fg_log="${fcw_run_dir}/fg.log"
# D-042 (F3-04): log konsoli platformy (wyjscie run.sh -R) w czasie przebiegu
# lezy w /dev/shm kontenera (tmpfs 64 MB), bo zapis na dysk WSL2 zatrzymywal
# aplikacje na 4-15 ms (F3-01). fcw_stop.sh kopiuje go do .run/ara_loader.log
# (fcw_save_log), takze po bledzie. --log-on-disk: od razu .run/ara_loader.log.
fcw_disk_loader_log="${fcw_run_dir}/ara_loader.log"
fcw_shm_dir="/dev/shm/fcw_run"
fcw_shm_loader_log="${fcw_shm_dir}/ara_loader.log"
# Najmniej wolnego miejsca w /dev/shm przed startem (MB). Log rosnie o ok.
# FCW_SHM_MB_PER_MIN na minute pracy pary (pomiar F3-04, config/README.md).
fcw_shm_min_free_mb="${FCW_SHM_MIN_FREE_MB:-24}"
fcw_log_on_disk=0
# Biezacy log: kopia z pamieci, jesli przebieg w pamieci jeszcze trwa
# (fcw_stop.sh w osobnym wywolaniu), inaczej plik w .run.
if [[ -f "${fcw_shm_loader_log}" ]]; then
  fcw_loader_log="${fcw_shm_loader_log}"
else
  fcw_loader_log="${fcw_disk_loader_log}"
fi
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

# fcw_shm_check: przed startem w pamieci. Pozostalosc po poprzednim przebiegu
# (nieudana kopia zostala wtedy zgloszona jako blad) usuwa z ostrzezeniem,
# potem wymaga ${fcw_shm_min_free_mb} MB wolnych w /dev/shm.
fcw_shm_check() {
  local free_mb
  if [[ -e "${fcw_shm_dir}" ]]; then
    warn "usuwam pozostalosc poprzedniego przebiegu: ${fcw_shm_dir}"
    rm -rf "${fcw_shm_dir}" 2>/dev/null || run_sudo rm -rf "${fcw_shm_dir}" \
      || die "nie usunieto ${fcw_shm_dir}"
  fi
  free_mb="$(df -Pm /dev/shm | awk 'NR == 2 {print $4}')"
  [[ "${free_mb}" =~ ^[0-9]+$ ]] || die "nie odczytano miejsca w /dev/shm"
  [[ "${free_mb}" -ge "${fcw_shm_min_free_mb}" ]] \
    || die "/dev/shm: wolne ${free_mb} MB < ${fcw_shm_min_free_mb} MB" \
      "(du -sh /dev/shm/*; FCW_SHM_MIN_FREE_MB)"
  log "/dev/shm: wolne ${free_mb} MB"
}

# fcw_save_log: po zatrzymaniu emd kopiuje log z /dev/shm do
# ${fcw_disk_loader_log}, porownuje kopie z oryginalem i sprzata /dev/shm.
# Kod 1 przy nieudanej kopii (oryginal zostaje w /dev/shm). Bez logu w
# pamieci: nic do zrobienia, kod 0.
fcw_save_log() {
  local waited=0 tmp
  [[ -f "${fcw_shm_loader_log}" ]] || return 0
  # Zapisujacy run.sh -R konczy sie chwile po emd.
  while pgrep -f "${ARA_SYSROOT}/run.sh -R" >/dev/null; do
    if [[ "${waited}" -ge 50 ]]; then
      warn "run.sh -R dziala nadal po 10 s; kopiuje log mimo to"
      break
    fi
    sleep 0.2
    waited=$((waited + 1))
  done
  mkdir -p "${fcw_run_dir}" || return 1
  tmp="${fcw_disk_loader_log}.part"
  if cp -- "${fcw_shm_loader_log}" "${tmp}" \
    && cmp -s -- "${fcw_shm_loader_log}" "${tmp}" \
    && mv -f -- "${tmp}" "${fcw_disk_loader_log}"; then
    log "log z pamieci skopiowany: ${fcw_disk_loader_log}" \
      "($(stat -c %s "${fcw_disk_loader_log}") B)"
    rm -rf "${fcw_shm_dir}"
    fcw_loader_log="${fcw_disk_loader_log}"
    return 0
  fi
  rm -f -- "${tmp}"
  warn "BLAD: kopia ${fcw_shm_loader_log} -> ${fcw_disk_loader_log} nieudana;" \
    "oryginal zostaje w ${fcw_shm_dir}"
  return 1
}

# fcw_start_platform LIMIT_S: run.sh -R w tle (log ${fcw_loader_log}, w
# pamieci albo z --log-on-disk na dysku), czeka na emd. Ustawia
# fcw_loader_pid. Przy bledzie konczy skrypt (die).
fcw_start_platform() {
  local limit="$1" waited=0
  if [[ "${fcw_log_on_disk}" -eq 1 ]]; then
    fcw_loader_log="${fcw_disk_loader_log}"
  else
    fcw_shm_check
    mkdir -p "${fcw_shm_dir}"
    fcw_loader_log="${fcw_shm_loader_log}"
  fi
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
