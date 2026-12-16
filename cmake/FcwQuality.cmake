# Copyright 2026 Borys Strzeboński, Konrad Sawina
# Cele jakości FCW. Właściciel: Build & Quality.
#
#   format-check  clang-format --dry-run --Werror (nic nie zmienia)
#   format        clang-format -i (poprawia formatowanie na miejscu)
#   cpplint       cpplint z CPPLINT.cfg
#   clang-tidy    clang-tidy z .clang-tidy na compile_commands.json
#                 (host + kod z CAPI z buildu w kontenerze)
#   no-exceptions bez wyjątków w libs/ i apps/ (REQ-17): throw, try, catch,
#                 ValueOrThrow, std::stoi i rodzina, .at(), ->at()
#   lint          cpplint + no-exceptions + clang-tidy
#   analyze       GCC -fanalyzer na jednostkach z libs/ i apps/
#                 (host + kod z CAPI z buildu w kontenerze)
#   no-skipped-tests  błąd, gdy w ostatnim ctest --preset jakiś test nie
#                 działał; krok po testach w każdym workflow
#
# Zakres: FCW_QUALITY_DIRS, bez kodu generowanego (FCW_GENERATED_DIR_REGEX).
# Brak narzędzia nie psuje konfiguracji: cel uruchamia się i kończy błędem
# z instrukcją, co doinstalować.
include_guard(GLOBAL)

# Wersja 19 wymagana przez ExcludeHeaderFilterRegex w .clang-tidy.
find_program(FCW_CLANG_FORMAT_EXE NAMES clang-format-19 clang-format)
find_program(FCW_CLANG_TIDY_EXE NAMES clang-tidy-19 clang-tidy)
find_program(FCW_CPPLINT_EXE NAMES cpplint)
# Python 3 jest w kontenerze CAPI (Dockerfile) i na hoście.
find_package(Python3 REQUIRED COMPONENTS Interpreter)

set(_fcw_quality_cmd
  "${Python3_EXECUTABLE}" -I "${CMAKE_CURRENT_LIST_DIR}/fcw_quality.py"
  --source-dir "${PROJECT_SOURCE_DIR}"
  --build-dir "${PROJECT_BINARY_DIR}"
  --dirs ${FCW_QUALITY_DIRS}
  --exclude "${FCW_GENERATED_DIR_REGEX}")

function(_fcw_quality_target name comment)
  cmake_parse_arguments(ARG "" "" "ARGS" ${ARGN})
  add_custom_target(${name}
    COMMAND ${_fcw_quality_cmd} ${ARG_ARGS}
    WORKING_DIRECTORY "${PROJECT_SOURCE_DIR}"
    COMMENT "${comment}"
    USES_TERMINAL
    VERBATIM)
endfunction()

_fcw_quality_target(format-check "clang-format: sprawdzenie formatowania"
  ARGS format-check --tool "${FCW_CLANG_FORMAT_EXE}")
_fcw_quality_target(format "clang-format: formatowanie na miejscu"
  ARGS format --tool "${FCW_CLANG_FORMAT_EXE}")
_fcw_quality_target(cpplint "cpplint"
  ARGS cpplint --tool "${FCW_CPPLINT_EXE}")
# REQ-17. Testy są poza zakresem (wymaganie dotyczy apps/ i libs/).
_fcw_quality_target(no-exceptions "REQ-17: bez wyjątków w libs/ i apps/"
  ARGS no-exceptions --exception-dirs libs apps)
# Kod z ara:: (FCW_CAPI_DIRS) budujemy w kontenerze, a analizujemy na hoście:
# skrypt bierze compile_commands.json z buildu w kontenerze (reports/build.md,
# „Tryb z CAPI”) i przepisuje ścieżki. Plik .cc w FCW_CAPI_DIRS bez takiej
# bazy = błąd. W buildzie z CAPI (kontener) jednostki aplikacji są już we
# własnym compile_commands.json, więc tam bramka CAPI jest wyłączona.
set(_fcw_capi_args)
set(_fcw_capi_tidy_args)
if(NOT FCW_WITH_CAPI)
  set(_fcw_capi_args
    --capi-dirs ${FCW_CAPI_DIRS}
    --capi-repo-prefix "${FCW_CAPI_REPO_PREFIX}"
    --capi-sysroot-map "${FCW_CAPI_SDK_SYSROOT}=${FCW_CAPI_HOST_SYSROOT}"
    --host-cxx "${CMAKE_CXX_COMPILER}")
  set(_fcw_capi_tidy_args --capi-tidy-dirs ${FCW_CAPI_TIDY_DIRS})
endif()
_fcw_quality_target(clang-tidy "clang-tidy"
  ARGS clang-tidy --tool "${FCW_CLANG_TIDY_EXE}" ${_fcw_capi_args}
    ${_fcw_capi_tidy_args})
# analyze analizuje tylko kod produkcyjny (libs, apps), bez testów.
_fcw_quality_target(analyze "GCC -fanalyzer"
  ARGS analyze --analyze-dirs libs apps ${_fcw_capi_args})

# CTest z pominiętym testem kończy się kodem 0 i „100% tests passed”. Ten cel
# czyta wynik zapisany przez preset testów i robi z pominięcia błąd.
if(FCW_BUILD_TESTS)
  _fcw_quality_target(no-skipped-tests "Testy: czy wszystkie działały"
    ARGS no-skipped-tests --junit "${PROJECT_BINARY_DIR}/fcw_ctest.xml")
endif()

add_custom_target(lint COMMENT "lint = cpplint + no-exceptions + clang-tidy")
add_dependencies(lint cpplint no-exceptions clang-tidy)
