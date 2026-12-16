# Copyright 2026 Borys Strzeboński, Konrad Sawina

function(fcw_add_core_test module)
  set(test_target "${module}_test")
  add_executable(${test_target} "${module}_test.cc")
  target_link_libraries(${test_target} PRIVATE fcw::core GTest::gtest_main)
  fcw_target_defaults(${test_target})

  # PRE_TEST zachowuje zgodność z przebiegiem sanitizerów na hoście.
  if(CMAKE_VERSION VERSION_GREATER_EQUAL 3.18)
    gtest_discover_tests(${test_target} DISCOVERY_MODE PRE_TEST
      PROPERTIES LABELS unit)
  else()
    gtest_discover_tests(${test_target} PROPERTIES LABELS unit)
  endif()
endfunction()

fcw_add_core_test(ttc)
fcw_add_core_test(expected)
fcw_add_core_test(object_validator)
fcw_add_core_test(warning_logic)
