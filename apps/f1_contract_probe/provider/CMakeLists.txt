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

# Przerobione na potrzeby FCW z samples/helloworld-cm/server/CMakeLists.txt
# (CAPI 1.0 R20-11). Zmiany FCW (2026, Borys Strzeboński, Konrad Sawina):
# cmake_minimum_required 3.16, lista ARXML z F1_PROBE_ARXMLS, dodane
# include(../cmake/f1_contract_probe.cmake), bez testow GTest i komentarzy.
# FCW F1-07: f1_contract_provider.
cmake_minimum_required(VERSION 3.16)
project(None)

include(files/aragen-helper.cmake)
include(${CMAKE_CURRENT_SOURCE_DIR}/../cmake/f1_contract_probe.cmake)

set(ARA_GEN_ARXMLS
    ${ARA_GEN_ARXMLS}
    ${ARA_ARXMLS_DIR}/common
    ${F1_PROBE_ARXMLS}
    ${ARA_ARXMLS_DIR}/development_machines/system
    ${ARA_ARXMLS_DIR}/development_machines/machine1/common)

aragen_helper_add_build_helper_library()

add_subdirectory(src)
