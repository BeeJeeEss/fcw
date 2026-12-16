#  Disclaimer
#
#  This work (specification and/or software implementation) and the material
#  contained in it, as released by AUTOSAR, is for the purpose of information
#  only. AUTOSAR and the companies that have contributed to it shall not be
#  liable for any use of the work.
#
#  The material contained in this work is protected by copyright and other
#  types of intellectual property rights. The commercial exploitation of the
#  material contained in this work requires a license to such intellectual
#  property rights.
#
#  This work may be utilized or reproduced without any modification, in any
#  form or by any means, for informational purposes only. For any other
#  purpose, no part of the work may be utilized or reproduced, in any form
#  or by any means, without permission in writing from the publisher.
#
#  The work has been developed for automotive applications only. It has
#  neither been developed, nor tested for non-automotive applications.
#
#  The word AUTOSAR and the AUTOSAR logo are registered trademarks.
#  --------------------------------------------------------------------------

# Przerobione na potrzeby FCW z samples/helloworld-cm/client/files/aragen-helper.cmake
# (CAPI 1.0 R20-11). Zmiany FCW (2026, Borys Strzeboński, Konrad Sawina):
# inny ARA_GEN_EXECUTABLE_FQN, usuniete komentarze ara-gen, wciecia 2 spacje.
# FCW F0-06: f0_probe_provider. Kopia provider/files/aragen-helper.cmake (wzorzec samples/helloworld-cm/client/files/aragen-helper.cmake)
# z innym ARA_GEN_EXECUTABLE_FQN (musi wskazywac EXECUTABLE z model/app).
macro(aragen_helper_add_project)
  if(NOT DEFINED ARA_GEN_EXECUTABLE_FQN)
    set(ARA_GEN_EXECUTABLE_FQN /F0ProbeProviderApp/exe/f0_probe_provider)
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
