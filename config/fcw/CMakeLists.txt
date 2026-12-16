# Copyright 2026 Borys Strzeboński, Konrad Sawina
# FCW F2-01: wspolne wdrozenie radar_provider i fcw_consumer na Machine1
# (D-024). Wlasciciel: Integrator CAPI.
#
# Projekt dla build.sh SDK (build.sh -i config/fcw): buduje biblioteki z
# libs/ i obie aplikacje z apps/ jednym toolchainem CAPI. Developerzy tu nie
# pisza: apps/<exe>/CMakeLists.txt wola fcw_capi_add_executable()
# (wzorzec: config/README.md). Komendy: scripts/fcw_run.sh, scripts/fcw_stop.sh.
#
# build.sh nie przyjmuje -D, dlatego katalog aplikacji mozna zmienic tylko
# zmienna srodowiskowa FCW_APPS_DIR (atrapy: scripts/fcw_run.sh --stubs).
cmake_minimum_required(VERSION 3.16)
project(fcw_deployment LANGUAGES CXX)

include(GNUInstallDirs)

get_filename_component(FCW_REPO_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../.."
  ABSOLUTE)
list(APPEND CMAKE_MODULE_PATH
  "${FCW_REPO_DIR}/cmake"
  "${CMAKE_CURRENT_SOURCE_DIR}/cmake")

# Testy jednostkowe buduje glowny CMakeLists.txt na hoscie, nie ten projekt.
set(FCW_BUILD_TESTS OFF CACHE BOOL "Testy jednostkowe (tu wylaczone)" FORCE)
# FcwCapiApp dolacza cmake/FcwCapi.cmake (Build & Quality: opcje, flagi,
# -isystem, compile_commands.json) i znajduje pakiety ara.
include(FcwCapiApp)

if(DEFINED ENV{FCW_APPS_DIR} AND NOT "$ENV{FCW_APPS_DIR}" STREQUAL "")
  set(FCW_APPS_DIR "$ENV{FCW_APPS_DIR}")
  set(_fcw_apps_bin "stubs")
else()
  set(FCW_APPS_DIR "${FCW_REPO_DIR}/apps")
  set(_fcw_apps_bin "apps")
endif()
message(STATUS "FCW: aplikacje z ${FCW_APPS_DIR}")

# Katalog spoza drzewa projektu: add_subdirectory wymaga katalogu buildu.
function(_fcw_deploy_add src_dir bin_dir required)
  if(EXISTS "${src_dir}/CMakeLists.txt")
    message(STATUS "FCW: dodaje ${src_dir}")
    add_subdirectory("${src_dir}" "${CMAKE_BINARY_DIR}/${bin_dir}")
  elseif(required)
    message(FATAL_ERROR "FCW: brak ${src_dir}/CMakeLists.txt")
  else()
    message(STATUS "FCW: pomijam ${src_dir} (brak CMakeLists.txt)")
  endif()
endfunction()

# Biblioteki przed aplikacjami: cele fcw::... musza istniec przy linkowaniu.
# fcw_error_domain potrzebuje ara::core, dlatego po include(FcwCapiApp).
_fcw_deploy_add("${FCW_REPO_DIR}/libs/fcw_core" libs/fcw_core FALSE)
_fcw_deploy_add("${FCW_REPO_DIR}/libs/fcw_error_domain" libs/fcw_error_domain
  FALSE)
_fcw_deploy_add("${FCW_REPO_DIR}/libs/scenario_reader" libs/scenario_reader
  FALSE)
foreach(_exe IN LISTS FCW_CAPI_EXECUTABLES)
  _fcw_deploy_add("${FCW_APPS_DIR}/${_exe}" "${_fcw_apps_bin}/${_exe}" TRUE)
endforeach()

# F3-04: odbiorca testowy z tests/integration tylko na zadanie
# (scripts/fcw_deploy.sh fcw --test-receiver ustawia FCW_TEST_RECEIVER=1).
# Zwykle wdrozenie pary go nie buduje ani nie wdraza.
if("$ENV{FCW_TEST_RECEIVER}" STREQUAL "1")
  _fcw_deploy_add("${FCW_REPO_DIR}/tests/integration" test_receiver TRUE)
endif()

# config.sh wymaga katalogu share/samples (ara-config.sh:103-107). Kontraktu
# tu nie kopiujemy: config.sh dostaje katalog .stage/ (scripts/fcw_deploy.sh).
install(DIRECTORY model/
  DESTINATION ${CMAKE_INSTALL_DATAROOTDIR}/samples/fcw/model
  COMPONENT dev)
