add_library(liberty_core STATIC
  src/core/allocation_counter.cpp
  src/core/arena.cpp
  src/core/event_bus.cpp
  src/core/job_system.cpp
  src/core/log.cpp
  src/traffic/intersection_preemption_fsm.cpp
  src/traffic/traffic_lod_solver.cpp
)
add_library(liberty::core ALIAS liberty_core)

target_include_directories(liberty_core PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_compile_features(liberty_core PUBLIC cxx_std_20)
target_link_libraries(liberty_core PUBLIC Threads::Threads)

find_package(Tracy CONFIG QUIET)
if(Tracy_FOUND)
  target_link_libraries(liberty_core PUBLIC Tracy::TracyClient)
  target_compile_definitions(liberty_core PUBLIC LIBERTY_HAS_TRACY=1)
  message(STATUS "LIBERTY: Tracy profiling enabled")
else()
  message(STATUS "LIBERTY: Tracy not found, profiling disabled")
endif()

add_library(liberty_physics STATIC
  src/physics/physics_bubble_solver.cpp
  src/physics/physics_world.cpp
)
add_library(liberty::physics ALIAS liberty_physics)

target_include_directories(liberty_physics PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_link_libraries(liberty_physics PUBLIC liberty::core)

find_package(Jolt CONFIG REQUIRED)
find_package(glm CONFIG REQUIRED)
target_link_libraries(liberty_physics PUBLIC Jolt::Jolt glm::glm)
message(STATUS "LIBERTY: Jolt physics enabled")
