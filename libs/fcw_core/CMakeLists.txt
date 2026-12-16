# Copyright 2026 Borys Strzeboński, Konrad Sawina

add_library(fcw_core STATIC)
add_library(fcw::core ALIAS fcw_core)

target_sources(fcw_core PRIVATE
  src/object_validator.cc
  src/ttc.cc
  src/warning_logic.cc)
target_include_directories(fcw_core PUBLIC
  $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>)
target_compile_features(fcw_core PUBLIC cxx_std_14)
fcw_target_defaults(fcw_core NO_EXCEPTIONS)
