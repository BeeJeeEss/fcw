# Copyright 2026 Borys Strzeboński, Konrad Sawina

add_library(scenario_reader STATIC src/scenario_reader.cc)
add_library(fcw::scenario_reader ALIAS scenario_reader)

target_include_directories(scenario_reader PUBLIC
  $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>)
target_compile_features(scenario_reader PUBLIC cxx_std_14)
target_link_libraries(scenario_reader PUBLIC fcw::core)
fcw_target_defaults(scenario_reader NO_EXCEPTIONS)
