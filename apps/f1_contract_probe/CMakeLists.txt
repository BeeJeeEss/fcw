# Copyright 2026 Borys Strzeboński, Konrad Sawina
# FCW F1-07: proba kontraktu z model/ na Machine1 (para provider + consumer).
# To nie sa aplikacje FCW. Osobny projekt SDK (D-006), jak apps/f0_smoke.
# Budowanie i uruchomienie: scripts/f1_contract_run.sh.
cmake_minimum_required(VERSION 3.16)
project(f1_contract_probe)

include(GNUInstallDirs)

add_subdirectory(provider)
add_subdirectory(consumer)

# config.sh wymaga istnienia katalogu share/samples (ara-config.sh:103-107).
# Kontraktu tu nie kopiujemy: config.sh dostaje katalog .stage/.
install(DIRECTORY model/
        DESTINATION ${CMAKE_INSTALL_DATAROOTDIR}/samples/f1_contract_probe/model
        COMPONENT dev)
