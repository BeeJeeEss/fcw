#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F3-04, F3-07: przebieg z odbiorca testowym (tests/integration, sonda) na
# Machine1: sonda(-y) w FcwTestGroup(2), stan pary FcwGroup, opcjonalne
# sygnaly (pojedynczy, seria, oba naraz, drugi w fazie wznowienia), zadania
# stanu z ponowieniem po nadpisaniu, obserwacja, zatrzymanie. Log konsoli i
# CSV sond w /dev/shm (D-042), kopia po zatrzymaniu. Zapisuje operator.csv i
# clock.csv (tests/integration/README.md). Na hoscie przechodzi do kontenera
# CAPI, potem kopiuje wyniki poza repo i opcjonalnie uruchamia ocene.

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
  4. ${fcw_group}.STAN, czeka na kRunning procesow stanu (z --expect-fail
     bez czekania: proces stanu konczy sie bledem przed kRunning)
  5. opcjonalnie: sygnaly (--signal), zadanie stanu (--request), pozna
     sonda 2 (--probe2-at)
  6. obserwacja do --observe s od kRunning pary, co najmniej --settle s
     po ostatniej akcji
  7. sondy Off (SIGTERM od EMD), potem scripts/fcw_stop.sh (para Off,
     stop emd, kopia logu), kopia CSV z /dev/shm/fcw_test, sprzatanie
Kroki 7 ida takze po bledzie. Sondy dzialaja niezaleznie od ${fcw_group}.
Wznowienia po awarii robi tylko platforma (FcwSM, D-040); skrypt ponawia
tylko wlasne zadania stanu (--request-retry).

Opcje:
  --scenario PLIK     scenariusz .csv (w repo albo poza nim; z hosta plik
                      spoza repo i PLIK.expected.csv obok trafiaja do
                      config/fcw/.probe/); wymagane poza --state none i
                      --scenario-missing
  --scenario-missing  bez pliku: Provider dostaje z manifestu sciezke
                      ${fcw_scenario_file}, ktorej nie ma (REQ-13/27);
                      wlacza --expect-fail
  --expect-fail       para nie dochodzi do kRunning (np. invalid_header.csv);
                      to nie jest blad przebiegu, ale kRunning Providera
                      jest bledem; czasy akcji licza sie od zadania STAN
  --state STAN        Running (domyslnie), ProviderOnly, ConsumerOnly albo
                      none (bez pary: tylko sondy)
  --probes N          1 (domyslnie) albo 2 niezalezne sondy
  --probe2-after-signal
                      sonda 2 startuje zaraz po pierwszym sygnale (recovery
                      --peer-capture), nie w kroku 3; wymaga --probes 2
  --probe2-at S       sonda 2 startuje S s po kRunning pary, bez sygnalu
                      (pozny odbiorca, REQ-24); wymaga --probes 2
  --signal APP:SYG    APP radar_provider, fcw_consumer albo fcw_test_receiver
                      (sonda 1); SYG KILL, TERM, SEGV albo ABRT. Mozna podac
                      wiele razy (kolejnosc wysylania). Czas scienny brany
                      tuz przed kill() w procesie roota, osobno dla kazdego
  --signal-after S    pierwszy sygnal S s po kRunning pary (domyslnie 10)
  --signal-mode TRYB  series (domyslnie): kazdy nastepny sygnal --signal-gap s
                      po kRunning wznowienia poprzedniego; both: dwa sygnaly
                      do obu aplikacji w jednej operacji; overlap: drugi
                      sygnal --overlap-delay-ms po koncu pierwszego procesu
                      (log EMD), przed kRunning jego nastepcy
  --signal-gap S      przerwa w series (domyslnie 2)
  --overlap-delay-ms MS
                      opoznienie drugiego sygnalu w overlap (domyslnie 300)
  --request STAN      zadanie operatora ${fcw_group}.STAN (Off,
                      ProviderOnly, ConsumerOnly, Running), wpis request
  --request-after S   zadanie S s po kRunning pary (domyslnie 20)
  --request-after-exit MS
                      zadanie MS ms po koncu procesu ostatniego sygnalu
                      (log EMD), zamiast --request-after
  --request-retry     gdy zadanie nadpisze wznowienie (start zatrzymanego
                      procesu po zadaniu), skrypt czeka na kRunning (z
                      --expect-fail na start) nowego procesu i ponawia
                      zadanie raz; kazde zadanie ma wpis request
  --fail-retry-ms MS  z --expect-fail: ponowienie MS ms po przewidywanym
                      starcie nastepnej proby (koniec biezacej + 1000 ms
                      Sleep FcwSM; domyslnie 8)
  --settle S          obserwacja co najmniej S s po ostatniej akcji
                      (domyslnie 6)
  --observe S         koniec obserwacji S s po kRunning pary (domyslnie 60)
  --no-deploy         pomin krok 1 (para z odbiorca juz wdrozona)
  --clean             pelny build od zera
  --log-on-disk       log konsoli od razu w .run (przebieg porownawczy)
  --log-task NAZWA    katalog wynikow na hoscie (domyslnie probe)
  --evaluate          na hoscie: extract_logs.py (bez --max-log-lag-ns, z
                      clock.csv z pomiaru), evaluate.py sequence --updates
                      (gdy jest wzorzec), fcw_frame_lag.py i zgodnosc
                      operator.csv z logiem EMD; wyniki w eval.txt
  -h, --help          ta pomoc

