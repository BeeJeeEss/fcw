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

# Przerobione na potrzeby FCW z samples/helloworld-cm/client/src/CMakeLists.txt
# (CAPI 1.0 R20-11). Zmiany FCW (2026, Borys Strzeboński, Konrad Sawina):
# powstal z apps/f0_smoke/provider/src/CMakeLists.txt; dodatkowe zrodla, katalog
# include i f0_smoke_apply_warnings, bez komentarzy ara-gen.
# Wzorzec: samples/helloworld-cm/client/src/CMakeLists.txt
# latency_provider.cc: pomiar opoznienia F1-01.
set(EXE_src main.cc latency_provider.cc)
set(EXE_target ${ARA_GEN_EXECUTABLE})

add_executable(${EXE_target} ${EXE_src})
set_target_properties(${EXE_target} PROPERTIES OUTPUT_NAME ${ARA_GEN_EXECUTABLE})
target_link_libraries(${EXE_target} ${ARA_GEN_BUILD_HELPER_LIBRARY})
add_dependencies(${EXE_target} ${ARA_GEN_BUILD_HELPER_LIBRARY})
# Korzen include: apps/f0_smoke (probe_common/, <probe>/src/).
target_include_directories(${EXE_target} PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../..)

# Katalog wyjscia ara-gen: ara-gen-helper-base.cmake:164 (gen/<exe>).
f0_smoke_apply_warnings(${EXE_target} ${PROJECT_BINARY_DIR}/gen/${ARA_GEN_EXECUTABLE})

# Instalacja exe do ~/.isoft/tmp/ara_binout/<FQN>/<SDK_NAME>/ (config.sh bierze je stamtad).
aragen_helper_register_target(TARGET ${EXE_target} TYPE EXE)
