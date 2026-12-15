find_package(Catch2 3 CONFIG REQUIRED)

add_executable(liberty_tests
  test_allocations.cpp
  test_arena.cpp
  test_block01.cpp
  test_camera.cpp
  test_chase_camera.cpp
  test_determinism.cpp
  test_drivetrain.cpp
  test_events.cpp
  test_intersection.cpp
  test_jobs.cpp
  test_lane_follower.cpp
  test_pedestrian.cpp
  test_physics.cpp
  test_player.cpp
  test_road_network.cpp
  test_time.cpp
  test_tire.cpp
  test_traffic.cpp
  test_traffic_lod_and_preemption.cpp
  test_property_invariants.cpp
  test_p3_m2_gate.cpp
  test_vehicle.cpp
  test_vehicle_damage.cpp
  test_vehicle_interaction.cpp
)

target_link_libraries(liberty_tests PRIVATE liberty::core liberty::physics
                                             liberty::game Catch2::Catch2WithMain)

include(Catch)
catch_discover_tests(liberty_tests)

# Solver de burbuja de física: test autónomo con assert, también en Release.
add_executable(test_physics_bubble test_physics_bubble.cpp)
target_link_libraries(test_physics_bubble PRIVATE liberty::physics)
if(MSVC)
  target_compile_options(test_physics_bubble PRIVATE /UNDEBUG)
else()
  target_compile_options(test_physics_bubble PRIVATE -UNDEBUG)
endif()
add_test(NAME test_physics_bubble COMMAND test_physics_bubble)
