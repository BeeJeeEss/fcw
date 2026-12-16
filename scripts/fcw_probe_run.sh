#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F3-04: przebieg z odbiorca testowym (tests/integration, sonda) na
# Machine1: sonda(-y) w FcwTestGroup(2), stan pary FcwGroup, opcjonalny
# sygnal, obserwacja, zatrzymanie. Log konsoli i CSV sond w /dev/shm
# (D-042), kopia po zatrzymaniu. Zapisuje operator.csv i clock.csv
# (tests/integration/README.md). Na hoscie przechodzi do kontenera CAPI,
# potem kopiuje wyniki poza repo i opcjonalnie uruchamia konwerter i ocene.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"
# shellcheck source=lib/fcw_run_common.sh
source "${FCW_SCRIPTS_DIR}/lib/fcw_run_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") --scenario PLIK [opcje]

  1. scripts/fcw_deploy.sh fcw --test-receiver (para i odbiorca testowy)
  2. start platformy (log konsoli w /dev/shm/fcw_run), probnik zegarow
  3. sonda 1: FcwTestGroup.Capture (fcw_test_receiver_process,
     CSV /dev/shm/fcw_test/capture.csv); z --probes 2 takze
     FcwTestGroup2.Capture (capture2.csv); czeka na kRunning sond
  4. ${fcw_group}.STAN, czeka na kRunning procesow stanu
  5. opcjonalnie: sygnal do aplikacji (--signal), zadanie stanu (--request)
  6. obserwacja do --observe s od kRunning pary
  7. sondy Off (SIGTERM od EMD), potem scripts/fcw_stop.sh (para Off,
     stop emd, kopia logu), kopia CSV z /dev/shm/fcw_test, sprzatanie
Kroki 7 ida takze po bledzie. Sondy dzialaja niezaleznie od ${fcw_group}.

Opcje:
  --scenario PLIK     scenariusz .csv (w repo albo poza nim; z hosta plik
                      spoza repo i PLIK.expected.csv obok trafiaja do
                      config/fcw/.probe/); wymagane poza --state none
  --state STAN        Running (domyslnie), ProviderOnly, ConsumerOnly albo
                      none (bez pary: tylko sondy)
  --probes N          1 (domyslnie) albo 2 niezalezne sondy
  --probe2-after-signal
                      sonda 2 startuje zaraz po sygnale (recovery
                      --peer-capture), nie w kroku 3; wymaga --probes 2
  --signal APP:SYG    APP radar_provider, fcw_consumer albo fcw_test_receiver
                      (sonda 1); SYG KILL, TERM, SEGV albo ABRT. Czas
                      scienny brany tuz przed kill() w procesie roota
  --signal-after S    sygnal S s po kRunning pary (domyslnie 10)
  --request STAN      zadanie operatora ${fcw_group}.STAN (Off,
                      ProviderOnly, ConsumerOnly, Running), wpis request
  --request-after S   zadanie S s po kRunning pary (domyslnie 20)
  --observe S         koniec obserwacji S s po kRunning pary (domyslnie 60)
  --no-deploy         pomin krok 1 (para z odbiorca juz wdrozona)
  --clean             pelny build od zera
  --log-on-disk       log konsoli od razu w .run (przebieg porownawczy)
  --log-task NAZWA    katalog wynikow na hoscie (domyslnie probe)
  --evaluate          na hoscie: extract_logs.py (bez --max-log-lag-ns, z
                      clock.csv z pomiaru), evaluate.py sequence --updates
                      (gdy jest wzorzec) i fcw_frame_lag.py; wyniki w eval.txt
  -h, --help          ta pomoc

Logi: config/fcw/.run/ (ara_loader.log, capture*.csv, operator.csv,
clock.csv, steps.txt, state.txt, probe_stop.txt, stop.txt, fg.log), z hosta
kopia w \${FCW_LOG_DIR:-fcw_logs}/f3/NAZWA/<czas>-<STAN>.
Kod wyjscia: 0 = sondy i para zakonczone kodem 0, log i CSV skopiowane w
calosci (z capture_end), para wznowiona po sygnale; 1 = blad. Wynik oceny
(--evaluate) jest w eval.txt i nie zmienia kodu.
EOF
}

