# Copyright 2026 Borys Strzeboński, Konrad Sawina
# Sanitizery (preset "sanitizers"). Właściciel: Build & Quality.
#
#   -DFCW_SANITIZERS="address;undefined"
#
# Flagi są globalne (cały proces, także GoogleTest), bo ASan wymaga spójnej
# instrumentacji. To nie są ostrzeżenia, więc nie łamią zasady "-W... tylko
# dla naszych celów".
include_guard(GLOBAL)

set(FCW_SANITIZERS "" CACHE STRING
  "Lista sanitizerów: address;undefined (pusta = wyłączone)")

if(FCW_SANITIZERS)
  if(NOT CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
    message(FATAL_ERROR "FCW_SANITIZERS wymaga GCC lub Clang.")
  endif()

  set(_fcw_allowed address undefined)
  foreach(_san IN LISTS FCW_SANITIZERS)
    if(NOT _san IN_LIST _fcw_allowed)
      message(FATAL_ERROR
        "FCW_SANITIZERS: nieobsługiwany '${_san}' (dozwolone: ${_fcw_allowed})")
    endif()
  endforeach()

  string(REPLACE ";" "," _fcw_san_csv "${FCW_SANITIZERS}")
  add_compile_options(
    -fsanitize=${_fcw_san_csv}
    -fno-omit-frame-pointer
    # Każde wykrycie UBSan kończy test błędem, a nie tylko wypisuje komunikat.
    -fno-sanitize-recover=all)
  add_link_options(-fsanitize=${_fcw_san_csv})

  unset(_fcw_allowed)
  unset(_fcw_san_csv)
endif()
