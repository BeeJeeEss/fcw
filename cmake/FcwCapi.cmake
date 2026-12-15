# Copyright 2026 Borys Strzeboński, Konrad Sawina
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
# Ustalenia z Integratorem CAPI (z kodu SDK; ścieżkę gen/ i -isystem
# potwierdził flags.make po buildzie F0, F0-07):
#  - ${SDK_INST_DIR}/ara-sysroot/build.sh -i <dir> przekazuje tylko wbudowane
#    CMAKE_ARGS (toolchain) i -DCMAKE_INSTALL_PREFIX – nie da się nim podać
#    -DFCW_WITH_CAPI=ON. Tryb CAPI FCW: bezpośrednio cmake z toolchainem SDK
#    albo automatyczne wykrycie toolchainu SDK (do ustalenia w F2),
#  - "make install" jest wymagany: aragen_helper_register_target instaluje exe
#    do ~/.isoft/tmp/ara_binout, skąd czyta config.sh,
#  - ara-gen: ${PROJECT_BINARY_DIR}/gen/<exe>/{includes,net-bindings}, cel
#    ${ARA_GEN_EXECUTABLE}-build-helper-library
#    (isoft/ara-gen/cmake/ara-gen-helper-base.cmake:69-74, 162-164),
#  - apps/f0_smoke (F0) to osobny projekt Integratora, poza tym CMake.
#  - F0-07: gen/<exe>/{includes,net-bindings} dodane przez nas jako
#    target_include_directories(SYSTEM PRIVATE ...) wychodzą w flags.make
#    wyłącznie jako -isystem (CMake usuwa duplikat -I z helper library);
#    build z -Werror: 0 ostrzeżeń. -I${SYSROOT}/usr/include zostaje zwykłym
#    -I (z toolchain.cmake) – punkt 3 planu nadal aktualny.
#
# Plan:
#  1. Konfiguracja z -DCMAKE_TOOLCHAIN_FILE=<SDK>/toolchain.cmake w kontenerze
#     (bez build.sh, patrz wyżej), potem build, install i ctest.
#  2. find_package() komponentów ara (nazwy celów według SKILL.md, nie zgadujemy).
#  3. Zamiana -I${SYSROOT}/usr/include w CMAKE_CXX_FLAGS na -isystem.
#  4. Kod z ara-gen: include'y <exe>-build-helper-library są zwykłym -I
#     (SKILL.md, sekcja c) – przestawić je na SYSTEM
#     (INTERFACE_SYSTEM_INCLUDE_DIRECTORIES, jak dla GoogleTest, albo
#     target_include_directories(SYSTEM PRIVATE ...) na naszym exe, jak
#     apps/f0_smoke/cmake/f0_smoke_warnings.cmake), żeby -Werror i clang-tidy
#     nie łapały kodu generowanego.
#  5. Instrukcja bez presetów (CMake 3.16 nie obsługuje CMakePresets.json).
#     Narzędzia jakości w kontenerze tylko, jeśli Orkiestrator zdecyduje
#     (opcjonalna flaga capi_up.sh); domyślnie lint/analyze na hoście (D-010).
include_guard(GLOBAL)

message(FATAL_ERROR
  "FCW_WITH_CAPI=ON nie jest jeszcze zaimplementowany (TODO, po bramce F0). "
  "Użyj trybu bez CAPI: cmake --workflow --preset debug")
