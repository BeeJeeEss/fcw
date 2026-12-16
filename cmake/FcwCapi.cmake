# Copyright 2026 Borys Strzeboński, Konrad Sawina
# Cele budowane z SDK CAPI (aplikacje FCW, fcw_error_domain).
# Właściciel: Build & Quality. Działa z CMake 3.16 (kontener CAPI).
#
# Kiedy dołączać:
#  - główny CMakeLists.txt z -DFCW_WITH_CAPI=ON (robi to sam),
#  - albo dowolny projekt SDK w kontenerze, np. budowany przez build.sh:
#      include(<repo FCW>/cmake/FcwCapi.cmake)
#    po project() (toolchain SDK ładuje się w project()).
#
# Co daje:
#   fcw_capi_target_defaults(<cel> [NO_GEN] [GEN_EXE <exe>] [GEN_DIR <dir>])
#     - ostrzeżenia FCW + -Werror (fcw_target_defaults, bez -fno-exceptions:
#       nagłówki CAPI i kod ara-gen używają wyjątków wewnętrznie),
#     - C++ w standardzie FCW_CXX_STANDARD (14), bez rozszerzeń GNU,
#     - nagłówki sysrootu SDK (${SYSROOT}/usr/include) jako -isystem,
#     - kod ara-gen ${PROJECT_BINARY_DIR}/gen/<exe>/{includes,net-bindings}
#       jako SYSTEM (exe domyślnie z ARA_GEN_EXECUTABLE ustawionego przez
#       aragen_helper_add_project; NO_GEN dla bibliotek bez kodu ara-gen,
#       np. fcw_error_domain).
#   Eksport compile_commands.json (CMAKE_EXPORT_COMPILE_COMMANDS) dla bramki
#   analizy na hoście (cmake/fcw_quality.py, reports/static-analysis.md).
#
# Ustalenia z ~/merit/capi i z Integratorem CAPI (źródła):
#  - toolchain: ${SDK_INST_DIR}/toolchain/toolchain.cmake ustawia SYSROOT
#    i dopisuje "-I${SYSROOT}/usr/include" do CMAKE_CXX_FLAGS (zwykłe -I;
#    build/toolchain/toolchain.cmake:91). Ta flaga jest już przy wykrywaniu
#    kompilatora, więc CMake 3.16 uznaje katalog za niejawny
#    (CMAKE_CXX_IMPLICIT_INCLUDE_DIRECTORIES) i po cichu pomija go
#    w target_include_directories(SYSTEM): w flags.make zostaje samo -I
#    (ustalenie Integratora CAPI, F2-01). Dlatego dajemy "-isystem <katalog>"
#    jako opcję kompilacji celu, której CMake nie filtruje. Gdy ten sam
#    katalog jest podany jako -I i -isystem, GCC pomija -I i traktuje go
#    jak systemowy (dokumentacja GCC, opcja -I; sprawdzone: GCC 13 i
#    clang-tidy 19 na hoście, GCC 9.4 w kontenerze – reports/build.md).
#    CMAKE_CXX_FLAGS ani listy niejawnych katalogów SDK nie zmieniamy,
#  - kod ara-gen: helper library podaje gen/<exe>/... jako zwykłe -I
#    (isoft/ara-gen/cmake/ara-gen-helper-base.cmake:69-74, 162-164).
#    SYSTEM PRIVATE na naszym celu daje w flags.make wyłącznie -isystem
#    (F0-07, apps/f0_smoke/cmake/f0_smoke_warnings.cmake),
#  - cele IMPORTED z find_package() (ara::core itd.) są SYSTEM domyślnie,
#  - isoft-ara-fsh dodaje do celów zależnych INTERFACE_COMPILE_OPTIONS
#    "-Wno-old-style-cast;-Wno-sizeof-pointer-memaccess"
#    (lib/cmake/isoft-ara-fsh/isoft-ara-fsh-targets.cmake:57). Opcje z
#    zależności idą po naszych, więc -Wold-style-cast z FCW_WARNING_FLAGS
#    w aplikacjach nie działa. Rzutowania w stylu C łapie w apps/ clang-tidy
#    (google-readability-casting); opis w reports/static-analysis.md,
#  - build.sh SDK nie przyjmuje dodatkowych argumentów CMake (sdk-build.sh
#    .template:119-132), więc ustawienia muszą być w plikach CMake, nie w
#    linii polecenia. CMake 3.16 nie zna zmiennej środowiskowej
#    CMAKE_EXPORT_COMPILE_COMMANDS (jest od 3.17) ani właściwości celu
#    EXPORT_COMPILE_COMMANDS (od 3.20) – stąd zmienna w cache.
include_guard(GLOBAL)