Logi: config/fcw/.run/ (ara_loader.log, capture*.csv, operator.csv,
clock.csv, steps.txt, state.txt, probe_stop.txt, stop.txt, fg.log), z hosta
kopia w \${FCW_LOG_DIR:-fcw_logs}/f3/NAZWA/<czas>-<STAN>[-...].
Kod wyjscia: 0 = przebieg zgodny z planem: sondy i procesy zatrzymywane
zakonczone kodem 0, log i CSV skopiowane w calosci (z capture_end), para
wznowiona po kazdym sygnale, ostatnie zadanie osiagnelo stan grupy bez
pozniejszego startu zatrzymanych procesow, z --expect-fail Provider bez
kRunning; 1 = blad (w steps.txt "BLAD PLANU"). Gdy Provider nie oferowal
uslugi (--expect-fail, ConsumerOnly bez sygnalu), SIGABRT
odbiorcy przy zamykaniu z asercja g_NSomeipRuntime w CAPI i pelnym CSV
(capture_end) nie zmienia kodu: wpis "ZNANY BLAD" w steps.txt. Wynik oceny
(--evaluate) jest w eval.txt i nie zmienia kodu.
EOF
}

probe_shm_dir="/dev/shm/fcw_test"
probe_procs=(fcw_test_receiver_process fcw_test_receiver2_process)
probe_groups=(FcwTestGroup FcwTestGroup2)
probe_files=(capture.csv capture2.csv)
probe_task_root="$(realpath -m "${FCW_LOG_DIR:-${FCW_ROOT}/../fcw_logs}/f3")"
probe_stage_dir="${FCW_ROOT}/config/fcw/.probe"
watch_py="${FCW_SCRIPTS_DIR}/lib/fcw_emd_watch.py"

scenario=""
scenario_missing=0
expect_fail=0
state="Running"
probes=1
probe2_after_signal=0
probe2_at=""
signal_specs=()
signal_after=10
signal_mode="series"
signal_gap=2
overlap_delay_ms=300
request=""
request_after=20
request_after_exit=""
request_retry=0
fail_retry_ms=8
settle=6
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
    --scenario | --state | --signal | --request | --log-task | --signal-mode)
      [[ $# -ge 2 ]] || die "$1 wymaga argumentu"
      case "$1" in
        --scenario) scenario="$2" ;;
        --state) state="$2" ;;
        --signal) signal_specs+=("$2") ;;
        --request) request="$2" ;;
        --signal-mode) signal_mode="$2" ;;
        *) log_task="$2" ;;
      esac
      shift
      ;;
    --probes | --signal-after | --request-after | --observe | --probe2-at | \
      --signal-gap | --overlap-delay-ms | --request-after-exit | --settle | \
      --fail-retry-ms)
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || die "$1 wymaga liczby > 0"
      case "$1" in
        --probes) probes="$2" ;;
        --signal-after) signal_after="$2" ;;
        --request-after) request_after="$2" ;;
        --probe2-at) probe2_at="$2" ;;
        --signal-gap) signal_gap="$2" ;;
        --overlap-delay-ms) overlap_delay_ms="$2" ;;
        --request-after-exit) request_after_exit="$2" ;;
        --settle) settle="$2" ;;
        --fail-retry-ms) fail_retry_ms="$2" ;;
        *) observe="$2" ;;
      esac
      shift
      ;;
    --probe2-after-signal) probe2_after_signal=1 ;;
    --scenario-missing) scenario_missing=1 ;;
    --expect-fail) expect_fail=1 ;;
    --request-retry) request_retry=1 ;;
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

nsig="${#signal_specs[@]}"
[[ "${scenario_missing}" -eq 0 ]] || expect_fail=1
[[ "${probes}" == 1 || "${probes}" == 2 ]] || die "--probes: 1 albo 2"
[[ "${probe2_after_signal}" -eq 0 || ("${probes}" -eq 2 && "${nsig}" -gt 0) ]] \
  || die "--probe2-after-signal wymaga --probes 2 i --signal"
[[ -z "${probe2_at}" || ("${probes}" -eq 2 && "${probe2_after_signal}" -eq 0) ]] \
  || die "--probe2-at wymaga --probes 2, bez --probe2-after-signal"
[[ "${log_task}" =~ ^[a-z0-9][a-z0-9.-]*$ ]] \
  || die "--log-task: male litery, cyfry, kropka i minus, jest '${log_task}'"
pair=1
if [[ "${state}" == none ]]; then
  pair=0
  [[ "${nsig}" -eq 0 && -z "${request}" && "${expect_fail}" -eq 0 ]] \
    || die "--state none: bez --signal, --request i --expect-fail"
