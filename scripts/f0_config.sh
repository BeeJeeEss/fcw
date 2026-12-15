#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# Konfiguruje Machine1 (configMachine przez config.sh z SDK) z modelem
# apps/f0_smoke/model. Na hoscie przechodzi do kontenera CAPI.
#
# config.sh konczy sie kodem ostatniego `cp`, nie configMachine
# (isoft/sdk-utils/src/template/ara-config.sh:135-145,177-179), wiec sukces
# rozpoznajemy po komunikacie w logu.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") [--ip ADRES] [-h|--help]

Wola w kontenerze CAPI:
  \${SDK_INST_DIR}/ara-sysroot/config.sh -m Machine1 -s \${ARA_SYSROOT} \\
      -a ${F0_APP_DIR_IN_CONTAINER} -p <ADRES>
config.sh bierze ARXML aplikacji tylko z <-a>/model (ara-config.sh:125-133),
czyli z apps/f0_smoke/model, bez katalogu posredniego.

Wymaga wczesniejszego scripts/f0_build.sh (exe w ~/.isoft/tmp/ara_binout).

Opcje:
  --ip ADRES  IP maszyny wpisywane do manifestow JSON (domyslnie pierwszy
              adres z 'hostname -I' w kontenerze).
  -h, --help  ta pomoc.

Log: apps/f0_smoke/.run/config.log
EOF
}

ip=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --ip)
      [[ $# -ge 2 ]] || die "--ip wymaga argumentu"
      ip="$2"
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

reexec_in_container "$@"
require_container_env

app_dir="${F0_APP_DIR_IN_CONTAINER}"
config_sh="${SDK_INST_DIR}/ara-sysroot/config.sh"
[[ -x "${config_sh}" ]] \
  || die "brak ${config_sh}; uruchom scripts/capi_up.sh --install-sdk"
[[ -d "${app_dir}/model" ]] || die "brak ${app_dir}/model"

if [[ -z "${ip}" ]]; then
  ip="$(hostname -I | awk '{print $1}')"
fi
[[ "${ip}" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || die "zly adres IP: '${ip}'"

run_dir="${app_dir}/.run"
mkdir -p "${run_dir}"
config_log="${run_dir}/config.log"

log "${config_sh} -m Machine1 -s ${ARA_SYSROOT} -a ${app_dir} -p ${ip}"
set +e
"${config_sh}" -m Machine1 -s "${ARA_SYSROOT}" -a "${app_dir}" -p "${ip}" \
  2>&1 | tee "${config_log}"
config_rc="${PIPESTATUS[0]}"
set -e
log "config.sh zakonczony kodem ${config_rc}"

# Komunikaty z ara-config.sh:137-142.
if ! grep -q 'Machine configuration updated successfully' "${config_log}"; then
  die "configMachine nieudany (log: ${config_log})"
fi
[[ "${config_rc}" -eq 0 ]] || die "config.sh zwrocil ${config_rc}"
[[ -x "${ARA_SYSROOT}/run.sh" ]] || die "brak ${ARA_SYSROOT}/run.sh"

# Uklad po configMachine: katalog procesu to
# ara/swcls/F0Smoke/<wersja>/etc/<proces> w ARA_SYSROOT (potwierdzone
# w F0-07: B2b_f0_config.log:4783-4786). Szukamy po nazwie procesu,
# niezaleznie od wersji. Brak = ostrzezenie, nie blad.
for proc in f0_provider_process f0_consumer_process; do
  found="$(find "${ARA_SYSROOT}" -name "${proc}*" -print 2>/dev/null \
    | head -5 || true)"
  if [[ -n "${found}" ]]; then
    log "OK: pliki ${proc}:"
    printf '%s\n' "${found}" | sed 's/^/  /'
  else
    warn "nie znaleziono plikow '${proc}*' w ${ARA_SYSROOT}"
  fi
done

log "konfiguracja Machine1 OK. Dalej: scripts/f0_run.sh"
