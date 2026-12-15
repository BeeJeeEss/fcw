# Copyright 2026 Borys Strzeboński, Konrad Sawina
# Opcje projektu FCW. Właściciel: Build & Quality.
include_guard(GLOBAL)

option(FCW_WITH_CAPI
  "Buduj aplikacje z SDK CAPI (ara::com, ara::exec, ara::log). TODO" OFF)
option(FCW_BUILD_TESTS "Buduj testy jednostkowe (GoogleTest) i ctest" ON)
option(FCW_WERROR "Traktuj ostrzeżenia w naszych celach jako błędy" ON)

# Wzorzec ścieżek kodu generowanego (ara-gen). Taki kod jest wyłączony z
# ostrzeżeń, formatowania i linterów. Ścieżki względem katalogu źródeł,
# separator "/". ara-gen zapisuje do ${PROJECT_BINARY_DIR}/gen/<exe>/
# (SKILL.md capi-integration, sekcja e); potwierdzone przez Integratora w
# flags.make po buildzie F0 (F0-07), np. .build/provider/gen/f0_provider/.
set(FCW_GENERATED_DIR_REGEX "/gen/"
  CACHE STRING "Regex ścieżek kodu generowanego (wyłączony z jakości)")

# Katalogi z naszym kodem, które obejmują cele jakości.
set(FCW_QUALITY_DIRS libs apps tests
  CACHE STRING "Katalogi z naszym kodem dla format-check/lint/analyze")

# Dodaje podkatalog tylko, gdy jego właściciel utworzył w nim CMakeLists.txt.
function(fcw_add_subdirectory_if_present rel_dir)
  set(abs_dir "${PROJECT_SOURCE_DIR}/${rel_dir}")
  if(EXISTS "${abs_dir}/CMakeLists.txt")
    message(STATUS "FCW: dodaję ${rel_dir}")
    add_subdirectory("${abs_dir}")
  else()
    message(STATUS "FCW: pomijam ${rel_dir} (brak CMakeLists.txt)")
  endif()
endfunction()

function(fcw_print_summary)
  message(STATUS "---------------- FCW ----------------")
  message(STATUS "Tryb CAPI         : ${FCW_WITH_CAPI}")
  message(STATUS "Testy             : ${FCW_BUILD_TESTS}")
  message(STATUS "Build type        : ${CMAKE_BUILD_TYPE}")
  message(STATUS "Kompilator        : ${CMAKE_CXX_COMPILER_ID} "
                 "${CMAKE_CXX_COMPILER_VERSION}")
  message(STATUS "Standard C++      : ${CMAKE_CXX_STANDARD}")
  message(STATUS "-Werror           : ${FCW_WERROR}")
  message(STATUS "Sanitizery        : ${FCW_SANITIZERS}")
  message(STATUS "-------------------------------------")
endfunction()