else
  procs="$(fcw_state_procs "${state}")" \
    || die "--state: Running, ProviderOnly, ConsumerOnly albo none, jest '${state}'"
fi
sig_apps=()
sig_names=()
for spec in ${signal_specs[@]+"${signal_specs[@]}"}; do
  [[ "${spec}" =~ ^(radar_provider|fcw_consumer|fcw_test_receiver):(KILL|TERM|SEGV|ABRT)$ ]] \
    || die "--signal APP:SYG, np. radar_provider:KILL, jest '${spec}'"
  sig_apps+=("${spec%%:*}")
  sig_names+=("SIG${spec#*:}")
done
case "${signal_mode}" in
  series) ;;
  both | overlap)
    [[ "${nsig}" -eq 2 && "${sig_apps[0]}" != "${sig_apps[1]}" \
      && " ${sig_apps[*]} " != *" fcw_test_receiver "* ]] \
      || die "--signal-mode ${signal_mode}: dwa --signal, radar_provider i fcw_consumer"
    ;;
  *) die "--signal-mode: series, both albo overlap" ;;
esac
[[ "${expect_fail}" -eq 0 || "${nsig}" -eq 0 ]] \
  || die "--expect-fail: bez --signal (para nie dochodzi do kRunning)"
if [[ "${nsig}" -gt 0 ]]; then
  [[ "${signal_after}" -lt "${observe}" ]] \
    || die "--signal-after musi byc mniejsze niz --observe"
fi
if [[ -n "${request}" ]]; then
  [[ "${request}" =~ ^(Off|ProviderOnly|ConsumerOnly|Running)$ ]] \
    || die "--request: Off, ProviderOnly, ConsumerOnly albo Running"
  if [[ -n "${request_after_exit}" ]]; then
    [[ "${nsig}" -gt 0 && " ${sig_apps[*]} " != *" fcw_test_receiver "* ]] \
      || die "--request-after-exit wymaga --signal do aplikacji pary"
    [[ "${signal_mode}" == series ]] \
      || die "--request-after-exit tylko z --signal-mode series"
  else
    [[ "${request_after}" -lt "${observe}" ]] \
      || die "--request-after musi byc mniejsze niz --observe"
  fi
else
  [[ -z "${request_after_exit}" && "${request_retry}" -eq 0 ]] \
    || die "--request-after-exit i --request-retry wymagaja --request"
fi

scenario_abs=""
if [[ "${scenario_missing}" -eq 1 ]]; then
  [[ -z "${scenario}" ]] || die "--scenario-missing: bez --scenario"
elif [[ -n "${scenario}" ]]; then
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
  [[ "${scenario_missing}" -eq 0 ]] || label="${label}-missing"
  [[ "${scenario_missing}" -eq 1 || "${expect_fail}" -eq 0 ]] || label="${label}-fail"
  if [[ "${nsig}" -eq 1 ]]; then
    label="${label}-${sig_apps[0]}-${sig_names[0]}"
  elif [[ "${nsig}" -gt 1 ]]; then
    label="${label}-${signal_mode}${nsig}"
    if [[ "${signal_mode}" == series ]]; then
      same=1
      for a in "${sig_apps[@]}"; do
        [[ "${a}" == "${sig_apps[0]}" ]] || same=0
      done
      if [[ "${same}" -eq 1 ]]; then
        label="${label}-${sig_apps[0]}"
      else
        label="${label}-mixed"
      fi
    fi
  fi
  if [[ -n "${request}" ]]; then
    label="${label}-req${request}"
    [[ -z "${request_after_exit}" ]] || label="${label}${request_after_exit}ms"
  fi
  [[ -z "${probe2_at}" ]] || label="${label}-late${probe2_at}s"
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
  if [[ "${scenario_missing}" -eq 1 ]]; then
    echo "scenario MISSING ${fcw_scenario_file}"
  else
    echo "scenario ${scenario_abs#"${FCW_IN_CONTAINER}"/}"
  fi
  echo "log $([[ "${fcw_log_on_disk}" -eq 1 ]] && echo disk || echo memory)"
  [[ -z "${scenario_abs}" ]] \
    || echo "scenario_sha256 $(sha256sum "${scenario_abs}" | cut -d' ' -f1)"
  echo "expect_fail ${expect_fail}"
  echo "probes ${probes} probe2_after_signal ${probe2_after_signal}" \
    "probe2_at_s ${probe2_at:--}"
  echo "signal ${signal_specs[*]:--} after_s ${signal_after} mode ${signal_mode}" \
    "gap_s ${signal_gap} overlap_delay_ms ${overlap_delay_ms}"
  echo "request ${request:--} after_s ${request_after}" \
    "after_exit_ms ${request_after_exit:--} retry ${request_retry}" \
    "fail_retry_ms ${fail_retry_ms}"
  echo "observe_s ${observe} settle_s ${settle}"
} >"${state_file}"

rm -rf "${fcw_scenario_dir}"
if [[ -n "${scenario_abs}" ]]; then
  mkdir -p "${fcw_scenario_dir}"
  cp "${scenario_abs}" "${fcw_scenario_file}"
  chmod 0644 "${fcw_scenario_file}"
