# Copyright 2026 Borys Strzeboński, Konrad Sawina
# Ostrzezenia dla naszych celow F0 (AGENTS.md: -Wall -Wextra -Wpedantic -Werror).
# Kod ara-gen i naglowki CAPI dolaczamy jako SYSTEM, zeby ich ostrzezenia
# nie lamaly -Werror. Wylaczenie -Werror: zmienna srodowiskowa
# F0_SMOKE_WERROR=OFF przy build.sh (f0_build.sh --no-werror).
if(DEFINED ENV{F0_SMOKE_WERROR})
  set(F0_SMOKE_WERROR "$ENV{F0_SMOKE_WERROR}" CACHE BOOL "Werror for F0 targets" FORCE)
endif()
option(F0_SMOKE_WERROR "Werror for F0 targets" ON)

function(f0_smoke_apply_warnings target gen_dir)
  set_target_properties(${target} PROPERTIES
    CXX_STANDARD 14
    CXX_STANDARD_REQUIRED ON
    CXX_EXTENSIONS OFF)
  # Te same katalogi helper-library dodaje jako zwykle -I
  # (isoft/ara-gen/cmake/ara-gen-helper-base.cmake:69-74). Po dodaniu ich tu
  # jako SYSTEM exe dostaje je tylko przez -isystem, bez -I (potwierdzone
  # w F0-07: CXX_INCLUDES w B1_f0_{provider,consumer}_flags.make).
  target_include_directories(${target} SYSTEM PRIVATE
    ${gen_dir}/includes
    ${gen_dir}/net-bindings)
  target_compile_options(${target} PRIVATE -Wall -Wextra -Wpedantic)
  if(F0_SMOKE_WERROR)
    target_compile_options(${target} PRIVATE -Werror)
  endif()
endfunction()
