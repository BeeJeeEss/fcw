# Copyright 2026 Borys Strzeboński, Konrad Sawina
# Opcje projektu FCW. Właściciel: Build & Quality.
include_guard(GLOBAL)

option(FCW_WITH_CAPI
  "Buduj aplikacje z SDK CAPI (kontener CAPI, toolchain SDK)" OFF)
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

# Bramka analizy dla kodu z CAPI (cmake/fcw_quality.py, F2-02). Build z CAPI
# idzie w kontenerze, analiza na hoście (D-010): host czyta
# compile_commands.json z buildu w kontenerze i przepisuje ścieżki.
#  - FCW_CAPI_DIRS: katalogi kodu z ara::. Każdy plik .cc z nich musi być
#    w compile_commands.json z buildu CAPI, inaczej clang-tidy i analyze
#    kończą się błędem (nie „POMINIĘTE”).
#  - FCW_CAPI_TIDY_DIRS: to samo dla kodu testowego z ara::, ale tylko w
#    clang-tidy (D-043). Baza: build/capi-test-receiver.
#  - FCW_CAPI_REPO_PREFIX: repo FCW w kontenerze (mount, D-007).
#  - FCW_CAPI_SDK_SYSROOT -> FCW_CAPI_HOST_SYSROOT: sysroot SDK w kontenerze
#    i jego odpowiednik na hoście (tylko do czytania).
set(FCW_CAPI_DIRS apps/radar_provider apps/fcw_consumer libs/fcw_error_domain
  CACHE STRING "Katalogi kodu z ara:: objęte bramką analizy z buildu CAPI")
set(FCW_CAPI_TIDY_DIRS tests/integration
  CACHE STRING "Katalogi kodu testowego z ara:: objęte tylko clang-tidy")
set(FCW_CAPI_REPO_PREFIX "/workspaces/fcw"
  CACHE STRING "Ścieżka repo FCW w kontenerze CAPI")
set(FCW_CAPI_SDK_SYSROOT "/home/vscode/capi/sdk-native/ara-sysroot"
  CACHE STRING "Sysroot SDK CAPI w kontenerze")
set(FCW_CAPI_HOST_SYSROOT "$ENV{HOME}/merit/capi/build/ara-sysroot"
  CACHE PATH "Sysroot SDK CAPI widoczny na hoście (tylko do czytania)")

# Dodaje podkatalog tylko, gdy jego właściciel utworzył w nim CMakeLists.txt.
function(fcw_add_subdirectory_if_present rel_dir)
  set(abs_dir "${CMAKE_CURRENT_SOURCE_DIR}/${rel_dir}")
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