fi
if [[ "${scenario_missing}" -eq 1 && -e "${fcw_scenario_file}" ]]; then
  die "${fcw_scenario_file} istnieje mimo --scenario-missing"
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

# watch TRYB PROC ARG: fcw_emd_watch.py na biezacym logu.
watch() {
  python3 -I "${watch_py}" "$1" "${fcw_loader_log}" "$2" "$3"
}

# wait_watch LIMIT_S TRYB PROC ARG: czeka na wynik watch, wypisuje go.
wait_watch() {
  local limit="$1" waited out
  shift
  for ((waited = 0; waited < limit * 10; ++waited)); do
    if out="$(watch "$@")"; then
      printf '%s\n' "${out}"
      return 0
    fi
    sleep 0.1
  done
  return 1
}

now_ns() {
  date +%s%N
}

# sleep_until_ns NS: czeka do chwili NS (czas scienny).
sleep_until_ns() {
  local left_ms=$((($1 - $(now_ns)) / 1000000))
  [[ "${left_ms}" -le 0 ]] || sleep "$((left_ms / 1000)).$(printf '%03d' $((left_ms % 1000)))"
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

# probe_abort_known: F3-07, tylko gdy Provider nigdy nie oferowal uslugi
# (--expect-fail albo brak startu radar_provider_process w logu, np. stan
# ConsumerOnly bez sygnalu). Odbiorca testowy po zapisaniu capture_end konczy sie
# SIGABRT z asercja w CAPI (nsomeip_runtime.cpp, g_NSomeipRuntime != nullptr).
# Zapis sondy jest pelny, wiec przebieg pary zostaje oceniany; wpis
# "ZNANY BLAD" w steps.txt. Kazda inna niezgodnosc sond jest bledem.
probe_abort_known() {
  local i line pid
  [[ "${expect_fail}" -eq 1 ]] \
    || ! watch start-after radar_provider_process 0 >/dev/null 2>&1 \
    || return 1
  grep -q "Assertion \`g_NSomeipRuntime != nullptr' failed" "${fcw_loader_log}" \
    </dev/null || return 1
  while read -r line; do
    [[ "${line}" == *"exit_code=0 "* ]] && continue
    [[ "${line}" == fcw_test_receiver_process\ pid=* ]] || return 1
    pid="${line#*pid=}"
    pid="${pid%% *}"
    grep -q "fcw_test_receiver_process { ${pid} } Terminated by signal { 6 }" \
      "${fcw_loader_log}" </dev/null || return 1
  done <"${probe_stop_file}"
  for i in 0 1; do
    [[ "${probe_started[i]}" -eq 1 ]] || continue
    run_sudo tail -n 1 -- "${probe_shm_dir}/${probe_files[i]}" </dev/null \
      | grep -q '^capture_end,' || return 1
  done
  step "ZNANY BLAD: odbiorca SIGABRT przy zamykaniu (asercja g_NSomeipRuntime" \
    "w CAPI), capture_end zapisany; $(tr '\n' ';' <"${probe_stop_file}")"
  return 0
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
  elif probe_abort_known; then
    warn "sonda: SIGABRT przy zamykaniu bez uslugi Providera (asercja" \
      "g_NSomeipRuntime w CAPI, capture_end zapisany); znany blad, bez" \
      "wplywu na kod (${probe_stop_file})"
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

# Stan dla fcw_stop.sh z procesow pary dzialajacych przy zatrzymaniu
# (fcw_stop.sh sprawdza kod 0 po SIGTERM od EMD dla procesow tego stanu).
# Gdy nic nie dziala (np. po zadaniu Off), zatrzymanie jak bez pary.
alive_state() {
  local p c
  p="$(pgrep -x radar_provider >/dev/null && echo 1 || echo 0)"
  c="$(pgrep -x fcw_consumer >/dev/null && echo 1 || echo 0)"
  case "${p}${c}" in
    11) echo Running ;;
    10) echo ProviderOnly ;;
    01) echo ConsumerOnly ;;
    *) echo none ;;
  esac
}