probe_shm_dir="/dev/shm/fcw_test"
probe_procs=(fcw_test_receiver_process fcw_test_receiver2_process)
probe_groups=(FcwTestGroup FcwTestGroup2)
probe_files=(capture.csv capture2.csv)
probe_task_root="$(realpath -m "${FCW_LOG_DIR:-${FCW_ROOT}/../fcw_logs}/f3")"
probe_stage_dir="${FCW_ROOT}/config/fcw/.probe"

scenario=""
state="Running"
probes=1
probe2_after_signal=0
signal_spec=""
signal_after=10
request=""
request_after=20
observe=60
deploy=1
clean=0
log_task="probe"
evaluate=0
boot_timeout=60
run_timeout=30
args=("$@")
while [[ $# -gt 0 ]]; do
  case "$1" in
    --scenario | --state | --signal | --request | --log-task)
      [[ $# -ge 2 ]] || die "$1 wymaga argumentu"
      case "$1" in
        --scenario) scenario="$2" ;;
        --state) state="$2" ;;
        --signal) signal_spec="$2" ;;
        --request) request="$2" ;;
        *) log_task="$2" ;;
      esac
      shift
      ;;
    --probes | --signal-after | --request-after | --observe)
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || die "$1 wymaga liczby > 0"
      case "$1" in
        --probes) probes="$2" ;;
        --signal-after) signal_after="$2" ;;
        --request-after) request_after="$2" ;;
        *) observe="$2" ;;
      esac
      shift
      ;;
    --probe2-after-signal) probe2_after_signal=1 ;;
    --no-deploy) deploy=0 ;;
    --clean) clean=1 ;;
    --log-on-disk) fcw_log_on_disk=1 ;;
    --evaluate) evaluate=1 ;;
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

[[ "${probes}" == 1 || "${probes}" == 2 ]] || die "--probes: 1 albo 2"
[[ "${probe2_after_signal}" -eq 0 || ("${probes}" -eq 2 && -n "${signal_spec}") ]] \
  || die "--probe2-after-signal wymaga --probes 2 i --signal"
[[ "${log_task}" =~ ^[a-z0-9][a-z0-9.-]*$ ]] \
  || die "--log-task: male litery, cyfry, kropka i minus, jest '${log_task}'"
pair=1
if [[ "${state}" == none ]]; then
  pair=0
  [[ -z "${signal_spec}${request}" ]] || die "--state none: bez --signal i --request"
else
  procs="$(fcw_state_procs "${state}")" \
    || die "--state: Running, ProviderOnly, ConsumerOnly albo none, jest '${state}'"
fi
signal_app=""
signal_name=""
if [[ -n "${signal_spec}" ]]; then
  [[ "${signal_spec}" =~ ^(radar_provider|fcw_consumer|fcw_test_receiver):(KILL|TERM|SEGV|ABRT)$ ]] \
    || die "--signal APP:SYG, np. radar_provider:KILL, jest '${signal_spec}'"
  signal_app="${signal_spec%%:*}"
  signal_name="SIG${signal_spec#*:}"
  [[ "${signal_after}" -lt "${observe}" ]] \
    || die "--signal-after musi byc mniejsze niz --observe"
fi
if [[ -n "${request}" ]]; then
  [[ "${request}" =~ ^(Off|ProviderOnly|ConsumerOnly|Running)$ ]] \
    || die "--request: Off, ProviderOnly, ConsumerOnly albo Running"
  [[ "${request_after}" -lt "${observe}" ]] \
    || die "--request-after musi byc mniejsze niz --observe"
fi

