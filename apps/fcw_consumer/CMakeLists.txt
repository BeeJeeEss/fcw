# Copyright 2026 Borys Strzeboński, Konrad Sawina
fcw_capi_add_executable(fcw_consumer
  SOURCES
    main.cc
    consumer_app.cc
    object_list_receiver.cc
    warning_publisher.cc
    type_conversion.cc
    rate_limited_log.cc
  LINK_LIBRARIES
    fcw::core
    fcw::error_domain)
