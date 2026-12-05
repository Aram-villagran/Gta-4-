cmake_minimum_required(VERSION 3.25)
project(Liberty VERSION 0.3.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

option(LIBERTY_BUILD_TESTS "Build LIBERTY tests" ON)

find_package(Threads REQUIRED)

if(MSVC)
  add_compile_options(/utf-8 /W4 /permissive-)
endif()

add_subdirectory(engine)
add_subdirectory(game)
add_subdirectory(apps/sandbox)

if(LIBERTY_BUILD_TESTS)
  enable_testing()
  add_subdirectory(tests)
endif()
