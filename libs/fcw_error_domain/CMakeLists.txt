# Copyright 2026 Borys Strzeboński, Konrad Sawina

add_library(fcw_error_domain STATIC src/fcw_error_domain.cc)
add_library(fcw::error_domain ALIAS fcw_error_domain)

target_include_directories(fcw_error_domain PUBLIC
  $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>)
target_link_libraries(fcw_error_domain PUBLIC ara::core)
fcw_capi_target_defaults(fcw_error_domain NO_GEN)
