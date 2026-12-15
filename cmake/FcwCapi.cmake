# Tryb z CAPI (FCW_WITH_CAPI=ON). Właściciel: Build & Quality + Integrator CAPI.
#
# TODO(Build & Quality): włączyć po bramce F0 (CAPI zbudowane, SDK
# zainstalowane) i po skillu .claude/skills/capi-integration/SKILL.md.
#
# Ustalenia z ~/merit/capi (tylko czytanie, F0-04):
#  - toolchain: build/toolchain/toolchain.cmake, kompilator g++ (GCC 9.4.0),
#    CMake w kontenerze 3.16.3, C++14 (BUILD_WITH_CXX17=OFF),
#  - pakiety ara: CMAKE_PREFIX_PATH = ${SYSROOT}/ara/framework/<wersja>,
#  - UWAGA: toolchain.cmake dopisuje "-I${SYSROOT}/usr/include" do
#    CMAKE_CXX_FLAGS (zwykłe -I, nie -isystem). Ostrzeżenia z tych nagłówków
#    złamałyby -Werror; trzeba je przestawić na SYSTEM,
#  - cele IMPORTED z find_package() CMake domyślnie traktuje jako SYSTEM,
#  - nagłówki ara::core zawierają "throw": aplikacje bez NO_EXCEPTIONS.
#
# Plan:
#  1. Konfiguracja z -DCMAKE_TOOLCHAIN_FILE=<SDK>/toolchain.cmake w kontenerze.
#  2. find_package() komponentów ara (nazwy celów według SKILL.md, nie zgadujemy).
#  3. Zamiana -I${SYSROOT}/usr/include w CMAKE_CXX_FLAGS na -isystem.
#  4. Kod z ara-gen (${PROJECT_BINARY_DIR}/gen/<exe>): include'y biblioteki
#     <exe>-build-helper-library są zwykłym -I (SKILL.md, sekcja c) –
#     przestawić je na SYSTEM (INTERFACE_SYSTEM_INCLUDE_DIRECTORIES, jak dla
#     GoogleTest), żeby -Werror i clang-tidy nie łapały kodu generowanego.
#  5. Presety "capi-*" albo instrukcja bez presetów (CMake 3.16 nie obsługuje
#     CMakePresets.json).
include_guard(GLOBAL)

message(FATAL_ERROR
  "FCW_WITH_CAPI=ON nie jest jeszcze zaimplementowany (TODO, po bramce F0). "
  "Użyj trybu bez CAPI: cmake --workflow --preset debug")
