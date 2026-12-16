#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F2-13: przebiegi prawdziwej pary FCW na Machine1 sterowane stanami FcwGroup
# (kolejnosc startu, restart Providera, SIGKILL Providera, SIGTERM Consumera
# tuz po znalezieniu uslugi). Ocena: scripts/lib/fcw_pair_eval.py.
# Na hoscie przechodzi do kontenera CAPI, potem kopiuje logi poza repo.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"
# shellcheck source=lib/fcw_run_common.sh
source "${FCW_SCRIPTS_DIR}/lib/fcw_run_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") --case PRZYPADEK [opcje]

Przypadki (jeden start platformy, na koncu fcw_stop.sh i ocena):
  provider-first  N x: ProviderOnly, przerwa G s, Running, koniec scenariusza,
                  Off (REQ-23; ile pierwszych ramek przepadlo)
  consumer-first  N x: ConsumerOnly, przerwa G s, Running, koniec, Off
                  (Consumer bez Providera: kUnavailable, dziala dalej)
  restart         Running, potem N x: ramka F, ConsumerOnly, przerwa G s,
                  Running; na koncu caly scenariusz (D-032, REQ-14, REQ-15;
                  Consumer ma jeden pid)
  kill            Running, ramka F, SIGKILL radar_provider; FcwSM ma sam
                  wznowic Providera (F2-16), Consumer ten sam pid, potem
                  caly scenariusz od ramki 1
  term            ProviderOnly, potem N x: Running, czekanie D ms, ProviderOnly
                  (SIGTERM od EMD do Consumera, D rosnie o krok; metoda F1-09;
                  najkrotsze osiagalne opoznienie ok. 70 ms po znalezieniu)
  term-direct     ProviderOnly, potem N x: Running w tle, wpis o znalezieniu
                  uslugi, czekanie D ms, kill -TERM fcw_consumer od roota,
                  ProviderOnly (pokrywa 0-70 ms; EMD widzi koniec
                  nieoczekiwany, FcwGroup przechodzi w Undefined, FcwSM
                  uruchamia Consumera ponownie, ProviderOnly go zamyka)

Opcje:
  --case PRZYPADEK  wymagane
  --scenario PLIK   scenariusz w repo (domyslnie data/scenarios/ccrs.csv);
                    obok musi lezec PLIK bez .csv + .expected.csv
  --repeat N        liczba cykli (domyslnie: provider-first 3,
                    consumer-first 3, restart 5, kill 1, term 40,
                    term-direct 32)
  --gaps LISTA      przerwy G w s po przecinku, po kolei dla cykli
                    (domyslnie provider-first 1.5,4,5.5; consumer-first
                    1,3,5; restart 1)
  --stop-frame F    restart, kill: zatrzymanie po ramce F (domyslnie 40)
  --term-start-ms D term, term-direct: pierwsze D (domyslnie 0)
  --term-step-ms K  term, term-direct: krok D (domyslnie term 2,
                    term-direct 5)
  --no-deploy       para jest juz wdrozona (bez builda)
  --clean           pelny build od zera
  --boot-timeout S  limit czekania na emd (domyslnie 60)
  --log-task NAZWA  podkatalog kopii logow na hoscie (domyslnie f2-13)
  --log-on-disk     log konsoli od razu w .run; domyslnie w /dev/shm/fcw_run,
                    kopia przy fcw_stop.sh (D-042)
  -h, --help        ta pomoc

Logi: config/fcw/.run/ (ara_loader.log, fg.log, steps.txt, summary.txt),
z hosta kopia w \${FCW_LOG_DIR:-fcw_logs}/f2/NAZWA/<czas>-<PRZYPADEK>.
Kod wyjscia: 0 = PASS kazdego cyklu i fcw_stop.sh, 1 = FAIL albo blad.
EOF
}

