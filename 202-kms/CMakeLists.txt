cmake_minimum_required(VERSION 4.5)

project(kms LANGUAGES CXX)

include(FetchContent)

set(FETCHCONTENT_UPDATES_DISCONNECTED ON)

FetchContent_Declare(
  csv_parser
  GIT_REPOSITORY https://github.com/vincentlaucsb/csv-parser.git
  GIT_TAG v5.12.0
  GIT_SHALLOW TRUE
)

FetchContent_Declare(
  nlohmann_json
  URL https://github.com/nlohmann/json/releases/download/v3.12.0/json.tar.xz
)

FetchContent_Declare(
  CLI11
  URL https://github.com/CLIUtils/CLI11/archive/refs/tags/v2.7.2.tar.gz
)

FetchContent_MakeAvailable(csv_parser nlohmann_json CLI11)

add_executable(kms kms.cc)
target_compile_options(kms PRIVATE -std=c++26 -Wall -Wextra)
target_link_libraries(kms PRIVATE csv nlohmann_json::nlohmann_json CLI11::CLI11)

add_custom_target(test
  COMMAND ${CMAKE_CXX_COMPILER} -fsyntax-only -DKMS_TESTS
      "$<TARGET_PROPERTY:kms,COMPILE_OPTIONS>"
      "-I$<JOIN:$<TARGET_PROPERTY:kms,INCLUDE_DIRECTORIES>,;-I>"
      "-D$<JOIN:$<TARGET_PROPERTY:kms,COMPILE_DEFINITIONS>,;-D>"
      "${CMAKE_CURRENT_SOURCE_DIR}/kms.cc"
  COMMAND_EXPAND_LISTS
  VERBATIM
)
