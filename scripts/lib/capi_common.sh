#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# Wspolne funkcje skryptow Integratora CAPI (FCW). Tylko do `source`.
#
# Zalozenia (zrodla w ~/merit/capi):
# - kontener CAPI ma ENV CAPI_SRC_DIR, SDK_OUTPUT_DIR, SDK_INST_DIR,
#   ARA_SYSROOT (.devcontainer/Dockerfile:71-85),
# - repo FCW jest zamontowane w kontenerze pod /workspaces/fcw
#   (scripts/capi_up.sh, decyzja D-007).

# shellcheck disable=SC2034  # zmienne uzywane przez skrypty wolajace

if [[ -n "${FCW_CAPI_COMMON_LOADED:-}" ]]; then
  return 0
fi
FCW_CAPI_COMMON_LOADED=1

FCW_SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FCW_ROOT="$(cd "${FCW_SCRIPTS_DIR}/.." && pwd)"

# Host: katalog z .devcontainer CAPI (workspace folder dla devcontainer CLI).
CAPI_ROOT_HOST="${CAPI_ROOT_HOST:-${HOME}/merit/capi}"
# Kontener: punkt montowania repo FCW.
FCW_IN_CONTAINER="/workspaces/fcw"
F0_APP_DIR_IN_CONTAINER="${FCW_IN_CONTAINER}/apps/f0_smoke"

log() {
  printf '[%s] %s\n' "$(basename "$0")" "$*"
}

warn() {
  printf '[%s] UWAGA: %s\n' "$(basename "$0")" "$*" >&2
}

die() {
  printf '[%s] BLAD: %s\n' "$(basename "$0")" "$*" >&2
  exit 1
}

# Prawda, gdy jestesmy w kontenerze CAPI z zamontowanym FCW.
in_capi_container() {
  [[ -n "${CAPI_SRC_DIR:-}" && -n "${SDK_INST_DIR:-}" \
    && -d "${FCW_IN_CONTAINER}" ]]
}

# Jesli wolane na hoscie, uruchamia ten sam skrypt w kontenerze CAPI
# (devcontainer exec) z tymi samymi argumentami i konczy proces hosta jego
# kodem wyjscia. W kontenerze nic nie robi.
# Uzycie: reexec_in_container "$@"
reexec_in_container() {
  if in_capi_container; then
    return 0
  fi
  command -v devcontainer >/dev/null 2>&1 \
    || die "brak 'devcontainer' na hoscie; uruchom skrypt w kontenerze CAPI"
  [[ -d "${CAPI_ROOT_HOST}/.devcontainer" ]] \
    || die "brak ${CAPI_ROOT_HOST}/.devcontainer (ustaw CAPI_ROOT_HOST)"
  local script_name
  script_name="$(basename "$0")"
  log "host -> kontener CAPI: ${FCW_IN_CONTAINER}/scripts/${script_name}"
  exec devcontainer exec --workspace-folder "${CAPI_ROOT_HOST}" \
    bash "${FCW_IN_CONTAINER}/scripts/${script_name}" "$@"
}

# Sprawdza zmienne srodowiska kontenera i zwraca blad z czytelnym opisem.
require_container_env() {
  local var
  for var in CAPI_SRC_DIR SDK_OUTPUT_DIR SDK_INST_DIR ARA_SYSROOT; do
    [[ -n "${!var:-}" ]] || die "brak zmiennej ${var} (to nie kontener CAPI?)"
  done
  [[ -d "${F0_APP_DIR_IN_CONTAINER}" ]] \
    || die "brak ${F0_APP_DIR_IN_CONTAINER}; uruchom scripts/capi_up.sh"
}

# sudo bez hasla (run.sh wymaga roota: README.rst:126).
# Uzytkownik vscode ma NOPASSWD:ALL w /etc/sudoers.d kontenera; sudo -n
# dziala (F0-07: B3b_f0_run.log; F1-01: f1/regression_f0_run.txt).
run_sudo() {
  sudo -n "$@"
}

# Czy dziala emd (Execution Management) - proces startowany przez ara_loader.
emd_running() {
  pgrep -x emd >/dev/null 2>&1
}
