cmake_minimum_required(VERSION 3.22)
project(serverdeck_crypto LANGUAGES C)

set(CMAKE_C_STANDARD 99)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
set(SD_MLK_ROOT "${CMAKE_CURRENT_LIST_DIR}/../../third_party/mlkem-native/mlkem")
add_library(serverdeck_mlkem STATIC "${SD_MLK_ROOT}/mlkem_native.c")
target_include_directories(serverdeck_mlkem PUBLIC "${SD_MLK_ROOT}")
target_compile_definitions(serverdeck_mlkem PUBLIC
  MLK_CONFIG_PARAMETER_SET=768
  MLK_CONFIG_NAMESPACE_PREFIX=serverdeck_mlkem768
  MLK_CONFIG_NO_RANDOMIZED_API)
set_target_properties(serverdeck_mlkem PROPERTIES
  POSITION_INDEPENDENT_CODE ON C_VISIBILITY_PRESET hidden)

add_library(serverdeck_crypto SHARED kem_api.c pq_random.c)
set_target_properties(serverdeck_crypto PROPERTIES C_VISIBILITY_PRESET hidden)
target_link_libraries(serverdeck_crypto PRIVATE serverdeck_mlkem)
target_compile_definitions(serverdeck_crypto PRIVATE SERVERDECK_CRYPTO_BUILD)
if(WIN32)
  target_link_libraries(serverdeck_crypto PRIVATE bcrypt)
elseif(ANDROID)
  target_link_options(serverdeck_crypto PRIVATE "-Wl,-z,max-page-size=16384")
else()
  message(FATAL_ERROR "ServerDeck crypto targets Windows or Android")
endif()

option(SERVERDECK_CRYPTO_TESTS "Build isolated crypto units" OFF)
if(SERVERDECK_CRYPTO_TESTS)
  enable_testing()
  add_executable(crypto_unit_test kem_api_test.c)
  target_link_libraries(crypto_unit_test PRIVATE serverdeck_crypto)
  add_test(NAME crypto_unit COMMAND crypto_unit_test)
  set_tests_properties(crypto_unit PROPERTIES LABELS "unit" TIMEOUT 30)
  add_library(serverdeck_crypto_rng_failure SHARED kem_api.c pq_random.c)
  target_link_libraries(serverdeck_crypto_rng_failure PRIVATE serverdeck_mlkem)
  target_compile_definitions(serverdeck_crypto_rng_failure PRIVATE
    SERVERDECK_CRYPTO_BUILD SERVERDECK_CRYPTO_FORCE_RNG_FAILURE)
  add_executable(crypto_rng_test kem_rng_test.c)
  target_link_libraries(crypto_rng_test PRIVATE serverdeck_crypto_rng_failure)
  add_test(NAME crypto_rng_failure COMMAND crypto_rng_test)
  set_tests_properties(crypto_rng_failure PROPERTIES LABELS "unit" TIMEOUT 10)
endif()

if(WIN32)
  add_subdirectory(signature)
endif()
