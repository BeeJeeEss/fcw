#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# Buduje i instaluje pare F0 smoke (f0_provider, f0_consumer) przez
# build.sh -i z SDK CAPI. Na hoscie przechodzi do kontenera (devcontainer
# exec), w kontenerze dziala bezposrednio.
#
# build.sh nie ma `set -e` i nie zwraca bledu cmake/make
# (isoft/sdk-utils/src/template/sdk-build.sh.template:119-132), wiec wynik
# sprawdzamy po plikach wyjsciowych.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") [--clean] [--no-werror] [-h|--help]

Buduje apps/f0_smoke w kontenerze CAPI:
  \${SDK_INST_DIR}/ara-sysroot/build.sh -i ${F0_APP_DIR_IN_CONTAINER}
(cmake + make + make install w apps/f0_smoke/.build). make install kladzie
exe do ~/.isoft/tmp/ara_binout/<FQN exe>/<SDK>/ (dla config.sh) i model
do <sysroot>/ara/framework/<wersja>/share/samples/f0_smoke/model.

Opcje:
  --clean      usun apps/f0_smoke/.build przed buildem.
  --no-werror  buduj bez -Werror (F0_SMOKE_WERROR=OFF), np. gdy ostrzezenia
               pochodza z kodu ara-gen.
  -h, --help   ta pomoc.

Log: apps/f0_smoke/.run/build.log
EOF
}

clean=0
werror="ON"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --clean) clean=1 ;;
    --no-werror) werror="OFF" ;;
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
build_sh="${SDK_INST_DIR}/ara-sysroot/build.sh"
[[ -x "${build_sh}" ]] \
  || die "brak ${build_sh}; uruchom scripts/capi_up.sh --install-sdk"

run_dir="${app_dir}/.run"
mkdir -p "${run_dir}"
build_log="${run_dir}/build.log"

if [[ "${clean}" -eq 1 ]]; then
  log "usuwam ${app_dir}/.build"
  rm -rf "${app_dir}/.build"
fi

stamp="${run_dir}/build.stamp"
touch "${stamp}"
# Gwarantuje, ze pliki z tego builda sa nowsze niz stamp (rozdzielczosc mtime).
sleep 1

export F0_SMOKE_WERROR="${werror}"
log "F0_SMOKE_WERROR=${F0_SMOKE_WERROR}; ${build_sh} -i ${app_dir}"
# build.sh moze zwrocic 0 mimo bledu; status sprawdzamy nizej.
set +e
"${build_sh}" -i "${app_dir}" 2>&1 | tee "${build_log}"
build_rc="${PIPESTATUS[0]}"
set -e
log "build.sh zakonczony kodem ${build_rc}"

fail=0
check_newer() {
  local path="$1"
  if [[ -f "${path}" && "${path}" -nt "${stamp}" ]]; then
    log "OK: ${path}"
  else
    warn "brak lub nieaktualny: ${path}"
    fail=1
  fi
}

check_newer "${app_dir}/.build/provider/src/f0_provider"
check_newer "${app_dir}/.build/consumer/src/f0_consumer"
# F0-06: para probe (REQ-13, DEC-12 (c)).
check_newer "${app_dir}/.build/probe_provider/src/f0_probe_provider"
check_newer "${app_dir}/.build/probe_consumer/src/f0_probe_consumer"

# ara-gen-helper-base.cmake:131-153 -> ${HOME}/.isoft/tmp/ara_binout/<FQN>/<SDK>/
binout="${HOME}/.isoft/tmp/ara_binout"
shopt -s nullglob
for exe in F0ProviderApp/exe/f0_provider F0ConsumerApp/exe/f0_consumer \
  F0ProbeProviderApp/exe/f0_probe_provider \
  F0ProbeConsumerApp/exe/f0_probe_consumer; do
  matches=("${binout}/${exe}"/*/"$(basename "${exe}")")
  if [[ ${#matches[@]} -eq 0 ]]; then
    warn "brak zainstalowanego ${binout}/${exe}/<SDK>/$(basename "${exe}")"
    fail=1
  else
    for m in "${matches[@]}"; do
      check_newer "${m}"
    done
  fi
done
shopt -u nullglob

if grep -qE '(\berror\b|Error [0-9]+|aragen failed)' "${build_log}"; then
  warn "w ${build_log} sa linie z bledami:"
  grep -nE '(\berror\b|Error [0-9]+|aragen failed)' "${build_log}" \
    | head -20 >&2 || true
  fail=1
fi

if [[ "${build_rc}" -ne 0 || "${fail}" -ne 0 ]]; then
  die "build F0 nieudany (log: ${build_log})"
fi
log "build F0 OK. Dalej: scripts/f0_config.sh"