platform_started=0
pair_started=0
finished=0
finish() {
  local rc=$? final_state
  [[ "${finished}" -eq 0 ]] || exit "${rc}"
  finished=1
  if [[ "${platform_started}" -eq 1 ]]; then
    [[ "${rc}" -eq 0 ]] || log "zatrzymuje sondy i platforme po bledzie"
    step "shm przed stopem: $(shm_usage)"
    stop_probes || rc=1
    final_state="none"
    [[ "${pair_started}" -eq 0 ]] || final_state="$(alive_state)"
    step "stop pary: stan ${final_state}"
    if [[ "${final_state}" != none ]]; then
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
# log ok. 3,2 MB/min, CSV sondy ok. 3,0 MB/min; zapas 30 s na start i stop,
# do tego --settle i ok. 4 s na kazdy sygnal.
run_s=$((observe + settle + 4 * nsig + 30))
need_mb=$((run_s * (32 + 30 * probes) / 600 + 1))
[[ "${need_mb}" -le "${fcw_shm_min_free_mb}" ]] || fcw_shm_min_free_mb="${need_mb}"
platform_started=1
fcw_start_platform "${boot_timeout}"
python3 -I "${FCW_SCRIPTS_DIR}/lib/fcw_clock.py" "${fcw_run_dir}/clock.csv" \
  >"${fcw_run_dir}/clock.txt" 2>&1 &
clock_pid=$!
step "shm po starcie: $(shm_usage)"

start_probe 0
if [[ "${probes}" -eq 2 && "${probe2_after_signal}" -eq 0 && -z "${probe2_at}" ]]; then
  start_probe 1
fi

start_s="${SECONDS}"
pair_pids=""
if [[ "${pair}" -eq 1 ]]; then
  pair_started=1
  step "set ${fcw_group}.${state}"
  if [[ "${expect_fail}" -eq 1 ]]; then
    # Proces stanu konczy sie bledem przed kRunning: run.sh -c zwraca blad
    # przejscia, a FcwSM ponawia start (F2-16). Oczekiwane. Jedna proba:
    # kolejne zadania Running mieszalyby sie z petla wznowien FcwSM.
    if out="$(run_sudo "${ARA_SYSROOT}/run.sh" -c "${fcw_group}.${state}" 2>&1)"; then
      step "${fcw_group}.${state}: run.sh -c bez bledu"
    else
      step "${fcw_group}.${state}: blad przejscia (oczekiwany)"
    fi
    printf '%s\n' "${out}" >>"${fcw_fg_log}"
    start_s="${SECONDS}"
    log "${fcw_group}.${state} zadany, para bez kRunning (--expect-fail)"
  else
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
fi

sleep_until() {
  local left=$(($1 - (SECONDS - start_s)))
  [[ "${left}" -le 0 ]] || sleep "${left}"
}

rc_run=0
plan_fail() {
  warn "$*"
  step "BLAD PLANU: $*"
  rc_run=1
}

# app_pid APP: biezacy PID aplikacji (sonda 1 po sciezce CSV).
app_pid() {
  local out
  if [[ "$1" == fcw_test_receiver ]]; then
    out="$(pgrep -f -- "--output ${probe_shm_dir}/${probe_files[0]}")" || return 1
  else
    out="$(pgrep -x "$1")" || return 1
  fi
  [[ "$(wc -l <<<"${out}")" -eq 1 ]] || return 1
  printf '%s\n' "${out}"
}

# kill_now PID SYG [PID SYG]: jeden proces roota, czas scienny tuz przed
# kazdym kill(); wypisuje czasy w kolejnosci.
kill_now() {
  run_sudo python3 -I -c 'import os, signal, sys, time
args = sys.argv[1:]
times = []
for pid, name in zip(args[0::2], args[1::2]):
    sig = signal.Signals[name]
    times.append(time.time_ns())
    os.kill(int(pid), sig)
print(" ".join(str(t) for t in times))' "$@"
}

sig_pids=()
sig_ns=()
exit_ns=()
restart_pids=()
restart_running_ns=()
last_exit_ns=""
last_signal_ns=""

record_signal() {
  local i="$1" pid="$2" ns="$3"
  sig_pids[i]="${pid}"
  sig_ns[i]="${ns}"
  last_signal_ns="${ns}"
  operator_lines+=("signal,${ns},${sig_apps[i]},${pid},${sig_names[i]}")
  [[ "${sig_apps[i]}" != fcw_test_receiver ]] || probe_killed=1
  step "${sig_names[i]} ${sig_apps[i]} pid ${pid} ns ${ns}"
  log "${sig_names[i]} -> ${sig_apps[i]} (pid ${pid})"
}

# wait_exit I: koniec procesu sygnalu I z logu EMD (do 10 s).
wait_exit() {
  local i="$1" out
  out="$(wait_watch 10 exit "${sig_apps[i]}_process" "${sig_pids[i]}")" || {
    plan_fail "brak konca ${sig_apps[i]} pid ${sig_pids[i]} w logu EMD"
    return 1
  }
  read -r exit_ns[i] _ <<<"${out}"
  last_exit_ns="${exit_ns[i]}"
  step "koniec ${sig_apps[i]} pid ${sig_pids[i]}: ${out}"
}

# wait_restart I: nowy PID tej samej aplikacji i jego kRunning (FcwSM
# wznawia ${fcw_group}.Running, F2-16), do 10 s od sygnalu.
wait_restart() {
  local i="$1" app out pid ns deadline running
  app="${sig_apps[i]}"
  deadline=$((sig_ns[i] + 10 * 1000000000))
  while [[ "$(now_ns)" -lt "${deadline}" ]]; do
    if out="$(watch start-after "${app}_process" "${sig_ns[i]}")"; then
      read -r pid ns <<<"${out}"
      if [[ "${pid}" != "${sig_pids[i]}" ]] \
        && running="$(watch running "${app}_process" "${pid}")"; then
        restart_pids[i]="${pid}"
        restart_running_ns[i]="${running}"
        step "po ${sig_names[i]}: ${app} pid ${pid} start ${ns} kRunning" \
          "${running} ($(((running - sig_ns[i]) / 1000000)) ms od sygnalu)"
        return 0
      fi
    fi
    sleep 0.1
  done
  plan_fail "${app} nie wrocil do kRunning w 10 s po ${sig_names[i]}"
  return 1
}

send_signal() {
  local i="$1" pid ns
  pid="$(app_pid "${sig_apps[i]}")" || die "brak (jednego) procesu ${sig_apps[i]}"
  ns="$(kill_now "${pid}" "${sig_names[i]}")" \
    || die "nie wyslano ${sig_names[i]} do ${pid}"
  record_signal "${i}" "${pid}" "${ns}"
}

run_signals() {
  local i pid0 pid1 out t0 t1
  case "${signal_mode}" in
    series)
      for ((i = 0; i < nsig; ++i)); do
        if [[ "${i}" -gt 0 ]]; then
          sleep "${signal_gap}"
        fi
        send_signal "${i}"
        if [[ "${i}" -eq 0 && "${probe2_after_signal}" -eq 1 ]]; then
          start_probe 1
        fi
        [[ "${sig_apps[i]}" != fcw_test_receiver ]] || continue
        wait_exit "${i}" || true
        # Z --request-after-exit zadanie idzie w fazie wznowienia ostatniej
        # awarii, wiec bez czekania na kRunning nastepcy (REQ-28 p. 6/7).
        [[ -z "${request_after_exit}" || "${i}" -lt $((nsig - 1)) ]] || continue
        wait_restart "${i}" || return 0
      done
      ;;
    both)
      pid0="$(app_pid "${sig_apps[0]}")" || die "brak procesu ${sig_apps[0]}"
      pid1="$(app_pid "${sig_apps[1]}")" || die "brak procesu ${sig_apps[1]}"
      out="$(kill_now "${pid0}" "${sig_names[0]}" "${pid1}" "${sig_names[1]}")" \
        || die "nie wyslano sygnalow"
      read -r t0 t1 <<<"${out}"
      record_signal 0 "${pid0}" "${t0}"
      record_signal 1 "${pid1}" "${t1}"
      [[ "${probe2_after_signal}" -eq 0 ]] || start_probe 1
      for i in 0 1; do
        wait_exit "${i}" || true
      done
      for i in 0 1; do
        wait_restart "${i}" || true
      done
      ;;
    overlap)
      send_signal 0
      [[ "${probe2_after_signal}" -eq 0 ]] || start_probe 1
      wait_exit 0 || return 0
      # Drugi sygnal w fazie wznowienia pierwszej aplikacji (FcwSM: Sleep
      # 1 s przed Running), liczony od konca procesu z logu EMD.
      sleep_until_ns $((exit_ns[0] + overlap_delay_ms * 1000000))
      if out="$(watch start-after "${sig_apps[0]}_process" "${exit_ns[0]}")"; then
        plan_fail "${sig_apps[0]} wystartowal przed drugim sygnalem (${out})"
      fi
      send_signal 1
      wait_exit 1 || true
      for i in 0 1; do
        wait_restart "${i}" || true
      done
      if [[ -n "${restart_running_ns[0]:-}" ]]; then
        if [[ "${sig_ns[1]}" -gt "${exit_ns[0]}" \
          && "${sig_ns[1]}" -lt "${restart_running_ns[0]}" ]]; then
          step "overlap: drugi sygnal $(((sig_ns[1] - exit_ns[0]) / 1000000)) ms po" \
            "koncu pierwszego procesu, $(((restart_running_ns[0] - sig_ns[1]) / 1000000))" \
            "ms przed kRunning nastepcy"
        else
          plan_fail "overlap: drugi sygnal poza faza wznowienia pierwszej aplikacji"
        fi
      fi
      ;;
  esac
}

