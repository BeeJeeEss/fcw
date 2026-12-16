# Copyright 2026 Borys Strzeboński, Konrad Sawina
# FCW – Forward Collision Warning na AUTOSAR Adaptive (CAPI 1.0, R20-11).
# Główny plik budowania. Właściciel: Build & Quality.
#
# Tryby:
#   FCW_WITH_CAPI=OFF (domyślnie): fcw_core + testy jednostkowe, szybka pętla
#                                  na hoście, bez SDK CAPI.
#   FCW_WITH_CAPI=ON:              dodatkowo fcw_error_domain i aplikacje
#                                  radar_provider, fcw_consumer z SDK CAPI;
#                                  tylko w kontenerze CAPI z toolchainem SDK
#                                  (cmake/FcwCapi.cmake, reports/build.md).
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
  # fcw_capi_add_executable() u Integratora CAPI (D-028): ten sam plik
  # dołącza wdrożenie config/fcw, więc apps/<exe>/CMakeLists.txt działa
  # w obu projektach bez zmian. Musi być przed aplikacjami.
  include("${PROJECT_SOURCE_DIR}/config/fcw/cmake/FcwCapiApp.cmake")
endif()

if(FCW_BUILD_TESTS)
  enable_testing()
  include(FcwGoogleTest)
  include(FcwTestLocale)
endif()

# Biblioteki bez ara:: (host i CAPI). scenario_reader używa expected.h
# z fcw_core, więc fcw_core idzie pierwsza.
fcw_add_subdirectory_if_present(libs/fcw_core)
fcw_add_subdirectory_if_present(libs/scenario_reader)

if(FCW_WITH_CAPI)
  # FcwErrorDomain zależy od ara::core – tylko z CAPI (D-021).
  fcw_add_subdirectory_if_present(libs/fcw_error_domain)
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
