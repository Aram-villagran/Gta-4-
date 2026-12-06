add_library(liberty_game STATIC
  src/block01.cpp
  src/chase_camera.cpp
  src/drivetrain.cpp
  src/follow_camera.cpp
  src/idm.cpp
  src/intersection_fsm.cpp
  src/lane_follower.cpp
  src/pedestrian.cpp
  src/player_controller.cpp
  src/road_network.cpp
  src/tire_model.cpp
  src/traffic_fleet.cpp
  src/traffic_signal.cpp
  src/vehicle_controller.cpp
  src/vehicle_damage.cpp
  src/vehicle_interaction.cpp
)

add_library(liberty::game ALIAS liberty_game)

target_include_directories(liberty_game PUBLIC
  ${CMAKE_CURRENT_SOURCE_DIR}/include
)

target_link_libraries(liberty_game PUBLIC liberty::physics)
