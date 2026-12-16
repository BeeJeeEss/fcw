# Copyright 2026 Borys Strzeboński, Konrad Sawina
fcw_capi_add_executable(radar_provider
  SOURCES
    main.cc
    provider_app.cc
    object_list_host.cc
    frame_conversion.cc
    error_conversion.cc
  LINK_LIBRARIES
    fcw::scenario_reader
    fcw::error_domain)
