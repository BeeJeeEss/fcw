# Copyright 2026 Borys Strzeboński, Konrad Sawina

function(fcw_add_labeled_unit_test module library)
  set(test_target "${module}_test")
  add_executable(${test_target} "${module}_test.cc")
  target_link_libraries(${test_target} PRIVATE ${library} GTest::gtest_main)
  fcw_target_defaults(${test_target})

  # PRE_TEST zachowuje zgodność z przebiegiem sanitizerów na hoście.
  if(CMAKE_VERSION VERSION_GREATER_EQUAL 3.18)
    gtest_discover_tests(${test_target} DISCOVERY_MODE PRE_TEST
      PROPERTIES LABELS unit)
  else()
    gtest_discover_tests(${test_target} PROPERTIES LABELS unit)
  endif()
endfunction()

fcw_add_labeled_unit_test(ttc fcw::core)
fcw_add_labeled_unit_test(expected fcw::core)
fcw_add_labeled_unit_test(object_validator fcw::core)
fcw_add_labeled_unit_test(warning_logic fcw::core)

if(TARGET fcw::scenario_reader)
  fcw_add_labeled_unit_test(scenario_reader fcw::scenario_reader)
  target_compile_definitions(scenario_reader_test PRIVATE
    FCW_SCENARIOS_DIR="${PROJECT_SOURCE_DIR}/data/scenarios")
endif()
