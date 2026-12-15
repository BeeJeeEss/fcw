# Copyright 2026 Borys Strzeboński, Konrad Sawina
# FCW F0 smoke: f0_provider -> f0_consumer (event counter, uint32) na Machine1.
# Osobny projekt SDK (D-006), budowany przez build.sh -i jak samples/helloworld-cm.
# Wzorzec: samples/helloworld-cm/CMakeLists.txt:25-34
cmake_minimum_required(VERSION 3.16)
project(f0_smoke)

include(GNUInstallDirs)

add_subdirectory(provider)
add_subdirectory(consumer)

# Kopia modelu do <sysroot>/ara/framework/<ver>/share/samples/f0_smoke/model.
# Daje tez katalog share/samples, ktorego wymaga config.sh (ara-config.sh:103-107).
install(DIRECTORY model/
        DESTINATION ${CMAKE_INSTALL_DATAROOTDIR}/samples/f0_smoke/model
        COMPONENT dev)
