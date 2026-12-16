# Copyright 2026 Borys Strzeboński, Konrad Sawina
# Locale pl_PL.UTF-8 dla testów. Właściciel: Build & Quality.
#
# Test ReadsDecimalDotWithDecimalCommaLocale potrzebuje locale z przecinkiem
# dziesiętnym. Host go nie ma, a instalacja w systemie wymaga roota. Dlatego
# localedef buduje je z definicji w /usr/share/i18n do katalogu buildu, a
# presety testów (CMakePresets.json) podają ten katalog przez LOCPATH.
#
# Budujemy przy każdej konfiguracji (ok. 1 s): format zależy od wersji glibc,
# więc stary plik mógłby po cichu przestać działać. Niepowodzenie nie psuje
# konfiguracji, ale test zostanie wtedy pominięty, a cel no-skipped-tests
# (ostatni krok testów w każdym workflow) zakończy się błędem.
include_guard(GLOBAL)

set(_fcw_locale_dir "${PROJECT_BINARY_DIR}/locale")
file(REMOVE_RECURSE "${_fcw_locale_dir}")
file(MAKE_DIRECTORY "${_fcw_locale_dir}")

find_program(FCW_LOCALEDEF_EXE NAMES localedef)
set(_fcw_locale_point "")
set(_fcw_locale_out "nie znaleziono programu localedef")
if(FCW_LOCALEDEF_EXE)
  execute_process(
    COMMAND "${FCW_LOCALEDEF_EXE}" -i pl_PL -f UTF-8 --no-archive
      "${_fcw_locale_dir}/pl_PL.UTF-8"
    OUTPUT_VARIABLE _fcw_locale_out
    ERROR_VARIABLE _fcw_locale_out)
  # Sprawdzamy skutek, nie kod wyjścia: czy glibc widzi przecinek.
  execute_process(
    COMMAND "${CMAKE_COMMAND}" -E env "LOCPATH=${_fcw_locale_dir}"
      LC_ALL=pl_PL.UTF-8 locale decimal_point
    OUTPUT_VARIABLE _fcw_locale_point
    ERROR_QUIET
    OUTPUT_STRIP_TRAILING_WHITESPACE)
endif()
if(_fcw_locale_point STREQUAL ",")
  message(STATUS "FCW: locale testów pl_PL.UTF-8 w ${_fcw_locale_dir}")
else()
  message(WARNING
    "FCW: nie udało się zbudować locale pl_PL.UTF-8 dla testów "
    "(${_fcw_locale_out}). Test z przecinkiem dziesiętnym nie zadziała, a "
    "workflow zakończy się błędem. Potrzebne: localedef, gzip i definicja "
    "/usr/share/i18n/locales/pl_PL.")
endif()

unset(_fcw_locale_dir)
unset(_fcw_locale_point)
unset(_fcw_locale_out)
