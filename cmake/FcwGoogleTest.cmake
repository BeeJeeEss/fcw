# Copyright 2026 Borys Strzeboński, Konrad Sawina
# GoogleTest dla testów jednostkowych. Właściciel: Build & Quality.
#
# Sposób pozyskania (FCW_GTEST_PROVIDER):
#   FETCH (domyślnie) – FetchContent, przypięta wersja v1.14.0 + SHA256.
#   PACKAGE           – find_package(GTest CONFIG) z systemu/kontenera.
#
# Uzasadnienie FETCH jako domyślnego:
#  - ani host (Ubuntu 24.04), ani kontener CAPI (Dockerfile) nie mają
#    libgtest-dev, a SDK CAPI nie dostarcza GoogleTest,
#  - przypięta wersja i suma SHA256 = ta sama wersja na każdej maszynie,
#    bez instalowania pakietów systemowych,
#  - v1.14.0 wymaga tylko cxx_std_14 i CMake >= 3.13 (sprawdzone w jej
#    CMakeLists), więc pasuje do toolchainu CAPI (GCC 9.4, CMake 3.16, C++14).
#    Nowsze linie GoogleTest (v1.17+) wymagają C++17.
# Offline: -DFETCHCONTENT_SOURCE_DIR_GOOGLETEST=<rozpakowane źródła> albo
# -DFCW_GTEST_PROVIDER=PACKAGE.
include_guard(GLOBAL)

set(FCW_GTEST_PROVIDER "FETCH" CACHE STRING
  "Źródło GoogleTest: FETCH (FetchContent) lub PACKAGE (find_package)")
set_property(CACHE FCW_GTEST_PROVIDER PROPERTY STRINGS FETCH PACKAGE)

if(FCW_GTEST_PROVIDER STREQUAL "PACKAGE")
  find_package(GTest CONFIG REQUIRED)
  message(STATUS "FCW: GoogleTest z pakietu (${GTest_DIR})")
elseif(FCW_GTEST_PROVIDER STREQUAL "FETCH")
  include(FetchContent)
  if(POLICY CMP0135)
    # Znaczniki czasu plików = czas rozpakowania (poprawne przebudowy).
    cmake_policy(SET CMP0135 NEW)
  endif()
  FetchContent_Declare(googletest
    URL https://github.com/google/googletest/archive/refs/tags/v1.14.0.tar.gz
    URL_HASH
      SHA256=8ad598c73ad796e0d8280b082cebd82a630d73e73cd3c70057938a6501bba5d7)
  set(INSTALL_GTEST OFF CACHE BOOL "" FORCE)
  set(BUILD_GMOCK ON CACHE BOOL "" FORCE)
  FetchContent_MakeAvailable(googletest)

  # Nagłówki GoogleTest jako SYSTEM: ich ostrzeżenia nie mogą psuć -Werror
  # w naszych testach (CMake 3.16 nie ma FetchContent_Declare(... SYSTEM)).
  foreach(_fcw_gt gtest gtest_main gmock gmock_main)
    if(TARGET ${_fcw_gt})
      get_target_property(_fcw_inc ${_fcw_gt} INTERFACE_INCLUDE_DIRECTORIES)
      set_target_properties(${_fcw_gt} PROPERTIES
        INTERFACE_SYSTEM_INCLUDE_DIRECTORIES "${_fcw_inc}")
    endif()
  endforeach()
  unset(_fcw_gt)
  unset(_fcw_inc)
  message(STATUS "FCW: GoogleTest v1.14.0 przez FetchContent")
else()
  message(FATAL_ERROR
    "FCW_GTEST_PROVIDER='${FCW_GTEST_PROVIDER}' (dozwolone: FETCH, PACKAGE)")
endif()

include(GoogleTest)

# Pomocnik dla Testera (opcjonalny):
#
#   fcw_add_unit_test(<nazwa>
#     SOURCES <plik.cc>...
#     [LIBS <cel>...])
#
# Tworzy plik wykonywalny z GTest::gtest_main i GTest::gmock, nadaje mu
# ustawienia FCW (ostrzeżenia, -Werror) i rejestruje testy w ctest.
function(fcw_add_unit_test name)
  cmake_parse_arguments(ARG "" "" "SOURCES;LIBS" ${ARGN})
  if(NOT ARG_SOURCES)
    message(FATAL_ERROR "fcw_add_unit_test(${name}): brak SOURCES")
  endif()
  add_executable(${name} ${ARG_SOURCES})
  target_link_libraries(${name} PRIVATE ${ARG_LIBS} GTest::gtest_main
    GTest::gmock)
  fcw_target_defaults(${name})
  if(CMAKE_VERSION VERSION_GREATER_EQUAL 3.18)
    # PRE_TEST: lista testów zbierana przy ctest, nie przy budowaniu
    # (ważne dla sanitizerów i budowania bez uruchamiania).
    gtest_discover_tests(${name} DISCOVERY_MODE PRE_TEST)
  else()
    gtest_discover_tests(${name})
  endif()
endfunction()