# Procesy zatrzymywane przez stan: stopped_procs STAN
stopped_procs() {
  case "$1" in
    Off) echo "${fcw_provider_proc} ${fcw_consumer_proc}" ;;
    ProviderOnly) echo "${fcw_consumer_proc}" ;;
    ConsumerOnly) echo "${fcw_provider_proc}" ;;
    *) echo "" ;;
  esac
}

request_ns_list=()
send_request() {
  local ns out
  ns="$(now_ns)"
  operator_lines+=("request,${ns},,,${request}")
  request_ns_list+=("${ns}")
  step "request ${fcw_group}.${request} ns ${ns}"
  log "zadanie ${fcw_group}.${request}"
  # Jedna proba na wpis request: kazde wyslane zadanie jest w operator.csv.
  # Blad (np. "Can't SetState From EM" w trakcie przejscia Running) nie
  # przesadza o wyniku: rozstrzyga log EMD ponizej.
  if out="$(run_sudo "${ARA_SYSROOT}/run.sh" -c "${fcw_group}.${request}" 2>&1)"; then
    step "request ${request}: run.sh -c bez bledu"
  else
    step "request ${request}: run.sh -c z bledem: $(grep -m1 'fails for' <<<"${out}" || true)"
  fi
  printf '%s\n' "${out}" >>"${fcw_fg_log}"
}

