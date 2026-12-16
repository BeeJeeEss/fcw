# Copyright 2026 Borys Strzeboński, Konrad Sawina

# Samodzielny build sondy z SDK, bez budowania i wdrażania pary FCW.
cmake_minimum_required(VERSION 3.16)
project(fcw_test_receiver LANGUAGES CXX)

include("${CMAKE_CURRENT_LIST_DIR}/../../config/fcw/cmake/FcwCapiApp.cmake")
list(APPEND FCW_CAPI_EXECUTABLES fcw_test_receiver)
list(APPEND FCW_CAPI_ARXML_DIRS "${CMAKE_CURRENT_LIST_DIR}/model")
set(FCW_CAPI_FQN_fcw_test_receiver "/FcwTestReceiverApp/exe/fcw_test_receiver")
fcw_capi_add_executable(fcw_test_receiver SOURCES receiver.cc)
