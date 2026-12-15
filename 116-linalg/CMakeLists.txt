cmake_minimum_required(VERSION 4.5)

project(la LANGUAGES CXX)

option(LA_TESTS "Build la-test with Tests" OFF)
add_compile_options(-std=c++26 -Wall -Wextra)

add_library(la OBJECT la.cc)

if(LA_TESTS)
  find_package(GTest REQUIRED)
  add_executable(la-test la.cc)
  target_compile_definitions(la-test PRIVATE LA_TESTS)
  target_link_libraries(la-test PRIVATE GTest::gtest_main)
  add_custom_target(test COMMAND la-test DEPENDS la-test USES_TERMINAL VERBATIM)
endif()