# restart_after_request REQ_NS: start zatrzymywanego procesu po skutku
# zadania, tj. od stanu grupy rownego zadaniu (log EMD) po REQ_NS, a gdy go
# nie ma, od REQ_NS. Start w trakcie wysylania zadania (przed zmiana stanu
# grupy) nie jest nadpisaniem: stan grupy i tak zostaje osiagniety.
# Wypisuje "PROC PID NS"; kod 1, gdy brak.
restart_after_request() {
  local since="$1" proc out
  if out="$(watch group-after "${fcw_group}.${request}" "${since}")"; then
    since=$((out + 1000000))
  fi
  for proc in $(stopped_procs "${request}"); do
    if out="$(watch start-after "${proc}" "${since}")"; then
      printf '%s %s\n' "${proc}" "${out}"
      return 0
    fi
  done
  return 1
}

# overridden REQ_NS LIMIT_MS: restart_after_request w ciagu LIMIT_MS od teraz.
overridden() {
  local until_ns out
  until_ns=$(($(now_ns) + $2 * 1000000))
  while :; do
    if out="$(restart_after_request "$1")"; then
      printf '%s\n' "${out}"
      return 0
    fi
    [[ "$(now_ns)" -lt "${until_ns}" ]] || return 1
    sleep 0.1
  done
}

run_request() {
  local target attempt out proc pid ns window_ms p i before
  if [[ -n "${request_after_exit}" ]]; then
    [[ -n "${last_exit_ns}" ]] || {
      plan_fail "brak konca procesu po sygnale; zadanie bez odniesienia"
      return 0
    }
    target=$((last_exit_ns + request_after_exit * 1000000))
    sleep_until_ns "${target}"
  fi
  # Procesy objete zadaniem, ktore dzialaja przed nim: po zadaniu maja
  # SIGTERM od EMD i kod 0 (fcw_emd_log.py stopped).
  before=()
  for proc in $(stopped_procs "${request}"); do
    if pgrep -x "${proc%_process}" >/dev/null \
      && [[ ! ("${expect_fail}" -eq 1 && "${proc}" == "${fcw_provider_proc}") ]]; then
      before+=("${proc}")
    fi
  done
  for attempt in 1 2; do
    send_request
    ns="${request_ns_list[-1]}"
    # Nadpisanie mozliwe tylko w oknie wznowienia po awarii (FcwSM: Sleep
    # 1 s, potem Running) albo w petli bledu startu.
    window_ms=0
    if [[ "${expect_fail}" -eq 1 ]]; then
      window_ms=3000
    elif [[ -n "${last_exit_ns}" ]]; then
      window_ms=$(((last_exit_ns - ns) / 1000000 + 3000))
      [[ "${window_ms}" -ge 0 ]] || window_ms=0
    fi
    [[ "${window_ms}" -gt 0 ]] || break
    out="$(overridden "${ns}" "${window_ms}")" || break
    read -r proc pid _ <<<"${out}"
    step "request ${request} nadpisane: ${proc} pid ${pid} wystartowal po zadaniu"
    log "zadanie ${request} nadpisane przez wznowienie (${proc} ${pid})"
    if [[ "${request_retry}" -eq 0 || "${attempt}" -eq 2 ]]; then
      plan_fail "zadanie ${request} nadpisane przez wznowienie"
      return 0
    fi
    if [[ "${expect_fail}" -eq 0 ]]; then
      # Ponowienie po kRunning wznowionego procesu (REQ-28 p. 7).
      out="$(wait_watch 10 running "${proc}" "${pid}")" || {
        plan_fail "${proc} pid ${pid} bez kRunning; nie ponawiam"
        return 0
      }
      step "${proc} pid ${pid} kRunning ${out}; ponawiam zadanie"
      for p in $(stopped_procs "${request}"); do
        [[ " ${before[*]-} " == *" ${p} "* ]] || before+=("${p}")
      done
    else
      # Petla bledu startu: proba zyje ok. 70 ms, a kazda awaria otwiera
      # nowe okno Sleep 1 s FcwSM, w ktorym Off jest nadpisywane. Ponowienie
      # tuz po starcie nastepnej proby: koniec biezacej + 1000 ms (Sleep)
      # + --fail-retry-ms.
      # Ostatnia proba z logu; gdy do jej konca + 1000 ms zostalo mniej
      # niz 50 ms, czekamy na kolejna.
      target=""
      for ((i = 0; i < 100; ++i)); do
        if out="$(watch last "${fcw_provider_proc}" -)"; then
          read -r pid _ ns <<<"${out}"
          if [[ "${ns}" != - ]]; then
            target=$((ns + (1000 + fail_retry_ms) * 1000000))
            [[ $((target - $(now_ns))) -lt 50000000 ]] || break
          fi
          target=""
        fi
        sleep 0.05
      done
      if [[ -z "${target}" ]]; then
        plan_fail "brak konca proby ${fcw_provider_proc} po zadaniu; nie ponawiam"
        return 0
      fi
      step "petla startow trwa (${fcw_provider_proc} ${pid} koniec ${ns}); ponawiam" \
        "zadanie ${fail_retry_ms} ms po przewidywanym starcie nastepnej proby"
      sleep_until_ns "${target}"
    fi
  done
  if [[ "${#before[@]}" -gt 0 ]]; then
    for ((i = 0; i < 50; ++i)); do
      python3 -I "${FCW_SCRIPTS_DIR}/lib/fcw_emd_log.py" stopped \
        "${fcw_loader_log}" "${before[@]}" >/dev/null && break
      sleep 0.2
    done
    if python3 -I "${FCW_SCRIPTS_DIR}/lib/fcw_emd_log.py" stopped \
      "${fcw_loader_log}" "${before[@]}" --max-stop-ms 2000 \
      >"${fcw_run_dir}/request_stop.txt"; then
      step "request ${request}: zatrzymane kodem 0: ${before[*]}"
    else
      plan_fail "po zadaniu ${request} nie wszystkie procesy zakonczone kodem 0" \
        "($(tr '\n' ';' <"${fcw_run_dir}/request_stop.txt"))"
    fi
  fi
}

