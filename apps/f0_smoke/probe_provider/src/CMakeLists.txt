# Copyright 2026 Borys Strzeboński, Konrad Sawina
# Wzorzec: samples/helloworld-cm/client/src/CMakeLists.txt
# latency_provider.cc: pomiar opoznienia F1-01.
set(EXE_src main.cc latency_provider.cc)
set(EXE_target ${ARA_GEN_EXECUTABLE})

add_executable(${EXE_target} ${EXE_src})
set_target_properties(${EXE_target} PROPERTIES OUTPUT_NAME ${ARA_GEN_EXECUTABLE})
target_link_libraries(${EXE_target} ${ARA_GEN_BUILD_HELPER_LIBRARY})
add_dependencies(${EXE_target} ${ARA_GEN_BUILD_HELPER_LIBRARY})
# Korzen include: apps/f0_smoke (probe_common/, <probe>/src/).
target_include_directories(${EXE_target} PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../..)

# Katalog wyjscia ara-gen: ara-gen-helper-base.cmake:164 (gen/<exe>).
f0_smoke_apply_warnings(${EXE_target} ${PROJECT_BINARY_DIR}/gen/${ARA_GEN_EXECUTABLE})

# Instalacja exe do ~/.isoft/tmp/ara_binout/<FQN>/<SDK_NAME>/ (config.sh bierze je stamtad).
aragen_helper_register_target(TARGET ${EXE_target} TYPE EXE)
