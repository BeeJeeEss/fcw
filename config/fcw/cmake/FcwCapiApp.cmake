# Copyright 2026 Borys Strzeboński, Konrad Sawina
# FCW F2-01: cel aplikacji FCW z CAPI (ara-gen + exe + instalacja dla
# config.sh). Wlasciciel: Integrator CAPI. Flagi, -isystem dla sysrootu i
# kodu ara-gen oraz compile_commands.json daje cmake/FcwCapi.cmake
# (Build & Quality, F2-02): fcw_capi_target_defaults().
#
#   fcw_capi_add_executable(<exe>
#     SOURCES <plik>...
#     [LINK_LIBRARIES <cel>...])
#
# <exe>: radar_provider albo fcw_consumer (FCW_CAPI_EXECUTABLES w
# FcwDeployment.cmake). Funkcja: ara-gen dla <exe> (naglowki w
# ${PROJECT_BINARY_DIR}/gen/<exe>/ jako -isystem), add_executable,
# fcw_capi_target_defaults (ostrzezenia FCW, -Werror, C++14), katalog repo
# jako PRIVATE include, instalacja exe do ara_binout dla config.sh.
#
# Dolaczaja: config/fcw/CMakeLists.txt (wdrozenie, scripts/fcw_run.sh) oraz
# glowny CMakeLists.txt z FCW_WITH_CAPI=ON (po include(FcwCapi)), zeby
# apps/<exe>/CMakeLists.txt dzialal w obu projektach bez zmian.
include_guard(GLOBAL)

include("${CMAKE_CURRENT_LIST_DIR}/../../../cmake/FcwCapi.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/FcwDeployment.cmake")

# Pakiety ara i binding SOME/IP raz na projekt, jak w
# samples/helloworld-cm/*/files/aragen-helper.cmake. USE_NSOMEIP2 musi byc
# ustawione przed find_package(ara-gen) (ara-gen.cmake:58-64).
set(ARA_GEN_ARA_LIBS ara::core ara::exec::execution_client)
set(ARA_GEN_ARA_LIBS_LOOP_REFERENCE ara_com ara_com_nsomeip)
set(USE_NSOMEIP2 ON)
set(HAS_SOMEIP_BINDING ON)
find_package(isoft-cmake-common REQUIRED)
find_package(ara-arxmls REQUIRED)
find_package(ara-gen REQUIRED)
find_package(ara-core REQUIRED)
find_package(ara-exec-execution-client REQUIRED)
find_package(ara-com REQUIRED)
find_package(ara-com-nsomeip REQUIRED)

function(fcw_capi_add_executable target)
  cmake_parse_arguments(ARG "" "" "SOURCES;LINK_LIBRARIES" ${ARGN})
  if(NOT target IN_LIST FCW_CAPI_EXECUTABLES)
    message(FATAL_ERROR "fcw_capi_add_executable(${target}): nieznane exe; "
      "znane: ${FCW_CAPI_EXECUTABLES} (config/fcw/cmake/FcwDeployment.cmake)")
  endif()
  if(NOT ARG_SOURCES OR ARG_UNPARSED_ARGUMENTS)
    message(FATAL_ERROR "fcw_capi_add_executable(${target} SOURCES ... "
      "[LINK_LIBRARIES ...]): brak SOURCES albo nieznane argumenty "
      "'${ARG_UNPARSED_ARGUMENTS}'")
  endif()

  # Zmienne czytane przez makra ara-gen (ara-gen-helper-base.cmake:139-169).
  # Funkcja ma wlasny zakres, wiec obie aplikacje moga byc w jednym projekcie.
  set(ARA_GEN_EXECUTABLE ${target})
  set(ARA_GEN_EXECUTABLE_FQN "${FCW_CAPI_FQN_${target}}")
  set(ARA_GEN_ARXMLS
    "${ARA_ARXMLS_DIR}/common"
    ${FCW_CAPI_ARXML_DIRS}
    "${ARA_ARXMLS_DIR}/development_machines/system"
    "${ARA_ARXMLS_DIR}/development_machines/machine1/common")
  aragen_helper_add_build_helper_library()

  add_executable(${target} ${ARG_SOURCES})
  target_link_libraries(${target} PRIVATE
    ${ARA_GEN_BUILD_HELPER_LIBRARY} ${ARG_LINK_LIBRARIES})
  add_dependencies(${target} ${ARA_GEN_BUILD_HELPER_LIBRARY})
  # #include "apps/<exe>/plik.h" (sciezka od korzenia repo, jak straznik
  # naglowka liczony przez cpplint).
  target_include_directories(${target} PRIVATE "${FCW_REPO_DIR}")
  # Kod ara-gen gen/<exe>/ i sysroot jako -isystem, ostrzezenia FCW, -Werror.
  fcw_capi_target_defaults(${target} GEN_EXE ${target})
  aragen_helper_register_target(TARGET ${target} TYPE EXE)
endfunction()