actions=()
[[ "${nsig}" -eq 0 ]] || actions+=("${signal_after} 1 signal")
if [[ -n "${request}" ]]; then
  if [[ -n "${request_after_exit}" ]]; then
    actions+=("${signal_after} 2 request")
  else
    actions+=("${request_after} 2 request")
  fi
fi
[[ -z "${probe2_at}" ]] || actions+=("${probe2_at} 0 probe2")
mapfile -t actions < <(printf '%s\n' ${actions[@]+"${actions[@]}"} | sort -n -k1,1 -k2,2)
last_action_s=-1
for action in ${actions[@]+"${actions[@]}"}; do
  [[ -n "${action}" ]] || continue
  read -r at _ kind <<<"${action}"
  sleep_until "${at}"
  case "${kind}" in
    signal) run_signals ;;
    request) run_request ;;
    probe2)
      step "pozna sonda 2: ${at} s po kRunning pary"
      start_probe 1
      ;;
  esac
  last_action_s=$((SECONDS - start_s))
done

end_s="${observe}"
if [[ "${last_action_s}" -ge 0 && $((last_action_s + settle)) -gt "${end_s}" ]]; then
  end_s=$((last_action_s + settle))
  step "obserwacja wydluzona do ${end_s} s (--settle ${settle} s po ostatniej akcji)"
fi
sleep_until "${end_s}"
observe_ns="$(now_ns)"
operator_lines+=("observe,${observe_ns},,,")
step "observe ns ${observe_ns}"

# Kontrola planu w ciaglym logu.
if [[ -n "${request}" && "${#request_ns_list[@]}" -gt 0 ]]; then
  if out="$(watch group-after "${fcw_group}.${request}" "${request_ns_list[-1]}")"; then
    step "${fcw_group}.${request} po ostatnim zadaniu: ${out}"
  else
    plan_fail "${fcw_group} nie osiagnela ${request} po ostatnim zadaniu"
  fi
  if out="$(restart_after_request "${request_ns_list[-1]}")"; then
    plan_fail "start po skutku ostatniego zadania ${request}: ${out}"
  fi
fi
if [[ "${expect_fail}" -eq 1 ]]; then
  starts="$(fcw_log_count "Process ${fcw_provider_proc} \{ [0-9]+ \} Enter Starting State")"
  step "--expect-fail: startow ${fcw_provider_proc}: ${starts}"
  if [[ "$(fcw_log_count "Process ${fcw_provider_proc} \{ [0-9]+ \} Enter Running State")" -ne 0 ]]; then
    plan_fail "${fcw_provider_proc} doszedl do kRunning mimo --expect-fail"
  fi
fi
receiver_signal=0
[[ " ${sig_apps[*]-} " != *" fcw_test_receiver "* ]] || receiver_signal=1
if [[ "${pair}" -eq 1 && -n "${pair_pids}" && "${receiver_signal}" -eq 1 ]]; then
  now_pids="$(pgrep -x 'radar_provider|fcw_consumer' | sort | tr '\n' ' ')"
  step "pid pary po awarii sondy: ${now_pids} (na starcie ${pair_pids})"
  if [[ "${now_pids}" != "${pair_pids}" ]]; then
    plan_fail "awaria sondy zmienila procesy pary: ${pair_pids}-> ${now_pids}"
  fi
fi
for i in 0 1; do
  if [[ "${probe_started[i]}" -eq 1 && ! ("${probe_killed}" -eq 1 && "${i}" -eq 0) ]]; then
    pgrep -f -- "--output ${probe_shm_dir}/${probe_files[i]}" >/dev/null \
      || plan_fail "sonda $((i + 1)) nie dziala przed zatrzymaniem"
  fi
done
log "koniec obserwacji (${end_s} s), zatrzymuje"
exit "${rc_run}"