case_name=""
scenario="data/scenarios/ccrs.csv"
repeat=""
gaps=""
stop_frame=40
term_start_ms=0
term_step_ms=""
deploy=1
clean=0
boot_timeout=60
log_task="f2-13"
args=("$@")
while [[ $# -gt 0 ]]; do
  case "$1" in
    --case | --scenario | --gaps | --log-task)
      [[ $# -ge 2 ]] || die "$1 wymaga wartosci"
      case "$1" in
        --case) case_name="$2" ;;
        --scenario) scenario="$2" ;;
        --log-task) log_task="$2" ;;
        *) gaps="$2" ;;
      esac
      shift
      ;;
    --repeat | --stop-frame | --term-step-ms | --boot-timeout)
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || die "$1 wymaga liczby > 0"
      case "$1" in
        --repeat) repeat="$2" ;;
        --stop-frame) stop_frame="$2" ;;
        --term-step-ms) term_step_ms="$2" ;;
        *) boot_timeout="$2" ;;
      esac
      shift
      ;;
    --term-start-ms)
      [[ $# -ge 2 && "$2" =~ ^(0|[1-9][0-9]*)$ ]] || die "$1 wymaga liczby"
      term_start_ms="$2"
      shift
      ;;
    --no-deploy) deploy=0 ;;
    --log-on-disk) fcw_log_on_disk=1 ;;
    --clean) clean=1 ;;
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

case "${case_name}" in
  provider-first) repeat="${repeat:-3}" gaps="${gaps:-1.5,4,5.5}" ;;
  consumer-first) repeat="${repeat:-3}" gaps="${gaps:-1,3,5}" ;;
  restart) repeat="${repeat:-5}" gaps="${gaps:-1}" ;;
  kill) repeat=1 ;;
  # term: EMD wysyla SIGTERM ok. 50 ms po D, wiec krok 2 ms trzyma 40 cykli
  # w oknie oceny 0..150 ms (TERM_WINDOW_MS); krok 5 ms wychodzil poza nie.
  term) repeat="${repeat:-40}" term_step_ms="${term_step_ms:-2}" ;;
  term-direct) repeat="${repeat:-32}" term_step_ms="${term_step_ms:-5}" ;;
  *) die "--case: provider-first, consumer-first, restart, kill, term albo term-direct" ;;
esac
[[ "${log_task}" =~ ^[a-z0-9][a-z0-9.-]*$ ]] \
  || die "--log-task: male litery, cyfry, kropka i minus, jest '${log_task}'"
[[ -z "${gaps}" || "${gaps}" =~ ^[0-9]+(\.[0-9]+)?(,[0-9]+(\.[0-9]+)?)*$ ]] \
  || die "--gaps: liczby w s po przecinku, jest '${gaps}'"

