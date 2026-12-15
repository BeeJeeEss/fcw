# Copyright 2026 Borys Strzeboński, Konrad Sawina
# Cele jakości FCW. Właściciel: Build & Quality.
#
#   format-check  clang-format --dry-run --Werror (nic nie zmienia)
#   format        clang-format -i (poprawia formatowanie na miejscu)
#   cpplint       cpplint z CPPLINT.cfg
#   clang-tidy    clang-tidy z .clang-tidy na compile_commands.json
#   lint          cpplint + clang-tidy
#   analyze       GCC -fanalyzer na jednostkach z libs/ i apps/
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
_fcw_quality_target(clang-tidy "clang-tidy"
  ARGS clang-tidy --tool "${FCW_CLANG_TIDY_EXE}")
# analyze analizuje tylko kod produkcyjny (libs, apps), bez testów.
_fcw_quality_target(analyze "GCC -fanalyzer"
  ARGS analyze --analyze-dirs libs apps)

add_custom_target(lint COMMENT "lint = cpplint + clang-tidy")
add_dependencies(lint cpplint clang-tidy)
