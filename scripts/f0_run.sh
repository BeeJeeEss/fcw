#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# Smoke F0 na Machine1: start platformy (run.sh -R), przelaczenie
# F0Group -> Running, odczekanie, ocena logow, stop. Na hoscie przechodzi
# do kontenera CAPI.
#
# run.sh: -R start bez cgroup na pierwszym planie, -c <FG>.<stan>,
# -C <FG>, -s stop (isoft/sdk-utils/src/template/are-run.sh:198-251,303-324,
# 388-433). README.rst:126-149 uruchamia go przez sudo.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") [opcje] [-h|--help]

W kontenerze CAPI:
  1. sudo \${ARA_SYSROOT}/run.sh -R   (w tle, log: .run/ara_loader.log)
  2. czeka na proces emd
  3. sudo \${ARA_SYSROOT}/run.sh -c F0Group.Running
  4. czeka --duration sekund i zbiera logi (.run/ara_loader.log oraz
     /var/redirected/)
  5. PASS, gdy consumer odebral >= --min-samples roznych wartosci counter
  6. stop (scripts/f0_stop.sh), chyba ze --keep-running

Opcje:
  --duration S      czas obserwacji po przelaczeniu FG (domyslnie 15)
  --min-samples N   minimalna liczba roznych odebranych wartosci (domyslnie 5)
  --boot-timeout S  limit czekania na emd (domyslnie 60)
  --keep-running    nie zatrzymuj platformy po tescie (stop: f0_stop.sh)
  -h, --help        ta pomoc

Kod wyjscia: 0 = PASS, 1 = FAIL lub blad.
EOF
}

duration=15
min_samples=5
boot_timeout=60
keep_running=0

is_uint() {
  [[ "$1" =~ ^[0-9]+$ ]]
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --duration | --min-samples | --boot-timeout)
      [[ $# -ge 2 ]] || die "$1 wymaga argumentu"
      is_uint "$2" || die "$1: oczekiwano liczby, jest '$2'"
      case "$1" in
        --duration) duration="$2" ;;
        --min-samples) min_samples="$2" ;;
        --boot-timeout) boot_timeout="$2" ;;
      esac
      shift
      ;;
    --keep-running) keep_running=1 ;;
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

reexec_in_container "$@"
require_container_env

run_sh="${ARA_SYSROOT}/run.sh"
[[ -x "${run_sh}" ]] || die "brak ${run_sh}; uruchom scripts/f0_config.sh"
run_sudo true || die "sudo wymaga hasla; f0_run.sh potrzebuje sudo -n"

if emd_running; then
  die "emd juz dziala; najpierw scripts/f0_stop.sh"
fi

run_dir="${F0_APP_DIR_IN_CONTAINER}/.run"
mkdir -p "${run_dir}"
loader_log="${run_dir}/ara_loader.log"
fg_log="${run_dir}/fg.log"
: >"${fg_log}"

# kill -0 nie nadaje sie do procesu sudo (root): EPERM wygladaloby jak
# koniec procesu. Zombie (stan Z) traktujemy jak zakonczony.
process_alive() {
  local stat
  stat="$(ps -o stat= -p "$1" 2>/dev/null)" || return 1
  [[ -n "${stat}" && "${stat}" != Z* ]]
}

platform_started=0
cleanup() {
  local rc=$?
  if [[ "${platform_started}" -eq 1 && "${keep_running}" -eq 0 ]]; then
    log "zatrzymuje platforme"
    bash "${FCW_SCRIPTS_DIR}/f0_stop.sh" || warn "f0_stop.sh nieudany"
  fi
  exit "${rc}"
}
trap cleanup EXIT

log "start: sudo ${run_sh} -R (log: ${loader_log})"
setsid sudo -n "${run_sh}" -R >"${loader_log}" 2>&1 </dev/null &
loader_pid=$!
platform_started=1

waited=0
until emd_running; do
  if ! process_alive "${loader_pid}"; then
    tail -n 30 "${loader_log}" >&2 || true
    die "run.sh -R zakonczyl sie przed startem emd (log: ${loader_log})"
  fi
  if [[ "${waited}" -ge "${boot_timeout}" ]]; then
    die "emd nie wystartowal w ${boot_timeout} s (log: ${loader_log})"
  fi
  sleep 1
  waited=$((waited + 1))
done
log "emd dziala (po ${waited} s)"

# shell_request_client nie zawsze przyjmuje zadanie od razu po starcie emd:
# zwykle udaje sie pierwsza proba, ale w F0-06 raz byla nieudana i pomogla
# druga (F06_probe_run2.log:4-5); przyczyny nie badano. Dlatego kilka prob.
# Kod wyjscia run.sh -c = kod shell_request_client
# (are-run.sh:39 set -e, :229-233, :405-407).
fg_ok=0
for attempt in 1 2 3 4 5; do
  if run_sudo "${run_sh}" -c F0Group.Running >>"${fg_log}" 2>&1; then
    fg_ok=1
    break
  fi
  warn "run.sh -c F0Group.Running: proba ${attempt} nieudana"
  sleep 2
done
[[ "${fg_ok}" -eq 1 ]] || die "nie przelaczono F0Group.Running (log: ${fg_log})"
log "F0Group -> Running; obserwacja przez ${duration} s"

sleep "${duration}"
run_sudo "${run_sh}" -C F0Group >>"${fg_log}" 2>&1 \
  || warn "run.sh -C F0Group nieudany"

# Teksty logow z apps/f0_smoke/{provider,consumer}/src/main.cc.
# Logi aplikacji trafiaja na konsole ara_loader (zaobserwowane F0-07);
# /var/redirected/ zbierane dodatkowo na wypadek trybu FILE.
collected="${run_dir}/collected.log"
cp "${loader_log}" "${collected}"
if run_sudo test -d /var/redirected; then
  run_sudo grep -rh 'F0 ' /var/redirected/ >>"${collected}" 2>/dev/null || true
fi

# ara::log wstawia spacje miedzy argumentami strumienia: "counter= 3".
count_unique() {
  { grep -oE "$1= ?[0-9]+" "${collected}" || true; } | tr -d ' ' | sort -u | wc -l
}
sent="$(count_unique 'F0 provider sent counter')"
received="$(count_unique 'F0 consumer received counter')"

log "provider kRunning: $(grep -c 'F0 provider: ReportExecutionState kRunning' "${collected}" || true)"
log "consumer kRunning: $(grep -c 'F0 consumer: ReportExecutionState kRunning' "${collected}" || true)"
log "consumer subscribed: $(grep -c 'F0 consumer: subscribed' "${collected}" || true)"
log "provider sent (rozne wartosci): ${sent}"
log "consumer received (rozne wartosci): ${received}"

if [[ "${received}" -ge "${min_samples}" ]]; then
  log "PASS: consumer odebral ${received} >= ${min_samples} wartosci"
  exit 0
fi
die "FAIL: consumer odebral ${received} < ${min_samples} wartosci" \
  "(logi: ${collected}, ${fg_log})"
