#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# Buduje jeden projekt SDK i wdraza go na Machine1 razem z kontraktem z
# model/ i wdrozeniem SOME/IP z config/someip i config/machine1. Na hoscie
# przechodzi do kontenera. Projekt "fcw" to wspolne wdrozenie radar_provider
# i fcw_consumer z config/fcw (F2-01, D-024); reszta to katalogi z apps/.
#
# config.sh bierze ARXML tylko z <-a>/model i wdraza jeden katalog naraz
# (ara-config.sh:125-133), dlatego przed kazdym wdrozeniem skladamy
# <projekt>/.stage/model z kopii. Katalog .stage/ jest w .gitignore projektu.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") PROJEKT [--clean] [--apps-dir KATALOG] [--ip ADRES]
                    [--test-receiver]

PROJEKT: "fcw" (katalog config/fcw: radar_provider + fcw_consumer) albo nazwa
katalogu w apps/ (np. f1_contract_probe) z CMakeLists.txt i wlasnym model/.
Ponizej KAT to config/fcw albo apps/PROJEKT. Kroki:
  1. build.sh -i KAT
  2. KAT/.stage/model/{contract,config,app} z model/, config/someip,
     config/machine1 i KAT/model
  3. config.sh -m Machine1 -a KAT/.stage

Opcje:
  --clean             usun KAT/.build przed buildem
  --apps-dir KATALOG  tylko "fcw": katalog z radar_provider/ i fcw_consumer/
                      wzgledem repo (domyslnie apps; atrapy:
                      apps/f1_contract_probe/fcw_stubs). Zmiana katalogu
                      wymusza --clean.
  --ip ADRES          IP maszyny (domyslnie pierwszy adres z 'hostname -I')
  --test-receiver     tylko "fcw": dodaje odbiorce testowego z
                      tests/integration (dwie sondy, FcwTestGroup i
                      FcwTestGroup2, model config/fcw/test_receiver/model;
                      F3-04). Bez tej opcji wdrozenie go nie zawiera. Zmiana
                      wzgledem poprzedniego buildu wymusza --clean.
  -h, --help          ta pomoc

Logi: KAT/.run/build.log i config.log
Kod wyjscia: 0 = zbudowane i wdrozone, 1 = blad.
EOF
}