include("${CMAKE_CURRENT_LIST_DIR}/FcwOptions.cmake")
include("${CMAKE_CURRENT_LIST_DIR}/FcwCompilerSettings.cmake")

# Toolchain SDK musi być załadowany: tylko on ustawia SYSROOT.
if(NOT DEFINED SYSROOT OR NOT IS_DIRECTORY "${SYSROOT}/ara/framework")
  message(FATAL_ERROR
    "FcwCapi: brak toolchainu SDK CAPI (zmienna SYSROOT). W kontenerze CAPI: "
    "cmake -DCMAKE_TOOLCHAIN_FILE=$SDK_INST_DIR/toolchain/toolchain.cmake "
    "-DFCW_WITH_CAPI=ON ... (reports/build.md, sekcja „Tryb z CAPI”). "
    "Na hoście użyj trybu bez CAPI: cmake --workflow --preset debug")
endif()
set(FCW_CAPI_SYSROOT "${SYSROOT}" CACHE INTERNAL "Sysroot SDK CAPI")

# compile_commands.json dla bramki analizy. Cache: widoczne w każdym
# katalogu projektu, także gdy FcwCapi dołącza podkatalog aplikacji.
set(CMAKE_EXPORT_COMPILE_COMMANDS ON CACHE BOOL
  "compile_commands.json dla analizy na hoście (FcwCapi)" FORCE)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

function(fcw_capi_target_defaults target)
  cmake_parse_arguments(ARG "NO_GEN" "GEN_EXE;GEN_DIR" "" ${ARGN})
  if(ARG_UNPARSED_ARGUMENTS)
    message(FATAL_ERROR "fcw_capi_target_defaults(${target}): nieznane "
      "argumenty: ${ARG_UNPARSED_ARGUMENTS}")
  endif()
  if(NOT TARGET ${target})
    message(FATAL_ERROR "fcw_capi_target_defaults: brak celu ${target}")
  endif()

  # Ostrzeżenia FCW + -Werror (FCW_WERROR); bez NO_EXCEPTIONS.
  fcw_target_defaults(${target})
  set_target_properties(${target} PROPERTIES
    CXX_STANDARD ${FCW_CXX_STANDARD}
    CXX_STANDARD_REQUIRED ON
    CXX_EXTENSIONS OFF)

  # Nie target_include_directories(SYSTEM): CMake 3.16 pomija katalog
  # niejawny (komentarz na górze pliku).
  target_compile_options(${target} PRIVATE
    "SHELL:-isystem ${FCW_CAPI_SYSROOT}/usr/include")

  if(ARG_NO_GEN)
    if(ARG_GEN_EXE OR ARG_GEN_DIR)
      message(FATAL_ERROR "fcw_capi_target_defaults(${target}): NO_GEN "
        "wyklucza GEN_EXE i GEN_DIR")
    endif()
    return()
  endif()
  if(ARG_GEN_DIR)
    set(gen_dir "${ARG_GEN_DIR}")
  else()
    if(ARG_GEN_EXE)
      set(gen_exe "${ARG_GEN_EXE}")
    elseif(DEFINED ARA_GEN_EXECUTABLE)
      set(gen_exe "${ARA_GEN_EXECUTABLE}")
    else()
      message(FATAL_ERROR "fcw_capi_target_defaults(${target}): nie wiem, "
        "który kod ara-gen dołączyć. Wywołaj po aragen_helper_add_project() "
        "(ustawia ARA_GEN_EXECUTABLE), podaj GEN_EXE <exe> albo NO_GEN.")
    endif()
    # Ta sama ścieżka co DESTINATION w aragen_helper_add_build_helper_library
    # (ara-gen-helper-base.cmake:164).
    set(gen_dir "${PROJECT_BINARY_DIR}/gen/${gen_exe}")
  endif()
  target_include_directories(${target} SYSTEM PRIVATE
    "${gen_dir}/includes"
    "${gen_dir}/net-bindings")
endfunction()
