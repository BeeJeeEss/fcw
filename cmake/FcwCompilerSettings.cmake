# Copyright 2026 Borys Strzeboński, Konrad Sawina
# Ustawienia kompilatora FCW. Właściciel: Build & Quality.
include_guard(GLOBAL)

# Standard C++ wyznacza toolchain CAPI (AGENTS.md):
#  - isoft/apcommon-cmake-modules/src/isoft-cmake-common.cmake:
#    option(BUILD_WITH_CXX17 ... OFF) -> CMAKE_CXX_STANDARD 14,
#  - zbudowane SDK: BUILD_WITH_CXX17:BOOL=OFF w CMakeCache.txt,
#  - kompilator kontenera: GCC 9.4.0 (domyślnie C++14).
# Nagłówki ara::core obsługują C++14 i C++17 (#if __cplusplus >= 201703L).
set(FCW_CXX_STANDARD 14 CACHE STRING
  "Standard C++ (zgodny z toolchainem CAPI, BUILD_WITH_CXX17=OFF)")
set_property(CACHE FCW_CXX_STANDARD PROPERTY STRINGS 14 17)

set(CMAKE_CXX_STANDARD ${FCW_CXX_STANDARD})
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# compile_commands.json dla clang-tidy, analyze i edytorów.
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

get_property(_fcw_multi_config GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
if(NOT CMAKE_BUILD_TYPE AND NOT _fcw_multi_config)
  set(CMAKE_BUILD_TYPE Debug CACHE STRING "Typ budowania" FORCE)
endif()
unset(_fcw_multi_config)

# Ostrzeżenia dla NASZYCH celów. Wymagane: -Wall -Wextra -Wpedantic (-Werror
# przez FCW_WERROR). Reszta to zestaw z apcommon_defaults() CAPI
# (isoft-cmake-common.cmake), żeby kod przechodził tak samo w obu trybach.
set(FCW_WARNING_FLAGS
  -Wall
  -Wextra
  -Wpedantic
  -Wdeprecated
  -Wfloat-equal
  -Wshadow
  -Wuninitialized
  -Wunused
  -Wctor-dtor-privacy
  -Wnon-virtual-dtor
  -Wold-style-cast
  -Woverloaded-virtual
  -Wsign-promo)

# Nadaje celowi FCW standardowe ustawienia: ostrzeżenia, -Werror, opcjonalnie
# -fno-exceptions. Flagi są PRIVATE, więc nie przechodzą na cele zależne ani
# na kod zewnętrzny (CAPI, GoogleTest).
#
#   fcw_target_defaults(<target> [NO_EXCEPTIONS])
#
# NO_EXCEPTIONS: dla kodu bez ara:: (fcw_core). Nie używać w aplikacjach CAPI:
# nagłówki ara::core zawierają "throw" (np. ara/core/error_code.h).
function(fcw_target_defaults target)
  cmake_parse_arguments(ARG "NO_EXCEPTIONS" "" "" ${ARGN})
  get_target_property(_type ${target} TYPE)
  if(_type STREQUAL "INTERFACE_LIBRARY")
    message(FATAL_ERROR
      "fcw_target_defaults(${target}): biblioteka INTERFACE nie kompiluje "
      "źródeł, ustawienia nie mają zastosowania.")
  endif()

  set(_gnu_like "$<COMPILE_LANG_AND_ID:CXX,GNU,Clang>")
  target_compile_options(${target} PRIVATE
    "$<${_gnu_like}:${FCW_WARNING_FLAGS}>")
  if(FCW_WERROR)
    target_compile_options(${target} PRIVATE "$<${_gnu_like}:-Werror>")
  endif()
  if(ARG_NO_EXCEPTIONS)
    target_compile_options(${target} PRIVATE "$<${_gnu_like}:-fno-exceptions>")
  endif()
endfunction()

# Wyłącza ostrzeżenia dla plików wygenerowanych przez ara-gen (kodu
# generowanego nie poprawiamy, tylko regenerujemy – AGENTS.md).
#
#   fcw_mark_generated_sources(<plik>...)
function(fcw_mark_generated_sources)
  set_source_files_properties(${ARGN} PROPERTIES
    GENERATED_BY_ARA_GEN TRUE
    COMPILE_OPTIONS "-w")
endfunction()
