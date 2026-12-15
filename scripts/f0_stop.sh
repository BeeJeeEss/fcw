#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# Zatrzymuje aplikacje i platforme na Machine1: function group -> Off, potem
# run.sh -s (SIGTERM do emd, are-run.sh:303-324). Na hoscie przechodzi do
# kontenera CAPI. Bezpieczny do wielokrotnego uruchomienia.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") [--group NAZWA] [--timeout S]

W kontenerze CAPI:
  1. sudo \${ARA_SYSROOT}/run.sh -c NAZWA.Off   (bledy ignorowane)
  2. sudo \${ARA_SYSROOT}/run.sh -s             (SIGTERM do emd)
  3. czeka, az proces emd zniknie

Opcje:
  --group NAZWA  function group aplikacji (domyslnie F0Group)
  --timeout S    limit czekania na zakonczenie emd (domyslnie 20)
  -h, --help     ta pomoc

Kod wyjscia: 0 = emd nie dziala, 1 = emd nadal dziala po limicie.
EOF
}

timeout=20
group="F0Group"
args=("$@")
while [[ $# -gt 0 ]]; do
  case "$1" in
    --group)
      [[ $# -ge 2 && "$2" =~ ^[A-Za-z0-9_]+$ ]] || die "--group wymaga nazwy"
      group="$2"
      shift
      ;;
    --timeout)
      [[ $# -ge 2 ]] || die "--timeout wymaga argumentu"
      [[ "$2" =~ ^[0-9]+$ ]] || die "--timeout: oczekiwano liczby, jest '$2'"
      timeout="$2"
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

reexec_in_container ${args[@]+"${args[@]}"}
require_container_env

run_sh="${ARA_SYSROOT}/run.sh"
if ! emd_running; then
  log "emd nie dziala; nic do zatrzymania"
  exit 0
fi
[[ -x "${run_sh}" ]] || die "emd dziala, ale brak ${run_sh}"

log "${group} -> Off"
run_sudo "${run_sh}" -c "${group}.Off" \
  || warn "run.sh -c ${group}.Off nieudany"

log "run.sh -s"
run_sudo "${run_sh}" -s || warn "run.sh -s nieudany"

waited=0
while emd_running; do
  if [[ "${waited}" -ge "${timeout}" ]]; then
    die "emd dziala nadal po ${timeout} s (sprawdz: pgrep -a emd)"
  fi
  sleep 1
  waited=$((waited + 1))
done
log "emd zatrzymany (po ${waited} s)"
