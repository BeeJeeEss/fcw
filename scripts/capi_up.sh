#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# Uruchamia kontener CAPI (devcontainer) z repo FCW zamontowanym pod
# /workspaces/fcw. Opcjonalnie odtwarza kontener i instaluje SDK.
# Uruchamiac NA HOSCIE.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") [--recreate] [--install-sdk] [-h|--help]

Uruchamia kontener CAPI (devcontainer up) dla ${CAPI_ROOT_HOST}
z bind mountem:
  ${FCW_ROOT} -> ${FCW_IN_CONTAINER}
i sprawdza, ze ${F0_APP_DIR_IN_CONTAINER} jest widoczny w kontenerze.

Opcje:
  --recreate     usun istniejacy kontener i utworz nowy (wymagane, gdy
                 kontener powstal bez mountu FCW). Kasuje \$HOME kontenera:
                 SDK, ARA_SYSROOT, ~/.isoft (decyzja D-007: tylko po
                 sygnale ludzi).
  --install-sdk  jesli brak \${SDK_INST_DIR}/ara-sysroot/build.sh, zainstaluj
                 SDK z jedynego pliku \${SDK_OUTPUT_DIR}/SDK-*.run
                 (README.rst:101). Build CAPI (build/) nie jest powtarzany.
  -h, --help     ta pomoc.

Zmienne: CAPI_ROOT_HOST (domyslnie ~/merit/capi).
Kontener nie jest zatrzymywany przez ten skrypt.
EOF
}

recreate=0
install_sdk=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --recreate) recreate=1 ;;
    --install-sdk) install_sdk=1 ;;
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

if in_capi_container; then
  die "capi_up.sh uruchamia sie na hoscie, nie w kontenerze"
fi
command -v devcontainer >/dev/null 2>&1 || die "brak 'devcontainer' na hoscie"
[[ -d "${CAPI_ROOT_HOST}/.devcontainer" ]] \
  || die "brak ${CAPI_ROOT_HOST}/.devcontainer (ustaw CAPI_ROOT_HOST)"

up_args=(
  up
  --workspace-folder "${CAPI_ROOT_HOST}"
  --mount "type=bind,source=${FCW_ROOT},target=${FCW_IN_CONTAINER}"
)
if [[ "${recreate}" -eq 1 ]]; then
  up_args+=(--remove-existing-container)
fi

log "devcontainer ${up_args[*]}"
devcontainer "${up_args[@]}"

dc_exec() {
  devcontainer exec --workspace-folder "${CAPI_ROOT_HOST}" "$@"
}

if ! dc_exec test -d "${F0_APP_DIR_IN_CONTAINER}"; then
  die "kontener dziala, ale bez ${FCW_IN_CONTAINER} (mount nie zostal" \
    "dodany do istniejacego kontenera). Powtorz z --recreate po sygnale."
fi
log "OK: ${F0_APP_DIR_IN_CONTAINER} widoczny w kontenerze"

if [[ "${install_sdk}" -eq 1 ]]; then
  # Skrypt wykonywany w kontenerze; zmienne rozwija bash kontenera.
  # shellcheck disable=SC2016
  dc_exec bash -c '
    set -euo pipefail
    if [[ -x "${SDK_INST_DIR}/ara-sysroot/build.sh" ]]; then
      echo "[capi_up.sh] SDK juz zainstalowane w ${SDK_INST_DIR}"
      exit 0
    fi
    shopt -s nullglob
    runs=("${SDK_OUTPUT_DIR}"/SDK-*.run)
    if [[ ${#runs[@]} -ne 1 ]]; then
      echo "[capi_up.sh] BLAD: oczekiwano 1 pliku SDK-*.run w" \
        "${SDK_OUTPUT_DIR}, jest ${#runs[@]}" >&2
      exit 1
    fi
    echo "[capi_up.sh] instalacja ${runs[0]} -> ${SDK_INST_DIR}"
    "${runs[0]}" "${SDK_INST_DIR}"
    test -x "${SDK_INST_DIR}/ara-sysroot/build.sh"
    test -x "${SDK_INST_DIR}/ara-sysroot/config.sh"
    echo "[capi_up.sh] OK: SDK zainstalowane"
  '
fi

log "gotowe. Dalej: scripts/f0_build.sh"
