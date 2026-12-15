# Copyright 2026 Borys Strzeboński, Konrad Sawina
# FCW – Forward Collision Warning na AUTOSAR Adaptive (CAPI 1.0, R20-11).
# Główny plik budowania. Właściciel: Build & Quality.
#
# Tryby:
#   FCW_WITH_CAPI=OFF (domyślnie): fcw_core + testy jednostkowe, szybka pętla
#                                  na hoście, bez SDK CAPI.
#   FCW_WITH_CAPI=ON:              TODO – aplikacje radar_provider i
#                                  fcw_consumer z SDK CAPI (cmake/FcwCapi.cmake).
#
# Szybki start (host, narzędzia z cmake/quality-tools-requirements.txt):
#   cmake --workflow --preset debug        # configure + build + ctest
#
# Podkatalogi należą do innych agentów (AGENTS.md). Dodajemy je tylko wtedy,
# gdy ich właściciel utworzył w nich CMakeLists.txt.

# 3.16 = CMake z kontenera CAPI (Ubuntu 20.04). Presety (CMakePresets.json)
# wymagają nowszego CMake na hoście, ale sam projekt zostaje zgodny z 3.16.
cmake_minimum_required(VERSION 3.16)

project(fcw
  VERSION 0.1.0
  DESCRIPTION "Forward Collision Warning on AUTOSAR Adaptive (CAPI 1.0)"
  LANGUAGES CXX)

list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")

include(FcwOptions)
include(FcwCompilerSettings)
# Sanitizery globalnie i przed GoogleTest: cały proces testowy musi być
# zinstrumentowany tak samo.
include(FcwSanitizers)

if(FCW_WITH_CAPI)
  include(FcwCapi)
endif()

if(FCW_BUILD_TESTS)
  enable_testing()
  include(FcwGoogleTest)
endif()

fcw_add_subdirectory_if_present(libs/fcw_core)

if(FCW_WITH_CAPI)
  fcw_add_subdirectory_if_present(apps/radar_provider)
  fcw_add_subdirectory_if_present(apps/fcw_consumer)
endif()

if(FCW_BUILD_TESTS)
  # tests/CMakeLists.txt (Tester) sam decyduje, co dodać w danym trybie,
  # na podstawie FCW_WITH_CAPI.
  fcw_add_subdirectory_if_present(tests)
endif()

include(FcwQuality)

fcw_print_summary()