scenario_abs=""
if [[ -n "${scenario}" ]]; then
  if [[ "${scenario}" != /* && ! -e "${scenario}" ]]; then
    scenario="${FCW_ROOT}/${scenario}"
  fi
  scenario_abs="$(realpath -e -- "${scenario}" 2>/dev/null)" \
    || die "brak pliku scenariusza: ${scenario}"
  [[ -f "${scenario_abs}" && "${scenario_abs}" == *.csv ]] \
    || die "scenariusz musi byc plikiem .csv: ${scenario_abs}"
elif [[ "${pair}" -eq 1 ]]; then
  die "brak --scenario PLIK"
fi

# Host: scenariusz spoza repo do config/fcw/.probe (kontener widzi tylko
# repo), reszta w kontenerze, potem kopia wynikow i opcjonalna ocena.
if ! in_capi_container; then
  container_args=("${args[@]}")
  if [[ -n "${scenario_abs}" ]]; then
    if [[ "${scenario_abs}" != "${FCW_ROOT}/"* ]]; then
      rm -rf "${probe_stage_dir}"
      mkdir -p "${probe_stage_dir}"
      cp -- "${scenario_abs}" "${probe_stage_dir}/scenario.csv"
      if [[ -f "${scenario_abs%.csv}.expected.csv" ]]; then
        cp -- "${scenario_abs%.csv}.expected.csv" \
          "${probe_stage_dir}/scenario.expected.csv"
      fi
      scenario_abs="${probe_stage_dir}/scenario.csv"
    fi
    for i in "${!container_args[@]}"; do
      if [[ "${container_args[i]}" == "--scenario" ]]; then
        container_args[i + 1]="${FCW_IN_CONTAINER}/${scenario_abs#"${FCW_ROOT}"/}"
      fi
    done
  fi
  rc=0
  (reexec_in_container "${container_args[@]}") || rc=$?
  [[ -d "${fcw_host_run_dir}" ]] || exit "${rc}"
  label="${state}"
  [[ -z "${signal_spec}" ]] || label="${label}-${signal_app}-${signal_name}"
  [[ "${fcw_log_on_disk}" -eq 0 ]] || label="${label}-disk"
  dest="${probe_task_root}/${log_task}/$(date -u +%Y%m%dT%H%M%SZ)-${label}"
  mkdir -p "${dest}"
  cp -r "${fcw_host_run_dir}/." "${dest}/"
  if [[ -n "${scenario_abs}" ]]; then
    cp -- "${scenario_abs}" "${dest}/scenario.csv"
    expected="${scenario_abs%.csv}.expected.csv"
    [[ ! -f "${expected}" ]] || cp -- "${expected}" "${dest}/scenario.expected.csv"
  fi
  log "logi: ${dest}"
  if [[ "${evaluate}" -eq 1 && -f "${dest}/ara_loader.log" ]]; then
    bash "${FCW_SCRIPTS_DIR}/fcw_probe_eval.sh" "${dest}" \
      || warn "ocena: zob. ${dest}/eval.txt"
  fi
  [[ "${rc}" -eq 0 ]] && log "przebieg OK" || log "przebieg: BLAD (kod ${rc})"
  exit "${rc}"
fi
require_container_env

run_sudo true || die "sudo wymaga hasla; skrypt potrzebuje sudo -n"
if emd_running; then
  die "emd juz dziala; najpierw scripts/fcw_stop.sh"
fi
rm -rf "${fcw_run_dir}"
mkdir -p "${fcw_run_dir}"
state_file="${fcw_run_dir}/state.txt"
steps_file="${fcw_run_dir}/steps.txt"
operator_file="${fcw_run_dir}/operator.csv"
probe_stop_file="${fcw_run_dir}/probe_stop.txt"
operator_lines=()

step() {
  printf '%s %s\n' "$(date -u +%H:%M:%S.%3N)" "$*" >>"${steps_file}"
}

if [[ "${deploy}" -eq 1 ]]; then
  deploy_args=(fcw --test-receiver)
  [[ "${clean}" -eq 0 ]] || deploy_args+=(--clean)
  bash "${FCW_SCRIPTS_DIR}/fcw_deploy.sh" "${deploy_args[@]}" \
    || die "build albo wdrozenie nieudane (logi: ${fcw_run_dir})"
fi
[[ -d "${ARA_SYSROOT}/ara/swcls/Fcw" && -d "${ARA_SYSROOT}/ara/swcls/FcwTest" ]] \
  || die "para z odbiorca nie jest wdrozona; uruchom bez --no-deploy"
apps_mark="${FCW_IN_CONTAINER}/config/fcw/.build/fcw_apps_dir.txt"
apps_dir="$(cat "${apps_mark}" 2>/dev/null || echo '?')"
[[ "${apps_dir}" == "${FCW_IN_CONTAINER}/apps" ]] \
  || die "wdrozone sa aplikacje z ${apps_dir}, nie z apps/; uruchom bez --no-deploy"
{
  echo "state ${state}"
  echo "apps_dir ${apps_dir}"
  echo "scenario ${scenario_abs#"${FCW_IN_CONTAINER}"/}"
  echo "log $([[ "${fcw_log_on_disk}" -eq 1 ]] && echo disk || echo memory)"
  [[ -z "${scenario_abs}" ]] \
    || echo "scenario_sha256 $(sha256sum "${scenario_abs}" | cut -d' ' -f1)"
  echo "probes ${probes} probe2_after_signal ${probe2_after_signal}"
  echo "signal ${signal_spec:--} after_s ${signal_after}"
  echo "request ${request:--} after_s ${request_after}"
  echo "observe_s ${observe}"
} >"${state_file}"

if [[ -n "${scenario_abs}" ]]; then
  mkdir -p "${fcw_scenario_dir}"
  cp "${scenario_abs}" "${fcw_scenario_file}"
  chmod 0644 "${fcw_scenario_file}"
fi

# probe_request GRUPA STAN: jak fcw_set_state, dla dowolnej grupy.
probe_request() {
  local attempt out
  for attempt in 1 2 3 4 5; do
    if out="$(run_sudo "${ARA_SYSROOT}/run.sh" -c "$1.$2" 2>&1)"; then
      printf '%s\n' "${out}" >>"${fcw_fg_log}"
      return 0
    fi
    printf '%s\n' "${out}" >>"${fcw_fg_log}"
    [[ "${out}" != *"already in requested state"* ]] || return 0
    [[ "${out}" != *"During transition to the requested state"* ]] || return 1
    warn "run.sh -c $1.$2: proba ${attempt} nieudana"
    sleep 2
  done
  return 1
}

# wait_running LIMIT_S PROC... [--absent PROC...]: kRunning w logu EMD.
wait_running() {
  local limit="$1" waited
  shift
  for ((waited = 0; waited < limit * 5; ++waited)); do
    if python3 -I "${FCW_SCRIPTS_DIR}/lib/fcw_emd_log.py" running \
      "${fcw_loader_log}" "$@" >/dev/null; then
      return 0
    fi
    sleep 0.2
  done
  return 1
}

probe_started=(0 0)
# Sonda 1 zabita przez --signal fcw_test_receiver:SYG: bez SIGTERM od EMD i
# bez capture_end; kod wyjscia i koniec pliku sprawdzamy tylko dla reszty.
probe_killed=0
start_probe() {
  local i="$1"
  step "set ${probe_groups[i]}.Capture"
  probe_request "${probe_groups[i]}" Capture \
    || die "nie przelaczono ${probe_groups[i]}.Capture (${fcw_fg_log})"
  probe_started[i]=1
  wait_running "${run_timeout}" "${probe_procs[i]}" \
    || die "${probe_procs[i]} bez kRunning w ${run_timeout} s"
  step "${probe_procs[i]} kRunning"
  log "sonda $((i + 1)): ${probe_procs[i]} kRunning"
}

# Zatrzymanie sond (SIGTERM od EMD), kod wyjscia 0 z logu EMD.
probes_stopped=0
stop_probes() {
  local i rc=0 list=() waited
  [[ "${probes_stopped}" -eq 0 ]] || return 0
  probes_stopped=1
  for i in 0 1; do
    [[ "${probe_started[i]}" -eq 1 ]] || continue
    step "set ${probe_groups[i]}.Off"
    probe_request "${probe_groups[i]}" Off || {
      warn "nie przelaczono ${probe_groups[i]}.Off"
      rc=1
    }
    [[ "${i}" -eq 0 && "${probe_killed}" -eq 1 ]] \
      || list+=("${probe_procs[i]}")
  done
  [[ "${#list[@]}" -gt 0 ]] || return "${rc}"
  for ((waited = 0; waited < 50; ++waited)); do
    pgrep -x fcw_test_receiver >/dev/null || break
    sleep 0.2
  done
  if python3 -I "${FCW_SCRIPTS_DIR}/lib/fcw_emd_log.py" stopped \
    "${fcw_loader_log}" "${list[@]}" --max-stop-ms 2000 \
    | tee "${probe_stop_file}"; then
    log "sondy zakonczone kodem 0: ${list[*]}"
  else
    warn "sondy nie zakonczyly sie kodem 0 (${probe_stop_file})"
    rc=1
  fi
  return "${rc}"
}

clock_pid=""
stop_clock() {
  [[ -n "${clock_pid}" ]] || return 0
  kill -TERM "${clock_pid}" 2>/dev/null || true
  local rc=0
  wait "${clock_pid}" >>"${steps_file}" 2>&1 || rc=$?
  clock_pid=""
  [[ "${rc}" -eq 0 && -s "${fcw_run_dir}/clock.csv" ]] || {
    warn "clock.csv nie zapisany (kod ${rc})"
    return 1
  }
  step "clock $(tail -n 1 "${fcw_run_dir}/clock.csv")"
}

# Kopia CSV sond z /dev/shm: porownanie z oryginalem i capture_end.
copy_probe_csv() {
  local i rc=0 src dst
  [[ -d "${probe_shm_dir}" ]] || return 0
  for i in 0 1; do
    [[ "${probe_started[i]}" -eq 1 ]] || continue
    src="${probe_shm_dir}/${probe_files[i]}"
    dst="${fcw_run_dir}/${probe_files[i]}"
    if [[ ! -f "${src}" ]]; then
      warn "BLAD: brak ${src}"
      rc=1
      continue
    fi
    if run_sudo cat -- "${src}" >"${dst}.part" \
      && run_sudo cmp -s -- "${src}" "${dst}.part" \
      && mv -f -- "${dst}.part" "${dst}"; then
      log "CSV skopiowany: ${dst} ($(stat -c %s "${dst}") B," \
        "$(($(wc -l <"${dst}") - 1)) wierszy)"
      if [[ "${i}" -eq 0 && "${probe_killed}" -eq 1 ]]; then
        step "sonda 1 zabita: bez sprawdzenia capture_end"
      elif ! tail -n 1 "${dst}" | grep -q '^capture_end,'; then
        warn "BLAD: ${dst} bez capture_end na koncu"
        rc=1
      fi
    else
      rm -f -- "${dst}.part"
      warn "BLAD: kopia ${src} nieudana; oryginal zostaje w ${probe_shm_dir}"
      rc=1
    fi
  done
  [[ "${rc}" -ne 0 ]] || run_sudo rm -rf "${probe_shm_dir}" || rc=1
  return "${rc}"
}

write_operator() {
  {
    echo "kind,ns,app,pid,value"
    [[ "${#operator_lines[@]}" -eq 0 ]] || printf '%s\n' "${operator_lines[@]}"
  } >"${operator_file}"
}

shm_usage() {
  du -sk "${fcw_shm_dir}" "${probe_shm_dir}" 2>/dev/null \
    | awk '{printf "%s %s kB; ", $2, $1}'
  df -Pm /dev/shm | awk 'NR == 2 {printf "wolne %s MB\n", $4}'
}

platform_started=0
pair_started=0
final_state="Running"
finished=0
finish() {
  local rc=$?
  [[ "${finished}" -eq 0 ]] || exit "${rc}"
  finished=1
  if [[ "${platform_started}" -eq 1 ]]; then
    [[ "${rc}" -eq 0 ]] || log "zatrzymuje sondy i platforme po bledzie"
    step "shm przed stopem: $(shm_usage)"
    stop_probes || rc=1
    if [[ "${pair_started}" -eq 1 ]]; then
      bash "${FCW_SCRIPTS_DIR}/fcw_stop.sh" --state "${final_state}" || rc=1
    else
      bash "${FCW_SCRIPTS_DIR}/f0_stop.sh" --group "${fcw_group}" || rc=1
      fcw_save_log || rc=1
    fi
    fcw_loader_log="${fcw_disk_loader_log}"
    step "stop platformy kod ${rc}"
  fi
  stop_clock || rc=1
  copy_probe_csv || rc=1
  write_operator
  rm -rf "${fcw_scenario_dir}"
  step "koniec kod ${rc}"
  exit "${rc}"
}
trap finish EXIT

# Pozostalosc CSV po przerwanym przebiegu (blad zostal wtedy zgloszony).
if [[ -e "${probe_shm_dir}" ]]; then
  warn "usuwam pozostalosc poprzedniego przebiegu: ${probe_shm_dir}"
  run_sudo rm -rf "${probe_shm_dir}"
fi
mkdir -p "${probe_shm_dir}"
chmod 0777 "${probe_shm_dir}"

# Miejsce w /dev/shm (64 MB) na caly przebieg, pomiar F3-04 z 32 obiektami:
# log ok. 3,2 MB/min, CSV sondy ok. 3,0 MB/min; zapas 30 s na start i stop.
need_mb=$(((observe + 30) * (32 + 30 * probes) / 600 + 1))
[[ "${need_mb}" -le "${fcw_shm_min_free_mb}" ]] || fcw_shm_min_free_mb="${need_mb}"
platform_started=1
fcw_start_platform "${boot_timeout}"
python3 -I "${FCW_SCRIPTS_DIR}/lib/fcw_clock.py" "${fcw_run_dir}/clock.csv" \
  >"${fcw_run_dir}/clock.txt" 2>&1 &
clock_pid=$!
step "shm po starcie: $(shm_usage)"

start_probe 0
if [[ "${probes}" -eq 2 && "${probe2_after_signal}" -eq 0 ]]; then
  start_probe 1
fi

start_s="${SECONDS}"
pair_pids=""
if [[ "${pair}" -eq 1 ]]; then
  pair_started=1
  final_state="${state}"
  step "set ${fcw_group}.${state}"
  fcw_set_state "${state}" || die "nie przelaczono ${fcw_group}.${state}"
  absent=()
  for proc in "${fcw_provider_proc}" "${fcw_consumer_proc}"; do
    [[ " ${procs} " == *" ${proc} "* ]] || absent+=("${proc}")
  done
  read -r -a proc_list <<<"${procs}"
  running_args=("${proc_list[@]}")
  [[ "${#absent[@]}" -eq 0 ]] || running_args+=(--absent "${absent[@]}")
  wait_running "${run_timeout}" "${running_args[@]}" \
    || die "procesy ${procs} bez kRunning w ${run_timeout} s"
  start_s="${SECONDS}"
  pair_pids="$(pgrep -x 'radar_provider|fcw_consumer' | sort | tr '\n' ' ')"
  step "${procs} kRunning, pid ${pair_pids}"
  log "${fcw_group}.${state}: kRunning (${procs})"
fi

sleep_until() {
  local left=$(($1 - (SECONDS - start_s)))
  [[ "${left}" -le 0 ]] || sleep "${left}"
}

actions=()
[[ -z "${signal_spec}" ]] || actions+=("${signal_after} signal")
[[ -z "${request}" ]] || actions+=("${request_after} request")
mapfile -t actions < <(printf '%s\n' ${actions[@]+"${actions[@]}"} | sort -n)
rc_run=0
for action in ${actions[@]+"${actions[@]}"}; do
  [[ -n "${action}" ]] || continue
  read -r at kind <<<"${action}"
  sleep_until "${at}"
  case "${kind}" in
    signal)
      if [[ "${signal_app}" == fcw_test_receiver ]]; then
        pid="$(pgrep -f -- "--output ${probe_shm_dir}/${probe_files[0]}" | head -n 1)" \
          || die "brak procesu sondy 1"
      else
        pid="$(pgrep -x "${signal_app}")" || die "brak procesu ${signal_app}"
      fi
      # Czas scienny tuz przed kill(), w tym samym procesie roota.
      sig_ns="$(run_sudo python3 -I -c 'import os, signal, sys, time
pid = int(sys.argv[1])
sig = signal.Signals[sys.argv[2]]
t = time.time_ns()
os.kill(pid, sig)
print(t)' "${pid}" "${signal_name}")" || die "nie wyslano ${signal_name} do ${pid}"
      operator_lines+=("signal,${sig_ns},${signal_app},${pid},${signal_name}")
      [[ "${signal_app}" != fcw_test_receiver ]] || probe_killed=1
      step "${signal_name} ${signal_app} pid ${pid} ns ${sig_ns}"
      log "${signal_name} -> ${signal_app} (pid ${pid})"
      if [[ "${probe2_after_signal}" -eq 1 ]]; then
        start_probe 1
      fi
      if [[ "${signal_app}" != fcw_test_receiver ]]; then
        # FcwSM wznawia ${fcw_group}.Running (F2-16); czekamy na nowy PID.
        again=""
        for ((i = 0; i < 100; ++i)); do
          sleep 0.1
          again="$(pgrep -x "${signal_app}")" && [[ "${again}" != "${pid}" ]] \
            && wait_running 1 "${signal_app}_process" \
            && break
          again=""
        done
        step "po ${signal_name}: ${signal_app} kRunning pid ${again:-brak}"
        if [[ -z "${again}" ]]; then
          warn "${signal_app} nie wrocil do kRunning w 10 s po ${signal_name}"
          rc_run=1
        fi
        final_state="Running"
      fi
      ;;
    request)
      req_ns="$(date +%s%N)"
      operator_lines+=("request,${req_ns},,,${request}")
      step "request ${fcw_group}.${request} ns ${req_ns}"
      fcw_set_state "${request}" || {
        warn "nie przelaczono ${fcw_group}.${request}"
        rc_run=1
      }
      final_state="${request}"
      [[ "${request}" != Off ]] || final_state="Running"
      ;;
  esac
done

sleep_until "${observe}"
observe_ns="$(date +%s%N)"
operator_lines+=("observe,${observe_ns},,,")
step "observe ns ${observe_ns}"
if [[ "${pair}" -eq 1 && -n "${pair_pids}" && "${signal_app}" == fcw_test_receiver ]]; then
  now_pids="$(pgrep -x 'radar_provider|fcw_consumer' | sort | tr '\n' ' ')"
  step "pid pary po awarii sondy: ${now_pids} (na starcie ${pair_pids})"
  if [[ "${now_pids}" != "${pair_pids}" ]]; then
    warn "awaria sondy zmienila procesy pary: ${pair_pids}-> ${now_pids}"
    rc_run=1
  fi
fi
for i in 0 1; do
  if [[ "${probe_started[i]}" -eq 1 && ! ("${signal_app}" == fcw_test_receiver && "${i}" -eq 0) ]]; then
    pgrep -f -- "--output ${probe_shm_dir}/${probe_files[i]}" >/dev/null \
      || { warn "sonda $((i + 1)) nie dziala przed zatrzymaniem"; rc_run=1; }
  fi
done
log "koniec obserwacji (${observe} s), zatrzymuje"
exit "${rc_run}"
