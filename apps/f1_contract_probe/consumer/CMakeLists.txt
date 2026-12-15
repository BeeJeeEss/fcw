# Copyright 2026 Borys Strzeboński, Konrad Sawina
# FCW F1-07: f1_contract_consumer.
cmake_minimum_required(VERSION 3.16)
project(None)

include(files/aragen-helper.cmake)
include(${CMAKE_CURRENT_SOURCE_DIR}/../cmake/f1_contract_probe.cmake)

set(ARA_GEN_ARXMLS
    ${ARA_GEN_ARXMLS}
    ${ARA_ARXMLS_DIR}/common
    ${F1_PROBE_ARXMLS}
    ${ARA_ARXMLS_DIR}/development_machines/system
    ${ARA_ARXMLS_DIR}/development_machines/machine1/common)

aragen_helper_add_build_helper_library()

add_subdirectory(src)
