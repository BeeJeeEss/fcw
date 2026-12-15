# Copyright 2026 Borys Strzeboński, Konrad Sawina
# FCW F0-06: f0_probe_provider (event value_f64 + field warning). Kopia provider/CMakeLists.txt.
cmake_minimum_required(VERSION 3.16)
project(None)

include(files/aragen-helper.cmake)
include(${CMAKE_CURRENT_SOURCE_DIR}/../cmake/f0_smoke_warnings.cmake)

set(ARXML_PREFIX ${CMAKE_CURRENT_SOURCE_DIR}/../model)
set(ARA_GEN_ARXMLS
    ${ARA_GEN_ARXMLS}
    ${ARA_ARXMLS_DIR}/common
    ${ARXML_PREFIX}/library_common
    ${ARXML_PREFIX}/app
    ${ARXML_PREFIX}/library_for_machine1_integration
    ${ARA_ARXMLS_DIR}/development_machines/system
    ${ARA_ARXMLS_DIR}/development_machines/machine1/common)

aragen_helper_add_build_helper_library()

add_subdirectory(src)