if [[ "${scenario}" != /* && ! -e "${scenario}" ]]; then
  scenario="${FCW_ROOT}/${scenario}"
fi
scenario_abs="$(realpath -e -- "${scenario}" 2>/dev/null)" \
  || die "brak pliku scenariusza: ${scenario}"
[[ -f "${scenario_abs}" && "${scenario_abs}" == "${FCW_ROOT}/"*.csv ]] \
  || die "scenariusz musi byc plikiem .csv w repo ${FCW_ROOT}: ${scenario_abs}"
scenario_rel="${scenario_abs#"${FCW_ROOT}"/}"
expected_abs="${scenario_abs%.csv}.expected.csv"
[[ -f "${expected_abs}" ]] || die "brak ${expected_abs}"

# Host: reszta w kontenerze (podpowloka, bo reexec robi exec), potem kopia.
if ! in_capi_container; then
  container_args=("${args[@]}")
  for i in "${!container_args[@]}"; do
    if [[ "${container_args[i]}" == "--scenario" ]]; then
      container_args[i + 1]="${FCW_IN_CONTAINER}/${scenario_rel}"
    fi
  done
  rc=0
  (reexec_in_container "${container_args[@]}") || rc=$?
  if [[ -d "${fcw_host_run_dir}" ]]; then
    dest="${fcw_host_log_root}/${log_task}/$(date -u +%Y%m%dT%H%M%SZ)-${case_name}"
    mkdir -p "${dest}"
    cp -r "${fcw_host_run_dir}/." "${dest}/"
    log "logi: ${dest}"
  fi
  [[ "${rc}" -eq 0 ]] && log "PASS" || log "FAIL (kod ${rc})"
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
summary="${fcw_run_dir}/summary.txt"

if [[ "${deploy}" -eq 1 ]]; then
  deploy_args=(fcw)
  [[ "${clean}" -eq 0 ]] || deploy_args+=(--clean)
  bash "${FCW_SCRIPTS_DIR}/fcw_deploy.sh" "${deploy_args[@]}" \
    || die "build albo wdrozenie nieudane (logi: ${fcw_run_dir})"
fi
[[ -d "${ARA_SYSROOT}/ara/swcls/Fcw" ]] \
  || die "para FCW nie jest wdrozona; uruchom bez --no-deploy"
apps_mark="${FCW_IN_CONTAINER}/config/fcw/.build/fcw_apps_dir.txt"
apps_dir="$(cat "${apps_mark}" 2>/dev/null || echo '?')"
[[ "${apps_dir}" == "${FCW_IN_CONTAINER}/apps" ]] \
  || die "wdrozone sa aplikacje z ${apps_dir}, nie z apps/; uruchom bez --no-deploy"
{
  echo "case ${case_name}"
  echo "apps_dir ${apps_dir}"
  echo "scenario ${scenario_rel}"
  echo "log $([[ "${fcw_log_on_disk}" -eq 1 ]] && echo disk || echo memory)"
  echo "scenario_sha256 $(sha256sum "${scenario_abs}" | cut -d' ' -f1)"
  echo "repeat ${repeat}"
  echo "gaps ${gaps:--}"
  echo "stop_frame ${stop_frame}"
  echo "term_start_ms ${term_start_ms} term_step_ms ${term_step_ms}"
} >"${state_file}"

mkdir -p "${fcw_scenario_dir}"
cp "${scenario_abs}" "${fcw_scenario_file}"
chmod 0644 "${fcw_scenario_file}"

final_state="Running"
platform_started=0
cleanup() {
  local rc=$?
  if [[ "${platform_started}" -eq 1 ]]; then
    log "zatrzymuje platforme po bledzie"
    bash "${FCW_SCRIPTS_DIR}/fcw_stop.sh" --state "${final_state}" \
      || warn "fcw_stop.sh nieudany"
  fi
  rm -rf "${fcw_scenario_dir}"
  exit "${rc}"
}
trap cleanup EXIT

step() {
  printf '%s %s\n' "$(date -u +%H:%M:%S.%3N)" "$*" >>"${steps_file}"
}

# set_state STAN: przejscie z wpisem w steps.txt.
set_state() {
  step "set $1"
  fcw_set_state "$1" || die "nie przelaczono ${fcw_group}.$1 (${fcw_fg_log})"
  step "set $1 done"
  final_state="$1"
}

# wait_gone NAZWA_PROCESU LIMIT_S
wait_gone() {
  local waited=0
  while pgrep -x "$1" >/dev/null; do
    [[ "${waited}" -lt $(($2 * 20)) ]] || return 1
    sleep 0.05
    waited=$((waited + 1))
  done
}

# wait_pid_gone PID LIMIT_S
wait_pid_gone() {
  local waited=0
  while fcw_process_alive "$1"; do
    [[ "${waited}" -lt $(($2 * 20)) ]] || return 1
    sleep 0.05
    waited=$((waited + 1))
  done
}

gap_of() {
  local -a list
  IFS=, read -r -a list <<<"${gaps}"
  local index=$((($1 - 1) % ${#list[@]}))
  printf '%s' "${list[index]}"
}

frames="$(grep -v '^#' "${scenario_abs}" | tail -n +2 | cut -d, -f1 \
  | sort -un | wc -l)"
# 3 s opoznienia startu (D-021), 50 ms na ramke, zapas 15 s.
end_limit=$((3 + frames / 20 + 15))
end_regex='RADP RADP Info \[ Koniec scenariusza'
frame_regex="RADP RADP Debug \\[ Cykl, ramka: ${stop_frame} "
# --stop-frame uzywaja tylko restart i kill (F2-13a).
case "${case_name}" in
  restart | kill)
    [[ "${stop_frame}" -le "${frames}" ]] \
      || die "--stop-frame ${stop_frame} > liczba ramek ${frames}"
    ;;
esac

# Koniec scenariusza N-ty raz i 0,5 s na degradacje (150 ms).
wait_end() {
  fcw_wait_log "${end_regex}" "$1" "${end_limit}" \
    || die "brak konca scenariusza nr $1 w ${end_limit} s"
  sleep 0.5
}

platform_started=1
fcw_start_platform "${boot_timeout}"

case "${case_name}" in
  provider-first | consumer-first)
    first="ProviderOnly"
    [[ "${case_name}" == provider-first ]] || first="ConsumerOnly"
    for ((cycle = 1; cycle <= repeat; ++cycle)); do
      gap="$(gap_of "${cycle}")"
      step "cycle ${cycle} gap_s ${gap}"
      log "cykl ${cycle}: ${first}, ${gap} s, Running"
      set_state "${first}"
      sleep "${gap}"
      set_state Running
      wait_end "${cycle}"
      set_state Off
      wait_gone radar_provider 10 || die "radar_provider nie skonczyl sie"
      wait_gone fcw_consumer 10 || die "fcw_consumer nie skonczyl sie"
    done
    # Stan Off: fcw_stop.sh tylko zatrzymuje platforme.
    final_state="Running"
    ;;
  restart)
    set_state Running
    for ((cycle = 1; cycle <= repeat; ++cycle)); do
      fcw_wait_log "${frame_regex}" "${cycle}" "${end_limit}" \
        || die "brak ramki ${stop_frame} w zyciu Providera nr ${cycle}"
      gap="$(gap_of "${cycle}")"
      step "cycle ${cycle} gap_s ${gap}"
      log "cykl ${cycle}: ramka ${stop_frame}, ConsumerOnly, ${gap} s, Running"
      set_state ConsumerOnly
      sleep "${gap}"
      set_state Running
    done
    wait_end 1
    ;;
  kill)
    set_state Running
    fcw_wait_log "${frame_regex}" 1 "${end_limit}" \
      || die "brak ramki ${stop_frame}"
    pid="$(pgrep -x radar_provider)" || die "brak procesu radar_provider"
    step "cycle 1 sigkill ${pid}"
    log "SIGKILL radar_provider (pid ${pid})"
    run_sudo kill -KILL "${pid}"
    # F2-16: FcwSM wznawia FcwGroup.Running sam (bez zadania ze skryptu).
    again=""
    for ((i = 0; i < 100; ++i)); do
      sleep 0.05
      again="$(pgrep -x radar_provider)" && [[ "${again}" != "${pid}" ]] \
        && break
      again=""
    done
    {
      echo "po SIGKILL: nowy radar_provider ${again:-brak}," \
        "fcw_consumer $(pgrep -x fcw_consumer || echo brak)"
    } | tee -a "${steps_file}"
    [[ -n "${again}" ]] || die "radar_provider nie wznowiony w 5 s po SIGKILL"
    wait_end 1
    ;;
  term)
    set_state ProviderOnly
    final_state="ProviderOnly"
    for ((cycle = 1; cycle <= repeat; ++cycle)); do
      delay_ms=$((term_start_ms + (cycle - 1) * term_step_ms))
      step "cycle ${cycle} delay_ms ${delay_ms}"
      set_state Running
      sleep "$(printf '%d.%03d' $((delay_ms / 1000)) $((delay_ms % 1000)))"
      set_state ProviderOnly
      if ! wait_gone fcw_consumer 5; then
        step "cycle ${cycle} fcw_consumer still running after 5 s"
        die "cykl ${cycle}: fcw_consumer dziala 5 s po SIGTERM (zawieszenie?)"
      fi
    done
    ;;
  term-direct)
    set_state ProviderOnly
    final_state="ProviderOnly"
    found_regex='FCWC FCWC Info \[ Znaleziono usluge ObjectList'
    sigterm_file="${fcw_run_dir}/sigterm.txt"
    : >"${sigterm_file}"
    # Pomocnik roota: czyta "D PID", czeka D ms, zapisuje czas
    # (EPOCHREALTIME, ten sam zegar co log) tuz przed kill -TERM.
    # shellcheck disable=SC2016
    coproc KILLER {
      run_sudo bash -c 'while read -r d pid; do
        if [[ "${d}" -gt 0 ]]; then
          sleep "$(printf "%d.%03d" $((d / 1000)) $((d % 1000)))"
        fi
        t="${EPOCHREALTIME}"
        kill -TERM "${pid}"
        t="${t/,/.}"
        us="${t#*.}"
        printf "%(%Y/%m/%d %H:%M:%S)T.%s %s\n" "${t%.*}" "${us:0:3}" "${pid}"
      done'
    }
    for ((cycle = 1; cycle <= repeat; ++cycle)); do
      delay_ms=$((term_start_ms + (cycle - 1) * term_step_ms))
      step "cycle ${cycle} delay_ms ${delay_ms} direct"
      timeout 10 grep -m1 -q -- "${found_regex}" \
        <(tail -n0 -f -- "${fcw_loader_log}") &
      watcher=$!
      sleep 0.1
      step "set Running (w tle)"
      fcw_set_state Running &
      setter=$!
      # Pid przed znalezieniem uslugi (start ok. 70 ms wczesniej).
      pid=""
      for ((i = 0; i < 1000; ++i)); do
        pid="$(pgrep -x fcw_consumer)" && break
        sleep 0.005
      done
      [[ -n "${pid}" ]] || die "cykl ${cycle}: brak procesu fcw_consumer"
      wait "${watcher}" || die "cykl ${cycle}: brak wpisu o znalezieniu uslugi"
      echo "${delay_ms} ${pid}" >&"${KILLER[1]}"
      read -r -t 5 line <&"${KILLER[0]}" \
        || die "cykl ${cycle}: pomocnik nie wyslal SIGTERM"
      echo "${line}" >>"${sigterm_file}"
      step "cycle ${cycle} sigterm ${line}"
      wait "${setter}" || step "cycle ${cycle} Running w tle: blad"
      # Czeka na koniec tego pid; nowy Consumer od FcwSM (F2-16) zamyka
      # ProviderOnly ponizej.
      if ! wait_pid_gone "${pid}" 5; then
        step "cycle ${cycle} fcw_consumer still running after 5 s"
        die "cykl ${cycle}: fcw_consumer dziala 5 s po SIGTERM (zawieszenie?)"
      fi
      # Zadanie ProviderOnly dopiero po wznowieniu przez FcwSM, inaczej
      # pozniejsze Running od FcwSM nadpisaloby ProviderOnly.
      # FcwSM czeka 1 s (Sleep) przed Running; limit 3 s.
      again=""
      for ((i = 0; i < 60; ++i)); do
        again="$(pgrep -x fcw_consumer)" && break
        again=""
        sleep 0.05
      done
      step "cycle ${cycle} wznowiony Consumer ${again:-brak}"
      set_state ProviderOnly
    done
    exec {KILLER[1]}>&-
    ;;
esac

platform_started=0
stop_rc=0
bash "${FCW_SCRIPTS_DIR}/fcw_stop.sh" --state "${final_state}" || stop_rc=$?
step "fcw_stop.sh rc ${stop_rc}"

eval_rc=0
python3 -I "${FCW_SCRIPTS_DIR}/lib/fcw_pair_eval.py" "${case_name}" \
  "${fcw_run_dir}" --expected "${expected_abs}" \
  | tee "${summary}" || eval_rc=$?
[[ "${stop_rc}" -eq 0 ]] || die "fcw_stop.sh: kod ${stop_rc}"
[[ "${eval_rc}" -eq 0 ]] || die "ocena: FAIL (${summary})"
log "PASS (${summary})"