project=""
clean=0
apps_dir=""
ip=""
test_receiver=0
args=("$@")
while [[ $# -gt 0 ]]; do
  case "$1" in
    --clean) clean=1 ;;
    --test-receiver) test_receiver=1 ;;
    --apps-dir)
      [[ $# -ge 2 ]] || die "--apps-dir wymaga argumentu"
      apps_dir="$2"
      shift
      ;;
    --ip)
      [[ $# -ge 2 ]] || die "--ip wymaga argumentu"
      ip="$2"
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    -*)
      usage >&2
      die "nieznana opcja: $1"
      ;;
    *)
      [[ -z "${project}" ]] || die "podaj tylko jeden PROJEKT"
      project="$1"
      ;;
  esac
  shift
done
[[ "${project}" =~ ^[A-Za-z0-9_]+$ ]] \
  || die "podaj PROJEKT: fcw albo nazwe katalogu z apps/"
if [[ -n "${apps_dir}" ]]; then
  [[ "${project}" == "fcw" ]] || die "--apps-dir tylko dla projektu fcw"
  [[ "${apps_dir}" =~ ^[A-Za-z0-9_][A-Za-z0-9_/]*$ ]] \
    || die "--apps-dir: sciezka wzgledem repo, bez '..': '${apps_dir}'"
fi

if [[ "${test_receiver}" -eq 1 && "${project}" != "fcw" ]]; then
  die "--test-receiver tylko dla projektu fcw"
fi

reexec_in_container ${args[@]+"${args[@]}"}
require_container_env

if [[ "${project}" == "fcw" ]]; then
  app_dir="${FCW_IN_CONTAINER}/config/fcw"
  # build.sh nie przyjmuje -D; config/fcw/CMakeLists.txt czyta zmienna
  # srodowiskowa FCW_APPS_DIR.
  apps_dir="${apps_dir:-apps}"
  export FCW_APPS_DIR="${FCW_IN_CONTAINER}/${apps_dir%/}"
  # Czyta config/fcw/CMakeLists.txt (build.sh nie przyjmuje -D).
  export FCW_TEST_RECEIVER="${test_receiver}"
  [[ -d "${FCW_APPS_DIR}" ]] || die "brak ${FCW_APPS_DIR}"
else
  app_dir="${FCW_IN_CONTAINER}/apps/${project}"
fi
sdk_dir="${SDK_INST_DIR}/ara-sysroot"
[[ -f "${app_dir}/CMakeLists.txt" ]] || die "brak ${app_dir}/CMakeLists.txt"
[[ -d "${app_dir}/model" ]] || die "brak ${app_dir}/model"
[[ -x "${sdk_dir}/build.sh" && -x "${sdk_dir}/config.sh" ]] \
  || die "brak SDK w ${sdk_dir}; uruchom scripts/capi_up.sh --install-sdk"
# Podmiana plikow pod dzialajacym emd dalaby mylacy wynik.
if emd_running; then
  die "emd dziala; najpierw scripts/f0_stop.sh"
fi
if [[ -z "${ip}" ]]; then
  ip="$(hostname -I | awk '{print $1}')"
fi
[[ "${ip}" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || die "zly adres IP: '${ip}'"

run_dir="${app_dir}/.run"
build_log="${run_dir}/build.log"
config_log="${run_dir}/config.log"
mkdir -p "${run_dir}"
# Cache CMake pamieta katalogi binarne aplikacji; zmiana --apps-dir to
# zmiana zrodel, wiec budujemy od zera.
apps_mark="${app_dir}/.build/fcw_apps_dir.txt"
if [[ -n "${FCW_APPS_DIR:-}" && -d "${app_dir}/.build" ]] \
  && [[ "$(cat "${apps_mark}" 2>/dev/null || true)" != "${FCW_APPS_DIR}" ]]; then
  log "inny katalog aplikacji niz w poprzednim buildzie: --clean"
  clean=1
fi
# To samo dla odbiorcy testowego: cache CMake pamieta add_subdirectory.
receiver_mark="${app_dir}/.build/fcw_test_receiver.txt"
if [[ "${project}" == "fcw" && -d "${app_dir}/.build" ]] \
  && [[ "$(cat "${receiver_mark}" 2>/dev/null || echo 0)" != "${test_receiver}" ]]; then
  log "odbiorca testowy: inaczej niz w poprzednim buildzie: --clean"
  clean=1
fi
if [[ "${clean}" -eq 1 ]]; then
  rm -rf "${app_dir}/.build"
fi

# build.sh zwraca 0 takze przy bledzie (sdk-build.sh.template:119-132).
# install_manifest.txt powstaje na koncu udanego `make install`.
log "build: ${sdk_dir}/build.sh -i ${app_dir}"
rm -f "${app_dir}/.build/install_manifest.txt"
"${sdk_dir}/build.sh" -i "${app_dir}" >"${build_log}" 2>&1 || true
if grep -nE '(\berror\b|warning:|Error [0-9]+|aragen failed)' \
  "${build_log}" >&2; then
  die "bledy albo ostrzezenia w buildzie (log: ${build_log})"
fi
[[ -s "${app_dir}/.build/install_manifest.txt" ]] \
  || die "build nieudany (log: ${build_log})"
if [[ -n "${FCW_APPS_DIR:-}" ]]; then
  printf '%s\n' "${FCW_APPS_DIR}" >"${apps_mark}"
  printf '%s\n' "${test_receiver}" >"${receiver_mark}"
fi

stage_model="${app_dir}/.stage/model"
log "skladam ${stage_model}"
rm -rf "${app_dir}/.stage"
mkdir -p "${stage_model}/contract"
cp "${FCW_IN_CONTAINER}"/model/*.arxml "${stage_model}/contract/"
# Tylko wspolne wdrozenie: config/fcw to model jednego projektu i nie moze
# trafic do innych (np. f1_contract_probe).
mkdir -p "${stage_model}/config"
cp -r "${FCW_IN_CONTAINER}/config/someip" "${FCW_IN_CONTAINER}/config/machine1" \
  "${stage_model}/config/"
cp -r "${app_dir}/model" "${stage_model}/app"
if [[ "${test_receiver}" -eq 1 ]]; then
  mkdir -p "${stage_model}/test"
  cp "${FCW_IN_CONTAINER}"/tests/integration/model/*.arxml \
    "${app_dir}"/test_receiver/model/*.arxml "${stage_model}/test/"
fi

log "config.sh -m Machine1 -a ${app_dir}/.stage -p ${ip}"
"${sdk_dir}/config.sh" -m Machine1 -s "${ARA_SYSROOT}" \
  -a "${app_dir}/.stage" -p "${ip}" >"${config_log}" 2>&1 || true
# Komunikat z ara-config.sh:137-142; kod wyjscia pochodzi z ostatniego cp.
grep -q 'Machine configuration updated successfully' "${config_log}" \
  || die "configMachine nieudany (log: ${config_log})"
# F2-16 (M-060): lista Recover FcwSM: Sleep 1 s, Running, powrot do Initial
# przed Sync. Pozycji Sleep (czas) i StartStateMachine nie da sie opisac
# w ARXML, wiec dopisujemy je do wygenerowanego manifestu SM (opis
# w scripts/lib/fcw_sm_patch.py).
if [[ "${project}" == "fcw" ]]; then
  sm_json="${ARA_SYSROOT}/ara/core/1.0.0/etc/state_manager/state_machine.json"
  python3 -I "${FCW_SCRIPTS_DIR}/lib/fcw_sm_patch.py" "${sm_json}" \
    --sleep 1 --early-start \
    || die "nie dopisano powrotu FcwSM do Initial w ${sm_json}"
fi
# F3-04: odbiorca testowy jest w wdrozeniu tylko z --test-receiver.
if [[ "${project}" == "fcw" ]]; then
  receiver_built=0
  grep -q '/fcw_test_receiver$' "${app_dir}/.build/install_manifest.txt" \
    && receiver_built=1
  receiver_deployed=0
  [[ -e "${ARA_SYSROOT}/ara/swcls/FcwTest" ]] && receiver_deployed=1
  [[ "${receiver_built}" -eq "${test_receiver}" \
    && "${receiver_deployed}" -eq "${test_receiver}" ]] \
    || die "odbiorca testowy: oczekiwano ${test_receiver}, build" \
      "${receiver_built}, ara/swcls/FcwTest ${receiver_deployed}"
fi
[[ -x "${ARA_SYSROOT}/run.sh" ]] || die "brak ${ARA_SYSROOT}/run.sh"
log "OK: ${app_dir#"${FCW_IN_CONTAINER}"/} wdrozone na Machine1"
