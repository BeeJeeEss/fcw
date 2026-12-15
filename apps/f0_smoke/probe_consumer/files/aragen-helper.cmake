# Copyright 2026 Borys Strzeboński, Konrad Sawina
# FCW F0-06: f0_probe_consumer. Kopia consumer/files/aragen-helper.cmake (wzorzec samples/helloworld-cm/client/files/aragen-helper.cmake)
# z innym ARA_GEN_EXECUTABLE_FQN (musi wskazywac EXECUTABLE z model/app).
macro(aragen_helper_add_project)
  if(NOT DEFINED ARA_GEN_EXECUTABLE_FQN)
    set(ARA_GEN_EXECUTABLE_FQN /F0ProbeConsumerApp/exe/f0_probe_consumer)
  endif()
  get_filename_component(ARA_GEN_EXECUTABLE ${ARA_GEN_EXECUTABLE_FQN} NAME)

  if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE "Debug")
  endif()

  if(NOT DEFINED ARA_GEN_EXECUTABLE_VERSION)
    set(ARA_GEN_EXECUTABLE_VERSION 1.1.0)
  endif()

  project(${ARA_GEN_EXECUTABLE} VERSION ${ARA_GEN_EXECUTABLE_VERSION} LANGUAGES CXX)

  find_package(isoft-cmake-common REQUIRED)
  find_package(ara-arxmls REQUIRED)

  set(ARA_GEN_ARXMLS ${ARA_GEN_ARXMLS})
  set(ARA_GEN_ARA_LIBS ara::core ara::exec::execution_client)
  set(ARA_GEN_ARA_LIBS_LOOP_REFERENCE ara_com ara_com_nsomeip)
  set(USE_NSOMEIP2 ON)
  set(HAS_SOMEIP_BINDING ON)

  find_package(ara-gen REQUIRED)
  find_package(ara-core REQUIRED)
  find_package(ara-exec-execution-client REQUIRED)
  find_package(ara-com REQUIRED)
  find_package(ara-com-nsomeip REQUIRED)
endmacro()

aragen_helper_add_project()
