# Copyright 2026 Borys Strzeboński, Konrad Sawina
# Wspolna konfiguracja obu exe proby F1-07.

# ARXML dla ara-gen: kontrakt i wdrozenie prosto z repo, bez kopii.
get_filename_component(FCW_REPO_DIR ${CMAKE_CURRENT_LIST_DIR}/../../.. ABSOLUTE)
get_filename_component(F1_PROBE_DIR ${CMAKE_CURRENT_LIST_DIR}/.. ABSOLUTE)
set(F1_PROBE_ARXMLS
    ${FCW_REPO_DIR}/model
    ${FCW_REPO_DIR}/config/someip
    ${FCW_REPO_DIR}/config/machine1
    ${F1_PROBE_DIR}/model)

function(f1_probe_set_language target)
  set_target_properties(${target} PROPERTIES
    CXX_STANDARD 14
    CXX_STANDARD_REQUIRED ON
    CXX_EXTENSIONS OFF)
  target_include_directories(${target} PRIVATE ${F1_PROBE_DIR})
  target_compile_options(${target} PRIVATE -Wall -Wextra -Wpedantic -Werror)
endfunction()

# Exe: kod ara-gen jako SYSTEM, jak w aplikacjach (bez -I na te katalogi).
function(f1_probe_add_executable target)
  add_executable(${target} ${ARGN})
  target_link_libraries(${target} ${ARA_GEN_BUILD_HELPER_LIBRARY})
  add_dependencies(${target} ${ARA_GEN_BUILD_HELPER_LIBRARY})
  f1_probe_set_language(${target})
  set(gen_dir ${PROJECT_BINARY_DIR}/gen/${target})
  target_include_directories(${target} SYSTEM PRIVATE
    ${gen_dir}/includes
    ${gen_dir}/net-bindings)
  aragen_helper_register_target(TARGET ${target} TYPE EXE)

  # Ten sam kod z naglowkami ara-gen przez zwykle -I: -Werror obejmuje wtedy
  # takze kod wygenerowany z kontraktu.
  add_library(${target}_strict OBJECT ${ARGN})
  target_link_libraries(${target}_strict ${ARA_GEN_BUILD_HELPER_LIBRARY})
  add_dependencies(${target}_strict ${ARA_GEN_BUILD_HELPER_LIBRARY})
  f1_probe_set_language(${target}_strict)
endfunction()
