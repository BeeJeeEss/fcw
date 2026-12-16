# Copyright 2026 Borys Strzeboński, Konrad Sawina
# FCW F2-01: dane wdrozenia radar_provider i fcw_consumer (D-024).
# Wlasciciel: Integrator CAPI. Tylko dane, bez funkcji: korzysta z nich
# fcw_capi_add_executable() (tymczasowo config/fcw/cmake/FcwCapiApp.cmake,
# docelowo cmake/FcwCapi.cmake, Build & Quality).
include_guard(GLOBAL)

get_filename_component(FCW_REPO_DIR "${CMAKE_CURRENT_LIST_DIR}/../../.."
  ABSOLUTE)

# ARXML dla ara-gen prosto z repo, bez kopii kontraktu (F1-07):
# kontrakt, wdrozenie SOME/IP, instancje na Machine1, projekt aplikacji FCW.
set(FCW_CAPI_ARXML_DIRS
  "${FCW_REPO_DIR}/model"
  "${FCW_REPO_DIR}/config/someip"
  "${FCW_REPO_DIR}/config/machine1"
  "${FCW_REPO_DIR}/config/fcw/model")

# Nazwa celu CMake = SHORT-NAME exe w config/fcw/model/app/*_design.arxml.
# Pelna sciezka exe (ARA_GEN_EXECUTABLE_FQN) wskazuje katalog
# ~/.isoft/tmp/ara_binout/<FQN>/, skad config.sh bierze plik wykonywalny.
set(FCW_CAPI_EXECUTABLES radar_provider fcw_consumer)
set(FCW_CAPI_FQN_radar_provider "/FcwRadarProviderApp/exe/radar_provider")
set(FCW_CAPI_FQN_fcw_consumer "/FcwConsumerApp/exe/fcw_consumer")
